import { benchPress } from './chest';
import { Mistake, Move, Shot, Take } from './move';
import { Arm, Pose, gripLength, upperArmLength } from './pose';
import { Gear, Paints } from './props';
import { ahead, archedBack, flaring, folded, foot, halfPull, lying, over, rushed, seated, shrugging, standing, swing, swinging, under } from './rig';
import { V3, cos, mix, part, rad, sin, tap } from './space';

const _curl = (k: Take, p: Pose, { upper = 4, from = 8, to = 138, out = 5, thumb = under }: { upper?: number; from?: number; to?: number; out?: number; thumb?: V3 } = {}) => {
  const cheat = k.by('elbows', 1);
  return folded(p, swing(upper + 46 * cheat * k.t, out), swing(k.at(from, to), 0), { thumb });
};

const _curling = (k: Take) =>
  tap(standing(k, { lean: 2 + k.by('swing', 16 - 40 * k.t) }), (it) => {
    it.legs = foot(0.12, 0);
  });

const _elbowsForward = new Mistake(
  'elbows',
  'elbows',
  ['Elbows sliding forward', 'Coudes qui avancent'],
  ['Pin the elbows to your ribs. Only the forearms move.', 'Clouez les coudes aux côtes. Seuls les avant-bras bougent.'],
);

const _elbowsMoving = new Mistake(
  'elbows',
  'elbows',
  ['Elbows moving', 'Coudes qui bougent'],
  ['Fix the upper arms in place. The elbow is a hinge, nothing else.', 'Fixez le haut des bras. Le coude est une charnière, rien de plus.'],
);

export const armMoves = [
  new Move('barbell-curl', {
    plates: [10],
    yaw: 42,
    bar: true,
    works: ['biceps'],
    helps: ['forearms'],
    act: (k) => {
      const p = _curling(k);
      p.arms = _curl(k, p, { out: 6, upper: 12, from: 24 });
      return new Shot(p, new Gear().bar(p, k, { length: 1.5, inside: 0.46 }));
    },
    setup: ['Stand tall, hands at shoulder width, palms forward, elbows at your sides.', "Debout, mains à largeur d'épaules, paumes vers l'avant, coudes le long du corps."],
    go: ['Curl the bar up to the chest and squeeze the biceps hard.', 'Montez la barre vers la poitrine et contractez fort les biceps.'],
    back: ['Lower in two or three seconds until the arms are straight.', "Redescendez en deux ou trois secondes jusqu'aux bras tendus."],
    wrong: [swinging, _elbowsForward],
  }),

  new Move('dumbbell-curl', {
    yaw: 40,
    works: ['biceps'],
    helps: ['forearms'],
    act: (k) => {
      const p = _curling(k);
      // The palms turn up on the way.
      p.arms = _curl(k, p, { out: 8, thumb: mix(new V3(0.35, 0, 1), under, part(k.t, 0, 0.5)) });
      return new Shot(p, new Gear().dumbbells(p, { size: 0.9 }));
    },
    setup: ['Arms long at your sides, palms facing the body.', 'Bras longs le long du corps, paumes vers les cuisses.'],
    go: ['Curl and turn the palms up as you rise, little finger towards you.', 'Montez en tournant les paumes vers le haut, petit doigt vers vous.'],
    back: ['Lower slowly and turn the palms back in.', 'Redescendez lentement en ramenant les paumes vers le corps.'],
    wrong: [swinging, _elbowsForward],
  }),

  new Move('hammer-curl', {
    yaw: 46,
    works: ['biceps', 'forearms'],
    act: (k) => {
      const p = _curling(k);
      p.arms = _curl(k, p, { out: 7, to: 132, thumb: swing(k.at(98, 222)) });
      return new Shot(p, new Gear().dumbbells(p, { size: 0.9 }));
    },
    setup: ['Palms facing each other, thumbs on top, as if holding two hammers.', 'Paumes face à face, pouces vers le haut, comme si vous teniez deux marteaux.'],
    go: ['Lift without turning the wrists, up to the front of the shoulders.', "Montez sans tourner les poignets, jusqu'à l'avant des épaules."],
    back: ['Lower under control to straight arms.', 'Redescendez en contrôlant, bras tendus.'],
    wrong: [swinging, _elbowsForward],
  }),

  new Move('incline-curl', {
    yaw: 62,
    works: ['biceps'],
    act: (k) => {
      const p = lying(k, { y: 0.5, incline: 46, feet: 0.2, footZ: 0.44 });
      p.arms = _curl(k, p, { upper: -8, from: -2, to: 128, out: 6 });
      return new Shot(
        p,
        new Gear()
          .pad(new V3(0, 0.395, -0.1), new V3(0, 0.395, 0.24), V3.up)
          .backrest(p, { to: 0.66, width: 0.27 })
          .rod(p.pelvis.of(new V3(0, 0.5, -0.18)), new V3(0, 0.03, p.pelvis.of(new V3(0, 0.5, -0.18)).z - 0.05), 0.026, Paints.frame)
          .rod(new V3(0, 0.05, -0.66), new V3(0, 0.05, 0.22), 0.026, Paints.frame)
          .rod(new V3(0, 0.05, 0.16), new V3(0, 0.33, 0.16), 0.026, Paints.frame)
          .box(new V3(0, 0.025, 0.18), 0.5, 0.05, 0.07, Paints.frame)
          .dumbbells(p, { size: 0.9 }),
      );
    },
    setup: ['Bench around 50 degrees, back flat, arms hanging straight down behind you.', 'Banc à environ 50 degrés, dos plaqué, bras pendants derrière vous.'],
    go: ['Curl up without letting the elbows come forward.', 'Montez sans laisser les coudes avancer.'],
    back: ['Go all the way down: the stretch is what makes this one work.', "Descendez jusqu'en bas : c'est l'étirement qui fait tout l'intérêt."],
    wrong: [_elbowsForward, halfPull],
  }),

  new Move('preacher-curl', {
    yaw: 64,
    works: ['biceps'],
    helps: ['forearms'],
    act: (k) => {
      const p = seated(k, { y: 0.53, lean: 12 - k.by('swing', 24 * k.t), shrug: 0.01, reach: 0.02, feet: 0.24, footZ: 0.3 });
      const lift = k.by('elbows', 1) * k.t;
      p.arms = folded(p, swing(48 + 34 * lift, -4), swing(k.at(56, 168), -2), { thumb: under });
      const u = new V3(0, -0.669, 0.743),
        n = new V3(0, 0.743, 0.669);
      const still = seated(new Take(0), { y: 0.53, lean: 12, shrug: 0.01, reach: 0.02 }).shoulder(1);
      const from = new V3(0, still.y, still.z).add(u.mul(0.06)).sub(n.mul(0.055)),
        to = from.add(u.mul(0.34));
      const mid = p.grip(1).add(p.grip(-1)).mul(0.5);
      const elbow = new V3(0, still.y, still.z).add(swing(48).mul(upperArmLength));
      const g = new Gear()
        .stool(p.hip)
        .pad(from, to, n, { width: 0.52 })
        .rod(new V3(0, to.y + 0.05, to.z - 0.06), new V3(0, 0.03, to.z - 0.06), 0.026, Paints.frame)
        .box(new V3(0, 0.025, to.z - 0.06), 0.5, 0.05, 0.4, Paints.frame)
        .rod(mid.sub(new V3(0.27, 0, 0)), mid.add(new V3(0.27, 0, 0)), 0.016, Paints.steel);
      for (const s of [1, -1]) {
        g.rod(mid.add(new V3(s * 0.33, 0, 0)), elbow.add(new V3(s * 0.33, 0, 0)), 0.016, Paints.dark);
        g.disc(elbow.add(new V3(s * 0.33, 0, 0)), V3.left, 0.05, 0.03, Paints.frame);
        g.rod(mid.add(new V3(s * 0.26, 0, 0)), mid.add(new V3(s * 0.33, 0, 0)), 0.016, Paints.steel);
      }
      return new Shot(p, g);
    },
    setup: ['Armpits against the top of the pad, upper arms flat on it.', 'Aisselles contre le haut du pupitre, bras posés à plat dessus.'],
    go: ['Curl until the forearms are almost vertical.', "Montez jusqu'à avoir les avant-bras presque verticaux."],
    back: ['Lower until the arms are nearly straight, never dropping at the end.', 'Redescendez presque bras tendus, sans jamais lâcher à la fin.'],
    wrong: [
      new Mistake(
        'elbows',
        'elbows',
        ['Elbows lifting off the pad', 'Coudes qui décollent du pupitre'],
        ['Press the back of the arms into the pad for the whole set.', "Appuyez l'arrière des bras sur le pupitre pendant toute la série."],
      ),
      rushed,
    ],
  }),

  new Move('cable-curl', {
    yaw: 60,
    works: ['biceps'],
    helps: ['forearms'],
    act: (k) => {
      const p = _curling(k);
      p.arms = _curl(k, p, { out: 2, upper: 12, from: 24 });
      const mid = p.grip(1).add(p.grip(-1)).mul(0.5);
      return new Shot(
        p,
        new Gear()
          .rod(mid.sub(new V3(0.27, 0, 0)), mid.add(new V3(0.27, 0, 0)), 0.015, Paints.steel)
          .cable(mid, new V3(0, 0.16, 0.6))
          .disc(new V3(0, 0.16, 0.6), V3.left, 0.045, 0.03, Paints.dark)
          .box(new V3(0, 1, 0.7), 0.09, 2, 0.09, Paints.frame)
          .box(new V3(0, 0.025, 0.72), 0.5, 0.05, 0.36, Paints.frame)
          .stack(new V3(0, 0, 0.9), k.t * 0.36),
      );
    },
    setup: ['One step from the low pulley, elbows at your sides, chest up.', 'À un pas de la poulie basse, coudes le long du corps, poitrine sortie.'],
    go: ['Curl the bar towards the shoulders and hold a second.', 'Montez la barre vers les épaules et tenez une seconde.'],
    back: ['Let the cable straighten the arms slowly: it pulls all the way.', "Laissez le câble tendre les bras lentement : il tire jusqu'au bout."],
    wrong: [_elbowsForward, swinging],
  }),

  new Move('triceps-pushdown', {
    yaw: 94,
    works: ['triceps'],
    act: (k) => {
      const p = tap(standing(k, { hip: 0.944, z: -0.02, lean: 9 + k.by('swing', 24 * k.t), neck: -4 }), (it) => {
        it.legs = foot(0.12, 0);
      });
      const cheat = k.by('elbows', 1);
      p.arms = folded(p, swing(6 + 52 * cheat * (1 - k.t), 5), swing(k.at(112, 10), k.at(-6, 4)), { thumb: swing(k.at(200, 96), k.at(0, 10)) });
      const link = new V3(0, (p.grip(1).y + p.grip(-1).y) / 2 + k.at(0.1, 0.18), p.grip(1).z + k.at(0.02, 0.05));
      const g = new Gear()
        .cable(link, new V3(0, 2.02, 0.44))
        .column(new V3(0, 2.02, 0.44), { back: 0.12 })
        .stack(new V3(0, 0, 0.74), k.t * 0.32);
      for (const s of [1, -1]) {
        g.rod(p.grip(s).sub(p.handle(s).mul(s * 0.06)), p.grip(s).add(p.handle(s).mul(s * 0.055)), 0.016, Paints.dark).rod(p.grip(s), link, 0.012, Paints.pad);
      }
      return new Shot(p, g);
    },
    setup: ['Close to the pulley, elbows pinned at your sides, forearms up.', 'Près de la poulie, coudes collés au corps, avant-bras relevés.'],
    go: ['Push down until the arms are straight and spread the rope at the bottom.', "Poussez vers le bas jusqu'à tendre les bras, en écartant la corde en bas."],
    back: ['Let the forearms rise to just above the elbow line.', 'Laissez remonter les avant-bras juste au-dessus des coudes.'],
    wrong: [
      _elbowsMoving,
      new Mistake(
        'swing',
        'shoulders',
        ['Pushing with the body weight', 'Pousser avec le poids du corps'],
        ['Stand up straight. If you must lean on it, it is too heavy.', "Redressez-vous. S'il faut s'appuyer dessus, c'est trop lourd."],
      ),
    ],
  }),

  new Move('overhead-triceps-extension', {
    yaw: 122,
    works: ['triceps'],
    act: (k) => {
      const p = tap(standing(k, { hip: 0.9, z: 0.02, lean: 26, neck: -8 }), (it) => {
        it.leftLeg = foot(0.1, 0.3, { out: 4 });
        it.rightLeg = foot(0.1, -0.26, { out: 12 }).mirrored;
      });
      const cheat = k.by('elbows', 1);
      p.arms = folded(p, swing(142 - 40 * cheat, -2 + 26 * k.by('flare', 1)), swing(k.at(238, 136), k.at(-6, 2)), { thumb: swing(k.at(328, 226)) });
      const link = p
        .grip(1)
        .add(p.grip(-1))
        .mul(0.5)
        .add(new V3(0, 1.55, -0.95).sub(p.grip(1).add(p.grip(-1)).mul(0.5)).unit.mul(0.14));
      const g = new Gear()
        .cable(link, new V3(0, 1.55, -0.95))
        .column(new V3(0, 1.55, -0.95), { back: -0.12 })
        .stack(new V3(0, 0, -1.24), k.t * 0.32);
      for (const s of [1, -1]) {
        g.rod(p.grip(s).sub(p.handle(s).mul(s * 0.06)), p.grip(s).add(p.handle(s).mul(s * 0.055)), 0.016, Paints.dark).rod(p.grip(s), link, 0.012, Paints.pad);
      }
      return new Shot(p, g);
    },
    setup: ['Back to the pulley, one foot forward, elbows beside the head.', 'Dos à la poulie, un pied devant, coudes de chaque côté de la tête.'],
    go: ['Straighten the arms forward and up, without moving the elbows.', "Tendez les bras vers l'avant et le haut, sans bouger les coudes."],
    back: ['Bend slowly until the hands are behind the head and the triceps stretch.', "Pliez lentement jusqu'à amener les mains derrière la tête, triceps étirés."],
    wrong: [
      new Mistake(
        'flare',
        'elbows',
        ['Elbows opening wide', "Coudes qui s'ouvrent"],
        ['Point both elbows forward and keep them close to the ears.', "Pointez les coudes vers l'avant et gardez-les près des oreilles."],
      ),
      archedBack,
    ],
  }),

  new Move('skull-crusher', {
    plates: [10],
    yaw: 74,
    pitch: 18,
    lowerFirst: true,
    bar: true,
    works: ['triceps'],
    act: (k) => {
      const p = lying(k);
      const cheat = k.by('elbows', 1);
      p.arms = folded(p, swing(198 - 52 * cheat * k.t, 2 + 30 * k.by('flare', 1)), swing(k.at(196, 304), 0), { thumb: over });
      return new Shot(p, new Gear().bench(0.445, -0.86, 0.2).bar(p, k, { length: 1.4, inside: 0.4 }));
    },
    setup: ['Lying on the bench, bar above the forehead, upper arms leaning slightly back.', "Allongé sur le banc, barre au-dessus du front, bras légèrement inclinés vers l'arrière."],
    go: ['Bend only the elbows and lower the bar just behind the top of the head.', 'Pliez seulement les coudes et descendez la barre juste derrière le haut du crâne.'],
    back: ['Straighten the arms without moving the elbows.', 'Tendez les bras sans bouger les coudes.'],
    wrong: [
      _elbowsMoving,
      new Mistake(
        'flare',
        'elbows',
        ['Elbows opening wide', "Coudes qui s'ouvrent"],
        ['Keep them at shoulder width, pointing at the ceiling.', "Gardez-les à largeur d'épaules, pointés vers le plafond."],
      ),
    ],
  }),

  new Move('close-grip-bench-press', {
    yaw: 52,
    pitch: 16,
    lowerFirst: true,
    bar: true,
    works: ['triceps', 'chest'],
    helps: ['frontDelt'],
    act: (k) => benchPress(k, { width: 0.215, touch: 0.25, elbow: new V3(0.12, -1, 0.7) }),
    setup: ['Hands at shoulder width, no closer, to spare the wrists. Shoulder blades pinched.', "Mains à largeur d'épaules, pas plus serré, pour ménager les poignets. Omoplates serrées."],
    go: ['Lower to the bottom of the chest, elbows brushing the ribs.', 'Descendez vers le bas de la poitrine, coudes qui frôlent les côtes.'],
    back: ['Push up and finish with straight arms.', 'Poussez et finissez bras tendus.'],
    wrong: [flaring, halfPull],
  }),

  new Move('triceps-dip-machine', {
    yaw: 56,
    works: ['triceps'],
    helps: ['chest', 'frontDelt'],
    act: (k) => {
      const p = seated(k, { y: 0.56, lean: 6 + k.by('swing', 26 * k.t), shrug: k.at(0.02, -0.02) + k.by('shrug', 0.03), feet: 0.2, footZ: 0.42 });
      p.arms = new Arm(k.move(new V3(0.285, 0.69, 0.11), new V3(0.265, 0.395, 0.1)), { elbow: new V3(0.25, 0, -1), thumb: ahead });
      const g = new Gear()
        .stool(p.hip, { back: 0.16 })
        .backrest(seated(new Take(0), { y: 0.56 }), { from: 0.05, to: 0.5 })
        .box(new V3(0, 0.62, -0.44), 0.09, 1.24, 0.09, Paints.frame)
        .rod(new V3(0, 0.8, -0.16), new V3(0, 0.8, -0.44), 0.024, Paints.frame)
        .rod(new V3(-0.36, 0.62, -0.46), new V3(0.36, 0.62, -0.46), 0.022, Paints.frame)
        .stack(new V3(0, 0, -0.64), k.t * 0.34);
      for (const s of [1, -1]) {
        const h = p.grip(Math.trunc(s));
        g.grab(p, Math.trunc(s))
          .rod(h.add(new V3(0, 0, 0.06)), new V3(s * 0.36, h.y, h.z + 0.04), 0.016, Paints.dark)
          .rod(new V3(s * 0.36, h.y, h.z + 0.04), new V3(s * 0.36, 0.62, -0.46), 0.018, Paints.dark);
      }
      return new Shot(p, g);
    },
    setup: ['Back on the pad, handles beside the ribs, shoulders low.', 'Dos au dossier, poignées près des côtes, épaules basses.'],
    go: ['Push the handles down until the arms are straight.', "Poussez les poignées vers le bas jusqu'à tendre les bras."],
    back: ['Let them rise until the elbows reach a right angle.', "Laissez remonter jusqu'à l'angle droit des coudes."],
    wrong: [
      shrugging,
      new Mistake(
        'swing',
        'shoulders',
        ['Folding over the handles', "S'écraser sur les poignées"],
        ['Keep the back on the pad. Only the elbows open and close.', "Gardez le dos au dossier. Seuls les coudes s'ouvrent et se ferment."],
      ),
    ],
  }),

  new Move('wrist-curl', {
    yaw: 52,
    pitch: 16,
    path: false,
    zoom: 1.5,
    focus: new V3(0, 0.66, 0.3),
    works: ['forearms'],
    act: (k) => {
      const p = seated(k, { y: 0.53, lean: 34, neck: 8, feet: 0.15, footZ: 0.44 });
      const bend = rad(k.at(-42, 52)) * (k.flaw === 'half' ? 0.5 : 1);
      const lift = k.by('elbows', 0.14 * k.t);
      const wrist = new V3(0.15, 0.655 + lift, 0.475);
      const hand = new V3(0, sin(bend), cos(bend));
      p.arms = new Arm(wrist.add(hand.mul(gripLength)), { elbow: new V3(0.25, -1, -0.7), thumb: under, hand });
      return new Shot(p, new Gear().stool(p.hip).dumbbells(p, { size: 0.85 }));
    },
    setup: ['Sitting, forearms resting on the thighs, palms up, wrists past the knees.', 'Assis, avant-bras posés sur les cuisses, paumes vers le haut, poignets au-delà des genoux.'],
    go: ['Curl the wrists up as high as they go.', 'Enroulez les poignets vers le haut, le plus haut possible.'],
    back: ['Lower slowly and let the weight roll towards the fingers.', 'Redescendez lentement en laissant le poids rouler vers les doigts.'],
    wrong: [
      new Mistake(
        'elbows',
        'elbows',
        ['Forearms lifting off the thighs', 'Avant-bras qui décollent'],
        ['Press the forearms down. Only the hands move.', 'Appuyez les avant-bras. Seules les mains bougent.'],
      ),
      rushed,
    ],
  }),
];
