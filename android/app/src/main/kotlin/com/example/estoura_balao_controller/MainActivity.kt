// Documentation Standard: KDoc / Kotlin Android SPP Bridge
package com.example.estoura_balao_controller

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "estoura_balao/bluetooth"
        private const val REQ_BT_CONNECT = 1001
        private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    }

    private var methodChannel: MethodChannel? = null

    // Single-thread executor garante ordem FIFO estrita dos quadros de 7 bytes (zero interleaving)
    private val txExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val linkExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    private val socketLock = Any()
    @Volatile private var socket: BluetoothSocket? = null
    @Volatile private var outputStream: OutputStream? = null
    @Volatile private var closingIntentionally: Boolean = false

    private var pendingPermissionAction: (() -> Unit)? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pairedDevices" -> withBluetoothConnectPermission(result) {
                    handlePairedDevices(result)
                }

                "connect" -> {
                    val address = call.arguments as? String
                    if (address.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "Endereco MAC Bluetooth invalido.", null)
                        return@setMethodCallHandler
                    }
                    withBluetoothConnectPermission(result) {
                        handleConnect(address, result)
                    }
                }

                "disconnect" -> handleDisconnect(result)

                "sendBytes" -> {
                    val payload = call.arguments as? ByteArray
                    if (payload == null) {
                        result.error("INVALID_ARGS", "Esperado ByteArray de 7 bytes.", null)
                        return@setMethodCallHandler
                    }
                    handleSendBytes(payload, result)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun bluetoothAdapter(): BluetoothAdapter? {
        val manager = getSystemService(BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }

    private fun hasBluetoothConnectPermission(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BLUETOOTH_CONNECT
            ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasBluetoothScanPermission(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BLUETOOTH_SCAN
            ) == PackageManager.PERMISSION_GRANTED
    }

    private fun withBluetoothConnectPermission(
        result: MethodChannel.Result,
        action: () -> Unit
    ) {
        if (hasBluetoothConnectPermission()) {
            action()
            return
        }
        if (pendingPermissionResult != null) {
            result.error("PERMISSION_BUSY", "Ja existe uma solicitacao de permissao ativa.", null)
            return
        }
        pendingPermissionAction = action
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.BLUETOOTH_CONNECT),
            REQ_BT_CONNECT
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ_BT_CONNECT) return

        val action = pendingPermissionAction
        val pendingResult = pendingPermissionResult
        pendingPermissionAction = null
        pendingPermissionResult = null

        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted) {
            action?.invoke()
        } else {
            pendingResult?.error(
                "PERMISSION_DENIED",
                "Permissao de Bluetooth negada pelo usuario.",
                null
            )
        }
    }

    @SuppressLint("MissingPermission")
    private fun handlePairedDevices(result: MethodChannel.Result) {
        val adapter = bluetoothAdapter()
        if (adapter == null) {
            result.error("BT_UNAVAILABLE", "Bluetooth indisponivel neste aparelho.", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("BT_DISABLED", "Ative o Bluetooth do celular.", null)
            return
        }

        val devices = adapter.bondedDevices
            .map { device ->
                mapOf(
                    "name" to (device.name ?: "Sem nome"),
                    "address" to device.address
                )
            }
            .sortedBy { it["name"] }

        result.success(devices)
    }

    @SuppressLint("MissingPermission")
    private fun handleConnect(address: String, result: MethodChannel.Result) {
        val adapter = bluetoothAdapter()
        if (adapter == null || !adapter.isEnabled) {
            result.error("BT_DISABLED", "Bluetooth indisponivel ou desativado.", null)
            return
        }

        linkExecutor.execute {
            try {
                closingIntentionally = true
                closeSocketLocked()

                if (hasBluetoothScanPermission()) {
                    try {
                        adapter.cancelDiscovery()
                    } catch (_: SecurityException) {
                        // Ignora se o dispositivo restringir cancelDiscovery sem scan
                    }
                }

                val device = adapter.getRemoteDevice(address)
                val newSocket = device.createRfcommSocketToServiceRecord(SPP_UUID)
                newSocket.connect()

                synchronized(socketLock) {
                    socket = newSocket
                    outputStream = newSocket.outputStream
                    closingIntentionally = false
                }

                startDisconnectMonitor(newSocket)
                runOnUiThread { result.success(null) }
            } catch (e: Exception) {
                closeSocketLocked()
                runOnUiThread {
                    result.error("CONNECT_ERROR", e.message ?: "Falha na conexao SPP.", null)
                }
            }
        }
    }

    private fun handleDisconnect(result: MethodChannel.Result) {
        linkExecutor.execute {
            closingIntentionally = true
            closeSocketLocked()
            runOnUiThread { result.success(null) }
        }
    }

    private fun handleSendBytes(payload: ByteArray, result: MethodChannel.Result) {
        txExecutor.execute {
            val out = outputStream
            if (out == null) {
                runOnUiThread { result.error("NOT_CONNECTED", "Socket desconectado.", null) }
                return@execute
            }

            try {
                out.write(payload)
                out.flush()
                runOnUiThread { result.success(null) }
            } catch (e: IOException) {
                val notifyLoss = !closingIntentionally
                closeSocketLocked()
                runOnUiThread {
                    if (notifyLoss) {
                        methodChannel?.invokeMethod("disconnected", null)
                    }
                    result.error("TX_ERROR", e.message ?: "Erro ao enviar bytes.", null)
                }
            }
        }
    }

    private fun startDisconnectMonitor(monitoredSocket: BluetoothSocket) {
        val thread = Thread({
            try {
                val input = monitoredSocket.inputStream
                val discard = ByteArray(64)
                while (input.read(discard) != -1) {
                    // ESP32 nao envia retorno; leitura bloqueante apenas detecta queda do link
                }
            } catch (_: IOException) {
                // Queda esperada quando o link cai ou close() e chamado
            } finally {
                val wasCurrent = synchronized(socketLock) {
                    if (socket === monitoredSocket) {
                        closeSocketUnlocked()
                        true
                    } else {
                        false
                    }
                }
                if (wasCurrent && !closingIntentionally) {
                    runOnUiThread {
                        methodChannel?.invokeMethod("disconnected", null)
                    }
                }
            }
        }, "spp-link-monitor")
        thread.isDaemon = true
        thread.start()
    }

    private fun closeSocketLocked() {
        synchronized(socketLock) {
            closeSocketUnlocked()
        }
    }

    private fun closeSocketUnlocked() {
        try {
            outputStream?.close()
        } catch (_: IOException) {
        }
        try {
            socket?.close()
        } catch (_: IOException) {
        }
        outputStream = null
        socket = null
    }

    override fun onDestroy() {
        closingIntentionally = true
        closeSocketLocked()
        txExecutor.shutdownNow()
        linkExecutor.shutdownNow()
        methodChannel?.setMethodCallHandler(null)
        super.onDestroy()
    }
}