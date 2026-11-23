import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:estoura_balao_controller/bluetooth_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('estoura_balao/bluetooth');
  final calls = <MethodCall>[];
  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'pairedDevices') return [{'name': 'ESP32', 'address': 'AA:BB:CC:DD:EE:FF'}];
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

  test('selects an explicitly paired device and sends newline-terminated commands', () async {
    final devices = await BluetoothTransport.pairedDevices();
    expect(devices.single.name, 'ESP32');
    final transport = BluetoothTransport(devices.single);
    expect(transport.connected, isFalse);
    await transport.connect();
    expect(transport.connected, isTrue);
    await transport.send('H\n');
    expect(calls.last.arguments, 'H\n');
    await transport.disconnect();
    expect(transport.connected, isFalse);
  });

  test('failed connection never becomes connected', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'connection_failed');
    });
    final transport = BluetoothTransport(const BluetoothDeviceInfo('ESP32', 'AA:BB:CC:DD:EE:FF'));
    await expectLater(transport.connect(), throwsA(isA<PlatformException>()));
    expect(transport.connected, isFalse);
  });
}
