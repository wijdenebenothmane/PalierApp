import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';

/// Where the thumbs point when the palms face each other over the head.
const behind = V3(0, 0, -1);

/// The frame of a Smith machine around a bar that slides at [bar]. The posts stand at [post], along z.
void smith(Gear g, V3 bar, {double post = -0.46}) {
  for (final s in [1, -1]) {
    g
      ..rod(V3(s * 0.54, 0.03, bar.z), V3(s * 0.54, 1.98, bar.z), 0.018, Paints.steel)
      ..box(V3(s * 0.54, bar.y, bar.z), 0.06, 0.1, 0.07, Paints.dark)
      ..box(V3(s * 0.54, 0.025, post + 0.36), 0.1, 0.05, 0.9, Paints.frame)
      ..box(V3(s * 0.54, 1, post), 0.08, 2, 0.08, Paints.frame)
      ..rod(V3(s * 0.54, 1.98, bar.z), V3(s * 0.54, 1.98, post), 0.024, Paints.frame);
  }
  g.rod(V3(-0.54, 1.98, post), V3(0.54, 1.98, post), 0.024, Paints.frame);
}

/// A cable from [hand] to a pulley at the side, on its own post.
void tower(Gear g, V3 hand, V3 pulley) {
  final x = pulley.x + (pulley.x > 0 ? 0.08 : -0.08);
  g
    ..cable(hand, pulley)
    ..disc(pulley, V3.forward, 0.045, 0.03, Paints.dark)
    ..box(V3(x, 1.03, pulley.z), 0.09, 2.06, 0.09, Paints.frame)
    ..box(V3(x, 0.025, pulley.z), 0.16, 0.05, 0.5, Paints.frame);
}

/// A cable from [hand] to a pulley in front (or behind, when [z] is negative) at height [y], with its post and weights.
void pulley(Gear g, Take k, V3 hand, {double y = 0.16, double z = 0.6}) {
  final way = z > 0 ? 1.0 : -1.0;
  g
    ..cable(hand, V3(0, y, z))
    ..disc(V3(0, y, z), V3.left, 0.045, 0.03, Paints.dark)
    ..box(V3(0, 1, z + 0.1 * way), 0.09, 2, 0.09, Paints.frame)
    ..box(V3(0, 0.025, z + 0.12 * way), 0.5, 0.05, 0.36, Paints.frame)
    ..stack(V3(0, 0, z + 0.3 * way), k.t * 0.34);
}

/// A rope held by both hands, hooked at [link].
void rope(Gear g, Pose p, V3 link) {
  for (final s in [1, -1]) {
    g
      ..rod(p.grip(s) - (p.handle(s) * (s * 0.055)), p.grip(s) + p.handle(s) * (s * 0.055), 0.016, Paints.dark)
      ..rod(p.grip(s), link, 0.012, Paints.pad);
  }
}

/// A straight bar through both hands, [half] metres to each side.
V3 handlebar(Gear g, Pose p, double half) {
  final mid = (p.grip(1) + p.grip(-1)) * 0.5;
  g.rod(mid - V3(half, 0, 0), mid + V3(half, 0, 0), 0.015, Paints.steel);
  return mid;
}

/// The seat, pads and post of a lat pulldown, its cable down to [link].
void pulldown(Gear g, Take k, Pose p, V3 link) {
  g
    ..stool(p.hip)
    ..roller(V3(0, 0.665, 0.27), half: 0.22)
    ..rod(V3(0, 0.665, 0.27), V3(0, 0.665, 0.66), 0.02, Paints.frame)
    ..cable(link, V3(0, 2.02, 0.12))
    ..rod(V3(0, 2.05, 0.1), V3(0, 2.05, 0.68), 0.03, Paints.frame)
    ..disc(V3(0, 2.03, 0.12), V3.left, 0.05, 0.03, Paints.dark)
    ..box(V3(0, 1.04, 0.7), 0.09, 2.08, 0.09, Paints.frame)
    ..stack(V3(0, 0, 0.84), k.t * 0.4);
  g.outline.add(V3(0, 1.95, 0.1));
}

/// The bench, foot plate and post of a seated cable row, its cable to [link].
void rowing(Gear g, Take k, V3 link) {
  g
    ..pad(V3(0, 0.35, -0.3), V3(0, 0.35, 0.32), V3.up, width: 0.34)
    ..legs(V3(0, 0.28, -0.2))
    ..box(V3(0, 0.36, 0.9), 0.52, 0.34, 0.04, Paints.dark, r: M3.pitch(rad(8)))
    ..cable(link, V3(0, 0.62, 1.12))
    ..disc(V3(0, 0.6, 1.14), V3.left, 0.05, 0.03, Paints.dark)
    ..box(V3(0, 0.8, 1.22), 0.09, 1.6, 0.09, Paints.frame)
    ..stack(V3(0, 0, 1.38), k.t * 0.36);
}

/// Lying on a flat bench, or one tilted by [incline]; below zero, the knees hook over the rollers.
Pose onBench(Take k, double incline) {
  final p = lying(
    k,
    y: incline > 0
        ? 0.5
        : incline < 0
        ? 0.62
        : 0.55,
    incline: incline,
    reach: k.by(Flaw.shrug, 0.03),
    feet: 0.25,
    footZ: incline > 0 ? 0.4 : 0.36,
  );
  if (incline < 0) p.legs = through(p.hipJoint(1), V3(0.13, 0.71, 0.43), V3(0.13, 0.35, 0.64), follow: 95);

  return p;
}

/// The bench under the pose made by [onBench].
void benchUnder(Gear g, Pose p, double incline) {
  final head = p.pelvis(V3(0, 0.5, -0.18)), seat = p.pelvis(V3(0, 0, -0.18));
  if (incline > 0) {
    g
      ..pad(V3(0, 0.395, -0.1), V3(0, 0.395, 0.24), V3.up)
      ..backrest(p, to: 0.66, width: 0.28)
      ..rod(head, V3(0, 0.03, head.z), 0.026, Paints.frame)
      ..rod(V3(0, 0.05, -0.8), V3(0, 0.05, 0.22), 0.026, Paints.frame)
      ..rod(V3(0, 0.05, 0.16), V3(0, 0.33, 0.16), 0.026, Paints.frame)
      ..box(V3(0, 0.025, 0.18), 0.5, 0.05, 0.07, Paints.frame);
  } else if (incline < 0) {
    g
      ..backrest(p, from: -0.12, to: 0.68, width: 0.28)
      ..rod(head, V3(0, 0.03, head.z), 0.026, Paints.frame)
      ..rod(seat, V3(0, 0.03, seat.z), 0.026, Paints.frame)
      ..rod(V3(0, 0.04, head.z - 0.1), V3(0, 0.04, 0.5), 0.026, Paints.frame)
      ..rod(V3(0, 0.04, 0.46), V3(0, 0.56, 0.4), 0.026, Paints.frame)
      ..rod(V3(0, 0.42, 0.42), V3(0, 0.44, 0.7), 0.02, Paints.frame)
      ..roller(V3(0, 0.57, 0.4), half: 0.24)
      ..roller(V3(0, 0.45, 0.7), half: 0.24);
  } else {
    g.bench(0.445, -0.86, 0.2);
  }
}

/// A column in front (or behind, when [z] is negative) whose pulley at the top sends a cable down to [link].
void tall(Gear g, Take k, V3 link, {double z = 0.44, double y = 2.02}) {
  final way = z > 0 ? 1 : -1;
  g
    ..cable(link, V3(0, y, z))
    ..column(V3(0, y, z), back: 0.12 * way)
    ..stack(V3(0, 0, z + 0.3 * way), k.t * 0.32);
}

/// The arm that does not work, hanging along the body.
Arm idle(Pose p, int side) => Arm(
  hang(p, side * 0.27, p.shoulder(side).z + 0.03, side: side, slack: 0.02),
  elbow: V3(side * 0.4, 0, -1),
  thumb: ahead,
);

/// The right hand resting at [at], on a thigh.
Arm resting(V3 at) => Arm(at, elbow: V3(-0.7, -0.5, -1), thumb: V3(1, 0, 0.3));

/// The two hands on one short handle, at [at].
void clasp(Pose p, V3 at, V3 elbow) {
  p.leftArm = Arm(at + V3(0.012, 0.035, 0), elbow: elbow, thumb: V3.up);
  p.rightArm = Arm(at + V3(-0.012, -0.035, 0), elbow: elbow.mirrored, thumb: V3.up);
}
