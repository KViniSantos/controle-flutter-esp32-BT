// Documentation Standard: Dartdoc
import 'dart:typed_data';

abstract final class RobotProtocol {
  static const int sync0 = 0xAA;
  static const int sync1 = 0x55;
  static const int frameLength = 7;

  static const int axisMin = -255;
  static const int axisMax = 255;

  static const int opcodeUnpair = 1001;
  static const int opcodeBrake = 1003;

  static Uint8List encodePair(int x, int y) {
    final data = ByteData(frameLength);
    data.setUint8(0, sync0);
    data.setUint8(1, sync1);
    data.setInt16(2, x, Endian.little);
    data.setInt16(4, y, Endian.little);

    final bytes = data.buffer.asUint8List();
    bytes[6] = bytes[2] ^ bytes[3] ^ bytes[4] ^ bytes[5];
    return bytes;
  }

  static Uint8List encodeVector(int x, int y) =>
      encodePair(x.clamp(axisMin, axisMax), y.clamp(axisMin, axisMax));

  static Uint8List encodeBrake() => encodePair(opcodeBrake, opcodeBrake);

  static Uint8List encodeUnpair() => encodePair(opcodeUnpair, opcodeUnpair);
}