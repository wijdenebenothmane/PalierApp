import 'dart:math';

import 'body.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';

/// Arms raised in a circle around the shoulders; [ahead] degrees in front of the body.
Arm _raise(Pose p, double angle, {double ahead = 22, double length = 0.575, V3? thumb, int side = 1}) {
  final way = swing(angle, 0), a = rad(ahead);
  // Turn the plane of the raise from the front to the side of the body.
  V3 turned(V3 v) => V3(side * v.z * cos(a), v.y, v.z * sin(a));
  return Arm(p.shoulder(side) + turned(way) * length, elbow: V3(-side * 0.1, angle > 45 ? -0.5 : 0, -1), thumb: thumb ?? V3(side * 0.1, 0.25, 1));
}

Shot _pressSeated(Take k, {required bool machine}) {
  final p = seated(k, y: 0.53, lean: -8, shrug: k.at(0, 0.03), feet: 0.22, footZ: 0.38);
  final low = p.fromShoulders(machine ? 0.36 : 0.395, 0.115, machine ? 0.07 : 0.03), high = press(p, machine ? 0.27 : 0.18, p.shoulder(1).z + 0.03);
  final drift = k.by(Flaw.drift, 1);
  p.arms = Arm(k.move(low, high) + V3(0, 0, 0.24 * drift * (1 - k.t * 0.4)), elbow: V3(0.3, -1, 0.10 + 0.3 * drift), thumb: over);
  final g = Gear()
    ..stool(p.hip, back: 0.14)
    ..backrest(seated(const Take(0), y: 0.53, lean: -8), from: 0.03, to: 0.56);
  if (machine) {
    g
      ..rod(const V3(0, 0.40, -0.14), const V3(0, 0.40, -0.50), 0.024, Paints.frame)
      ..box(const V3(0, 0.62, -0.50), 0.09, 1.24, 0.09, Paints.frame)
      ..rod(const V3(-0.52, 1.10, -0.48), const V3(0.52, 1.10, -0.48), 0.022, Paints.frame)
      ..stack(const V3(0, 0, -0.68), k.t * 0.36);
    for (final s in [1.0, -1.0]) {
      final h = p.grip(s.toInt());
      g
        ..grab(p, s.toInt())
        ..rod(h + V3(s * 0.07, 0, 0), V3(s * 0.52, h.y - 0.02, h.z - 0.06), 0.017, Paints.dark)
        ..rod(V3(s * 0.52, h.y - 0.02, h.z - 0.06), V3(s * 0.52, 1.10, -0.48), 0.017, Paints.dark);
    }
  } else {
    g
      ..rod(const V3(0, 0.36, -0.10), const V3(0, 0.05, -0.34), 0.024, Paints.frame)
      ..rod(const V3(0, 0.80, -0.22), const V3(0, 0.05, -0.34), 0.024, Paints.frame)
      ..box(const V3(0, 0.025, -0.34), 0.46, 0.05, 0.07, Paints.frame)
      ..dumbbells(p);
  }
  return Shot(p, g);
}

const _swingUp = Mistake(Flaw.swing, Spot.back, ('Throwing the weight up', 'Lancer la charge'), ('Stand still, knees soft. If the body moves, take a lighter pair.', 'Restez immobile, genoux souples. Si le corps bouge, prenez plus léger.'));

final shoulderMoves = <Move>[
  Move(
    'overhead-press',
    yaw: 44,
    pitch: 5,
    bar: true,
    works: const [Region.frontDelt, Region.sideDelt],
    helps: const [Region.triceps, Region.abs, Region.traps],
    act: (k) {
      final past = part(k.t, 0.35, 1);
      final p = standing(k, lean: lerp(-5, 0, past) - k.by(Flaw.arch, 4), neck: lerp(-6, 4, past), shrug: k.at(0, 0.035))..legs = foot(0.14, 0, kneeOut: 0.1);
      final top = press(p, 0.29, -0.01);
      final y = lerp(p.shoulder(1).y - 0.005, top.y, k.t), z = lerp(0.145, -0.01, past) + k.by(Flaw.drift, 0.17 * (1 - k.t * 0.3));
      p.arms = Arm(V3(0.285, y, z), elbow: V3(lerp(0.15, 0.7, k.t), -1, lerp(0.55, 0.25, k.t)), thumb: over);
      return Shot(p, Gear()..bar(p, k));
    },
    setup: ('Bar on the front of the shoulders, elbows just ahead of it, glutes and belly tight.', 'Barre sur l\'avant des épaules, coudes légèrement devant, fessiers et ventre serrés.'),
    go: ('Press straight up, moving the head back to let the bar pass, then stand under it.', 'Poussez à la verticale, tête en retrait pour laisser passer la barre, puis placez-vous dessous.'),
    back: ('Bring it down the same line to the collarbones.', 'Redescendez par le même chemin jusqu\'aux clavicules.'),
    wrong: const [
      archedBack,
      Mistake(Flaw.drift, Spot.hands, ('Bar travelling in front', 'Barre qui passe trop devant'), ('Keep it close to the face: the shortest path is a vertical line.', 'Gardez-la près du visage : le chemin le plus court est la verticale.')),
    ],
  ),
  Move(
    'dumbbell-shoulder-press',
    yaw: 34,
    pitch: 5,
    works: const [Region.frontDelt, Region.sideDelt],
    helps: const [Region.triceps, Region.traps],
    act: (k) => _pressSeated(k, machine: false),
    setup: ('Back on the pad, dumbbells level with the ears, elbows under the wrists.', 'Dos au dossier, haltères à hauteur des oreilles, coudes sous les poignets.'),
    go: ('Press up and slightly in, until the arms are almost straight.', 'Poussez vers le haut en rapprochant légèrement, bras presque tendus.'),
    back: ('Lower to the ears, no higher and no lower.', 'Redescendez à hauteur des oreilles, ni plus haut ni plus bas.'),
    wrong: const [
      archedBack,
      Mistake(Flaw.drift, Spot.hands, ('Dumbbells drifting forward', 'Haltères qui partent vers l\'avant'), ('Keep the wrists above the elbows from start to finish.', 'Gardez les poignets au-dessus des coudes du début à la fin.')),
    ],
  ),
  Move(
    'machine-shoulder-press',
    yaw: 36,
    pitch: 5,
    works: const [Region.frontDelt, Region.sideDelt],
    helps: const [Region.triceps, Region.traps],
    act: (k) => _pressSeated(k, machine: true),
    setup: ('Seat height so the handles start level with the ears. Lower back on the pad.', 'Siège réglé pour partir à hauteur des oreilles. Bas du dos au dossier.'),
    go: ('Push up without locking the elbows hard.', 'Poussez vers le haut sans verrouiller brutalement les coudes.'),
    back: ('Come down slowly, stop before the plates touch.', 'Redescendez lentement, arrêtez avant que les plaques se touchent.'),
    wrong: const [archedBack, halfPull],
  ),
  Move(
    'lateral-raise',
    yaw: 18,
    works: const [Region.sideDelt],
    helps: const [Region.traps],
    act: (k) {
      final p = standing(k, hip: 0.935, lean: 6 + k.by(Flaw.swing, 18 * (1 - 2 * k.t)))..legs = foot(0.13, 0);
      p.arms = _raise(p, k.at(9, k.flaw == Flaw.shrug ? 112 : 86), thumb: V3(0.15, k.at(0, 0.12), 1));
      return Shot(p, Gear()..dumbbells(p, size: 0.85));
    },
    setup: ('Lean forward a touch, soft elbows, dumbbells beside the thighs.', 'Buste à peine penché, coudes souples, haltères le long des cuisses.'),
    go: ('Raise the arms out and a little forward, elbows leading, up to shoulder height.', 'Montez les bras sur les côtés, un peu vers l\'avant, coudes en tête, à hauteur d\'épaules.'),
    back: ('Lower in two or three seconds, without resting on the thighs.', 'Redescendez en deux ou trois secondes, sans vous reposer sur les cuisses.'),
    wrong: const [
      Mistake(Flaw.shrug, Spot.shoulders, ('Lifting with the neck', 'Monter avec les trapèzes'), ('Think of pushing the weights away from you, not up.', 'Pensez à éloigner les haltères de vous, pas à les monter.')),
      _swingUp,
    ],
  ),
  Move(
    'cable-lateral-raise',
    yaw: 14,
    near: 1,
    works: const [Region.sideDelt],
    helps: const [Region.traps],
    act: (k) {
      final p = standing(k, tilt: 4 - k.by(Flaw.swing, 22 * k.t))..legs = foot(0.12, 0);
      final low = V3(-0.02, 0.80, 0.15), a = _raise(p, k.flaw == Flaw.shrug ? 112 : 88).grip;
      p.leftArm = Arm(mix(low, a, k.t) + V3(0.10, -0.10, 0.08) * (4 * k.t * (1 - k.t)), elbow: V3(0.2, k.at(0, -0.6), -1), thumb: V3(k.at(-0.4, 0.2), 0.1, 1));
      p.rightArm = const Arm(V3(-0.60, 1.05, 0.02), elbow: V3(0, -1, -0.5), thumb: V3.up);
      final h = p.grip(1);
      return Shot(p, Gear()
        ..grab(p, 1)
        ..cable(h, const V3(-0.60, 0.16, 0.12))
        ..disc(const V3(-0.60, 0.16, 0.12), V3.forward, 0.045, 0.03, Paints.dark)
        ..box(const V3(-0.66, 1.0, 0.02), 0.09, 2.0, 0.09, Paints.frame)
        ..box(const V3(-0.66, 0.025, 0.02), 0.3, 0.05, 0.5, Paints.frame)
        ..stack(const V3(-0.90, 0, 0.0), k.t * 0.30));
    },
    setup: ('Side-on to the low pulley, cable passing in front of you, other hand on the post.', 'De profil à la poulie basse, câble devant vous, l\'autre main sur le montant.'),
    go: ('Raise the arm out to shoulder height, elbow slightly bent.', 'Montez le bras sur le côté à hauteur d\'épaule, coude légèrement fléchi.'),
    back: ('Resist the cable all the way back across the body.', 'Résistez au câble tout au long du retour devant le corps.'),
    wrong: const [
      Mistake(Flaw.shrug, Spot.shoulders, ('Shoulder rising with the arm', 'Épaule qui monte avec le bras'), ('Lower the shoulder first, then lift the arm.', 'Abaissez d\'abord l\'épaule, puis levez le bras.')),
      Mistake(Flaw.swing, Spot.back, ('Leaning away to lift', 'Se pencher pour monter'), ('Stand straight and let the shoulder do the work.', 'Restez droit et laissez l\'épaule travailler.')),
    ],
  ),
  Move(
    'face-pull',
    yaw: 142,
    works: const [Region.rearDelt, Region.midBack],
    helps: const [Region.traps, Region.sideDelt],
    act: (k) {
      final p = standing(k, hip: 0.93, z: -0.04, lean: -3 - k.by(Flaw.swing, 20 * k.t), reach: k.at(0.03, -0.02))
        ..leftLeg = foot(0.11, 0.16, out: 8)
        ..rightLeg = foot(0.11, -0.20, out: 16).mirrored;
      final low = k.by(Flaw.elbows, 1);
      p.arms = Arm(k.move(V3(0.06, 1.475, 0.58), mix(const V3(0.27, 1.585, 0.09), const V3(0.20, 1.30, 0.13), low)), elbow: mix(V3(1, k.at(0.1, -0.35), k.at(-0.2, -0.6)), const V3(0.5, -1, -0.8), low), thumb: V3(k.at(-0.2, 0.1), k.at(1, 0.45), k.at(-0.2, -1)));
      final link = V3(0, k.at(1.50, 1.555), k.at(0.70, 0.40));
      final g = Gear()
        ..cable(link, const V3(0, 1.62, 1.02))
        ..column(const V3(0, 1.62, 1.02), back: 0.10)
        ..stack(const V3(0, 0, 1.28), k.t * 0.30);
      for (final s in [1, -1]) {
        g.rod(p.grip(s) - p.handle(s) * (s * 0.055), p.grip(s) + p.handle(s) * (s * 0.055), 0.016, Paints.dark);
        g.rod(p.grip(s), link, 0.012, Paints.pad);
      }
      return Shot(p, g);
    },
    setup: ('Rope at face height, thumbs towards you, one foot back for balance.', 'Corde à hauteur du visage, pouces vers vous, un pied en arrière pour l\'équilibre.'),
    go: ('Pull towards the forehead and spread the rope, elbows high and wide.', 'Tirez vers le front en écartant la corde, coudes hauts et ouverts.'),
    back: ('Let the arms go long without losing the height of the elbows.', 'Laissez les bras s\'allonger sans baisser les coudes.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Elbows dropping', 'Coudes qui tombent'), ('Keep them at shoulder height. Low elbows turn it into a row.', 'Gardez-les à hauteur d\'épaules. Coudes bas, cela devient un rowing.')),
      Mistake(Flaw.swing, Spot.back, ('Leaning back to pull', 'Se pencher en arrière pour tirer'), ('This one is meant to be light. Lower the weight and stay upright.', 'Cet exercice se fait léger. Baissez la charge et restez droit.')),
    ],
  ),
  Move(
    'rear-delt-fly',
    yaw: 150,
    pitch: 14,
    works: const [Region.rearDelt],
    helps: const [Region.midBack, Region.traps],
    act: (k) {
      final p = seated(k, y: 0.53, lean: 4 - k.by(Flaw.swing, 24 * k.t), feet: 0.24, footZ: 0.34);
      final a = rad(k.at(94, -4));
      final bent = k.by(Flaw.elbows, 1);
      p.arms = Arm(p.shoulder(1) + V3(cos(a), -0.02, sin(a)) * lerp(0.565, lerp(0.565, 0.40, k.t), bent), elbow: V3(sin(a) + 0.2, -0.2, -cos(a) - 0.1), thumb: V3.up);
      final g = Gear()
        ..stool(p.hip)
        ..pad(const V3(0, 0.74, 0.165), const V3(0, 1.06, 0.190), const V3(0, 0, -1), width: 0.26)
        ..rod(const V3(0, 0.90, 0.24), const V3(0, 0.90, 0.56), 0.022, Paints.frame)
        ..box(const V3(0, 0.92, 0.58), 0.09, 1.84, 0.09, Paints.frame)
        ..rod(const V3(0, 1.80, 0.58), const V3(0, 1.80, 0.02), 0.026, Paints.frame)
        ..rod(const V3(-0.21, 1.80, 0.02), const V3(0.21, 1.80, 0.02), 0.026, Paints.frame)
        ..stack(const V3(0, 0, 0.76), k.t * 0.28);
      for (final s in [1.0, -1.0]) {
        final h = p.grip(s.toInt());
        g
          ..grab(p, s.toInt(), length: 0.18)
          ..rod(h + const V3(0, 0.09, 0), V3(h.x, 1.74, h.z), 0.017, Paints.dark)
          ..rod(V3(h.x, 1.74, h.z), V3(s * 0.20, 1.76, 0.02), 0.017, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Chest on the pad, handles at shoulder height, arms almost straight.', 'Poitrine contre le coussin, poignées à hauteur d\'épaules, bras presque tendus.'),
    go: ('Open the arms wide, as if drawing a half circle, until they line up with the body.', 'Ouvrez grand les bras, en demi-cercle, jusqu\'à l\'alignement du corps.'),
    back: ('Come back slowly, without letting the shoulders roll forward.', 'Revenez lentement, sans laisser les épaules s\'enrouler.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Pulling with bent elbows', 'Tirer coudes pliés'), ('Long arms, small bend. Bent elbows hand the work to the back.', 'Bras longs, légère flexion. Coudes pliés, c\'est le dos qui travaille.')),
      shrugging,
    ],
  ),
  Move(
    'upright-row',
    plates: const [10],
    yaw: 24,
    bar: true,
    works: const [Region.sideDelt, Region.traps],
    helps: const [Region.biceps, Region.frontDelt],
    act: (k) {
      final p = standing(k, lean: 2 + k.by(Flaw.swing, 20 * (1 - 1.6 * k.t)))..legs = foot(0.13, 0)..close = true;
      p.arms = Arm(k.move(hang(p, 0.23, 0.12), V3(0.23, 1.255 + k.by(Flaw.elbows, 0.16), 0.145)), elbow: V3(1, k.at(0, 0.30) + k.by(Flaw.elbows, 1.2 * k.t), -0.15), thumb: over);
      return Shot(p, Gear()..bar(p, k));
    },
    setup: ('Hands at shoulder width or wider, bar against the thighs.', 'Mains à largeur d\'épaules ou plus, barre contre les cuisses.'),
    go: ('Lead with the elbows and lift the bar along the body to the lower chest.', 'Montez les coudes en premier, barre près du corps, jusqu\'au bas de la poitrine.'),
    back: ('Lower it slowly along the same path.', 'Redescendez lentement par le même chemin.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Elbows above the shoulders', 'Coudes au-dessus des épaules'), ('Stop when elbows and shoulders are level, to spare the joint.', 'Arrêtez quand coudes et épaules sont au même niveau, pour ménager l\'articulation.')),
      _swingUp,
    ],
  ),
  Move(
    'front-raise',
    yaw: 58,
    works: const [Region.frontDelt],
    helps: const [Region.sideDelt, Region.chest],
    act: (k) {
      final p = standing(k, lean: 2 - k.by(Flaw.swing, 26 * k.t) + k.by(Flaw.swing, 10 * (1 - k.t)))..legs = foot(0.13, 0);
      p.arms = stretched(p, swing(k.at(12, k.flaw == Flaw.shrug ? 118 : 88), 0), elbow: V3(0.6, k.at(0, -0.8), k.at(-1, -0.1)), thumb: over);
      return Shot(p, Gear()..dumbbells(p, size: 0.85));
    },
    setup: ('Dumbbells in front of the thighs, palms towards you, belly tight.', 'Haltères devant les cuisses, paumes vers vous, ventre gainé.'),
    go: ('Raise the arms forward to eye level, elbows soft.', 'Montez les bras devant vous à hauteur des yeux, coudes souples.'),
    back: ('Lower slowly, and stop just before the thighs.', 'Redescendez lentement, arrêtez juste avant les cuisses.'),
    wrong: const [_swingUp, shrugging],
  ),
];
