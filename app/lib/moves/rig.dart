import 'dart:math';

import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'space.dart';

// Directions of the left thumb.
const over = V3(-1, 0, 0), under = V3(1, 0, 0), ahead = V3(0, 0, 1);

/// A direction in the plane of the body: 0 hangs down, 90 points forward, 180 up. [out] opens it to the side.
V3 swing(double degrees, [double out = 0]) => V3(sin(rad(out)), -cos(rad(degrees)) * cos(rad(out)), sin(rad(degrees)) * cos(rad(out)));

/// A foot flat on the floor.
Leg foot(double x, double z, {double out = 14, double kneeOut = 0.25, double y = 0, Take? k}) => Leg(
      V3(x, y + ankleHeight, z),
      knee: V3(k == null ? kneeOut : kneeOut + k.by(Flaw.kneesIn, -1.35), 0, 1),
      toes: V3(sin(rad(out)), 0, cos(rad(out))),
    );

/// On the ball of the foot, heel raised by [angle].
Leg onToes(double x, double ballZ, double angle, {double y = 0, double kneeOut = 0.05, V3? knee}) {
  final r = M3.pitch(rad(angle));
  // The toes, which do not bend here, must not dig into the floor.
  y += 0.035 * sin(rad(max(0, angle - 30)));
  return Leg(V3(x, y, ballZ) + r(const V3(0, ankleHeight, -0.115)), knee: knee ?? V3(kneeOut, 0, 1), toes: r(const V3(0.05, 0, 1)), sole: r(const V3(0, -1, 0)), bend: max(0, angle));
}

/// A leg whose knee is at [knee].
Leg through(V3 hip, V3 knee, V3 ankle, {double? follow, V3 toes = V3.forward, V3 sole = const V3(0, -1, 0)}) {
  final line = (ankle - hip).unit;
  final off = (knee - hip) - line * (knee - hip).dot(line);
  return Leg(ankle, knee: off.length < 0.01 ? V3.forward : off, follow: follow, toes: toes, sole: sole);
}

/// Straight arms hanging to [x], [z].
V3 hang(Pose p, double x, double z, {double slack = 0.004, int side = 1}) {
  final s = p.shoulder(side), l = upperArmLength + forearmLength + gripLength - slack;
  final dx = x - s.x, dz = z - s.z;
  return V3(x, s.y - sqrt(max(0.04, l * l - dx * dx - dz * dz)), z);
}

/// Straight arms pushing up over [x], [z].
V3 press(Pose p, double x, double z, {double slack = 0.004}) {
  final s = p.shoulder(1), l = upperArmLength + forearmLength + gripLength - slack;
  final dx = x - s.x, dz = z - s.z;
  return V3(x, s.y + sqrt(max(0.04, l * l - dx * dx - dz * dz)), z);
}

/// The upper arm points to [upper], the forearm to [fore]: for everything where only the elbow bends.
Arm folded(Pose p, V3 upper, V3 fore, {V3 thumb = over, V3? hand, int side = 1}) {
  final s = p.shoulder(side), elbow = s + upper.unit * upperArmLength;
  final grip = elbow + fore.unit * (forearmLength + gripLength);
  return Arm(grip, elbow: elbow - (s + grip) * 0.5, thumb: thumb, hand: hand);
}

/// The arm as a whole points to [way], slightly bent towards [elbow].
Arm stretched(Pose p, V3 way, {double length = 0.614, V3 elbow = const V3(0, 0, -1), V3 thumb = ahead, int side = 1}) =>
    Arm(p.shoulder(side) + way.unit * length, elbow: elbow, thumb: thumb);

/// Arms folded on the chest.
Arm onChest(Pose p) => Arm(p.chest(const V3(-0.09, 0.17, 0.155)), elbow: p.chest.r(const V3(0.5, -1, 0.35)), thumb: p.chest.r(const V3(0, 1, 0)), hand: p.chest.r(const V3(-1, 0.25, -0.25)), open: true);

/// Standing. The legs go straight down from the hips unless [z] moves them.
Pose standing(Take k, {double hip = 0.945, double z = 0, double lean = 0, double round = 0, double neck = 0, double shrug = 0, double reach = 0, double turn = 0, double tilt = 0}) => Pose(
      hip: V3(0, hip, z),
      lean: lean,
      turn: turn,
      tilt: tilt,
      round: round + k.by(Flaw.roundBack, 48) - k.by(Flaw.arch, 34),
      neck: neck + k.by(Flaw.neck, 34),
      shrug: shrug + k.by(Flaw.shrug, 0.06),
      reach: reach,
    );

const seatHeight = 0.51;

/// Sitting with the feet flat in front.
Pose seated(Take k, {double y = seatHeight, double lean = 0, double round = 0, double neck = 0, double shrug = 0, double reach = 0, double feet = 0.13, double footZ = 0.43, bool legs = true}) {
  final p = Pose(
    hip: V3(0, y, 0),
    lean: lean,
    round: round + k.by(Flaw.roundBack, 46) - k.by(Flaw.arch, 34),
    neck: neck + k.by(Flaw.neck, 34),
    shrug: shrug + k.by(Flaw.shrug, 0.055),
    reach: reach,
  );
  if (legs) p.legs = foot(feet, footZ, kneeOut: 0.12);
  return p;
}

/// Lying on the back, head towards -z, on a bench tilted by [incline].
Pose lying(Take k, {double y = 0.55, double incline = 0, double round = 0, double feet = 0.24, double footZ = 0.36, double shrug = 0, double reach = 0}) => Pose(
      hip: V3(0, y, 0),
      lean: incline - 90,
      round: round - k.by(Flaw.arch, 38),
      shrug: shrug + k.by(Flaw.shrug, 0.055),
      reach: reach,
    )..legs = foot(feet, footZ, out: 20, kneeOut: 0.2);

extension Hands on Pose {
  V3 grip(int side) => limbs[side > 0 ? 0 : 1].hand(const V3(0, -gripLength, 0));
  V3 handle(int side) => limbs[side > 0 ? 0 : 1].hand.r.x;
}

extension Kit on Gear {
  void bar(Pose p, Take k, {double length = 1.76, double inside = 0.60}) => barbell((p.grip(1) + p.grip(-1)) * 0.5, axis: p.grip(1) - p.grip(-1), plates: k.plates!, length: length, inside: inside);

  void dumbbells(Pose p, {double size = 1, bool left = true, bool right = true}) {
    if (left) dumbbell(p.grip(1), p.handle(1), size: size);
    if (right) dumbbell(p.grip(-1), p.handle(-1), size: size);
  }

  /// A short handle in one hand.
  void grab(Pose p, int side, {double length = 0.13, int colour = Paints.dark}) {
    final g = p.grip(side), a = p.handle(side);
    rod(g - a * (length / 2), g + a * (length / 2), 0.015, colour);
  }

  void stool(V3 hip, {double back = 0.17, double front = 0.24, double width = 0.36}) {
    final y = hip.y - 0.10;
    pad(V3(0, y, hip.z - back), V3(0, y, hip.z + front), V3.up, width: width);
    legs(V3(0, y - 0.07, hip.z + (front - back) / 2));
  }

  /// A padded back that follows the torso of [p], from the hips up to [to].
  void backrest(Pose p, {double from = -0.02, double to = 0.52, double width = 0.30}) {
    final a = p.pelvis(V3(0, from, -0.112)), b = p.pelvis(V3(0, to, -0.112));
    pad(a, b, p.pelvis.r.z, width: width);
  }

  /// A bench along z, its top at [y].
  void bench(double y, double from, double to, {double width = 0.28}) {
    pad(V3(0, y, from), V3(0, y, to), V3.up, width: width);
    for (final z in [from + (to - from) * 0.14, from + (to - from) * 0.86]) {
      legs(V3(0, y - 0.07, z), spread: 0.20);
    }
  }

  void roller(V3 centre, {double half = 0.17, double radius = 0.052, V3 axis = V3.left}) => rod(centre - axis * half, centre + axis * half, radius, Paints.pad, around: 14);

  /// A stack of weights, for machines: [lift] raises the top ones.
  void stack(V3 foot, double lift) {
    for (var i = 0; i < 9; i++) {
      final up = i >= 4 ? lift : 0.0;
      box(V3(foot.x, 0.09 + i * 0.062 + up, foot.z), 0.26, 0.052, 0.15, i >= 4 ? Paints.dark : Paints.iron, round: 0.006);
    }
    for (final s in [1, -1]) {
      rod(V3(foot.x + s * 0.09, 0.03, foot.z), V3(foot.x + s * 0.09, 1.45, foot.z), 0.010, Paints.steel, around: 6);
    }
    box(V3(foot.x, 0.025, foot.z), 0.36, 0.05, 0.26, Paints.frame);
    box(V3(foot.x, 1.47, foot.z), 0.36, 0.06, 0.12, Paints.frame);
  }
}

// Mistakes shared by several exercises.
const halfPull = Mistake(Flaw.half, Spot.hands, ('Stopping halfway', 'S\'arrêter à mi-chemin'), ('Lighten the load until you can go all the way, every rep.', 'Allégez jusqu\'à pouvoir aller au bout, à chaque répétition.'));
const rushed = Mistake(Flaw.rush, Spot.hands, ('Letting the weight drop', 'Laisser retomber la charge'), ('Count two full seconds on the way back. That half builds muscle too.', 'Comptez deux vraies secondes au retour. Cette moitié construit aussi du muscle.'));
const shrugging = Mistake(Flaw.shrug, Spot.shoulders, ('Shoulders creeping up to the ears', 'Épaules qui montent aux oreilles'), ('Push your shoulders down before you start, and keep the neck long.', 'Abaissez les épaules avant de commencer et gardez le cou long.'));
const swinging = Mistake(Flaw.swing, Spot.back, ('Swinging the body to help', 'S\'aider en balançant le corps'), ('If you need momentum, the weight is too heavy. Take one step down.', 'S\'il vous faut de l\'élan, c\'est trop lourd. Descendez d\'un palier.'));
const roundedBack = Mistake(Flaw.roundBack, Spot.back, ('Rounding the back', 'Arrondir le dos'), ('Lift the chest, brace the belly, and keep the back as straight as a plank.', 'Sortez la poitrine, gainez le ventre, et gardez le dos droit comme une planche.'));
const kneesCaving = Mistake(Flaw.kneesIn, Spot.knees, ('Knees falling inward', 'Genoux qui rentrent'), ('Push the knees out, in line with your toes, all the way.', 'Poussez les genoux vers l\'extérieur, dans l\'axe des orteils, tout du long.'));
const archedBack = Mistake(Flaw.arch, Spot.back, ('Arching the lower back', 'Creuser le bas du dos'), ('Pull the ribs down and squeeze the glutes before each rep.', 'Rentrez les côtes et serrez les fessiers avant chaque répétition.'));
const flaring = Mistake(Flaw.flare, Spot.elbows, ('Elbows wide open', 'Coudes grands ouverts'), ('Bring the elbows in, about halfway between your sides and your shoulders.', 'Ramenez les coudes, à mi-chemin entre les flancs et les épaules.'));
