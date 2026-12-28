import 'dart:math';

import 'body.dart';
import 'chest.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';
import 'stage.dart';

/// Curls: the upper arm stays, the forearm turns from [from] to [to] degrees.
Arm _curl(Take k, Pose p, {double upper = 4, double from = 8, double to = 138, double out = 5, V3 thumb = under}) {
  final cheat = k.by(Flaw.elbows, 1);
  return folded(p, swing(upper + 46 * cheat * k.t, out), swing(k.at(from, to), 0), thumb: thumb);
}

Pose _curling(Take k) => standing(k, lean: 2 + k.by(Flaw.swing, 16 - 40 * k.t))..legs = foot(0.12, 0);

const _elbowsForward = Mistake(Flaw.elbows, Spot.elbows, ('Elbows sliding forward', 'Coudes qui avancent'), ('Pin the elbows to your ribs. Only the forearms move.', 'Clouez les coudes aux côtes. Seuls les avant-bras bougent.'));
const _elbowsMoving = Mistake(Flaw.elbows, Spot.elbows, ('Elbows moving', 'Coudes qui bougent'), ('Fix the upper arms in place. The elbow is a hinge, nothing else.', 'Fixez le haut des bras. Le coude est une charnière, rien de plus.'));

final armMoves = <Move>[
  Move(
    'barbell-curl',
    plates: const [10],
    yaw: 42,
    bar: true,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = _curling(k);
      p.arms = _curl(k, p, out: 6, upper: 7, from: 18);
      p.close = true;
      return Shot(p, Gear()..bar(p, k, length: 1.5, inside: 0.46));
    },
    setup: ('Stand tall, hands at shoulder width, palms forward, elbows at your sides.', 'Debout, mains à largeur d\'épaules, paumes vers l\'avant, coudes le long du corps.'),
    go: ('Curl the bar up to the chest and squeeze the biceps hard.', 'Montez la barre vers la poitrine et contractez fort les biceps.'),
    back: ('Lower in two or three seconds until the arms are straight.', 'Redescendez en deux ou trois secondes jusqu\'aux bras tendus.'),
    wrong: const [swinging, _elbowsForward],
  ),
  Move(
    'dumbbell-curl',
    yaw: 40,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = _curling(k);
      // The palms turn up on the way.
      p.arms = _curl(k, p, out: 8, thumb: mix(const V3(0.35, 0, 1), under, part(k.t, 0, 0.5)));
      return Shot(p, Gear()..dumbbells(p, size: 0.9));
    },
    setup: ('Arms long at your sides, palms facing the body.', 'Bras longs le long du corps, paumes vers les cuisses.'),
    go: ('Curl and turn the palms up as you rise, little finger towards you.', 'Montez en tournant les paumes vers le haut, petit doigt vers vous.'),
    back: ('Lower slowly and turn the palms back in.', 'Redescendez lentement en ramenant les paumes vers le corps.'),
    wrong: const [swinging, _elbowsForward],
  ),
  Move(
    'hammer-curl',
    yaw: 46,
    works: const [Region.biceps, Region.forearms],
    act: (k) {
      final p = _curling(k);
      p.arms = _curl(k, p, out: 7, to: 132, thumb: swing(k.at(98, 222)));
      return Shot(p, Gear()..dumbbells(p, size: 0.9));
    },
    setup: ('Palms facing each other, thumbs on top, as if holding two hammers.', 'Paumes face à face, pouces vers le haut, comme si vous teniez deux marteaux.'),
    go: ('Lift without turning the wrists, up to the front of the shoulders.', 'Montez sans tourner les poignets, jusqu\'à l\'avant des épaules.'),
    back: ('Lower under control to straight arms.', 'Redescendez en contrôlant, bras tendus.'),
    wrong: const [swinging, _elbowsForward],
  ),
  Move(
    'incline-curl',
    yaw: 62,
    works: const [Region.biceps],
    act: (k) {
      final p = lying(k, y: 0.50, incline: 46, feet: 0.20, footZ: 0.44);
      p.arms = _curl(k, p, upper: -8, from: -2, to: 128, out: 6);
      return Shot(p, Gear()
        ..pad(const V3(0, 0.395, -0.10), const V3(0, 0.395, 0.24), V3.up)
        ..backrest(p, to: 0.66, width: 0.27)
        ..rod(p.pelvis(const V3(0, 0.50, -0.18)), V3(0, 0.03, p.pelvis(const V3(0, 0.50, -0.18)).z - 0.05), 0.026, Paints.frame)
        ..rod(const V3(0, 0.05, -0.66), const V3(0, 0.05, 0.22), 0.026, Paints.frame)
        ..rod(const V3(0, 0.05, 0.16), const V3(0, 0.33, 0.16), 0.026, Paints.frame)
        ..box(const V3(0, 0.025, 0.18), 0.5, 0.05, 0.07, Paints.frame)
        ..dumbbells(p, size: 0.9));
    },
    setup: ('Bench around 50 degrees, back flat, arms hanging straight down behind you.', 'Banc à environ 50 degrés, dos plaqué, bras pendants derrière vous.'),
    go: ('Curl up without letting the elbows come forward.', 'Montez sans laisser les coudes avancer.'),
    back: ('Go all the way down: the stretch is what makes this one work.', 'Descendez jusqu\'en bas : c\'est l\'étirement qui fait tout l\'intérêt.'),
    wrong: const [_elbowsForward, halfPull],
  ),
  Move(
    'preacher-curl',
    yaw: 64,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = seated(k, y: 0.53, lean: 12 - k.by(Flaw.swing, 24 * k.t), shrug: 0.01, reach: 0.02, feet: 0.24, footZ: 0.30);
      final lift = k.by(Flaw.elbows, 1) * k.t;
      p.arms = folded(p, swing(48 + 34 * lift, -4), swing(k.at(56, 168), -2), thumb: under);
      const u = V3(0, -0.669, 0.743), n = V3(0, 0.743, 0.669);
      final still = seated(const Take(0), y: 0.53, lean: 12, shrug: 0.01, reach: 0.02).shoulder(1);
      final from = V3(0, still.y, still.z) + u * 0.06 - n * 0.055, to = from + u * 0.34;
      final mid = (p.grip(1) + p.grip(-1)) * 0.5;
      final elbow = V3(0, still.y, still.z) + swing(48) * upperArmLength;
      final g = Gear()
        ..stool(p.hip)
        ..pad(from, to, n, width: 0.52)
        ..rod(V3(0, to.y + 0.05, to.z - 0.06), V3(0, 0.03, to.z - 0.06), 0.026, Paints.frame)
        ..box(V3(0, 0.025, to.z - 0.06), 0.5, 0.05, 0.4, Paints.frame)
        ..rod(mid - const V3(0.27, 0, 0), mid + const V3(0.27, 0, 0), 0.016, Paints.steel);
      for (final s in [1.0, -1.0]) {
        g.rod(mid + V3(s * 0.33, 0, 0), elbow + V3(s * 0.33, 0, 0), 0.016, Paints.dark);
        g.disc(elbow + V3(s * 0.33, 0, 0), V3.left, 0.05, 0.03, Paints.frame);
        g.rod(mid + V3(s * 0.26, 0, 0), mid + V3(s * 0.33, 0, 0), 0.016, Paints.steel);
      }
      return Shot(p, g);
    },
    setup: ('Armpits against the top of the pad, upper arms flat on it.', 'Aisselles contre le haut du pupitre, bras posés à plat dessus.'),
    go: ('Curl until the forearms are almost vertical.', 'Montez jusqu\'à avoir les avant-bras presque verticaux.'),
    back: ('Lower until the arms are nearly straight, never dropping at the end.', 'Redescendez presque bras tendus, sans jamais lâcher à la fin.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Elbows lifting off the pad', 'Coudes qui décollent du pupitre'), ('Press the back of the arms into the pad for the whole set.', 'Appuyez l\'arrière des bras sur le pupitre pendant toute la série.')),
      rushed,
    ],
  ),
  Move(
    'cable-curl',
    yaw: 60,
    works: const [Region.biceps],
    helps: const [Region.forearms],
    act: (k) {
      final p = _curling(k);
      p.arms = _curl(k, p, out: 2, from: 14);
      p.close = true;
      final mid = (p.grip(1) + p.grip(-1)) * 0.5;
      return Shot(p, Gear()
        ..rod(mid - const V3(0.27, 0, 0), mid + const V3(0.27, 0, 0), 0.015, Paints.steel)
        ..cable(mid, const V3(0, 0.16, 0.60))
        ..disc(const V3(0, 0.16, 0.60), V3.left, 0.045, 0.03, Paints.dark)
        ..box(const V3(0, 1.0, 0.70), 0.09, 2.0, 0.09, Paints.frame)
        ..box(const V3(0, 0.025, 0.72), 0.5, 0.05, 0.36, Paints.frame)
        ..stack(const V3(0, 0, 0.90), k.t * 0.36));
    },
    setup: ('One step from the low pulley, elbows at your sides, chest up.', 'À un pas de la poulie basse, coudes le long du corps, poitrine sortie.'),
    go: ('Curl the bar towards the shoulders and hold a second.', 'Montez la barre vers les épaules et tenez une seconde.'),
    back: ('Let the cable straighten the arms slowly: it pulls all the way.', 'Laissez le câble tendre les bras lentement : il tire jusqu\'au bout.'),
    wrong: const [_elbowsForward, swinging],
  ),
  Move(
    'triceps-pushdown',
    yaw: 94,
    works: const [Region.triceps],
    act: (k) {
      final p = standing(k, hip: 0.935, z: -0.02, lean: 9 + k.by(Flaw.swing, 24 * k.t), neck: -4)..legs = foot(0.12, 0);
      final cheat = k.by(Flaw.elbows, 1);
      p.arms = folded(p, swing(6 + 52 * cheat * (1 - k.t), 5), swing(k.at(112, 10), k.at(-6, 4)), thumb: swing(k.at(200, 96), k.at(0, 10)));
      final link = V3(0, (p.grip(1).y + p.grip(-1).y) / 2 + k.at(0.10, 0.18), p.grip(1).z + k.at(0.02, 0.05));
      final g = Gear()
        ..cable(link, const V3(0, 2.02, 0.44))
        ..column(const V3(0, 2.02, 0.44), back: 0.12)
        ..stack(const V3(0, 0, 0.74), k.t * 0.32);
      for (final s in [1, -1]) {
        g
          ..rod(p.grip(s) - p.handle(s) * (s * 0.06), p.grip(s) + p.handle(s) * (s * 0.055), 0.016, Paints.dark)
          ..rod(p.grip(s), link, 0.012, Paints.pad);
      }
      return Shot(p, g);
    },
    setup: ('Close to the pulley, elbows pinned at your sides, forearms up.', 'Près de la poulie, coudes collés au corps, avant-bras relevés.'),
    go: ('Push down until the arms are straight and spread the rope at the bottom.', 'Poussez vers le bas jusqu\'à tendre les bras, en écartant la corde en bas.'),
    back: ('Let the forearms rise to just above the elbow line.', 'Laissez remonter les avant-bras juste au-dessus des coudes.'),
    wrong: const [
      _elbowsMoving,
      Mistake(Flaw.swing, Spot.shoulders, ('Pushing with the body weight', 'Pousser avec le poids du corps'), ('Stand up straight. If you must lean on it, it is too heavy.', 'Redressez-vous. S\'il faut s\'appuyer dessus, c\'est trop lourd.')),
    ],
  ),
  Move(
    'overhead-triceps-extension',
    yaw: 122,
    works: const [Region.triceps],
    act: (k) {
      final p = standing(k, hip: 0.90, z: 0.02, lean: 26, neck: -8)
        ..leftLeg = foot(0.10, 0.30, out: 4)
        ..rightLeg = foot(0.10, -0.26, out: 12).mirrored;
      final cheat = k.by(Flaw.elbows, 1);
      p.arms = folded(p, swing(142 - 40 * cheat, -2 + 26 * k.by(Flaw.flare, 1)), swing(k.at(238, 136), k.at(-6, 2)), thumb: swing(k.at(328, 226)));
      final link = (p.grip(1) + p.grip(-1)) * 0.5 + (const V3(0, 1.55, -0.95) - (p.grip(1) + p.grip(-1)) * 0.5).unit * 0.14;
      final g = Gear()
        ..cable(link, const V3(0, 1.55, -0.95))
        ..column(const V3(0, 1.55, -0.95), back: -0.12)
        ..stack(const V3(0, 0, -1.24), k.t * 0.32);
      for (final s in [1, -1]) {
        g
          ..rod(p.grip(s) - p.handle(s) * (s * 0.06), p.grip(s) + p.handle(s) * (s * 0.055), 0.016, Paints.dark)
          ..rod(p.grip(s), link, 0.012, Paints.pad);
      }
      return Shot(p, g);
    },
    setup: ('Back to the pulley, one foot forward, elbows beside the head.', 'Dos à la poulie, un pied devant, coudes de chaque côté de la tête.'),
    go: ('Straighten the arms forward and up, without moving the elbows.', 'Tendez les bras vers l\'avant et le haut, sans bouger les coudes.'),
    back: ('Bend slowly until the hands are behind the head and the triceps stretch.', 'Pliez lentement jusqu\'à amener les mains derrière la tête, triceps étirés.'),
    wrong: const [
      Mistake(Flaw.flare, Spot.elbows, ('Elbows opening wide', 'Coudes qui s\'ouvrent'), ('Point both elbows forward and keep them close to the ears.', 'Pointez les coudes vers l\'avant et gardez-les près des oreilles.')),
      archedBack,
    ],
  ),
  Move(
    'skull-crusher',
    plates: const [10],
    yaw: 74,
    pitch: 18,
    lowerFirst: true,
    bar: true,
    works: const [Region.triceps],
    act: (k) {
      final p = lying(k);
      final cheat = k.by(Flaw.elbows, 1);
      p.arms = folded(p, swing(198 - 52 * cheat * k.t, 2 + 30 * k.by(Flaw.flare, 1)), swing(k.at(196, 304), 0), thumb: over);
      return Shot(p, Gear()
        ..bench(0.445, -0.86, 0.20)
        ..bar(p, k, length: 1.4, inside: 0.40));
    },
    setup: ('Lying on the bench, bar above the forehead, upper arms leaning slightly back.', 'Allongé sur le banc, barre au-dessus du front, bras légèrement inclinés vers l\'arrière.'),
    go: ('Bend only the elbows and lower the bar just behind the top of the head.', 'Pliez seulement les coudes et descendez la barre juste derrière le haut du crâne.'),
    back: ('Straighten the arms without moving the elbows.', 'Tendez les bras sans bouger les coudes.'),
    wrong: const [
      _elbowsMoving,
      Mistake(Flaw.flare, Spot.elbows, ('Elbows opening wide', 'Coudes qui s\'ouvrent'), ('Keep them at shoulder width, pointing at the ceiling.', 'Gardez-les à largeur d\'épaules, pointés vers le plafond.')),
    ],
  ),
  Move(
    'close-grip-bench-press',
    yaw: 52,
    pitch: 16,
    lowerFirst: true,
    bar: true,
    works: const [Region.triceps, Region.chest],
    helps: const [Region.frontDelt],
    act: (k) => benchPress(k, width: 0.215, touch: 0.25, elbow: const V3(0.12, -1, 0.7)),
    setup: ('Hands at shoulder width, no closer, to spare the wrists. Shoulder blades pinched.', 'Mains à largeur d\'épaules, pas plus serré, pour ménager les poignets. Omoplates serrées.'),
    go: ('Lower to the bottom of the chest, elbows brushing the ribs.', 'Descendez vers le bas de la poitrine, coudes qui frôlent les côtes.'),
    back: ('Push up and finish with straight arms.', 'Poussez et finissez bras tendus.'),
    wrong: const [flaring, halfPull],
  ),
  Move(
    'triceps-dip-machine',
    yaw: 56,
    works: const [Region.triceps],
    helps: const [Region.chest, Region.frontDelt],
    act: (k) {
      final p = seated(k, y: 0.56, lean: 6 + k.by(Flaw.swing, 26 * k.t), shrug: k.at(0.02, -0.02) + k.by(Flaw.shrug, 0.03), feet: 0.20, footZ: 0.42);
      p.arms = Arm(k.move(const V3(0.285, 0.80, 0.11), V3(0.265, 0.445, 0.10)), elbow: const V3(0.25, 0, -1), thumb: ahead);
      final g = Gear()
        ..stool(p.hip, back: 0.16)
        ..backrest(seated(const Take(0), y: 0.56), from: 0.05, to: 0.50)
        ..box(const V3(0, 0.62, -0.44), 0.09, 1.24, 0.09, Paints.frame)
        ..rod(const V3(0, 0.80, -0.16), const V3(0, 0.80, -0.44), 0.024, Paints.frame)
        ..rod(const V3(-0.36, 0.62, -0.46), const V3(0.36, 0.62, -0.46), 0.022, Paints.frame)
        ..stack(const V3(0, 0, -0.64), k.t * 0.34);
      for (final s in [1.0, -1.0]) {
        final h = p.grip(s.toInt());
        g
          ..grab(p, s.toInt())
          ..rod(h + const V3(0, 0, 0.06), V3(s * 0.36, h.y, h.z + 0.04), 0.016, Paints.dark)
          ..rod(V3(s * 0.36, h.y, h.z + 0.04), V3(s * 0.36, 0.62, -0.46), 0.018, Paints.dark);
      }
      return Shot(p, g);
    },
    setup: ('Back on the pad, handles beside the ribs, shoulders low.', 'Dos au dossier, poignées près des côtes, épaules basses.'),
    go: ('Push the handles down until the arms are straight.', 'Poussez les poignées vers le bas jusqu\'à tendre les bras.'),
    back: ('Let them rise until the elbows reach a right angle.', 'Laissez remonter jusqu\'à l\'angle droit des coudes.'),
    wrong: const [
      shrugging,
      Mistake(Flaw.swing, Spot.shoulders, ('Folding over the handles', 'S\'écraser sur les poignées'), ('Keep the back on the pad. Only the elbows open and close.', 'Gardez le dos au dossier. Seuls les coudes s\'ouvrent et se ferment.')),
    ],
  ),
  Move(
    'wrist-curl',
    yaw: 52,
    pitch: 16,
    path: false,
    zoom: 1.5,
    focus: const V3(0, 0.66, 0.30),
    works: const [Region.forearms],
    act: (k) {
      final p = seated(k, y: 0.53, lean: 34, neck: 8, feet: 0.15, footZ: 0.44);
      final bend = rad(k.at(-42, 52)) * (k.flaw == Flaw.half ? 0.5 : 1);
      final lift = k.by(Flaw.elbows, 0.14 * k.t);
      final wrist = V3(0.15, 0.655 + lift, 0.475);
      final hand = V3(0, sin(bend), cos(bend));
      p.arms = Arm(wrist + hand * gripLength, elbow: const V3(0.25, -1, -0.7), thumb: under, hand: hand);
      return Shot(p, Gear()
        ..stool(p.hip)
        ..dumbbells(p, size: 0.85));
    },
    setup: ('Sitting, forearms resting on the thighs, palms up, wrists past the knees.', 'Assis, avant-bras posés sur les cuisses, paumes vers le haut, poignets au-delà des genoux.'),
    go: ('Curl the wrists up as high as they go.', 'Enroulez les poignets vers le haut, le plus haut possible.'),
    back: ('Lower slowly and let the weight roll towards the fingers.', 'Redescendez lentement en laissant le poids rouler vers les doigts.'),
    wrong: const [
      Mistake(Flaw.elbows, Spot.elbows, ('Forearms lifting off the thighs', 'Avant-bras qui décollent'), ('Press the forearms down. Only the hands move.', 'Appuyez les avant-bras. Seules les mains bougent.')),
      rushed,
    ],
  ),
];
