package com.example.estoura_balao_controller

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "estoura_balao/bluetooth"
    // Standard Bluetooth Serial Port Profile UUID, not a device identifier.
    private val spp = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private val worker = Executors.newCachedThreadPool()
    private val main = Handler(Looper.getMainLooper())
    private val lock = Any()
    private var socket: BluetoothSocket? = null
    private var generation = 0L
    private var permissionResult: MethodChannel.Result? = null
    private lateinit var channel: MethodChannel
    private val adapter: BluetoothAdapter? get() = (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, channelName)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pairedDevices" -> {
                    if (Build.VERSION.SDK_INT >= 31 && checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
                        if (permissionResult != null) { result.error("permission", "Solicitação em andamento", null); return@setMethodCallHandler }
                        permissionResult = result
                        requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), 481)
                    } else listDevices(result)
                }
                "connect" -> connect(call.arguments as? String, result)
                "send" -> send(call.arguments as? String, result)
                "disconnect" -> { closeSocket(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Android permission callback")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 481) return
        val result = permissionResult ?: return
        permissionResult = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) listDevices(result)
        else result.error("permission", "Permissão Bluetooth negada.", null)
    }

    private fun listDevices(result: MethodChannel.Result) {
        try {
            val bt = adapter ?: throw IllegalStateException("Bluetooth indisponível neste aparelho.")
            if (!bt.isEnabled) throw IllegalStateException("Ative o Bluetooth nas configurações do Android.")
            val devices = bt.bondedDevices.map { mapOf("name" to (it.name ?: "Dispositivo sem nome"), "address" to it.address) }
            result.success(devices)
        } catch (e: Exception) { result.error("bluetooth", e.message ?: "Não foi possível listar dispositivos.", null) }
    }

    private fun connect(address: String?, result: MethodChannel.Result) {
        if (address == null) { result.error("device", "Dispositivo inválido.", null); return }
        closeSocket()
        val ticket = synchronized(lock) { generation }
        worker.execute {
            var candidate: BluetoothSocket? = null
            try {
                val bt = adapter ?: throw IllegalStateException("Bluetooth indisponível.")
                val device: BluetoothDevice = bt.bondedDevices.firstOrNull { it.address == address }
                    ?: throw IllegalStateException("Pareie o dispositivo nas configurações do Android.")
                candidate = device.createRfcommSocketToServiceRecord(spp)
                val active = candidate
                synchronized(lock) {
                    if (generation != ticket) throw IllegalStateException("Conexão cancelada.")
                    socket = active
                }
                active.connect()
                synchronized(lock) { if (socket !== active) throw IllegalStateException("Conexão cancelada.") }
                main.post { result.success(null) }
                try {
                    val input = active.inputStream
                    val buffer = ByteArray(256)
                    while (input.read(buffer) >= 0) { /* No telemetry protocol yet. */ }
                } catch (_: Exception) { /* Connection was closed. */ }
                finally { lost(active) }
            } catch (e: Exception) {
                val failed = candidate
                if (failed != null) {
                    val wasActive = synchronized(lock) { socket === failed }
                    if (wasActive) closeSocket()
                    else try { failed.close() } catch (_: Exception) { }
                }
                main.post { result.error("connection", e.message ?: "Falha ao conectar.", null) }
            }
        }
    }

    private fun send(message: String?, result: MethodChannel.Result) {
        if (message == null || !message.endsWith("\n")) { result.error("message", "Mensagem inválida.", null); return }
        val active = synchronized(lock) { socket }
        if (active == null) { result.error("connection", "Bluetooth desconectado.", null); return }
        worker.execute {
            try {
                synchronized(lock) { if (socket !== active) throw IllegalStateException("Conexão encerrada.") }
                active.outputStream.write(message.toByteArray(Charsets.UTF_8))
                main.post { result.success(null) }
            } catch (e: Exception) {
                lost(active)
                main.post { result.error("write", e.message ?: "Falha no envio.", null) }
            }
        }
    }

    private fun lost(active: BluetoothSocket) {
        val notify = synchronized(lock) {
            if (socket !== active) false else { socket = null; generation++; true }
        }
        if (notify) {
            try { active.close() } catch (_: Exception) { }
            main.post { channel.invokeMethod("disconnected", null) }
        }
    }

    private fun closeSocket() {
        val old = synchronized(lock) { val s = socket; socket = null; generation++; s }
        try { old?.close() } catch (_: Exception) { }
    }

    override fun onDestroy() {
        closeSocket()
        worker.shutdownNow()
        super.onDestroy()
    }
}
