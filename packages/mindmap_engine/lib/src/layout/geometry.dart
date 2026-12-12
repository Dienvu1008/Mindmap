import 'dart:math' as math;

/// A point in map coordinates (logical pixels, y down).
final class Point2 {
  const Point2(this.x, this.y);
  static const zero = Point2(0, 0);
  final double x;
  final double y;
  Point2 operator +(Point2 o) => Point2(x + o.x, y + o.y);
  Point2 operator -(Point2 o) => Point2(x - o.x, y - o.y);
  Point2 scale(double f) => Point2(x * f, y * f);
  double distanceTo(Point2 o) => math.sqrt((x - o.x) * (x - o.x) + (y - o.y) * (y - o.y));
  @override
  bool operator ==(Object other) => other is Point2 && other.x == x && other.y == y;
  @override
  int get hashCode => Object.hash(x, y);
  @override
  String toString() => 'Point2(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)})';
}

final class Size2 {
  const Size2(this.width, this.height);
  final double width;
  final double height;
  @override
  bool operator ==(Object other) => other is Size2 && other.width == width && other.height == height;
  @override
  int get hashCode => Object.hash(width, height);
  @override
  String toString() => 'Size2(${width.toStringAsFixed(1)}, ${height.toStringAsFixed(1)})';
}

/// An axis-aligned rectangle.
final class Rect2 {
  const Rect2(this.left, this.top, this.width, this.height);
  factory Rect2.fromCenter(Point2 c, Size2 s) => Rect2(c.x - s.width / 2, c.y - s.height / 2, s.width, s.height);
  factory Rect2.fromLTRB(double l, double t, double r, double b) => Rect2(l, t, r - l, b - t);
  static const zero = Rect2(0, 0, 0, 0);

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  Point2 get center => Point2(left + width / 2, top + height / 2);
  Point2 get centerLeft => Point2(left, top + height / 2);
  Point2 get centerRight => Point2(right, top + height / 2);
  Point2 get topCenter => Point2(left + width / 2, top);
  Point2 get bottomCenter => Point2(left + width / 2, bottom);
  Size2 get size => Size2(width, height);

  bool contains(Point2 p) => p.x >= left && p.x <= right && p.y >= top && p.y <= bottom;

  /// Whether the two share any area (touching edges do not count).
  bool overlaps(Rect2 o) => left < o.right && o.left < right && top < o.bottom && o.top < bottom;

  Rect2 union(Rect2 o) => Rect2.fromLTRB(math.min(left, o.left), math.min(top, o.top), math.max(right, o.right), math.max(bottom, o.bottom));
  Rect2 inflate(double d) => Rect2(left - d, top - d, width + 2 * d, height + 2 * d);
  Rect2 shift(Point2 d) => Rect2(left + d.x, top + d.y, width, height);

  @override
  bool operator ==(Object other) =>
      other is Rect2 && other.left == left && other.top == top && other.width == width && other.height == height;
  @override
  int get hashCode => Object.hash(left, top, width, height);
  @override
  String toString() =>
      'Rect2(${left.toStringAsFixed(1)}, ${top.toStringAsFixed(1)}, ${width.toStringAsFixed(1)} x ${height.toStringAsFixed(1)})';
}
