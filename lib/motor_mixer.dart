import 'dart:math' as math;

/// x is right-positive; y is forward-positive. Inputs are normalized.
({int left, int right}) mixMotors(double x, double y, int maxSpeed,
    {double deadzone = .08}) {
  x = x.clamp(-1.0, 1.0);
  y = y.clamp(-1.0, 1.0);
  if (math.sqrt(x * x + y * y) < deadzone) return (left: 0, right: 0);
  final left = y + x;
  final right = y - x;
  final divisor = math.max(1.0, math.max(left.abs(), right.abs()));
  final limit = maxSpeed.clamp(0, 255);
  return (left: (left / divisor * limit).round(), right: (right / divisor * limit).round());
}
