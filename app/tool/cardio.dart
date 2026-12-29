import 'dart:math';

import 'package:palier/moves/body.dart';
import 'package:palier/moves/move.dart';
import 'package:palier/moves/pose.dart';
import 'package:palier/moves/props.dart';
import 'package:palier/moves/rig.dart';
import 'package:palier/moves/space.dart';
import 'package:palier/moves/stage.dart';

/// A leg given by the directions of its thigh and shin, as [swing] counts them. Of the left side; mirror it for the right one.
Leg _limb(Pose p, double thigh, double shin, double follow) {
  final knee = p.hipJoint(1) + swing(thigh) * thighLength;
  return through(p.hipJoint(1), knee, knee + swing(shin) * shinLength, follow: follow);
}

/// The belt, posts and screen of a treadmill. It turns around the ground under the hips when it is tilted by [slope].
void _treadmill(Gear g, double slope) {
  final r = M3.pitch(rad(-slope));
  V3 at(double x, double y, double z) => r(V3(x, y, z)) + V3(0, 0.1, 0);
  g
    ..box(at(0, -0.01, 0.02), 0.62, 0.1, 1.72, Paints.frame, r: r, round: 0.03)
    ..box(at(0, 0.043, 0), 0.48, 0.012, 1.62, Paints.rubber, r: r, round: 0.005)
    ..box(at(0, 0.06, 0.82), 0.66, 0.14, 0.3, Paints.dark, r: r, round: 0.04);
  for (final s in [1, -1]) {
    g
      ..box(at(s * 0.285, 0.05, -0.05), 0.07, 0.03, 1.5, Paints.dark, r: r, round: 0.01)
      ..rod(at(s * 0.33, 0.02, 0.8), V3(s * 0.33, 1.3, 0.88), 0.03, Paints.frame)
      ..rod(V3(s * 0.33, 1.08, 0.86), V3(s * 0.33, 1.06, 0.42), 0.022, Paints.pad);
  }
  g
    ..rod(V3(-0.33, 1.12, 0.86), V3(0.33, 1.12, 0.86), 0.024, Paints.pad)
    ..box(V3(0, 1.32, 0.9), 0.62, 0.26, 0.06, Paints.dark, r: M3.pitch(rad(-24)), round: 0.03)
    ..box(V3(0, 1.335, 0.866), 0.34, 0.17, 0.02, Paints.steel, r: M3.pitch(rad(-24)));
}

/// Both feet on pedals that turn around [hub], the left one at [angle].
void _pedals(Pose p, Gear g, V3 hub, double angle, bool reclined) {
  final turn = V3(0, cos(rad(angle)), sin(rad(angle))) * 0.17;
  for (final s in [1, -1]) {
    final pedal = hub + turn * s.toDouble() + V3(s * 0.12, 0, 0);
    final toes = reclined ? V3(0, 0.86, 0.5) : V3(0, -0.2, 1);
    final sole = reclined ? V3(0, -0.5, 0.86) : V3(0, -1, -0.2);
    final leg = Leg(pedal - (sole.unit * 0.095) - (toes.unit * 0.09), knee: V3(0, reclined ? 1 : 0.3, reclined ? 0.2 : 1), toes: toes, sole: sole);
    if (s > 0) {
      p.leftLeg = leg;
    } else {
      p.rightLeg = leg;
    }

    g
      ..rod(hub + V3(s * 0.06, 0, 0), pedal - V3(s * 0.06, 0, 0), 0.016, Paints.steel)
      ..box(pedal, 0.1, 0.025, 0.09, Paints.dark, r: M3.along(-sole, toes));
  }
  g.disc(hub, V3.left, 0.09, 0.1, Paints.dark);
}

/// The feet of a bike, front and back.
void _stand(Gear g, double back, double front) {
  g
    ..box(V3(0, 0.03, back), 0.5, 0.06, 0.08, Paints.dark)
    ..box(V3(0, 0.03, front), 0.5, 0.06, 0.08, Paints.dark)
    ..rod(V3(0, 0.06, back), V3(0, 0.06, front), 0.035, Paints.frame);
}

void _saddle(Gear g, V3 hip) {
  g
    ..box(V3(0, hip.y - 0.12, hip.z - 0.02), 0.2, 0.06, 0.24, Paints.pad, round: 0.028)
    ..box(V3(0, hip.y - 0.115, hip.z + 0.13), 0.08, 0.05, 0.16, Paints.pad, round: 0.022);
}

void _screen(Gear g, V3 at) {
  g
    ..box(at, 0.26, 0.18, 0.04, Paints.dark, r: M3.pitch(rad(-24)), round: 0.02)
    ..box(at + V3(0, 0.008, -0.022), 0.19, 0.11, 0.012, Paints.steel, r: M3.pitch(rad(-24)));
}

/// The scenes of the cardio machines. Only their pictures are in the apps: tools/mannequin/make_pictures.py makes them.
final cardioMoves = <Move>[
  Move(
    'treadmill',
    yaw: 62,
    path: false,
    works: const [Region.quads, Region.hamstrings, Region.glutes, Region.calves],
    act: (_) {
      final p = Pose(hip: V3(0, 1.075, 0), lean: 9, neck: -4);
      p.leftLeg = _limb(p, 58, -38, 92);
      p.rightLeg = _limb(p, -14, -36, 118).mirrored;
      p.leftArm = folded(p, swing(-48, 12), swing(34, -6), thumb: V3.up);
      p.rightArm = folded(p, swing(32, 10), swing(128, -14), thumb: V3.up).mirrored;
      final g = Gear();
      _treadmill(g, 0);
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
  Move(
    'incline-walk',
    yaw: 62,
    path: false,
    works: const [Region.glutes, Region.hamstrings, Region.calves],
    act: (_) {
      final slope = 11.0, r = M3.pitch(rad(-slope));
      final p = Pose(hip: V3(0, 1.04, 0.02), lean: 15, neck: -8);
      V3 on(x, z) => r(V3(x, 0.05 + ankleHeight, z)) + V3(0, 0.1, 0);
      p.leftLeg = Leg(on(0.1, 0.3), knee: V3(0.1, 0, 1), toes: r(V3(0.1, 0, 1)), sole: r(V3(0, -1, 0)));
      final heel = M3.pitch(rad(32 - slope));
      p.rightLeg = Leg(on(-0.1, -0.38) + V3(0, 0.06, 0), knee: V3(-0.05, 0, 1), toes: heel(V3(-0.05, 0, 1)), sole: heel(V3(0, -1, 0)), bend: 32);
      p.leftArm = folded(p, swing(-34, 10), swing(28, -4), thumb: V3.up);
      p.rightArm = folded(p, swing(26, 8), swing(100, -10), thumb: V3.up).mirrored;
      final g = Gear();
      _treadmill(g, slope);
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
  Move(
    'upright-bike',
    yaw: 66,
    path: false,
    works: const [Region.quads, Region.hamstrings, Region.glutes, Region.calves],
    act: (_) {
      final p = Pose(hip: V3(0, 1.06, -0.12), lean: 14, neck: -4);
      p.arms = Arm(V3(0.21, 1.24, 0.46), elbow: V3(0.6, -1, -0.2), thumb: ahead);
      final g = Gear(), hub = V3(0, 0.42, 0.1);
      _pedals(p, g, hub, 155, false);
      _stand(g, -0.42, 0.62);
      _saddle(g, p.hip);
      g
        ..rod(V3(0, 0.94, -0.14), V3(0, 0.3, 0), 0.03, Paints.steel)
        ..box(V3(0, 0.36, 0.26), 0.1, 0.52, 0.66, Paints.frame, round: 0.045)
        ..rod(V3(0, 0.5, 0.48), V3(0, 1.26, 0.6), 0.034, Paints.frame)
        ..rod(V3(-0.21, 1.2, 0.56), V3(0.21, 1.2, 0.56), 0.018, Paints.pad);
      for (final s in [1, -1]) {
        g.rod(V3(s * 0.21, 1.2, 0.56), V3(s * 0.21, 1.25, 0.38), 0.018, Paints.pad);
      }
      _screen(g, V3(0, 1.36, 0.62));
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
  Move(
    'spin-bike',
    yaw: 66,
    path: false,
    works: const [Region.quads, Region.glutes, Region.hamstrings, Region.calves],
    act: (_) {
      final p = Pose(hip: V3(0, 1.06, -0.2), lean: 44, round: 10, neck: -30);
      p.arms = Arm(V3(0.17, 1.1, 0.5), elbow: V3(0.5, -1, -0.2), thumb: ahead);
      final g = Gear(), hub = V3(0, 0.42, 0.06);
      _pedals(p, g, hub, 150, false);
      _stand(g, -0.5, 0.72);
      _saddle(g, p.hip);
      final wheel = V3(0, 0.34, 0.52);
      g
        ..disc(wheel, V3.left, 0.25, 0.05, Paints.steel)
        ..disc(wheel, V3.left, 0.19, 0.056, Paints.dark)
        ..disc(wheel, V3.left, 0.05, 0.12, Paints.steel)
        ..rod(V3(0, 0.94, -0.22), hub, 0.028, Paints.frame)
        ..rod(hub, V3(0, 0.06, -0.4), 0.028, Paints.frame)
        ..rod(hub, V3(0, 0.78, 0.44), 0.03, Paints.frame)
        ..rod(V3(0, 0.74, 0.4), V3(0, 1.06, 0.48), 0.026, Paints.steel)
        ..rod(V3(-0.17, 1.06, 0.46), V3(0.17, 1.06, 0.46), 0.017, Paints.pad);
      for (final s in [1, -1]) {
        g
          ..rod(V3(s * 0.05, 0.76, 0.43), V3(s * 0.05, 0.34, 0.52), 0.016, Paints.frame)
          ..rod(V3(s * 0.05, 0.34, 0.52), V3(s * 0.05, 0.06, 0.7), 0.016, Paints.frame)
          ..rod(V3(s * 0.17, 1.06, 0.46), V3(s * 0.17, 1.12, 0.6), 0.017, Paints.pad);
      }
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
  Move(
    'recumbent-bike',
    yaw: 66,
    path: false,
    works: const [Region.quads, Region.hamstrings, Region.glutes],
    act: (_) {
      final p = Pose(hip: V3(0, 0.6, -0.36), lean: -20, neck: 14);
      p.arms = Arm(V3(0.27, 0.66, -0.16), elbow: V3(0.5, 0, -1), thumb: ahead);
      final g = Gear(), hub = V3(0, 0.5, 0.34);
      _pedals(p, g, hub, 62, true);
      _stand(g, -0.62, 0.66);
      g
        ..pad(V3(0, 0.5, -0.5), V3(0, 0.5, -0.12), V3.up, width: 0.38)
        ..backrest(p, from: 0.02, to: 0.5, width: 0.34)
        ..rod(V3(0, 0.44, -0.32), V3(0, 0.06, -0.32), 0.04, Paints.frame)
        ..rod(V3(0, 0.44, -0.44), p.pelvis(V3(0, 0.3, -0.2)), 0.024, Paints.frame)
        ..box(V3(0, 0.36, 0.44), 0.1, 0.56, 0.4, Paints.frame, round: 0.045)
        ..rod(V3(0, 0.6, 0.54), V3(0, 1.1, 0.46), 0.03, Paints.frame)
        ..rod(V3(-0.27, 0.46, -0.24), V3(0.27, 0.46, -0.24), 0.018, Paints.frame);
      for (final s in [1, -1]) {
        g
          ..rod(V3(s * 0.27, 0.46, -0.24), V3(s * 0.27, 0.66, -0.24), 0.018, Paints.frame)
          ..rod(V3(s * 0.27, 0.66, -0.26), V3(s * 0.27, 0.66, -0.06), 0.02, Paints.pad);
      }
      _screen(g, V3(0, 1.18, 0.46));
      g.outline.addAll([V3(0, 0.3, 0.7), V3(0, 1.28, 0.5)]);
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
  Move(
    'air-bike',
    yaw: 60,
    path: false,
    works: const [Region.quads, Region.glutes, Region.hamstrings],
    helps: const [Region.chest, Region.lats, Region.triceps],
    act: (_) {
      final p = Pose(hip: V3(0, 1.02, -0.16), lean: 12, neck: -4);
      final left = V3(0.25, 1.22, 0.47), right = V3(-0.25, 1.2, 0.2);
      p.leftArm = Arm(left, elbow: V3(0.6, -1, -0.2), thumb: V3.up);
      p.rightArm = Arm(right.mirrored, elbow: V3(0.6, -0.6, -1), thumb: V3.up).mirrored;
      final g = Gear(), hub = V3(0, 0.4, 0.06), fan = V3(0, 0.46, 0.56);
      _pedals(p, g, hub, 150, false);
      _stand(g, -0.48, 0.78);
      _saddle(g, p.hip);
      g
        ..rod(V3(0, 0.9, -0.18), V3(0, 0.08, -0.08), 0.032, Paints.steel)
        ..rod(V3(0, 0.4, -0.02), V3(0, 0.4, 0.56), 0.03, Paints.frame)
        ..disc(fan, V3.left, 0.33, 0.1, Paints.rubber)
        ..disc(fan, V3.left, 0.07, 0.15, Paints.steel);
      for (var i = 0; i < 12; i++) {
        final out = V3(0, cos(rad(i * 30)), sin(rad(i * 30)));
        for (final s in [1, -1]) {
          g.rod(fan + out * 0.07 + V3(s * 0.056, 0, 0), fan + out * 0.32 + V3(s * 0.056, 0, 0), 0.006, Paints.steel);
        }
      }
      for (final hand in [left, right]) {
        final s = hand.x > 0 ? 1 : -1, foot = V3(s * 0.2, 0.42, 0.26);
        g
          ..rod(foot, hand - V3(0, 0.08, 0), 0.018, Paints.dark)
          ..rod(hand - V3(0, 0.08, 0), hand + V3(0, 0.08, 0), 0.02, Paints.pad)
          ..rod(V3(s * 0.05, 0.42, 0.26), foot, 0.018, Paints.steel);
      }
      g.rod(V3(0, 0.76, 0.56), V3(0, 1.16, 0.5), 0.024, Paints.frame);
      _screen(g, V3(0, 1.22, 0.5));
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
  Move(
    'elliptical',
    yaw: 60,
    path: false,
    works: const [Region.quads, Region.glutes, Region.hamstrings],
    helps: const [Region.chest, Region.lats, Region.triceps],
    act: (_) {
      final p = Pose(hip: V3(0, 1.17, -0.06), lean: 6);
      p.leftLeg = foot(0.13, 0.22, y: 0.33, out: 4, kneeOut: 0.05);
      p.rightLeg = onToes(0.13, -0.2, 24, y: 0.26).mirrored;
      final left = V3(0.26, 1.42, 0.22), right = V3(-0.26, 1.42, 0.46);
      p.leftArm = Arm(left, elbow: V3(0.6, -0.6, -1), thumb: V3.up);
      p.rightArm = Arm(right.mirrored, elbow: V3(0.6, -1, -0.2), thumb: V3.up).mirrored;
      final g = Gear();
      g
        ..box(V3(0, 0.03, -0.7), 0.6, 0.06, 0.08, Paints.dark)
        ..box(V3(0, 0.03, 0.72), 0.6, 0.06, 0.1, Paints.dark)
        ..rod(V3(0, 0.06, -0.7), V3(0, 0.06, 0.72), 0.04, Paints.frame)
        ..box(V3(0, 0.36, 0.66), 0.14, 0.58, 0.46, Paints.frame, round: 0.06)
        ..disc(V3(0, 0.36, 0.66), V3.left, 0.16, 0.2, Paints.dark)
        ..rod(V3(0, 0.6, 0.7), V3(0, 1.44, 0.6), 0.036, Paints.frame)
        ..rod(V3(-0.24, 0.98, 0.65), V3(0.24, 0.98, 0.65), 0.02, Paints.steel);
      for (final (s, z, y, hand) in [(1, 0.2, 0.31, left), (-1, -0.28, 0.24, right)]) {
        final pivot = V3(s * 0.24, 0.98, 0.65);
        final low = V3(s * 0.2, y + 0.02, 0.48);
        g
          ..box(V3(s * 0.13, y, z + 0.02), 0.14, 0.035, 0.36, Paints.dark, round: 0.014)
          ..rod(V3(s * 0.2, y - 0.02, z - 0.16), low, 0.022, Paints.steel)
          ..rod(V3(s * 0.2, y - 0.02, z - 0.16), V3(s * 0.2, 0.09, -0.68), 0.018, Paints.frame)
          ..rod(low, pivot, 0.02, Paints.dark)
          ..rod(pivot, hand - V3(0, 0.09, 0), 0.02, Paints.dark)
          ..rod(hand - V3(0, 0.09, 0), hand + V3(0, 0.09, 0), 0.022, Paints.pad);
      }
      _screen(g, V3(0, 1.52, 0.6));
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
  Move(
    'stair-climber',
    yaw: 62,
    path: false,
    works: const [Region.glutes, Region.quads, Region.calves],
    helps: const [Region.hamstrings],
    act: (_) {
      final p = Pose(hip: V3(0, 1.33, -0.02), lean: 14, neck: -4);
      p.leftLeg = foot(0.11, 0.2, y: 0.66, out: 6, kneeOut: 0.1);
      p.rightLeg = onToes(0.11, -0.02, 12, y: 0.44).mirrored;
      p.arms = Arm(V3(0.31, 1.42, 0.42), elbow: V3(0.5, -1, -0.4), thumb: ahead);
      final g = Gear();
      for (var i = 0; i < 4; i++) {
        g.box(V3(0, 0.11 + 0.11 * i, -0.4 + 0.24 * i), 0.5, 0.22 + 0.22 * i, 0.25, i % 2 > 0 ? Paints.dark : Paints.iron, round: 0.008);
      }
      g.box(V3(0, 0.5, 0.66), 0.62, 1, 0.3, Paints.frame, round: 0.04);
      for (final s in [1, -1]) {
        g
          ..box(V3(s * 0.31, 0.12, 0.08), 0.08, 0.24, 1.3, Paints.frame, round: 0.03)
          ..rod(V3(s * 0.31, 0.2, -0.46), V3(s * 0.31, 1.06, -0.3), 0.024, Paints.steel)
          ..rod(V3(s * 0.31, 1.06, -0.3), V3(s * 0.31, 1.46, 0.56), 0.024, Paints.pad)
          ..rod(V3(s * 0.31, 0.9, 0.62), V3(s * 0.31, 1.5, 0.6), 0.026, Paints.frame);
      }
      g.rod(V3(-0.31, 1.46, 0.6), V3(0.31, 1.46, 0.6), 0.022, Paints.frame);
      _screen(g, V3(0, 1.58, 0.6));
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
  Move(
    'rowing-machine',
    yaw: 66,
    path: false,
    works: const [Region.lats, Region.midBack, Region.quads],
    helps: const [Region.hamstrings, Region.glutes, Region.biceps],
    act: (_) {
      final p = Pose(hip: V3(0, 0.47, -0.5), lean: -16, neck: 8);
      p.legs = Leg(V3(0.11, 0.37, 0.28), knee: V3.up, toes: V3(0, 0.8, 0.6), sole: V3(0, -0.6, 0.8));
      p.arms = Arm(V3(0.2, 0.74, -0.38), elbow: V3(0.5, -0.3, -1), thumb: over);
      final g = Gear(), mid = mix(p.grip(1), p.grip(-1), 0.5);
      g
        ..box(V3(0, 0.27, -0.28), 0.07, 0.07, 1.5, Paints.steel)
        ..box(V3(0, 0.36, -0.5), 0.3, 0.06, 0.26, Paints.pad, round: 0.026)
        ..rod(V3(0, 0.27, -0.96), V3(0, 0.03, -1), 0.026, Paints.frame)
        ..box(V3(0, 0.03, -1), 0.4, 0.05, 0.06, Paints.dark)
        ..box(V3(0, 0.03, 0.72), 0.5, 0.05, 0.07, Paints.dark)
        ..rod(V3(0, 0.26, 0.44), V3(0, 0.04, 0.72), 0.03, Paints.frame)
        ..disc(V3(0, 0.4, 0.72), V3.left, 0.27, 0.14, Paints.rubber)
        ..disc(V3(0, 0.4, 0.72), V3.left, 0.2, 0.15, Paints.dark)
        ..disc(V3(0, 0.4, 0.72), V3.left, 0.05, 0.17, Paints.steel)
        ..cable(mid, V3(0, 0.6, 0.5))
        ..rod(mid - V3(0.26, 0, 0), mid + V3(0.26, 0, 0), 0.017, Paints.dark)
        ..rod(V3(0, 0.6, 0.6), V3(0, 1.0, 0.5), 0.02, Paints.frame);
      for (final s in [1, -1]) {
        g.box(V3(s * 0.11, 0.36, 0.38), 0.13, 0.3, 0.025, Paints.dark, r: M3.along(V3(0, 0.8, 0.6), V3(0, 0.6, -0.8)));
      }
      _screen(g, V3(0, 1.06, 0.48));
      g.outline.addAll([V3(0, 0.4, 1), V3(0, 0.2, -1)]);
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
  Move(
    'ski-machine',
    yaw: 62,
    path: false,
    works: const [Region.lats, Region.triceps, Region.abs],
    helps: const [Region.glutes, Region.hamstrings],
    act: (_) {
      final p = Pose(hip: V3(0, 0.88, -0.32), lean: 34, round: 12, neck: -16);
      p.legs = foot(0.13, -0.22, out: 8, kneeOut: 0.1);
      p.arms = stretched(p, V3(0.02, -0.35, 1), length: 0.5, elbow: V3(0.7, -1, -0.3), thumb: over);
      final g = Gear();
      g
        ..box(V3(0, 0.02, -0.02), 0.66, 0.04, 1.2, Paints.dark, round: 0.015)
        ..box(V3(0, 1.02, 0.5), 0.12, 2, 0.08, Paints.frame)
        ..disc(V3(0, 0.62, 0.5), V3.forward, 0.25, 0.14, Paints.rubber)
        ..disc(V3(0, 0.62, 0.5), V3.forward, 0.18, 0.15, Paints.dark)
        ..disc(V3(0, 0.62, 0.5), V3.forward, 0.05, 0.17, Paints.steel)
        ..box(V3(0, 2.02, 0.46), 0.46, 0.09, 0.16, Paints.frame, round: 0.03);
      for (final s in [1, -1]) {
        g
          ..grab(p, s, length: 0.15)
          ..cable(p.grip(s), V3(s * 0.17, 1.98, 0.4));
      }
      _screen(g, V3(0, 1.4, 0.43));
      g.outline.addAll([V3(0, 2.02, 0.5)]);
      return Shot(p, g);
    },
    setup: ('', ''),
    go: ('', ''),
    back: ('', ''),
    wrong: const [],
  ),
];
