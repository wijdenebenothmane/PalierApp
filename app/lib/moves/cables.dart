import 'dart:math';

import 'body.dart';
import 'chest.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';
import 'stations.dart';

const _behind = V3(0, 0, -1);

/// The arm that does not work, hanging along the body.
Arm _idle(Pose p, int side) => Arm(
  hang(p, side * 0.27, p.shoulder(side).z + 0.03, side: side, slack: 0.02),
  elbow: V3(side * 0.4, 0, -1),
  thumb: ahead,
);

Pose _pulling(Take k) => seated(k, lean: k.at(-4, -20) - k.by(Flaw.swing, 28 * k.t), shrug: k.at(0.035, -0.012), neck: -4);

const _throwing = Mistake(
  Flaw.swing,
  Spot.back,
  ('Throwing the body back', 'Se jeter en arrière'),
  ('Lean back a touch, then stop moving. Only the arms travel.', 'Penchez-vous à peine, puis ne bougez plus. Seuls les bras travaillent.'),
);

const _elbowsLeaving = Mistake(
  Flaw.elbows,
  Spot.elbows,
  ('Elbows moving', 'Coudes qui bougent'),
  ('Fix the upper arms in place. The elbow is a hinge, nothing else.', 'Fixez le haut des bras. Le coude est une charnière, rien de plus.'),
);

const _turning = Mistake(
  Flaw.swing,
  Spot.back,
  ('Leaning to help', 'S\'aider en se penchant'),
  ('Stand tall and brace the belly. Take one plate off if you must lean.', 'Restez droit, ventre gainé. Retirez une plaque s\'il faut se pencher.'),
);

/// Standing at a low pulley, only the elbows bend.
Pose _curling(Take k) {
  final p = standing(k, lean: 2 + k.by(Flaw.swing, 16 - 40 * k.t));
  p.legs = foot(0.12, 0);
  return p;
}

/// The two hands on one short handle, at [at].
void _clasp(Pose p, V3 at, V3 elbow) {
  p.leftArm = Arm(at + V3(0.012, 0.035, 0), elbow: elbow, thumb: V3.up);
  p.rightArm = Arm(at + V3(-0.012, -0.035, 0), elbow: elbow.mirrored, thumb: V3.up);
}

final cableMoves = <Move>[
  Move(
    'close-grip-pulldown',
    yaw: 142,
    works: const [Region.lats],
    helps: const [Region.biceps, Region.midBack, Region.rearDelt],
    act: (k) {
      final p = _pulling(k);
      p.arms = Arm(k.move(press(p, 0.06, 0.12), V3(0.06, 0.92, 0.13 - k.by(Flaw.swing, 0.12))), elbow: V3(0.3, -1, k.at(0.2, -0.2)), thumb: _behind);
      final link = (p.grip(1) + p.grip(-1)) * 0.5 + V3(0, 0.1, 0);
      final g = Gear()
        ..grab(p, 1)
        ..grab(p, -1)
        ..rod(p.grip(1), link, 0.012, Paints.steel)
        ..rod(p.grip(-1), link, 0.012, Paints.steel);
      pulldown(g, k, p, link);
      return Shot(p, g);
    },
    setup: ('Close handle, palms facing each other, thighs locked under the pads.', 'Poignée serrée, paumes face à face, cuisses calées sous les boudins.'),
    go: ('Pull the handle to the top of the chest, elbows sliding along the ribs.', 'Tirez la poignée vers le haut de la poitrine, coudes le long des côtes.'),
    back: ('Let it rise slowly until the arms are long.', 'Laissez remonter lentement jusqu\'aux bras tendus.'),
    wrong: const [_throwing, halfPull],
  ),
  Move(
    'underhand-pulldown',
    yaw: 142,
    works: const [Region.lats],
    helps: const [Region.biceps, Region.midBack],
    act: (k) {
      final p = _pulling(k);
      p.arms = Arm(k.move(press(p, 0.2, 0.12), V3(0.2, 0.92, 0.1 - k.by(Flaw.swing, 0.12))), elbow: V3(0.1, -1, k.at(0.2, -0.3)), thumb: under);
      final g = Gear();
      pulldown(g, k, p, handlebar(g, p, 0.36));
      return Shot(p, g);
    },
    setup: ('Palms towards you, hands at shoulder width, chest up.', 'Paumes vers vous, mains à largeur d\'épaules, poitrine sortie.'),
    go: ('Drive the elbows down in front of the ribs until the bar reaches the chest.', 'Tirez les coudes vers le bas, devant les côtes, jusqu\'à amener la barre à la poitrine.'),
    back: ('Straighten the arms slowly and feel the back stretch.', 'Tendez les bras lentement et sentez le dos s\'étirer.'),
    wrong: const [_throwing, halfPull],
  ),
  Move(
    'neutral-grip-pulldown',
    yaw: 145,
    works: const [Region.lats],
    helps: const [Region.biceps, Region.midBack, Region.rearDelt],
    act: (k) {
      final p = _pulling(k);
      p.arms = Arm(k.move(press(p, 0.25, 0.1), V3(0.25, 0.92, 0.08 - k.by(Flaw.swing, 0.12))), elbow: V3(0.25, -1, k.at(0.1, -0.3)), thumb: _behind);
      final mid = (p.grip(1) + p.grip(-1)) * 0.5;
      final bar = mid + V3(0, 0.06, 0);
      final g = Gear()..rod(bar - V3(0.32, 0, 0), bar + V3(0.32, 0, 0), 0.015, Paints.steel);
      for (final s in [1, -1]) {
        g
          ..grab(p, s)
          ..rod(p.grip(s), p.grip(s) + V3(0, 0.06, 0), 0.012, Paints.steel);
      }
      pulldown(g, k, p, bar);
      return Shot(p, g);
    },
    setup: (
      'Bar with parallel handles, palms facing each other, hands a little wider than the shoulders.',
      'Barre à poignées parallèles, paumes face à face, mains un peu plus larges que les épaules.',
    ),
    go: ('Pull the elbows down to your sides until the handles reach the chest.', 'Tirez les coudes vers les flancs jusqu\'à amener les poignées à la poitrine.'),
    back: ('Resist on the way up, shoulders last.', 'Freinez la remontée, les épaules en dernier.'),
    wrong: const [_throwing, halfPull],
  ),
  Move(
    'one-arm-pulldown',
    yaw: 142,
    near: 1,
    works: const [Region.lats],
    helps: const [Region.biceps, Region.midBack, Region.rearDelt],
    act: (k) {
      final p = _pulling(k);
      p.leftArm = Arm(k.move(press(p, 0.15, 0.12), V3(0.25, 0.92, 0.08 - k.by(Flaw.swing, 0.12))), elbow: V3(0.25, -1, k.at(0.1, -0.3)), thumb: _behind);
      p.rightArm = Arm(V3(-0.15, 0.68, 0.18), elbow: V3(-0.6, -0.4, -1), thumb: ahead);
      final link = p.grip(1) + V3(0, 0.1, 0);
      final g = Gear()
        ..grab(p, 1)
        ..rod(p.grip(1), link, 0.012, Paints.steel);
      pulldown(g, k, p, link);
      return Shot(p, g);
    },
    setup: ('One handle in one hand, the other hand on the thigh, torso facing the machine.', 'Une poignée dans une main, l\'autre main sur la cuisse, buste face à la machine.'),
    go: ('Pull the elbow down to the hip without turning the torso.', 'Tirez le coude vers la hanche sans tourner le buste.'),
    back: ('Let the arm go long until the side of the back stretches.', 'Laissez le bras s\'allonger jusqu\'à étirer le côté du dos.'),
    wrong: const [_throwing, halfPull],
  ),
  Move(
    'wide-grip-cable-row',
    yaw: 122,
    works: const [Region.midBack, Region.rearDelt],
    helps: const [Region.lats, Region.biceps, Region.traps],
    act: (k) {
      final p = seated(k, y: 0.45, legs: false, lean: k.at(12, -4) + k.by(Flaw.swing, k.at(26, -26)), round: k.at(8, -4), reach: k.at(0.04, -0.02), neck: k.at(-8, 0));
      p.legs = Leg(V3(0.13, 0.36, 0.77), knee: V3(0.12, 1, 0.3), toes: V3(0.1, 1, 0.15), sole: V3(0, -0.2, 1));
      p.arms = Arm(k.move(V3(0.34, 0.8, 0.7 + k.by(Flaw.swing, 0.12)), V3(0.34, 0.76, 0.2 - k.by(Flaw.swing, 0.14))), elbow: V3(1, -0.25, k.at(-0.2, -1)), thumb: over);
      final g = Gear();
      rowing(g, k, handlebar(g, p, 0.46));
      return Shot(p, g);
    },
    setup: ('Long bar, hands wider than the shoulders, feet on the plate, back straight.', 'Barre longue, mains plus larges que les épaules, pieds sur la plaque, dos droit.'),
    go: ('Pull the bar to the bottom of the chest, elbows out, and pinch the shoulder blades.', 'Tirez la barre vers le bas de la poitrine, coudes ouverts, et serrez les omoplates.'),
    back: ('Let the arms go long without bending over.', 'Laissez les bras s\'allonger sans vous pencher.'),
    wrong: const [
      Mistake(
        Flaw.swing,
        Spot.back,
        ('Rowing with the lower back', 'Ramer avec les lombaires'),
        ('Keep the torso almost still: only a few degrees.', 'Gardez le buste presque immobile : quelques degrés, pas plus.'),
      ),
      roundedBack,
    ],
  ),
  Move(
    'one-arm-cable-row',
    yaw: 122,
    near: 1,
    works: const [Region.lats, Region.midBack],
    helps: const [Region.biceps, Region.rearDelt],
    act: (k) {
      final p = seated(k, y: 0.45, legs: false, lean: k.at(10, -4) + k.by(Flaw.swing, k.at(26, -26)), round: k.at(6, -4), reach: k.at(0.03, -0.02), neck: k.at(-8, 0));
      p.legs = Leg(V3(0.13, 0.36, 0.77), knee: V3(0.12, 1, 0.3), toes: V3(0.1, 1, 0.15), sole: V3(0, -0.2, 1));
      p.leftArm = Arm(k.move(V3(0.08, 0.78, 0.72 + k.by(Flaw.swing, 0.12)), V3(0.2, 0.68, 0.17 - k.by(Flaw.swing, 0.14))), elbow: V3(0.22, -0.55, -1), thumb: V3(0, 1, 0.25));
      p.rightArm = Arm(V3(-0.16, 0.65, 0.29), elbow: V3(-0.7, -0.5, -1), thumb: V3(1, 0, 0.3));
      final link = p.grip(1) + V3(0, 0, 0.11);
      final g = Gear()
        ..grab(p, 1)
        ..rod(p.grip(1), link, 0.01, Paints.steel);
      rowing(g, k, link);
      return Shot(p, g);
    },
    setup: ('One handle, the other hand on the thigh, shoulders square to the machine.', 'Une poignée, l\'autre main sur la cuisse, épaules face à la machine.'),
    go: ('Pull the elbow back along your side, towards the hip.', 'Tirez le coude vers l\'arrière le long du corps, vers la hanche.'),
    back: ('Let the shoulder blade slide forward, without twisting.', 'Laissez l\'omoplate glisser vers l\'avant, sans pivoter.'),
    wrong: const [Mistake(Flaw.swing, Spot.back, ('Rocking the torso', 'Balancer le buste'), ('Only the arm and the shoulder blade move.', 'Seuls le bras et l\'omoplate bougent.')), roundedBack],
  ),
  Move(
    'standing-cable-row',
    yaw: 124,
    works: const [Region.midBack, Region.lats],
    helps: const [Region.biceps, Region.rearDelt, Region.lowerBack],
    act: (k) {
      final p = standing(k, hip: 0.9, z: -0.12, lean: k.at(20, 12) - k.by(Flaw.swing, 30 * k.t), reach: k.at(0.03, -0.02), neck: -8);
      p.legs = foot(0.15, -0.04, kneeOut: 0.15);
      p.arms = Arm(k.move(V3(0.2, 1.06, 0.52), V3(0.2, 1.04, 0.19 - k.by(Flaw.swing, 0.12))), elbow: V3(0.35, -0.5, -1), thumb: over);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.27), y: 0.95, z: 1.05);
      return Shot(p, g);
    },
    setup: ('Pulley at waist height, knees soft, hips slightly back, arms long.', 'Poulie à hauteur de taille, genoux souples, hanches un peu en arrière, bras longs.'),
    go: ('Pull the bar to the belly, elbows close to the body.', 'Tirez la barre vers le ventre, coudes près du corps.'),
    back: ('Straighten the arms slowly without letting the cable pull you.', 'Tendez les bras lentement sans vous laisser emporter par le câble.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.back, ('Leaning back to pull', 'Se pencher en arrière pour tirer'), ('Brace the belly and keep the same angle.', 'Gainez le ventre et gardez le même angle.')),
      roundedBack,
    ],
  ),
  Move(
    'mid-cable-fly',
    yaw: 24,
    works: const [Region.chest],
    helps: const [Region.frontDelt],
    act: (k) => cableFly(k, height: 1.36, from: 0.02, to: 0.1),
    setup: ('Pulleys at chest height, one foot forward, elbows softly bent.', 'Poulies à hauteur de poitrine, un pied devant, coudes souples.'),
    go: ('Bring the hands together straight in front of the chest.', 'Rapprochez les mains droit devant la poitrine.'),
    back: ('Open slowly until the hands are level with the body.', 'Ouvrez lentement jusqu\'à avoir les mains à l\'alignement du corps.'),
    wrong: const [
      Mistake(
        Flaw.elbows,
        Spot.elbows,
        ('Turning it into a press', 'Le transformer en développé'),
        ('Freeze the elbow angle: only the shoulders move.', 'Figez l\'angle des coudes : seules les épaules bougent.'),
      ),
      Mistake(Flaw.swing, Spot.back, ('Falling forward', 'Se laisser tomber vers l\'avant'), ('Brace the belly and keep the torso still.', 'Gainez le ventre et gardez le buste fixe.')),
    ],
  ),
  Move(
    'low-cable-fly',
    yaw: 24,
    works: const [Region.chest, Region.frontDelt],
    act: (k) => cableFly(k, height: 0.16, from: 0.85, to: -0.1),
    setup: ('Pulleys at the bottom, one foot forward, palms facing forward.', 'Poulies en bas, un pied devant, paumes vers l\'avant.'),
    go: ('Sweep the hands up and together, to chin height.', 'Montez les mains en les rapprochant, à hauteur du menton.'),
    back: ('Lower along the same arc, slowly.', 'Redescendez par le même arc, lentement.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Bending the elbows', 'Plier les coudes'), ('Keep the same soft bend from start to finish.', 'Gardez la même légère flexion du début à la fin.')),
      Mistake(Flaw.swing, Spot.back, ('Swinging to lift', 'Prendre de l\'élan'), ('Take a lighter plate and stay still.', 'Prenez plus léger et restez immobile.')),
    ],
  ),
  Move(
    'incline-cable-fly',
    yaw: 40,
    pitch: 16,
    works: const [Region.chest, Region.frontDelt],
    act: (k) {
      final p = lying(k, y: 0.5, incline: 32, feet: 0.25, footZ: 0.4);
      final a = rad(k.at(6 - k.by(Flaw.sag, 26), 98));
      final bent = k.by(Flaw.elbows, 1);
      p.arms = Arm(p.shoulder(1) + p.chest.r(V3(cos(a), 0, sin(a))) * lerp(0.6, 0.42, bent), elbow: p.chest.r(V3(sin(a) + 0.3 * bent, -0.25, -cos(a) - 0.1)), thumb: p.chest.r(V3.up));
      final g = Gear()
        ..pad(V3(0, 0.395, -0.1), V3(0, 0.395, 0.24), V3.up)
        ..backrest(p, to: 0.66, width: 0.28)
        ..rod(p.pelvis(V3(0, 0.5, -0.18)), V3(0, 0.03, p.pelvis(V3(0, 0.5, -0.18)).z), 0.026, Paints.frame)
        ..rod(V3(0, 0.05, -0.7), V3(0, 0.05, 0.22), 0.026, Paints.frame)
        ..rod(V3(0, 0.05, 0.16), V3(0, 0.33, 0.16), 0.026, Paints.frame)
        ..box(V3(0, 0.025, 0.18), 0.5, 0.05, 0.07, Paints.frame)
        ..grab(p, 1)
        ..grab(p, -1);
      tower(g, p.grip(1), V3(1.05, 0.16, -0.36));
      tower(g, p.grip(-1), V3(-1.05, 0.16, -0.36));
      return Shot(p, g);
    },
    setup: ('Bench at 30 degrees between two low pulleys, one handle in each hand.', 'Banc à 30 degrés entre deux poulies basses, une poignée dans chaque main.'),
    go: ('Close the arms in a wide arc above the upper chest.', 'Refermez les bras en un grand arc au-dessus du haut de la poitrine.'),
    back: ('Open slowly until you feel the chest stretch.', 'Ouvrez lentement jusqu\'à sentir les pectoraux s\'étirer.'),
    wrong: const [
      Mistake(Flaw.sag, Spot.shoulders, ('Opening too far', 'Ouvrir trop loin'), ('Stop when the hands are level with the chest.', 'Arrêtez quand les mains sont à hauteur de poitrine.')),
      Mistake(
        Flaw.elbows,
        Spot.elbows,
        ('Pressing instead of closing', 'Pousser au lieu de refermer'),
        ('Long arms with a small bend that never changes.', 'Bras longs, avec une petite flexion qui ne change jamais.'),
      ),
    ],
  ),
  Move(
    'cable-chest-press',
    yaw: 44,
    works: const [Region.chest],
    helps: const [Region.triceps, Region.frontDelt, Region.abs],
    act: (k) {
      final p = standing(k, hip: 0.915, z: 0.02, lean: 10 + k.by(Flaw.swing, 26 * k.t), neck: -6, reach: k.at(-0.02, 0.02));
      p.leftLeg = foot(0.1, 0.26, out: 6);
      p.rightLeg = foot(0.1, -0.24, out: 16).mirrored;
      final flare = k.by(Flaw.flare, 1);
      final low = p.fromShoulders(0.37, -0.1 + 0.1 * flare, 0.13);
      p.arms = Arm(k.move(low, p.fromShoulders(0.13, -0.06, 0.6)), elbow: mix(V3(0.6, -0.6, -1), V3(1, 0.4, -0.6), flare), thumb: over);
      final g = Gear()
        ..grab(p, 1)
        ..grab(p, -1);
      tower(g, p.grip(1), V3(0.62, 1.3, -0.62));
      tower(g, p.grip(-1), V3(-0.62, 1.3, -0.62));
      return Shot(p, g);
    },
    setup: ('Back to the pulleys, handles beside the chest, one foot forward.', 'Dos aux poulies, poignées de chaque côté de la poitrine, un pied devant.'),
    go: ('Push both hands forward and bring them closer together.', 'Poussez les deux mains vers l\'avant en les rapprochant.'),
    back: ('Come back slowly until the chest stretches.', 'Revenez lentement jusqu\'à étirer les pectoraux.'),
    wrong: const [Mistake(Flaw.flare, Spot.elbows, ('Elbows too high', 'Coudes trop hauts'), ('Keep them a little below the shoulders.', 'Gardez-les un peu plus bas que les épaules.')), _turning],
  ),
  Move(
    'cable-shoulder-press',
    yaw: 34,
    pitch: 6,
    works: const [Region.frontDelt, Region.sideDelt],
    helps: const [Region.triceps, Region.traps],
    act: (k) {
      final p = seated(k, y: 0.53, lean: -8, shrug: k.at(0, 0.03), feet: 0.22, footZ: 0.38);
      p.arms = Arm(k.move(p.fromShoulders(0.45, 0.2, 0.06), press(p, 0.2, p.shoulder(1).z + 0.03)), elbow: V3(0.3, -1, 0.1), thumb: over);
      final g = Gear()
        ..stool(p.hip, back: 0.14)
        ..backrest(seated(Take(0), y: 0.53, lean: -8), from: 0.03, to: 0.56)
        ..rod(V3(0, 0.8, -0.22), V3(0, 0.05, -0.34), 0.024, Paints.frame)
        ..box(V3(0, 0.025, -0.34), 0.46, 0.05, 0.07, Paints.frame)
        ..grab(p, 1)
        ..grab(p, -1);
      tower(g, p.grip(1), V3(0.9, 0.16, -0.05));
      tower(g, p.grip(-1), V3(-0.9, 0.16, -0.05));
      return Shot(p, g);
    },
    setup: ('Bench between two low pulleys, handles level with the ears.', 'Banc entre deux poulies basses, poignées à hauteur des oreilles.'),
    go: ('Press up and slightly in, until the arms are almost straight.', 'Poussez vers le haut en rapprochant légèrement, bras presque tendus.'),
    back: ('Lower to the ears: the cables pull the whole way.', 'Redescendez à hauteur des oreilles : les câbles tirent jusqu\'au bout.'),
    wrong: const [archedBack, halfPull],
  ),
  Move(
    'cable-front-raise',
    yaw: 58,
    works: const [Region.frontDelt],
    helps: const [Region.sideDelt, Region.chest],
    act: (k) {
      final p = standing(k, lean: 4 - k.by(Flaw.swing, 26 * k.t) + k.by(Flaw.swing, 10 * (1 - k.t)));
      p.legs = foot(0.2, 0);
      p.arms = stretched(p, swing(k.at(17, k.flaw == Flaw.shrug ? 118 : 88), -3), elbow: V3(0.6, k.at(0, -0.8), k.at(-1, -0.1)), thumb: over);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.26), y: 0.16, z: -0.62);
      return Shot(p, g);
    },
    setup: ('Back to the low pulley, cable between the legs, bar against the thighs.', 'Dos à la poulie basse, câble entre les jambes, barre contre les cuisses.'),
    go: ('Raise the bar to eye level, arms almost straight.', 'Montez la barre à hauteur des yeux, bras presque tendus.'),
    back: ('Lower slowly and stop just before the thighs.', 'Redescendez lentement et arrêtez juste avant les cuisses.'),
    wrong: const [swinging, shrugging],
  ),
  Move(
    'cable-rear-delt-fly',
    yaw: 150,
    pitch: 12,
    works: const [Region.rearDelt],
    helps: const [Region.midBack, Region.traps],
    act: (k) {
      final p = standing(k, hip: 0.94, lean: 2 - k.by(Flaw.swing, 24 * k.t));
      p.legs = foot(0.15, 0);
      final a = rad(k.at(96, -2));
      p.arms = Arm(p.shoulder(1) + V3(cos(a), 0.02, sin(a)) * lerp(0.61, 0.4, k.by(Flaw.elbows, k.t)), elbow: V3(sin(a) + 0.2, -0.25, -cos(a) - 0.1), thumb: V3.up);
      final g = Gear()
        ..grab(p, 1)
        ..grab(p, -1);
      // Crossed: the left hand holds the cable of the right side.
      tower(g, p.grip(1) + V3(0, 0.02, 0), V3(-0.72, 1.56, 0.8));
      tower(g, p.grip(-1) - V3(0, 0.02, 0), V3(0.72, 1.56, 0.8));
      return Shot(p, g);
    },
    setup: ('Facing the pulleys at shoulder height, cables crossed: left hand on the right one.', 'Face aux poulies à hauteur d\'épaules, câbles croisés : main gauche sur celui de droite.'),
    go: ('Open the arms wide until they line up with the body.', 'Ouvrez grand les bras jusqu\'à l\'alignement du corps.'),
    back: ('Let them cross again slowly, arms still long.', 'Laissez-les se recroiser lentement, bras toujours longs.'),
    wrong: const [
      Mistake(
        Flaw.elbows,
        Spot.elbows,
        ('Pulling with bent elbows', 'Tirer coudes pliés'),
        ('Long arms, small bend. Otherwise the back takes over.', 'Bras longs, légère flexion. Sinon le dos prend le relais.'),
      ),
      Mistake(Flaw.swing, Spot.back, ('Leaning back', 'Se pencher en arrière'), ('This one is done light. Stay upright.', 'Cet exercice se fait léger. Restez droit.')),
    ],
  ),
  Move(
    'cable-upright-row',
    yaw: 30,
    works: const [Region.sideDelt, Region.traps],
    helps: const [Region.biceps, Region.frontDelt],
    act: (k) {
      final p = standing(k, lean: 2 + k.by(Flaw.swing, 20 * (1 - 1.6 * k.t)));
      p.legs = foot(0.13, 0);
      p.close = true;
      p.arms = Arm(k.move(hang(p, 0.2, 0.14), V3(0.2, 1.255 + k.by(Flaw.elbows, 0.16), 0.16)), elbow: V3(1, k.at(0, 0.3) + k.by(Flaw.elbows, 1.2 * k.t), -0.15), thumb: over);
      final g = Gear();
      pulley(g, k, handlebar(g, p, 0.27), z: 0.5);
      return Shot(p, g);
    },
    setup: ('Facing the low pulley, hands at shoulder width, bar at the thighs.', 'Face à la poulie basse, mains à largeur d\'épaules, barre aux cuisses.'),
    go: ('Lead with the elbows and bring the bar to the lower chest.', 'Montez les coudes en premier jusqu\'à amener la barre au bas de la poitrine.'),
    back: ('Lower slowly, the cable close to the body.', 'Redescendez lentement, câble près du corps.'),
    wrong: const [
      Mistake(
        Flaw.elbows,
        Spot.elbows,
        ('Elbows above the shoulders', 'Coudes au-dessus des épaules'),
        ('Stop when elbows and shoulders are level.', 'Arrêtez quand coudes et épaules sont au même niveau.'),
      ),
      swinging,
    ],
  ),
  Move(
    'cable-external-rotation',
    yaw: 12,
    pitch: 16,
    near: 1,
    works: const [Region.rearDelt],
    helps: const [Region.midBack],
    act: (k) {
      final p = standing(k, tilt: -k.by(Flaw.swing, 16 * k.t));
      p.legs = foot(0.12, 0);
      final b = rad(k.at(-42, 50)), lift = k.by(Flaw.elbows, k.t);
      p.leftArm = folded(p, V3(0.1 + 0.8 * lift, -1, 0.06), V3(sin(b), 0, cos(b)), thumb: V3.up);
      p.rightArm = _idle(p, -1);
      final g = Gear()..grab(p, 1);
      tower(g, p.grip(1), V3(-0.85, 1.12, 0.3));
      return Shot(p, g);
    },
    setup: ('Side-on to the pulley at elbow height, elbow at right angle against the ribs.', 'De profil à la poulie, à hauteur du coude, coude à angle droit contre les côtes.'),
    go: ('Turn the forearm outwards like a door, the elbow does not move.', 'Ouvrez l\'avant-bras vers l\'extérieur comme une porte, le coude ne bouge pas.'),
    back: ('Close slowly in front of the belly.', 'Refermez lentement devant le ventre.'),
    wrong: const [
      Mistake(
        Flaw.elbows,
        Spot.elbows,
        ('Elbow leaving the side', 'Coude qui décolle du corps'),
        ('Hold a folded towel under the arm to keep it there.', 'Calez une serviette pliée sous le bras pour le garder en place.'),
      ),
      _turning,
    ],
  ),
  Move(
    'cable-hammer-curl',
    yaw: 60,
    works: const [Region.biceps, Region.forearms],
    act: (k) {
      final p = _curling(k);
      p.arms = folded(p, swing(10 + k.by(Flaw.elbows, 46 * k.t), 3), swing(k.at(24, 134), k.at(-4, -8)), thumb: swing(k.at(114, 224)));
      final link = (p.grip(1) + p.grip(-1)) * 0.5 + V3(0, k.at(-0.1, -0.06), k.at(0.06, 0.1));
      final g = Gear();
      rope(g, p, link);
      pulley(g, k, link);
      return Shot(p, g);
    },
    setup: ('Rope on the low pulley, palms facing each other, elbows at your sides.', 'Corde à la poulie basse, paumes face à face, coudes le long du corps.'),
    go: ('Curl without turning the wrists, up to the chest.', 'Montez sans tourner les poignets, jusqu\'à la poitrine.'),
    back: ('Lower slowly until the arms are straight.', 'Redescendez lentement jusqu\'aux bras tendus.'),
    wrong: const [_elbowsLeaving, swinging],
  ),
  Move(
    'bayesian-curl',
    yaw: 66,
    near: 1,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = standing(k, hip: 0.915, z: 0.02, lean: 8 + k.by(Flaw.swing, 26 * k.t), neck: -4);
      p.rightLeg = foot(0.1, 0.26, out: 6).mirrored;
      p.leftLeg = foot(0.1, -0.24, out: 16);
      p.leftArm = folded(p, swing(-20 + k.by(Flaw.elbows, 58 * k.t), 8), swing(k.at(-12, 116), 4), thumb: under);
      p.rightArm = _idle(p, -1);
      final g = Gear()..grab(p, 1);
      pulley(g, k, p.grip(1), y: 0.3, z: -0.85);
      return Shot(p, g);
    },
    setup: ('Back to the low pulley, one step away, the arm pulled behind you.', 'Dos à la poulie basse, à un pas, le bras tiré vers l\'arrière.'),
    go: ('Curl without letting the elbow come forward.', 'Montez la main sans laisser le coude avancer.'),
    back: ('Go back to a long arm: the stretch is the whole point.', 'Revenez bras long : c\'est l\'étirement qui fait tout l\'intérêt.'),
    wrong: const [_elbowsLeaving, _turning],
  ),
  Move(
    'high-cable-curl',
    yaw: 12,
    works: const [Region.biceps],
    act: (k) {
      final p = standing(k, lean: 2);
      p.legs = foot(0.15, 0);
      final drop = k.by(Flaw.elbows, k.t), b = rad(k.at(6, 132));
      p.arms = folded(p, V3(1, 0.04 - 0.7 * drop, 0.12), V3(cos(b), sin(b), 0.1), thumb: _behind);
      final g = Gear()
        ..grab(p, 1)
        ..grab(p, -1);
      tower(g, p.grip(1), V3(1.15, 1.75, 0));
      tower(g, p.grip(-1), V3(-1.15, 1.75, 0));
      return Shot(p, g);
    },
    setup: ('Between two high pulleys, arms out to the sides, palms up.', 'Entre deux poulies hautes, bras ouverts sur les côtés, paumes vers le haut.'),
    go: ('Curl both hands towards the ears, elbows staying up.', 'Ramenez les deux mains vers les oreilles, coudes toujours hauts.'),
    back: ('Open the arms slowly until they are long again.', 'Rouvrez lentement jusqu\'à retrouver les bras longs.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Elbows dropping', 'Coudes qui tombent'), ('Keep the upper arms level with the shoulders.', 'Gardez le haut des bras à hauteur d\'épaules.')),
      rushed,
    ],
  ),
  Move(
    'bar-pushdown',
    yaw: 94,
    works: const [Region.triceps],
    act: (k) {
      final p = standing(k, hip: 0.944, z: -0.02, lean: 9 + k.by(Flaw.swing, 24 * k.t), neck: -4);
      p.legs = foot(0.12, 0);
      p.arms = folded(p, swing(6 + k.by(Flaw.elbows, 52 * (1 - k.t)), 0), swing(k.at(112, 14), 0), thumb: over);
      final g = Gear();
      final mid = handlebar(g, p, 0.27);
      g
        ..cable(mid, V3(0, 2.02, 0.44))
        ..column(V3(0, 2.02, 0.44), back: 0.12)
        ..stack(V3(0, 0, 0.74), k.t * 0.32);
      return Shot(p, g);
    },
    setup: ('Straight bar on the high pulley, palms down, elbows at your sides.', 'Barre droite à la poulie haute, paumes vers le bas, coudes le long du corps.'),
    go: ('Push the bar down to the thighs and lock the triceps for a second.', 'Poussez la barre jusqu\'aux cuisses et contractez les triceps une seconde.'),
    back: ('Let it rise until the forearms are just above level.', 'Laissez remonter jusqu\'à avoir les avant-bras juste au-dessus de l\'horizontale.'),
    wrong: const [
      _elbowsLeaving,
      Mistake(Flaw.swing, Spot.shoulders, ('Pushing with the body weight', 'Pousser avec le poids du corps'), ('Stand up straight and take a plate off.', 'Redressez-vous et retirez une plaque.')),
    ],
  ),
  Move(
    'one-arm-pushdown',
    yaw: 80,
    near: 1,
    works: const [Region.triceps],
    act: (k) {
      final p = standing(k, hip: 0.944, z: -0.02, lean: 7 + k.by(Flaw.swing, 24 * k.t), neck: -4);
      p.legs = foot(0.12, 0);
      p.leftArm = folded(p, swing(4 + k.by(Flaw.elbows, 52 * (1 - k.t)), 3), swing(k.at(116, 10), k.at(-10, 0)), thumb: over);
      p.rightArm = _idle(p, -1);
      final link = p.grip(1) + V3(0, 0.1, 0.02);
      final g = Gear()
        ..grab(p, 1)
        ..rod(p.grip(1), link, 0.01, Paints.steel);
      g
        ..cable(link, V3(0, 2.02, 0.44))
        ..column(V3(0, 2.02, 0.44), back: 0.12)
        ..stack(V3(0, 0, 0.74), k.t * 0.32);
      return Shot(p, g);
    },
    setup: ('One handle on the high pulley, elbow against the ribs.', 'Une poignée à la poulie haute, coude contre les côtes.'),
    go: ('Straighten the arm down without moving the elbow.', 'Tendez le bras vers le bas sans bouger le coude.'),
    back: ('Come back up slowly, just past a right angle.', 'Remontez lentement, juste au-delà de l\'angle droit.'),
    wrong: const [_elbowsLeaving, _turning],
  ),
  Move(
    'cable-goblet-squat',
    yaw: 46,
    lowerFirst: true,
    path: false,
    works: const [Region.quads, Region.glutes],
    helps: const [Region.adductors, Region.abs],
    act: (k) {
      final p = Pose(hip: V3(0, k.at(0.945, 0.475), k.at(0, -0.2)), lean: k.at(-2, 20), round: k.by(Flaw.roundBack, 40 * k.t), neck: k.at(0, -8));
      p.legs = foot(0.19, 0, out: 24, kneeOut: 0.46, k: k);
      final at = p.chest(V3(0, 0.1, 0.225));
      p.arms = Arm(at + V3(0.045, 0, 0), elbow: p.chest.r(V3(0.35, -1, 0.1)), thumb: p.chest.r(V3(0, 1, 0)));
      final link = at + V3(0, -0.08, 0.06);
      final g = Gear();
      rope(g, p, link);
      pulley(g, k, link, z: 0.95);
      return Shot(p, g);
    },
    setup: ('Facing the low pulley, rope held against the chest, feet wide.', 'Face à la poulie basse, corde tenue contre la poitrine, pieds écartés.'),
    go: ('Sit deep between the heels: the cable helps you keep your balance.', 'Asseyez-vous entre les talons : le câble aide à garder l\'équilibre.'),
    back: ('Stand up by pushing the whole foot into the floor.', 'Remontez en poussant tout le pied dans le sol.'),
    wrong: const [
      roundedBack,
      Mistake(Flaw.kneesIn, Spot.knees, ('Knees falling inward', 'Genoux qui rentrent'), ('Push them out, in line with the toes.', 'Poussez-les vers l\'extérieur, dans l\'axe des orteils.')),
    ],
  ),
  Move(
    'cable-pull-through',
    yaw: 74,
    path: false,
    works: const [Region.glutes, Region.hamstrings],
    helps: const [Region.lowerBack],
    act: (k) {
      final low = 1 - k.t;
      final p = Pose(
        hip: V3(0, k.at(0.84, 0.945) - k.by(Flaw.swing, 0.2 * low), k.at(-0.21, 0)),
        lean: k.at(62, 0) - k.by(Flaw.swing, 22 * low),
        round: k.by(Flaw.roundBack, 50 * low),
        neck: k.at(-22, 0),
      );
      p.legs = foot(0.24, 0, out: 20, kneeOut: 0.35);
      p.arms = Arm(k.move(hang(p, 0.05, -0.06), hang(p, 0.05, 0.17)), elbow: V3(1, 0, -0.5), thumb: ahead);
      final link = (p.grip(1) + p.grip(-1)) * 0.5 + V3(0, -0.06, -0.1);
      final g = Gear();
      rope(g, p, link);
      pulley(g, k, link, y: 0.3, z: -0.95);
      return Shot(p, g);
    },
    setup: ('Back to the low pulley, rope between the legs, hips back, back flat.', 'Dos à la poulie basse, corde entre les jambes, hanches en arrière, dos plat.'),
    go: ('Push the hips forward and stand tall. The arms only hold.', 'Poussez les hanches vers l\'avant et redressez-vous. Les bras ne font que tenir.'),
    back: ('Send the hips back slowly until the hamstrings stretch.', 'Reculez lentement les hanches jusqu\'à étirer les ischios.'),
    wrong: const [roundedBack, Mistake(Flaw.swing, Spot.knees, ('Squatting instead of hinging', 'Faire un squat'), ('The hips go back, not down.', 'Les hanches reculent, elles ne descendent pas.'))],
  ),
  Move(
    'cable-hip-abduction',
    yaw: 10,
    path: false,
    near: 1,
    works: const [Region.glutes],
    act: (k) {
      final p = Pose(hip: V3(0, 0.94, 0), tilt: -k.by(Flaw.swing, 20 * k.t) - 2, lean: 2);
      p.rightLeg = foot(0.07, 0, kneeOut: 0.05).mirrored;
      final a = rad(k.at(-9, 34));
      final hip = p.hipJoint(1);
      p.leftLeg = through(hip, hip + V3(sin(a), -cos(a), 0.12).unit * 0.44, hip + V3(sin(a), -cos(a), 0.1).unit * 0.862, follow: 90);
      p.rightArm = Arm(V3(-0.58, 1.08, 0.04), elbow: V3(0, -1, -0.5), thumb: V3.up);
      p.leftArm = Arm(hang(p, 0.38, 0.05, slack: 0.02), elbow: V3(0.4, 0, -1), thumb: ahead);
      final ankle = p.legFrames[0].foot.o;
      final g = Gear()..disc(ankle + p.legFrames[0].shin.r.y * 0.035, p.legFrames[0].shin.r.y, 0.056, 0.05, Paints.dark);
      tower(g, ankle + V3(0, 0.03, 0), V3(-0.58, 0.14, 0.12));
      return Shot(p, g);
    },
    setup: ('Side-on to the low pulley, strap on the far ankle, one hand on the post.', 'De profil à la poulie basse, sangle à la cheville extérieure, une main sur le montant.'),
    go: ('Take the straight leg out to the side, toes forward.', 'Écartez la jambe tendue sur le côté, pointe du pied vers l\'avant.'),
    back: ('Bring it back slowly in front of the other one.', 'Ramenez-la lentement devant l\'autre.'),
    wrong: const [
      Mistake(
        Flaw.swing,
        Spot.back,
        ('Leaning to go higher', 'Se pencher pour monter plus haut'),
        ('Stay tall: a small lift done well is enough.', 'Restez droit : une petite amplitude bien faite suffit.'),
      ),
      Mistake(Flaw.rush, Spot.feet, ('Swinging the leg', 'Balancer la jambe'), ('Two seconds on the way back, and no momentum.', 'Deux secondes au retour, et aucun élan.')),
    ],
  ),
  Move(
    'cable-hip-adduction',
    yaw: 10,
    path: false,
    near: 1,
    works: const [Region.adductors],
    act: (k) {
      final p = Pose(hip: V3(0, 0.94, 0), tilt: k.by(Flaw.swing, 18 * k.t) - 2, lean: 2);
      p.rightLeg = foot(0.07, 0, kneeOut: 0.05).mirrored;
      final a = rad(k.at(28, -12));
      final hip = p.hipJoint(1);
      p.leftLeg = through(hip, hip + V3(sin(a), -cos(a), 0.14).unit * 0.44, hip + V3(sin(a), -cos(a), 0.14).unit * 0.862, follow: 90);
      p.leftArm = Arm(V3(0.62, 1.08, 0.04), elbow: V3(0, -1, -0.5), thumb: V3.up);
      p.rightArm = _idle(p, -1);
      final ankle = p.legFrames[0].foot.o;
      final g = Gear()
        ..disc(ankle + p.legFrames[0].shin.r.y * 0.035, p.legFrames[0].shin.r.y, 0.056, 0.05, Paints.dark)
        ..rod(V3(0.62, 0.95, 0.04), V3(0.62, 1.2, 0.04), 0.016, Paints.dark)
        ..rod(V3(0.62, 0.95, 0.04), V3(0.98, 0.95, 0.1), 0.016, Paints.dark)
        ..rod(V3(0.62, 1.2, 0.04), V3(0.98, 1.2, 0.1), 0.016, Paints.dark);
      tower(g, ankle + V3(0, 0.03, 0), V3(0.9, 0.14, 0.12));
      return Shot(p, g);
    },
    setup: ('Side-on to the low pulley, strap on the near ankle, leg pulled out to the side.', 'De profil à la poulie basse, sangle à la cheville côté machine, jambe écartée.'),
    go: ('Bring the straight leg across, in front of the other one.', 'Ramenez la jambe tendue devant l\'autre.'),
    back: ('Let the cable open the leg slowly.', 'Laissez le câble rouvrir la jambe lentement.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.back, ('Leaning to help', 'S\'aider en se penchant'), ('Hold the machine and keep the hips still.', 'Tenez la machine et gardez le bassin fixe.')),
      Mistake(Flaw.rush, Spot.feet, ('Letting the cable snap back', 'Laisser le câble repartir'), ('Count two seconds on the way back.', 'Comptez deux secondes au retour.')),
    ],
  ),
  Move(
    'cable-woodchop',
    yaw: 14,
    pitch: 12,
    works: const [Region.obliques, Region.abs],
    helps: const [Region.sideDelt, Region.glutes],
    act: (k) {
      final flat = k.by(Flaw.swing, 1);
      final p = Pose(hip: V3(0, k.at(0.925, 0.86), 0), turn: k.at(34, -32) * (1 - flat), lean: k.at(0, 14), round: k.at(0, 12), neck: k.at(-4, 4));
      p.legs = foot(0.24, 0, out: 14, kneeOut: 0.2);
      final turn = rad(k.at(50, -46)), rise = rad(k.at(30, -44));
      final mid = (p.shoulder(1) + p.shoulder(-1)) * 0.5;
      _clasp(p, mid + V3(cos(rise) * sin(turn), sin(rise), cos(rise) * cos(turn)) * 0.52, V3(0.5, -1, 0));
      final g = Gear()..rod(p.grip(1), p.grip(-1), 0.016, Paints.dark);
      tower(g, p.grip(1), V3(1.02, 1.92, 0.42));
      return Shot(p, g);
    },
    setup: ('Side-on to the high pulley, both hands on the handle, feet wide.', 'De profil à la poulie haute, les deux mains sur la poignée, pieds écartés.'),
    go: ('Pull down across the body to the far hip, turning the torso.', 'Tirez en diagonale vers la hanche opposée, en tournant le buste.'),
    back: ('Go back up slowly along the same line.', 'Remontez lentement par la même diagonale.'),
    wrong: const [
      Mistake(
        Flaw.swing,
        Spot.shoulders,
        ('Pulling with the arms only', 'Tirer seulement avec les bras'),
        ('Arms long, and turn the chest with the hands.', 'Bras longs, et tournez la poitrine avec les mains.'),
      ),
      rushed,
    ],
  ),
  Move(
    'pallof-press',
    yaw: 16,
    pitch: 16,
    works: const [Region.abs, Region.obliques],
    helps: const [Region.frontDelt, Region.triceps],
    act: (k) {
      final p = standing(k, hip: 0.915, turn: k.by(Flaw.swing, 38 * k.t), lean: 2);
      p.legs = foot(0.19, 0, kneeOut: 0.2);
      _clasp(p, p.chest(V3(0, 0.1, k.at(0.2, 0.55))), V3(1, -0.7, -0.4));
      final g = Gear()..rod(p.grip(1), p.grip(-1), 0.016, Paints.dark);
      tower(g, p.grip(1), V3(1.02, p.chest(V3(0, 0.1, 0)).y, 0.2));
      return Shot(p, g);
    },
    setup: ('Side-on to the pulley at chest height, handle against the chest, knees soft.', 'De profil à la poulie, à hauteur de poitrine, poignée contre soi, genoux souples.'),
    go: ('Push the hands straight ahead and stop the cable from turning you.', 'Tendez les bras droit devant en empêchant le câble de vous faire pivoter.'),
    back: ('Bring the handle back to the chest, hips still.', 'Ramenez la poignée à la poitrine, bassin immobile.'),
    wrong: const [
      Mistake(
        Flaw.swing,
        Spot.hips,
        ('Turning towards the pulley', 'Pivoter vers la poulie'),
        ('Squeeze the glutes and brace. Step closer if it is too hard.', 'Serrez les fessiers et gainez. Rapprochez-vous si c\'est trop dur.'),
      ),
      archedBack,
    ],
  ),
];
