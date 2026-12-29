import 'dart:math';

import 'body.dart';
import 'cables.dart';
import 'core.dart';
import 'faults.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';
import 'stations.dart';

/// Lying between two low pulleys, pressing the handles up.
Shot _benchPress(Take k, double incline) {
  final p = onBench(k, incline);
  final flare = k.by(Flaw.flare, 1);
  final low = p.pelvis(V3(0.42, 0.33 + 0.1 * flare, 0.135));
  p.arms = Arm(k.move(low, press(p, 0.16, p.shoulder(1).z + 0.02)), elbow: mix(V3(0.25, -1, 0.15), V3(0.7, -1, -0.75), flare), thumb: over);
  final g = Gear()
    ..grab(p, 1)
    ..grab(p, -1);
  benchUnder(g, p, incline);
  tower(g, p.grip(1), V3(0.85, 0.16, -0.36));
  tower(g, p.grip(-1), V3(-0.85, 0.16, -0.36));
  return Shot(p, g);
}

/// One foot in front of the other, the back to the pulleys.
Pose _stride(Take k, double turn) {
  final p = standing(k, hip: 0.915, z: 0.02, lean: 8 + k.by(Flaw.swing, 24 * k.t), neck: -6, turn: turn);
  p.leftLeg = foot(0.1, -0.24, out: 16);
  p.rightLeg = foot(0.1, 0.26, out: 6).mirrored;
  return p;
}

/// Bent over, the left hand working and the right one on the thigh.
Pose _stooped(Take k, double lean) {
  final p = Pose(hip: V3(0, 0.865, -0.19), lean: lean - k.by(Flaw.swing, 28 * k.t), round: k.by(Flaw.roundBack, 46), neck: -16);
  p.legs = foot(0.16, 0, kneeOut: 0.15);
  p.rightArm = resting(V3(-0.17, 0.6, 0.08));
  return p;
}

const _bouncy = Mistake(
  Flaw.elbows,
  Spot.elbows,
  ('Bending the elbows', 'Plier les coudes'),
  ('It turns the fly into a press. Keep the elbows almost straight.', 'L\'écarté devient un développé. Gardez les coudes presque tendus.'),
);

final wireMoves = <Move>[
  Move(
    'rope-pulldown',
    yaw: 142,
    works: const [Region.lats],
    helps: const [Region.biceps, Region.midBack, Region.rearDelt],
    act: (k) {
      final p = pulling(k);
      p.arms = Arm(k.move(press(p, 0.06, 0.14), V3(0.19, 0.93, 0.13 - k.by(Flaw.swing, 0.12))), elbow: V3(0.35, -1, k.at(0.2, -0.3)), thumb: V3(0, k.at(0.4, 1), -1));
      final link = (p.grip(1) + p.grip(-1)) * 0.5 + V3(0, k.at(0.1, 0.17), 0);
      final g = Gear();
      rope(g, p, link);
      pulldown(g, k, p, link);
      return Shot(p, g);
    },
    setup: ('Thighs under the roller, one end of the rope in each hand.', 'Cuisses sous le boudin, une extrémité de la corde dans chaque main.'),
    go: ('Pull to the chest and spread the ends apart.', 'Tirez vers la poitrine en écartant les extrémités.'),
    back: letUp,
    wrong: const [throwing, halfPull],
  ),
  Move(
    'behind-neck-pulldown',
    yaw: 146,
    works: const [Region.lats],
    helps: const [Region.midBack, Region.rearDelt, Region.biceps],
    act: (k) {
      final p = seated(k, lean: k.at(8, 15) + k.by(Flaw.swing, 14 * k.t), shrug: k.at(0.035, -0.005), neck: k.at(4, 14));
      p.arms = Arm(k.move(press(p, 0.42, 0.03), V3(0.42, 1.09, -0.1)), elbow: V3(0.4, -1, 0.1), thumb: over);
      final g = Gear();
      pulldown(g, k, p, handlebar(g, p, 0.5));
      return Shot(p, g);
    },
    setup: ('Wide grip, trunk leaning slightly forward, head down a little.', 'Prise large, buste légèrement penché en avant, tête un peu baissée.'),
    go: ('Bring the bar behind the head, to ear height.', 'Amenez la barre derrière la tête, à hauteur d\'oreilles.'),
    back: letUp,
    wrong: const [folding, halfPull],
  ),
  Move(
    'cross-cable-pulldown',
    yaw: 152,
    works: const [Region.lats],
    helps: const [Region.midBack, Region.biceps],
    act: (k) {
      final p = seated(k, lean: k.at(2, -6) - k.by(Flaw.swing, 24 * k.t), shrug: k.at(0.03, -0.012), neck: -4);
      p.arms = Arm(k.move(p.shoulder(1) + V3(0.36, 0.48, 0.1), V3(0.31, 0.83, 0.04 - k.by(Flaw.swing, 0.1))), elbow: V3(0.35, -1, -0.3), thumb: behind);
      final g = Gear()
        ..stool(p.hip)
        ..grab(p, 1)
        ..grab(p, -1);
      tower(g, p.grip(1), V3(1.05, 1.95, 0.24));
      tower(g, p.grip(-1), V3(-1.05, 1.95, 0.24));
      return Shot(p, g);
    },
    setup: ('Sit between two high pulleys, one handle in each hand.', 'Assis entre deux poulies hautes, une poignée dans chaque main.'),
    go: ('Drive both elbows down to the ribs.', 'Ramenez les deux coudes contre les côtes.'),
    back: letUp,
    wrong: const [throwing, halfPull],
  ),
  Move(
    'rope-straight-arm-pulldown',
    yaw: 108,
    works: const [Region.lats],
    helps: const [Region.triceps, Region.abs],
    act: (k) {
      final p = standing(k, hip: 0.925, z: -0.12, lean: k.at(34, 18) + k.by(Flaw.swing, k.at(4, 26)), neck: -12);
      p.legs = foot(0.12, -0.05, kneeOut: 0.1);
      final a = k.at(128, 8);
      p.arms = stretched(p, swing(a, k.at(-8, 3)), elbow: V3(0.7, k.at(-0.7, 0), k.at(-0.2, -1)), thumb: swing(a + 70), length: k.flaw == Flaw.elbows ? 0.42 : 0.614);
      final mid = (p.grip(1) + p.grip(-1)) * 0.5;
      final link = mid + (V3(0, 2.02, 0.72) - mid).unit * k.at(0.12, 0.17);
      final g = Gear();
      rope(g, p, link);
      tall(g, k, link, z: 0.72);
      return Shot(p, g);
    },
    setup: ('Lean forward, arms long, the rope at head height.', 'Buste penché, bras longs, corde à hauteur de tête.'),
    go: ('Sweep the rope down to the thighs and spread the ends.', 'Ramenez la corde vers les cuisses en écartant les extrémités.'),
    back: letUp,
    wrong: const [bentArms, leaning],
  ),
  Move(
    'incline-cable-pullover',
    yaw: 72,
    pitch: 12,
    works: const [Region.lats],
    helps: const [Region.triceps, Region.chest],
    act: (k) {
      final p = onBench(k, 32);
      final a = k.at(168, 48);
      p.arms = Arm(p.shoulder(1) + p.chest.r(swing(a, -3)) * (k.flaw == Flaw.elbows ? 0.42 : 0.612), elbow: p.chest.r(V3(0.6, 0, -1)), thumb: over);
      final g = Gear();
      final bar = handlebar(g, p, 0.27);
      benchUnder(g, p, 32);
      tall(g, k, bar, z: -1.32, y: 1.75);
      return Shot(p, g);
    },
    setup: ('Lie on the incline bench, pulley behind the head, arms long.', 'Allongé sur le banc incliné, poulie derrière la tête, bras longs.'),
    go: ('Bring the bar over in a wide arc, down to the thighs.', 'Amenez la barre en grand arc de cercle vers les cuisses.'),
    back: letUp,
    wrong: const [bentArms, archedBack],
  ),
  Move(
    'lying-cable-pullover',
    yaw: 72,
    pitch: 14,
    works: const [Region.lats],
    helps: const [Region.chest, Region.triceps],
    act: (k) {
      final p = onBench(k, 0);
      final a = k.at(166, 84);
      p.arms = Arm(p.shoulder(1) + p.chest.r(swing(a, -4)) * (k.flaw == Flaw.elbows ? 0.42 : 0.612), elbow: p.chest.r(V3(0.6, 0, -1)), thumb: p.chest.r(swing(a + 70)));
      final mid = (p.grip(1) + p.grip(-1)) * 0.5;
      final link = mid + (V3(0, 0.75, -1.45) - mid).unit * 0.15;
      final g = Gear();
      rope(g, p, link);
      benchUnder(g, p, 0);
      pulley(g, k, link, y: 0.75, z: -1.5);
      return Shot(p, g);
    },
    setup: ('Lie with the pulley behind the head, the rope over the head.', 'Allongé, poulie derrière la tête, corde au-dessus de la tête.'),
    go: ('Bring the rope over the chest with long arms.', 'Ramenez la corde au-dessus de la poitrine, bras longs.'),
    back: letBack,
    wrong: const [bentArms, archedBack],
  ),
  Move(
    'rope-cable-row',
    yaw: 122,
    works: const [Region.midBack, Region.lats],
    helps: const [Region.biceps, Region.rearDelt],
    act: (k) {
      final p = seated(k, y: 0.45, legs: false, lean: k.at(12, -4) + k.by(Flaw.swing, k.at(26, -26)), round: k.at(8, -4), reach: k.at(0.04, -0.02), neck: k.at(-8, 0));
      p.legs = Leg(V3(0.13, 0.36, 0.77), knee: V3(0.12, 1, 0.3), toes: V3(0.1, 1, 0.15), sole: V3(0, -0.2, 1));
      p.arms = Arm(k.move(V3(0.06, 0.8, 0.74 + k.by(Flaw.swing, 0.1)), V3(0.2, 0.74, 0.2 - k.by(Flaw.swing, 0.14))), elbow: V3(0.5, -0.5, -1), thumb: V3(0, 1, 0.2));
      final link = (p.grip(1) + p.grip(-1)) * 0.5 + V3(0, 0, k.at(0.11, 0.17));
      final g = Gear();
      rope(g, p, link);
      rowing(g, k, link);
      return Shot(p, g);
    },
    setup: ('Sit with the knees soft, one end of the rope in each hand.', 'Assis, genoux souples, une extrémité de la corde dans chaque main.'),
    go: ('Pull to the ribs and spread the rope.', 'Tirez vers les côtes en écartant la corde.'),
    back: letBack,
    wrong: const [roundedBack, heaving],
  ),
  Move(
    'cable-floor-row',
    yaw: 118,
    pitch: 12,
    works: const [Region.midBack, Region.lats],
    helps: const [Region.biceps, Region.rearDelt],
    act: (k) {
      final p = seated(k, y: 0.12, legs: false, lean: k.at(12, -4) + k.by(Flaw.swing, k.at(22, -24)), round: k.at(8, -2), reach: k.at(0.04, -0.02), neck: k.at(-8, 0));
      p.legs = Leg(V3(0.17, 0.09, 0.8), knee: V3(0.15, 1, 0.2), toes: V3(0.12, 1, 0.15), sole: V3(0, -0.2, 1));
      p.arms = Arm(k.move(V3(0.34, 0.5, 0.72 + k.by(Flaw.swing, 0.08)), V3(0.34, 0.46, 0.2 - k.by(Flaw.swing, 0.12))), elbow: V3(1, -0.2, k.at(-0.2, -1)), thumb: over);
      final g = Gear();
      final bar = handlebar(g, p, 0.46);
      mat(g, -0.3, 0.95);
      pulley(g, k, bar, y: 0.34, z: 1.15);
      return Shot(p, g);
    },
    setup: ('Sit on the floor facing the low pulley, wide grip.', 'Assis au sol face à la poulie basse, prise large.'),
    go: ('Pull the bar to the belly, chest proud.', 'Tirez la barre vers le ventre, poitrine sortie.'),
    back: letBack,
    wrong: const [roundedBack, heaving],
  ),
  Move(
    'kneeling-cable-high-row',
    yaw: 122,
    works: const [Region.midBack, Region.lats],
    helps: const [Region.rearDelt, Region.biceps],
    act: (k) {
      final p = kneeling(-3, lean: k.at(10, 2) - k.by(Flaw.swing, 24 * k.t), neck: -6);
      p.arms = Arm(k.move(p.shoulder(1) + V3(-0.12, 0.33, 0.5), V3(0.21, 0.88, 0.14 - k.by(Flaw.swing, 0.1))), elbow: V3(0.5, -0.8, -0.8), thumb: V3(0, 1, k.at(-0.6, 0.2)));
      final mid = (p.grip(1) + p.grip(-1)) * 0.5;
      final link = mid + (V3(0, 1.75, 1.05) - mid).unit * k.at(0.11, 0.17);
      final g = Gear();
      mat(g, -0.6, 0.3);
      rope(g, p, link);
      tall(g, k, link, z: 1.05, y: 1.75);
      return Shot(p, g);
    },
    setup: ('Kneel facing the high pulley, arms long in front.', 'À genoux face à la poulie haute, bras longs devant vous.'),
    go: ('Pull the elbows down and back.', 'Tirez les coudes vers le bas et l\'arrière.'),
    back: letUp,
    wrong: const [throwing, halfPull],
  ),
  Move(
    'one-arm-kneeling-cable-row',
    yaw: 122,
    near: 1,
    works: const [Region.lats, Region.midBack],
    helps: const [Region.rearDelt, Region.biceps],
    act: (k) {
      final p = kneeling(-3, lean: k.at(10, 2) - k.by(Flaw.swing, 24 * k.t), neck: -6);
      p.leftArm = Arm(k.move(p.shoulder(1) + V3(-0.06, 0.33, 0.5), V3(0.23, 0.86, 0.12 - k.by(Flaw.swing, 0.1))), elbow: V3(0.35, -0.8, -0.8), thumb: V3(0, 1, k.at(-0.6, 0.2)));
      p.rightArm = resting(V3(-0.15, 0.42, 0.12));
      final link = p.grip(1) + (V3(0, 1.75, 1.05) - p.grip(1)).unit * 0.1;
      final g = Gear()
        ..grab(p, 1)
        ..rod(p.grip(1), link, 0.01, Paints.steel);
      mat(g, -0.6, 0.3);
      tall(g, k, link, z: 1.05, y: 1.75);
      return Shot(p, g);
    },
    setup: ('Kneel facing the high pulley, one handle, back straight.', 'À genoux face à la poulie haute, une seule poignée, dos droit.'),
    go: ('Pull the elbow down to the ribs without turning.', 'Tirez le coude vers les côtes sans tourner le buste.'),
    back: letUp,
    wrong: const [throwing, halfPull],
  ),
  Move(
    'incline-cable-row',
    yaw: 112,
    works: const [Region.midBack, Region.lats],
    helps: const [Region.rearDelt, Region.biceps],
    act: (k) {
      final lean = 48.0;
      final base = Pose(hip: V3(0, 0.66, -0.2), lean: lean);
      final p = Pose(hip: base.hip, lean: lean - k.by(Flaw.swing, 24 * k.t), reach: k.at(0.035, -0.02), neck: -14);
      p.legs = foot(0.2, -0.44, kneeOut: 0.3);
      p.arms = Arm(k.move(hang(p, 0.2, 0.42), V3(0.26, 0.8, 0.08)), elbow: V3(0.5, 0.2, -1), thumb: over);
      final g = Gear();
      final bar = handlebar(g, p, 0.3);
      g
        ..pad(base.pelvis(V3(0, 0.02, 0.135)), base.pelvis(V3(0, 0.46, 0.135)), -base.pelvis.r.z, width: 0.26)
        ..rod(base.pelvis(V3(0, 0.36, 0.2)), V3(0, 0.03, 0.34), 0.026, Paints.frame)
        ..rod(base.pelvis(V3(0, 0.08, 0.2)), V3(0, 0.03, -0.1), 0.026, Paints.frame)
        ..rod(V3(0, 0.04, -0.3), V3(0, 0.04, 0.4), 0.026, Paints.frame)
        ..box(V3(0, 0.025, -0.28), 0.4, 0.05, 0.07, Paints.frame)
        ..box(V3(0, 0.025, 0.38), 0.4, 0.05, 0.07, Paints.frame);
      pulley(g, k, bar, y: 0.16, z: 1.05);
      return Shot(p, g);
    },
    setup: ('Chest against an incline bench, facing the low pulley.', 'Poitrine contre un banc incliné, face à la poulie basse.'),
    go: ('Pull the bar to the bench, elbows back.', 'Tirez la barre vers le banc, coudes vers l\'arrière.'),
    back: lowerSlowly,
    wrong: const [heaving, halfPull],
  ),
  Move(
    'one-arm-bent-cable-row',
    yaw: 70,
    near: 1,
    works: const [Region.lats, Region.midBack],
    helps: const [Region.biceps, Region.rearDelt],
    act: (k) {
      final p = _stooped(k, 52);
      p.leftArm = Arm(k.move(V3(0.2, 0.68, 0.46), V3(0.23, 0.92, 0.02)), elbow: p.chest.r(V3(0.3, -0.3, -1)), thumb: ahead);
      final link = p.grip(1) + V3(0, -0.05, 0.09);
      final g = Gear()
        ..grab(p, 1)
        ..rod(p.grip(1), link, 0.01, Paints.steel);
      pulley(g, k, link, z: 1);
      return Shot(p, g);
    },
    setup: ('Bend over facing the low pulley, one hand on the thigh.', 'Buste penché face à la poulie basse, une main sur la cuisse.'),
    go: ('Pull the handle to the hip.', 'Tirez la poignée vers la hanche.'),
    back: letBack,
    wrong: const [roundedBack, heaving],
  ),
  Move(
    'cable-squat-row',
    yaw: 118,
    works: const [Region.midBack, Region.quads],
    helps: const [Region.glutes, Region.lats, Region.biceps],
    act: (k) {
      final low = 1 - k.t;
      final p = Pose(hip: V3(0, k.at(0.5, 0.93), k.at(-0.26, -0.08)), lean: k.at(24, 0) - k.by(Flaw.swing, 26 * k.t), round: k.by(Flaw.roundBack, 44 * low), neck: k.at(-10, 0));
      p.legs = foot(0.17, 0, out: 18, kneeOut: 0.35);
      p.arms = Arm(k.move(p.shoulder(1) + V3(-0.13, 0, 0.58), p.shoulder(1) + V3(0.03, -0.27, 0.13)), elbow: V3(0.4, -0.6, -1), thumb: V3(0, 1, 0.1));
      final link = (p.grip(1) + p.grip(-1)) * 0.5 + V3(0, 0, k.at(0.1, 0.17));
      final g = Gear();
      rope(g, p, link);
      pulley(g, k, link, y: 0.95, z: 1.1);
      return Shot(p, g);
    },
    setup: ('Hold the rope with long arms and sit into a squat.', 'Tenez la corde bras longs et descendez en squat.'),
    go: ('Stand up and pull the rope to the ribs.', 'Remontez en tirant la corde vers les côtes.'),
    back: ('Let the arms go, then sit back down.', 'Tendez les bras, puis redescendez en squat.'),
    wrong: const [roundedBack, throwing],
  ),
  Move(
    'cable-twist-row',
    yaw: 112,
    near: 1,
    works: const [Region.midBack, Region.obliques],
    helps: const [Region.lats, Region.rearDelt, Region.biceps],
    act: (k) {
      final p = standing(k, hip: 0.92, turn: k.at(-24, 30), lean: 4 + k.by(Flaw.swing, 24 - 44 * k.t));
      p.legs = foot(0.18, 0, kneeOut: 0.2);
      p.leftArm = Arm(k.move(p.shoulder(1) + V3(-0.06, -0.16, 0.57), p.shoulder(1) + V3(0.04, -0.24, 0.1)), elbow: V3(0.35, -0.5, -1), thumb: V3.up);
      p.rightArm = idle(p, -1);
      final link = p.grip(1) + V3(0, 0, 0.1);
      final g = Gear()
        ..grab(p, 1)
        ..rod(p.grip(1), link, 0.01, Paints.steel);
      pulley(g, k, link, y: 1.05, z: 1.15);
      return Shot(p, g);
    },
    setup: ('Stand facing the pulley, one handle at chest height.', 'Debout face à la poulie, une poignée à hauteur de poitrine.'),
    go: ('Pull and turn the chest towards the working side.', 'Tirez en tournant le buste du côté qui travaille.'),
    back: letBack,
    wrong: const [leaning, rushed],
  ),
  Move(
    'kayak-cable-row',
    yaw: 128,
    works: const [Region.lats],
    helps: const [Region.obliques, Region.rearDelt, Region.triceps],
    act: (k) {
      final p = seated(k, y: 0.53, lean: k.at(12, 6) - k.by(Flaw.swing, 24 * k.t), feet: 0.2, footZ: 0.42);
      p.leftArm = Arm(k.move(V3(0.24, 1.22, 0.55), V3(0.4, 0.62, 0.02)), elbow: V3(0.8, 0, -0.8), thumb: over);
      p.rightArm = Arm(k.move(V3(-0.24, 1.22, 0.55), V3(0.02, 0.86, 0.34)), elbow: V3(-0.9, -0.5, -0.4), thumb: over);
      final a = p.grip(1), b = p.grip(-1);
      final mid = (a + b) * 0.5, way = (a - b).unit;
      final g = Gear()
        ..stool(p.hip)
        ..rod(mid - (way * 0.38), mid + way * 0.38, 0.015, Paints.steel);
      tall(g, k, mid, z: 1.05);
      return Shot(p, g);
    },
    setup: ('Sit facing the high pulley, bar in both hands like a paddle.', 'Assis face à la poulie haute, barre dans les mains comme une pagaie.'),
    go: ('Paddle down beside one hip. Change sides every rep.', 'Pagayez vers le bas le long d\'une hanche. Changez de côté à chaque fois.'),
    back: letUp,
    wrong: const [throwing, rushed],
  ),
  Move(
    'cable-shrug',
    yaw: 38,
    works: const [Region.traps],
    helps: const [Region.forearms],
    act: (k) {
      final p = standing(k, shrug: k.at(-0.015, 0.09), lean: 1, neck: k.by(Flaw.neck, 6));
      p.legs = foot(0.12, 0);
      p.close = true;
      p.arms = Arm(hang(p, 0.25, 0.15) + V3(0, k.by(Flaw.elbows, 0.13 * k.t), 0), elbow: V3(0.5, 0, -1), thumb: over);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.34), z: 0.55);
      return Shot(p, g);
    },
    setup: ('Stand close to the low pulley, bar against the thighs.', 'Debout près de la poulie basse, barre contre les cuisses.'),
    go: ('Lift the shoulders straight up to the ears.', 'Montez les épaules droit vers les oreilles.'),
    back: ('Lower slowly until the traps are stretched.', 'Redescendez lentement jusqu\'à étirer les trapèzes.'),
    wrong: const [bentArms, rushed],
  ),
  Move(
    'cable-bench-press',
    yaw: 48,
    pitch: 16,
    works: const [Region.chest],
    helps: const [Region.triceps, Region.frontDelt],
    act: (k) => _benchPress(k, 0),
    setup: ('Bench between two low pulleys, handles beside the chest.', 'Banc entre deux poulies basses, poignées de chaque côté de la poitrine.'),
    go: ('Press up and bring the hands together.', 'Poussez vers le haut en rapprochant les mains.'),
    back: openSlowly,
    wrong: const [flaring, halfPull],
  ),
  Move(
    'cable-incline-press',
    yaw: 52,
    pitch: 12,
    works: const [Region.chest, Region.frontDelt],
    helps: const [Region.triceps],
    act: (k) => _benchPress(k, 32),
    setup: ('Incline bench between two low pulleys.', 'Banc incliné entre deux poulies basses.'),
    go: ('Press up over the shoulders, hands coming together.', 'Poussez au-dessus des épaules en rapprochant les mains.'),
    back: openSlowly,
    wrong: const [flaring, archedBack],
  ),
  Move(
    'cable-decline-press',
    yaw: 52,
    pitch: 14,
    works: const [Region.chest],
    helps: const [Region.triceps, Region.frontDelt],
    act: (k) => _benchPress(k, -14),
    setup: ('Decline bench between two low pulleys, legs hooked.', 'Banc décliné entre deux poulies basses, jambes calées.'),
    go: ('Press up over the bottom of the chest.', 'Poussez au-dessus du bas de la poitrine.'),
    back: openSlowly,
    wrong: const [flaring, halfPull],
  ),
  Move(
    'one-arm-cable-press',
    yaw: 44,
    near: 1,
    works: const [Region.chest],
    helps: const [Region.triceps, Region.frontDelt, Region.obliques],
    act: (k) {
      final p = _stride(k, k.at(6, -10));
      final s = p.shoulder(1);
      p.leftArm = Arm(k.move(s + V3(0.15, -0.1, 0.12), s + V3(-0.1, -0.02, 0.59)), elbow: mix(V3(0.6, -0.6, -1), V3(1, 0.6, -0.4), k.by(Flaw.flare, 1)), thumb: over);
      p.rightArm = idle(p, -1);
      final g = Gear()..grab(p, 1);
      tower(g, p.grip(1), V3(0.55, 1.25, -0.7));
      return Shot(p, g);
    },
    setup: ('Back to the pulley, one handle at chest height, opposite foot forward.', 'Dos à la poulie, une poignée à hauteur de poitrine, pied opposé devant.'),
    go: ('Push straight ahead without letting the trunk spin.', 'Poussez droit devant sans laisser le buste partir en rotation.'),
    back: openSlowly,
    wrong: const [flaring, leaning],
  ),
  Move(
    'seated-cable-press',
    yaw: 46,
    works: const [Region.chest],
    helps: const [Region.triceps, Region.frontDelt],
    act: (k) {
      final p = seated(k, y: 0.53, lean: -8, reach: k.at(-0.02, 0.02), feet: 0.22, footZ: 0.4);
      final flare = k.by(Flaw.flare, 1);
      p.arms = Arm(k.move(V3(0.37, 0.88 + 0.09 * flare, 0.12), V3(0.14, 0.92, 0.55)), elbow: mix(V3(0.55, -0.55, -1), V3(1, 0.55, -0.6), flare), thumb: over);
      final g = Gear()
        ..stool(p.hip, back: 0.14)
        ..backrest(seated(Take(0), y: 0.53, lean: -8), from: 0.03, to: 0.56)
        ..rod(V3(0, 0.8, -0.22), V3(0, 0.05, -0.34), 0.024, Paints.frame)
        ..box(V3(0, 0.025, -0.34), 0.46, 0.05, 0.07, Paints.frame)
        ..grab(p, 1)
        ..grab(p, -1);
      tower(g, p.grip(1), V3(0.7, 0.85, -0.6));
      tower(g, p.grip(-1), V3(-0.7, 0.85, -0.6));
      return Shot(p, g);
    },
    setup: ('Seat between two pulleys behind you, handles at chest height.', 'Siège entre deux poulies derrière vous, poignées à hauteur de poitrine.'),
    go: ('Push forward and bring the hands together.', 'Poussez vers l’avant en rapprochant les mains.'),
    back: openSlowly,
    wrong: const [flaring, shrugging],
  ),
  Move(
    'lying-cable-fly',
    yaw: 40,
    pitch: 18,
    works: const [Region.chest],
    helps: const [Region.frontDelt],
    act: (k) => benchFly(k, 0),
    setup: ('Flat bench between two low pulleys, arms open, elbows soft.', 'Banc plat entre deux poulies basses, bras ouverts, coudes souples.'),
    go: ('Close the arms over the chest as if hugging a tree.', 'Refermez les bras au-dessus de la poitrine, comme pour enlacer un arbre.'),
    back: openSlowly,
    wrong: const [
      _bouncy,
      Mistake(Flaw.sag, Spot.shoulders, ('Opening too far', 'Ouvrir trop bas'), ('Stop when the hands are level with the chest.', 'Arrêtez quand les mains sont à hauteur de poitrine.')),
    ],
  ),
  Move(
    'decline-cable-fly',
    yaw: 40,
    pitch: 16,
    works: const [Region.chest],
    helps: const [Region.frontDelt],
    act: (k) => benchFly(k, -14),
    setup: ('Decline bench between two low pulleys, legs hooked.', 'Banc décliné entre deux poulies basses, jambes calées.'),
    go: ('Close the arms over the bottom of the chest.', 'Refermez les bras au-dessus du bas de la poitrine.'),
    back: openSlowly,
    wrong: const [
      _bouncy,
      Mistake(Flaw.sag, Spot.shoulders, ('Opening too far', 'Ouvrir trop bas'), ('Stop when the hands are level with the chest.', 'Arrêtez quand les mains sont à hauteur de poitrine.')),
    ],
  ),
  Move(
    'one-arm-cable-fly',
    yaw: 30,
    near: 1,
    works: const [Region.chest],
    helps: const [Region.frontDelt],
    act: (k) {
      final p = _stride(k, 0);
      final a = rad(k.at(6, 98)), bent = k.by(Flaw.elbows, 1);
      p.leftArm = Arm(
        p.shoulder(1) + V3(cos(a), k.at(-0.02, -0.1), sin(a)).unit * lerp(0.604, 0.41, bent),
        elbow: bent > 0 ? V3(0.6, -0.4, -1) : V3(sin(a), 0.35, -cos(a) * 0.9),
        thumb: V3(0, k.at(0.9, 0.5), k.at(0.4, 1)),
      );
      p.rightArm = idle(p, -1);
      final g = Gear()..grab(p, 1);
      tower(g, p.grip(1), V3(0.98, 1.36, -0.1));
      return Shot(p, g);
    },
    setup: ('Side to the pulley, one arm open at chest height.', 'Poulie sur le côté, un bras ouvert à hauteur de poitrine.'),
    go: ('Bring the hand in front of the chest in a wide arc.', 'Amenez la main devant la poitrine en grand arc de cercle.'),
    back: openSlowly,
    wrong: const [_bouncy, leaning],
  ),
  Move(
    'cable-rear-delt-row',
    yaw: 142,
    works: const [Region.rearDelt, Region.midBack],
    helps: const [Region.traps, Region.biceps],
    act: (k) {
      final p = standing(k, hip: 0.93, z: -0.06, lean: 2 - k.by(Flaw.swing, 22 * k.t), reach: k.at(0.03, -0.02));
      p.legs = foot(0.16, 0, kneeOut: 0.15);
      p.arms = Arm(k.move(V3(0.27, 1.32, 0.52), V3(0.34, 1.29, 0.13 - k.by(Flaw.swing, 0.1))), elbow: V3(1, 0.05, k.at(-0.1, -0.7)), thumb: over);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.4), y: 1.35, z: 1.05);
      return Shot(p, g);
    },
    setup: ('Pulley at shoulder height, wide grip, arms long.', 'Poulie à hauteur d\'épaules, prise large, bras longs.'),
    go: ('Pull towards the collarbones, elbows level with the shoulders.', 'Tirez vers les clavicules, coudes à hauteur des épaules.'),
    back: letBack,
    wrong: const [throwing, halfPull],
  ),
  Move(
    'bent-over-cable-lateral-raise',
    yaw: 24,
    pitch: 12,
    near: 1,
    works: const [Region.rearDelt],
    helps: const [Region.midBack, Region.sideDelt],
    act: (k) {
      final p = _stooped(k, 72);
      final a = rad(k.at(-14, 84));
      p.leftArm = Arm(p.shoulder(1) + V3(sin(a), -cos(a), 0.06).unit * lerp(0.6, 0.4, k.by(Flaw.elbows, k.t)), elbow: V3(cos(a) * 0.3, sin(a), -0.5), thumb: ahead);
      final g = Gear()..grab(p, 1);
      tower(g, p.grip(1), V3(-0.8, 0.16, 0.3));
      return Shot(p, g);
    },
    setup: ('Bend over, side to the low pulley, handle in the far hand.', 'Buste penché, poulie basse sur le côté, poignée dans la main opposée.'),
    go: ('Raise the arm out to the side, up to shoulder height.', 'Montez le bras sur le côté jusqu\'à hauteur d\'épaule.'),
    back: ('Lower slowly, the hand crossing under the chest.', 'Redescendez lentement, la main croise sous la poitrine.'),
    wrong: const [bentArms, roundedBack],
  ),
  Move(
    'seated-cable-rear-raise',
    yaw: 24,
    pitch: 14,
    works: const [Region.rearDelt],
    helps: const [Region.midBack, Region.traps],
    act: (k) {
      final p = seated(k, y: 0.51, lean: 62 - k.by(Flaw.swing, 34 * k.t), round: 8, neck: -14, feet: 0.11, footZ: 0.36);
      final a = rad(k.at(20, 88));
      p.arms = Arm(p.shoulder(1) + V3(sin(a), -cos(a), 0.05).unit * lerp(k.at(0.5, 0.6), 0.4, k.by(Flaw.elbows, k.t)), elbow: V3(cos(a) * 0.4, sin(a), -0.5), thumb: ahead);
      final g = Gear()
        ..stool(p.hip)
        ..grab(p, 1)
        ..grab(p, -1);
      tower(g, p.grip(1), V3(-0.95, 0.12, p.grip(1).z + 0.1));
      tower(g, p.grip(-1), V3(0.95, 0.12, p.grip(1).z + 0.18));
      return Shot(p, g);
    },
    setup: ('Sit on the edge of a bench, chest over the thighs, cables crossed.', 'Assis au bord du banc, buste sur les cuisses, câbles croisés.'),
    go: ('Raise both arms out to the sides.', 'Montez les deux bras sur les côtés.'),
    back: lowerSlowly,
    wrong: const [bentArms, heaving],
  ),
  Move(
    'lying-cable-reverse-fly',
    yaw: 36,
    pitch: 20,
    works: const [Region.rearDelt],
    helps: const [Region.midBack, Region.traps],
    act: (k) {
      final p = onBench(k, 0);
      final a = rad(k.at(100, 6));
      final bent = k.by(Flaw.elbows, k.t);
      p.arms = Arm(p.shoulder(1) + V3(cos(a), sin(a), 0.04) * lerp(0.6, 0.4, bent), elbow: V3(sin(a) + 0.2, -cos(a) - 0.2, 0.2), thumb: behind);
      final g = Gear()
        ..grab(p, 1)
        ..grab(p, -1);
      benchUnder(g, p, 0);
      tower(g, p.grip(1) + V3(0, 0, 0.02), V3(-1.05, 1.9, -0.36));
      tower(g, p.grip(-1) + V3(0, 0, -0.02), V3(1.05, 1.9, -0.44));
      return Shot(p, g);
    },
    setup: ('Lie between two high pulleys, cables crossed over the chest.', 'Allongé entre deux poulies hautes, câbles croisés au-dessus de la poitrine.'),
    go: ('Open the arms wide, elbows almost straight.', 'Ouvrez grand les bras, coudes presque tendus.'),
    back: ('Let the hands come back slowly over the chest.', 'Laissez les mains revenir lentement au-dessus de la poitrine.'),
    wrong: const [bentArms, rushed],
  ),
  Move(
    'cable-internal-rotation',
    yaw: 12,
    pitch: 16,
    near: 1,
    works: const [Region.frontDelt],
    helps: const [Region.chest],
    act: (k) {
      final p = standing(k, tilt: k.by(Flaw.swing, 14 * k.t));
      p.legs = foot(0.12, 0);
      final b = rad(k.at(52, -44)), lift = k.by(Flaw.elbows, k.t);
      p.leftArm = Arm(p.shoulder(1) + V3(0.1 + 0.8 * lift, -1, 0.06).unit * 0.29 + V3(sin(b), 0, cos(b)) * 0.335, elbow: V3(0.3 + lift, -1, -0.6 * cos(b)), thumb: V3.up);
      p.rightArm = idle(p, -1);
      final g = Gear()..grab(p, 1);
      tower(g, p.grip(1), V3(1.05, 1.12, 0.2));
      return Shot(p, g);
    },
    setup: ('Side to the pulley, elbow bent and held against the ribs.', 'Poulie sur le côté, coude plié et collé aux côtes.'),
    go: ('Turn the forearm in, towards the belly.', 'Tournez l\'avant-bras vers l\'intérieur, vers le ventre.'),
    back: ('Let the forearm open slowly.', 'Laissez l\'avant-bras se rouvrir lentement.'),
    wrong: const [Mistake(Flaw.elbows, Spot.elbows, ('Elbow leaving the ribs', 'Coude qui décolle'), ('Hold a small towel under the arm.', 'Coincez une petite serviette sous le bras.')), leaning],
  ),
];
