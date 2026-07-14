import 'package:card_engine/pendulum.dart';
import 'package:test/test.dart';

void main() {
  test('release swings and settles deterministically', () {
    final a = Pendulum()..pull(.7);
    final b = Pendulum()..pull(.7);
    for (var i = 0; i < 1400; i++) {
      a.advance(1 / 120);
      b.advance(1 / 120);
    }
    expect(a.isResting, isTrue);
    expect(a.angle, b.angle);
    expect(a.velocity, b.velocity);
  });
  test('bounded input, long frame and reset recover safely', () {
    final p = Pendulum()..pull(100);
    expect(p.angle.abs(), lessThanOrEqualTo(Pendulum.maxAngle));
    p.advance(20);
    expect(p.angle.isFinite && p.velocity.isFinite, isTrue);
    p.reset();
    expect(p.isResting, isTrue);
  });
  test('impulse produces motion and cancellation can reset', () {
    final p = Pendulum()..impulse(1.5);
    p.advance(.05);
    expect(p.angle, isNot(0));
    p.reset();
    expect(p.isResting, isTrue);
  });
}
