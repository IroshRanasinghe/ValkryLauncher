import 'dart:ui';

/// A wheel on the driver's own car photo: the edge of its rim. [x] and
/// [radius] are shares of the photo's width, [y] of its height, so they fit
/// at any size.
class PhotoWheel {
  const PhotoWheel(this.x, this.y, this.radius);
  final double x, y, radius;

  static const minRadius = 0.015, maxRadius = 0.2;

  Offset centerIn(Size photo) => Offset(x * photo.width, y * photo.height);
  double radiusIn(Size photo) => radius * photo.width;

  /// Moved and resized, kept on the photo and at a sensible size.
  PhotoWheel changed({double dx = 0, double dy = 0, double grow = 0}) =>
      PhotoWheel(
        (x + dx).clamp(0.0, 1.0),
        (y + dy).clamp(0.0, 1.0),
        (radius + grow).clamp(minRadius, maxRadius),
      );

  @override
  bool operator ==(Object other) =>
      other is PhotoWheel &&
      other.x == x &&
      other.y == y &&
      other.radius == radius;

  @override
  int get hashCode => Object.hash(x, y, radius);
}

/// Both wheels of the car on the photo.
class CarWheels {
  const CarWheels(this.left, this.right);

  /// As seen on the photo before it is flipped.
  final PhotoWheel left, right;

  /// Where the wheels of most side photos are: a start for the driver.
  static const guess = CarWheels(
    PhotoWheel(0.19, 0.78, 0.057),
    PhotoWheel(0.81, 0.78, 0.057),
  );

  List<PhotoWheel> get both => [left, right];

  List<String> toList() => [
    for (final w in both) ...['${w.x}', '${w.y}', '${w.radius}'],
  ];

  /// Null when [list] isn't two wheels.
  static CarWheels? fromList(List<String>? list) {
    if (list == null || list.length != 6) return null;
    final v = [for (final s in list) double.tryParse(s)];
    if (v.any((n) => n == null || !n.isFinite)) return null;
    PhotoWheel at(int i) =>
        PhotoWheel(v[i]!, v[i + 1]!, v[i + 2]!).changed(); // keeps it in range
    return CarWheels(at(0), at(3));
  }

  @override
  bool operator ==(Object other) =>
      other is CarWheels && other.left == left && other.right == right;

  @override
  int get hashCode => Object.hash(left, right);
}
