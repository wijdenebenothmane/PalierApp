import 'dart:math';

import 'space.dart';

// Lengths of the mannequin, as sculpted in tools/mannequin/build_body.py.
const upperArmLength = 0.29, forearmLength = 0.26, gripLength = 0.075, thighLength = 0.44, shinLength = 0.43, ankleHeight = 0.08;
const hipWidth = 0.095, shoulderWidth = 0.197;

/// Where a hand is and which way the elbow points.
/// What differs from one figure to the next: from the middle to each shoulder joint, and how much further than usual the clothes stand out
/// in front of the legs, in metres.
typedef Build = ({double shoulders, double front});
const Build usualBuild = (shoulders: shoulderWidth, front: 0);

class Arm {
  const Arm(this.grip, {this.elbow = const V3(0, 0, -1), this.thumb = const V3(-1, 0, 0), this.hand, this.open = false});

  /// Middle of the closed hand.
  final V3 grip;
  final V3 elbow;

  /// Direction of the thumb along the handle: this is what makes a grip overhand, underhand or neutral.
  final V3 thumb;

  /// From wrist to knuckles. Straight wrist when null.
  final V3? hand;
  final bool open;

  Arm get mirrored => Arm(grip.mirrored, elbow: elbow.mirrored, thumb: thumb.mirrored, hand: hand?.mirrored, open: open);
}

class Leg {
  const Leg(this.ankle, {this.knee = const V3(0, 0, 1), this.toes = const V3(0.12, 0, 1), this.sole = const V3(0, -1, 0), this.follow, this.bend = 0});

  final V3 ankle, knee;

  /// Direction of the toes, and of the sole.
  final V3 toes, sole;

  /// When set, the foot follows the shin at this angle instead (90 = relaxed right angle, more = pointed toes).
  final double? follow;

  /// How far the toes bend back, on the ball of the foot.
  final double bend;

  Leg moved(V3 by) => Leg(ankle + by, knee: knee, toes: toes, sole: sole, follow: follow, bend: bend);
  Leg get mirrored => Leg(ankle.mirrored, knee: knee.mirrored, toes: toes.mirrored, sole: sole.mirrored, follow: follow, bend: bend);
}

/// The whole body at one instant. Angles in degrees.
class Pose {
  Pose({required this.hip, this.lean = 0, this.turn = 0, this.tilt = 0, this.round = 0, this.neck = 0, this.shrug = 0, this.reach = 0, this.build = usualBuild});

  /// The same for somebody of another [build]: the hands stay where they are, on the bar, and the feet on the floor, a little further back in wide clothes.
  Pose built(Build build) {
    final back = V3(0, 0, close ? -build.front : 0);
    return Pose(hip: hip + back, lean: lean, turn: turn, tilt: tilt, round: round, neck: neck, shrug: shrug, reach: reach, build: build)
      ..close = close
      ..leftArm = leftArm
      ..rightArm = rightArm
      ..leftLeg = leftLeg.moved(back)
      ..rightLeg = rightLeg.moved(back);
  }

  /// Middle of the hips.
  final V3 hip;

  /// Forward lean of the pelvis; turn and tilt to the left.
  final double lean, turn, tilt;

  /// How much the back rounds forward (negative arches it).
  final double round;

  /// Head down (positive) or up.
  final double neck;

  /// Shoulders up, and forward, in metres.
  final double shrug, reach;

  final Build build;

  /// The hands hold a bar right in front of the legs.
  bool close = false;

  late Arm leftArm, rightArm;
  late Leg leftLeg, rightLeg;

  set arms(Arm left) {
    leftArm = left;
    rightArm = left.mirrored;
  }

  set legs(Leg left) {
    leftLeg = left;
    rightLeg = left.mirrored;
  }

  late final pelvis = Frame(M3.yaw(rad(turn)) * M3.roll(rad(tilt)) * M3.pitch(rad(lean)), hip);
  late final abdomen = Frame(pelvis.r * M3.pitch(rad(round * 0.45)), pelvis(const V3(0, 0.10, 0)));
  late final chest = Frame(abdomen.r * M3.pitch(rad(round * 0.55)), abdomen(const V3(0, 0.15, 0)));
  late final head = Frame(chest.r * M3.pitch(rad(neck)), chest(V3(0, 0.26 + shrug * 0.15, -0.005)));

  /// [side] is 1 for left, -1 for right.
  V3 shoulder(int side) => chest(V3(side * (build.shoulders - shrug.abs() * 0.12), 0.205 + shrug, -0.006 + reach));
  V3 hipJoint(int side) => pelvis(V3(side * hipWidth, 0, 0));

  /// A point given from the middle of the shoulders, in the directions of the chest.
  V3 fromShoulders(double x, double y, double z) => chest(V3(x, 0.205 + y, z));

  late final limbs = [_arm(1, leftArm), _arm(-1, rightArm)];
  late final legFrames = [_leg(1, leftLeg), _leg(-1, rightLeg)];

  ({Frame upper, Frame fore, Frame hand, V3 elbow, bool open, bool bent}) _arm(int side, Arm a) {
    final from = shoulder(side);
    final wrist = a.hand == null ? a.grip : a.grip - a.hand!.unit * gripLength;
    final lower = a.hand == null ? forearmLength + gripLength : forearmLength;
    // The movements measure straight arms from the usual shoulders. From others the bar is a little further away: the arms get that much longer.
    final longer = build == usualBuild ? 1.0 : ((wrist - from).length / (upperArmLength + lower - 0.0015)).clamp(1.0, 1.08);
    final (joint, bend, end) = _reach(from, wrist, upperArmLength * longer, lower * longer, a.elbow);
    final upper = Frame(M3.along(from - joint, -bend), from);
    final along = (joint - end).unit;
    // The hand turns around the forearm so that the thumb lies along the handle.
    final thumb = (a.thumb * side.toDouble()).across(along);
    final fore = Frame(M3(thumb, along, thumb.cross(along)), joint);
    final Frame hand;
    if (a.hand == null) {
      hand = Frame(fore.r, end + along * gripLength);
    } else {
      final y = -a.hand!.unit, x = (a.thumb * side.toDouble()).across(y);
      hand = Frame(M3(x, y, x.cross(y)), end);
    }
    return (upper: upper, fore: fore, hand: hand, elbow: joint, open: a.open, bent: a.hand != null);
  }

  ({Frame thigh, Frame shin, Frame foot, V3 knee, double bend}) _leg(int side, Leg l) {
    final from = hipJoint(side);
    final (joint, bend, end) = _reach(from, l.ankle, thighLength, shinLength, l.knee);
    final thigh = Frame(M3.along(from - joint, bend), from);
    final shin = Frame(M3.along(joint - end, bend), joint);
    final M3 foot;
    if (l.follow case final angle?) {
      foot = shin.r * M3.pitch(rad(angle - 90));
    } else {
      foot = M3.along(-l.sole, l.toes);
    }
    return (thigh: thigh, shin: shin, foot: Frame(foot, end), knee: joint, bend: l.bend);
  }

  /// Bends a two-bone limb so that it ends at [target]; returns the joint, the side it points to, and where it really ends.
  static (V3, V3, V3) _reach(V3 from, V3 target, double a, double b, V3 hint) {
    final line = target - from, dir = line.unit;
    final d = line.length.clamp((a - b).abs() + 0.02, a + b - 0.0015);
    final c = ((a * a + d * d - b * b) / (2 * a * d)).clamp(-1.0, 1.0);
    final bend = hint.across(dir);
    return (from + dir * (a * c) + bend * (a * sqrt(1 - c * c)), bend, from + dir * d);
  }
}
