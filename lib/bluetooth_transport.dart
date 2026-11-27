// Documentation Standard: Dartdoc
import 'package:flutter/services.dart';
import 'protocol.dart';
import 'transport.dart';

class BluetoothDeviceInfo {
  const BluetoothDeviceInfo(this.name, this.address);
  final String name;
  final String address;
}

/// Android Bluetooth Classic SPP com envio binario bruto (ByteArray).
class BluetoothTransport implements RobotTransport {
  BluetoothTransport(this.device, {this.onConnectionLost});

  static const _channel = MethodChannel('estoura_balao/bluetooth');

  final BluetoothDeviceInfo device;
  final void Function()? onConnectionLost;
  bool _connected = false;

  @override
  bool get connected => _connected;

  static Future<List<BluetoothDeviceInfo>> pairedDevices() async {
    final data = await _channel.invokeListMethod<dynamic>('pairedDevices') ?? [];
    return data.map((entry) {
      final map = Map<Object?, Object?>.from(entry as Map);
      return BluetoothDeviceInfo(map['name'] as String, map['address'] as String);
    }).toList();
  }

  @override
  Future<void> connect() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'disconnected' && _connected) {
        _connected = false;
        onConnectionLost?.call();
      }
    });
    try {
      await _channel.invokeMethod<void>('connect', device.address);
      _connected = true;
    } catch (_) {
      _channel.setMethodCallHandler(null);
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
    _channel.setMethodCallHandler(null);
    await _channel.invokeMethod<void>('disconnect');
  }

  @override
  Future<void> sendBytes(Uint8List frame) async {
    if (!_connected) throw StateError('Bluetooth desconectado');
    if (frame.length != RobotProtocol.frameLength) {
      throw ArgumentError('Quadro binario invalido');
    }
    await _channel.invokeMethod<void>('sendBytes', frame);
  }
}