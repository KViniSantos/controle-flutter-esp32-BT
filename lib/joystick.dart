import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

class Joystick extends StatefulWidget {
  const Joystick({super.key, required this.enabled, required this.x, required this.y, required this.onMove, required this.onRelease});
  final bool enabled;
  final double x, y;
  final void Function(double, double) onMove;
  final VoidCallback onRelease;
  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  int? pointer;
  void move(Offset local, double size) {
    final radius = size * .36;
    final delta = local - Offset(size / 2, size / 2);
    final distance = delta.distance;
    final p = distance > radius ? delta * (radius / distance) : delta;
    widget.onMove(p.dx / radius, -p.dy / radius);
  }
  @override
  void didUpdateWidget(covariant Joystick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) pointer = null;
  }
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final size = math.min(constraints.maxWidth, constraints.maxHeight);
    return Center(child: SizedBox.square(dimension: size, child: Listener(
      onPointerDown: (e) { if (widget.enabled && pointer == null) { pointer = e.pointer; move(e.localPosition, size); } },
      onPointerMove: (e) { if (e.pointer == pointer && widget.enabled) move(e.localPosition, size); },
      onPointerUp: (e) { if (e.pointer == pointer) { pointer = null; widget.onRelease(); } },
      onPointerCancel: (e) { if (e.pointer == pointer) { pointer = null; widget.onRelease(); } },
      child: CustomPaint(painter: _StickPainter(widget.x, widget.y, widget.enabled)),
    )));
  });
}

class _StickPainter extends CustomPainter {
  _StickPainter(this.x, this.y, this.enabled);
  final double x, y;
  final bool enabled;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    canvas.drawCircle(c, r * .97, Paint()..color = const Color(0xff182b39));
    canvas.drawCircle(c, r * .91, Paint()..color = const Color(0xff08131d));
    canvas.drawCircle(c, r * .80, Paint()..color = const Color(0xff274455)..style = PaintingStyle.stroke..strokeWidth = 1.5);
    final line = Paint()..color = const Color(0xff2a4d5b)..strokeWidth = 1;
    canvas.drawLine(c - Offset(r * .72, 0), c + Offset(r * .72, 0), line);
    canvas.drawLine(c - Offset(0, r * .72), c + Offset(0, r * .72), line);
    final knob = c + Offset(x, -y) * (r * .72);
    canvas.drawCircle(knob + const Offset(0, 5), r * .29, Paint()..color = Colors.black54..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    canvas.drawCircle(knob, r * .29, Paint()..color = enabled ? const Color(0xff44d9e8) : const Color(0xff526974));
    canvas.drawCircle(knob, r * .25, Paint()..color = const Color(0xff1b3947));
    canvas.drawCircle(knob, r * .18, Paint()..color = const Color(0xff294e5c));
  }
  @override
  bool shouldRepaint(covariant _StickPainter old) => x != old.x || y != old.y || enabled != old.enabled;
}
