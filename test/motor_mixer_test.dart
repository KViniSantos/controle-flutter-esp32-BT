import 'package:flutter_test/flutter_test.dart';
import 'package:estoura_balao_controller/motor_mixer.dart';

void main() {
  test('deadzone stops both motors', () {
    expect(mixMotors(.02, .02, 180), (left: 0, right: 0));
  });
  test('forward and reverse respect selected maximum', () {
    expect(mixMotors(0, 1, 180), (left: 180, right: 180));
    expect(mixMotors(0, -1, 180), (left: -180, right: -180));
  });
  test('mix normalizes diagonal and preserves ratio', () {
    expect(mixMotors(.5, 1, 180), (left: 180, right: 60));
    expect(mixMotors(-.5, 1, 180), (left: 60, right: 180));
  });
}
