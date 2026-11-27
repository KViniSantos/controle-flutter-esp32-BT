// Documentation Standard: Dartdoc
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'bluetooth_transport.dart';
import 'controller.dart';
import 'joystick.dart';
import 'transport.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const ControllerApp());
}

const cyan = Color(0xff62e5f2);
const lime = Color(0xffbcf568);
const muted = Color(0xffa0b7c4);

class ControllerApp extends StatelessWidget {
  const ControllerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Estoura-Balão Controller',
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: const Color(0xff080f17),
      colorScheme: const ColorScheme.dark(primary: cyan, secondary: lime),
    ),
    home: const ControlScreen(),
  );
}

class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key});

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> with WidgetsBindingObserver {
  RobotController controller = RobotController(DemoTransport());
  bool bluetooth = false;
  bool selecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) controller.releaseJoystick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  Future<void> pairBluetooth() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bluetooth Classic disponivel apenas no Android.')),
      );
      return;
    }
    setState(() => selecting = true);
    try {
      final devices = await BluetoothTransport.pairedDevices();
      if (!mounted) return;
      final selected = await showDialog<BluetoothDeviceInfo>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Parear com ESP32'),
          content: SizedBox(
            width: 360,
            child: devices.isEmpty
                ? const Text('Nenhum dispositivo pareado nas configuracoes Bluetooth do Android.')
                : ListView(
                    shrinkWrap: true,
                    children: devices
                        .map((device) => ListTile(
                              title: Text(device.name),
                              subtitle: Text(device.address),
                              onTap: () => Navigator.pop(context, device),
                            ))
                        .toList(),
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR')),
          ],
        ),
      );
      if (!mounted || selected == null) return;

      late RobotController next;
      final transport = BluetoothTransport(selected, onConnectionLost: () => next.transportLost());
      next = RobotController(transport);
      controller.dispose();
      setState(() {
        controller = next;
        bluetooth = true;
      });
      await next.pair();
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'Nao foi possivel acessar o Bluetooth.')),
        );
      }
    } finally {
      if (mounted) setState(() => selecting = false);
    }
  }

  void selectDemo() {
    if (controller.connected) return;
    controller.dispose();
    setState(() {
      controller = RobotController(DemoTransport());
      bluetooth = false;
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final c = controller;
      return Scaffold(
        body: SafeArea(
          child: LayoutBuilder(builder: (context, bounds) {
            final compact = bounds.maxWidth < 700 || bounds.maxHeight < 360;
            return Padding(
              padding: EdgeInsets.all(compact ? 8 : 14),
              child: Column(children: [
                Row(children: [
                  const Icon(Icons.sports_esports, color: cyan),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ESTOURA-BALÃO',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 15 : 20,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .8,
                      ),
                    ),
                  ),
                  _status(
                    c.connected
                        ? (bluetooth ? 'PAREADO (BT)' : 'PAREADO (DEMO)')
                        : 'DESPAREADO',
                    c.connected ? lime : muted,
                  ),
                  const SizedBox(width: 10),
                  _status(c.braking ? 'FREIO ATIVO' : 'LIVRE', c.braking ? Colors.amber : muted),
                ]),
                const SizedBox(height: 8),
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(
                      flex: 5,
                      child: _panel(Column(children: [
                        _heading('DIREÇÃO', 'PLANO CARTESIANO [-255, 255]'),
                        Expanded(
                          child: Joystick(
                            enabled: c.canMove,
                            x: c.x,
                            y: c.y,
                            onMove: c.updateJoystick,
                            onRelease: c.releaseJoystick,
                          ),
                        ),
                        Text(
                          c.canMove ? 'ARRASTE PARA CONTROLAR' : 'PAREIE PARA DIRIGIR',
                          style: const TextStyle(
                            color: muted,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                      ])),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _heading('VETOR BINÁRIO', bluetooth ? 'BLUETOOTH' : 'SIMULAÇÃO'),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(child: _metric('EIXO X', '${c.x}')),
                          Expanded(child: _metric('EIXO Y', '${c.y}')),
                        ]),
                        const SizedBox(height: 12),
                        Text(
                          'ÚLTIMO: ${c.last}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: cyan,
                            fontFamily: 'monospace',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: SingleChildScrollView(
                            child: Text(
                              c.history.join('  ·  '),
                              style: const TextStyle(
                                color: muted,
                                fontFamily: 'monospace',
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      ])),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: _panel(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _heading('COMANDOS', bluetooth ? 'BLUETOOTH' : 'MODO DEMO'),
                        const SizedBox(height: 10),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            style: _button(const Color(0xffe23f4e), Colors.white),
                            onPressed: c.connected ? c.brake : null,
                            icon: const Icon(Icons.pan_tool_alt_rounded),
                            label: const FittedBox(fit: BoxFit.scaleDown, child: Text('FREIO')),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: c.connected
                              ? FilledButton.icon(
                                  style: _button(const Color(0xff344654), Colors.white),
                                  onPressed: c.unpair,
                                  icon: const Icon(Icons.bluetooth_disabled),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('DESPAREAR'),
                                  ),
                                )
                              : FilledButton.icon(
                                  style: _button(const Color(0xffb8f36a), const Color(0xff162614)),
                                  onPressed: selecting ? null : pairBluetooth,
                                  icon: const Icon(Icons.bluetooth_connected),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('PAREAR'),
                                  ),
                                ),
                        ),
                        if (!c.connected) ...[
                          const SizedBox(height: 6),
                          SizedBox(
                            height: compact ? 34 : 40,
                            child: OutlinedButton(
                              onPressed: selecting ? null : (bluetooth ? selectDemo : c.pair),
                              child: FittedBox(
                                child: Text(bluetooth ? 'MODO DEMO' : 'PAREAR DEMO'),
                              ),
                            ),
                          ),
                        ],
                      ])),
                    ),
                  ]),
                ),
                const SizedBox(height: 5),
                Text(
                  c.error ?? 'Protocolo binario de inteiros (7 bytes: 0xAA 0x55 int16 X int16 Y XOR).',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.error == null ? muted : Colors.redAccent,
                    fontSize: compact ? 9 : 10,
                  ),
                ),
              ]),
            );
          }),
        ),
      );
    },
  );
}

Widget _panel(Widget child) => Container(
  padding: const EdgeInsets.all(10),
  decoration: BoxDecoration(
    color: const Color(0xff101e29),
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: const Color(0xff294351)),
  ),
  child: child,
);

Widget _heading(String title, String detail) => Row(children: [
  Expanded(
    child: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: .7),
    ),
  ),
  Text(detail, style: const TextStyle(color: muted, fontSize: 8, letterSpacing: .5)),
]);

Widget _status(String text, Color color) => Flexible(
  child: Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
    const SizedBox(width: 5),
    Flexible(
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.bold),
      ),
    ),
  ]),
);

Widget _metric(String label, String value) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(label, style: const TextStyle(color: muted, fontSize: 9)),
    Text(
      value,
      style: const TextStyle(
        color: Colors.white,
        fontFamily: 'monospace',
        fontWeight: FontWeight.bold,
        fontSize: 22,
      ),
    ),
  ],
);

ButtonStyle _button(Color background, Color foreground) => FilledButton.styleFrom(
  backgroundColor: background,
  foregroundColor: foreground,
  disabledBackgroundColor: const Color(0xff273742),
  disabledForegroundColor: const Color(0xff8da1aa),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
  textStyle: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: .5),
);