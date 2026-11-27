// Documentation Standard: Dartdoc
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// Joystick cartesiano digital que emite inteiros (x, y) em [-255, 255].
class Joystick extends StatefulWidget {
  const Joystick({
    super.key,
    required this.enabled,
    required this.x,
    required this.y,
    required this.onMove,
    required this.onRelease,
    this.deadzone = 0.08,
  });

  final bool enabled;
  final int x;
  final int y;
  final double deadzone;
  final void Function(int x, int y) onMove;
  final VoidCallback onRelease;

  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  int? _pointer;

  void _handleMove(Offset local, double size) {
    final radius = size * 0.36;
    final delta = local - Offset(size / 2, size / 2);
    final distance = delta.distance;
    final clamped = distance > radius ? delta * (radius / distance) : delta;
    final normMag = (clamped.distance / radius).clamp(0.0, 1.0);

    if (normMag <= widget.deadzone) {
      widget.onMove(0, 0);
      return;
    }

    // Reescalonamento continuo apos deadzone (elimina salto no centro)
    final scaled = (normMag - widget.deadzone) / (1.0 - widget.deadzone);
    final nx = (clamped.dx / clamped.distance) * scaled;
    final ny = (-clamped.dy / clamped.distance) * scaled; // CIMA = +255

    final ix = (nx * 255.0).round().clamp(-255, 255);
    final iy = (ny * 255.0).round().clamp(-255, 255);
    widget.onMove(ix, iy);
  }

  @override
  void didUpdateWidget(covariant Joystick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _pointer = null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final size = math.min(constraints.maxWidth, constraints.maxHeight);
    return Center(
      child: SizedBox.square(
        dimension: size,
        child: Listener(
          onPointerDown: (e) {
            if (widget.enabled && _pointer == null) {
              _pointer = e.pointer;
              _handleMove(e.localPosition, size);
            }
          },
          onPointerMove: (e) {
            if (e.pointer == _pointer && widget.enabled) {
              _handleMove(e.localPosition, size);
            }
          },
          onPointerUp: (e) {
            if (e.pointer == _pointer) {
              _pointer = null;
              widget.onRelease();
            }
          },
          onPointerCancel: (e) {
            if (e.pointer == _pointer) {
              _pointer = null;
              widget.onRelease();
            }
          },
          child: CustomPaint(
            painter: _StickPainter(widget.x / 255.0, widget.y / 255.0, widget.enabled),
          ),
        ),
      ),
    );
  });
}

class _StickPainter extends CustomPainter {
  _StickPainter(this.nx, this.ny, this.enabled);

  final double nx;
  final double ny;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r * .97, Paint()..color = const Color(0xff182b39));
    canvas.drawCircle(c, r * .91, Paint()..color = const Color(0xff08131d));
    canvas.drawCircle(
      c,
      r * .80,
      Paint()
        ..color = const Color(0xff274455)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final line = Paint()
      ..color = const Color(0xff2a4d5b)
      ..strokeWidth = 1;
    canvas.drawLine(c - Offset(r * .72, 0), c + Offset(r * .72, 0), line);
    canvas.drawLine(c - Offset(0, r * .72), c + Offset(0, r * .72), line);

    final knob = c + Offset(nx, -ny) * (r * .72);
    canvas.drawCircle(
      knob + const Offset(0, 5),
      r * .29,
      Paint()
        ..color = Colors.black54
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawCircle(
      knob,
      r * .29,
      Paint()..color = enabled ? const Color(0xff44d9e8) : const Color(0xff526974),
    );
    canvas.drawCircle(knob, r * .25, Paint()..color = const Color(0xff1b3947));
    canvas.drawCircle(knob, r * .18, Paint()..color = const Color(0xff294e5c));
  }

  @override
  bool shouldRepaint(covariant _StickPainter old) =>
      nx != old.nx || ny != old.ny || enabled != old.enabled;
}