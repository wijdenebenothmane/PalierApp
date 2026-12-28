import 'dart:math';

import 'body.dart';
import 'pose.dart';
import 'space.dart';

/// Joints of the skin. The body file lists its joints in this order: the middle ones, then the left side, then the right.
enum Middle { pelvis, abdomen, chest, ribs, neck, head }

/// [shoulder], [elbow], [hip] and [knee] follow half of the bend, so that the skin folds instead of collapsing; [fore] to
/// [wrist] share the twist of the forearm. The last ones are muscles, which swell.
enum Side { clavicle, shoulder, upper, elbow, fore, twist, wrist, hand, hip, thigh, knee, shin, foot, toes, pec, delt, biceps, triceps, lat, glute, quad, ham, calf }

/// Thumb, index, middle, ring and little finger, three joints each. They come after [Side] on each side.
const fingerJoints = 15;

/// Where the joints of the skin are, for one pose.
class Figure {
  Figure._(this.middle, this.sides, this.open);

  final List<Bone3> middle;

  /// Left, then right, by [Side].
  final List<List<Bone3>> sides;
  final List<bool> open;

  /// How the body was sculpted: standing, arms and legs slightly open. Every joint moves relative to this.
  static final rest = standing(usualBuild);

  /// The same with another [build].
  static Figure standing(Build build) => _standing[build] ??= () {
    final p = Pose(hip: const V3(0, 0.95, 0), build: build);
    V3 step(V3 from, V3 way, double length) => from + way.unit * length;
    final elbow = step(p.shoulder(1), const V3(0.107, -0.239, -0.005), upperArmLength);
    final wrist = step(elbow, const V3(0.087, -0.216, 0.072), forearmLength);
    const palm = V3(0.048, -0.0715, 0.047);
    p.arms = Arm(step(wrist, palm, gripLength), elbow: elbow - (p.shoulder(1) + wrist) * 0.5, thumb: const V3(0.04, 0.27, 0.96), hand: palm, open: true);
    final knee = step(p.hipJoint(1), const V3(0.043, -0.404, -0.012), thighLength);
    final ankle = step(knee, const V3(0.044, -0.393, -0.028), shinLength);
    p.legs = Leg(ankle, knee: knee - (p.hipJoint(1) + ankle) * 0.5, toes: const V3(0.2, 0, 1));
    return Figure._place(p, null, 0, const {});
  }();
  static final _standing = <Build, Figure>{};

  /// [breath] fills the chest, 0 to 1. [effort] is how hard each muscle works right now. [build]: that of whoever shows it, see [Actor.build].
  factory Figure(Pose p, {double breath = 0, Map<Region, double> effort = const {}, Build build = usualBuild}) =>
      Figure._place(build == p.build ? p : p.built(build), standing(build), breath, effort);

  /// Part way from one figure to another: how good form turns into a mistake.
  factory Figure.between(Figure a, Figure b, double t) {
    Bone3 mid(Bone3 a, Bone3 b) => Bone3(Frame(M3.between(a.at.r, b.at.r, t), mix(a.at.o, b.at.o, t)), mix(a.scale, b.scale, t));
    List<Bone3> all(List<Bone3> a, List<Bone3> b) => [for (var i = 0; i < a.length; i++) mid(a[i], b[i])];
    return Figure._(all(a.middle, b.middle), [for (final s in const [0, 1]) all(a.sides[s], b.sides[s])], t < 0.5 ? a.open : b.open);
  }

  static Figure _place(Pose p, Figure? rest, double breath, Map<Region, double> effort) {
    // How far a bone has turned since the rest pose; muscles and folds sit between two of those.
    M3 since(M3 now, M3? then) => then == null ? M3.identity : now * then.turned;
    M3 half(M3 a, M3 b, [double t = 0.5]) => M3.between(a, b, t);

    final chest = p.chest, bound = rest?.middle[Middle.chest.index].at;
    final chestTurn = since(chest.r, bound?.r);
    final neck = Frame(half(chest.r, p.head.r), p.head.o);
    final middle = [
      Bone3(p.pelvis),
      Bone3(p.abdomen),
      Bone3(chest),
      Bone3(Frame(chest.r, chest(const V3(0, 0.10, 0))), V3(1 + 0.018 * breath, 1 + 0.008 * breath, 1 + 0.045 * breath)),
      Bone3(neck),
      Bone3(Frame(p.head.r, neck(const V3(0, 0.112, 0.025)))),
    ];

    final sides = <List<Bone3>>[];
    for (final i in const [0, 1]) {
      final side = i == 0 ? 1 : -1, arm = p.limbs[i], leg = p.legFrames[i], then = rest?.sides[i];
      M3 turnOf(Side j, M3 now) => since(now, then?[j.index].at.r);

      // The collar bone follows the shoulder, and rises further when the arm goes up.
      final inner = chest(V3(side * 0.024, 0.250, 0.034));
      final away = arm.upper.r.y * -1.0, height = acos(away.dot(chest.r.y * -1.0).clamp(-1.0, 1.0));
      final raise = rad(13) * _ease((height - rad(60)) / rad(110));
      final toShoulder = arm.upper.o - inner;
      final collar = Frame(M3.along(toShoulder * side.toDouble() + chest.r.y * (toShoulder.length * tan(raise) * side), chest.r.z), inner);

      final upperTurn = turnOf(Side.upper, arm.upper.r);
      final collarTurn = turnOf(Side.clavicle, collar.r);

      // A closed hand holds the bar in the fingers, in front of the bones of the hand, with the wrist slightly back.
      var hand = arm.hand;
      if (!arm.open) {
        final back = M3.pitch(arm.bent ? 0 : rad(11));
        hand = Frame(hand.r * back, hand(const V3(0, -gripLength, 0) - back(palmCentre)));
      }
      final line = arm.elbow - hand.o;
      final fore = Frame(M3.along(line, arm.upper.r.z), arm.elbow);
      // The forearm turns with the hand, more and more towards the wrist.
      final across = hand.r.x.across(fore.r.y), full = M3(across, fore.r.y, across.cross(fore.r.y));
      final twist = _around(fore.r, full), was = then == null ? twist : _around(then[Side.fore.index].at.r, then[Side.wrist.index].at.r);
      final more = _wrap(twist - was);
      M3 twisted(double t) => fore.r * M3.yaw(was + more * t);

      final thighTurn = turnOf(Side.thigh, leg.thigh.r), shinTurn = turnOf(Side.shin, leg.shin.r);
      final foreTurn = turnOf(Side.fore, fore.r);
      final hipTurn = since(p.pelvis.r, rest?.middle[Middle.pelvis.index].at.r);

      double hard(Region r) => effort[r] ?? 0;
      final elbowBend = _bend(arm.upper.r, fore.r), kneeBend = _bend(leg.thigh.r, leg.shin.r);
      Bone3 muscle(Frame on, V3 centre, double thick, [double long = 0]) => Bone3(Frame(on.r, on(centre)), V3(1 + thick, 1 + long, 1 + thick));

      sides.add([
        Bone3(collar),
        Bone3(Frame(half(half(chestTurn, collarTurn), upperTurn), arm.upper.o)),
        Bone3(arm.upper),
        Bone3(Frame(half(upperTurn, foreTurn), arm.elbow)),
        Bone3(fore),
        Bone3(Frame(twisted(0.5), arm.elbow)),
        Bone3(Frame(twisted(1), arm.elbow)),
        Bone3(hand),
        Bone3(Frame(half(hipTurn, thighTurn), leg.thigh.o)),
        Bone3(leg.thigh),
        Bone3(Frame(half(thighTurn, shinTurn), leg.knee)),
        Bone3(leg.shin),
        Bone3(leg.foot),
        Bone3(Frame(leg.foot.r * M3.pitch(rad(-leg.bend)), leg.foot(const V3(0, -0.052, 0.118)))),
        muscle(chest, V3(side * 0.09, 0.15, 0.05), 0.05 * hard(Region.chest)),
        muscle(arm.upper, const V3(0.02, -0.04, 0), 0.05 * max(hard(Region.sideDelt), max(hard(Region.frontDelt), hard(Region.rearDelt)))),
        muscle(arm.upper, const V3(0, -0.17, 0.012), 0.12 * elbowBend + 0.07 * hard(Region.biceps), -0.05 * elbowBend),
        muscle(arm.upper, const V3(0, -0.15, -0.012), 0.05 * (1 - elbowBend) + 0.07 * hard(Region.triceps)),
        muscle(chest, V3(side * 0.09, 0.06, -0.03), 0.05 * hard(Region.lats)),
        muscle(p.pelvis, V3(side * 0.07, -0.02, -0.04), 0.05 * hard(Region.glutes)),
        muscle(leg.thigh, const V3(0, -0.20, 0.02), 0.03 * (1 - kneeBend) + 0.05 * hard(Region.quads)),
        muscle(leg.thigh, const V3(0, -0.22, -0.03), 0.06 * kneeBend + 0.05 * hard(Region.hamstrings)),
        muscle(leg.shin, const V3(0, -0.13, -0.02), 0.07 * hard(Region.calves)),
      ]);
    }
    return Figure._(middle, sides, [for (final a in p.limbs) a.open]);
  }

  /// Middle of the grip, from the wrist, in the sculpted hand.
  static const palmCentre = V3(0.004, -0.092, 0.026);

  /// 0 for a straight joint, 1 when fully bent.
  static double _bend(M3 a, M3 b) => _ease((acos(a.y.dot(b.y).clamp(-1.0, 1.0)) - rad(12)) / rad(118));

  /// The turn around y from [a] to [b], which share that axis.
  static double _around(M3 a, M3 b) => atan2(b.z.dot(a.x), b.z.dot(a.z));

  static double _wrap(double a) => a - 2 * pi * ((a + pi) / (2 * pi)).floorToDouble();

  static double _ease(double x) {
    final t = x.clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }
}

/// A joint: its place, and how much the skin around it swells.
class Bone3 {
  const Bone3(this.at, [this.scale = const V3(1, 1, 1)]);

  final Frame at;
  final V3 scale;
}
