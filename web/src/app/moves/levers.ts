import { pullUp, tBarRow } from './back';
import { machinePress } from './chest';
import {
  bouncing,
  elbowsLeaving,
  folding,
  heaving,
  heelsDown,
  hipsDoing,
  jerking,
  leaning,
  legsDropping,
  letBack,
  letUp,
  lowerSlowly,
  openSlowly,
  shallow,
  shortSteps,
  standUp,
  throwing,
  uncurl,
} from './faults';
import { hackSquat, legPress } from './legs';
import { highRow } from './machines';
import { Mistake, Move, Shot, Take } from './move';
import { Arm, Leg, Pose, shinLength, thighLength, upperArmLength } from './pose';
import { Gear, Paints } from './props';
import { ahead, archedBack, flaring, folded, foot, halfPull, hang, kneesCaving, onChest, onToes, over, press, roundedBack, rushed, seated, shrugging, standing, swing, through, under } from './rig';
import { behind, resting } from './stations';
import { M3, V3, mix, rad } from './space';

/** Dipping between two bars, the knees on a pad that pushes back up. */
const _helpedDip = (k: Take, { width = 0.275, lean = 26, elbow = new V3(0.35, 0, -1) }: { width?: number; lean?: number; elbow?: V3 } = {}) => {
  const p = new Pose({ hip: new V3(0, k.at(1.325, 1.1), k.at(-0.03, -0.1)), lean: k.at(6, lean), neck: k.at(-4, -12), shrug: k.at(-0.015, 0.005) + k.by('shrug', 0.075) });
  const hip = p.hip;
  p.legs = through(p.hipJoint(1), hip.add(new V3(0.11, -0.43, 0.09)), hip.add(new V3(0.11, -0.45, -0.34)), { follow: 150 });
  p.arms = new Arm(new V3(width, 1.15, 0.02), { elbow: mix(elbow, new V3(1, 0, -0.25), k.by('flare', 1)), thumb: ahead });
  const top = hip.y - 0.485;
  const g = new Gear()
    .box(new V3(0, top - 0.035, hip.z - 0.04), 0.4, 0.07, 0.36, Paints.pad, { round: 0.02 })
    .rod(new V3(0, top - 0.07, hip.z - 0.04), new V3(0, top - 0.07, 0.52), 0.022, Paints.frame)
    .box(new V3(0, 0.85, 0.56), 0.09, 1.7, 0.09, Paints.frame)
    .box(new V3(0, 0.025, 0.2), 0.7, 0.05, 0.09, Paints.frame)
    .stack(new V3(0, 0, 0.74), (1 - k.t) * 0.24);
  for (const s of [1, -1]) {
    g.rod(new V3(s * width, 1.15, -0.12), new V3(s * width, 1.15, 0.56), 0.02, Paints.steel)
      .rod(new V3(s * width, 1.15, 0.56), new V3(0, 1.15, 0.56), 0.02, Paints.frame)
      .rod(new V3(s * 0.33, 0.03, -0.4), new V3(s * 0.33, 0.03, 0.6), 0.024, Paints.frame);
  }
  return new Shot(p, g);
};

/** Pulling the two levers of a pulldown machine, or only the left one. */
const _leverPulldown = (k: Take, { width = 0.36, thumb = over, one = false }: { width?: number; thumb?: V3; one?: boolean } = {}) => {
  const p = seated(k, { y: 0.53, lean: k.at(-2, -10) - k.by('swing', 26 * k.t), shrug: k.at(0.035, -0.012), feet: 0.22, footZ: 0.38, neck: -4 });
  p.arms = new Arm(k.move(press(p, width, 0.16), new V3(width, 0.97, 0.13 - k.by('swing', 0.12))), { elbow: new V3(0.25, -1, k.at(0.1, -0.35)), thumb });
  if (one) p.rightArm = resting(new V3(-0.16, 0.68, 0.2));
  const free = seated(new Take(0), { y: 0.53, lean: -2, shrug: 0.035 });
  const right = one ? press(free, width, 0.16).mirrored : p.grip(-1);
  const g = new Gear()
    .stool(p.hip)
    .roller(new V3(0, 0.685, 0.27), { half: 0.22 })
    .rod(new V3(0, 0.685, 0.27), new V3(0, 0.685, 0.82), 0.02, Paints.frame)
    .box(new V3(0, 0.98, 0.86), 0.09, 1.96, 0.09, Paints.frame)
    .rod(new V3(-0.42, 1.5, 0.84), new V3(0.42, 1.5, 0.84), 0.026, Paints.frame)
    .grab(p, 1)
    .rod(right.sub(new V3(0.065, 0, 0)), right.add(new V3(0.065, 0, 0)), 0.015, Paints.dark);
  for (const s of [1, -1]) {
    const h = s > 0 ? p.grip(1) : right;
    const pivot = new V3(s * 0.42, 1.5, 0.84);
    g.rod(h, new V3(s * 0.42, h.y, h.z + 0.04), 0.017, Paints.dark)
      .rod(new V3(s * 0.42, h.y, h.z + 0.04), pivot, 0.02, Paints.dark)
      .disc(pivot.add(new V3(s * 0.05, 0, 0)), V3.left, 0.17, 0.045, Paints.plate(20));
  }
  return new Shot(p, g);
};

/** Chest on the pad, pulling two levers, or only the left one. */
const _leverRow = (
  k: Take,
  {
    width = 0.24,
    from = 0.86,
    to = 0.82,
    thumb = new V3(0, 1, 0.2),
    elbow = new V3(0.35, -0.5, -1),
    one = false,
  }: { width?: number; from?: number; to?: number; thumb?: V3; elbow?: V3; one?: boolean } = {},
) => {
  const p = seated(k, { y: 0.53, lean: 4 - k.by('swing', 22 * k.t), reach: k.at(0.04, -0.02), feet: 0.24, footZ: 0.36 });
  const start = new V3(width - 0.02, from, 0.66);
  p.arms = new Arm(k.move(start, new V3(width, to, 0.235 - k.by('swing', 0.12))), { elbow, thumb });
  if (one) p.rightArm = resting(new V3(-0.17, 0.66, 0.24));
  const right = one ? start.mirrored : p.grip(-1);
  const g = new Gear()
    .stool(p.hip)
    .pad(new V3(0, 0.74, 0.165), new V3(0, 1.02, 0.185), new V3(0, 0, -1), { width: 0.24 })
    .rod(new V3(0, 0.86, 0.24), new V3(0, 0.86, 0.76), 0.022, Paints.frame)
    .box(new V3(0, 0.7, 0.8), 0.09, 1.4, 0.09, Paints.frame)
    .rod(new V3(-0.4, 0.3, 0.78), new V3(0.4, 0.3, 0.78), 0.022, Paints.frame)
    .grab(p, 1)
    .stack(new V3(0, 0, 0.98), k.t * 0.32);
  if (!one) g.grab(p, -1);
  for (const s of [1, -1]) {
    const h = s > 0 ? p.grip(1) : right;
    g.rod(h, new V3(s * 0.4, h.y, h.z + 0.05), 0.016, Paints.dark).rod(new V3(s * 0.4, h.y, h.z + 0.05), new V3(s * 0.4, 0.3, 0.78), 0.018, Paints.dark);
  }
  return new Shot(p, g);
};

/** The shoulder press machine with its handles pointing forward, or pushed with one arm. */
const _leverPress = (k: Take, { width = 0.25, thumb = behind, one = false }: { width?: number; thumb?: V3; one?: boolean } = {}) => {
  const p = seated(k, { y: 0.53, lean: -8, shrug: k.at(0, 0.03), feet: 0.22, footZ: 0.38 });
  const low = p.fromShoulders(width + 0.02, 0.18, 0.15);
  p.arms = new Arm(k.move(low, press(p, width, p.shoulder(1).z + 0.05)), { elbow: new V3(one ? 0.5 : 0.1, -1, 0.35), thumb });
  if (one) p.rightArm = resting(new V3(-0.16, 0.66, 0.24));
  const right = one ? low.mirrored : p.grip(-1);
  const g = new Gear()
    .stool(p.hip, { back: 0.14 })
    .backrest(seated(new Take(0), { y: 0.53, lean: -8 }), { from: 0.03, to: 0.56 })
    .rod(new V3(0, 0.4, -0.14), new V3(0, 0.4, -0.5), 0.024, Paints.frame)
    .box(new V3(0, 0.62, -0.5), 0.09, 1.24, 0.09, Paints.frame)
    .rod(new V3(-0.46, 1.1, -0.48), new V3(0.46, 1.1, -0.48), 0.022, Paints.frame)
    .grab(p, 1)
    .stack(new V3(0, 0, -0.68), k.t * 0.36);
  if (!one) g.grab(p, -1);
  for (const s of [1, -1]) {
    const h = s > 0 ? p.grip(1) : right;
    g.rod(h, new V3(s * 0.46, h.y, h.z), 0.017, Paints.dark).rod(new V3(s * 0.46, h.y, h.z), new V3(s * 0.46, 1.1, -0.48), 0.018, Paints.dark);
  }
  return new Shot(p, g);
};

/** The arms over a sloping desk, only the elbows bend. The bar turns around the elbows, or hangs from a cable. */
export const scott = (k: Take, { thumb = under, hammer = false, cable = false }: { thumb?: V3; hammer?: boolean; cable?: boolean } = {}) => {
  const p = seated(k, { y: 0.53, lean: 12 - k.by('swing', 24 * k.t), shrug: 0.01, reach: 0.02, feet: 0.24, footZ: 0.3 });
  const lift = k.by('elbows', 1) * k.t,
    a = k.at(56, cable ? 156 : 166);
  p.arms = folded(p, swing(48 + 34 * lift, -4), swing(a, -2), { thumb: hammer ? swing(a + 90) : thumb });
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
    .box(new V3(0, 0.025, to.z - 0.06), 0.5, 0.05, 0.4, Paints.frame);
  if (hammer) {
    for (const s of [1, -1]) {
      g.grab(p, s);
    }
  }
  const bar = hammer ? mid.add(swing(a).mul(0.055)) : mid;
  g.rod(bar.sub(new V3(0.27, 0, 0)), bar.add(new V3(0.27, 0, 0)), 0.016, Paints.steel);
  if (cable) {
    g.cable(bar, new V3(0, 0.16, 1.1))
      .disc(new V3(0, 0.16, 1.1), V3.left, 0.045, 0.03, Paints.dark)
      .box(new V3(0, 1, 1.2), 0.09, 2, 0.09, Paints.frame)
      .box(new V3(0, 0.025, 1.22), 0.5, 0.05, 0.36, Paints.frame)
      .stack(new V3(0, 0, 1.4), k.t * 0.34);
  } else {
    for (const s of [1, -1]) {
      g.rod(bar.add(new V3(s * 0.33, 0, 0)), elbow.add(new V3(s * 0.33, 0, 0)), 0.016, Paints.dark)
        .disc(elbow.add(new V3(s * 0.33, 0, 0)), V3.left, 0.05, 0.03, Paints.frame)
        .rod(bar.add(new V3(s * 0.26, 0, 0)), bar.add(new V3(s * 0.33, 0, 0)), 0.016, Paints.steel);
    }
  }
  return new Shot(p, g);
};

/** Sitting in front of an upright plate that slides away. With `calves`, only the ankles push. */
const _seatedPress = (k: Take, { calves = false }: { calves?: boolean } = {}) => {
  const tuck = k.by('roundBack', 1) * k.t;
  const p = new Pose({ hip: new V3(0, 0.5 + 0.03 * tuck, -0.2 + 0.05 * tuck), lean: -20 - 8 * tuck, round: 30 * tuck });
  const tip = M3.pitch(rad(calves ? k.at(-16, 32) : 0));
  const ankle = new V3(0, 0.6, -0.2 + (calves ? 0.835 - k.by('lock', 0.12 * (1 - k.t)) : k.at(0.835, 0.5)));
  p.legs = new Leg(ankle.add(new V3(calves ? 0.1 : 0.14, 0, 0)), { knee: new V3((calves ? 0.05 : 0.25) + k.by('kneesIn', -1.2), 1, 0), toes: tip.of(new V3(0.12, 1, 0)), sole: tip.of(V3.forward) });
  p.arms = new Arm(new V3(0.26, 0.47, -0.12), { elbow: new V3(0.5, -0.1, -1), thumb: ahead });
  const ball = ankle.add(tip.of(new V3(0, 0.115, 0.1)));
  const plate = calves ? new V3(0, ball.y + 0.13, ball.z + 0.02) : new V3(0, 0.66, ankle.z + 0.12);
  const g = new Gear()
    .pad(new V3(0, 0.4, -0.34), new V3(0, 0.4, 0.04), V3.up, { width: 0.38 })
    .backrest(new Pose({ hip: new V3(0, 0.5, -0.2), lean: -20 }), { from: 0.03, to: 0.66, width: 0.34 })
    .rod(new V3(0, 0.33, -0.16), new V3(0, 0.05, -0.16), 0.03, Paints.frame)
    .rod(new V3(0, 0.05, -0.6), new V3(0, 0.05, 1.1), 0.028, Paints.frame)
    .box(new V3(0, 0.025, -0.56), 0.5, 0.05, 0.08, Paints.frame)
    .box(new V3(0, 0.025, 1.04), 0.5, 0.05, 0.08, Paints.frame)
    .box(plate, 0.56, calves ? 0.26 : 0.46, 0.04, Paints.dark)
    .rod(new V3(0, plate.y, plate.z + 0.02), new V3(0, 0.3, plate.z + 0.12), 0.022, Paints.dark)
    .box(new V3(0, 0.26, plate.z + 0.12), 0.16, 0.08, 0.2, Paints.dark)
    .rod(new V3(0, 0.2, 0.3), new V3(0, 0.2, 1.1), 0.02, Paints.steel)
    .rod(new V3(0, 0.05, 0.3), new V3(0, 0.2, 0.3), 0.02, Paints.frame)
    .rod(new V3(0, 0.05, 1.08), new V3(0, 0.2, 1.08), 0.02, Paints.frame)
    .stack(new V3(0, 0, -0.84), (calves ? k.t * 0.3 : 1 - k.t) * 0.34);
  for (const s of [1, -1]) {
    g.grab(p, s).rod(p.grip(s), new V3(s * 0.19, 0.38, -0.12), 0.014, Paints.dark);
  }
  return new Shot(p, g);
};

/** Lying on a carriage that slides away from an upright plate. */
const _lyingSled = (k: Take, { calves = false }: { calves?: boolean } = {}) => {
  const tip = M3.pitch(rad(calves ? k.at(-16, 32) : 0));
  const ankle = calves ? new V3(0, 0.6, 0.8).sub(tip.of(new V3(0, 0.115, 0.1))).add(new V3(0, 0.115, 0.1)) : new V3(0, 0.6, 0.8);
  const z = calves ? ankle.z - 0.855 + k.by('lock', 0.12 * (1 - k.t)) : k.at(-0.045, 0.32);
  const p = new Pose({ hip: new V3(0, 0.6, z), lean: -90, round: k.by('roundBack', 26 * k.t), neck: 6 });
  p.legs = new Leg(ankle.add(new V3(0.13, 0, 0)), { knee: new V3((calves ? 0.05 : 0.3) + k.by('kneesIn', -1.2), 1, 0), toes: tip.of(new V3(0.12, 1, 0)), sole: tip.of(V3.forward) });
  const base = new Pose({ hip: new V3(0, 0.6, z), lean: -90 });
  p.arms = new Arm(base.fromShoulders(0.22, 0.06, 0.17), { elbow: new V3(0.5, 0.2, 1), thumb: V3.up });
  const g = new Gear()
    .backrest(base, { from: -0.1, to: 0.74, width: 0.34 })
    .rod(new V3(0.17, 0.3, -1), new V3(0.17, 0.3, 0.94), 0.022, Paints.steel)
    .rod(new V3(-0.17, 0.3, -1), new V3(-0.17, 0.3, 0.94), 0.022, Paints.steel)
    .box(new V3(0, 0.37, z - 0.34), 0.38, 0.1, 0.5, Paints.dark)
    .box(new V3(0, calves ? 0.84 : 0.68, 0.92), 0.6, calves ? 0.26 : 0.56, 0.04, Paints.dark)
    .box(new V3(0, 0.4, 0.96), 0.12, 0.8, 0.05, Paints.frame)
    .box(new V3(0, 0.025, 0.94), 0.6, 0.05, 0.1, Paints.frame)
    .box(new V3(0, 0.15, -0.98), 0.44, 0.3, 0.07, Paints.frame)
    .stack(new V3(0, 0, -1.22), (calves ? k.t * 0.3 : 1 - k.t) * 0.34);
  for (const s of [1, -1]) {
    g.box(base.fromShoulders(s * 0.15, 0.08, 0.02), 0.11, 0.06, 0.2, Paints.pad, { r: base.chest.r, round: 0.02 }).rod(
      p.grip(s).sub(new V3(0, 0.07, 0)),
      p.grip(s).add(new V3(0, 0.07, 0)),
      0.016,
      Paints.dark,
    );
  }
  return new Shot(p, g);
};

/** The same machine with the right foot on the floor. */
const _oneLeg = (shot: Shot) => {
  shot.pose.rightLeg = foot(0.24, 0.2, { out: 16, kneeOut: 0.4 }).mirrored;
  return shot;
};

export const leverMoves = [
  new Move('assisted-dip', {
    yaw: 128,
    lowerFirst: true,
    works: ['chest', 'triceps'],
    helps: ['frontDelt'],
    act: (k) => _helpedDip(k),
    setup: [
      'Knees on the pad, arms straight, chest leaning a little forward. More weight means more help.',
      'Genoux sur le coussin, bras tendus, buste un peu penché. Plus la charge est lourde, plus la machine aide.',
    ],
    go: ['Lower until the shoulders reach the elbows.', "Descendez jusqu'à amener les épaules à hauteur des coudes."],
    back: ['Push back up without shrugging.', 'Repoussez sans hausser les épaules.'],
    wrong: [flaring, shrugging],
  }),
  new Move('assisted-triceps-dip', {
    yaw: 128,
    lowerFirst: true,
    works: ['triceps'],
    helps: ['chest', 'frontDelt'],
    act: (k) => _helpedDip(k, { width: 0.235, lean: 10, elbow: new V3(0.1, 0, -1) }),
    setup: ['Knees on the pad, narrow handles, body upright.', 'Genoux sur le coussin, poignées serrées, buste vertical.'],
    go: ['Lower with the elbows pointing straight back.', "Descendez avec les coudes pointés vers l'arrière."],
    back: ['Straighten the arms and squeeze the triceps.', 'Tendez les bras et contractez les triceps.'],
    wrong: [flaring, shrugging],
  }),
  new Move('assisted-chin-up', {
    yaw: 150,
    pitch: 4,
    works: ['lats', 'biceps'],
    helps: ['midBack'],
    act: (k) => pullUp(k, { assisted: true, width: 0.2, thumb: under }),
    setup: ['Knees on the pad, palms facing you, hands at shoulder width.', "Genoux sur le coussin, paumes vers vous, mains à largeur d'épaules."],
    go: ['Pull until the chin passes the bar, elbows in front.', 'Tirez jusqu’à passer le menton, coudes devant vous.'],
    back: lowerSlowly,
    wrong: [halfPull, shrugging],
  }),
  new Move('assisted-close-grip-pull-up', {
    yaw: 150,
    pitch: 4,
    works: ['lats'],
    helps: ['biceps', 'midBack'],
    act: (k) => {
      const shot = pullUp(k, { assisted: true, width: 0.09, thumb: behind });
      shot.gear.grab(shot.pose, 1, { length: 0.2 }).grab(shot.pose, -1, { length: 0.2 });
      return shot;
    },
    setup: ['Knees on the pad, close parallel handles, palms facing each other.', 'Genoux sur le coussin, poignées parallèles serrées, paumes face à face.'],
    go: ['Drive the elbows down along the ribs.', 'Tirez les coudes vers le bas, le long des côtes.'],
    back: lowerSlowly,
    wrong: [halfPull, shrugging],
  }),
  new Move('machine-pulldown', {
    yaw: 140,
    works: ['lats'],
    helps: ['biceps', 'midBack', 'rearDelt'],
    act: (k) => _leverPulldown(k),
    setup: ['Thighs under the roller, hands wide on the levers.', 'Cuisses sous le boudin, mains écartées sur les leviers.'],
    go: ['Drive the elbows down towards the hips.', 'Tirez les coudes vers les hanches.'],
    back: letUp,
    wrong: [throwing, halfPull],
  }),
  new Move('machine-underhand-pulldown', {
    yaw: 140,
    works: ['lats'],
    helps: ['biceps', 'midBack'],
    act: (k) => _leverPulldown(k, { width: 0.24, thumb: under }),
    setup: ['Thighs under the roller, palms facing you.', 'Cuisses sous le boudin, paumes vers vous.'],
    go: ['Pull to the top of the chest, elbows close.', 'Tirez vers le haut de la poitrine, coudes serrés.'],
    back: letUp,
    wrong: [throwing, halfPull],
  }),
  new Move('one-arm-machine-pulldown', {
    yaw: 140,
    near: 1,
    works: ['lats'],
    helps: ['biceps', 'midBack'],
    act: (k) => _leverPulldown(k, { one: true }),
    setup: ['Take one lever, the other hand on the thigh.', "Prenez un seul levier, l'autre main sur la cuisse."],
    go: ['Pull the elbow down to the hip, chest facing forward.', 'Tirez le coude vers la hanche, buste bien de face.'],
    back: letUp,
    wrong: [throwing, halfPull],
  }),
  new Move('machine-wide-row', {
    yaw: 128,
    works: ['midBack', 'rearDelt'],
    helps: ['lats', 'biceps', 'traps'],
    act: (k) => _leverRow(k, { width: 0.36, from: 0.96, to: 0.93, thumb: over, elbow: new V3(1, -0.15, -0.8) }),
    setup: ['Chest on the pad, wide grip, palms down.', 'Poitrine contre le coussin, prise large, paumes vers le bas.'],
    go: ['Pull with the elbows wide and pinch the shoulder blades.', 'Tirez coudes ouverts et serrez les omoplates.'],
    back: letBack,
    wrong: [heaving, halfPull],
  }),
  new Move('machine-underhand-row', {
    yaw: 128,
    works: ['lats', 'midBack'],
    helps: ['biceps'],
    act: (k) => _leverRow(k, { width: 0.23, from: 0.82, to: 0.74, thumb: under, elbow: new V3(0.15, -0.5, -1) }),
    setup: ['Chest on the pad, palms up.', 'Poitrine contre le coussin, paumes vers le haut.'],
    go: ['Pull low, towards the belly, elbows close.', 'Tirez bas, vers le ventre, coudes serrés.'],
    back: letBack,
    wrong: [heaving, halfPull],
  }),
  new Move('one-arm-machine-row', {
    yaw: 128,
    near: 1,
    works: ['lats', 'midBack'],
    helps: ['biceps', 'rearDelt'],
    act: (k) => _leverRow(k, { one: true }),
    setup: ['Chest on the pad, one lever, the other hand on the thigh.', "Poitrine contre le coussin, un seul levier, l'autre main sur la cuisse."],
    go: ['Pull the elbow back without turning the chest.', "Tirez le coude vers l'arrière sans tourner le buste."],
    back: letBack,
    wrong: [heaving, halfPull],
  }),
  new Move('one-arm-machine-high-row', {
    yaw: 132,
    near: 1,
    works: ['lats', 'midBack'],
    helps: ['biceps', 'rearDelt'],
    act: (k) => highRow(k, { one: true }),
    setup: ['Thighs locked, one high lever, the other hand on the thigh.', "Cuisses calées, un seul levier haut, l'autre main sur la cuisse."],
    go: ['Pull down and back until the elbow passes the ribs.', "Tirez vers le bas et l'arrière jusqu'à passer le coude derrière les côtes."],
    back: letUp,
    wrong: [throwing, halfPull],
  }),
  new Move('t-bar-underhand-row', {
    yaw: 66,
    bar: true,
    works: ['lats', 'midBack'],
    helps: ['biceps', 'lowerBack'],
    act: (k) => tBarRow(k, { width: 0.2, thumb: under }),
    setup: ['Straddle the bar, back flat, palms up on the wide handle.', 'À cheval sur la barre, dos plat, paumes vers le haut sur la poignée large.'],
    go: ['Pull to the belly, elbows close to the ribs.', 'Tirez vers le ventre, coudes près des côtes.'],
    back: lowerSlowly,
    wrong: [roundedBack, heaving],
  }),
  new Move('machine-pullover', {
    yaw: 74,
    works: ['lats'],
    helps: ['chest', 'triceps'],
    act: (k) => {
      const p = seated(k, { y: 0.53, lean: -8 + k.by('swing', 26 * k.t), feet: 0.22, footZ: 0.38 });
      const a = k.at(158, 28);
      p.arms = folded(p, swing(a, 2), swing(a + k.at(42, 46), -8), { thumb: over });
      const s = seated(new Take(0), { y: 0.53, lean: -8 }).shoulder(1);
      const g = new Gear()
        .stool(p.hip, { back: 0.14 })
        .backrest(seated(new Take(0), { y: 0.53, lean: -8 }), { from: 0.03, to: 0.56 })
        .rod(new V3(0, 0.4, -0.14), new V3(0, 0.4, -0.5), 0.024, Paints.frame)
        .box(new V3(0, 0.62, -0.5), 0.09, 1.24, 0.09, Paints.frame)
        .rod(new V3(-0.36, s.y, -0.46), new V3(0.36, s.y, -0.46), 0.022, Paints.frame)
        .rod(p.grip(-1).sub(new V3(0.08, 0, 0)), p.grip(1).add(new V3(0.08, 0, 0)), 0.016, Paints.steel)
        .stack(new V3(0, 0, -0.68), k.t * 0.36);
      for (const side of [1, -1]) {
        const arm = p.limbs[side > 0 ? 0 : 1];
        const pivot = new V3(side * 0.36, s.y, s.z);
        const pad = arm.elbow.add(swing(a - 90).mul(0.06));
        g.rod(new V3(side * 0.36, s.y, -0.46), pivot, 0.02, Paints.frame)
          .disc(pivot, V3.left, 0.05, 0.03, Paints.frame)
          .rod(pivot, new V3(side * 0.36, pad.y, pad.z), 0.018, Paints.dark)
          .rod(new V3(side * 0.36, pad.y, pad.z), pad.sub(new V3(side * 0.05, 0, 0)), 0.035, Paints.pad)
          .rod(new V3(side * 0.36, pad.y, pad.z), p.grip(side).add(new V3(side * 0.08, 0, 0)), 0.016, Paints.dark);
      }
      return new Shot(p, g);
    },
    setup: ['Back on the pad, elbows against the levers, arms over the head.', 'Dos plaqué, coudes contre les leviers, bras au-dessus de la tête.'],
    go: ['Push the elbows down in a wide arc to the hips.', "Poussez les coudes vers le bas en arc de cercle, jusqu'aux hanches."],
    back: letUp,
    wrong: [leaning, halfPull],
  }),
  new Move('gripless-shrug', {
    yaw: 40,
    works: ['traps'],
    act: (k) => {
      const p = standing(k, { shrug: k.at(-0.015, 0.09), lean: 2, neck: k.by('neck', 8) });
      p.legs = foot(0.13, 0);
      const drop = k.by('elbows', k.t);
      p.arms = folded(p, swing(4 + 40 * drop, 6), swing(92 + 50 * drop, 4), { thumb: V3.up });
      const g = new Gear()
        .box(new V3(0, 0.75, -0.62), 0.09, 1.5, 0.09, Paints.frame)
        .box(new V3(0, 0.025, -0.3), 0.6, 0.05, 0.7, Paints.frame)
        .stack(new V3(0, 0, -0.8), k.t * 0.14);
      const base = p.shoulder(1).y - upperArmLength + 0.075;
      for (const s of [1, -1]) {
        const c = new V3(s * 0.25, base, 0.12);
        g.rod(c.sub(new V3(0.075, 0, 0)), c.add(new V3(0.075, 0, 0)), 0.04, Paints.pad)
          .rod(c, new V3(s * 0.4, c.y, c.z), 0.018, Paints.dark)
          .rod(new V3(s * 0.4, c.y, c.z), new V3(s * 0.4, 1.12, -0.6), 0.02, Paints.dark);
      }
      g.rod(new V3(-0.4, 1.12, -0.6), new V3(0.4, 1.12, -0.6), 0.022, Paints.frame);
      return new Shot(p, g);
    },
    setup: ['Forearms under the pads, elbows bent, hands relaxed.', 'Avant-bras sous les coussins, coudes pliés, mains relâchées.'],
    go: ['Lift the shoulders straight up.', 'Montez les épaules à la verticale.'],
    back: ['Lower slowly until the traps are stretched.', "Redescendez lentement jusqu'à étirer les trapèzes."],
    wrong: [
      new Mistake(
        'elbows',
        'elbows',
        ['Pushing with the forearms', 'Pousser avec les avant-bras'],
        ['The elbows stay under the shoulders. Only the shoulders rise.', 'Les coudes restent sous les épaules. Seules les épaules montent.'],
      ),
      rushed,
    ],
  }),
  new Move('decline-chest-press', {
    yaw: 52,
    works: ['chest'],
    helps: ['triceps', 'frontDelt'],
    act: (k) => machinePress(k, { y: 0.86, way: new V3(0, -0.42, 1), travel: 0.42 }),
    setup: ['Back on the pad, handles at the bottom of the chest.', 'Dos plaqué, poignées en bas de la poitrine.'],
    go: ['Push forward and down until the arms are straight.', "Poussez vers l'avant et le bas jusqu'aux bras tendus."],
    back: openSlowly,
    wrong: [flaring, shrugging],
  }),
  new Move('inner-chest-press', {
    yaw: 48,
    works: ['chest'],
    helps: ['triceps', 'frontDelt'],
    act: (k) => {
      const p = seated(k, { y: 0.53, lean: -4 + k.by('swing', 24 * k.t), reach: k.at(-0.02, 0.02), feet: 0.22, footZ: 0.4 });
      p.arms = new Arm(k.move(new V3(0.05, 0.93, 0.24), new V3(0.05, 0.95, 0.56)), { elbow: new V3(1, -0.35 + k.by('flare', 1.4), -0.3), thumb: V3.up });
      const mid = p.grip(1).add(p.grip(-1)).mul(0.5);
      const g = new Gear()
        .stool(p.hip, { back: 0.14 })
        .backrest(seated(new Take(0), { y: 0.53, lean: -4 }), { from: 0.03, to: 0.6 })
        .grab(p, 1, { length: 0.17 })
        .grab(p, -1, { length: 0.17 })
        .rod(mid.sub(new V3(0.06, 0.08, 0)), mid.add(new V3(0.06, -0.08, 0)), 0.016, Paints.dark)
        .rod(mid.add(new V3(0, -0.08, 0)), new V3(0, 0.42, 0.88), 0.022, Paints.dark)
        .box(new V3(0, 0.45, 0.92), 0.09, 0.9, 0.09, Paints.frame)
        .box(new V3(0, 0.025, 0.4), 0.09, 0.05, 1.1, Paints.frame)
        .stack(new V3(0, 0, 1.1), k.t * 0.3);
      return new Shot(p, g);
    },
    setup: ['Back on the pad, palms together on the central handles.', 'Dos plaqué, paumes face à face sur les poignées centrales.'],
    go: ['Push straight ahead while squeezing the hands together.', "Poussez droit devant en serrant les mains l'une vers l'autre."],
    back: openSlowly,
    wrong: [new Mistake('flare', 'elbows', ['Elbows too high', 'Coudes trop hauts'], ['Keep them a little below the shoulders.', 'Gardez-les un peu plus bas que les épaules.']), leaning],
  }),
  new Move('standing-chest-press', {
    yaw: 50,
    works: ['chest'],
    helps: ['triceps', 'frontDelt', 'abs'],
    act: (k) => {
      const p = standing(k, { hip: 0.915, z: 0.02, lean: 10 + k.by('swing', 24 * k.t), neck: -6, reach: k.at(-0.02, 0.02) });
      p.leftLeg = foot(0.1, 0.26, { out: 6 });
      p.rightLeg = foot(0.1, -0.24, { out: 16 }).mirrored;
      const flare = k.by('flare', 1);
      p.arms = new Arm(k.move(p.fromShoulders(0.34, -0.12 + 0.1 * flare, 0.14), p.fromShoulders(0.24, -0.04, 0.59)), { elbow: mix(new V3(0.6, -0.6, -1), new V3(1, 0.4, -0.6), flare), thumb: over });
      const g = new Gear()
        .grab(p, 1)
        .grab(p, -1)
        .rod(new V3(-0.5, 0.5, -0.55), new V3(0.5, 0.5, -0.55), 0.026, Paints.frame)
        .box(new V3(0, 0.27, -0.6), 0.09, 0.54, 0.09, Paints.frame)
        .box(new V3(0, 0.025, -0.5), 0.9, 0.05, 0.4, Paints.frame);
      for (const s of [1, -1]) {
        const h = p.grip(s);
        const pivot = new V3(s * 0.5, 0.5, -0.55);
        const end = new V3(s * 0.5, h.y, h.z);
        g.rod(h, end, 0.017, Paints.dark)
          .rod(end, pivot, 0.022, Paints.dark)
          .disc(pivot.add(end.sub(pivot).mul(0.45)).add(new V3(s * 0.05, 0, 0)), V3.left, 0.17, 0.045, Paints.plate(20));
      }
      return new Shot(p, g);
    },
    setup: ['Split stance, handles at chest height, belly tight.', 'Un pied devant, poignées à hauteur de poitrine, ventre gainé.'],
    go: ['Push the handles forward until the arms are straight.', "Poussez les poignées devant vous jusqu'aux bras tendus."],
    back: openSlowly,
    wrong: [flaring, leaning],
  }),
  new Move('machine-neutral-shoulder-press', {
    yaw: 38,
    pitch: 5,
    works: ['frontDelt'],
    helps: ['sideDelt', 'triceps', 'traps'],
    act: (k) => _leverPress(k),
    setup: ['Back on the pad, palms facing each other.', 'Dos plaqué, paumes face à face.'],
    go: ['Press overhead with the elbows pointing forward.', "Poussez au-dessus de la tête, coudes vers l'avant."],
    back: ['Lower to the chin under control.', "Redescendez jusqu'au menton en contrôlant."],
    wrong: [archedBack, halfPull],
  }),
  new Move('one-arm-machine-shoulder-press', {
    yaw: 38,
    pitch: 5,
    near: 1,
    works: ['frontDelt', 'sideDelt'],
    helps: ['triceps', 'traps', 'obliques'],
    act: (k) => _leverPress(k, { width: 0.32, thumb: over, one: true }),
    setup: ['Back on the pad, one handle, the other hand on the thigh.', "Dos plaqué, une seule poignée, l'autre main sur la cuisse."],
    go: ['Press overhead without leaning to the side.', 'Poussez au-dessus de la tête sans vous pencher sur le côté.'],
    back: ['Lower to ear height under control.', "Redescendez à hauteur d'oreille en contrôlant."],
    wrong: [archedBack, halfPull],
  }),
  new Move('hammer-preacher-curl', {
    yaw: 64,
    works: ['biceps', 'forearms'],
    act: (k) => scott(k, { hammer: true }),
    setup: ['Arms flat on the pad, palms facing each other.', 'Bras posés sur le pupitre, paumes face à face.'],
    go: ['Curl the handles towards the shoulders.', 'Montez les poignées vers les épaules.'],
    back: lowerSlowly,
    wrong: [elbowsLeaving, rushed],
  }),
  new Move('reverse-preacher-curl', {
    yaw: 64,
    works: ['forearms', 'biceps'],
    act: (k) => scott(k, { thumb: over }),
    setup: ['Arms flat on the pad, palms down, lighter weight.', 'Bras posés sur le pupitre, paumes vers le bas, charge plus légère.'],
    go: ['Curl up with the wrists straight.', 'Montez en gardant les poignets droits.'],
    back: lowerSlowly,
    wrong: [elbowsLeaving, rushed],
  }),
  new Move('machine-back-extension', {
    yaw: 74,
    path: false,
    works: ['lowerBack'],
    helps: ['glutes'],
    act: (k) => {
      const p = seated(k, { y: 0.55, lean: k.at(42, -16), round: k.at(16, 0), neck: k.at(-6, 0), feet: 0.16, footZ: 0.42 });
      p.arms = onChest(p);
      const roll = p.chest.of(new V3(0, 0.13, -0.175));
      const g = new Gear()
        .stool(p.hip)
        .roller(roll, { half: 0.24, radius: 0.055 })
        .box(new V3(0, 0.6, -0.62), 0.09, 1.2, 0.09, Paints.frame)
        .box(new V3(0, 0.025, -0.1), 0.09, 0.05, 1.1, Paints.frame)
        .box(new V3(0, 0.05, 0.46), 0.5, 0.04, 0.3, Paints.dark)
        .rod(new V3(-0.3, 0.5, -0.02), new V3(-0.3, 0.5, -0.6), 0.02, Paints.frame)
        .rod(new V3(0.3, 0.5, -0.02), new V3(0.3, 0.5, -0.6), 0.02, Paints.frame)
        .rod(new V3(-0.3, 0.5, -0.6), new V3(0.3, 0.5, -0.6), 0.02, Paints.frame)
        .stack(new V3(0, 0, -0.82), k.t * 0.3);
      for (const s of [1, -1]) {
        g.rod(new V3(s * 0.3, 0.5, -0.02), new V3(s * 0.3, roll.y, roll.z), 0.018, Paints.dark).rod(new V3(s * 0.23, roll.y, roll.z), new V3(s * 0.3, roll.y, roll.z), 0.014, Paints.steel);
      }
      return new Shot(p, g);
    },
    setup: ['Sit deep in the seat, roller across the upper back, feet flat.', 'Assis au fond du siège, boudin sur le haut du dos, pieds à plat.'],
    go: ['Push the roller back by straightening the trunk.', 'Repoussez le boudin en redressant le buste.'],
    back: ['Come forward slowly, back long.', "Revenez vers l'avant lentement, dos long."],
    wrong: [archedBack, jerking],
  }),
  new Move('machine-deadlift', {
    yaw: 52,
    works: ['glutes', 'hamstrings', 'quads'],
    helps: ['lowerBack', 'traps'],
    act: (k) => {
      const low = 1 - k.t;
      const p = standing(k, { hip: k.at(0.62, 0.945), z: k.at(-0.24, 0), lean: 48 * low + k.by('swing', 24 * low), round: 0, neck: -18 * low });
      p.legs = foot(0.14, 0, { kneeOut: 0.2, k });
      p.arms = new Arm(hang(p, 0.33, 0.03), { elbow: new V3(0.5, 0, -1), thumb: ahead });
      const g = new Gear().rod(new V3(-0.42, 0.42, 1), new V3(0.42, 0.42, 1), 0.026, Paints.frame);
      for (const s of [1, -1]) {
        const h = p.grip(s);
        const pivot = new V3(s * 0.42, 0.42, 1);
        const end = new V3(s * 0.42, h.y, h.z);
        g.grab(p, s)
          .rod(new V3(h.x, h.y, h.z - 0.065), new V3(s * 0.42, h.y, h.z - 0.065), 0.016, Paints.dark)
          .rod(new V3(s * 0.42, h.y, h.z - 0.065), pivot, 0.022, Paints.dark)
          .disc(pivot.add(end.sub(pivot).mul(0.6)).add(new V3(s * 0.05, 0, 0)), V3.left, 0.2, 0.046, Paints.plate(20))
          .box(new V3(s * 0.42, 0.22, 1.02), 0.08, 0.44, 0.08, Paints.frame)
          .box(new V3(s * 0.42, 0.025, 0.5), 0.08, 0.05, 1.1, Paints.frame);
      }
      return new Shot(p, g);
    },
    setup: ['Stand between the levers, back flat, handles at your sides.', 'Debout entre les leviers, dos plat, poignées de chaque côté.'],
    go: ['Push the floor away and bring the hips forward.', 'Poussez le sol et avancez les hanches.'],
    back: ['Hips back, then knees, back still flat.', 'Reculez les hanches, puis pliez les genoux, dos toujours plat.'],
    wrong: [roundedBack, kneesCaving],
  }),
  new Move('machine-hip-extension', {
    yaw: 72,
    path: false,
    near: 1,
    works: ['glutes'],
    helps: ['hamstrings'],
    act: (k) => {
      const arch = k.by('arch', k.t);
      const p = new Pose({ hip: new V3(0, 0.98, 0), lean: 20 + k.by('swing', 28 * k.t), round: -40 * arch, neck: -8 });
      p.rightLeg = foot(0.1, 0.02, { y: 0.045, kneeOut: 0.05 }).mirrored;
      const a = k.at(62, -14 - 22 * arch);
      const knee = p.hipJoint(1).add(swing(a).mul(thighLength));
      p.leftLeg = through(p.hipJoint(1), knee, knee.add(swing(a - k.at(74, 22)).mul(shinLength)), { follow: 100 });
      p.arms = new Arm(new V3(0.22, 1.2, 0.52), { elbow: new V3(0.6, -1, -0.4), thumb: V3.up });
      const roll = new V3(0.1, 0.98, 0).add(swing(k.at(62, -14)).mul(0.36)).add(swing(k.at(62, -14) - 90).mul(0.125));
      const pivot = new V3(0.3, 0.98, 0);
      const g = new Gear()
        .box(new V3(0, 0.02, 0.1), 0.6, 0.04, 0.6, Paints.dark)
        .box(new V3(0, 0.75, 0.6), 0.09, 1.5, 0.09, Paints.frame)
        .rod(new V3(-0.22, 1.2, 0.58), new V3(0.22, 1.2, 0.58), 0.018, Paints.dark)
        .rod(roll.sub(new V3(0.1, 0, 0)), roll.add(new V3(0.1, 0, 0)), 0.045, Paints.pad)
        .rod(roll.add(new V3(0.1, 0, 0)), new V3(0.3, roll.y, roll.z), 0.014, Paints.steel)
        .rod(pivot, new V3(0.3, roll.y, roll.z), 0.02, Paints.dark)
        .disc(pivot, V3.left, 0.06, 0.03, Paints.frame)
        .rod(pivot, new V3(0.3, 0.98, 0.6), 0.02, Paints.frame)
        .rod(new V3(0.3, 0.98, 0.6), new V3(0, 0.98, 0.6), 0.02, Paints.frame)
        .stack(new V3(0, 0, 0.8), k.t * 0.3);
      for (const s of [1, -1]) {
        g.grab(p, s).rod(p.grip(s), new V3(s * 0.22, 1.2, 0.58), 0.016, Paints.dark);
      }
      return new Shot(p, g);
    },
    setup: ['Hold the handles, one thigh in front of the roller.', 'Tenez les poignées, une cuisse devant le boudin.'],
    go: ['Push the thigh down and back, then squeeze the glute.', "Poussez la cuisse vers le bas et l'arrière, puis serrez le fessier."],
    back: ['Let the thigh come back up slowly.', 'Laissez la cuisse remonter lentement.'],
    wrong: [archedBack, leaning],
  }),
  new Move('machine-rear-kick', {
    yaw: 74,
    path: false,
    near: 1,
    works: ['glutes'],
    helps: ['hamstrings'],
    act: (k) => {
      const p = new Pose({ hip: new V3(0, 0.93, 0), lean: 36, round: -38 * k.by('arch', k.t), neck: -20 });
      p.rightLeg = foot(0.11, 0.03, { kneeOut: 0.1 }).mirrored;
      // The plate hangs from an arm that turns behind the hip, so that the foot goes down, then back.
      const a = k.at(48, -14);
      const pivot = new V3(0.1, 0.83, -0.35);
      const ankle = pivot.add(swing(a).mul(0.61));
      const sole = swing(k.at(-20, -52)),
        toes = swing(k.at(70, 38));
      p.leftLeg = new Leg(ankle, { knee: new V3(0.05, 0, 1), toes, sole });
      p.arms = new Arm(new V3(0.2, 1.06, 0.68), { elbow: new V3(0.7, -1, -0.2), thumb: V3.up });
      const plate = ankle.add(sole.mul(0.085)).add(toes.mul(0.05));
      const side = new V3(0.24, 0, 0);
      const arm = new V3(0.24, pivot.y, pivot.z);
      const g = new Gear()
        .pad(p.pelvis.of(new V3(0, 0.1, 0.125)), p.pelvis.of(new V3(0, 0.44, 0.125)), p.pelvis.r.z.neg, { width: 0.26 })
        .rod(p.pelvis.of(new V3(0, 0.27, 0.19)), new V3(0, 0.9, 0.66), 0.03, Paints.frame)
        .box(new V3(0, 0.6, 0.7), 0.09, 1.2, 0.09, Paints.frame)
        .box(new V3(0, 0.02, 0.2), 0.6, 0.04, 1.2, Paints.frame)
        .rod(new V3(-0.2, 1.06, 0.7), new V3(0.2, 1.06, 0.7), 0.018, Paints.dark)
        .box(plate, 0.2, 0.3, 0.03, Paints.dark, { r: M3.along(toes, sole) })
        .rod(plate.add(sole.mul(0.02)), new V3(side.x, plate.y, plate.z).add(sole.mul(0.02)), 0.018, Paints.steel)
        .rod(new V3(side.x, plate.y, plate.z).add(sole.mul(0.02)), arm, 0.024, Paints.steel)
        .disc(arm, V3.left, 0.06, 0.04, Paints.dark)
        .rod(arm, new V3(0.3, 0.83, -0.35), 0.022, Paints.frame)
        .rod(new V3(0.3, 0.83, -0.35), new V3(0.3, 0.9, 0.7), 0.026, Paints.frame)
        .rod(new V3(0.3, 0.9, 0.7), new V3(0, 0.9, 0.7), 0.026, Paints.frame)
        .stack(new V3(0, 0, 0.94), k.t * 0.3);
      for (const s of [1, -1]) g.grab(p, s);
      return new Shot(p, g);
    },
    setup: ['Chest on the pad, hands on the handles, one foot flat on the plate.', 'Poitrine sur le coussin, mains sur les poignées, un pied à plat sur le plateau.'],
    go: ['Push the plate back with the heel, then squeeze the glute.', "Poussez le plateau vers l'arrière avec le talon, puis serrez le fessier."],
    back: ['Let the knee come forward slowly, hips level.', 'Laissez le genou revenir lentement, bassin bien droit.'],
    wrong: [archedBack, legsDropping],
  }),
  new Move('kneeling-leg-curl', {
    yaw: 70,
    path: false,
    near: 1,
    works: ['hamstrings'],
    helps: ['calves'],
    act: (k) => {
      const lift = k.by('sag', k.t);
      const p = new Pose({ hip: new V3(0, 0.93, -0.06), lean: 58 + 10 * lift, round: 6, neck: -18 });
      p.rightLeg = foot(0.12, -0.1, { kneeOut: 0.1 }).mirrored;
      const knee = p.hipJoint(1).add(swing(4 + 40 * lift).mul(thighLength));
      const a = k.at(-49, -112) + 30 * lift;
      p.leftLeg = through(p.hipJoint(1), knee, knee.add(swing(a).mul(shinLength)), { follow: 100 });
      p.arms = new Arm(new V3(0.17, 0.86, 0.62), { elbow: new V3(0.5, -1, -0.3), thumb: V3.up });
      const base = new V3(0.1, 0.49, -0.03);
      const roll = base.add(swing(k.at(-49, -112)).mul(shinLength - 0.05)).add(swing(k.at(-139, -202)).mul(0.092));
      const pivot = new V3(0.25, base.y, base.z);
      const g = new Gear()
        .pad(new V3(0.1, 0.42, -0.02), new V3(0.1, 0.42, 0.2), V3.up, { width: 0.2 })
        .rod(new V3(0.1, 0.36, 0.12), new V3(0, 0.3, 0.6), 0.024, Paints.frame)
        .box(new V3(0, 0.36, 0.62), 0.09, 0.72, 0.09, Paints.frame)
        .pad(new V3(0, 0.74, 0.3), new V3(0, 0.74, 0.68), V3.up, { width: 0.44 })
        .box(new V3(0, 0.025, 0.36), 0.5, 0.05, 0.7, Paints.frame)
        .grab(p, 1)
        .grab(p, -1)
        .rod(roll.sub(new V3(0.09, 0, 0)), roll.add(new V3(0.09, 0, 0)), 0.045, Paints.pad)
        .rod(roll.add(new V3(0.09, 0, 0)), new V3(0.25, roll.y, roll.z), 0.014, Paints.steel)
        .rod(pivot, new V3(0.25, roll.y, roll.z), 0.018, Paints.dark)
        .disc(pivot, V3.left, 0.055, 0.03, Paints.frame)
        .rod(pivot, new V3(0.25, 0.4, 0.6), 0.018, Paints.frame)
        .rod(new V3(0.25, 0.4, 0.6), new V3(0, 0.4, 0.62), 0.018, Paints.frame)
        .stack(new V3(0, 0, 0.86), k.t * 0.3);
      return new Shot(p, g);
    },
    setup: ['One knee on the pad, forearms resting, ankle under the roller.', 'Un genou sur le coussin, avant-bras posés, cheville sous le boudin.'],
    go: ['Curl the heel up towards the glutes.', 'Montez le talon vers les fessiers.'],
    back: ['Lower slowly until the leg is almost straight.', 'Redescendez lentement, jambe presque tendue.'],
    wrong: [new Mistake('sag', 'knees', ['Knee coming forward', 'Genou qui avance'], ['Keep the thigh still. Only the shin moves.', 'Gardez la cuisse fixe. Seul le tibia bouge.']), legsDropping],
  }),
  new Move('seated-leg-press', {
    yaw: 60,
    lowerFirst: true,
    path: false,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: (k) => _seatedPress(k),
    setup: ['Back on the pad, feet flat on the plate, hip width.', 'Dos plaqué, pieds à plat sur le plateau, largeur de hanches.'],
    go: ['Let the plate come until the knees reach a right angle.', "Laissez venir le plateau jusqu'à l'angle droit des genoux."],
    back: ['Push with the whole foot, without locking the knees.', 'Poussez avec tout le pied, sans verrouiller les genoux.'],
    wrong: [kneesCaving, shallow],
  }),
  new Move('seated-calf-press', {
    yaw: 62,
    path: false,
    works: ['calves'],
    act: (k) => _seatedPress(k, { calves: true }),
    setup: ['Legs almost straight, balls of the feet on the bottom edge of the plate.', 'Jambes presque tendues, avant des pieds sur le bord bas du plateau.'],
    go: ['Push the plate away with the toes.', 'Repoussez le plateau avec la pointe des pieds.'],
    back: heelsDown,
    wrong: [bouncing, legsDropping],
  }),
  new Move('donkey-calf-raise', {
    yaw: 72,
    path: false,
    works: ['calves'],
    act: (k) => {
      const leg = onToes(0.1, 0.06, k.at(-20, 38), { y: 0.125 });
      const bend = k.by('lock', 1) * (1 - k.t);
      const p = new Pose({ hip: new V3(0, leg.ankle.y + 0.86 - 0.1 * bend, leg.ankle.z - 0.04), lean: 78, neck: -18 });
      p.legs = new Leg(leg.ankle, { knee: new V3(0.05, 0, 1), toes: leg.toes, sole: leg.sole });
      p.arms = new Arm(new V3(0.18, 0.84, 0.72), { elbow: new V3(0.6, -1, 0), thumb: V3.up });
      const pad = p.pelvis.of(new V3(0, 0, -0.165));
      const pivot = new V3(0, 1.2, 0.95);
      const g = new Gear()
        .box(new V3(0, 0.0625, 0.11), 0.6, 0.125, 0.18, Paints.frame)
        .box(pad, 0.32, 0.18, 0.07, Paints.pad, { r: p.pelvis.r, round: 0.02 })
        .rod(new V3(0, pad.y + 0.03, pad.z), new V3(0, pad.y + 0.18, 0.2), 0.022, Paints.dark)
        .rod(new V3(0, pad.y + 0.18, 0.2), pivot, 0.022, Paints.dark)
        .box(new V3(0, 0.62, 0.98), 0.09, 1.24, 0.09, Paints.frame)
        .box(new V3(0, 0.025, 0.55), 0.09, 0.05, 0.9, Paints.frame)
        .pad(new V3(0, 0.74, 0.52), new V3(0, 0.74, 0.88), V3.up, { width: 0.5 })
        .grab(p, 1)
        .grab(p, -1)
        .stack(new V3(0, 0, 1.18), k.t * 0.14);
      return new Shot(p, g);
    },
    setup: ['Bend forward, forearms resting, pad on the hips, balls of the feet on the step.', 'Buste penché, avant-bras posés, coussin sur le bassin, avant des pieds sur la marche.'],
    go: ['Rise as high as you can on the toes.', 'Montez le plus haut possible sur la pointe des pieds.'],
    back: heelsDown,
    wrong: [shortSteps, bouncing],
  }),
  new Move('chest-pad-crunch', {
    yaw: 66,
    path: false,
    works: ['abs'],
    helps: ['obliques'],
    act: (k) => {
      const flat = k.by('swing', k.t);
      const p = seated(k, { y: 0.55, lean: k.at(-6, 12) + 30 * flat, round: k.at(2, 52) - 46 * flat, neck: k.at(0, 8), feet: 0.16, footZ: 0.42 });
      p.arms = new Arm(p.chest.of(new V3(0.17, 0.13, 0.3)), { elbow: p.chest.r.of(new V3(0.8, -1, 0)), thumb: p.chest.r.of(V3.up) });
      const pad = p.chest.of(new V3(0, 0.12, 0.185));
      const g = new Gear()
        .stool(p.hip)
        .box(pad, 0.3, 0.16, 0.08, Paints.pad, { r: p.chest.r, round: 0.03 })
        .rod(p.chest.of(new V3(-0.28, 0.12, 0.24)), p.chest.of(new V3(0.28, 0.12, 0.24)), 0.018, Paints.dark)
        .grab(p, 1)
        .grab(p, -1)
        .box(new V3(0, 0.6, -0.5), 0.09, 1.2, 0.09, Paints.frame)
        .box(new V3(0, 0.025, -0.05), 0.09, 0.05, 1, Paints.frame)
        .rod(new V3(0, 0.05, 0.4), new V3(0, 0.12, 0.44), 0.02, Paints.frame)
        .stack(new V3(0, 0, -0.7), k.t * 0.3);
      for (const s of [1, -1]) {
        g.rod(p.chest.of(new V3(s * 0.28, 0.12, 0.24)), new V3(s * 0.3, 0.72, 0.02), 0.018, Paints.dark)
          .disc(new V3(s * 0.3, 0.72, 0.02), V3.left, 0.05, 0.03, Paints.frame)
          .rod(new V3(s * 0.3, 0.72, 0.02), new V3(s * 0.3, 0.72, -0.48), 0.018, Paints.frame);
      }
      g.rod(new V3(-0.3, 0.72, -0.48), new V3(0.3, 0.72, -0.48), 0.018, Paints.frame);
      return new Shot(p, g);
    },
    setup: ['Sit with the pad against the chest, hands on the handles.', 'Assis, coussin contre la poitrine, mains sur les poignées.'],
    go: ['Curl the ribs towards the pelvis and breathe out.', 'Enroulez les côtes vers le bassin en soufflant.'],
    back: uncurl,
    wrong: [hipsDoing, jerking],
  }),
  new Move('machine-leg-raise-crunch', {
    yaw: 64,
    path: false,
    works: ['abs'],
    helps: ['quads', 'obliques'],
    act: (k) => {
      const flat = k.by('swing', k.t);
      const p = seated(k, { y: 0.56, lean: k.at(-20, -14) + 20 * flat, round: k.at(0, 44) - 40 * flat, neck: k.at(0, 8), legs: false });
      const a = k.at(84, 116);
      const knee = p.hipJoint(1).add(swing(a).mul(thighLength));
      const shin = a - k.at(60, 84);
      p.legs = through(p.hipJoint(1), knee, knee.add(swing(shin).mul(shinLength)), { follow: 96 });
      p.arms = new Arm(p.fromShoulders(0.23, 0.13, 0.17), { elbow: p.chest.r.of(new V3(0.4, -0.6, 1)), thumb: p.chest.r.of(new V3(-1, 0, 0)) });
      const still = seated(new Take(0), { y: 0.56, lean: -20 });
      const roll = p.legFrames[0].foot.o.add(swing(shin + 90).mul(0.095)).sub(swing(shin).mul(0.05));
      const g = new Gear()
        .stool(p.hip, { back: 0.14 })
        .backrest(still, { from: 0.03, to: 0.36 })
        .rod(new V3(0, 0.42, -0.1), new V3(0, 0.42, -0.6), 0.024, Paints.frame)
        .box(new V3(0, 0.8, -0.62), 0.09, 1.6, 0.09, Paints.frame)
        .rod(new V3(-0.2, roll.y, roll.z), new V3(0.2, roll.y, roll.z), 0.045, Paints.pad)
        .rod(new V3(0.24, roll.y, roll.z), new V3(0.24, 0.5, 0.1), 0.018, Paints.dark)
        .rod(new V3(0.2, roll.y, roll.z), new V3(0.24, roll.y, roll.z), 0.014, Paints.steel)
        .rod(new V3(0.24, 0.5, 0.1), new V3(0, 0.42, 0.05), 0.018, Paints.frame)
        .rod(new V3(-0.3, 1.5, -0.6), new V3(0.3, 1.5, -0.6), 0.022, Paints.frame)
        .stack(new V3(0, 0, -0.82), k.t * 0.3);
      for (const s of [1, -1]) {
        g.grab(p, s)
          .rod(p.grip(s), p.grip(s).add(new V3(s * 0.08, 0, 0)), 0.015, Paints.dark)
          .rod(p.grip(s).add(new V3(s * 0.08, 0, 0)), new V3(s * 0.3, 1.5, -0.6), 0.018, Paints.dark);
      }
      return new Shot(p, g);
    },
    setup: ['Shins behind the roller, hands on the high handles.', 'Tibias derrière le boudin, mains sur les poignées hautes.'],
    go: ['Bring the knees and the chest towards each other.', "Rapprochez les genoux et la poitrine l'un de l'autre."],
    back: uncurl,
    wrong: [hipsDoing, shortSteps],
  }),
  new Move('kneeling-twist', {
    yaw: 26,
    pitch: 14,
    path: false,
    works: ['obliques'],
    helps: ['abs'],
    act: (k) => {
      const reach = 38;
      const p = new Pose({ hip: new V3(0, 0.84, 0), turn: k.at(-reach, reach), lean: 2 + k.by('swing', 24), round: k.by('swing', 14) });
      const knee = new V3(0.1, 0.42, 0.1);
      p.leftLeg = through(p.hipJoint(1), knee, new V3(0.1, 0.43, -0.33), { toes: new V3(0, -0.45, -1), sole: new V3(0, 1, -0.45) });
      p.rightLeg = through(p.hipJoint(-1), knee.mirrored, new V3(-0.1, 0.43, -0.33), { toes: new V3(0, -0.45, -1), sole: new V3(0, 1, -0.45) });
      p.leftArm = new Arm(p.chest.of(new V3(0.2, 0.12, 0.3)), { elbow: p.chest.r.of(new V3(1, -0.6, -0.2)), thumb: V3.up });
      p.rightArm = new Arm(p.chest.of(new V3(-0.2, 0.12, 0.3)), { elbow: p.chest.r.of(new V3(-1, -0.6, -0.2)), thumb: V3.up });
      const hub = p.chest.of(new V3(0, 0.12, 0.4));
      const top = new V3(hub.x, 1.72, hub.z);
      const g = new Gear()
        .pad(new V3(0, 0.355, -0.36), new V3(0, 0.355, 0.2), V3.up, { width: 0.4 })
        .rod(new V3(0, 0.28, -0.08), new V3(0, 0.05, -0.08), 0.04, Paints.frame)
        .box(new V3(0, 0.025, 0.1), 0.6, 0.05, 0.8, Paints.frame)
        .rod(p.chest.of(new V3(-0.2, 0.12, 0.4)), p.chest.of(new V3(0.2, 0.12, 0.4)), 0.018, Paints.dark)
        .rod(hub, top, 0.02, Paints.dark)
        .rod(top, new V3(0, 1.72, 0), 0.022, Paints.dark)
        .disc(new V3(0, 1.75, 0), V3.up, 0.09, 0.05, Paints.dark)
        .rod(new V3(0, 1.8, 0), new V3(0, 1.8, -0.7), 0.03, Paints.frame)
        .box(new V3(0, 0.9, -0.72), 0.09, 1.8, 0.09, Paints.frame)
        .rod(new V3(0, 0.03, -0.3), new V3(0, 0.03, -0.72), 0.03, Paints.frame)
        .stack(new V3(0, 0, -0.92), (k.t < 0.5 ? 1 - 2 * k.t : 2 * k.t - 1) * 0.24);
      for (const s of [1, -1]) {
        g.grab(p, s, { length: 0.2 }).rod(p.grip(s), p.chest.of(new V3(s * 0.2, 0.12, 0.4)), 0.016, Paints.dark);
      }
      return new Shot(p, g);
    },
    names: [
      ['One way', "D'un côté"],
      ['The other way', "De l'autre côté"],
    ],
    setup: ['Kneel on the pad, back tall, hands on the handles.', 'À genoux sur le coussin, dos droit, mains sur les poignées.'],
    go: ['Turn the trunk to one side with the belly, not the arms.', "Tournez le buste d'un côté avec le ventre, pas avec les bras."],
    back: ['Come back through the middle and turn to the other side.', "Repassez par le milieu et tournez de l'autre côté."],
    wrong: [
      folding,
      new Mistake(
        'half',
        'back',
        ['Turning only a little', 'Tourner à peine'],
        ['Lighten the load and turn as far as you can to each side.', 'Allégez et tournez aussi loin que possible de chaque côté.'],
      ),
    ],
  }),
  new Move('hack-calf-raise', {
    yaw: 58,
    path: false,
    works: ['calves'],
    act: (k) => hackSquat(k, { feet: 0.1, calves: true }),
    setup: ['Shoulders under the pads, legs straight, balls of the feet on the edge of the plate.', 'Épaules sous les coussins, jambes tendues, avant des pieds sur le bord du plateau.'],
    go: ['Push the sled up with the ankles only.', 'Montez le chariot avec les chevilles seulement.'],
    back: heelsDown,
    wrong: [shortSteps, bouncing],
  }),
  new Move('hack-one-leg-calf-raise', {
    yaw: 58,
    path: false,
    near: 1,
    works: ['calves'],
    act: (k) => {
      const shot = hackSquat(k, { feet: 0.07, calves: true });
      const p = shot.pose;
      p.rightLeg = new Leg(p.leftLeg.ankle.mirrored.add(new V3(-0.03, 0.2, -0.16)), { knee: new V3(-0.05, 0.6, 1), follow: 105 });
      return shot;
    },
    setup: ['Shoulders under the pads, one foot on the edge, the other in the air.', "Épaules sous les coussins, un pied sur le bord, l'autre en l'air."],
    go: ['Push the sled up on one ankle.', 'Montez le chariot sur une seule cheville.'],
    back: heelsDown,
    wrong: [shortSteps, bouncing],
  }),
  new Move('narrow-hack-squat', {
    yaw: 58,
    lowerFirst: true,
    path: false,
    works: ['quads'],
    helps: ['glutes'],
    act: (k) => hackSquat(k, { feet: 0.075, knees: 0.1 }),
    setup: ['Back and hips flat on the pad, feet close together.', 'Dos et bassin plaqués, pieds serrés.'],
    go: ['Lower until the knees reach a right angle.', "Descendez jusqu'à l'angle droit des genoux."],
    back: standUp,
    wrong: [
      new Mistake(
        'heels',
        'feet',
        ['Heels lifting', 'Talons qui décollent'],
        ['Place the feet a little higher and push through the heels.', 'Placez les pieds un peu plus haut et poussez dans les talons.'],
      ),
      shallow,
    ],
  }),
  new Move('wide-leg-press', {
    yaw: 46,
    pitch: 14,
    lowerFirst: true,
    path: false,
    works: ['glutes', 'adductors'],
    helps: ['quads', 'hamstrings'],
    act: (k) => legPress(k, { feet: 0.27, knees: 0.95 }),
    setup: ['Feet wide and high on the plate, toes out.', 'Pieds écartés et hauts sur le plateau, pointes ouvertes.'],
    go: ['Lower with the knees opening towards the arms.', 'Descendez en ouvrant les genoux vers les bras.'],
    back: ['Push through the heels, without locking the knees.', 'Poussez dans les talons, sans verrouiller les genoux.'],
    wrong: [kneesCaving, shallow],
  }),
  new Move('one-leg-press', {
    yaw: 58,
    lowerFirst: true,
    path: false,
    near: 1,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: (k) => _oneLeg(legPress(k, { feet: 0.1, knees: 0.2 })),
    setup: ['One foot in the middle of the plate, the other on the floor.', 'Un pied au milieu du plateau, l’autre au sol.'],
    go: ['Lower until the knee reaches a right angle.', "Descendez jusqu'à l'angle droit du genou."],
    back: ['Push with the whole foot, hips flat on the seat.', 'Poussez avec tout le pied, bassin bien plaqué.'],
    wrong: [kneesCaving, shallow],
  }),
  new Move('one-leg-calf-press', {
    yaw: 62,
    path: false,
    near: 1,
    works: ['calves'],
    act: (k) => _oneLeg(legPress(k, { feet: 0.08, knees: 0.1, calves: true })),
    setup: ['Ball of one foot on the bottom edge of the plate, the other foot on the floor.', "L'avant d'un pied sur le bord bas du plateau, l'autre pied au sol."],
    go: ['Push the plate with one ankle.', 'Poussez le plateau avec une seule cheville.'],
    back: heelsDown,
    wrong: [bouncing, legsDropping],
  }),
  new Move('lying-machine-squat', {
    yaw: 60,
    pitch: 14,
    lowerFirst: true,
    path: false,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: (k) => _lyingSled(k),
    setup: ['Lie on the carriage, shoulders against the pads, feet on the plate.', 'Allongé sur le chariot, épaules contre les coussins, pieds sur le plateau.'],
    go: ['Bend the knees until they reach a right angle.', "Pliez les genoux jusqu'à l'angle droit."],
    back: ['Push the carriage back without locking the knees.', 'Repoussez le chariot sans verrouiller les genoux.'],
    wrong: [kneesCaving, shallow],
  }),
  new Move('lying-calf-press', {
    yaw: 60,
    pitch: 14,
    path: false,
    works: ['calves'],
    act: (k) => _lyingSled(k, { calves: true }),
    setup: ['Lie on the carriage, legs straight, balls of the feet on the edge.', 'Allongé sur le chariot, jambes tendues, avant des pieds sur le bord.'],
    go: ['Push the carriage away with the ankles.', 'Repoussez le chariot avec les chevilles.'],
    back: heelsDown,
    wrong: [bouncing, legsDropping],
  }),
];
