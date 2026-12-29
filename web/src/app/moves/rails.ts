import { benchPress } from './chest';
import { bentArms, bouncing, elbowsLeaving, folding, heaving, heelsDown, leaning, legsDropping, lowerSlowly, pushUp, shallow, shortSteps, standUp } from './faults';
import { Move, Shot, Take } from './move';
import { Arm, Leg, Pose, ankleHeight, gripLength } from './pose';
import { Gear, Paints } from './props';
import { archedBack, flaring, foot, halfPull, hang, kneesCaving, onToes, over, press, roundedBack, rushed, seated, standing, swinging, under } from './rig';
import { railRow, underBar } from './smith';
import { benchUnder, onBench, resting, smith } from './stations';
import { M3, V3, cos, lerp, part, rad, sin } from './space';

/** The body around a bar on rails at `z`, held in front of the shoulders. */
const _front = (y: number, lean: number, z: number, neck: number, round: number) => {
  const at = new V3(0, 0.235, 0.12);
  const off = new Pose({ hip: new V3(0, y, 0), lean, round }).chest.of(at).z;
  return new Pose({ hip: new V3(0, y, z - off), lean, round, neck });
};

/** Standing with the bar hanging at `z`; the hands go from there to `high`. */
const _lift = (k: Take, { z = 0.14, width = 0.25, high = 1.2, thumb = over, elbow = new V3(1, 0, -0.15) }: { z?: number; width?: number; high?: number; thumb?: V3; elbow?: V3 } = {}) => {
  const p = standing(k, { lean: 2 + k.by('swing', 18 - 36 * k.t) });
  p.legs = foot(0.13, 0);
  p.close = true;
  p.arms = new Arm(k.move(hang(p, width, z), new V3(width, high + k.by('elbows', 0.14), z)), { elbow, thumb });
  const g = new Gear().bar(p, k);
  smith(g, p.grip(1));
  return new Shot(p, g);
};

const _shrug = (k: Take, z: number) => {
  const p = standing(k, { shrug: k.at(-0.015, 0.09), lean: 3, neck: k.by('neck', 6) });
  p.legs = foot(0.12, 0);
  p.close = z > 0;
  p.arms = new Arm(hang(p, 0.29, z).add(new V3(0, k.by('elbows', 0.13 * k.t), 0)), { elbow: new V3(0.5, 0, z > 0 ? -1 : -0.4), thumb: over });
  const g = new Gear().bar(p, k);
  smith(g, p.grip(1));
  return new Shot(p, g);
};

/** Lying on the floor under the bar, the soles against it. */
const _pushing = (p: Pose, ankle: V3, knee: V3) => {
  p.legs = new Leg(ankle, { knee, toes: new V3(0.1, 0, -1), sole: V3.up });
  p.arms = new Arm(new V3(0.36, 0.04, 0.08), { elbow: new V3(1, 0.3, 0), thumb: over, hand: new V3(0, -0.05, 1), open: true });
  const bar = new V3(0, ankle.y + 0.105, ankle.z - 0.05);
  const g = new Gear().box(new V3(0, 0.008, -0.3), 0.72, 0.016, 1.3, Paints.pad, { round: 0.005 }).barbell(bar, { plates: [20], length: 1.76, inside: 0.6 });
  smith(g, bar, { post: bar.z - 0.5 });
  return new Shot(p, g);
};

export const railMoves = [
  new Move('smith-narrow-row', {
    yaw: 62,
    bar: true,
    works: ['lats', 'midBack'],
    helps: ['biceps', 'lowerBack'],
    act: (k) => railRow(k, { width: 0.16, high: 0.85, elbow: new V3(0.15, -0.2, -1) }),
    setup: ['Bend over, back flat, hands close together on the bar.', 'Buste penché, dos plat, mains rapprochées sur la barre.'],
    go: ['Pull the bar to the navel, elbows brushing the ribs.', 'Tirez la barre vers le nombril, coudes le long des côtes.'],
    back: lowerSlowly,
    wrong: [roundedBack, heaving],
  }),
  new Move('smith-underhand-row', {
    yaw: 62,
    bar: true,
    works: ['lats', 'midBack'],
    helps: ['biceps', 'lowerBack'],
    act: (k) => railRow(k, { width: 0.24, high: 0.87, lean: 48, thumb: under, elbow: new V3(0.15, -0.2, -1) }),
    setup: ['Bend over, back flat, palms facing forward on the bar.', "Buste penché, dos plat, paumes vers l'avant sur la barre."],
    go: ['Pull the bar to the belly and drive the elbows back.', "Tirez la barre vers le ventre en poussant les coudes vers l'arrière."],
    back: lowerSlowly,
    wrong: [roundedBack, heaving],
  }),
  new Move('smith-rear-delt-row', {
    yaw: 48,
    bar: true,
    works: ['rearDelt', 'midBack'],
    helps: ['traps', 'biceps'],
    act: (k) => railRow(k, { width: 0.4, high: 0.9, lean: 64, elbow: new V3(1, 0.1, -0.25) }),
    setup: ['Bend far over, back flat, wide grip, elbows pointing out.', "Buste presque à l'horizontale, dos plat, prise large, coudes ouverts."],
    go: ['Pull the bar towards the chest, elbows wide.', 'Tirez la barre vers la poitrine, coudes écartés.'],
    back: lowerSlowly,
    wrong: [roundedBack, heaving],
  }),
  new Move('smith-one-arm-row', {
    yaw: 62,
    bar: true,
    near: 1,
    works: ['lats', 'midBack'],
    helps: ['biceps', 'rearDelt'],
    act: (k) => {
      const p = new Pose({ hip: new V3(0, 0.865, -0.19), lean: 52 - k.by('swing', 30 * k.t), round: k.by('roundBack', 50), neck: -16, reach: k.at(0.02, -0.01) });
      p.legs = foot(0.16, 0, { kneeOut: 0.15 });
      p.leftArm = new Arm(k.move(hang(p, 0.14, 0.14), new V3(0.17, 0.87 + k.by('swing', 0.12), 0.14)), { elbow: p.chest.r.of(new V3(0.2, -0.2, -1)), thumb: over });
      p.rightArm = resting(new V3(-0.17, 0.62, 0.1));
      const bar = new V3(0, p.grip(1).y, p.grip(1).z);
      const g = new Gear().barbell(bar, { plates: k.plates!, length: 1.76, inside: 0.6 });
      smith(g, bar);
      return new Shot(p, g);
    },
    setup: ['Bend over, one hand near the middle of the bar, the other on the thigh.', "Buste penché, une main près du milieu de la barre, l'autre sur la cuisse."],
    go: ['Pull the bar up beside the belly without turning the shoulders.', 'Tirez la barre vers le ventre sans tourner les épaules.'],
    back: lowerSlowly,
    wrong: [roundedBack, heaving],
  }),
  new Move('smith-shrug', {
    yaw: 34,
    bar: true,
    works: ['traps'],
    helps: ['forearms'],
    act: (k) => _shrug(k, 0.14),
    setup: ['Stand tall, bar against the thighs, arms straight.', 'Debout, barre contre les cuisses, bras tendus.'],
    go: ['Lift the shoulders straight up to the ears.', 'Montez les épaules droit vers les oreilles.'],
    back: ['Lower slowly until the traps are stretched.', "Redescendez lentement jusqu'à étirer les trapèzes."],
    wrong: [bentArms, rushed],
  }),
  new Move('smith-back-shrug', {
    yaw: 142,
    bar: true,
    works: ['traps'],
    helps: ['forearms', 'midBack'],
    act: (k) => _shrug(k, -0.2),
    setup: ['Bar behind you, arms straight, palms facing back.', "Barre derrière vous, bras tendus, paumes vers l'arrière."],
    go: ['Lift the shoulders and draw them slightly back.', "Montez les épaules en les tirant un peu vers l'arrière."],
    back: ['Lower slowly until the traps are stretched.', "Redescendez lentement jusqu'à étirer les trapèzes."],
    wrong: [bentArms, rushed],
  }),
  new Move('smith-upright-row', {
    plates: [10],
    yaw: 26,
    bar: true,
    works: ['sideDelt', 'traps'],
    helps: ['biceps', 'frontDelt'],
    act: (k) => _lift(k, { width: 0.23, high: 1.25, z: 0.155, elbow: new V3(1, k.at(0, 0.3), -0.15) }),
    setup: ['Stand tall, bar against the thighs, hands at shoulder width.', "Debout, barre contre les cuisses, mains à largeur d'épaules."],
    go: ['Lead with the elbows until the bar reaches the chest.', "Montez les coudes d'abord, jusqu'à amener la barre à la poitrine."],
    back: lowerSlowly,
    wrong: [swinging, halfPull],
  }),
  new Move('smith-curl', {
    plates: [10],
    yaw: 44,
    bar: true,
    works: ['biceps'],
    helps: ['forearms'],
    act: (k) => _lift(k, { width: 0.24, high: 1.17, z: 0.185, thumb: under, elbow: new V3(0.2, -0.3, -1) }),
    setup: ['Stand close to the bar, palms facing forward.', "Debout près de la barre, paumes vers l'avant."],
    go: ['Curl the bar straight up along the body, elbows sliding back.', 'Montez la barre à la verticale le long du corps, coudes qui reculent.'],
    back: lowerSlowly,
    wrong: [swinging, halfPull],
  }),
  new Move('smith-behind-neck-press', {
    yaw: 146,
    pitch: 8,
    bar: true,
    works: ['sideDelt', 'frontDelt'],
    helps: ['triceps', 'traps'],
    act: (k) => {
      const p = seated(k, { y: 0.53, lean: 7, shrug: k.at(0, 0.03), feet: 0.22, footZ: 0.38, neck: 4 });
      const z = -0.13;
      p.arms = new Arm(k.move(new V3(0.42, 1.16, z), press(p, 0.38, z)), { elbow: new V3(0.6, -1, 0), thumb: over });
      const g = new Gear().stool(p.hip).bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Sit tall, bar just behind the head, wide grip.', 'Assis bien droit, barre juste derrière la tête, prise large.'],
    go: ['Press straight up until the arms are long.', "Poussez à la verticale jusqu'aux bras tendus."],
    back: ['Lower to ear height, no further.', "Redescendez à hauteur d'oreilles, pas plus bas."],
    wrong: [archedBack, halfPull],
  }),
  new Move('smith-standing-press', {
    yaw: 42,
    pitch: 5,
    bar: true,
    works: ['frontDelt', 'sideDelt'],
    helps: ['triceps', 'abs', 'traps'],
    act: (k) => {
      const p = standing(k, { lean: -2, shrug: k.at(0, 0.03) });
      p.legs = foot(0.14, 0, { kneeOut: 0.1 });
      p.arms = new Arm(k.move(new V3(0.32, 1.4, 0.15), press(p, 0.32, 0.15)), { elbow: new V3(0.4, -1, 0.3), thumb: over });
      const g = new Gear().bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Stand under the bar, hands just wider than the shoulders, belly tight.', 'Debout sous la barre, mains un peu plus larges que les épaules, ventre gainé.'],
    go: ['Press up past the face until the arms are straight.', "Poussez devant le visage jusqu'aux bras tendus."],
    back: ['Lower to the collarbones under control.', "Redescendez jusqu'aux clavicules en contrôlant."],
    wrong: [archedBack, halfPull],
  }),
  new Move('smith-reverse-grip-press', {
    yaw: 52,
    pitch: 16,
    lowerFirst: true,
    bar: true,
    works: ['chest', 'triceps'],
    helps: ['frontDelt'],
    act: (k) => benchPress(k, { rails: true, width: 0.27, touch: 0.27, thumb: under, elbow: new V3(0.1, -1, 0.5) }),
    setup: ['Lie down, palms facing your head, hands at shoulder width.', "Allongé, paumes vers la tête, mains à largeur d'épaules."],
    go: ['Lower to the bottom of the chest, elbows close.', 'Descendez vers le bas de la poitrine, coudes serrés.'],
    back: pushUp,
    wrong: [flaring, halfPull],
  }),
  new Move('smith-incline-reverse-grip-press', {
    yaw: 56,
    pitch: 12,
    lowerFirst: true,
    bar: true,
    works: ['chest', 'frontDelt'],
    helps: ['triceps'],
    act: (k) => benchPress(k, { rails: true, incline: 32, width: 0.27, touch: 0.33, thumb: under, elbow: new V3(0.1, -1, 0.5) }),
    setup: ['Bench at about 30 degrees, palms facing your head.', 'Banc à environ 30 degrés, paumes vers la tête.'],
    go: ['Lower to the middle of the chest, elbows close.', 'Descendez vers le milieu de la poitrine, coudes serrés.'],
    back: pushUp,
    wrong: [flaring, archedBack],
  }),
  new Move('smith-decline-reverse-grip-press', {
    yaw: 56,
    pitch: 14,
    lowerFirst: true,
    bar: true,
    works: ['chest'],
    helps: ['triceps', 'frontDelt'],
    act: (k) => benchPress(k, { rails: true, incline: -14, width: 0.27, touch: 0.26, thumb: under, elbow: new V3(0.1, -1, 0.5) }),
    setup: ['Legs hooked under the rollers, palms facing your head.', 'Jambes calées sous les boudins, paumes vers la tête.'],
    go: ['Lower to the bottom of the chest, elbows close.', 'Descendez vers le bas de la poitrine, coudes serrés.'],
    back: pushUp,
    wrong: [flaring, halfPull],
  }),
  new Move('smith-decline-close-grip-press', {
    yaw: 56,
    pitch: 14,
    lowerFirst: true,
    bar: true,
    works: ['triceps', 'chest'],
    helps: ['frontDelt'],
    act: (k) => benchPress(k, { rails: true, incline: -14, width: 0.2, touch: 0.27, elbow: new V3(0.12, -1, 0.7) }),
    setup: ['Legs hooked under the rollers, hands just inside the shoulders.', 'Jambes calées sous les boudins, mains un peu plus serrées que les épaules.'],
    go: ['Lower the bar with the elbows along the ribs.', 'Descendez la barre, coudes le long des côtes.'],
    back: pushUp,
    wrong: [flaring, halfPull],
  }),
  new Move('smith-wide-grip-press', {
    yaw: 48,
    pitch: 16,
    lowerFirst: true,
    bar: true,
    works: ['chest'],
    helps: ['frontDelt', 'triceps'],
    act: (k) => benchPress(k, { rails: true, width: 0.47, touch: 0.35 }),
    setup: ['Lie down, hands clearly wider than the shoulders, shoulder blades pinched.', 'Allongé, mains nettement plus larges que les épaules, omoplates serrées.'],
    go: ['Lower to the middle of the chest until it stretches.', "Descendez au milieu de la poitrine jusqu'à l'étirement."],
    back: pushUp,
    wrong: [flaring, halfPull],
  }),
  new Move('smith-wide-decline-press', {
    yaw: 52,
    pitch: 14,
    lowerFirst: true,
    bar: true,
    works: ['chest'],
    helps: ['frontDelt', 'triceps'],
    act: (k) => benchPress(k, { rails: true, incline: -14, width: 0.47, touch: 0.31 }),
    setup: ['Legs hooked under the rollers, very wide grip.', 'Jambes calées sous les boudins, prise très large.'],
    go: ['Lower to the bottom of the chest.', 'Descendez vers le bas de la poitrine.'],
    back: pushUp,
    wrong: [flaring, halfPull],
  }),
  new Move('smith-incline-shoulder-raise', {
    yaw: 60,
    pitch: 12,
    bar: true,
    works: ['chest', 'frontDelt'],
    helps: ['midBack'],
    act: (k) => {
      const base = onBench(k, 32);
      const p = new Pose({ hip: base.hip, lean: base.lean, reach: k.at(-0.035, 0.055), neck: k.by('neck', 20) });
      p.legs = base.leftLeg;
      const z = base.shoulder(1).z + 0.06;
      p.arms = new Arm(press(p, 0.33, z).sub(new V3(0, k.by('elbows', 0.12 * (1 - k.t)), 0)), { elbow: new V3(0.6, -1, 0), thumb: over });
      const g = new Gear();
      benchUnder(g, base, 32);
      g.bar(p, k);
      smith(g, p.grip(1), { post: p.grip(1).z - 0.5 });
      return new Shot(p, g);
    },
    setup: ['Lie on the incline bench, bar over the shoulders, arms straight.', 'Allongé sur le banc incliné, barre au-dessus des épaules, bras tendus.'],
    go: ['Push the bar a little higher by moving only the shoulder blades.', 'Poussez la barre un peu plus haut en bougeant seulement les omoplates.'],
    back: ['Let the shoulders sink back onto the bench.', 'Laissez les épaules redescendre sur le banc.'],
    wrong: [bentArms, rushed],
  }),
  new Move('smith-incline-triceps-extension', {
    plates: [10],
    yaw: 66,
    pitch: 12,
    lowerFirst: true,
    bar: true,
    works: ['triceps'],
    act: (k) => {
      const p = onBench(k, 32);
      const s = p.shoulder(1),
        z = s.z - 0.05;
      p.arms = new Arm(k.move(press(p, 0.2, z), new V3(0.2, s.y + 0.27, z)), { elbow: new V3(0.1 + k.by('flare', 1.6), 0.2, 1), thumb: over });
      const g = new Gear();
      benchUnder(g, p, 32);
      g.bar(p, k);
      smith(g, p.grip(1), { post: z - 0.5 });
      return new Shot(p, g);
    },
    setup: ['On the incline bench, bar over the forehead, narrow grip.', 'Sur le banc incliné, barre au-dessus du front, prise serrée.'],
    go: ['Bend the elbows and bring the bar down towards the forehead.', 'Pliez les coudes et descendez la barre vers le front.'],
    back: ['Straighten the arms, elbows pointing at the ceiling.', 'Tendez les bras, coudes pointés vers le plafond.'],
    wrong: [flaring, halfPull],
  }),
  new Move('smith-good-morning', {
    plates: [10],
    yaw: 74,
    lowerFirst: true,
    bar: true,
    path: false,
    works: ['hamstrings', 'glutes'],
    helps: ['lowerBack'],
    act: (k) => {
      const squat = k.by('swing', k.t);
      const p = underBar(k.at(0.935, 0.85) - 0.2 * squat, k.at(5, 60) - 26 * squat, -0.05, k.at(0, -20), { round: k.by('roundBack', 34 * k.t) });
      p.legs = foot(0.14, -0.07, { kneeOut: 0.12 });
      const g = new Gear().bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Light bar on the upper back, knees soft, back straight.', 'Barre légère sur le haut du dos, genoux souples, dos droit.'],
    go: ['Push the hips back and lean forward until the hamstrings stretch.', "Reculez les hanches et penchez le buste jusqu'à étirer les ischios."],
    back: ['Squeeze the glutes to stand up tall.', 'Serrez les fessiers pour vous redresser.'],
    wrong: [roundedBack, rushed],
  }),
  new Move('smith-chair-squat', {
    yaw: 62,
    lowerFirst: true,
    bar: true,
    path: false,
    works: ['quads'],
    helps: ['glutes'],
    act: (k) => {
      const p = underBar(k.at(0.84, 0.53), k.at(0, 2) + k.by('swing', 24 * k.t), -0.1, 0);
      p.legs = foot(0.14, 0.42, { kneeOut: 0.2, k });
      const g = new Gear().bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Bar on the upper back, feet far in front, back upright.', 'Barre sur le haut du dos, pieds loin devant, dos vertical.'],
    go: ['Go straight down as if sitting on a chair.', 'Descendez à la verticale, comme pour vous asseoir sur une chaise.'],
    back: standUp,
    wrong: [kneesCaving, folding],
  }),
  new Move('smith-front-squat', {
    yaw: 48,
    lowerFirst: true,
    bar: true,
    path: false,
    works: ['quads'],
    helps: ['glutes', 'abs', 'midBack'],
    act: (k) => {
      const p = _front(k.at(0.935, 0.5), k.at(2, 17), 0.1, k.at(0, -8), k.by('roundBack', 34 * k.t));
      p.legs = foot(0.17, 0.05, { out: 20, kneeOut: 0.46, k });
      const bar = p.chest.of(new V3(0, 0.235, 0.12));
      p.arms = new Arm(new V3(0.255, bar.y + 0.012, bar.z), { elbow: p.chest.r.of(new V3(0.05, -0.25, 1)), thumb: over });
      const g = new Gear().bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Bar on the front of the shoulders, elbows high.', "Barre sur l'avant des épaules, coudes hauts."],
    go: ['Go down between the hips, chest up.', 'Descendez entre les hanches, poitrine haute.'],
    back: standUp,
    wrong: [kneesCaving, roundedBack],
  }),
  new Move('smith-sumo-squat', {
    yaw: 34,
    lowerFirst: true,
    bar: true,
    path: false,
    works: ['glutes', 'adductors'],
    helps: ['quads', 'hamstrings'],
    act: (k) => {
      const p = underBar(k.at(0.89, 0.53), k.at(2, 14) + k.by('swing', 30 * k.t), -0.1, 0);
      p.legs = foot(0.36, 0.02, { out: 42, kneeOut: 1, k });
      const g = new Gear().bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Bar on the upper back, very wide stance, toes out.', 'Barre sur le haut du dos, pieds très écartés, pointes ouvertes.'],
    go: ['Sink straight down, knees over the toes.', "Descendez à la verticale, genoux dans l'axe des pieds."],
    back: standUp,
    wrong: [kneesCaving, folding],
  }),
  new Move('smith-hack-squat', {
    yaw: 104,
    bar: true,
    path: false,
    works: ['quads'],
    helps: ['glutes', 'forearms'],
    act: (k) => {
      const low = 1 - k.t;
      const p = new Pose({ hip: new V3(0, k.at(0.56, 0.94), k.at(-0.16, 0)), lean: k.at(24, 2) + k.by('swing', 26 * low), round: k.by('roundBack', 40 * low), neck: k.at(-8, 0) });
      p.legs = foot(0.15, 0.13, { kneeOut: 0.3 });
      p.arms = new Arm(hang(p, 0.27, -0.2), { elbow: new V3(0.6, 0, -1), thumb: over });
      const g = new Gear().bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Bar behind the legs, arms straight, feet slightly forward.', 'Barre derrière les jambes, bras tendus, pieds légèrement avancés.'],
    go: ['Push the floor away and stand up, bar close to the legs.', 'Poussez le sol pour vous relever, barre près des jambes.'],
    back: ['Sit back down slowly, chest up.', 'Redescendez lentement, poitrine haute.'],
    wrong: [folding, roundedBack],
  }),
  new Move('smith-deadlift', {
    yaw: 62,
    bar: true,
    works: ['glutes', 'hamstrings', 'lowerBack'],
    helps: ['quads', 'traps'],
    act: (k) => {
      const a = part(k.t, 0, 0.62),
        b = part(k.t, 0.25, 1);
      const low = 1 - (b * 0.88 + a * 0.12),
        round = k.by('roundBack', low);
      const p = standing(k, {
        hip: lerp(0.67, 0.945, a * 0.55 + b * 0.45) + 0.08 * round,
        z: lerp(-0.315, 0, a * 0.2 + b * 0.8),
        lean: 64 * low - 22 * round + k.by('swing', 16 * low),
        neck: lerp(-24, 0, b),
      });
      p.legs = foot(0.12, -0.01, { kneeOut: 0.12 });
      p.close = true;
      p.arms = new Arm(hang(p, 0.27, 0.105), { elbow: new V3(0.3, 0, -1), thumb: over });
      const g = new Gear().bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Bar against the shins, back flat, arms straight.', 'Barre contre les tibias, dos plat, bras tendus.'],
    go: ['Push with the legs, then bring the hips forward.', 'Poussez avec les jambes, puis avancez les hanches.'],
    back: ['Hips back first, then bend the knees.', "Reculez d'abord les hanches, puis pliez les genoux."],
    wrong: [roundedBack, rushed],
  }),
  new Move('smith-bulgarian-split-squat', {
    plates: [10],
    yaw: 62,
    lowerFirst: true,
    bar: true,
    path: false,
    near: 1,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: (k) => {
      const p = underBar(k.at(0.88, 0.55), k.at(4, 12) + k.by('swing', 28 * k.t), -0.1, -4);
      p.leftLeg = new Leg(new V3(0.1, ankleHeight, 0.24), { knee: new V3(0.12 + k.by('kneesIn', -0.75), 0, 1), toes: new V3(0.06, 0, 1) });
      p.rightLeg = new Leg(new V3(-0.1, 0.5, -0.6), { knee: new V3(-0.05, -0.8, 0.8), toes: new V3(0, -0.35, -1), sole: new V3(0, 1, -0.35) });
      const g = new Gear()
        .pad(new V3(-0.4, 0.43, -0.7), new V3(0.4, 0.43, -0.7), V3.up, { width: 0.28 })
        .rod(new V3(-0.3, 0.36, -0.7), new V3(-0.3, 0.03, -0.7), 0.025, Paints.frame)
        .rod(new V3(0.3, 0.36, -0.7), new V3(0.3, 0.03, -0.7), 0.025, Paints.frame)
        .bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Bar on the upper back, back foot on a bench behind you.', 'Barre sur le haut du dos, pied arrière posé sur un banc.'],
    go: ['Go straight down on the front leg.', 'Descendez à la verticale sur la jambe avant.'],
    back: ['Push through the front heel to come up.', 'Poussez dans le talon avant pour remonter.'],
    wrong: [kneesCaving, folding],
  }),
  new Move('smith-leg-press', {
    yaw: 66,
    pitch: 12,
    lowerFirst: true,
    path: false,
    works: ['quads', 'glutes'],
    helps: ['hamstrings'],
    act: (k) => {
      const tuck = k.by('roundBack', k.t);
      const p = new Pose({ hip: new V3(0, 0.142 + 0.07 * tuck, 0), lean: -90 - 14 * tuck, round: 26 * tuck, neck: 6 });
      return _pushing(p, new V3(0.12, k.at(0.955, 0.56), k.at(0.02, 0.04)), new V3(0.35, 0.3, -1));
    },
    setup: ['Lie under the bar, soles against it, safety stops set.', 'Allongé sous la barre, plantes de pieds contre elle, butées réglées.'],
    go: ['Bend the knees towards the chest, hips on the floor.', 'Pliez les genoux vers la poitrine, bassin au sol.'],
    back: ['Push the bar up without locking the knees.', 'Repoussez la barre sans verrouiller les genoux.'],
    wrong: [roundedBack, shallow],
  }),
  new Move('smith-hip-raise', {
    yaw: 66,
    pitch: 12,
    path: false,
    works: ['abs'],
    helps: ['obliques', 'glutes'],
    act: (k) => {
      const up = k.at(0, 0.13);
      const p = new Pose({ hip: new V3(0, 0.142 + up, 0), lean: -90 - 130 * up, round: k.at(0, 8), neck: 4 });
      const bend = k.by('lock', 0.16 * (1 - k.t));
      return _pushing(p, new V3(0.1, 0.142 + up + 0.845 - bend, 0.02), new V3(0.1, 0.2, -1));
    },
    setup: ['Lie under the bar, legs vertical, soles against it.', 'Allongé sous la barre, jambes à la verticale, pieds contre elle.'],
    go: ['Lift the hips off the floor and push the bar to the ceiling.', 'Décollez le bassin et poussez la barre vers le plafond.'],
    back: ['Lower the hips slowly, legs still straight.', 'Reposez le bassin lentement, jambes toujours tendues.'],
    wrong: [bouncing, legsDropping],
  }),
  new Move('smith-one-leg-calf-raise', {
    plates: [10],
    yaw: 136,
    bar: true,
    path: false,
    near: 1,
    works: ['calves'],
    act: (k) => {
      const leg = onToes(0.07, 0.06, k.at(-20, 38), { y: 0.125 });
      const bend = k.by('lock', 1) * (1 - k.t);
      const p = underBar(leg.ankle.y + 0.863 - 0.1 * bend, 2, -0.165, 0);
      p.leftLeg = new Leg(leg.ankle, { knee: new V3(0.05, 0, 1), toes: leg.toes, sole: leg.sole });
      p.rightLeg = new Leg(new V3(-0.1, leg.ankle.y + 0.16, -0.3), { knee: new V3(-0.05, 0, 1), follow: 115 });
      const g = new Gear().box(new V3(0, 0.0625, 0.11), 0.7, 0.125, 0.18, Paints.frame).bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Ball of one foot on a block, the other foot in the air.', "L'avant d'un pied sur une cale, l'autre pied en l'air."],
    go: ['Rise as high as you can on that foot.', 'Montez le plus haut possible sur ce pied.'],
    back: heelsDown,
    wrong: [shortSteps, bouncing],
  }),
  new Move('smith-seated-calf-raise', {
    yaw: 56,
    bar: true,
    path: false,
    works: ['calves'],
    act: (k) => {
      const leg = onToes(0.12, 0.5, k.at(-18, 34), { y: 0.115 });
      const p = seated(k, { y: 0.53, lean: 4, legs: false });
      p.legs = new Leg(leg.ankle, { knee: new V3(0, 1, 0.8), toes: leg.toes, sole: leg.sole });
      const knee = p.legFrames[0].knee;
      const bar = new V3(0, knee.y + 0.095, 0.36);
      p.arms = new Arm(new V3(0.3, bar.y, bar.z), { elbow: new V3(0.6, -0.4, -1), thumb: over });
      const g = new Gear()
        .stool(p.hip)
        .box(new V3(0, 0.0575, 0.53), 0.5, 0.115, 0.17, Paints.frame)
        .rod(bar.sub(new V3(0.22, 0, 0)), bar.add(new V3(0.22, 0, 0)), 0.045, Paints.pad)
        .bar(p, k);
      smith(g, bar, { post: -0.1 });
      return new Shot(p, g);
    },
    setup: ['Sit with the padded bar on the thighs, balls of the feet on a block.', 'Assis, barre avec mousse sur les cuisses, avant des pieds sur une cale.'],
    go: ['Push the heels up and squeeze the calves.', 'Montez les talons et contractez les mollets.'],
    back: heelsDown,
    wrong: [shortSteps, legsDropping],
  }),
  new Move('smith-toe-raise', {
    plates: [10],
    yaw: 60,
    bar: true,
    path: false,
    works: ['calves'],
    act: (k) => {
      const tip = M3.pitch(rad(k.at(20, -26)));
      const bend = k.by('lock', 0.1 * k.t);
      const p = underBar(0.205 + 0.863 - bend, 2, -0.14, 0);
      p.legs = new Leg(new V3(0.1, 0.205, 0.02), { knee: new V3(0.05, 0, 1), toes: tip.of(new V3(0.08, 0, 1)), sole: tip.of(new V3(0, -1, 0)) });
      const g = new Gear().box(new V3(0, 0.0575, -0.02), 0.7, 0.115, 0.16, Paints.frame).bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Heels on a block, toes hanging over the edge, light bar.', 'Talons sur une cale, pointes dans le vide, barre légère.'],
    go: ['Lift the toes as high as you can towards the shins.', 'Montez les pointes le plus haut possible vers les tibias.'],
    back: ['Let the toes sink slowly below the block.', 'Laissez descendre les pointes lentement sous la cale.'],
    wrong: [legsDropping, bouncing],
  }),
  new Move('smith-wrist-curl', {
    plates: [10],
    yaw: 48,
    pitch: 16,
    bar: true,
    path: false,
    works: ['forearms'],
    act: (k) => {
      const p = seated(k, { y: 0.53, lean: 34, neck: 8, feet: 0.15, footZ: 0.44 });
      const bend = rad(k.at(-42, 52)),
        lift = k.by('elbows', 0.14 * k.t);
      const hand = new V3(0, sin(bend), cos(bend));
      p.arms = new Arm(new V3(0.17, 0.655 + lift, 0.475).add(hand.mul(gripLength)), { elbow: new V3(0.25, -1, -0.7), thumb: under, hand });
      const g = new Gear().stool(p.hip).bar(p, k);
      smith(g, new V3(0, p.grip(1).y, 0.53), { post: 0.05 });
      return new Shot(p, g);
    },
    setup: ['Seated, forearms on the thighs, palms up, hands past the knees.', 'Assis, avant-bras sur les cuisses, paumes vers le haut, mains après les genoux.'],
    go: ['Roll the bar up by bending only the wrists.', 'Montez la barre en pliant seulement les poignets.'],
    back: ['Let the hands open slowly downwards.', 'Laissez les mains redescendre lentement.'],
    wrong: [elbowsLeaving, rushed],
  }),
  new Move('smith-behind-back-wrist-curl', {
    plates: [10],
    yaw: 138,
    bar: true,
    path: false,
    works: ['forearms'],
    act: (k) => {
      const p = standing(k, { lean: 2 + k.by('swing', 22 * k.t) });
      p.legs = foot(0.13, 0);
      const bend = rad(k.at(-5, 72));
      const hand = new V3(0, -cos(bend), -sin(bend));
      const wrist = new V3(0.25, p.shoulder(1).y - 0.525 + k.by('elbows', 0.12 * k.t), -0.14);
      p.arms = new Arm(wrist.add(hand.mul(gripLength)), { elbow: new V3(0.5, 0, -1), thumb: over, hand });
      const g = new Gear().bar(p, k);
      smith(g, new V3(0, p.grip(1).y, -0.19), { post: -0.65 });
      return new Shot(p, g);
    },
    setup: ['Stand with the bar behind you, palms facing back.', "Debout, barre derrière vous, paumes vers l'arrière."],
    go: ['Curl the wrists to roll the bar up.', 'Pliez les poignets pour enrouler la barre vers le haut.'],
    back: ['Let the bar roll back down to the fingers.', "Laissez la barre redescendre jusqu'aux doigts."],
    wrong: [bentArms, leaning],
  }),
];
