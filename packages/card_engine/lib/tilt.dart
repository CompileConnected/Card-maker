({double x, double y}) tilt(double x, double y, double width, double height) {
  if (!x.isFinite ||
      !y.isFinite ||
      !width.isFinite ||
      !height.isFinite ||
      width <= 0 ||
      height <= 0) {
    return (x: 0.0, y: 0.0);
  }
  double axis(double value, double size) =>
      (2 * (value / size) - 1).clamp(-1.0, 1.0).toDouble();
  return (x: axis(x, width), y: axis(y, height));
}
