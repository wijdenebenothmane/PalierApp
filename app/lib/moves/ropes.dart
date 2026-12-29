import 'dart:math';

import 'body.dart';
import 'cables.dart';
import 'core.dart';
import 'faults.dart';
import 'levers.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';
import 'stations.dart';

/// Standing at a high pulley, pushing a bar down.
Shot _pushdown(Take k, {double narrow = 0, double half = 0.27, V3 thumb = over}) {
  final p = standing(k, hip: 0.944, z: -0.02, lean: 9 + k.by(Flaw.swing, 24 * k.t), neck: -4);
  p.legs = foot(0.12, 0);
  p.arms = folded(p, swing(6 + k.by(Flaw.elbows, 52 * (1 - k.t)), 0), swing(k.at(112, 14), -narrow), thumb: thumb);
  final g = Gear();
  tall(g, k, handlebar(g, p, half));
  return Shot(p, g);
}

/// Seated with the forearms on the thighs, only the wrists bend.
Shot _wrists(Take k, V3 thumb) {
  final p = seated(k, y: 0.53, lean: 34, neck: 8, feet: 0.15, footZ: 0.44);
  final bend = rad(k.at(-42, 52)), lift = k.by(Flaw.elbows, 0.14 * k.t);
  final hand = V3(0, sin(bend), cos(bend));
  p.arms = Arm(V3(0.15, 0.655 + lift, 0.475) + hand * gripLength, elbow: V3(0.25, -1, -0.7), thumb: thumb, hand: hand);
  final g = Gear()..stool(p.hip);
  pulley(g, k, handlebar(g, p, 0.24), z: 1.05);
  return Shot(p, g);
}

/// Both hands on one handle, long arms, turning with the trunk from the left to the right.
Gear _chop(Take k, Pose p, double from, double to) {
  final turn = rad(k.at(50, -46)), rise = rad(k.at(from, to));
  final mid = (p.shoulder(1) + p.shoulder(-1)) * 0.5;
  clasp(p, mid + V3(cos(rise) * sin(turn), sin(rise), cos(rise) * cos(turn)) * 0.52, V3(0.5, -1, 0));
  return Gear()..rod(p.grip(1), p.grip(-1), 0.016, Paints.dark);
}

/// The rope of a high pulley held on both sides of the head.
V3 _hood(Gear g, Pose p) {
  p.arms = Arm(p.head(V3(0.115, 0.1, 0.075)), elbow: p.chest.r(V3(0.35, -0.3, 1)), thumb: p.head.r(V3(0.1, -1, 0)));
  final link = p.head(V3(0, 0.27, -0.12));
  rope(g, p, link);
  return link;
}

const _squirming = Mistake(Flaw.swing, Spot.back, ('Only the arms turning', 'Tourner seulement les bras'), ('Turn the chest and the hands together.', 'Tournez la poitrine et les mains ensemble.'));

final ropeMoves = <Move>[
  Move(
    'cable-close-grip-curl',
    yaw: 56,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = curling(k);
      p.arms = folded(p, swing(14 + k.by(Flaw.elbows, 46 * k.t), 2), swing(k.at(26, 138), -17), thumb: under);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.2));
      return Shot(p, g);
    },
    setup: ('Stand at the low pulley, hands close together, palms up.', 'Debout à la poulie basse, mains rapprochées, paumes vers le haut.'),
    go: ('Curl the bar to the chest, elbows still.', 'Montez la barre vers la poitrine, coudes fixes.'),
    back: lowerSlowly,
    wrong: const [elbowsLeaving, swinging],
  ),
  Move(
    'one-arm-cable-curl',
    yaw: 56,
    near: 1,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = curling(k);
      p.leftArm = folded(p, swing(12 + k.by(Flaw.elbows, 46 * k.t), 4), swing(k.at(22, 138), -6), thumb: under);
      p.rightArm = idle(p, -1);
      final g = Gear()..grab(p, 1);
      pulley(g, k, p.grip(1));
      return Shot(p, g);
    },
    setup: ('Low pulley, one handle, palm up, elbow by the ribs.', 'Poulie basse, une poignée, paume vers le haut, coude près des côtes.'),
    go: ('Curl the handle to the shoulder.', 'Montez la poignée vers l\'épaule.'),
    back: lowerSlowly,
    wrong: const [elbowsLeaving, swinging],
  ),
  Move(
    'cable-reverse-curl',
    yaw: 58,
    works: const [Region.forearms, Region.biceps],
    act: (k) {
      final p = curling(k);
      p.arms = folded(p, swing(12 + k.by(Flaw.elbows, 46 * k.t), 2), swing(k.at(24, 132), 0), thumb: over);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.3));
      return Shot(p, g);
    },
    setup: ('Low pulley, palms down, wrists straight.', 'Poulie basse, paumes vers le bas, poignets droits.'),
    go: ('Curl the bar up without bending the wrists.', 'Montez la barre sans casser les poignets.'),
    back: lowerSlowly,
    wrong: const [elbowsLeaving, swinging],
  ),
  Move(
    'cable-drag-curl',
    yaw: 56,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = curling(k);
      p.close = true;
      p.arms = Arm(k.move(hang(p, 0.24, 0.17), V3(0.24, 1.17 + k.by(Flaw.elbows, 0.12), 0.18 + k.by(Flaw.elbows, 0.16))), elbow: V3(0.2, -0.3, -1), thumb: under);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.3));
      return Shot(p, g);
    },
    setup: ('Low pulley, bar against the thighs, palms up.', 'Poulie basse, barre contre les cuisses, paumes vers le haut.'),
    go: ('Drag the bar up along the body, elbows moving back.', 'Faites glisser la barre le long du corps, coudes vers l\'arrière.'),
    back: lowerSlowly,
    wrong: const [
      Mistake(
        Flaw.elbows,
        Spot.elbows,
        ('Bar leaving the body', 'Barre qui s\'éloigne'),
        ('Pull the elbows back so that the bar brushes the shirt.', 'Reculez les coudes pour que la barre frôle le t-shirt.'),
      ),
      swinging,
    ],
  ),
  Move(
    'seated-cable-curl',
    yaw: 58,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = seated(k, y: 0.53, lean: 4 - k.by(Flaw.swing, 24 * k.t), feet: 0.2, footZ: 0.42);
      p.arms = folded(p, swing(16 + k.by(Flaw.elbows, 46 * k.t), 2), swing(k.at(62, 140), 0), thumb: under);
      final g = Gear()..stool(p.hip);
      pulley(g, k, handlebar(g, p, 0.27), z: 0.98);
      return Shot(p, g);
    },
    setup: ('Sit facing the low pulley, back straight, palms up.', 'Assis face à la poulie basse, dos droit, paumes vers le haut.'),
    go: ('Curl the bar from the thighs to the chest.', 'Montez la barre des cuisses à la poitrine.'),
    back: ('Lower slowly to just above the thighs.', 'Redescendez lentement juste au-dessus des cuisses.'),
    wrong: const [elbowsLeaving, swinging],
  ),
  Move(
    'squatting-cable-curl',
    yaw: 60,
    works: const [Region.biceps],
    helps: const [Region.forearms, Region.quads],
    act: (k) {
      final p = Pose(hip: V3(0, 0.42, -0.2), lean: 28 - k.by(Flaw.swing, 26 * k.t), neck: -10);
      p.legs = foot(0.21, 0, out: 26, kneeOut: 0.5);
      p.arms = folded(p, swing(48 + k.by(Flaw.elbows, 40 * k.t), -8), swing(k.at(56, 164), -4), thumb: under);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.24), z: 0.98);
      return Shot(p, g);
    },
    setup: ('Squat down facing the low pulley, elbows inside the knees.', 'Accroupi face à la poulie basse, coudes à l\'intérieur des genoux.'),
    go: ('Curl the bar without moving the elbows.', 'Montez la barre sans bouger les coudes.'),
    back: lowerSlowly,
    wrong: const [elbowsLeaving, swinging],
  ),
  Move(
    'cable-concentration-curl',
    yaw: 40,
    pitch: 12,
    near: 1,
    works: const [Region.biceps],
    act: (k) {
      final p = seated(k, y: 0.51, lean: 38 - k.by(Flaw.swing, 24 * k.t), round: 10, neck: -4, feet: 0.27, footZ: 0.38);
      p.leftArm = folded(p, swing(14 + k.by(Flaw.elbows, 44 * k.t), -8), swing(k.at(30, 146), -14), thumb: under);
      p.rightArm = resting(V3(-0.23, 0.63, 0.3));
      final g = Gear()
        ..stool(p.hip)
        ..grab(p, 1);
      pulley(g, k, p.grip(1), z: 0.98);
      return Shot(p, g);
    },
    setup: ('Sit leaning forward, back of the arm against the inner thigh.', 'Assis penché en avant, arrière du bras contre l\'intérieur de la cuisse.'),
    go: ('Curl the handle to the shoulder and squeeze.', 'Montez la poignée vers l\'épaule et contractez.'),
    back: lowerSlowly,
    wrong: const [elbowsLeaving, swinging],
  ),
  Move(
    'cable-preacher-curl',
    yaw: 60,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) => scott(k, cable: true),
    setup: ('Arms flat on the pad, facing the low pulley, palms up.', 'Bras posés sur le pupitre, face à la poulie basse, paumes vers le haut.'),
    go: ('Curl the bar towards the shoulders.', 'Montez la barre vers les épaules.'),
    back: lowerSlowly,
    wrong: const [elbowsLeaving, rushed],
  ),
  Move(
    'reverse-cable-preacher-curl',
    yaw: 60,
    works: const [Region.forearms, Region.biceps],
    act: (k) => scott(k, cable: true, thumb: over),
    setup: ('Arms flat on the pad, palms down, light weight.', 'Bras posés sur le pupitre, paumes vers le bas, charge légère.'),
    go: ('Curl up with the wrists straight.', 'Montez en gardant les poignets droits.'),
    back: lowerSlowly,
    wrong: const [elbowsLeaving, rushed],
  ),
  Move(
    'pulldown-curl',
    yaw: 74,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = seated(k, lean: -4 - k.by(Flaw.swing, 20 * k.t), neck: -2);
      p.arms = folded(p, swing(104 - k.by(Flaw.elbows, 30 * k.t), 1), swing(k.at(150, 228), -3), thumb: under);
      final g = Gear();
      pulldown(g, k, p, handlebar(g, p, 0.27));
      return Shot(p, g);
    },
    setup: ('Sit at the pulldown, palms facing you, upper arms level.', 'Assis au tirage vertical, paumes vers vous, haut des bras à l\'horizontale.'),
    go: ('Bend only the elbows and bring the bar to the forehead.', 'Pliez seulement les coudes et amenez la barre vers le front.'),
    back: letUp,
    wrong: const [elbowsLeaving, rushed],
  ),
  Move(
    'incline-cable-curl',
    yaw: 56,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = onBench(k, 44);
      p.arms = folded(p, swing(-10 + k.by(Flaw.elbows, 46 * k.t), 7), swing(k.at(-4, 126), 3), thumb: under);
      final g = Gear()
        ..grab(p, 1)
        ..grab(p, -1);
      benchUnder(g, p, 44);
      tower(g, p.grip(1), V3(0.55, 0.14, -0.85));
      tower(g, p.grip(-1), V3(-0.55, 0.14, -0.85));
      return Shot(p, g);
    },
    setup: ('Incline bench with the low pulleys behind you, arms hanging.', 'Banc incliné, poulies basses derrière vous, bras pendants.'),
    go: ('Curl the handles, elbows staying behind the body.', 'Montez les poignées, coudes qui restent derrière le corps.'),
    back: lowerSlowly,
    wrong: const [elbowsLeaving, halfPull],
  ),
  Move(
    'lying-cable-curl',
    yaw: 62,
    pitch: 16,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = Pose(hip: V3(0, 0.12, 0), lean: -88, neck: 4 + k.by(Flaw.neck, 34));
      p.legs = const Leg(V3(0.17, ankleHeight, 0.4), knee: V3(0.1, 1, 0.3));
      p.arms = folded(p, swing(90 + k.by(Flaw.elbows, 50 * k.t), 5), swing(k.at(100, 216), 0), thumb: under);
      final g = Gear();
      mat(g, -0.85, 0.55);
      pulley(g, k, handlebar(g, p, 0.27), z: 1.05);
      return Shot(p, g);
    },
    setup: ('Lie on the floor, feet towards the low pulley, palms up.', 'Allongé au sol, pieds vers la poulie basse, paumes vers le haut.'),
    go: ('Curl the bar to the shoulders, elbows on the floor.', 'Montez la barre vers les épaules, coudes au sol.'),
    back: lowerSlowly,
    wrong: const [elbowsLeaving, rushed],
  ),
  Move(
    'cable-wrist-curl',
    yaw: 52,
    pitch: 16,
    path: false,
    works: const [Region.forearms],
    act: (k) => _wrists(k, under),
    setup: ('Seated at the low pulley, forearms on the thighs, palms up.', 'Assis à la poulie basse, avant-bras sur les cuisses, paumes vers le haut.'),
    go: ('Bend only the wrists to lift the bar.', 'Pliez seulement les poignets pour monter la barre.'),
    back: ('Let the hands go down slowly.', 'Laissez les mains redescendre lentement.'),
    wrong: const [elbowsLeaving, rushed],
  ),
  Move(
    'cable-reverse-wrist-curl',
    yaw: 52,
    pitch: 16,
    path: false,
    works: const [Region.forearms],
    act: (k) => _wrists(k, over),
    setup: ('Seated at the low pulley, forearms on the thighs, palms down.', 'Assis à la poulie basse, avant-bras sur les cuisses, paumes vers le bas.'),
    go: ('Lift the back of the hands towards you.', 'Montez le dos des mains vers vous.'),
    back: ('Let the hands go down slowly.', 'Laissez les mains redescendre lentement.'),
    wrong: const [elbowsLeaving, rushed],
  ),
  Move(
    'cable-behind-back-wrist-curl',
    yaw: 128,
    path: false,
    works: const [Region.forearms],
    act: (k) {
      final p = standing(k, lean: 2 + k.by(Flaw.swing, 22 * k.t));
      p.legs = foot(0.13, 0);
      final bend = rad(k.at(-5, 72));
      final hand = V3(0, -cos(bend), -sin(bend));
      final wrist = V3(0.25, p.shoulder(1).y - 0.525 + k.by(Flaw.elbows, 0.12 * k.t), -0.14);
      p.arms = Arm(wrist + hand * gripLength, elbow: V3(0.5, 0, -1), thumb: over, hand: hand);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.34), z: -0.7);
      return Shot(p, g);
    },
    setup: ('Back to the low pulley, bar behind you, palms facing back.', 'Dos à la poulie basse, barre derrière vous, paumes vers l\'arrière.'),
    go: ('Curl the wrists up, arms still.', 'Pliez les poignets vers le haut, bras immobiles.'),
    back: ('Let the hands go down slowly.', 'Laissez les mains redescendre lentement.'),
    wrong: const [bentArms, leaning],
  ),
  Move(
    'v-bar-pushdown',
    yaw: 90,
    works: const [Region.triceps],
    act: (k) => _pushdown(k, narrow: 17, half: 0.16),
    setup: ('High pulley, hands close on the V bar, elbows by the ribs.', 'Poulie haute, mains rapprochées sur la barre en V, coudes près des côtes.'),
    go: ('Push down until the arms are straight.', 'Poussez vers le bas jusqu\'aux bras tendus.'),
    back: letUp,
    wrong: const [elbowsLeaving, leaning],
  ),
  Move(
    'reverse-grip-pushdown',
    yaw: 90,
    works: const [Region.triceps],
    helps: const [Region.forearms],
    act: (k) => _pushdown(k, thumb: under),
    setup: ('High pulley, palms up, elbows by the ribs.', 'Poulie haute, paumes vers le haut, coudes près des côtes.'),
    go: ('Straighten the arms and squeeze the triceps.', 'Tendez les bras et contractez les triceps.'),
    back: letUp,
    wrong: const [elbowsLeaving, leaning],
  ),
  Move(
    'cable-triceps-kickback',
    yaw: 72,
    near: 1,
    works: const [Region.triceps],
    act: (k) {
      final p = Pose(hip: V3(0, 0.865, -0.19), lean: 58 - k.by(Flaw.swing, 28 * k.t), neck: -14);
      p.legs = foot(0.16, 0, kneeOut: 0.15);
      p.rightArm = resting(V3(-0.17, 0.6, 0.08));
      p.leftArm = folded(p, swing(-72 + k.by(Flaw.elbows, 62 * (1 - k.t)), 4), swing(k.at(22, -74), 2), thumb: V3.forward);
      final g = Gear()..grab(p, 1);
      pulley(g, k, p.grip(1), y: 0.45, z: 1);
      return Shot(p, g);
    },
    setup: ('Bend over facing the pulley, upper arm along the body.', 'Buste penché face à la poulie, haut du bras le long du corps.'),
    go: ('Straighten the arm behind you.', 'Tendez le bras derrière vous.'),
    back: ('Bend the elbow slowly, upper arm still.', 'Pliez le coude lentement, haut du bras immobile.'),
    wrong: const [elbowsLeaving, rushed],
  ),
  Move(
    'cable-rear-drive',
    yaw: 74,
    works: const [Region.triceps, Region.rearDelt],
    helps: const [Region.lats],
    act: (k) {
      final p = standing(k, hip: 0.93, z: -0.02, lean: 12 + k.by(Flaw.swing, 24 * k.t), neck: -6);
      p.legs = foot(0.13, 0);
      p.arms = stretched(p, swing(k.at(42, -34), 9), elbow: V3(0.4, 0, -1), thumb: over, length: k.flaw == Flaw.elbows ? lerp(0.44, 0.5, k.t) : 0.612);
      final g = Gear()
        ..grab(p, 1)
        ..grab(p, -1);
      tower(g, p.grip(1), V3(0.42, 1.25, 0.95));
      tower(g, p.grip(-1), V3(-0.42, 1.25, 0.95));
      return Shot(p, g);
    },
    setup: ('Face the pulleys, arms straight, palms facing back.', 'Face aux poulies, bras tendus, paumes vers l\'arrière.'),
    go: ('Push the hands back past the hips.', 'Poussez les mains vers l\'arrière, au-delà des hanches.'),
    back: ('Let the arms come forward slowly.', 'Laissez les bras revenir lentement vers l\'avant.'),
    wrong: const [bentArms, leaning],
  ),
  Move(
    'kneeling-cable-triceps-extension',
    yaw: 112,
    works: const [Region.triceps],
    act: (k) {
      final p = kneeling(4, lean: 32, neck: -10, round: -k.by(Flaw.arch, 34));
      p.arms = folded(p, swing(140 - k.by(Flaw.elbows, 40), -2), swing(k.at(236, 134), k.at(-6, 2)), thumb: swing(k.at(326, 224)));
      final mid = (p.grip(1) + p.grip(-1)) * 0.5;
      final link = mid + (V3(0, 1.25, -1) - mid).unit * 0.14;
      final g = Gear();
      mat(g, -0.6, 0.4);
      rope(g, p, link);
      tall(g, k, link, y: 1.25, z: -1);
      return Shot(p, g);
    },
    setup: ('Kneel with your back to the pulley, elbows beside the head.', 'À genoux dos à la poulie, coudes de chaque côté de la tête.'),
    go: ('Straighten the arms in front of you.', 'Tendez les bras devant vous.'),
    back: ('Bend the elbows slowly behind the head.', 'Pliez les coudes lentement derrière la tête.'),
    wrong: const [archedBack, elbowsLeaving],
  ),
  Move(
    'incline-cable-triceps-extension',
    yaw: 70,
    pitch: 12,
    works: const [Region.triceps],
    act: (k) {
      final p = onBench(k, 32);
      p.arms = folded(p, swing(192 - k.by(Flaw.elbows, 46 * (1 - k.t)), 0), swing(k.at(294, 190), -2), thumb: over);
      final g = Gear();
      final bar = handlebar(g, p, 0.25);
      benchUnder(g, p, 32);
      pulley(g, k, bar, y: 0.4, z: -1.3);
      return Shot(p, g);
    },
    setup: ('Incline bench, low pulley behind the head, elbows to the ceiling.', 'Banc incliné, poulie basse derrière la tête, coudes vers le plafond.'),
    go: ('Straighten the arms upwards.', 'Tendez les bras vers le haut.'),
    back: ('Bend the elbows and let the bar go behind the forehead.', 'Pliez les coudes et laissez la barre passer derrière le front.'),
    wrong: const [elbowsLeaving, rushed],
  ),
  Move(
    'lying-cable-triceps-extension',
    yaw: 70,
    pitch: 16,
    works: const [Region.triceps],
    act: (k) {
      final p = onBench(k, 0);
      p.arms = folded(p, swing(198 - k.by(Flaw.elbows, 50 * (1 - k.t)), 0), swing(k.at(302, 194), -2), thumb: over);
      final g = Gear();
      final bar = handlebar(g, p, 0.25);
      benchUnder(g, p, 0);
      pulley(g, k, bar, y: 0.3, z: -1.4);
      return Shot(p, g);
    },
    setup: ('Lie with the low pulley behind the head, arms up.', 'Allongé, poulie basse derrière la tête, bras levés.'),
    go: ('Straighten the arms without moving the elbows.', 'Tendez les bras sans bouger les coudes.'),
    back: ('Bend the elbows and lower the bar to the forehead.', 'Pliez les coudes et descendez la barre vers le front.'),
    wrong: const [elbowsLeaving, rushed],
  ),
  Move(
    'one-arm-overhead-cable-extension',
    yaw: 112,
    near: 1,
    works: const [Region.triceps],
    act: (k) {
      final p = standing(k, hip: 0.93, lean: 6 + k.by(Flaw.swing, 22 * k.t), neck: -4);
      p.leftLeg = foot(0.1, -0.16, out: 12);
      p.rightLeg = foot(0.1, 0.2, out: 6).mirrored;
      p.leftArm = folded(p, swing(166 - k.by(Flaw.elbows, 26 * (1 - k.t)), 6), swing(k.at(296, 172), k.at(-4, 2)), thumb: swing(k.at(386, 262)));
      p.rightArm = idle(p, -1);
      final g = Gear()..grab(p, 1);
      pulley(g, k, p.grip(1), y: 0.5, z: -0.8);
      return Shot(p, g);
    },
    setup: ('Back to the low pulley, one elbow pointing up beside the head.', 'Dos à la poulie basse, un coude pointé vers le haut près de la tête.'),
    go: ('Straighten the arm overhead.', 'Tendez le bras au-dessus de la tête.'),
    back: ('Lower the hand slowly behind the neck.', 'Redescendez la main lentement derrière la nuque.'),
    wrong: const [elbowsLeaving, leaning],
  ),
  Move(
    'seated-cable-crunch',
    yaw: 68,
    path: false,
    works: const [Region.abs],
    helps: const [Region.obliques],
    act: (k) {
      final flat = k.by(Flaw.swing, k.t);
      final p = seated(k, y: 0.53, lean: k.at(-2, 14) + 34 * flat, round: k.at(4, 66) - 58 * flat, neck: k.at(4, 14), feet: 0.18, footZ: 0.42);
      final g = Gear()..stool(p.hip);
      tall(g, k, _hood(g, p), z: -0.62);
      return Shot(p, g);
    },
    setup: ('Sit with your back to the high pulley, rope beside the head.', 'Assis dos à la poulie haute, corde de chaque côté de la tête.'),
    go: ('Curl the ribs towards the pelvis and breathe out.', 'Enroulez les côtes vers le bassin en soufflant.'),
    back: uncurl,
    wrong: const [hipsDoing, jerking],
  ),
  Move(
    'standing-cable-crunch',
    yaw: 68,
    path: false,
    works: const [Region.abs],
    helps: const [Region.obliques],
    act: (k) {
      final flat = k.by(Flaw.swing, k.t);
      final p = standing(k, hip: 0.92, z: k.at(0, -0.05), lean: k.at(2, 20) + 30 * flat, round: k.at(4, 66) - 58 * flat, neck: k.at(4, 14));
      p.legs = foot(0.15, 0, kneeOut: 0.2);
      final g = Gear();
      tall(g, k, _hood(g, p), z: -0.62, y: 2.1);
      return Shot(p, g);
    },
    setup: ('Stand with your back to the high pulley, rope beside the head.', 'Debout dos à la poulie haute, corde de chaque côté de la tête.'),
    go: ('Round the back and bring the ribs to the pelvis.', 'Arrondissez le dos et amenez les côtes vers le bassin.'),
    back: uncurl,
    wrong: const [hipsDoing, jerking],
  ),
  Move(
    'cable-reverse-crunch',
    yaw: 66,
    pitch: 14,
    path: false,
    works: const [Region.abs],
    helps: const [Region.obliques],
    act: (k) {
      final curl = part(k.t, 0.4, 1) * (k.flaw == Flaw.swing ? 0 : 1);
      final p = Pose(hip: V3(0, 0.142 + 0.06 * curl, 0), lean: -90 - 22 * curl, round: 26 * curl, neck: 4);
      final a = k.at(128, 222);
      final knee = p.hipJoint(1) + swing(a) * thighLength;
      p.legs = through(p.hipJoint(1), knee, knee + swing(a - k.at(74, 100)) * shinLength, follow: 100);
      p.arms = Arm(V3(0.38, 0.04, 0.06), elbow: V3(1, 0.3, 0), thumb: over, hand: V3(0, -0.05, 1), open: true);
      final a1 = p.legFrames[0].foot.o, a2 = p.legFrames[1].foot.o;
      final link = (a1 + a2) * 0.5 + V3(0, 0, 0.12);
      final g = Gear()
        ..rod(a1, link, 0.012, Paints.pad)
        ..rod(a2, link, 0.012, Paints.pad);
      mat(g, -0.85, 0.3);
      pulley(g, k, link, z: 1.2);
      return Shot(p, g);
    },
    setup: ('Lie down, strap of the low pulley around the ankles, knees bent.', 'Allongé, sangle de la poulie basse autour des chevilles, genoux pliés.'),
    go: ('Bring the knees to the chest and lift the hips.', 'Amenez les genoux vers la poitrine et décollez le bassin.'),
    back: ('Lower the hips, then the legs, slowly.', 'Reposez le bassin, puis les jambes, lentement.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.hips, ('Hips staying down', 'Bassin qui reste au sol'), ('Finish by lifting the hips a few centimetres.', 'Terminez en décollant le bassin de quelques centimètres.')),
      legsDropping,
    ],
  ),
  Move(
    'cable-side-bend',
    yaw: 10,
    path: false,
    near: 1,
    works: const [Region.obliques],
    helps: const [Region.abs],
    act: (k) {
      final p = standing(k, tilt: k.at(20, -16), lean: 1 + k.by(Flaw.swing, 26));
      p.legs = foot(0.13, 0);
      final s = p.shoulder(1);
      p.leftArm = Arm(s + V3(0.12, -0.6, 0.03), elbow: V3(0.4, 0, -1), thumb: V3.forward);
      p.rightArm = Arm(p.pelvis(V3(-0.17, 0.1, 0.06)), elbow: V3(-1, 0, -0.5), thumb: V3(0, 0.4, -1));
      final g = Gear()..grab(p, 1);
      tower(g, p.grip(1), V3(0.85, 0.14, 0.03));
      return Shot(p, g);
    },
    setup: ('Side to the low pulley, handle in the near hand, other hand on the hip.', 'Poulie basse sur le côté, poignée dans la main proche, l\'autre main sur la hanche.'),
    go: ('Straighten up, then bend a little to the other side.', 'Redressez-vous, puis penchez-vous un peu de l\'autre côté.'),
    back: ('Let the weight pull you back slowly.', 'Laissez la charge vous ramener lentement.'),
    wrong: const [folding, shortSteps],
  ),
  Move(
    'cable-side-crunch',
    yaw: 14,
    path: false,
    near: 1,
    works: const [Region.obliques],
    helps: const [Region.abs],
    act: (k) {
      final p = standing(k, hip: 0.925, tilt: k.at(-6, 26), lean: 2 + k.by(Flaw.swing, 26), neck: 4);
      p.legs = foot(0.15, 0);
      p.leftArm = Arm(p.head(V3(0.2, 0.1, 0.06)), elbow: p.chest.r(V3(1, -1, 0.3)), thumb: p.head.r(V3(0, 0, -1)));
      p.rightArm = Arm(p.pelvis(V3(-0.17, 0.1, 0.06)), elbow: V3(-1, 0, -0.5), thumb: V3(0, 0.4, -1));
      final g = Gear()..grab(p, 1);
      tower(g, p.grip(1), V3(0.85, 1.95, 0.05));
      return Shot(p, g);
    },
    setup: ('Side to the high pulley, handle beside the head.', 'Poulie haute sur le côté, poignée près de la tête.'),
    go: ('Bring the elbow down towards the hip.', 'Amenez le coude vers la hanche.'),
    back: ('Come back up slowly until the side is stretched.', 'Remontez lentement jusqu\'à étirer le flanc.'),
    wrong: const [folding, shortSteps],
  ),
  Move(
    'cable-twist',
    yaw: 14,
    pitch: 14,
    works: const [Region.obliques, Region.abs],
    helps: const [Region.frontDelt],
    act: (k) {
      final flat = k.by(Flaw.swing, 1);
      final p = standing(k, hip: 0.915, turn: k.at(38, -36) * (1 - flat), lean: 2);
      p.legs = foot(0.22, 0, kneeOut: 0.2);
      final g = _chop(k, p, -8, -8);
      tower(g, p.grip(1), V3(1.05, 1.3, 0.4));
      return Shot(p, g);
    },
    setup: ('Side to the pulley at chest height, arms long in front.', 'Poulie sur le côté à hauteur de poitrine, bras longs devant vous.'),
    go: ('Turn the trunk to the other side, hips steady.', 'Tournez le buste de l\'autre côté, hanches stables.'),
    back: ('Come back slowly, resisting the cable.', 'Revenez lentement en freinant le câble.'),
    wrong: const [_squirming, rushed],
  ),
  Move(
    'cable-seated-twist',
    yaw: 14,
    pitch: 14,
    works: const [Region.obliques, Region.abs],
    act: (k) {
      final flat = k.by(Flaw.swing, 1);
      final p = Pose(hip: V3(0, 0.53, 0), turn: k.at(34, -32) * (1 - flat), lean: 2);
      p.legs = foot(0.2, 0.42, kneeOut: 0.15);
      final g = _chop(k, p, -10, -10)..stool(p.hip);
      tower(g, p.grip(1), V3(1.05, 0.88, 0.4));
      return Shot(p, g);
    },
    setup: ('Sit side to the pulley, back tall, feet flat.', 'Assis, poulie sur le côté, dos droit, pieds à plat.'),
    go: ('Turn the chest to the other side, arms long.', 'Tournez la poitrine de l\'autre côté, bras longs.'),
    back: ('Come back slowly, resisting the cable.', 'Revenez lentement en freinant le câble.'),
    wrong: const [_squirming, rushed],
  ),
  Move(
    'low-cable-woodchop',
    yaw: 14,
    pitch: 12,
    works: const [Region.obliques, Region.abs],
    helps: const [Region.frontDelt, Region.glutes],
    act: (k) {
      final flat = k.by(Flaw.swing, 1);
      final p = Pose(hip: V3(0, k.at(0.85, 0.925), 0), turn: k.at(34, -32) * (1 - flat), lean: k.at(16, -2), round: k.at(12, 0), neck: k.at(4, -4));
      p.legs = foot(0.24, 0, out: 14, kneeOut: 0.2);
      final g = _chop(k, p, -46, 30);
      tower(g, p.grip(1), V3(1.02, 0.14, 0.42));
      return Shot(p, g);
    },
    setup: ('Side to the low pulley, both hands on the handle, knees soft.', 'Poulie basse sur le côté, deux mains sur la poignée, genoux souples.'),
    go: ('Lift across the body, up to the other shoulder.', 'Montez en diagonale jusqu\'au-dessus de l\'épaule opposée.'),
    back: ('Come back down slowly along the same line.', 'Redescendez lentement sur la même ligne.'),
    wrong: const [_squirming, rushed],
  ),
  Move(
    'cable-deadlift',
    yaw: 62,
    works: const [Region.glutes, Region.hamstrings],
    helps: const [Region.lowerBack, Region.quads, Region.traps],
    act: (k) {
      final low = 1 - k.t;
      final p = standing(k, hip: k.at(0.72, 0.945), z: k.at(-0.28, 0), lean: 52 * low, neck: -20 * low);
      p.legs = foot(0.14, -0.02, kneeOut: 0.18);
      p.close = true;
      p.arms = Arm(hang(p, 0.24, k.at(0.17, 0.14)), elbow: V3(0.3, 0, -1), thumb: over);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.32), y: 0.12, z: 0.6);
      return Shot(p, g);
    },
    setup: ('Facing the low pulley, back flat, arms straight.', 'Face à la poulie basse, dos plat, bras tendus.'),
    go: ('Stand up by bringing the hips forward.', 'Redressez-vous en avançant les hanches.'),
    back: ('Push the hips back and go down slowly.', 'Reculez les hanches et redescendez lentement.'),
    wrong: const [roundedBack, rushed],
  ),
  Move(
    'cable-calf-raise',
    yaw: 60,
    path: false,
    works: const [Region.calves],
    act: (k) {
      final leg = onToes(0.1, 0.06, k.at(-20, 38), y: 0.125);
      final bend = k.by(Flaw.lock, 1) * (1 - k.t);
      final p = Pose(hip: V3(0, leg.ankle.y + 0.863 - 0.1 * bend, leg.ankle.z + 0.01), lean: 2);
      p.legs = Leg(leg.ankle, knee: V3(0.05, 0, 1), toes: leg.toes, sole: leg.sole);
      p.close = true;
      p.arms = Arm(hang(p, 0.25, 0.14), elbow: V3(0.4, 0, -1), thumb: over);
      final g = Gear()..box(V3(0, 0.0625, 0.11), 0.6, 0.125, 0.18, Paints.frame);
      pulley(g, k, handlebar(g, p, 0.33), z: 0.66);
      return Shot(p, g);
    },
    setup: ('Balls of the feet on a block, bar of the low pulley in the hands.', 'Avant des pieds sur une cale, barre de la poulie basse dans les mains.'),
    go: ('Rise as high as you can on the toes.', 'Montez le plus haut possible sur la pointe des pieds.'),
    back: heelsDown,
    wrong: const [shortSteps, bouncing],
  ),
  Move(
    'assisted-nordic-curl',
    yaw: 74,
    lowerFirst: true,
    path: false,
    works: const [Region.hamstrings],
    helps: const [Region.glutes, Region.calves],
    act: (k) {
      final angle = k.at(2, 62);
      final fold = k.by(Flaw.swing, 34 * k.t);
      final p = kneeling(angle - fold, lean: angle + 0.5 * fold, neck: -6, round: -k.by(Flaw.arch, 34));
      p.arms = onChest(p);
      final back = p.chest(V3(0, 0.12, -0.13));
      final g = Gear()
        ..box(p.chest(V3(0, 0.12, 0)), 0.33, 0.05, 0.25, Paints.dark, r: p.chest.r, round: 0.02)
        ..roller(V3(0, 0.17, -0.36), half: 0.24)
        ..rod(V3(0.26, 0.17, -0.36), V3(0.26, 0.03, -0.36), 0.02, Paints.frame)
        ..rod(V3(-0.26, 0.17, -0.36), V3(-0.26, 0.03, -0.36), 0.02, Paints.frame);
      mat(g, -0.6, 0.3);
      tall(g, k, back, z: -1.05, y: 1.9);
      return Shot(p, g);
    },
    setup: ('Kneel with the ankles locked, belt of the high pulley around the chest.', 'À genoux, chevilles bloquées, ceinture de la poulie haute autour de la poitrine.'),
    go: ('Let the body go forward slowly, straight from knees to head.', 'Laissez le corps partir vers l\'avant lentement, droit des genoux à la tête.'),
    back: ('Pull yourself back up with the hamstrings, helped by the cable.', 'Remontez avec les ischios, aidé par le câble.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.hips, ('Folding at the hips', 'Se plier aux hanches'), ('Squeeze the glutes and keep the hips open.', 'Serrez les fessiers et gardez les hanches ouvertes.')),
      archedBack,
    ],
  ),
];
