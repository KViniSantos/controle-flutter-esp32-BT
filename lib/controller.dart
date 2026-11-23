import 'dart:async';
import 'package:flutter/foundation.dart';
import 'motor_mixer.dart';
import 'transport.dart';

class _Command {
  _Command(this.text);
  final String text;
  final Completer<void> done = Completer<void>();
}

class RobotController extends ChangeNotifier {
  RobotController(this.transport);
  final RobotTransport transport;
  Timer? _heartbeat, _movement;
  bool armed = false, emergency = false, touching = false, heartbeat = false;
  double x = 0, y = 0;
  int left = 0, right = 0, maxSpeed = 180;
  String last = '—';
  String? error;
  bool _disposed = false;
  bool _sending = false;
  final List<_Command> _queue = [];
  final List<String> history = [];
  bool get connected => transport.connected;
  bool get canMove => connected && armed && !emergency;

  Future<void> _send(String command, {bool urgent = false}) {
    if (!connected || _disposed) return Future.value();
    if (urgent && command == 'M,0,0') {
      final obsolete = _queue.where((item) => item.text == 'H' || item.text.startsWith('M,')).toList();
      for (final item in obsolete) {
        _queue.remove(item);
        item.done.complete();
      }
    } else if (urgent) {
      _clearQueue();
    } else if (command == 'H' || command.startsWith('M,')) {
      // Keep only the newest pending heartbeat or motor value.
      final prefix = command == 'H' ? 'H' : 'M,';
      final obsolete = _queue.where((item) => item.text.startsWith(prefix)).toList();
      for (final item in obsolete) {
        _queue.remove(item);
        item.done.complete();
      }
    }
    final item = _Command(command);
    _queue.add(item);
    _drain();
    return item.done.future;
  }

  void _clearQueue() {
    for (final item in _queue) { item.done.complete(); }
    _queue.clear();
  }

  Future<void> _drain() async {
    if (_sending) return;
    _sending = true;
    while (_queue.isNotEmpty && connected && !_disposed) {
      final item = _queue.removeAt(0);
    try {
      await transport.send('${item.text}\n').timeout(const Duration(milliseconds: 800));
      if (_disposed) { item.done.complete(); break; }
      last = item.text;
      history.insert(0, item.text);
      if (history.length > 8) history.removeLast();
      error = null;
    } catch (_) {
      item.done.complete();
      if (_disposed) break;
      error = 'Falha no envio. Controle bloqueado.';
      _heartbeat?.cancel();
      _reset();
      armed = false;
      _clearQueue();
      try { await transport.disconnect(); } catch (_) { /* Keep control blocked. */ }
      if (!_disposed) notifyListeners();
      break;
    }
    item.done.complete();
    notifyListeners();
    }
    _sending = false;
  }

  Future<void> connect() async {
    try {
      await transport.connect().timeout(const Duration(seconds: 15));
      armed = false;
      emergency = false;
      _reset();
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(milliseconds: 300), (_) {
        if (!connected) { _lostConnection(); return; }
        heartbeat = !heartbeat;
        _send('H');
      });
      error = null;
    } catch (_) {
      try { await transport.disconnect(); } catch (_) { /* Already closed. */ }
      error = 'Não foi possível conectar. Confira o dispositivo e tente novamente.';
    }
    notifyListeners();
  }

  Future<void> disconnect() async {
    _lostConnection();
    if (connected) await _send('M,0,0');
    await transport.disconnect();
    notifyListeners();
  }

  void _lostConnection() {
    _heartbeat?.cancel();
    _clearQueue();
    armed = false;
    _reset();
    notifyListeners();
  }

  void transportLost() {
    if (_disposed) return;
    error = 'Bluetooth desconectado. Controle bloqueado.';
    _lostConnection();
  }

  void _reset() {
    _movement?.cancel();
    _movement = null;
    touching = false;
    x = y = 0;
    left = right = 0;
  }

  void powerOn() {
    if (!connected || armed) return;
    _reset();
    armed = true;
    emergency = false;
    _send('L');
    notifyListeners();
  }

  void powerOff() {
    if (!connected) return;
    _reset();
    armed = false;
    _send('D', urgent: true);
    notifyListeners();
  }

  void stopEmergency() {
    _reset();
    armed = false;
    emergency = true;
    if (connected) _send('X', urgent: true);
    notifyListeners();
  }

  void setSpeed(double value) {
    maxSpeed = value.round();
    if (touching) updateJoystick(x, y);
    notifyListeners();
  }

  void updateJoystick(double newX, double newY) {
    if (!canMove) return;
    x = newX; y = newY;
    final values = mixMotors(x, y, maxSpeed);
    left = values.left; right = values.right;
    if (!touching) {
      touching = true;
      _send('M,$left,$right');
      _movement = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (canMove && touching) _send('M,$left,$right');
      });
    }
    notifyListeners();
  }

  void releaseJoystick() {
    final shouldStop = touching && connected;
    _reset();
    if (shouldStop) _send('M,0,0', urgent: true);
    notifyListeners();
  }

  @override
  void dispose() { _disposed = true; _heartbeat?.cancel(); _clearQueue(); _reset(); super.dispose(); }
}
