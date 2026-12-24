import 'dart:math';
import 'dart:ui';

import 'body.dart';
import 'pose.dart';
import 'props.dart';
import 'space.dart';
import 'stage.dart';

/// A sentence in English and in French.
typedef Say = (String, String);

/// What can go wrong. Each movement knows how to show the ones it lists.
enum Flaw { half, rush, roundBack, arch, swing, shrug, flare, elbows, kneesIn, heels, sag, drift, neck, wrists, lock }

/// Where to look when something goes wrong.
enum Spot { hands, elbows, shoulders, neck, back, hips, knees, feet }

class Mistake {
  const Mistake(this.flaw, this.spot, this.title, this.fix);

  final Flaw flaw;
  final Spot spot;
  final Say title, fix;
}

/// One instant to draw: how far into the movement, what goes wrong, and the plates on the bar.
class Take {
  const Take(this.t, {this.flaw, this.plates});

  final double t;
  final Flaw? flaw;

  /// For one side, heaviest first. The movement has its own usual load when null.
  final List<double>? plates;

  double at(double a, double b) => a + (b - a) * t;
  V3 move(V3 a, V3 b) => mix(a, b, t);

  /// [amount] when showing that mistake, nothing otherwise.
  double by(Flaw f, double amount) => f == flaw ? amount : 0;
}

/// Progress of one part of a movement, running from [from] to [to], with a soft start and end.
double part(double t, double from, double to) {
  final x = ((t - from) / (to - from)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

class Move {
  Move(
    this.slug, {
    required this.act,
    required this.works,
    this.helps = const [],
    this.yaw = 40,
    this.pitch = 9,
    this.lowerFirst = false,
    this.near = 0,
    this.speed = 1,
    this.zoom = 1,
    this.focus,
    this.bar = false,
    this.plates = const [20],
    this.names,
    this.path = true,
    required this.setup,
    required this.go,
    required this.back,
    required this.wrong,
  });

  final String slug;
  final Shot Function(Take k) act;
  final List<Region> works, helps;

  /// Best angle to understand the movement.
  final double yaw, pitch;

  /// True when the first half is the easy one: down in a squat, down in a bench press.
  final bool lowerFirst;

  /// 1 or -1 when only one side works.
  final int near;

  final double speed, zoom;
  final V3? focus;

  /// Loaded with plates: the picture can show the weight you are about to lift.
  final bool bar;

  /// Plates on each side when nobody's weight is known.
  final List<double> plates;

  /// What the two halves are called, when up and down or effort and return do not fit.
  final (Say, Say)? names;

  /// Whether to draw the path of the hands.
  final bool path;

  final Say setup, go, back;
  final List<Mistake> wrong;

  Shot shot(Take k) => act(Take(k.flaw == Flaw.half ? k.t * (lowerFirst ? 0.45 : 0.5) : k.t, flaw: k.flaw, plates: k.plates ?? plates));

  Say get firstName => names?.$1 ?? (lowerFirst ? const ('On the way down', 'À la descente') : const ('The effort', 'L\'effort'));
  Say get secondName => names?.$2 ?? (lowerFirst ? const ('On the way up', 'À la remontée') : const ('The way back', 'Le retour'));

  // One repetition: the effort takes about a second, the way back is slower.
  double get _first => (lowerFirst ? 1.9 : 1.1) / speed;
  double get _second => (lowerFirst ? 1.1 : 1.9) / speed;
  static const _pause = 0.35;

  double secondHalf(Flaw? flaw) => flaw == Flaw.rush && !lowerFirst ? _second * 0.24 : _second;
  double firstHalf(Flaw? flaw) => flaw == Flaw.rush && lowerFirst ? _first * 0.24 : _first;

  /// Seconds for one repetition.
  double cycle([Flaw? flaw]) => firstHalf(flaw) + secondHalf(flaw) + 2 * _pause;

  /// How far into the movement after [seconds], from 0 (start) to 1 (other end).
  double progress(double seconds, [Flaw? flaw]) {
    final first = firstHalf(flaw), second = secondHalf(flaw);
    var s = seconds % cycle(flaw);
    if (s < _pause) return 0;
    s -= _pause;
    if (s < first) return part(s, 0, first);
    s -= first;
    if (s < _pause) return 1;
    return 1 - part(s - _pause, 0, second);
  }

  /// Which half of the repetition [seconds] falls in: 0 for the first, 1 for the way back.
  int half(double seconds, [Flaw? flaw]) => seconds % cycle(flaw) < _pause + firstHalf(flaw) + _pause * 0.5 ? 0 : 1;

  Map<Region, (int, double)> get glow => {for (final r in helps) r: (Paints.helping, 0.85), for (final r in works) r: (Paints.working, 1)};

  /// The outline of the whole movement, to frame it from any side.
  late final List<V3> _outline = [
    for (final t in const [0.0, 0.35, 0.7, 1.0]) ..._extent(shot(Take(t))),
  ];

  /// The same with the mistakes, which may reach further.
  late final List<V3> _wide = [
    ..._outline,
    for (final m in wrong)
      for (final t in const [0.0, 0.5, 1.0]) ..._extent(shot(Take(t, flaw: m.flaw))),
  ];

  static Iterable<V3> _extent(Shot s) sync* {
    final p = s.pose;
    yield p.head(const V3(0, 0.25, 0.02));
    yield p.head(const V3(0, 0.12, 0.13));
    yield p.head(const V3(0, 0.12, -0.12));
    yield p.pelvis(const V3(0, 0, -0.12));
    yield p.chest(const V3(0, 0.1, -0.13));
    for (final side in const [0, 1]) {
      yield p.limbs[side].elbow;
      yield p.limbs[side].hand(const V3(0, -0.12, 0));
      yield p.legFrames[side].knee;
      yield p.legFrames[side].foot(const V3(0, -0.08, -0.07));
      yield p.legFrames[side].foot(const V3(0, -0.08, 0.20));
    }
    yield* s.gear.outline;
  }

  /// Fits the movement in a picture of proportions [aspect] (width over height), seen from [yaw].
  Camera camera({double? yaw, double? pitch, double aspect = 1, bool wide = false}) {
    final y = yaw ?? this.yaw, p = pitch ?? this.pitch;
    final f = V3(sin(rad(y)) * cos(rad(p)), sin(rad(p)), cos(rad(y)) * cos(rad(p)));
    final r = V3.up.cross(f).unit, u = f.cross(r);
    var (left, right, low, high, near, far) = (1e9, -1e9, 1e9, -1e9, -1e9, 1e9);
    for (final q in wide ? _wide : _outline) {
      final a = q.dot(r), b = q.dot(u), c = q.dot(f);
      left = min(left, a);
      right = max(right, a);
      low = min(low, b);
      high = max(high, b);
      near = max(near, c);
      far = min(far, c);
    }
    final depth = (near + far) / 2;
    final centre = r * ((left + right) / 2) + u * ((low + high) / 2) + f * depth;
    final half = max((right - left) / 2 / max(aspect, 1), (high - low) / 2 * min(aspect, 1)) + 0.05;
    return Camera(yaw: y, pitch: p, centre: focus ?? centre, reach: half * 1.05 / zoom);
  }

  /// Where to look for a mistake.
  List<V3> look(Spot spot, Pose p) {
    List<V3> both(V3 Function(int i) at) => [if (near >= 0) at(0), if (near <= 0) at(1)];
    return switch (spot) {
      Spot.hands => both((i) => p.limbs[i].hand(const V3(0, -0.075, 0))),
      Spot.elbows => both((i) => p.limbs[i].elbow),
      Spot.shoulders => both((i) => p.shoulder(i == 0 ? 1 : -1)),
      Spot.neck => [p.head(const V3(0, 0.02, 0))],
      Spot.back => [p.abdomen(const V3(0, 0.08, -0.05))],
      Spot.hips => [p.hip],
      Spot.knees => both((i) => p.legFrames[i].knee),
      Spot.feet => both((i) => p.legFrames[i].foot(const V3(0, -0.05, -0.02))),
    };
  }

  /// Path of the hands over the movement, or of the feet when the legs do the work.
  List<List<V3>> trace(Flaw? flaw) => [
        for (final i in [if (near >= 0) 0, if (near <= 0) 1])
          [for (var s = 0; s <= 12; s++) shot(Take(s / 12, flaw: flaw)).pose.limbs[i].hand(const V3(0, -0.075, 0))],
      ];
}

/// Colour of the ring on a mistake: the red plate, stop and look.
const wrongColour = Color(0xFFF0484D);
