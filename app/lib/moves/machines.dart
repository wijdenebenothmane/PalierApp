import 'dart:math';

import 'body.dart';
import 'legs.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';

/// Pulling two levers down from above, or only the left one.
Shot highRow(Take k, {bool one = false}) {
  final p = seated(k, y: 0.53, lean: k.at(6, -2) - k.by(Flaw.swing, 24 * k.t), reach: k.at(0.035, -0.02), shrug: k.at(0.02, -0.01), feet: 0.22, footZ: 0.38, neck: -6);
  p.arms = Arm(k.move(V3(0.26, 1.4, 0.52), V3(0.31, 0.96, 0.2 - k.by(Flaw.swing, 0.12))), elbow: V3(0.35, -1, k.at(-0.2, -0.8)), thumb: V3(-1, 0.35, 0));
  if (one) p.rightArm = Arm(V3(-0.16, 0.68, 0.2), elbow: V3(-0.7, -0.5, -1), thumb: V3(1, 0, 0.3));

  final right = one ? V3(-0.26, 1.4, 0.52) : p.grip(-1);
  final g = Gear()
    ..stool(p.hip)
    ..roller(V3(0, 0.685, 0.27), half: 0.22)
    ..rod(V3(0, 0.685, 0.27), V3(0, 0.685, 0.78), 0.02, Paints.frame)
    ..box(V3(0, 0.98, 0.82), 0.09, 1.96, 0.09, Paints.frame)
    ..rod(V3(-0.36, 1.9, 0.8), V3(0.36, 1.9, 0.8), 0.024, Paints.frame)
    ..grab(p, 1)
    ..rod(right - V3(0.065, 0, 0), right + V3(0.065, 0, 0), 0.015, Paints.dark)
    ..stack(V3(0, 0, 1), k.t * 0.36);
  for (final s in [1, -1]) {
    g.rod(s > 0 ? p.grip(1) : right, V3(s * 0.36, 1.9, 0.8), 0.018, Paints.dark);
  }
  return Shot(p, g);
}

final machineMoves = <Move>[
  Move(
    'machine-high-row',
    yaw: 132,
    works: const [Region.lats, Region.midBack],
    helps: const [Region.biceps, Region.rearDelt],
    act: (k) => highRow(k),
    setup: ('Thighs under the pad, handles high in front of you, arms long.', 'Cuisses sous le boudin, poignées hautes devant vous, bras longs.'),
    go: ('Pull the elbows down and back until the hands reach the shoulders.', 'Tirez les coudes vers le bas et l\'arrière jusqu\'à amener les mains aux épaules.'),
    back: ('Let the handles climb slowly and the back stretch.', 'Laissez remonter les poignées lentement et le dos s\'étirer.'),
    wrong: const [
      Mistake(
        Flaw.swing,
        Spot.back,
        ('Falling backwards', 'Tomber vers l\'arrière'),
        ('Stay on the seat, chest up, and let the elbows travel.', 'Restez sur le siège, poitrine sortie, et laissez les coudes faire le trajet.'),
      ),
      halfPull,
    ],
  ),
  Move(
    'machine-shrug',
    yaw: 140,
    works: const [Region.traps],
    helps: const [Region.forearms],
    act: (k) {
      final p = standing(k, shrug: k.at(-0.015, 0.09), lean: 3, neck: k.by(Flaw.neck, 6));
      p.legs = foot(0.12, 0);
      p.arms = Arm(hang(p, 0.31, 0.03) + V3(0, k.by(Flaw.elbows, 0.13 * k.t), 0), elbow: V3(0.4, 0, -1), thumb: ahead);
      final g = Gear()..rod(V3(-0.4, 0.6, 0.82), V3(0.4, 0.6, 0.82), 0.026, Paints.frame);
      for (final s in [1, -1]) {
        final h = p.grip(s);
        final out = V3(s * 0.4, h.y, h.z);
        final pivot = V3(s * 0.4, 0.6, 0.82);
        final load = pivot + (out - pivot) * 0.62;
        g
          ..grab(p, s)
          ..rod(V3(h.x, h.y, h.z - 0.065), V3(s * 0.4, h.y, h.z - 0.065), 0.016, Paints.dark)
          ..rod(V3(s * 0.4, h.y, h.z - 0.065), pivot, 0.022, Paints.dark)
          ..disc(load + V3(s * 0.05, 0, 0), V3.left, 0.19, 0.046, Paints.plate(20))
          ..box(V3(s * 0.4, 0.3, 0.86), 0.08, 0.6, 0.08, Paints.frame)
          ..box(V3(s * 0.4, 0.025, 0.4), 0.08, 0.05, 1, Paints.frame);
      }
      return Shot(p, g);
    },
    setup: ('Between the handles, arms long, shoulders relaxed.', 'Entre les poignées, bras longs, épaules relâchées.'),
    go: ('Lift the shoulders straight up towards the ears and hold one second.', 'Montez les épaules à la verticale vers les oreilles et tenez une seconde.'),
    back: ('Lower them as far as they go, slowly.', 'Redescendez-les le plus bas possible, lentement.'),
    wrong: const [
      Mistake(
        Flaw.elbows,
        Spot.elbows,
        ('Bending the arms to help', 'Plier les bras pour aider'),
        ('The arms are ropes. Only the shoulders move.', 'Les bras sont des cordes. Seules les épaules bougent.'),
      ),
      Mistake(Flaw.neck, Spot.neck, ('Poking the head forward', 'Avancer la tête'), ('Look straight ahead, chin tucked.', 'Regardez droit devant, menton rentré.')),
    ],
  ),
  Move(
    'reverse-hyper',
    yaw: 74,
    pitch: 10,
    path: false,
    works: const [Region.glutes, Region.hamstrings],
    helps: const [Region.lowerBack],
    act: (k) {
      final y = 1.02;
      final over90 = k.by(Flaw.arch, 1) * k.t;
      final p = Pose(hip: V3(0, y + 0.06 * over90, 0), lean: 90, round: -40 * over90, neck: -14);
      final a = k.at(k.flaw == Flaw.swing ? 34 : 6, -84 - 20 * over90);
      final knee = p.hipJoint(1) + swing(a + 5) * thighLength;
      p.legs = through(p.hipJoint(1), knee, knee + swing(a - 7) * shinLength, follow: 120);
      p.arms = Arm(V3(0.21, y - 0.195, 0.6), elbow: V3(1, 0.1, -0.3), thumb: ahead);
      final ankle = p.legFrames[0].foot.o;
      final roll = V3(0, ankle.y, ankle.z) + swing(a - 90) * 0.09;
      final g = Gear()
        ..pad(V3(0, y - 0.11, -0.06), V3(0, y - 0.11, 0.56), V3.up, width: 0.36)
        ..rod(V3(0, y - 0.18, 0.12), V3(0, 0.03, 0.12), 0.03, Paints.frame)
        ..rod(V3(0, y - 0.18, 0.48), V3(0, 0.03, 0.48), 0.03, Paints.frame)
        ..rod(V3(0, 0.04, -0.3), V3(0, 0.04, 0.86), 0.026, Paints.frame)
        ..box(V3(0, 0.025, 0.84), 0.6, 0.05, 0.08, Paints.frame)
        ..roller(roll, half: 0.2, radius: 0.04)
        ..rod(V3(0.24, y - 0.16, 0.02), V3(0.24, roll.y, roll.z), 0.018, Paints.dark)
        ..rod(V3(0.18, roll.y, roll.z), V3(0.24, roll.y, roll.z), 0.014, Paints.steel)
        ..rod(V3(0, y - 0.16, 0.12), V3(0.24, y - 0.16, 0.02), 0.02, Paints.frame)
        ..stack(V3(0, 0, 0.98), k.t * 0.3);
      for (final s in [1, -1]) {
        g
          ..rod(V3(s * 0.21, y - 0.195, 0.53), V3(s * 0.21, y - 0.195, 0.68), 0.016, Paints.dark)
          ..rod(V3(s * 0.21, y - 0.195, 0.53), V3(0, y - 0.2, 0.5), 0.016, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Belly on the pad, hips at its edge, legs hanging, hands on the handles.', 'Ventre sur le coussin, hanches au bord, jambes pendantes, mains sur les poignées.'),
    go: ('Raise the straight legs until they are level with the back.', 'Montez les jambes tendues jusqu\'à l\'alignement du dos.'),
    back: ('Lower them slowly, without swinging.', 'Redescendez-les lentement, sans balancer.'),
    wrong: const [
      Mistake(Flaw.arch, Spot.back, ('Going past the straight line', 'Monter trop haut'), ('Stop when the legs are level with the back.', 'Arrêtez quand les jambes sont dans l\'alignement du dos.')),
      Mistake(Flaw.swing, Spot.feet, ('Swinging the legs', 'Balancer les jambes'), ('Stop at the bottom before each rep.', 'Marquez l\'arrêt en bas avant chaque répétition.')),
    ],
  ),
  Move(
    'machine-lateral-raise',
    yaw: 28,
    pitch: 8,
    works: const [Region.sideDelt],
    helps: const [Region.traps],
    act: (k) {
      final p = seated(k, y: 0.53, lean: 2, feet: 0.22, footZ: 0.36, shrug: k.by(Flaw.shrug, 0.03 * k.t));
      final a = rad(k.at(12, k.flaw == Flaw.half ? 80 : 84));
      p.arms = folded(p, V3(sin(a), -cos(a), 0.12), V3(0.05, -0.12, 1), thumb: V3(-sin(a), cos(a), 0));
      final g = Gear()
        ..stool(p.hip, back: 0.14)
        ..backrest(seated(Take(0), y: 0.53, lean: 2), from: 0.03, to: 0.44)
        ..rod(V3(0, 0.4, -0.14), V3(0, 0.4, -0.44), 0.024, Paints.frame)
        ..box(V3(0, 0.75, -0.44), 0.09, 1.5, 0.09, Paints.frame)
        ..rod(V3(-0.2, 1, -0.4), V3(0.2, 1, -0.4), 0.024, Paints.frame)
        ..stack(V3(0, 0, -0.62), k.t * 0.3);
      for (final s in [1, -1]) {
        final arm = p.limbs[s > 0 ? 0 : 1];
        final out = V3(s * cos(a), sin(a), 0);
        final pad = p.shoulder(s) + (arm.elbow - p.shoulder(s)) * 0.8 + out * 0.085;
        final pivot = V3(s * 0.2, 1, -0.3);
        final end = pad + out * 0.035 + V3(0, 0, -0.1);
        g
          ..rod(pad - (arm.fore.r.y * -0.09), pad + arm.fore.r.y * -0.09, 0.045, Paints.pad)
          ..grab(p, s)
          ..rod(end, V3(end.x, end.y, -0.3), 0.017, Paints.dark)
          ..rod(V3(end.x, end.y, -0.3), pivot, 0.02, Paints.dark)
          ..rod(pivot, V3(s * 0.2, 1, -0.42), 0.026, Paints.frame);
      }
      return Shot(p, g);
    },
    setup: ('Back on the pad, elbows bent at right angles, pads against the outside of the arms.', 'Dos au dossier, coudes à angle droit, coussins contre l\'extérieur des bras.'),
    go: ('Push the pads out with the elbows, up to shoulder height.', 'Écartez les coussins avec les coudes, jusqu\'à hauteur d\'épaules.'),
    back: ('Lower slowly without letting the plates touch.', 'Redescendez lentement sans laisser les plaques se toucher.'),
    wrong: const [
      shrugging,
      Mistake(
        Flaw.half,
        Spot.elbows,
        ('Stopping halfway', 'S\'arrêter à mi-chemin'),
        ('Lighten the load until the elbows reach the shoulders.', 'Allégez jusqu\'à pouvoir amener les coudes à hauteur d\'épaules.'),
      ),
    ],
  ),
  Move(
    'machine-triceps-extension',
    yaw: 66,
    works: const [Region.triceps],
    act: (k) {
      final p = seated(k, y: 0.53, lean: 4 + k.by(Flaw.swing, 22 * k.t), shrug: 0.01, reach: 0.02, feet: 0.24, footZ: 0.32);
      final lift = k.by(Flaw.elbows, 1) * k.t;
      p.arms = folded(p, swing(58 + 34 * lift, -3), swing(k.at(172, 66), -2), thumb: swing(k.at(262, 156)));
      final still = seated(Take(0), y: 0.53, lean: 4, shrug: 0.01, reach: 0.02).shoulder(1);
      final u = swing(58), n = swing(148);
      final from = V3(0, still.y, still.z) + u * 0.09 - (n * 0.055), to = from + u * 0.27;
      final elbow = V3(0, still.y, still.z) + u * upperArmLength;
      final g = Gear()
        ..stool(p.hip)
        ..backrest(seated(Take(0), y: 0.53, lean: 4), from: 0.03, to: 0.42)
        ..rod(V3(0, 0.4, -0.14), V3(0, 0.7, -0.17), 0.024, Paints.frame)
        ..pad(from, to, n, width: 0.52)
        ..rod(V3(0, to.y + 0.03, to.z - 0.06), V3(0, 0.03, to.z - 0.06), 0.026, Paints.frame)
        ..box(V3(0, 0.025, to.z - 0.06), 0.5, 0.05, 0.4, Paints.frame)
        ..stack(V3(0, 0, 0.86), k.t * 0.3);
      for (final s in [1, -1]) {
        final h = p.grip(s);
        g
          ..grab(p, s)
          ..rod(h, V3(s * 0.33, h.y, h.z), 0.016, Paints.dark)
          ..rod(V3(s * 0.33, h.y, h.z), elbow + V3(s * 0.33, 0, 0), 0.018, Paints.dark)
          ..disc(elbow + V3(s * 0.33, 0, 0), V3.left, 0.05, 0.03, Paints.frame);
      }
      return Shot(p, g);
    },
    setup: ('Elbows on the pad, in line with the pivot, palms facing each other.', 'Coudes sur le coussin, alignés avec l\'axe, paumes face à face.'),
    go: ('Push the handles down until the arms are straight.', 'Poussez les poignées vers le bas jusqu\'à tendre les bras.'),
    back: ('Come back slowly until the triceps stretch.', 'Revenez lentement jusqu\'à étirer les triceps.'),
    wrong: const [
      Mistake(
        Flaw.elbows,
        Spot.elbows,
        ('Elbows leaving the pad', 'Coudes qui décollent du coussin'),
        ('Press the arms into the pad for the whole set.', 'Appuyez les bras sur le coussin pendant toute la série.'),
      ),
      rushed,
    ],
  ),
  Move(
    'narrow-leg-press',
    yaw: 58,
    lowerFirst: true,
    path: false,
    works: const [Region.quads],
    helps: const [Region.glutes, Region.adductors],
    act: (k) => legPress(k, feet: 0.075, knees: 0.12),
    setup: ('Feet close together in the middle of the plate, back and hips deep in the seat.', 'Pieds rapprochés au milieu du plateau, dos et bassin bien calés.'),
    go: ('Bring the knees towards the chest, slowly, legs together.', 'Ramenez les genoux vers la poitrine, lentement, jambes serrées.'),
    back: ('Push with the whole foot, without locking the knees.', 'Poussez avec tout le pied, sans verrouiller les genoux.'),
    wrong: const [
      Mistake(Flaw.roundBack, Spot.hips, ('Hips rolling off the seat', 'Bassin qui se décolle'), ('Stop just before the lower back rounds.', 'Arrêtez juste avant que le bas du dos s\'arrondisse.')),
      Mistake(Flaw.half, Spot.knees, ('Barely bending the knees', 'Plier à peine les genoux'), ('Take weight off and go down to a right angle.', 'Allégez et descendez jusqu\'à l\'angle droit.')),
    ],
  ),
  Move(
    'leg-press-calf-raise',
    yaw: 62,
    path: false,
    works: const [Region.calves],
    act: (k) => legPress(k, feet: 0.1, knees: 0.1, calves: true),
    setup: ('Balls of the feet on the bottom edge of the plate, legs almost straight.', 'Avant des pieds sur le bord bas du plateau, jambes presque tendues.'),
    go: ('Push the plate with the toes, as far as the ankles go.', 'Poussez le plateau avec la pointe des pieds, le plus loin possible.'),
    back: ('Let the toes come back slowly until the calves stretch.', 'Laissez revenir les pointes lentement jusqu\'à étirer les mollets.'),
    wrong: const [
      Mistake(
        Flaw.lock,
        Spot.knees,
        ('Pushing with the thighs', 'Pousser avec les cuisses'),
        ('The knees keep the same soft bend. Only the ankles move.', 'Les genoux gardent la même légère flexion. Seules les chevilles bougent.'),
      ),
      Mistake(Flaw.rush, Spot.feet, ('Bouncing', 'Rebondir'), ('Two seconds on the way back, then a pause in the stretch.', 'Deux secondes au retour, puis une pause dans l\'étirement.')),
    ],
  ),
  Move(
    'standing-leg-curl',
    yaw: 70,
    path: false,
    near: 1,
    works: const [Region.hamstrings],
    helps: const [Region.calves],
    act: (k) {
      final lift = k.by(Flaw.sag, k.t);
      final p = Pose(hip: V3(0, 0.985, 0), lean: 12 + 14 * lift, neck: -8);
      p.rightLeg = foot(0.1, 0.02, y: 0.045, kneeOut: 0.05).mirrored;
      final knee = p.hipJoint(1) + swing(-3 + 42 * lift) * thighLength;
      final a = k.at(-6, -108) + 30 * lift;
      p.leftLeg = through(p.hipJoint(1), knee, knee + swing(a) * shinLength, follow: 96);
      p.arms = Arm(V3(0.22, 1.16, 0.45), elbow: V3(0.6, -1, -0.4), thumb: V3.up);
      final pivot = V3(0.24, 0.55, 0);
      final roll = V3(0.1, 0.55, 0) + swing(k.at(-6, -108)) * (shinLength - 0.05) + swing(k.at(-96, -198)) * 0.092;
      final g = Gear()
        ..box(V3(0, 0.02, 0.12), 0.56, 0.04, 0.7, Paints.dark)
        ..pad(V3(0, 0.56, 0.12), V3(0, 0.86, 0.13), V3(0, 0, -1), width: 0.4)
        ..rod(V3(0, 0.72, 0.18), V3(0, 0.72, 0.5), 0.024, Paints.frame)
        ..box(V3(0, 0.72, 0.52), 0.09, 1.44, 0.09, Paints.frame)
        ..rod(V3(-0.22, 1.16, 0.51), V3(0.22, 1.16, 0.51), 0.018, Paints.dark)
        ..rod(roll - V3(0.09, 0, 0), roll + V3(0.09, 0, 0), 0.045, Paints.pad)
        ..rod(roll + V3(0.09, 0, 0), V3(0.24, roll.y, roll.z), 0.014, Paints.steel)
        ..rod(pivot, V3(0.24, roll.y, roll.z), 0.018, Paints.dark)
        ..disc(pivot, V3.left, 0.055, 0.03, Paints.frame)
        ..rod(pivot, V3(0.24, 0.55, 0.5), 0.018, Paints.frame)
        ..rod(V3(0.24, 0.55, 0.5), V3(0, 0.55, 0.52), 0.018, Paints.frame)
        ..stack(V3(0, 0, 0.72), k.t * 0.3);
      for (final s in [1, -1]) {
        g
          ..grab(p, s)
          ..rod(p.grip(s), V3(s * 0.22, 1.16, 0.51), 0.016, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Thighs against the pad, roller just above the heel, hands on the handles.', 'Cuisses contre le coussin, boudin juste au-dessus du talon, mains sur les poignées.'),
    go: ('Bring one heel up to the glutes and squeeze.', 'Ramenez un talon vers le fessier et serrez.'),
    back: ('Lower it slowly until the leg is straight.', 'Redescendez lentement jusqu\'à tendre la jambe.'),
    wrong: const [
      Mistake(
        Flaw.sag,
        Spot.knees,
        ('Knee coming forward', 'Genou qui avance'),
        ('Keep the thigh pressed on the pad. Only the shin moves.', 'Gardez la cuisse collée au coussin. Seul le tibia bouge.'),
      ),
      Mistake(Flaw.rush, Spot.feet, ('Letting the leg drop', 'Laisser retomber la jambe'), ('Count two full seconds on the way down.', 'Comptez deux vraies secondes à la descente.')),
    ],
  ),
  Move(
    'glute-ham-raise',
    yaw: 74,
    lowerFirst: true,
    path: false,
    works: const [Region.hamstrings, Region.glutes],
    helps: const [Region.calves, Region.lowerBack],
    act: (k) {
      final fold = k.by(Flaw.swing, 40 * k.t);
      final lean = k.at(6, 84);
      final knee = V3(0.095, 0.78, 0);
      final hip = V3(0, knee.y + thighLength * cos(rad(lean - fold)), thighLength * sin(rad(lean - fold)));
      final p = Pose(hip: hip, lean: lean + fold * 0.4, round: -k.by(Flaw.arch, 40 * (1 - k.t * 0.4)), neck: k.at(0, -10));
      p.legs = through(p.hipJoint(1), knee, V3(0.095, 0.8, -0.429), toes: V3(0, -1, 0), sole: V3(0, 0, -1));
      p.arms = onChest(p);
      final g = Gear()
        ..rod(V3(-0.2, 0.62, 0.12), V3(0.2, 0.62, 0.12), 0.105, Paints.pad)
        ..rod(V3(0, 0.55, 0.12), V3(0, 0.03, 0.12), 0.03, Paints.frame)
        ..rod(V3(0, 0.05, -0.56), V3(0, 0.05, 0.4), 0.028, Paints.frame)
        ..box(V3(0, 0.025, 0.38), 0.56, 0.05, 0.08, Paints.frame)
        ..box(V3(0, 0.025, -0.54), 0.56, 0.05, 0.08, Paints.frame)
        ..box(V3(0, 0.76, -0.535), 0.42, 0.34, 0.03, Paints.dark)
        ..rod(V3(0, 0.7, -0.56), V3(0, 0.05, -0.56), 0.028, Paints.frame)
        ..roller(V3(0, 0.895, -0.37), half: 0.2, radius: 0.045)
        ..roller(V3(0, 0.695, -0.37), half: 0.2, radius: 0.045)
        ..rod(V3(0.22, 0.695, -0.37), V3(0.22, 0.895, -0.37), 0.014, Paints.steel)
        ..rod(V3(-0.22, 0.695, -0.37), V3(-0.22, 0.895, -0.37), 0.014, Paints.steel)
        ..rod(V3(0.2, 0.795, -0.37), V3(0.2, 0.795, -0.53), 0.016, Paints.dark)
        ..rod(V3(-0.2, 0.795, -0.37), V3(-0.2, 0.795, -0.53), 0.016, Paints.dark);
      g.outline.add(V3(0, 0.05, 0.3));
      return Shot(p, g);
    },
    setup: ('Feet flat on the plate, ankles locked, knees just behind the pad, body upright.', 'Pieds à plat contre la plaque, chevilles bloquées, genoux juste derrière le coussin, corps droit.'),
    go: ('Lower the whole body forward in one block until it is level.', 'Descendez tout le corps d\'un bloc vers l\'avant, jusqu\'à l\'horizontale.'),
    back: ('Pull with the hamstrings to come back up, hips open.', 'Tirez avec les ischios pour remonter, hanches ouvertes.'),
    wrong: const [
      Mistake(
        Flaw.swing,
        Spot.hips,
        ('Folding at the hips', 'Plier aux hanches'),
        ('Squeeze the glutes: knees, hips and shoulders stay in line.', 'Serrez les fessiers : genoux, hanches et épaules restent alignés.'),
      ),
      archedBack,
    ],
  ),
  Move(
    'machine-crunch',
    yaw: 66,
    path: false,
    works: const [Region.abs],
    helps: const [Region.obliques],
    act: (k) {
      final flat = k.by(Flaw.swing, k.t);
      final p = seated(k, y: 0.55, lean: k.at(-6, 14) + 30 * flat, round: k.at(2, 58) - 50 * flat, neck: k.at(0, 10), feet: 0.16, footZ: 0.4);
      p.arms = Arm(p.chest(V3(0.2, 0.235, 0.2)), elbow: p.chest.r(V3(0.25, -1, 0.3)), thumb: p.chest.r(over));
      final pivot = V3(0, 0.78, -0.02);
      final g = Gear()
        ..stool(p.hip, back: 0.14)
        ..backrest(seated(Take(0), y: 0.55, lean: -6), from: 0.02, to: 0.3)
        ..rod(V3(0, 0.42, -0.14), V3(0, 0.42, -0.42), 0.024, Paints.frame)
        ..box(V3(0, 0.78, -0.42), 0.09, 1.56, 0.09, Paints.frame)
        ..rod(V3(-0.36, 0.78, -0.4), V3(0.36, 0.78, -0.4), 0.024, Paints.frame)
        ..roller(V3(0, 0.2, 0.47), half: 0.2, radius: 0.045)
        ..rod(V3(0, 0.2, 0.47), V3(0, 0.38, 0.12), 0.02, Paints.frame)
        ..stack(V3(0, 0, -0.6), k.t * 0.3);
      for (final s in [1, -1]) {
        final h = p.grip(s);
        final side = V3(s * 0.36, h.y, h.z);
        g
          ..grab(p, s, length: 0.16)
          ..rod(h + V3(s * 0.07, 0, 0), side, 0.016, Paints.dark)
          ..rod(side, pivot + V3(s * 0.36, 0, 0), 0.02, Paints.dark)
          ..rod(pivot + V3(s * 0.36, 0, 0), V3(s * 0.36, 0.78, -0.4), 0.022, Paints.frame)
          ..disc(pivot + V3(s * 0.36, 0, 0), V3.left, 0.05, 0.03, Paints.frame);
      }
      return Shot(p, g);
    },
    setup: ('Hips deep in the seat, feet behind the roller, hands on the handles.', 'Bassin au fond du siège, pieds derrière le boudin, mains sur les poignées.'),
    go: ('Curl the ribs towards the hips, breathing out.', 'Enroulez les côtes vers le bassin en soufflant.'),
    back: ('Unroll slowly, without letting the plates touch.', 'Déroulez lentement, sans laisser les plaques se toucher.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.back, ('Bowing with a flat back', 'Se pencher dos plat'), ('Round the back: it is the spine that curls.', 'Arrondissez le dos : c\'est la colonne qui s\'enroule.')),
      rushed,
    ],
  ),
];
