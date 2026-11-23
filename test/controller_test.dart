import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:estoura_balao_controller/controller.dart';
import 'package:estoura_balao_controller/transport.dart';

class RecordingTransport implements RobotTransport {
  @override
  bool connected = false;
  final messages = <String>[];
  @override
  Future<void> connect() async { connected = true; }
  @override
  Future<void> disconnect() async { connected = false; }
  @override
  Future<void> send(String message) async { messages.add(message); }
}

class SlowTransport extends RecordingTransport {
  Completer<void>? pending;
  bool blockNext = false;
  @override
  Future<void> send(String message) async {
    messages.add(message);
    if (blockNext) {
      blockNext = false;
      pending = Completer<void>();
      await pending!.future;
    }
  }
}

void main() {
  testWidgets('emergency discards queued movement behind an in-flight write', (tester) async {
    final t = SlowTransport();
    final c = RobotController(t);
    await c.connect();
    t.blockNext = true;
    c.powerOn();
    c.updateJoystick(0, 1);
    await tester.pump(const Duration(milliseconds: 100));
    c.stopEmergency();
    expect(t.messages, ['L\n']);
    t.pending!.complete();
    await tester.pump();
    expect(t.messages, ['L\n', 'X\n']);
    expect(c.canMove, isFalse);
    c.dispose();
  });

  testWidgets('release replaces queued movement with stop', (tester) async {
    final t = SlowTransport();
    final c = RobotController(t);
    await c.connect();
    t.blockNext = true;
    c.powerOn();
    c.updateJoystick(0, 1);
    c.releaseJoystick();
    expect(t.messages, ['L\n']);
    t.pending!.complete();
    await tester.pump();
    expect(t.messages, ['L\n', 'M,0,0\n']);
    c.dispose();
  });

  testWidgets('stalled write times out and blocks control', (tester) async {
    final t = SlowTransport();
    final c = RobotController(t);
    await c.connect();
    t.blockNext = true;
    c.powerOn();
    c.updateJoystick(0, 1);
    await tester.pump(const Duration(milliseconds: 801));
    await tester.pump();
    expect(c.canMove, isFalse);
    expect(c.connected, isFalse);
    expect(t.messages, ['L\n']);
    expect(c.error, isNotNull);
    c.dispose();
  });

  testWidgets('release keeps the pending power command before stop', (tester) async {
    final t = SlowTransport();
    final c = RobotController(t);
    await c.connect();
    t.blockNext = true;
    await tester.pump(const Duration(milliseconds: 300));
    c.powerOn();
    c.updateJoystick(0, 1);
    c.releaseJoystick();
    t.pending!.complete();
    await tester.pump();
    expect(t.messages, ['H\n', 'L\n', 'M,0,0\n']);
    c.dispose();
  });
  testWidgets('movement requires connection and power; release stops immediately', (tester) async {
    final t = RecordingTransport();
    final c = RobotController(t);
    c.updateJoystick(0, 1);
    expect(t.messages, isEmpty);
    await c.connect();
    c.updateJoystick(0, 1);
    expect(t.messages, isEmpty);
    c.powerOn();
    c.updateJoystick(0, 1);
    await tester.pump(const Duration(milliseconds: 100));
    expect(t.messages, contains('L\n'));
    expect(t.messages, contains('M,180,180\n'));
    c.releaseJoystick();
    expect(t.messages.last, 'M,0,0\n');
    c.dispose();
  });

  testWidgets('emergency blocks movement until a new power command', (tester) async {
    final t = RecordingTransport();
    final c = RobotController(t);
    await c.connect();
    c.powerOn();
    c.updateJoystick(0, 1);
    c.stopEmergency();
    await tester.pump();
    expect(t.messages.last, 'X\n');
    c.updateJoystick(0, 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(t.messages.last, 'X\n');
    c.powerOn();
    expect(c.touching, isFalse);
    c.updateJoystick(0, 1);
    await tester.pump();
    expect(t.messages.last, 'M,180,180\n');
    c.dispose();
  });

  testWidgets('heartbeat runs at rest and reconnect does not rearm', (tester) async {
    final t = RecordingTransport();
    final c = RobotController(t);
    await c.connect();
    await tester.pump(const Duration(milliseconds: 300));
    expect(t.messages, contains('H\n'));
    c.powerOn();
    await c.disconnect();
    await c.connect();
    expect(c.canMove, isFalse);
    c.dispose();
  });
}
