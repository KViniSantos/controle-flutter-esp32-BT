import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:estoura_balao_controller/main.dart';

void main() {
  testWidgets('DEMO can connect and send power and emergency commands', (tester) async {
    tester.view.physicalSize = const Size(1000, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const ControllerApp());
    expect(find.text('DESCONECTADO'), findsOneWidget);
    await tester.tap(find.text('CONECTAR DEMO'));
    await tester.pump();
    expect(find.text('DEMO CONECTADO'), findsOneWidget);
    await tester.tap(find.text('LIGAR'));
    await tester.pump();
    expect(find.text('LIGAR SOLICITADO*'), findsOneWidget);
    await tester.tap(find.text('EMERGÊNCIA'));
    await tester.pump();
    expect(find.text('ÚLTIMO: X'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
