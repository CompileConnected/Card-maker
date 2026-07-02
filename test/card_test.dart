import 'package:card_engine/tilt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tilt clamps and recovers', () {
    expect(tilt(100, 50, 200, 100), (x: 0.0, y: 0.0));
    expect(tilt(-10, 120, 200, 100), (x: -1.0, y: 1.0));
    expect(tilt(1, 1, 0, 100), (x: 0.0, y: 0.0));
    expect(tilt(double.nan, 1, 200, 100), (x: 0.0, y: 0.0));
    expect(tilt(200, 0, 200, 100), (x: 1.0, y: -1.0));
  });
}
