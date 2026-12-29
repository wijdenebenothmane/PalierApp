import { folding } from './faults';
import { Mistake, Move, Shot, Take } from './move';
import { Arm, Leg, Pose, ankleHeight, shinLength, thighLength } from './pose';
import { Gear, Paints } from './props';
import { ahead, foot, hang, kneesCaving, onToes, over, roundedBack, seated, swing, through } from './rig';
import { smith } from './stations';
import { M3, V3, clamp, cos, lerp, part, pi, rad, sin, tap } from './space';

const _squat = (
  k: Take,
  {
    depth = 0.495,
    back = -0.215,
    lean = 41,
    feet = 0.17,
    out = 20,
    footZ = 0,
    startLean = 3,
  }: { depth?: number; back?: number; lean?: number; feet?: number; out?: number; footZ?: number; startLean?: number } = {},
) => {
  const heels = k.by('heels', 1) * part(k.t, 0.25, 1),
    drop = part(k.t, 0, 1) * 0.4 + k.t * 0.6;
  const p = new Pose({
    hip: new V3(0, lerp(0.945, depth + 0.02 * heels, k.t), lerp(0, back + 0.13 * heels, drop)),
    lean: lerp(startLean, lean + 6 * heels, drop) + k.by('swing', 30 * k.t),
    round: k.by('roundBack', 40 * k.t),
    neck: lerp(0, -lean * 0.42, drop),
  });
  if (heels > 0) {
    p.legs = onToes(feet, footZ + 0.115, 26 * heels, { kneeOut: 0.35 });
  } else {
    p.legs = foot(feet, footZ, { out, kneeOut: 0.46, k });
  }
  return p;
};

const _shin = (knee: V3, angle: number, { x = 0 }: { x?: number } = {}) => knee.add(swing(angle).mul(shinLength)).add(new V3(x, 0, 0));

const _hold = (p: Pose, grip: V3, { elbow = new V3(0.3, 0.2, -1), thumb = ahead }: { elbow?: V3; thumb?: V3 } = {}) => (p.arms = new Arm(grip, { elbow, thumb }));

const _knees = (k: Take, { opening }: { opening: boolean }) => {
  const p = seated(k, { y: 0.53, lean: -16 + k.by('swing', 34 * k.t), legs: false });
  const a = rad(opening ? k.at(4, 40) : k.at(42, 4)),
    rest = rad(opening ? 4 : 42);
  const at = (a: number) => {
    const knee = p.hipJoint(1).add(new V3(sin(a), 0.02, cos(a)).mul(thighLength));
    return through(p.hipJoint(1), knee, new V3(knee.x + 0.02, 0.17, knee.z + 0.1), { toes: new V3(sin(a) * 0.7, 0.05, 1) });
  };
  p.legs = at(a);
  _hold(p, new V3(0.245, 0.47, 0.03));
  const still = seated(new Take(0), { y: 0.53, lean: -16 });
  const g = new Gear()
    .stool(p.hip, { back: 0.14, front: 0.2 })
    .backrest(still, { from: 0.03, to: 0.58 })
    .rod(new V3(0, 0.38, -0.12), new V3(0, 0.38, -0.4), 0.024, Paints.frame)
    .box(new V3(0, 0.74, -0.4), 0.09, 1.48, 0.09, Paints.frame)
    .rod(new V3(0, 0.36, 0.05), new V3(0, 0.36, 0.3), 0.03, Paints.frame)
    .stack(new V3(0, 0, -0.58), k.t * 0.3);
  for (const s of [1, -1]) {
    const leg = p.legFrames[s > 0 ? 0 : 1],
      side = opening ? 1 : -1;
    const out = leg.thigh.r.x.mul(s * side);
    const c = leg.knee.add(p.hipJoint(Math.trunc(s)).sub(leg.knee).mul(0.16)).add(out.mul(0.105));
    g.box(c, 0.05, 0.2, 0.17, Paints.pad, { r: new M3(out, V3.up, out.cross(V3.up)), round: 0.02 })
      .rod(c.add(new V3(0, -0.06, 0)), new V3(s * 0.05, 0.34, 0.06), 0.018, Paints.dark)
      .box(leg.foot.of(new V3(0, -0.1, 0.06)), 0.11, 0.03, 0.26, Paints.dark, { r: leg.foot.r })
      .rod(leg.foot.of(new V3(0, -0.11, 0)), new V3(s * 0.05, 0.34, 0.06), 0.014, Paints.dark)
      .rod(p.grip(Math.trunc(s)).sub(new V3(0, 0, 0.07)), p.grip(Math.trunc(s)).add(new V3(0, 0, 0.07)), 0.016, Paints.dark);
  }
  g.outline.push(new V3(sin(rest) * 0.4, 0.5, 0.4));
  return new Shot(p, g);
};

const _heelsUp = new Mistake(
  'heels',
  'feet',
  ['Heels lifting', 'Talons qui décollent'],
  ['Keep the whole foot on the floor. Weight over the middle of the foot.', 'Gardez tout le pied au sol, le poids au milieu du pied.'],
);

const _shallow = new Mistake(
  'half',
  'knees',
  ['Stopping high', "S'arrêter trop haut"],
  ['Go down until the thighs are at least level with the floor. Lighten if needed.', "Descendez jusqu'à avoir les cuisses au moins parallèles au sol. Allégez s'il le faut."],
);

const _hipsLifting = new Mistake(
  'sag',
  'hips',
  ['Hips leaving the pad', 'Bassin qui décolle'],
  ['Press the hips into the pad and take some weight off.', 'Plaquez le bassin contre le coussin et allégez un peu.'],
);

const _legRush = new Mistake('rush', 'feet', ['Letting the weight drop', 'Laisser retomber la charge'], ['Count two full seconds on the way back.', 'Comptez deux vraies secondes au retour.']);

const _legHalf = new Mistake('half', 'feet', ['Stopping halfway', "S'arrêter à mi-chemin"], ['Lighten the load until you can finish every rep.', "Allégez jusqu'à pouvoir finir chaque répétition."]);

export const hipThrust = (k: Take, { rails = false }: { rails?: boolean } = {}) => {
  const arch = k.by('arch', 1) * k.t;
  const lean = k.at(-50, -91) - 6 * arch;
  const up = M3.pitch(rad(lean)).y;
  const hip = new V3(0, 0.525, -0.44).sub(up.mul(0.4)).add(new V3(0, 0.05 * arch, 0));
  const p = tap(new Pose({ hip, lean: lean + 16 * arch, round: k.at(6, 0) - 44 * arch, neck: k.at(18, 30) - 60 * arch }), (it) => {
    it.legs = foot(0.15, k.flaw === 'drift' ? 0.62 : 0.43, { out: 16, kneeOut: 0.35, k });
  });
  const bar = hip.add(p.pelvis.r.of(new V3(0, 0.025, 0.155)));
  p.arms = new Arm(new V3(0.34, bar.y, bar.z), { elbow: new V3(1, -0.5, -0.1), thumb: over });
  const g = new Gear()
    .pad(new V3(-0.5, 0.425, -0.62), new V3(0.5, 0.425, -0.62), V3.up, { width: 0.28 })
    .rod(new V3(-0.36, 0.355, -0.62), new V3(-0.36, 0.03, -0.62), 0.025, Paints.frame)
    .rod(new V3(0.36, 0.355, -0.62), new V3(0.36, 0.03, -0.62), 0.025, Paints.frame)
    .rod(bar.sub(new V3(0.17, 0, 0)), bar.add(new V3(0.17, 0, 0)), 0.045, Paints.pad, { around: 14 })
    .bar(p, k);
  if (rails) smith(g, new V3(0, bar.y, -0.06), { post: 0.4 });
  return new Shot(p, g);
};

export const legPress = (k: Take, { feet = 0.15, knees = 0.42, calves = false }: { feet?: number; knees?: number; calves?: boolean } = {}) => {
  const tuck = k.by('roundBack', 1) * k.t;
  const u = new V3(0, 0.707, 0.707);
  const p = new Pose({ hip: new V3(0, 0.4 + 0.09 * tuck, -0.3 + 0.05 * tuck), lean: -46 - 22 * tuck, round: 34 * tuck, neck: 24 });
  const base = new V3(0, 0.4, -0.3);
  const tip = M3.pitch(rad(calves ? k.at(-16, 32) : 0));
  const ankle = base.add(u.mul(calves ? 0.838 - k.by('lock', 0.12 * (1 - k.t)) : k.at(0.838, 0.44 - 0.05 * tuck))).add(new V3(0, 0.707, -0.707).mul(calves ? 0.03 : k.at(0.03, 0.08)));
  p.legs = new Leg(ankle.add(new V3(feet, 0, 0)), { knee: new V3(knees + k.by('kneesIn', -1.45), 0.75, -0.65), toes: tip.of(new V3(0.22, 0.707, -0.707)), sole: tip.of(u) });
  _hold(p, new V3(0.26, 0.4, -0.2), { elbow: new V3(0.5, -0.2, -1) });
  const n = new V3(0, 0.707, -0.707);
  // On the balls of the feet, the ankles push the plate and only its bottom edge is used.
  const ball = ankle.add(tip.of(u.mul(0.1).add(n.mul(0.115))));
  const plate = calves ? ankle.add(u.mul(ball.sub(ankle).dot(u))).add(n.mul(0.29)) : ankle.add(u.mul(0.1));
  const g = new Gear()
    .pad(new V3(0, 0.29, -0.42), new V3(0, 0.33, -0.06), V3.up, { width: 0.36 })
    .backrest(new Pose({ hip: base, lean: -46 }), { from: 0.02, to: 0.7, width: 0.34 })
    .box(plate.add(n.mul(0.04)), 0.66, 0.05, 0.5, Paints.dark, { r: new M3(V3.left, u, n.mul(-1)) })
    .rod(new V3(0, 0.28, -0.2), new V3(0, 0.03, -0.2), 0.03, Paints.frame)
    .rod(new V3(0, 0.7, -0.72), new V3(0, 0.03, -0.72), 0.026, Paints.frame);
  for (const s of [1, -1]) {
    tap(g, (it) => {
      it.rod(new V3(s * 0.36, 0.05, -0.1), new V3(0, 0.05, -0.1).add(u.mul(1.52)).add(new V3(s * 0.36, 0, 0)), 0.022, Paints.steel);
      it.rod(new V3(0, 0.05, -0.1).add(u.mul(1.5)).add(new V3(s * 0.36, 0, 0)), new V3(s * 0.36, 0.03, 0.98), 0.024, Paints.frame);
      it.rod(new V3(s * 0.36, 0.04, -0.74), new V3(s * 0.36, 0.04, 1), 0.024, Paints.frame);
      it.rod(
        plate.add(new V3(s * 0.3, 0, 0)).add(u.mul(0.02)),
        plate
          .add(new V3(s * 0.3, 0, 0))
          .add(u.mul(0.24))
          .sub(n.mul(0.12)),
        0.022,
        Paints.dark,
      );
      it.rod(
        plate
          .add(new V3(s * 0.28, 0, 0))
          .add(u.mul(0.24))
          .sub(n.mul(0.12)),
        plate
          .add(new V3(s * 0.52, 0, 0))
          .add(u.mul(0.24))
          .sub(n.mul(0.12)),
        0.024,
        Paints.steel,
      );
      it.disc(
        plate
          .add(new V3(s * 0.4, 0, 0))
          .add(u.mul(0.24))
          .sub(n.mul(0.12)),
        V3.left,
        0.165,
        0.046,
        Paints.plate(20),
      );
      it.disc(
        plate
          .add(new V3(s * 0.45, 0, 0))
          .add(u.mul(0.24))
          .sub(n.mul(0.12)),
        V3.left,
        0.165,
        0.046,
        Paints.plate(20),
      );
      it.outline.push(plate.add(new V3(s * 0.45, 0, 0)).add(u.mul(0.36)));
      it.rod(new V3(s * 0.26, 0.4, -0.28), new V3(s * 0.26, 0.4, -0.12), 0.016, Paints.dark);
    });
  }
  return new Shot(p, g);
};

/** On the sled of a hack squat, the feet at `feet`. With `calves`, only the ankles move, on the edge of the plate. */
export const hackSquat = (k: Take, { feet = 0.16, knees = 0.34, calves = false }: { feet?: number; knees?: number; calves?: boolean } = {}) => {
  const lean = -32;
  const slide = M3.pitch(rad(lean)).y;
  // the sled runs along the back
  const tip = M3.pitch(rad(k.at(-30, 22)));
  const ankle = new V3(0, 0.205, 0.47).add(tip.of(new V3(0, ankleHeight, -0.115)));
  const hip = calves ? ankle.add(slide.mul(0.855 - k.by('lock', 0.1 * (1 - k.t)))) : new V3(0, 1.03, -0.12).sub(slide.mul(k.at(0.05, 0.47)));
  const heels = k.by('heels', k.t);
  const p = new Pose({ hip: hip.add(new V3(0, 0, k.by('sag', 0.1 * k.t))), lean, round: k.by('sag', 34 * k.t), neck: 12 });
  const r = M3.pitch(rad(-14 + 24 * heels));
  p.legs = new Leg(new V3(feet, 0.3 + 0.035 * heels, 0.425), { knee: new V3(knees + k.by('kneesIn', -1.5), 0.6, 1), toes: r.of(new V3(0.25, 0, 1)), sole: r.of(new V3(0, -1, 0)) });
  if (calves) p.legs = new Leg(new V3(feet, ankle.y, ankle.z), { knee: new V3(0.05, 0.6, 1), toes: tip.of(new V3(0.1, 0, 1)), sole: tip.of(new V3(0, -1, 0)) });
  p.arms = new Arm(p.fromShoulders(0.215, 0.045, 0.175), { elbow: p.chest.r.of(new V3(0.4, -1, 0.25)), thumb: p.chest.r.of(new V3(0, 1, 0)) });
  const back = new Pose({ hip, lean });
  const g = new Gear()
    .backrest(back, { from: -0.08, to: 0.62, width: 0.34 })
    .box(new V3(0, calves ? 0.15 : 0.175, calves ? 0.63 : 0.5), 0.6, 0.04, 0.5, Paints.dark, { r: M3.pitch(rad(-14)) })
    .box(new V3(0, 0.08, 0.46), 0.5, 0.16, 0.06, Paints.frame);
  for (const s of [1, -1]) {
    const low = new V3(0, 1.03, -0.12).sub(slide.mul(0.8)).add(M3.pitch(rad(lean)).z.mul(-0.24));
    g.box(back.fromShoulders(s * 0.155, 0.075, 0.02), 0.11, 0.06, 0.2, Paints.pad, { r: back.chest.r, round: 0.02 })
      .rod(back.fromShoulders(s * 0.21, 0.09, 0), back.fromShoulders(s * 0.21, 0, 0.22), 0.016, Paints.dark)
      .rod(low.add(new V3(s * 0.22, 0, 0)), low.add(new V3(s * 0.22, 0, 0)).add(slide.mul(1.62)), 0.022, Paints.steel)
      .rod(low.add(new V3(s * 0.22, 0, 0)).add(slide.mul(1.5)), new V3(s * 0.22, 0.03, low.add(slide.mul(1.5)).z), 0.024, Paints.frame)
      .disc(back.pelvis.of(new V3(s * 0.33, 0.12, -0.24)), V3.left, 0.2, 0.05, Paints.plate(20))
      .rod(back.pelvis.of(new V3(s * 0.2, 0.12, -0.24)), back.pelvis.of(new V3(s * 0.42, 0.12, -0.24)), 0.022, Paints.steel);
  }
  return new Shot(p, g);
};

export const legMoves = [
  new Move('squat', {
    yaw: 48,
    lowerFirst: true,
    bar: true,
    path: false,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors', 'lowerBack'],
    act: (k) => {
      const p = _squat(k);
      const bar = p.chest.of(new V3(0, 0.235, -0.135));
      p.arms = new Arm(new V3(0.37, bar.y, bar.z), { elbow: p.chest.r.of(new V3(0.15, -1, -0.45)), thumb: over });
      return new Shot(p, new Gear().bar(p, k));
    },
    setup: [
      'Bar on the upper back, feet a little wider than the hips, toes slightly out, belly braced.',
      'Barre sur le haut du dos, pieds un peu plus larges que les hanches, pointes légèrement ouvertes, ventre gainé.',
    ],
    go: ['Sit down between your heels, knees following the toes, chest up.', "Asseyez-vous entre les talons, genoux dans l'axe des orteils, poitrine sortie."],
    back: ['Push the floor away and stand up, hips and shoulders rising together.', 'Poussez le sol et relevez-vous, hanches et épaules ensemble.'],
    wrong: [kneesCaving, roundedBack, _heelsUp],
  }),

  new Move('front-squat', {
    yaw: 46,
    lowerFirst: true,
    bar: true,
    path: false,
    works: ['quads'],
    helps: ['glutes', 'abs', 'midBack'],
    act: (k) => {
      const p = _squat(k, { back: -0.155, lean: 23, depth: 0.485 });
      const bar = p.chest.of(new V3(0, 0.235, 0.12));
      p.arms = new Arm(new V3(0.255, bar.y + 0.012, bar.z), { elbow: p.chest.r.of(new V3(0.05, -0.25 - k.by('elbows', 1.6), 1)), thumb: over });
      return new Shot(p, new Gear().bar(p, k));
    },
    setup: ['Bar resting on the front of the shoulders, elbows high and pointing forward.', "Barre posée sur l'avant des épaules, coudes hauts, pointés vers l'avant."],
    go: ['Go straight down with the torso upright, knees travelling forward.', 'Descendez à la verticale, buste droit, genoux qui avancent.'],
    back: ['Drive up with the elbows leading, as if pushing them at the ceiling.', 'Remontez coudes en tête, comme pour les pousser vers le plafond.'],
    wrong: [
      new Mistake(
        'elbows',
        'elbows',
        ['Elbows dropping', 'Coudes qui tombent'],
        ['When elbows drop, the bar rolls forward. Think elbows up on every rep.', "Coudes bas, la barre roule vers l'avant. Pensez coudes hauts à chaque répétition."],
      ),
      kneesCaving,
    ],
  }),

  new Move('hack-squat', {
    yaw: 58,
    lowerFirst: true,
    path: false,
    works: ['quads'],
    helps: ['glutes'],
    act: (k) => hackSquat(k),
    setup: ['Back and hips flat on the pad, feet in the middle of the plate, shoulder width.', "Dos et bassin plaqués, pieds au milieu du plateau, à largeur d'épaules."],
    go: [
      'Lower under control until the knees reach a right angle, or deeper if the hips stay on the pad.',
      "Descendez en contrôlant jusqu'à l'angle droit des genoux, ou plus bas si le bassin reste plaqué.",
    ],
    back: ['Push through the whole foot, without snapping the knees straight.', 'Poussez avec tout le pied, sans claquer les genoux en haut.'],
    wrong: [kneesCaving, _heelsUp],
  }),

  new Move('smith-squat', {
    yaw: 50,
    lowerFirst: true,
    bar: true,
    path: false,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: (k) => {
      const p = _squat(k, { back: -0.11, lean: 20, footZ: 0.17, startLean: 0, depth: 0.5 });
      const bar = p.chest.of(new V3(0, 0.235, -0.135));
      p.arms = new Arm(new V3(0.37, bar.y, bar.z), { elbow: p.chest.r.of(new V3(0.15, -1, -0.45)), thumb: over });
      const g = new Gear().bar(p, k);
      smith(g, bar);
      return new Shot(p, g);
    },
    setup: ['Bar on the upper back, feet one shoe ahead of the bar.', 'Barre sur le haut du dos, pieds une semelle devant la barre.'],
    go: ['Sit straight down along the rails, knees over the toes.', "Descendez le long des rails, genoux dans l'axe des orteils."],
    back: ['Push through the whole foot until you stand tall.', "Poussez avec tout le pied jusqu'à être debout."],
    wrong: [kneesCaving, _shallow],
  }),

  new Move('leg-press', {
    yaw: 58,
    lowerFirst: true,
    path: false,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: legPress,
    setup: ['Back and hips deep in the seat, feet in the middle of the plate, hip width.', 'Dos et bassin bien calés, pieds au milieu du plateau, à largeur de hanches.'],
    go: ['Bring the knees towards the chest, slowly, as deep as the hips stay down.', 'Ramenez les genoux vers la poitrine, lentement, tant que le bassin reste collé.'],
    back: ['Push with the whole foot and keep a soft bend at the top.', 'Poussez avec tout le pied et gardez les genoux souples en haut.'],
    wrong: [
      new Mistake(
        'roundBack',
        'hips',
        ['Hips rolling off the seat', 'Bassin qui se décolle'],
        ['Stop just before the lower back rounds. That is your depth.', "Arrêtez juste avant que le bas du dos s'arrondisse. C'est votre amplitude."],
      ),
      kneesCaving,
    ],
  }),

  new Move('leg-extension', {
    yaw: 58,
    path: false,
    works: ['quads'],
    act: (k) => {
      const sag = k.by('sag', 1) * k.t;
      const p = new Pose({ hip: new V3(0, 0.6 + 0.07 * sag, 0), lean: -14 - 14 * sag });
      const still = new Pose({ hip: new V3(0, 0.6, 0), lean: -14 });
      const knee = new V3(0.1, 0.605, 0.435);
      p.legs = through(p.hipJoint(1), knee, _shin(knee, k.at(-14, 82)), { follow: k.at(92, 84) });
      _hold(p, new V3(0.255, 0.53, 0.02));
      const ankle = _shin(new V3(0, 0.605, 0.435), k.at(-14, 82));
      const fwd = swing(k.at(-14, 82) + 90);
      const roll = ankle.sub(swing(k.at(-14, 82)).mul(0.045)).add(fwd.mul(0.095));
      const g = new Gear()
        .pad(new V3(0, 0.5, -0.16), new V3(0, 0.5, 0.37), V3.up, { width: 0.38 })
        .backrest(still, { from: 0.03, to: 0.58 })
        .rod(new V3(0, 0.43, -0.1), new V3(0, 0.03, -0.1), 0.03, Paints.frame)
        .rod(new V3(0, 0.43, 0.24), new V3(0, 0.03, 0.24), 0.03, Paints.frame)
        .rod(new V3(0, 0.04, -0.52), new V3(0, 0.04, 0.34), 0.026, Paints.frame)
        .roller(roll, { half: 0.17, radius: 0.048 })
        .rod(new V3(0.2, 0.605, 0.435), new V3(0.2, roll.y, roll.z), 0.018, Paints.dark)
        .rod(new V3(0.16, roll.y, roll.z), new V3(0.2, roll.y, roll.z), 0.014, Paints.steel)
        .disc(new V3(0.2, 0.605, 0.435), V3.left, 0.06, 0.03, Paints.frame)
        .stack(new V3(0, 0, -0.56), k.t * 0.34);
      for (const s of [1, -1]) {
        g.rod(new V3(s * 0.255, 0.53, -0.06), new V3(s * 0.255, 0.53, 0.1), 0.016, Paints.dark);
      }
      return new Shot(p, g);
    },
    setup: ['Knees in line with the pivot of the machine, roller just above the shoes.', "Genoux alignés avec l'axe de la machine, boudin juste au-dessus des chaussures."],
    go: ['Straighten the legs and squeeze the thighs for one second.', 'Tendez les jambes et contractez les cuisses une seconde.'],
    back: ['Lower in two or three seconds, without letting the plates touch.', 'Redescendez en deux ou trois secondes, sans laisser les plaques se toucher.'],
    wrong: [_hipsLifting, _legRush],
  }),

  new Move('bulgarian-split-squat', {
    yaw: 62,
    lowerFirst: true,
    path: false,
    near: 1,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: (k) => {
      const p = tap(new Pose({ hip: new V3(0, k.at(0.895, 0.545), k.at(-0.02, -0.09)), lean: k.at(8, 20) + k.by('swing', 34 * k.t), neck: k.at(-4, -10) }), (it) => {
        it.legs = foot(0.1, 0.27);
      });
      p.leftLeg = new Leg(new V3(0.1, ankleHeight, 0.24), { knee: new V3(0.12 + k.by('kneesIn', -0.75), 0, 1), toes: new V3(0.06, 0, 1) });
      p.rightLeg = new Leg(new V3(-0.1, 0.5, -0.6), { knee: new V3(-0.05, -0.8, 0.8), toes: new V3(0, -0.35, -1), sole: new V3(0, 1, -0.35) });
      p.arms = new Arm(hang(p, 0.3, p.shoulder(1).z + 0.01), { elbow: new V3(0.3, 0, -1), thumb: ahead });
      return new Shot(
        p,
        new Gear()
          .pad(new V3(-0.45, 0.43, -0.66), new V3(0.45, 0.43, -0.66), V3.up, { width: 0.28 })
          .rod(new V3(-0.32, 0.36, -0.66), new V3(-0.32, 0.03, -0.66), 0.025, Paints.frame)
          .rod(new V3(0.32, 0.36, -0.66), new V3(0.32, 0.03, -0.66), 0.025, Paints.frame)
          .box(new V3(-0.32, 0.02, -0.66), 0.07, 0.04, 0.42, Paints.frame)
          .box(new V3(0.32, 0.02, -0.66), 0.07, 0.04, 0.42, Paints.frame)
          .dumbbells(p),
      );
    },
    setup: ['Back foot laid on the bench, front foot far enough that the shin stays nearly vertical.', 'Pied arrière posé sur le banc, pied avant assez loin pour garder le tibia presque vertical.'],
    go: ['Drop straight down until the back knee is just above the floor.', "Descendez à la verticale jusqu'à ce que le genou arrière frôle le sol."],
    back: ['Push through the front foot. The back leg only keeps the balance.', "Poussez avec le pied avant. La jambe arrière ne fait que l'équilibre."],
    wrong: [
      kneesCaving,
      new Mistake(
        'swing',
        'back',
        ['Folding forward', 'Se plier en avant'],
        ['A slight lean is fine. Keep the chest open and the back long.', 'Une légère inclinaison suffit. Gardez la poitrine ouverte et le dos long.'],
      ),
    ],
  }),

  new Move('lunge', {
    yaw: 64,
    lowerFirst: true,
    path: false,
    near: 1,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: (k) => {
      const step = part(k.t, 0, 0.62),
        drop = part(k.t, 0.3, 1);
      const p = tap(new Pose({ hip: new V3(0, lerp(0.94, 0.535, drop), lerp(-0.18, 0.12, step)), lean: lerp(2, 8, drop) + k.by('swing', 34 * drop), neck: -4 }), (it) => {
        it.legs = foot(0.1, 0);
      });
      p.leftLeg = new Leg(new V3(0.1, ankleHeight + 0.11 * sin(pi * step), lerp(-0.18, 0.46 - k.by('drift', 0.2), step)), {
        knee: new V3(0.1 + k.by('kneesIn', -0.75), 0.1, 1),
        toes: new V3(0.05, 0.4 * sin(pi * step), 1),
      });
      const rear = lerp(0, 62, drop);
      p.rightLeg = onToes(0.1, -0.065, rear, { knee: new V3(0, -0.5, 1) }).mirrored;
      p.arms = new Arm(hang(p, 0.3, p.shoulder(1).z + 0.01), { elbow: new V3(0.3, 0, -1), thumb: ahead });
      return new Shot(p, new Gear().dumbbells(p));
    },
    setup: ['Stand tall, dumbbells at your sides, eyes ahead.', 'Debout bien droit, haltères le long du corps, regard devant.'],
    go: ['Take a long step and lower until both knees are at right angles.', "Faites un grand pas et descendez jusqu'à avoir les deux genoux à angle droit."],
    back: ['Push off the front heel to come back up.', 'Poussez sur le talon avant pour remonter.'],
    wrong: [
      kneesCaving,
      new Mistake(
        'swing',
        'back',
        ['Torso falling forward', 'Buste qui tombe en avant'],
        ['Take a longer step and keep the shoulders over the hips.', 'Faites un pas plus long et gardez les épaules au-dessus des hanches.'],
      ),
    ],
  }),

  new Move('goblet-squat', {
    yaw: 38,
    lowerFirst: true,
    path: false,
    works: ['quads', 'glutes'],
    helps: ['adductors', 'abs'],
    act: (k) => {
      const p = _squat(k, { back: -0.17, lean: 24, depth: 0.465, feet: 0.19, out: 26 });
      const hold = p.chest.of(new V3(0, 0.11, 0.225));
      p.arms = new Arm(hold.add(new V3(0.075, 0, 0)), { elbow: p.chest.r.of(new V3(0.35, -1, 0.1)), thumb: p.chest.r.of(new V3(-0.2, 1, 0)) });
      return new Shot(p, new Gear().kettlebell(hold.add(p.chest.r.of(new V3(0, 0.035, 0))), p.chest.r.of(new V3(0, -1, 0.05))));
    },
    setup: ['Weight against the chest, elbows under it, feet wide, toes out.', 'Charge contre la poitrine, coudes dessous, pieds écartés, pointes ouvertes.'],
    go: ['Sit deep, elbows sliding between the knees, back tall.', 'Descendez profond, coudes entre les genoux, dos droit.'],
    back: ['Stand up by pushing the floor apart with your feet.', "Remontez en poussant le sol vers l'extérieur avec les pieds."],
    wrong: [roundedBack, _heelsUp],
  }),

  new Move('dumbbell-sumo-squat', {
    yaw: 34,
    lowerFirst: true,
    path: false,
    works: ['glutes', 'adductors'],
    helps: ['quads', 'hamstrings'],
    act: (k) => {
      const p = new Pose({ hip: new V3(0, k.at(0.89, 0.55), k.at(-0.02, -0.12)), lean: k.at(3, 20) + k.by('swing', 28 * k.t), neck: k.at(0, -10) });
      p.legs = foot(0.36, 0.02, { out: 42, kneeOut: 1, k });
      p.arms = new Arm(hang(p, 0.05, k.at(0.1, 0.12)), { elbow: new V3(0.6, 0, -1), thumb: ahead });
      const top = p.grip(1).add(p.grip(-1)).mul(0.5);
      return new Shot(p, new Gear().dumbbell(top.sub(new V3(0, 0.075, 0)), V3.up, { size: 1.5 }));
    },
    setup: ['Very wide stance, toes out, one dumbbell held in both hands between the legs.', 'Pieds très écartés, pointes ouvertes, un haltère tenu à deux mains entre les jambes.'],
    go: ['Sink straight down, knees over the toes, arms long.', "Descendez à la verticale, genoux dans l'axe des pieds, bras tendus."],
    back: ['Push through the whole foot and squeeze the glutes at the top.', 'Poussez avec tout le pied et serrez les fessiers en haut.'],
    wrong: [kneesCaving, folding],
  }),

  new Move('romanian-deadlift', {
    yaw: 112,
    lowerFirst: true,
    bar: true,
    works: ['hamstrings', 'glutes'],
    helps: ['lowerBack', 'lats'],
    act: (k) => {
      const p = tap(new Pose({ hip: new V3(0, k.at(0.945, 0.865), k.at(0, -0.225)), lean: k.at(0, 66), round: k.by('roundBack', 50 * k.t), neck: k.at(0, -24) }), (it) => {
        it.legs = foot(0.12, 0, { kneeOut: 0.1 });
        it.close = true;
      });
      if (k.flaw === 'lock') p.legs = foot(0.12, 0.1, { kneeOut: 0.1 });
      p.arms = new Arm(hang(p, 0.265, k.at(0.115, 0.095) + k.by('drift', 0.2 * k.t)), { elbow: new V3(0.3, 0, -1), thumb: over });
      return new Shot(p, new Gear().bar(p, k));
    },
    setup: ['Stand tall with the bar at the thighs, knees soft, shoulders back.', 'Debout, barre contre les cuisses, genoux souples, épaules en arrière.'],
    go: ['Push the hips back and slide the bar down the thighs until the hamstrings pull.', "Reculez les hanches et faites glisser la barre le long des cuisses jusqu'à sentir les ischios tirer."],
    back: ['Squeeze the glutes and bring the hips forward to stand.', "Serrez les fessiers et ramenez les hanches vers l'avant."],
    wrong: [
      roundedBack,
      new Mistake(
        'drift',
        'hands',
        ['Bar away from the legs', 'Barre loin des jambes'],
        ['Paint your legs with the bar, all the way down and up.', 'La barre frôle les jambes, à la descente comme à la montée.'],
      ),
    ],
  }),

  new Move('lying-leg-curl', {
    yaw: 66,
    pitch: 14,
    path: false,
    works: ['hamstrings'],
    helps: ['calves'],
    act: (k) => {
      const up = k.by('sag', 0.13 * k.t);
      const p = new Pose({ hip: new V3(0, 0.695 + up, 0), lean: 90 + up * 130, neck: -16, round: up * 60 });
      const knee = new V3(0.1, 0.7 + up * 0.3, -0.435);
      const a = k.at(-97, -196);
      p.legs = through(p.hipJoint(1), knee, _shin(knee, a), { follow: k.at(150, 100) });
      p.arms = new Arm(new V3(0.21, 0.5, 0.6), { elbow: new V3(1, 0.1, -0.3), thumb: ahead });
      const ankle = _shin(new V3(0, knee.y, knee.z), a);
      const roll = ankle.sub(swing(a).mul(0.05)).add(swing(a - 90).mul(0.092));
      const g = new Gear()
        .pad(new V3(0, 0.585, -0.36), new V3(0, 0.585, 0.56), V3.up, { width: 0.36 })
        .rod(new V3(0, 0.51, -0.24), new V3(0, 0.03, -0.24), 0.03, Paints.frame)
        .rod(new V3(0, 0.51, 0.44), new V3(0, 0.03, 0.44), 0.03, Paints.frame)
        .rod(new V3(0, 0.04, -0.4), new V3(0, 0.04, 0.86), 0.026, Paints.frame)
        .roller(roll, { half: 0.17, radius: 0.048 })
        .rod(new V3(0.21, 0.7, -0.435), new V3(0.21, roll.y, roll.z), 0.018, Paints.dark)
        .disc(new V3(0.21, 0.7, -0.435), V3.left, 0.06, 0.03, Paints.frame)
        .rod(new V3(0.21, 0.7, -0.435), new V3(0.21, 0.5, -0.24), 0.018, Paints.frame)
        .rod(new V3(0.21, 0.5, -0.24), new V3(0, 0.5, -0.24), 0.018, Paints.frame)
        .stack(new V3(0, 0, 0.92), k.t * 0.32);
      for (const s of [1, -1]) {
        g.rod(new V3(s * 0.21, 0.5, 0.53), new V3(s * 0.21, 0.5, 0.68), 0.016, Paints.dark).rod(new V3(s * 0.21, 0.5, 0.53), new V3(0, 0.49, 0.5), 0.016, Paints.dark);
      }
      return new Shot(p, g);
    },
    setup: ['Knees just past the edge of the bench, roller above the heels, hips down.', 'Genoux juste au bord du banc, boudin au-dessus des talons, bassin plaqué.'],
    go: ['Bring the heels to the glutes and squeeze.', 'Ramenez les talons vers les fessiers et serrez.'],
    back: ['Lower in two or three seconds until the legs are almost straight.', 'Redescendez en deux ou trois secondes, jambes presque tendues.'],
    wrong: [_hipsLifting, _legHalf],
  }),

  new Move('seated-leg-curl', {
    yaw: 72,
    pitch: 3,
    path: false,
    works: ['hamstrings'],
    helps: ['calves'],
    act: (k) => {
      const p = seated(k, { y: 0.64, lean: -14 + k.by('swing', 34 * k.t), legs: false });
      const still = seated(new Take(0), { y: 0.64, lean: -14, legs: false });
      const knee = new V3(0.1, 0.645, 0.435),
        a = k.at(80, -24);
      p.legs = through(p.hipJoint(1), knee, _shin(knee, a), { follow: 90 });
      _hold(p, new V3(0.215, 0.8, 0.24), { elbow: new V3(0.5, -0.2, -1), thumb: V3.up });
      const roll = _shin(new V3(0, 0.645, 0.435), a)
        .sub(swing(a).mul(0.05))
        .add(swing(a - 90).mul(0.092));
      const g = new Gear()
        .pad(new V3(0, 0.54, -0.16), new V3(0, 0.54, 0.36), V3.up, { width: 0.38 })
        .backrest(still, { from: 0.03, to: 0.58 })
        .rod(new V3(0, 0.47, -0.08), new V3(0, 0.03, -0.08), 0.03, Paints.frame)
        .rod(new V3(0, 0.47, 0.2), new V3(0, 0.03, 0.2), 0.03, Paints.frame)
        .rod(new V3(0, 0.04, -0.54), new V3(0, 0.04, 0.3), 0.026, Paints.frame)
        .roller(new V3(0, 0.785, 0.31), { half: 0.2 })
        .rod(new V3(0.24, 0.785, 0.31), new V3(0.24, 0.5, 0.16), 0.018, Paints.dark)
        .rod(new V3(0.2, 0.785, 0.31), new V3(0.24, 0.785, 0.31), 0.014, Paints.steel)
        .roller(roll, { half: 0.17, radius: 0.048 })
        .rod(new V3(0.21, 0.645, 0.435), new V3(0.21, roll.y, roll.z), 0.018, Paints.dark)
        .disc(new V3(0.21, 0.645, 0.435), V3.left, 0.06, 0.03, Paints.frame)
        .stack(new V3(0, 0, -0.58), k.t * 0.32);
      for (const s of [1, -1]) {
        g.grab(p, s);
      }
      return new Shot(p, g);
    },
    setup: ['Knees in line with the pivot, lap pad tight, back against the seat.', "Genoux alignés avec l'axe, coussin serré sur les cuisses, dos au dossier."],
    go: ['Pull the heels under the seat as far as they go.', 'Tirez les talons sous le siège, le plus loin possible.'],
    back: ['Let the legs come up slowly until almost straight.', "Laissez remonter lentement jusqu'à presque tendre les jambes."],
    wrong: [
      new Mistake('swing', 'back', ['Bending forward to help', "Se pencher pour s'aider"], ['Hold the handles and keep the back on the pad.', 'Tenez les poignées et gardez le dos au dossier.']),
      _legRush,
    ],
  }),

  new Move('hip-thrust', {
    plates: [15],
    yaw: 48,
    pitch: 12,
    bar: true,
    path: false,
    works: ['glutes'],
    helps: ['hamstrings'],
    act: hipThrust,
    setup: ['Shoulder blades on the edge of the bench, bar padded on the hips, shins vertical at the top.', 'Omoplates au bord du banc, barre protégée sur les hanches, tibias verticaux en haut.'],
    go: ['Drive through the heels and lift the hips until the body is flat. Squeeze hard.', "Poussez dans les talons et montez le bassin jusqu'à être à plat. Serrez fort."],
    back: ['Lower the hips slowly without sitting on the floor.', 'Redescendez le bassin lentement, sans vous asseoir au sol.'],
    wrong: [
      new Mistake(
        'arch',
        'back',
        ['Finishing with the lower back', 'Finir avec les lombaires'],
        ['Chin tucked, ribs down. The glutes finish the lift, not the spine.', 'Menton rentré, côtes basses. Ce sont les fessiers qui finissent, pas le dos.'],
      ),
      new Mistake(
        'drift',
        'feet',
        ['Feet too far away', 'Pieds trop loin'],
        ['Bring them closer until the shins are vertical at the top.', "Rapprochez-les jusqu'à avoir les tibias verticaux en haut."],
      ),
    ],
  }),

  new Move('cable-kickback', {
    yaw: 74,
    path: false,
    near: 1,
    works: ['glutes'],
    helps: ['hamstrings'],
    act: (k) => {
      const arch = k.by('arch', 1) * k.t;
      const p = tap(new Pose({ hip: new V3(0, 0.925, -0.1), lean: 28 + k.by('swing', 34 * k.t), round: -44 * arch, neck: -14 }), (it) => {
        it.legs = foot(0.1, -0.06);
      });
      const a = k.at(14, -44 - 24 * arch);
      const knee = p.hipJoint(1).add(swing(a + 8).mul(thighLength));
      p.leftLeg = through(p.hipJoint(1), knee, knee.add(swing(a - 14 - 34 * sin(pi * k.t)).mul(shinLength)), { follow: 96 });
      p.arms = new Arm(new V3(0.13, 1.12, 0.6), { elbow: new V3(0.6, -1, -0.2), thumb: V3.up });
      const ankle = p.legFrames[0].foot.o;
      return new Shot(
        p,
        new Gear()
          .rod(new V3(-0.22, 1.12, 0.6), new V3(0.22, 1.12, 0.6), 0.016, Paints.steel)
          .rod(new V3(0, 1.12, 0.6), new V3(0, 1.12, 0.72), 0.02, Paints.frame)
          .box(new V3(0, 1, 0.74), 0.09, 2, 0.09, Paints.frame)
          .box(new V3(0, 0.025, 0.74), 0.5, 0.05, 0.36, Paints.frame)
          .disc(new V3(0.1, 0.14, 0.62), V3.left, 0.045, 0.03, Paints.dark)
          .cable(ankle, new V3(0.1, 0.14, 0.62))
          .disc(ankle.add(p.legFrames[0].shin.r.y.mul(0.035)), p.legFrames[0].shin.r.y, 0.056, 0.05, Paints.dark)
          .stack(new V3(0, 0, 0.94), k.t * 0.3),
      );
    },
    setup: ['Strap on the ankle, hands on the machine, slight lean, belly tight.', 'Sangle à la cheville, mains sur la machine, buste légèrement penché, ventre gainé.'],
    go: ['Push the leg back and up with the glute, then hold a second.', "Poussez la jambe vers l'arrière avec le fessier, puis tenez une seconde."],
    back: ['Bring it back slowly without swinging.', 'Ramenez-la lentement, sans balancer.'],
    wrong: [
      new Mistake(
        'arch',
        'back',
        ['Arching the back to go higher', 'Creuser le dos pour monter plus haut'],
        ['Stop where the glute stops. The back stays still.', "Arrêtez là où s'arrête le fessier. Le dos ne bouge pas."],
      ),
      new Mistake('rush', 'feet', ['Swinging the leg', 'Balancer la jambe'], ['Two seconds on the way back, and no momentum.', 'Deux secondes au retour, et aucun élan.']),
    ],
  }),

  new Move('hip-abduction', {
    yaw: 62,
    pitch: 18,
    path: false,
    works: ['glutes'],
    act: (k) => _knees(k, { opening: true }),
    setup: ['Back on the pad, pads outside the knees, feet on the rests.', "Dos au dossier, coussins à l'extérieur des genoux, pieds sur les cale-pieds."],
    go: ['Push the knees apart as wide as you can and hold a second.', 'Écartez les genoux le plus possible et tenez une seconde.'],
    back: ['Close slowly, keeping the plates from touching.', 'Refermez lentement, sans laisser les plaques se toucher.'],
    wrong: [
      new Mistake('rush', 'knees', ['Letting the knees snap shut', 'Laisser les genoux se refermer'], ['Count two seconds on the way back.', 'Comptez deux secondes au retour.']),
      new Mistake('half', 'knees', ['Tiny movements', 'Mouvement trop court'], ['Open all the way, even if it means less weight.', "Ouvrez jusqu'au bout, quitte à alléger."]),
    ],
  }),

  new Move('hip-adduction', {
    yaw: 24,
    pitch: 18,
    path: false,
    works: ['adductors'],
    act: (k) => _knees(k, { opening: false }),
    setup: ['Pads inside the knees, legs open to a gentle stretch, back on the pad.', "Coussins à l'intérieur des genoux, jambes ouvertes sans forcer, dos au dossier."],
    go: ['Squeeze the knees together and hold a second.', "Serrez les genoux l'un vers l'autre et tenez une seconde."],
    back: ['Open slowly, only as far as it stays comfortable.', 'Ouvrez lentement, tant que cela reste confortable.'],
    wrong: [
      new Mistake(
        'rush',
        'knees',
        ['Letting the weight throw the legs open', 'Laisser la charge ouvrir les jambes'],
        ['Resist for two seconds, and open only as far as it stays comfortable.', "Résistez deux secondes, et n'ouvrez que tant que cela reste confortable."],
      ),
      new Mistake('half', 'knees', ['Not closing fully', 'Ne pas refermer complètement'], ['Bring the pads together on every rep.', 'Amenez les coussins à se toucher à chaque répétition.']),
    ],
  }),

  new Move('kettlebell-swing', {
    yaw: 62,
    speed: 1.6,
    works: ['glutes', 'hamstrings'],
    helps: ['lowerBack', 'abs'],
    act: (k) => {
      const stand = part(k.t, 0, 0.75),
        squat = k.by('swing', 1) * (1 - stand);
      const p = tap(
        new Pose({
          hip: new V3(0, lerp(0.8, 0.94, stand) - 0.22 * squat, lerp(-0.25, 0.01, stand) + 0.06 * squat),
          lean: lerp(62, -2, stand) - 32 * squat,
          round: k.by('roundBack', 50 * (1 - stand)) - k.by('arch', 34 * stand),
          neck: lerp(-22, 0, stand),
        }),
        (it) => {
          it.legs = foot(0.25, 0, { out: 22, kneeOut: 0.45 });
        },
      );
      const a = k.at(-26 + 20 * squat, k.flaw === 'drift' ? 128 : 86);
      const mid = p.shoulder(1).add(p.shoulder(-1)).mul(0.5).add(swing(a).mul(0.6));
      p.arms = new Arm(mid.add(new V3(0.042, 0, 0)), { elbow: new V3(1, -0.3, 0), thumb: over });
      return new Shot(p, new Gear().kettlebell(mid, swing(a - lerp(14, -4, k.t))));
    },
    setup: ['Feet wider than the hips, kettlebell just in front, hips back, back flat.', 'Pieds plus larges que les hanches, kettlebell juste devant, hanches en arrière, dos plat.'],
    go: ['Snap the hips forward. The arms only guide: the bell floats to chest height.', "Projetez les hanches vers l'avant. Les bras guident : la charge flotte à hauteur de poitrine."],
    back: ['Let it fall between the thighs and fold at the hips to catch it.', "Laissez-la redescendre entre les cuisses et pliez aux hanches pour l'accompagner."],
    wrong: [
      new Mistake(
        'swing',
        'knees',
        ['Squatting instead of hinging', 'Faire un squat'],
        ['Send the hips back, not down. The knees barely bend.', 'Reculez les hanches au lieu de descendre. Les genoux plient à peine.'],
      ),
      roundedBack,
    ],
  }),

  new Move('standing-calf-raise', {
    yaw: 118,
    path: false,
    works: ['calves'],
    act: (k) => {
      const angle = k.at(-20, 38 - k.by('half', 0));
      const leg = onToes(0.1, 0.06, angle, { y: 0.125 });
      const bend = k.by('lock', 1) * (1 - k.t);
      const p = tap(new Pose({ hip: new V3(0, leg.ankle.y + 0.863 - 0.1 * bend, leg.ankle.z + 0.01 - 0.02 * bend), lean: 2 }), (it) => {
        it.legs = new Leg(leg.ankle, { knee: new V3(0.05, 0, 1), toes: leg.toes, sole: leg.sole });
      });
      p.arms = new Arm(p.fromShoulders(0.235, 0.05, 0.2), { elbow: new V3(0.4, -1, 0.1), thumb: V3.up });
      const s0 = p.fromShoulders(0, 0.08, 0);
      const g = new Gear()
        .box(new V3(0, 0.0625, 0.11), 0.6, 0.125, 0.18, Paints.frame)
        .box(new V3(0, 1.02, 0.56), 0.1, 2.04, 0.09, Paints.frame)
        .box(new V3(0, 0.025, 0.4), 0.5, 0.05, 0.5, Paints.frame)
        .rod(new V3(-0.15, s0.y + 0.02, 0.3), new V3(0.15, s0.y + 0.02, 0.3), 0.02, Paints.dark)
        .rod(new V3(0, s0.y + 0.02, 0.3), new V3(0, s0.y + 0.02, 0.54), 0.026, Paints.dark)
        .stack(new V3(0, 0, 0.76), k.t * 0.13);
      for (const s of [1, -1]) {
        g.box(new V3(s * 0.15, s0.y + 0.018, s0.z + 0.03), 0.11, 0.06, 0.24, Paints.pad, { round: 0.02 })
          .rod(new V3(s * 0.15, s0.y + 0.02, s0.z + 0.13), new V3(s * 0.15, s0.y + 0.02, 0.3), 0.018, Paints.dark)
          .rod(new V3(s * 0.235, s0.y - 0.09, 0.2), new V3(s * 0.235, s0.y + 0.03, 0.22), 0.015, Paints.dark);
      }
      return new Shot(p, g);
    },
    setup: ['Balls of the feet on the step, heels hanging, knees straight but not locked.', 'Avant des pieds sur la marche, talons dans le vide, genoux tendus sans verrouiller.'],
    go: ['Rise as high as you can on the big toes and hold a second.', 'Montez le plus haut possible sur les gros orteils et tenez une seconde.'],
    back: ['Lower slowly until the calves stretch below the step.', "Redescendez lentement jusqu'à étirer les mollets sous la marche."],
    wrong: [
      _legHalf,
      new Mistake('lock', 'knees', ['Bouncing with the knees', 'Rebondir avec les genoux'], ['Keep the legs still. Only the ankles move.', 'Gardez les jambes fixes. Seules les chevilles bougent.']),
    ],
  }),

  new Move('seated-calf-raise', {
    yaw: 60,
    path: false,
    works: ['calves'],
    act: (k) => {
      const angle = k.at(-18, 34) * (k.flaw === 'half' ? 0.7 : 1);
      const leg = onToes(0.11, 0.5, angle, { y: 0.115 });
      const p = seated(k, { y: 0.53, lean: 4, legs: false });
      const knee = leg.ankle.add(new V3(0, 0.425, 0.03));
      p.legs = new Leg(leg.ankle, { knee: new V3(0, 1, 0.8), toes: leg.toes, sole: leg.sole });
      const pad = new V3(0, p.legFrames[0].knee.y + 0.105, p.legFrames[0].knee.z - 0.05);
      p.arms = new Arm(pad.add(new V3(0.14, 0.1, -0.05)), { elbow: new V3(0.5, -1, -0.5), thumb: V3.up });
      const g = new Gear()
        .stool(p.hip)
        .box(new V3(0, 0.0575, clamp(knee.z, 0.5, 0.56)), 0.5, 0.115, 0.17, Paints.frame)
        .rod(pad.sub(new V3(0.22, 0, 0)), pad.add(new V3(0.22, 0, 0)), 0.052, Paints.pad, { around: 14 })
        .rod(pad, pad.add(new V3(0, 0.02, 0.34)), 0.022, Paints.dark)
        .rod(pad.add(new V3(0, 0.02, 0.34)), new V3(0, 0.03, 0.86), 0.024, Paints.frame)
        .rod(pad.add(new V3(-0.24, 0.02, 0.28)), pad.add(new V3(0.24, 0.02, 0.28)), 0.022, Paints.steel)
        .rod(new V3(0, 0.03, 0), new V3(0, 0.03, 0.88), 0.026, Paints.frame);
      for (const s of [1, -1]) {
        g.disc(pad.add(new V3(s * 0.15, 0.02, 0.28)), V3.left, 0.16, 0.04, Paints.plate(10)).rod(pad.add(new V3(s * 0.14, 0, -0.05)), pad.add(new V3(s * 0.14, 0.17, -0.05)), 0.015, Paints.dark);
      }
      return new Shot(p, g);
    },
    setup: ['Pad just above the knees, balls of the feet on the step.', 'Coussin juste au-dessus des genoux, avant des pieds sur la marche.'],
    go: ['Lift the heels as high as possible and pause.', 'Montez les talons le plus haut possible et marquez un temps.'],
    back: ['Lower slowly, well below the step, and hold the stretch.', "Redescendez lentement, bien sous la marche, et tenez l'étirement."],
    wrong: [_legHalf, _legRush],
  }),
];
