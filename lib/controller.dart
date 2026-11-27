// Documentation Standard: Dartdoc
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'protocol.dart';
import 'transport.dart';

class _FrameTask {
  _FrameTask(this.bytes, this.debugLabel, {required this.isVector});
  final Uint8List bytes;
  final String debugLabel;
  final bool isVector;
  final Completer<void> done = Completer<void>();
}

class RobotController extends ChangeNotifier {
  RobotController(
    this.transport, {
    this.minSendInterval = const Duration(milliseconds: 30), // ~33 Hz responsivo
  });

  final RobotTransport transport;
  final Duration minSendInterval;

  int x = 0;
  int y = 0;
  bool touching = false;
  bool braking = false;
  String last = '—';
  String? error;
  final List<String> history = [];

  bool _disposed = false;
  bool _sending = false;
  DateTime _lastVectorSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _trailingTimer;
  final List<_FrameTask> _queue = [];

  bool get connected => transport.connected;
  bool get canMove => connected;

  Future<void> _enqueue(Uint8List bytes, String label, {required bool isVector, bool urgent = false}) {
    if (!connected || _disposed) return Future.value();

    if (urgent) {
      _clearQueue();
    } else if (isVector) {
      // Mantem apenas o vetor mais recente na fila (coalescing no transmissor)
      final obsolete = _queue.where((item) => item.isVector).toList();
      for (final item in obsolete) {
        _queue.remove(item);
        item.done.complete();
      }
    }

    final task = _FrameTask(bytes, label, isVector: isVector);
    _queue.add(task);
    _drain();
    return task.done.future;
  }

  void _clearQueue() {
    for (final item in _queue) {
      item.done.complete();
    }
    _queue.clear();
  }

  Future<void> _drain() async {
    if (_sending) return;
    _sending = true;
    while (_queue.isNotEmpty && connected && !_disposed) {
      final item = _queue.removeAt(0);
      try {
        await transport.sendBytes(item.bytes).timeout(const Duration(milliseconds: 800));
        if (_disposed) {
          item.done.complete();
          break;
        }
        last = item.debugLabel;
        history.insert(0, item.debugLabel);
        if (history.length > 8) history.removeLast();
        error = null;
      } catch (_) {
        item.done.complete();
        if (_disposed) break;
        error = 'Falha no envio. Conexao encerrada.';
        _resetLocal();
        _clearQueue();
        try {
          await transport.disconnect();
        } catch (_) {}
        if (!_disposed) notifyListeners();
        break;
      }
      item.done.complete();
      if (!_disposed) notifyListeners();
    }
    _sending = false;
  }

  Future<void> pair() async {
    try {
      await transport.connect().timeout(const Duration(seconds: 15));
      _resetLocal();
      error = null;
    } catch (_) {
      try {
        await transport.disconnect();
      } catch (_) {}
      error = 'Nao foi possivel parear. Confira o dispositivo e tente novamente.';
    }
    notifyListeners();
  }

  Future<void> unpair() async {
    _resetLocal();
    if (connected) {
      await _enqueue(
        RobotProtocol.encodeUnpair(),
        '${RobotProtocol.opcodeUnpair} (DESPAREAR)',
        isVector: false,
        urgent: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    _clearQueue();
    await transport.disconnect();
    notifyListeners();
  }

  void transportLost() {
    if (_disposed) return;
    error = 'Conexao perdida com o robo.';
    _clearQueue();
    _resetLocal();
    notifyListeners();
  }

  void brake() {
    if (!connected) return;
    _resetLocal();
    braking = true;
    _enqueue(
      RobotProtocol.encodeBrake(),
      '${RobotProtocol.opcodeBrake} (FREIO)',
      isVector: false,
      urgent: true,
    );
    notifyListeners();
  }

  void updateJoystick(int newX, int newY) {
    if (!canMove) return;
    final clampedX = newX.clamp(RobotProtocol.axisMin, RobotProtocol.axisMax);
    final clampedY = newY.clamp(RobotProtocol.axisMin, RobotProtocol.axisMax);
    if (touching && clampedX == x && clampedY == y) return;

    touching = true;
    braking = false;
    x = clampedX;
    y = clampedY;

    _scheduleVectorTx();
    notifyListeners();
  }

  void releaseJoystick() {
    final wasActive = touching && connected;
    _resetLocal();
    if (wasActive) {
      _lastVectorSentAt = DateTime.now();
      _enqueue(RobotProtocol.encodeVector(0, 0), '(0, 0)', isVector: true, urgent: true);
    }
    notifyListeners();
  }

  void _scheduleVectorTx() {
    final now = DateTime.now();
    final elapsed = now.difference(_lastVectorSentAt);

    if (elapsed >= minSendInterval || (x == 0 && y == 0)) {
      _trailingTimer?.cancel();
      _trailingTimer = null;
      _lastVectorSentAt = now;
      _enqueue(RobotProtocol.encodeVector(x, y), '($x, $y)', isVector: true);
      return;
    }

    _trailingTimer ??= Timer(minSendInterval - elapsed, () {
      _trailingTimer = null;
      if (!connected || _disposed || !touching) return;
      _lastVectorSentAt = DateTime.now();
      _enqueue(RobotProtocol.encodeVector(x, y), '($x, $y)', isVector: true);
    });
  }

  void _resetLocal() {
    _trailingTimer?.cancel();
    _trailingTimer = null;
    touching = false;
    braking = false;
    x = 0;
    y = 0;
  }

  @override
  void dispose() {
    _disposed = true;
    _clearQueue();
    _resetLocal();
    super.dispose();
  }
}