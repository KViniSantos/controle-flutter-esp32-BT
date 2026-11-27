// Documentation Standard: Dartdoc
import 'dart:typed_data';
import 'protocol.dart';

/// Contrato de transporte binario de inteiros (zero strings no fio).
abstract class RobotTransport {
  bool get connected;
  Future<void> connect();
  Future<void> disconnect();
  Future<void> sendBytes(Uint8List frame);
}

/// Simulacao local sem Bluetooth real.
class DemoTransport implements RobotTransport {
  bool _connected = false;

  @override
  bool get connected => _connected;

  @override
  Future<void> connect() async {
    _connected = true;
  }

  @override
  Future<void> disconnect() async {
    _connected = false;
  }

  @override
  Future<void> sendBytes(Uint8List frame) async {
    if (!_connected) throw StateError('DEMO desconectado');
    if (frame.length != RobotProtocol.frameLength) {
      throw ArgumentError('Quadro binario invalido: ${frame.length} bytes');
    }
  }
}