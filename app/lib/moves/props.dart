import 'dart:math';
import 'dart:typed_data';

import 'space.dart';

/// Colours of the gym, lit by the stage.
abstract final class Paints {
  static const skin = 0xE6EAED, shorts = 0x3E4A53, shoe = 0x2E383F, sole = 0xE9EDEF;
  static const steel = 0xB9C4CB, dark = 0x707D86, frame = 0x55626B, pad = 0x3A454D, rubber = 0x2F383E, iron = 0x4A555D;
  static const working = 0x2A66F0, helping = 0x8FB4FA, yellow = 0xFFC21A;

  /// Competition plate colours.
  static int plate(double kg) => switch (kg) { >= 25 => 0xD8393E, >= 20 => 0x2F66DD, >= 15 => 0xE9B21C, >= 10 => 0x23A062, >= 5 => 0xE9EDEF, >= 2.5 => 0xD8393E, _ => 0x9AA6AE };
  static double plateRadius(double kg) => switch (kg) { >= 20 => 0.215, >= 15 => 0.19, >= 10 => 0.16, >= 5 => 0.12, >= 2.5 => 0.095, _ => 0.075 };
}

enum Shape { box, rod, ball, disc }

/// A solid shape. Surfaces are cut into small tiles so that they sort correctly against the body.
class Solid {
  Solid._(this.shape, this.measures, this.points, this.normals, this.triangles);

  final Shape shape;

  /// What it was made from: width, height, depth and rounding of a box; radius and thickness of a disc.
  final List<double> measures;

  final Float32List points, normals;
  final Uint16List triangles;

  /// A flat disc around y.
  bool get plate => shape == Shape.disc;

  /// How far it reaches from its centre.
  late final double size = points.fold(0.0, (most, p) => max(most, p.abs()));

  static final _boxes = <(double, double, double, double), Solid>{};
  static final _rods = <(int, int), Solid>{};
  static final _discs = <(double, double), Solid>{};

  static List<double> _ticks(double half, double r, double tile) {
    final inner = half - r, n = max(1, (2 * inner / tile).ceil());
    return [-half, -half + r * 0.3, for (var i = 0; i <= n; i++) -inner + 2 * inner * i / n, half - r * 0.3, half];
  }

  /// A box with rounded edges, centred.
  factory Solid.box(double w, double h, double d, {double round = 0.012}) => _boxes[(w, h, d, round)] ??= () {
        final half = [w / 2, h / 2, d / 2];
        final r = min(round, half.reduce(min) * 0.98);
        final p = <double>[], n = <double>[], t = <int>[];
        for (var axis = 0; axis < 3; axis++) {
          final u = (axis + 1) % 3, v = (axis + 2) % 3;
          final us = _ticks(half[u], r, 0.075), vs = _ticks(half[v], r, 0.075);
          for (final side in [1, -1]) {
            final base = p.length ~/ 3;
            for (final a in us) {
              for (final b in vs) {
                final q = [0.0, 0.0, 0.0]..[axis] = side * half[axis]..[u] = a..[v] = b;
                final c = [for (var i = 0; i < 3; i++) q[i].clamp(-half[i] + r, half[i] - r)];
                final m = V3(q[0] - c[0], q[1] - c[1], q[2] - c[2]).unit;
                p.addAll([c[0] + m.x * r, c[1] + m.y * r, c[2] + m.z * r]);
                n.addAll([m.x, m.y, m.z]);
              }
            }
            for (var i = 0; i < us.length - 1; i++) {
              for (var j = 0; j < vs.length - 1; j++) {
                final a = base + i * vs.length + j, b = a + vs.length;
                t.addAll(side > 0 ? [a, b, b + 1, a, b + 1, a + 1] : [a, b + 1, b, a, a + 1, b + 1]);
              }
            }
          }
        }
        return Solid._(Shape.box, [w, h, d, round], Float32List.fromList(p), Float32List.fromList(n), Uint16List.fromList(t));
      }();

  /// A tube of radius 1 and length 1 along y, from the origin. Stretched when drawn.
  factory Solid.rod(int around, int along) => _rods[(around, along)] ??= () {
        final p = <double>[], n = <double>[], t = <int>[];
        for (var j = 0; j <= along; j++) {
          for (var i = 0; i < around; i++) {
            final a = 2 * pi * i / around;
            p.addAll([cos(a), j / along, sin(a)]);
            n.addAll([cos(a), 0, sin(a)]);
          }
        }
        for (var j = 0; j < along; j++) {
          for (var i = 0; i < around; i++) {
            final a = j * around + i, b = j * around + (i + 1) % around;
            t.addAll([a, a + around, b + around, a, b + around, b]);
          }
        }
        for (final (y, s) in [(0.0, -1.0), (1.0, 1.0)]) {
          final base = p.length ~/ 3;
          p.addAll([0, y, 0]);
          n.addAll([0, s, 0]);
          for (var i = 0; i < around; i++) {
            final a = 2 * pi * i / around;
            p.addAll([cos(a), y, sin(a)]);
            n.addAll([0, s, 0]);
          }
          for (var i = 0; i < around; i++) {
            final a = base + 1 + i, b = base + 1 + (i + 1) % around;
            t.addAll(s > 0 ? [base, b, a] : [base, a, b]);
          }
        }
        return Solid._(Shape.rod, const [], Float32List.fromList(p), Float32List.fromList(n), Uint16List.fromList(t));
      }();

  static Solid? _ball;

  /// A sphere of radius 1.
  factory Solid.ball() => _ball ??= () {
        const around = 20, high = 12;
        final p = <double>[], t = <int>[];
        for (var j = 0; j <= high; j++) {
          for (var i = 0; i < around; i++) {
            final a = 2 * pi * i / around, b = pi * j / high;
            p.addAll([sin(b) * cos(a), cos(b), sin(b) * sin(a)]);
          }
        }
        for (var j = 0; j < high; j++) {
          for (var i = 0; i < around; i++) {
            final a = j * around + i, b = j * around + (i + 1) % around;
            t.addAll([a, b, b + around, a, b + around, a + around]);
          }
        }
        return Solid._(Shape.ball, const [], Float32List.fromList(p), Float32List.fromList(p), Uint16List.fromList(t));
      }();

  /// A weight plate around y, centred.
  factory Solid.disc(double radius, double thickness) => _discs[(radius, thickness)] ??= () {
        const around = 30;
        final h = thickness / 2, edge = min(0.008, h * 0.6);
        // Profile from the hub of one face, around the rim, to the hub of the other: (radius, height, normal out, normal up).
        final face = [0.0, 0.30, 0.55, 0.80];
        final profile = <(double, double, double, double)>[
          for (final f in face) (f * radius, h, 0, 1),
          (radius - edge, h, 0.2, 0.98), (radius, h - edge, 0.98, 0.2), (radius, -h + edge, 0.98, -0.2), (radius - edge, -h, 0.2, -0.98),
          for (final f in face.reversed) (f * radius, -h, 0, -1),
        ];
        final p = <double>[], n = <double>[], t = <int>[];
        for (final (r, y, o, u) in profile) {
          for (var i = 0; i < around; i++) {
            final a = 2 * pi * i / around;
            p.addAll([r * cos(a), y, r * sin(a)]);
            n.addAll([o * cos(a), u, o * sin(a)]);
          }
        }
        for (var j = 0; j < profile.length - 1; j++) {
          for (var i = 0; i < around; i++) {
            final a = j * around + i, b = j * around + (i + 1) % around;
            t.addAll([a, b, b + around, a, b + around, a + around]);
          }
        }
        return Solid._(Shape.disc, [radius, thickness], Float32List.fromList(p), Float32List.fromList(n), Uint16List.fromList(t));
      }();
}

/// [kg] is printed on weight plates; 0 on everything else.
typedef Prop = ({Solid solid, Frame at, V3 scale, int colour, double kg});

/// The equipment around the mannequin at one instant.
class Gear {
  final items = <Prop>[];

  /// Points that must stay in the picture: plates and dumbbells, not the whole machine.
  final outline = <V3>[];

  /// Part way from the equipment of one shot to that of another, when they hold the same things.
  static Gear between(Gear a, Gear b, double t) {
    if (a.items.length != b.items.length) return b;
    final out = Gear();
    for (var i = 0; i < b.items.length; i++) {
      final p = a.items[i], q = b.items[i];
      out.items.add((solid: q.solid, at: Frame(M3.between(p.at.r, q.at.r, t), mix(p.at.o, q.at.o, t)), scale: mix(p.scale, q.scale, t), colour: q.colour, kg: q.kg));
    }
    return out;
  }

  void add(Solid solid, V3 at, int colour, {M3 r = M3.identity, V3 scale = const V3(1, 1, 1), double kg = 0}) =>
      items.add((solid: solid, at: Frame(r, at), scale: scale, colour: colour, kg: kg));

  void box(V3 centre, double w, double h, double d, int colour, {M3 r = M3.identity, double round = 0.012}) => add(Solid.box(w, h, d, round: round), centre, colour, r: r);

  void rod(V3 a, V3 b, double radius, int colour, {int around = 10}) {
    final line = b - a, length = line.length;
    if (length < 1e-4) return;
    add(Solid.rod(around, max(1, (length / 0.09).ceil().clamp(1, 26))), a, colour, r: M3.along(line, line.y.abs() > 0.9 * length ? V3.forward : V3.up), scale: V3(radius, length, radius));
  }

  void disc(V3 centre, V3 axis, double radius, double thickness, int colour, {double kg = 0}) =>
      add(Solid.disc(radius, thickness), centre, colour, kg: kg, r: M3.along(axis, axis.y.abs() > 0.9 ? V3.forward : V3.up));

  void cable(V3 a, V3 b) => rod(a, b, 0.006, Paints.steel, around: 6);

  /// A bar with its plates. [plates] are for one side, heaviest first.
  void barbell(V3 centre, {V3 axis = V3.left, List<double> plates = const [20], double length = 2.0, double inside = 0.62}) {
    final a = axis.unit;
    rod(centre - a * (length / 2), centre + a * (length / 2), 0.0145, Paints.steel);
    for (final s in [1.0, -1.0]) {
      rod(centre + a * (s * inside), centre + a * (s * length / 2), 0.025, Paints.steel);
      disc(centre + a * (s * (inside - 0.008)), a, 0.040, 0.022, Paints.dark);
      var x = inside + 0.008;
      for (final kg in plates.take(5)) {
        final thick = kg >= 15 ? 0.046 : kg >= 5 ? 0.034 : 0.024;
        x += thick / 2;
        disc(centre + a * (s * x), a, Paints.plateRadius(kg), thick, Paints.plate(kg), kg: kg);
        disc(centre + a * (s * x), a, 0.045, thick + 0.016, Paints.steel);
        final r = Paints.plateRadius(kg);
        outline.addAll([for (final d in [V3(0, r, 0), V3(0, -r, 0), V3(0, 0, r), V3(0, 0, -r)]) centre + a * (s * x) + d.across(a) * r]);
        x += thick / 2 + 0.004;
      }
    }
  }

  void dumbbell(V3 centre, V3 axis, {double size = 1}) {
    final a = axis.unit;
    outline.addAll([centre + a * (0.13 * size), centre - a * (0.13 * size)]);
    rod(centre - a * 0.075, centre + a * 0.075, 0.015, Paints.steel);
    for (final s in [1.0, -1.0]) {
      disc(centre + a * (s * (0.075 + 0.030 * size)), a, 0.058 * size, 0.062 * size, Paints.iron);
      disc(centre + a * (s * (0.075 + 0.030 * size)), a, 0.026 * size, 0.066 * size, Paints.steel);
    }
  }

  void kettlebell(V3 grip, V3 down) {
    final d = down.unit, side = V3.left.across(d);
    rod(grip - side * 0.055, grip + side * 0.055, 0.016, Paints.iron);
    for (final s in [1.0, -1.0]) {
      rod(grip + side * (s * 0.055), grip + side * (s * 0.070) + d * 0.075, 0.016, Paints.iron);
    }
    final c = grip + d * 0.165;
    add(Solid.ball(), c, Paints.iron, scale: const V3(0.100, 0.100, 0.100));
    disc(c + d * 0.088, d, 0.055, 0.022, Paints.iron);
    outline.addAll([c + d * 0.1, c + V3.forward * 0.1]);
  }

  /// A padded board: [from] and [to] are the middle of its short edges, on the surface the body touches.
  void pad(V3 from, V3 to, V3 facing, {double width = 0.28, double thickness = 0.07, int colour = Paints.pad}) {
    final line = to - from, up = facing.across(line.unit);
    box((from + to) * 0.5 - up * (thickness / 2), width, line.length, thickness, colour, r: M3.along(line, up), round: 0.022);
  }

  void legs(V3 top, {double spread = 0.22, int colour = Paints.frame}) {
    rod(top, V3(top.x, 0.03, top.z), 0.025, colour);
    box(V3(top.x, 0.02, top.z), spread * 2, 0.04, 0.06, colour);
  }

  /// A cable column with a pulley at [pulley]. The column stands [back] behind it (along z).
  void column(V3 pulley, {double back = 0.12, double height = 2.1}) {
    final z = pulley.z + back;
    box(V3(pulley.x, height / 2, z + back.sign * 0.05), 0.10, height, 0.08, Paints.frame);
    box(V3(pulley.x, 0.025, z), 0.5, 0.05, 0.36, Paints.frame);
    rod(pulley, V3(pulley.x, pulley.y, z), 0.014, Paints.dark);
    disc(pulley, V3.left, 0.045, 0.024, Paints.dark);
  }
}
