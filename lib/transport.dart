/// A future real transport must report loss through [connected], preserve write
/// order, and invalidate any pending writes on disconnect, including after a
/// timeout. A completed write is not confirmation that the robot acted.
abstract class RobotTransport {
  bool get connected;
  Future<void> connect();
  Future<void> disconnect();
  Future<void> send(String message);
}

/// Local simulation only: no Bluetooth device or ESP32 is contacted.
class DemoTransport implements RobotTransport {
  bool _connected = false;
  @override
  bool get connected => _connected;
  @override
  Future<void> connect() async { _connected = true; }
  @override
  Future<void> disconnect() async { _connected = false; }
  @override
  Future<void> send(String message) async {
    if (!_connected) throw StateError('DEMO desconectado');
    if (!message.endsWith('\n')) throw ArgumentError('Mensagem sem quebra de linha');
  }
}
