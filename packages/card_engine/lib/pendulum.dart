import 'dart:math' as math;

/// Deterministic damped swing state. Angles are radians, inputs are bounded.
class Pendulum {
  Pendulum({this.angle = 0, this.velocity = 0});

  double angle;
  double velocity;
  static const maxAngle = .62;

  void pull(double normalizedDelta) {
    angle = (angle + normalizedDelta.clamp(-1.2, 1.2) * .72).clamp(
      -maxAngle,
      maxAngle,
    );
    velocity = (velocity + normalizedDelta.clamp(-1.2, 1.2) * 1.8).clamp(
      -2.8,
      2.8,
    );
  }

  void impulse(double value) {
    velocity = (velocity + value.clamp(-2.8, 2.8)).clamp(-3.6, 3.6);
  }

  /// Integrates supplied elapsed time with substeps, avoiding long-frame jumps.
  void advance(double elapsedSeconds) {
    final duration = elapsedSeconds.clamp(0.0, .20);
    final steps = math.max(1, (duration / .01).ceil());
    final dt = duration / steps;
    for (var i = 0; i < steps; i++) {
      velocity += (-12.5 * math.sin(angle) - 2.6 * velocity) * dt;
      angle = (angle + velocity * dt).clamp(-maxAngle, maxAngle);
    }
    if (angle.abs() < .0015 && velocity.abs() < .008) {
      angle = 0;
      velocity = 0;
    }
  }

  bool get isResting => angle == 0 && velocity == 0;
  void reset() {
    angle = 0;
    velocity = 0;
  }
}
