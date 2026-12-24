import 'dart:math';

/// A point or direction. x to the mannequin's left, y up, z forward; metres.
class V3 {
  const V3(this.x, this.y, this.z);

  final double x, y, z;

  static const zero = V3(0, 0, 0), up = V3(0, 1, 0), forward = V3(0, 0, 1), left = V3(1, 0, 0);

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator -() => V3(-x, -y, -z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => sqrt(dot(this));

  V3 get unit {
    final l = length;
    return l < 1e-9 ? V3.up : this * (1 / l);
  }

  /// What is left of this direction once the part along [axis] (a unit vector) is removed.
  V3 across(V3 axis) {
    final r = this - axis * dot(axis);
    if (r.length > 1e-4) return r.unit;
    return (axis.y.abs() < 0.9 ? V3.up : V3.forward).cross(axis).unit;
  }

  /// The same place on the other side of the body.
  V3 get mirrored => V3(-x, y, z);
}

V3 mix(V3 a, V3 b, double t) => a + (b - a) * t;
double lerp(double a, double b, double t) => a + (b - a) * t;
double rad(double degrees) => degrees * pi / 180;

/// A rotation, by its three axes.
class M3 {
  const M3(this.x, this.y, this.z);

  final V3 x, y, z;

  static const identity = M3(V3.left, V3.up, V3.forward);

  /// Leaning forward by [a] radians: up goes towards forward.
  factory M3.pitch(double a) => M3(V3.left, V3(0, cos(a), sin(a)), V3(0, -sin(a), cos(a)));

  /// Turning to the left by [a].
  factory M3.yaw(double a) => M3(V3(cos(a), 0, -sin(a)), V3.up, V3(sin(a), 0, cos(a)));

  /// Tilting to the left by [a].
  factory M3.roll(double a) => M3(V3(cos(a), -sin(a), 0), V3(sin(a), cos(a), 0), V3.forward);

  /// Axis y along [y], z as close as possible to [z].
  factory M3.along(V3 y, V3 z) {
    final up = y.unit, front = z.across(up);
    return M3(up.cross(front), up, front);
  }

  V3 call(V3 v) => x * v.x + y * v.y + z * v.z;
  M3 operator *(M3 o) => M3(this(o.x), this(o.y), this(o.z));
}

/// A rotation and a place.
class Frame {
  const Frame(this.r, this.o);

  final M3 r;
  final V3 o;

  V3 call(V3 v) => r(v) + o;
}
