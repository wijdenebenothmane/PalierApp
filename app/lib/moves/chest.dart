import 'dart:math';

import 'body.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';
import 'stations.dart';

/// Lying presses. t = 0 with the arms straight, 1 with the weight on the chest.
/// [touch] is how far up the torso the weight comes down; on [rails], in a Smith machine.
Shot benchPress(Take k, {double incline = 0, double width = 0.40, double touch = 0.31, V3 elbow = const V3(0.25, -1, 0.15), bool dumbbells = false, bool rails = false}) {
  final p = lying(k, y: incline > 0 ? 0.50 : incline < 0 ? 0.62 : 0.55, incline: incline, reach: k.by(Flaw.shrug, 0.03), feet: 0.25, footZ: incline > 0 ? 0.40 : 0.36);
  final flare = k.by(Flaw.flare, 1), bent = k.by(Flaw.wrists, 1);
  if (incline < 0) p.legs = through(p.hipJoint(1), const V3(0.13, 0.71, 0.43), const V3(0.13, 0.35, 0.64), follow: 95);
  final low = p.pelvis(V3(width + (dumbbells ? 0.015 : 0), touch + 0.115 * flare, dumbbells ? 0.135 : 0.150));
  // The weight travels in a shallow curve, down towards the feet; on rails, straight down.
  final top = press(p, dumbbells ? 0.19 : width, rails ? low.z : p.shoulder(1).z + 0.02);
  final grip = k.move(top, low) + V3(0, 0, rails ? 0 : 0.03 * sin(pi * k.t));
  p.arms = Arm(grip, elbow: mix(elbow, const V3(0.7, -1, -0.75), flare), thumb: over, hand: bent > 0 ? const V3(0, 0.45, -1) : null);
  final g = Gear();
  if (incline > 0) {
    g
      ..pad(const V3(0, 0.395, -0.10), const V3(0, 0.395, 0.24), V3.up)
      ..backrest(p, to: 0.66, width: 0.28)
      ..rod(p.pelvis(const V3(0, 0.50, -0.18)), V3(0, 0.03, p.pelvis(const V3(0, 0.50, -0.18)).z), 0.026, Paints.frame)
      ..rod(const V3(0, 0.05, -0.80), const V3(0, 0.05, 0.22), 0.026, Paints.frame)
      ..rod(const V3(0, 0.05, 0.16), const V3(0, 0.33, 0.16), 0.026, Paints.frame)
      ..box(const V3(0, 0.025, 0.18), 0.5, 0.05, 0.07, Paints.frame);
  } else if (incline < 0) {
    final head = p.pelvis(const V3(0, 0.50, -0.18)), seat = p.pelvis(const V3(0, 0, -0.18));
    g
      ..backrest(p, from: -0.12, to: 0.68, width: 0.28)
      ..rod(head, V3(0, 0.03, head.z), 0.026, Paints.frame)
      ..rod(seat, V3(0, 0.03, seat.z), 0.026, Paints.frame)
      ..rod(V3(0, 0.04, head.z - 0.10), const V3(0, 0.04, 0.50), 0.026, Paints.frame)
      ..rod(const V3(0, 0.04, 0.46), const V3(0, 0.56, 0.40), 0.026, Paints.frame)
      ..rod(const V3(0, 0.42, 0.42), const V3(0, 0.44, 0.70), 0.02, Paints.frame)
      ..roller(const V3(0, 0.57, 0.40), half: 0.24)
      ..roller(const V3(0, 0.45, 0.70), half: 0.24);
  } else {
    g.bench(0.445, -0.86, 0.20);
  }
  dumbbells ? g.dumbbells(p) : g.bar(p, k);
  if (rails) smith(g, p.grip(1), post: p.grip(1).z - 0.50);
  return Shot(p, g);
}

/// Seated machine presses, pushing along [way].
Shot _machinePress(Take k, {double y = 0.88, V3 way = const V3(0, 0.02, 1), double travel = 0.40}) {
  final p = seated(k, y: 0.53, lean: -10, reach: k.at(-0.02, 0.02), feet: 0.22, footZ: 0.40);
  final from = V3(0.36, y + k.by(Flaw.flare, 0.09), 0.14);
  p.arms = Arm(from + way.unit * k.at(0, travel) - V3(k.at(0, 0.09), 0, 0), elbow: mix(const V3(0.55, -0.55, -1), const V3(1, 0.55, -0.6), k.by(Flaw.flare, 1)), thumb: over);
  final g = Gear()
    ..stool(p.hip, back: 0.14)
    ..backrest(p, from: 0.03, to: 0.62)
    ..rod(const V3(0, 0.40, -0.14), const V3(0, 0.40, -0.46), 0.024, Paints.frame)
    ..box(const V3(0, 0.85, -0.46), 0.09, 1.70, 0.09, Paints.frame)
    ..grab(p, 1)
    ..grab(p, -1)
    ..stack(const V3(0, 0, -0.64), k.t * 0.34);
  for (final s in [1.0, -1.0]) {
    final h = p.grip(s.toInt()) + p.handle(s.toInt()) * (s * 0.075);
    g
      ..rod(h, V3(s * 0.50, h.y + 0.10, h.z - 0.16), 0.017, Paints.dark)
      ..rod(V3(s * 0.50, h.y + 0.10, h.z - 0.16), V3(s * 0.44, 1.62, -0.42), 0.017, Paints.dark);
  }
  g.rod(const V3(-0.44, 1.62, -0.42), const V3(0.44, 1.62, -0.42), 0.022, Paints.frame);
  return Shot(p, g);
}

/// Arms opening and closing around the shoulders. [angle] 0 is straight out to the side, 90 straight in front.
Arm _hug(Pose p, double angle, {double length = 0.604, double drop = 0, V3 thumb = V3.up, double bend = 1}) {
  final a = rad(angle), way = V3(cos(a), -drop, sin(a));
  return Arm(p.shoulder(1) + way.unit * length, elbow: V3(sin(a) * 1.0, -0.25 * bend, -cos(a) * 1.0), thumb: thumb);
}

const _bouncing = Mistake(Flaw.half, Spot.hands, ('Stopping far from the chest', 'S\'arrêter loin de la poitrine'), ('Touch the chest softly on every rep. Take weight off if you cannot.', 'Effleurez la poitrine à chaque répétition. Allégez si vous n\'y arrivez pas.'));

/// Arms closing in front of the chest, between two pulleys at [height]. The hands go [from] so far under the shoulders [to] so far.
Shot cableFly(Take k, {double height = 1.92, double from = -0.18, double to = 0.62}) {
  final p = standing(k, hip: 0.915, z: 0.02, lean: k.at(10, 16) + k.by(Flaw.swing, 26 * k.t), neck: -6, reach: k.at(-0.02, 0.02))
    ..leftLeg = foot(0.10, 0.26, out: 6)
    ..rightLeg = foot(0.10, -0.24, out: 16).mirrored;
  final a = rad(k.at(6, 96)), drop = k.at(from, to);
  final straight = k.by(Flaw.elbows, 1);
  p.arms = Arm(p.shoulder(1) + V3(cos(a), -drop, sin(a)).unit * (straight > 0 ? lerp(0.40, 0.42, k.t) : 0.604), elbow: straight > 0 ? const V3(0.6, -0.4, -1) : V3(sin(a), 0.35, -cos(a) * 0.9), thumb: V3(0, k.at(0.9, 0.5), k.at(0.4, 1)));
  final g = Gear();
  for (final s in [1.0, -1.0]) {
    final pulley = V3(s * 0.98, height, -0.10), h = p.grip(s.toInt());
    g
      ..grab(p, s.toInt())
      ..cable(h, pulley)
      ..disc(pulley, V3.forward, 0.045, 0.03, Paints.dark)
      ..box(V3(s * 1.06, 1.03, -0.10), 0.09, 2.06, 0.09, Paints.frame)
      ..box(V3(s * 1.06, 0.025, -0.10), 0.16, 0.05, 0.5, Paints.frame)
      ..outline.add(V3(s * 0.80, 1.6, -0.1));
  }
  g.rod(const V3(-1.06, 2.04, -0.10), const V3(1.06, 2.04, -0.10), 0.025, Paints.frame);
  return Shot(p, g);
}

final chestMoves = <Move>[
  Move(
    'bench-press',
    yaw: 52,
    pitch: 16,
    lowerFirst: true,
    bar: true,
    works: const [Region.chest],
    helps: const [Region.triceps, Region.frontDelt],
    act: benchPress,
    setup: ('Eyes under the bar, shoulder blades pinched, feet planted, hands just wider than the shoulders.', 'Yeux sous la barre, omoplates serrées, pieds ancrés, mains un peu plus larges que les épaules.'),
    go: ('Lower the bar to the bottom of the chest, forearms vertical.', 'Descendez la barre vers le bas des pectoraux, avant-bras à la verticale.'),
    back: ('Push up and slightly back, until the bar is over the shoulders.', 'Poussez vers le haut et légèrement en arrière, jusqu\'au-dessus des épaules.'),
    wrong: const [flaring, _bouncing],
  ),
  Move(
    'incline-bench-press',
    yaw: 56,
    pitch: 12,
    lowerFirst: true,
    bar: true,
    works: const [Region.chest, Region.frontDelt],
    helps: const [Region.triceps],
    act: (k) => benchPress(k, incline: 32, touch: 0.37),
    setup: ('Bench at about 30 degrees, back flat on it, shoulder blades pinched.', 'Banc à environ 30 degrés, dos plaqué, omoplates serrées.'),
    go: ('Lower the bar to the top of the chest, just under the collarbones.', 'Descendez la barre vers le haut de la poitrine, juste sous les clavicules.'),
    back: ('Press straight up, until the bar is over the shoulders.', 'Poussez à la verticale, jusqu\'au-dessus des épaules.'),
    wrong: const [flaring, archedBack],
  ),
  Move(
    'dumbbell-bench-press',
    yaw: 52,
    pitch: 16,
    lowerFirst: true,
    works: const [Region.chest],
    helps: const [Region.triceps, Region.frontDelt],
    act: (k) => benchPress(k, dumbbells: true, width: 0.40, touch: 0.33),
    setup: ('Dumbbells above the chest, shoulder blades pinched, feet flat on the floor.', 'Haltères au-dessus de la poitrine, omoplates serrées, pieds à plat au sol.'),
    go: ('Open the arms and lower the weights beside the chest, forearms vertical.', 'Ouvrez les bras et descendez les haltères de chaque côté de la poitrine, avant-bras verticaux.'),
    back: ('Push up and bring the dumbbells closer, without clinking them.', 'Poussez en rapprochant les haltères, sans les cogner.'),
    wrong: const [flaring, _bouncing],
  ),
  Move(
    'incline-dumbbell-press',
    yaw: 56,
    pitch: 12,
    lowerFirst: true,
    works: const [Region.chest, Region.frontDelt],
    helps: const [Region.triceps],
    act: (k) => benchPress(k, incline: 32, dumbbells: true, touch: 0.39),
    setup: ('Bench at about 30 degrees. Higher than that, the shoulders take over.', 'Banc à environ 30 degrés. Au-delà, les épaules prennent le relais.'),
    go: ('Lower the dumbbells to each side of the upper chest, elbows under the wrists.', 'Descendez les haltères de chaque côté du haut de la poitrine, coudes sous les poignets.'),
    back: ('Press up over the shoulders, chest still proud.', 'Poussez au-dessus des épaules, poitrine toujours sortie.'),
    wrong: const [flaring, archedBack],
  ),
  Move(
    'chest-press',
    yaw: 52,
    works: const [Region.chest],
    helps: const [Region.triceps, Region.frontDelt],
    act: _machinePress,
    setup: ('Seat height so the handles are level with mid-chest. Back flat on the pad.', 'Siège réglé pour avoir les poignées à mi-poitrine. Dos plaqué au dossier.'),
    go: ('Push the handles forward until the arms are almost straight.', 'Poussez les poignées vers l\'avant jusqu\'à presque tendre les bras.'),
    back: ('Come back slowly until you feel the chest stretch.', 'Revenez lentement jusqu\'à sentir les pectoraux s\'étirer.'),
    wrong: const [flaring, shrugging],
  ),
  Move(
    'incline-chest-press',
    yaw: 52,
    works: const [Region.chest, Region.frontDelt],
    helps: const [Region.triceps],
    act: (k) => _machinePress(k, y: 0.94, way: const V3(0, 0.62, 1), travel: 0.43),
    setup: ('Handles level with the upper chest, shoulder blades pinched on the pad.', 'Poignées à hauteur du haut de la poitrine, omoplates serrées contre le dossier.'),
    go: ('Push up and forward, along the path of the machine.', 'Poussez vers le haut et l\'avant, en suivant la machine.'),
    back: ('Return under control, without letting the plates touch.', 'Revenez en contrôlant, sans laisser les plaques se toucher.'),
    wrong: const [shrugging, halfPull],
  ),
  Move(
    'pec-deck',
    yaw: 28,
    pitch: 14,
    works: const [Region.chest],
    helps: const [Region.frontDelt],
    act: (k) {
      final p = seated(k, y: 0.53, lean: -4 + k.by(Flaw.swing, 26 * k.t), reach: k.at(-0.02, 0.02), feet: 0.22, footZ: 0.40);
      final a = k.at(-4 - k.by(Flaw.elbows, 30), 101);
      p.arms = _hug(p, a, drop: 0.05);
      final g = Gear()
        ..stool(p.hip, back: 0.14)
        ..backrest(seated(const Take(0), y: 0.53, lean: -4), from: 0.03, to: 0.62)
        ..rod(const V3(0, 0.40, -0.14), const V3(0, 0.40, -0.36), 0.024, Paints.frame)
        ..box(const V3(0, 0.92, -0.36), 0.09, 1.84, 0.09, Paints.frame)
        ..rod(const V3(0, 1.80, -0.36), const V3(0, 1.80, 0), 0.026, Paints.frame)
        ..rod(const V3(-0.21, 1.80, 0), const V3(0.21, 1.80, 0), 0.026, Paints.frame)
        ..stack(const V3(0, 0, -0.54), k.t * 0.34);
      for (final s in [1.0, -1.0]) {
        final h = p.grip(s.toInt());
        g
          ..grab(p, s.toInt(), length: 0.18)
          ..rod(h + const V3(0, 0.09, 0), V3(h.x, 1.74, h.z), 0.017, Paints.dark)
          ..rod(V3(h.x, 1.74, h.z), V3(s * 0.20, 1.76, 0), 0.017, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Handles level with the chest, back on the pad, elbows slightly bent.', 'Poignées à hauteur de poitrine, dos au dossier, coudes légèrement fléchis.'),
    go: ('Bring the hands together in a wide arc, as if hugging a tree, and squeeze.', 'Rapprochez les mains en un grand arc, comme pour enlacer un arbre, et serrez.'),
    back: ('Open slowly until the arms are level with the chest, no further.', 'Ouvrez lentement jusqu\'à l\'alignement de la poitrine, pas plus loin.'),
    wrong: const [
      Mistake(Flaw.swing, Spot.shoulders, ('Back leaving the pad', 'Dos qui décolle du dossier'), ('Keep the shoulder blades on the pad, chest up, all through the rep.', 'Gardez les omoplates au dossier et la poitrine sortie du début à la fin.')),
      shrugging,
    ],
  ),
  Move(
    'cable-fly',
    yaw: 24,
    works: const [Region.chest],
    helps: const [Region.frontDelt],
    act: cableFly,
    setup: ('Pulleys high, one foot forward, slight lean, elbows softly bent.', 'Poulies hautes, un pied devant, buste à peine penché, coudes souples.'),
    go: ('Bring the hands down and together in front of the waist, and squeeze the chest.', 'Ramenez les mains vers le bas, devant la taille, et serrez les pectoraux.'),
    back: ('Open wide, slowly, keeping the same bend in the elbows.', 'Ouvrez grand, lentement, sans changer la flexion des coudes.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Turning it into a press', 'Le transformer en développé'), ('Freeze the elbow angle. The movement comes from the shoulders only.', 'Figez l\'angle des coudes. Le mouvement vient seulement des épaules.')),
      Mistake(Flaw.swing, Spot.back, ('Falling forward', 'Se laisser tomber vers l\'avant'), ('Brace the belly and keep the torso still.', 'Gainez le ventre et gardez le buste fixe.')),
    ],
  ),
  Move(
    'dumbbell-fly',
    yaw: 40,
    pitch: 20,
    lowerFirst: true,
    works: const [Region.chest],
    helps: const [Region.frontDelt],
    act: (k) {
      final p = lying(k);
      final a = rad(k.at(100, 8 - k.by(Flaw.sag, 30)));
      final way = V3(cos(a), sin(a), 0.10);
      p.arms = Arm(p.shoulder(1) + way.unit * (k.flaw == Flaw.elbows ? 0.619 : 0.594), elbow: V3(sin(a), -cos(a).abs() - 0.2, 0.2), thumb: const V3(0, 0, -1));
      return Shot(p, Gear()
        ..bench(0.445, -0.86, 0.20)
        ..dumbbells(p));
    },
    setup: ('Arms above the chest, palms facing each other, elbows slightly bent.', 'Bras au-dessus de la poitrine, paumes face à face, coudes légèrement fléchis.'),
    go: ('Open the arms wide, slowly, until the hands are level with the chest.', 'Ouvrez les bras lentement, jusqu\'à avoir les mains à hauteur de poitrine.'),
    back: ('Close the same wide arc, squeezing the chest at the top.', 'Refermez en suivant le même arc, en serrant les pectoraux en haut.'),
    wrong: const [
      Mistake(Flaw.sag, Spot.shoulders, ('Going below the bench', 'Descendre sous le banc'), ('Stop level with the chest. Lower only strains the shoulder.', 'Arrêtez à hauteur de poitrine. Plus bas, c\'est l\'épaule qui souffre.')),
      Mistake(Flaw.elbows, Spot.elbows, ('Locking the elbows straight', 'Bras verrouillés'), ('Keep a soft bend and never change it.', 'Gardez une légère flexion et ne la changez jamais.')),
    ],
  ),
  Move(
    'dip',
    yaw: 48,
    lowerFirst: true,
    works: const [Region.chest, Region.triceps],
    helps: const [Region.frontDelt],
    act: (k) {
      final p = Pose(hip: V3(0, k.at(1.325, 1.10), k.at(-0.05, -0.15)), lean: k.at(10, 30), neck: k.at(-6, -16), shrug: k.at(-0.015, 0.005) + k.by(Flaw.shrug, 0.075))
        ..legs = const Leg(V3(0, 0, 0));
      p.legs = Leg(p.hip + V3(0.07, k.at(-0.70, -0.66), k.at(-0.38, -0.40)), knee: const V3(0.05, 0, 1), follow: 120);
      final flare = k.by(Flaw.flare, 1);
      p.arms = Arm(V3(0.275, 1.15, 0.02), elbow: mix(const V3(0.25, 0, -1), const V3(1, 0, -0.25), flare), thumb: ahead);
      final g = Gear();
      for (final s in [1.0, -1.0]) {
        g
          ..rod(V3(s * 0.275, 1.15, 0.26), V3(s * 0.275, 1.15, -0.62), 0.020, Paints.steel)
          ..rod(V3(s * 0.275, 1.15, -0.58), V3(s * 0.275, 0.03, -0.58), 0.024, Paints.frame)
          ..rod(V3(s * 0.275, 1.15, 0.22), V3(s * 0.275, 0.03, 0.22), 0.024, Paints.frame)
          ..rod(V3(s * 0.275, 0.03, -0.66), V3(s * 0.275, 0.03, 0.30), 0.024, Paints.frame);
      }
      return Shot(p, g);
    },
    setup: ('Arms locked on the bars, shoulders down, ankles crossed behind you.', 'Bras tendus sur les barres, épaules basses, chevilles croisées derrière vous.'),
    go: ('Lean forward and lower until the upper arms are level with the floor.', 'Penchez-vous en avant et descendez jusqu\'à avoir les bras parallèles au sol.'),
    back: ('Push the bars down until the arms are straight.', 'Poussez sur les barres jusqu\'à tendre les bras.'),
    wrong: const [
      Mistake(Flaw.shrug, Spot.shoulders, ('Sinking into the shoulders', 'S\'enfoncer dans les épaules'), ('Keep a long neck, and stop at a right angle in the elbows.', 'Gardez le cou long, et arrêtez à l\'angle droit des coudes.')),
      flaring,
    ],
  ),
  Move(
    'push-up',
    yaw: 62,
    pitch: 12,
    lowerFirst: true,
    works: const [Region.chest],
    helps: const [Region.triceps, Region.frontDelt, Region.abs],
    act: (k) {
      final feet = onToes(0.075, -0.905, 72, knee: const V3(0, -1, 0.2)), ankle = feet.ankle;
      final sag = k.by(Flaw.sag, 1), rise = k.at(0.436, 0.12);
      final a = asin(rise / 1.325), way = V3(0, sin(a), cos(a));
      final hip = V3(0, ankle.y, ankle.z) + way * 0.865 + V3(0, -0.13 * sag * k.at(0.9, 0.35), 0);
      final p = Pose(hip: hip, lean: 90 - a * 180 / pi - 12 * sag, round: -30 * sag, neck: -14 + k.by(Flaw.neck, 44))
        ..legs = feet;
      final flare = k.by(Flaw.flare, 1);
      p.arms = Arm(V3(lerp(0.29, 0.39, flare), 0.035, lerp(0.455, 0.53, flare)), elbow: mix(const V3(0.55, 0.5, -1), const V3(1, 0.3, 0.05), flare), thumb: over, hand: const V3(0, -0.10, 1), open: true);
      return Shot(p, Gear()..box(const V3(0, 0.006, -0.18), 0.66, 0.012, 1.75, Paints.pad, round: 0.004));
    },
    setup: ('Hands under the shoulders, body in one straight line from head to heels.', 'Mains sous les épaules, corps en ligne droite de la tête aux talons.'),
    go: ('Lower the chest to just above the floor, elbows pointing back at an angle.', 'Descendez la poitrine juste au-dessus du sol, coudes orientés en biais vers l\'arrière.'),
    back: ('Push the floor away, keeping belly and glutes tight.', 'Repoussez le sol, ventre et fessiers serrés.'),
    wrong: const [
      Mistake(Flaw.sag, Spot.hips, ('Hips sagging', 'Bassin qui s\'affaisse'), ('Squeeze the glutes and pull the ribs in. Do it on the knees if needed.', 'Serrez les fessiers et rentrez les côtes. Passez sur les genoux si besoin.')),
      flaring,
    ],
  ),
];
