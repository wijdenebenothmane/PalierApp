import { benchFly, pulling } from './cables';
import { kneeling, mat } from './core';
import { bentArms, folding, heaving, leaning, letBack, letUp, lowerSlowly, openSlowly, throwing } from './faults';
import { Mistake, Move, Shot, Take } from './move';
import { Arm, Leg, Pose } from './pose';
import { Gear, Paints } from './props';
import { ahead, archedBack, flaring, foot, halfPull, hang, over, press, roundedBack, rushed, seated, shrugging, standing, stretched, swing } from './rig';
import { behind, benchUnder, handlebar, idle, onBench, pulldown, pulley, resting, rope, rowing, tall, tower } from './stations';
import { V3, cos, lerp, mix, rad, sin } from './space';

/** Lying between two low pulleys, pressing the handles up. */
const _benchPress = (k: Take, incline: number) => {
  const p = onBench(k, incline);
  const flare = k.by('flare', 1);
  const low = p.pelvis.of(new V3(0.42, 0.33 + 0.1 * flare, 0.135));
  p.arms = new Arm(k.move(low, press(p, 0.16, p.shoulder(1).z + 0.02)), { elbow: mix(new V3(0.25, -1, 0.15), new V3(0.7, -1, -0.75), flare), thumb: over });
  const g = new Gear().grab(p, 1).grab(p, -1);
  benchUnder(g, p, incline);
  tower(g, p.grip(1), new V3(0.85, 0.16, -0.36));
  tower(g, p.grip(-1), new V3(-0.85, 0.16, -0.36));
  return new Shot(p, g);
};

/** One foot in front of the other, the back to the pulleys. */
const _stride = (k: Take, turn: number) => {
  const p = standing(k, { hip: 0.915, z: 0.02, lean: 8 + k.by('swing', 24 * k.t), neck: -6, turn });
  p.leftLeg = foot(0.1, -0.24, { out: 16 });
  p.rightLeg = foot(0.1, 0.26, { out: 6 }).mirrored;
  return p;
};

/** Bent over, the left hand working and the right one on the thigh. */
const _stooped = (k: Take, lean: number) => {
  const p = new Pose({ hip: new V3(0, 0.865, -0.19), lean: lean - k.by('swing', 28 * k.t), round: k.by('roundBack', 46), neck: -16 });
  p.legs = foot(0.16, 0, { kneeOut: 0.15 });
  p.rightArm = resting(new V3(-0.17, 0.6, 0.08));
  return p;
};

const _bouncy = new Mistake(
  'elbows',
  'elbows',
  ['Bending the elbows', 'Plier les coudes'],
  ['It turns the fly into a press. Keep the elbows almost straight.', "L'écarté devient un développé. Gardez les coudes presque tendus."],
);

export const wireMoves = [
  new Move('rope-pulldown', {
    yaw: 142,
    works: ['lats'],
    helps: ['biceps', 'midBack', 'rearDelt'],
    act: (k) => {
      const p = pulling(k);
      p.arms = new Arm(k.move(press(p, 0.06, 0.14), new V3(0.19, 0.93, 0.13 - k.by('swing', 0.12))), { elbow: new V3(0.35, -1, k.at(0.2, -0.3)), thumb: new V3(0, k.at(0.4, 1), -1) });
      const link = p
        .grip(1)
        .add(p.grip(-1))
        .mul(0.5)
        .add(new V3(0, k.at(0.1, 0.17), 0));
      const g = new Gear();
      rope(g, p, link);
      pulldown(g, k, p, link);
      return new Shot(p, g);
    },
    setup: ['Thighs under the roller, one end of the rope in each hand.', 'Cuisses sous le boudin, une extrémité de la corde dans chaque main.'],
    go: ['Pull to the chest and spread the ends apart.', 'Tirez vers la poitrine en écartant les extrémités.'],
    back: letUp,
    wrong: [throwing, halfPull],
  }),
  new Move('behind-neck-pulldown', {
    yaw: 146,
    works: ['lats'],
    helps: ['midBack', 'rearDelt', 'biceps'],
    act: (k) => {
      const p = seated(k, { lean: k.at(8, 15) + k.by('swing', 14 * k.t), shrug: k.at(0.035, -0.005), neck: k.at(4, 14) });
      p.arms = new Arm(k.move(press(p, 0.42, 0.03), new V3(0.42, 1.09, -0.1)), { elbow: new V3(0.4, -1, 0.1), thumb: over });
      const g = new Gear();
      pulldown(g, k, p, handlebar(g, p, 0.5));
      return new Shot(p, g);
    },
    setup: ['Wide grip, trunk leaning slightly forward, head down a little.', 'Prise large, buste légèrement penché en avant, tête un peu baissée.'],
    go: ['Bring the bar behind the head, to ear height.', "Amenez la barre derrière la tête, à hauteur d'oreilles."],
    back: letUp,
    wrong: [folding, halfPull],
  }),
  new Move('cross-cable-pulldown', {
    yaw: 152,
    works: ['lats'],
    helps: ['midBack', 'biceps'],
    act: (k) => {
      const p = seated(k, { lean: k.at(2, -6) - k.by('swing', 24 * k.t), shrug: k.at(0.03, -0.012), neck: -4 });
      p.arms = new Arm(k.move(p.shoulder(1).add(new V3(0.36, 0.48, 0.1)), new V3(0.31, 0.83, 0.04 - k.by('swing', 0.1))), { elbow: new V3(0.35, -1, -0.3), thumb: behind });
      const g = new Gear().stool(p.hip).grab(p, 1).grab(p, -1);
      tower(g, p.grip(1), new V3(1.05, 1.95, 0.24));
      tower(g, p.grip(-1), new V3(-1.05, 1.95, 0.24));
      return new Shot(p, g);
    },
    setup: ['Sit between two high pulleys, one handle in each hand.', 'Assis entre deux poulies hautes, une poignée dans chaque main.'],
    go: ['Drive both elbows down to the ribs.', 'Ramenez les deux coudes contre les côtes.'],
    back: letUp,
    wrong: [throwing, halfPull],
  }),
  new Move('rope-straight-arm-pulldown', {
    yaw: 108,
    works: ['lats'],
    helps: ['triceps', 'abs'],
    act: (k) => {
      const p = standing(k, { hip: 0.925, z: -0.12, lean: k.at(34, 18) + k.by('swing', k.at(4, 26)), neck: -12 });
      p.legs = foot(0.12, -0.05, { kneeOut: 0.1 });
      const a = k.at(128, 8);
      p.arms = stretched(p, swing(a, k.at(-8, 3)), { elbow: new V3(0.7, k.at(-0.7, 0), k.at(-0.2, -1)), thumb: swing(a + 70), length: k.flaw === 'elbows' ? 0.42 : 0.614 });
      const mid = p.grip(1).add(p.grip(-1)).mul(0.5);
      const link = mid.add(new V3(0, 2.02, 0.72).sub(mid).unit.mul(k.at(0.12, 0.17)));
      const g = new Gear();
      rope(g, p, link);
      tall(g, k, link, { z: 0.72 });
      return new Shot(p, g);
    },
    setup: ['Lean forward, arms long, the rope at head height.', 'Buste penché, bras longs, corde à hauteur de tête.'],
    go: ['Sweep the rope down to the thighs and spread the ends.', 'Ramenez la corde vers les cuisses en écartant les extrémités.'],
    back: letUp,
    wrong: [bentArms, leaning],
  }),
  new Move('incline-cable-pullover', {
    yaw: 72,
    pitch: 12,
    works: ['lats'],
    helps: ['triceps', 'chest'],
    act: (k) => {
      const p = onBench(k, 32);
      const a = k.at(168, 48);
      p.arms = new Arm(p.shoulder(1).add(p.chest.r.of(swing(a, -3)).mul(k.flaw === 'elbows' ? 0.42 : 0.612)), { elbow: p.chest.r.of(new V3(0.6, 0, -1)), thumb: over });
      const g = new Gear();
      const bar = handlebar(g, p, 0.27);
      benchUnder(g, p, 32);
      tall(g, k, bar, { z: -1.32, y: 1.75 });
      return new Shot(p, g);
    },
    setup: ['Lie on the incline bench, pulley behind the head, arms long.', 'Allongé sur le banc incliné, poulie derrière la tête, bras longs.'],
    go: ['Bring the bar over in a wide arc, down to the thighs.', 'Amenez la barre en grand arc de cercle vers les cuisses.'],
    back: letUp,
    wrong: [bentArms, archedBack],
  }),
  new Move('lying-cable-pullover', {
    yaw: 72,
    pitch: 14,
    works: ['lats'],
    helps: ['chest', 'triceps'],
    act: (k) => {
      const p = onBench(k, 0);
      const a = k.at(166, 84);
      p.arms = new Arm(p.shoulder(1).add(p.chest.r.of(swing(a, -4)).mul(k.flaw === 'elbows' ? 0.42 : 0.612)), { elbow: p.chest.r.of(new V3(0.6, 0, -1)), thumb: p.chest.r.of(swing(a + 70)) });
      const mid = p.grip(1).add(p.grip(-1)).mul(0.5);
      const link = mid.add(new V3(0, 0.75, -1.45).sub(mid).unit.mul(0.15));
      const g = new Gear();
      rope(g, p, link);
      benchUnder(g, p, 0);
      pulley(g, k, link, { y: 0.75, z: -1.5 });
      return new Shot(p, g);
    },
    setup: ['Lie with the pulley behind the head, the rope over the head.', 'Allongé, poulie derrière la tête, corde au-dessus de la tête.'],
    go: ['Bring the rope over the chest with long arms.', 'Ramenez la corde au-dessus de la poitrine, bras longs.'],
    back: letBack,
    wrong: [bentArms, archedBack],
  }),
  new Move('rope-cable-row', {
    yaw: 122,
    works: ['midBack', 'lats'],
    helps: ['biceps', 'rearDelt'],
    act: (k) => {
      const p = seated(k, { y: 0.45, legs: false, lean: k.at(12, -4) + k.by('swing', k.at(26, -26)), round: k.at(8, -4), reach: k.at(0.04, -0.02), neck: k.at(-8, 0) });
      p.legs = new Leg(new V3(0.13, 0.36, 0.77), { knee: new V3(0.12, 1, 0.3), toes: new V3(0.1, 1, 0.15), sole: new V3(0, -0.2, 1) });
      p.arms = new Arm(k.move(new V3(0.06, 0.8, 0.74 + k.by('swing', 0.1)), new V3(0.2, 0.74, 0.2 - k.by('swing', 0.14))), { elbow: new V3(0.5, -0.5, -1), thumb: new V3(0, 1, 0.2) });
      const link = p
        .grip(1)
        .add(p.grip(-1))
        .mul(0.5)
        .add(new V3(0, 0, k.at(0.11, 0.17)));
      const g = new Gear();
      rope(g, p, link);
      rowing(g, k, link);
      return new Shot(p, g);
    },
    setup: ['Sit with the knees soft, one end of the rope in each hand.', 'Assis, genoux souples, une extrémité de la corde dans chaque main.'],
    go: ['Pull to the ribs and spread the rope.', 'Tirez vers les côtes en écartant la corde.'],
    back: letBack,
    wrong: [roundedBack, heaving],
  }),
  new Move('cable-floor-row', {
    yaw: 118,
    pitch: 12,
    works: ['midBack', 'lats'],
    helps: ['biceps', 'rearDelt'],
    act: (k) => {
      const p = seated(k, { y: 0.12, legs: false, lean: k.at(12, -4) + k.by('swing', k.at(22, -24)), round: k.at(8, -2), reach: k.at(0.04, -0.02), neck: k.at(-8, 0) });
      p.legs = new Leg(new V3(0.17, 0.09, 0.8), { knee: new V3(0.15, 1, 0.2), toes: new V3(0.12, 1, 0.15), sole: new V3(0, -0.2, 1) });
      p.arms = new Arm(k.move(new V3(0.34, 0.5, 0.72 + k.by('swing', 0.08)), new V3(0.34, 0.46, 0.2 - k.by('swing', 0.12))), { elbow: new V3(1, -0.2, k.at(-0.2, -1)), thumb: over });
      const g = new Gear();
      const bar = handlebar(g, p, 0.46);
      mat(g, -0.3, 0.95);
      pulley(g, k, bar, { y: 0.34, z: 1.15 });
      return new Shot(p, g);
    },
    setup: ['Sit on the floor facing the low pulley, wide grip.', 'Assis au sol face à la poulie basse, prise large.'],
    go: ['Pull the bar to the belly, chest proud.', 'Tirez la barre vers le ventre, poitrine sortie.'],
    back: letBack,
    wrong: [roundedBack, heaving],
  }),
  new Move('kneeling-cable-high-row', {
    yaw: 122,
    works: ['midBack', 'lats'],
    helps: ['rearDelt', 'biceps'],
    act: (k) => {
      const p = kneeling(-3, { lean: k.at(10, 2) - k.by('swing', 24 * k.t), neck: -6 });
      p.arms = new Arm(k.move(p.shoulder(1).add(new V3(-0.12, 0.33, 0.5)), new V3(0.21, 0.88, 0.14 - k.by('swing', 0.1))), { elbow: new V3(0.5, -0.8, -0.8), thumb: new V3(0, 1, k.at(-0.6, 0.2)) });
      const mid = p.grip(1).add(p.grip(-1)).mul(0.5);
      const link = mid.add(new V3(0, 1.75, 1.05).sub(mid).unit.mul(k.at(0.11, 0.17)));
      const g = new Gear();
      mat(g, -0.6, 0.3);
      rope(g, p, link);
      tall(g, k, link, { z: 1.05, y: 1.75 });
      return new Shot(p, g);
    },
    setup: ['Kneel facing the high pulley, arms long in front.', 'À genoux face à la poulie haute, bras longs devant vous.'],
    go: ['Pull the elbows down and back.', "Tirez les coudes vers le bas et l'arrière."],
    back: letUp,
    wrong: [throwing, halfPull],
  }),
  new Move('one-arm-kneeling-cable-row', {
    yaw: 122,
    near: 1,
    works: ['lats', 'midBack'],
    helps: ['rearDelt', 'biceps'],
    act: (k) => {
      const p = kneeling(-3, { lean: k.at(10, 2) - k.by('swing', 24 * k.t), neck: -6 });
      p.leftArm = new Arm(k.move(p.shoulder(1).add(new V3(-0.06, 0.33, 0.5)), new V3(0.23, 0.86, 0.12 - k.by('swing', 0.1))), {
        elbow: new V3(0.35, -0.8, -0.8),
        thumb: new V3(0, 1, k.at(-0.6, 0.2)),
      });
      p.rightArm = resting(new V3(-0.15, 0.42, 0.12));
      const link = p.grip(1).add(new V3(0, 1.75, 1.05).sub(p.grip(1)).unit.mul(0.1));
      const g = new Gear().grab(p, 1).rod(p.grip(1), link, 0.01, Paints.steel);
      mat(g, -0.6, 0.3);
      tall(g, k, link, { z: 1.05, y: 1.75 });
      return new Shot(p, g);
    },
    setup: ['Kneel facing the high pulley, one handle, back straight.', 'À genoux face à la poulie haute, une seule poignée, dos droit.'],
    go: ['Pull the elbow down to the ribs without turning.', 'Tirez le coude vers les côtes sans tourner le buste.'],
    back: letUp,
    wrong: [throwing, halfPull],
  }),
  new Move('incline-cable-row', {
    yaw: 112,
    works: ['midBack', 'lats'],
    helps: ['rearDelt', 'biceps'],
    act: (k) => {
      const lean = 48;
      const base = new Pose({ hip: new V3(0, 0.66, -0.2), lean });
      const p = new Pose({ hip: base.hip, lean: lean - k.by('swing', 24 * k.t), reach: k.at(0.035, -0.02), neck: -14 });
      p.legs = foot(0.2, -0.44, { kneeOut: 0.3 });
      p.arms = new Arm(k.move(hang(p, 0.2, 0.42), new V3(0.26, 0.8, 0.08)), { elbow: new V3(0.5, 0.2, -1), thumb: over });
      const g = new Gear();
      const bar = handlebar(g, p, 0.3);
      g.pad(base.pelvis.of(new V3(0, 0.02, 0.135)), base.pelvis.of(new V3(0, 0.46, 0.135)), base.pelvis.r.z.neg, { width: 0.26 })
        .rod(base.pelvis.of(new V3(0, 0.36, 0.2)), new V3(0, 0.03, 0.34), 0.026, Paints.frame)
        .rod(base.pelvis.of(new V3(0, 0.08, 0.2)), new V3(0, 0.03, -0.1), 0.026, Paints.frame)
        .rod(new V3(0, 0.04, -0.3), new V3(0, 0.04, 0.4), 0.026, Paints.frame)
        .box(new V3(0, 0.025, -0.28), 0.4, 0.05, 0.07, Paints.frame)
        .box(new V3(0, 0.025, 0.38), 0.4, 0.05, 0.07, Paints.frame);
      pulley(g, k, bar, { y: 0.16, z: 1.05 });
      return new Shot(p, g);
    },
    setup: ['Chest against an incline bench, facing the low pulley.', 'Poitrine contre un banc incliné, face à la poulie basse.'],
    go: ['Pull the bar to the bench, elbows back.', "Tirez la barre vers le banc, coudes vers l'arrière."],
    back: lowerSlowly,
    wrong: [heaving, halfPull],
  }),
  new Move('one-arm-bent-cable-row', {
    yaw: 70,
    near: 1,
    works: ['lats', 'midBack'],
    helps: ['biceps', 'rearDelt'],
    act: (k) => {
      const p = _stooped(k, 52);
      p.leftArm = new Arm(k.move(new V3(0.2, 0.68, 0.46), new V3(0.23, 0.92, 0.02)), { elbow: p.chest.r.of(new V3(0.3, -0.3, -1)), thumb: ahead });
      const link = p.grip(1).add(new V3(0, -0.05, 0.09));
      const g = new Gear().grab(p, 1).rod(p.grip(1), link, 0.01, Paints.steel);
      pulley(g, k, link, { z: 1 });
      return new Shot(p, g);
    },
    setup: ['Bend over facing the low pulley, one hand on the thigh.', 'Buste penché face à la poulie basse, une main sur la cuisse.'],
    go: ['Pull the handle to the hip.', 'Tirez la poignée vers la hanche.'],
    back: letBack,
    wrong: [roundedBack, heaving],
  }),
  new Move('cable-squat-row', {
    yaw: 118,
    works: ['midBack', 'quads'],
    helps: ['glutes', 'lats', 'biceps'],
    act: (k) => {
      const low = 1 - k.t;
      const p = new Pose({ hip: new V3(0, k.at(0.5, 0.93), k.at(-0.26, -0.08)), lean: k.at(24, 0) - k.by('swing', 26 * k.t), round: k.by('roundBack', 44 * low), neck: k.at(-10, 0) });
      p.legs = foot(0.17, 0, { out: 18, kneeOut: 0.35 });
      p.arms = new Arm(k.move(p.shoulder(1).add(new V3(-0.13, 0, 0.58)), p.shoulder(1).add(new V3(0.03, -0.27, 0.13))), { elbow: new V3(0.4, -0.6, -1), thumb: new V3(0, 1, 0.1) });
      const link = p
        .grip(1)
        .add(p.grip(-1))
        .mul(0.5)
        .add(new V3(0, 0, k.at(0.1, 0.17)));
      const g = new Gear();
      rope(g, p, link);
      pulley(g, k, link, { y: 0.95, z: 1.1 });
      return new Shot(p, g);
    },
    setup: ['Hold the rope with long arms and sit into a squat.', 'Tenez la corde bras longs et descendez en squat.'],
    go: ['Stand up and pull the rope to the ribs.', 'Remontez en tirant la corde vers les côtes.'],
    back: ['Let the arms go, then sit back down.', 'Tendez les bras, puis redescendez en squat.'],
    wrong: [roundedBack, throwing],
  }),
  new Move('cable-twist-row', {
    yaw: 112,
    near: 1,
    works: ['midBack', 'obliques'],
    helps: ['lats', 'rearDelt', 'biceps'],
    act: (k) => {
      const p = standing(k, { hip: 0.92, turn: k.at(-24, 30), lean: 4 + k.by('swing', 24 - 44 * k.t) });
      p.legs = foot(0.18, 0, { kneeOut: 0.2 });
      p.leftArm = new Arm(k.move(p.shoulder(1).add(new V3(-0.06, -0.16, 0.57)), p.shoulder(1).add(new V3(0.04, -0.24, 0.1))), { elbow: new V3(0.35, -0.5, -1), thumb: V3.up });
      p.rightArm = idle(p, -1);
      const link = p.grip(1).add(new V3(0, 0, 0.1));
      const g = new Gear().grab(p, 1).rod(p.grip(1), link, 0.01, Paints.steel);
      pulley(g, k, link, { y: 1.05, z: 1.15 });
      return new Shot(p, g);
    },
    setup: ['Stand facing the pulley, one handle at chest height.', 'Debout face à la poulie, une poignée à hauteur de poitrine.'],
    go: ['Pull and turn the chest towards the working side.', 'Tirez en tournant le buste du côté qui travaille.'],
    back: letBack,
    wrong: [leaning, rushed],
  }),
  new Move('kayak-cable-row', {
    yaw: 128,
    works: ['lats'],
    helps: ['obliques', 'rearDelt', 'triceps'],
    act: (k) => {
      const p = seated(k, { y: 0.53, lean: k.at(12, 6) - k.by('swing', 24 * k.t), feet: 0.2, footZ: 0.42 });
      p.leftArm = new Arm(k.move(new V3(0.24, 1.22, 0.55), new V3(0.4, 0.62, 0.02)), { elbow: new V3(0.8, 0, -0.8), thumb: over });
      p.rightArm = new Arm(k.move(new V3(-0.24, 1.22, 0.55), new V3(0.02, 0.86, 0.34)), { elbow: new V3(-0.9, -0.5, -0.4), thumb: over });
      const a = p.grip(1),
        b = p.grip(-1);
      const mid = a.add(b).mul(0.5),
        way = a.sub(b).unit;
      const g = new Gear().stool(p.hip).rod(mid.sub(way.mul(0.38)), mid.add(way.mul(0.38)), 0.015, Paints.steel);
      tall(g, k, mid, { z: 1.05 });
      return new Shot(p, g);
    },
    setup: ['Sit facing the high pulley, bar in both hands like a paddle.', 'Assis face à la poulie haute, barre dans les mains comme une pagaie.'],
    go: ['Paddle down beside one hip. Change sides every rep.', "Pagayez vers le bas le long d'une hanche. Changez de côté à chaque fois."],
    back: letUp,
    wrong: [throwing, rushed],
  }),
  new Move('cable-shrug', {
    yaw: 38,
    works: ['traps'],
    helps: ['forearms'],
    act: (k) => {
      const p = standing(k, { shrug: k.at(-0.015, 0.09), lean: 1, neck: k.by('neck', 6) });
      p.legs = foot(0.12, 0);
      p.close = true;
      p.arms = new Arm(hang(p, 0.25, 0.15).add(new V3(0, k.by('elbows', 0.13 * k.t), 0)), { elbow: new V3(0.5, 0, -1), thumb: over });
      const g = new Gear();
      pulley(g, k, handlebar(g, p, 0.34), { z: 0.55 });
      return new Shot(p, g);
    },
    setup: ['Stand close to the low pulley, bar against the thighs.', 'Debout près de la poulie basse, barre contre les cuisses.'],
    go: ['Lift the shoulders straight up to the ears.', 'Montez les épaules droit vers les oreilles.'],
    back: ['Lower slowly until the traps are stretched.', "Redescendez lentement jusqu'à étirer les trapèzes."],
    wrong: [bentArms, rushed],
  }),
  new Move('cable-bench-press', {
    yaw: 48,
    pitch: 16,
    works: ['chest'],
    helps: ['triceps', 'frontDelt'],
    act: (k) => _benchPress(k, 0),
    setup: ['Bench between two low pulleys, handles beside the chest.', 'Banc entre deux poulies basses, poignées de chaque côté de la poitrine.'],
    go: ['Press up and bring the hands together.', 'Poussez vers le haut en rapprochant les mains.'],
    back: openSlowly,
    wrong: [flaring, halfPull],
  }),
  new Move('cable-incline-press', {
    yaw: 52,
    pitch: 12,
    works: ['chest', 'frontDelt'],
    helps: ['triceps'],
    act: (k) => _benchPress(k, 32),
    setup: ['Incline bench between two low pulleys.', 'Banc incliné entre deux poulies basses.'],
    go: ['Press up over the shoulders, hands coming together.', 'Poussez au-dessus des épaules en rapprochant les mains.'],
    back: openSlowly,
    wrong: [flaring, archedBack],
  }),
  new Move('cable-decline-press', {
    yaw: 52,
    pitch: 14,
    works: ['chest'],
    helps: ['triceps', 'frontDelt'],
    act: (k) => _benchPress(k, -14),
    setup: ['Decline bench between two low pulleys, legs hooked.', 'Banc décliné entre deux poulies basses, jambes calées.'],
    go: ['Press up over the bottom of the chest.', 'Poussez au-dessus du bas de la poitrine.'],
    back: openSlowly,
    wrong: [flaring, halfPull],
  }),
  new Move('one-arm-cable-press', {
    yaw: 44,
    near: 1,
    works: ['chest'],
    helps: ['triceps', 'frontDelt', 'obliques'],
    act: (k) => {
      const p = _stride(k, k.at(6, -10));
      const s = p.shoulder(1);
      p.leftArm = new Arm(k.move(s.add(new V3(0.15, -0.1, 0.12)), s.add(new V3(-0.1, -0.02, 0.59))), { elbow: mix(new V3(0.6, -0.6, -1), new V3(1, 0.6, -0.4), k.by('flare', 1)), thumb: over });
      p.rightArm = idle(p, -1);
      const g = new Gear().grab(p, 1);
      tower(g, p.grip(1), new V3(0.55, 1.25, -0.7));
      return new Shot(p, g);
    },
    setup: ['Back to the pulley, one handle at chest height, opposite foot forward.', 'Dos à la poulie, une poignée à hauteur de poitrine, pied opposé devant.'],
    go: ['Push straight ahead without letting the trunk spin.', 'Poussez droit devant sans laisser le buste partir en rotation.'],
    back: openSlowly,
    wrong: [flaring, leaning],
  }),
  new Move('seated-cable-press', {
    yaw: 46,
    works: ['chest'],
    helps: ['triceps', 'frontDelt'],
    act: (k) => {
      const p = seated(k, { y: 0.53, lean: -8, reach: k.at(-0.02, 0.02), feet: 0.22, footZ: 0.4 });
      const flare = k.by('flare', 1);
      p.arms = new Arm(k.move(new V3(0.37, 0.88 + 0.09 * flare, 0.12), new V3(0.14, 0.92, 0.55)), { elbow: mix(new V3(0.55, -0.55, -1), new V3(1, 0.55, -0.6), flare), thumb: over });
      const g = new Gear()
        .stool(p.hip, { back: 0.14 })
        .backrest(seated(new Take(0), { y: 0.53, lean: -8 }), { from: 0.03, to: 0.56 })
        .rod(new V3(0, 0.8, -0.22), new V3(0, 0.05, -0.34), 0.024, Paints.frame)
        .box(new V3(0, 0.025, -0.34), 0.46, 0.05, 0.07, Paints.frame)
        .grab(p, 1)
        .grab(p, -1);
      tower(g, p.grip(1), new V3(0.7, 0.85, -0.6));
      tower(g, p.grip(-1), new V3(-0.7, 0.85, -0.6));
      return new Shot(p, g);
    },
    setup: ['Seat between two pulleys behind you, handles at chest height.', 'Siège entre deux poulies derrière vous, poignées à hauteur de poitrine.'],
    go: ['Push forward and bring the hands together.', 'Poussez vers l’avant en rapprochant les mains.'],
    back: openSlowly,
    wrong: [flaring, shrugging],
  }),
  new Move('lying-cable-fly', {
    yaw: 40,
    pitch: 18,
    works: ['chest'],
    helps: ['frontDelt'],
    act: (k) => benchFly(k, 0),
    setup: ['Flat bench between two low pulleys, arms open, elbows soft.', 'Banc plat entre deux poulies basses, bras ouverts, coudes souples.'],
    go: ['Close the arms over the chest as if hugging a tree.', 'Refermez les bras au-dessus de la poitrine, comme pour enlacer un arbre.'],
    back: openSlowly,
    wrong: [_bouncy, new Mistake('sag', 'shoulders', ['Opening too far', 'Ouvrir trop bas'], ['Stop when the hands are level with the chest.', 'Arrêtez quand les mains sont à hauteur de poitrine.'])],
  }),
  new Move('decline-cable-fly', {
    yaw: 40,
    pitch: 16,
    works: ['chest'],
    helps: ['frontDelt'],
    act: (k) => benchFly(k, -14),
    setup: ['Decline bench between two low pulleys, legs hooked.', 'Banc décliné entre deux poulies basses, jambes calées.'],
    go: ['Close the arms over the bottom of the chest.', 'Refermez les bras au-dessus du bas de la poitrine.'],
    back: openSlowly,
    wrong: [_bouncy, new Mistake('sag', 'shoulders', ['Opening too far', 'Ouvrir trop bas'], ['Stop when the hands are level with the chest.', 'Arrêtez quand les mains sont à hauteur de poitrine.'])],
  }),
  new Move('one-arm-cable-fly', {
    yaw: 30,
    near: 1,
    works: ['chest'],
    helps: ['frontDelt'],
    act: (k) => {
      const p = _stride(k, 0);
      const a = rad(k.at(6, 98)),
        bent = k.by('elbows', 1);
      p.leftArm = new Arm(p.shoulder(1).add(new V3(cos(a), k.at(-0.02, -0.1), sin(a)).unit.mul(lerp(0.604, 0.41, bent))), {
        elbow: bent > 0 ? new V3(0.6, -0.4, -1) : new V3(sin(a), 0.35, -cos(a) * 0.9),
        thumb: new V3(0, k.at(0.9, 0.5), k.at(0.4, 1)),
      });
      p.rightArm = idle(p, -1);
      const g = new Gear().grab(p, 1);
      tower(g, p.grip(1), new V3(0.98, 1.36, -0.1));
      return new Shot(p, g);
    },
    setup: ['Side to the pulley, one arm open at chest height.', 'Poulie sur le côté, un bras ouvert à hauteur de poitrine.'],
    go: ['Bring the hand in front of the chest in a wide arc.', 'Amenez la main devant la poitrine en grand arc de cercle.'],
    back: openSlowly,
    wrong: [_bouncy, leaning],
  }),
  new Move('cable-rear-delt-row', {
    yaw: 142,
    works: ['rearDelt', 'midBack'],
    helps: ['traps', 'biceps'],
    act: (k) => {
      const p = standing(k, { hip: 0.93, z: -0.06, lean: 2 - k.by('swing', 22 * k.t), reach: k.at(0.03, -0.02) });
      p.legs = foot(0.16, 0, { kneeOut: 0.15 });
      p.arms = new Arm(k.move(new V3(0.27, 1.32, 0.52), new V3(0.34, 1.29, 0.13 - k.by('swing', 0.1))), { elbow: new V3(1, 0.05, k.at(-0.1, -0.7)), thumb: over });
      const g = new Gear();
      pulley(g, k, handlebar(g, p, 0.4), { y: 1.35, z: 1.05 });
      return new Shot(p, g);
    },
    setup: ['Pulley at shoulder height, wide grip, arms long.', "Poulie à hauteur d'épaules, prise large, bras longs."],
    go: ['Pull towards the collarbones, elbows level with the shoulders.', 'Tirez vers les clavicules, coudes à hauteur des épaules.'],
    back: letBack,
    wrong: [throwing, halfPull],
  }),
  new Move('bent-over-cable-lateral-raise', {
    yaw: 24,
    pitch: 12,
    near: 1,
    works: ['rearDelt'],
    helps: ['midBack', 'sideDelt'],
    act: (k) => {
      const p = _stooped(k, 72);
      const a = rad(k.at(-14, 84));
      p.leftArm = new Arm(p.shoulder(1).add(new V3(sin(a), -cos(a), 0.06).unit.mul(lerp(0.6, 0.4, k.by('elbows', k.t)))), { elbow: new V3(cos(a) * 0.3, sin(a), -0.5), thumb: ahead });
      const g = new Gear().grab(p, 1);
      tower(g, p.grip(1), new V3(-0.8, 0.16, 0.3));
      return new Shot(p, g);
    },
    setup: ['Bend over, side to the low pulley, handle in the far hand.', 'Buste penché, poulie basse sur le côté, poignée dans la main opposée.'],
    go: ['Raise the arm out to the side, up to shoulder height.', "Montez le bras sur le côté jusqu'à hauteur d'épaule."],
    back: ['Lower slowly, the hand crossing under the chest.', 'Redescendez lentement, la main croise sous la poitrine.'],
    wrong: [bentArms, roundedBack],
  }),
  new Move('seated-cable-rear-raise', {
    yaw: 24,
    pitch: 14,
    works: ['rearDelt'],
    helps: ['midBack', 'traps'],
    act: (k) => {
      const p = seated(k, { y: 0.51, lean: 62 - k.by('swing', 34 * k.t), round: 8, neck: -14, feet: 0.11, footZ: 0.36 });
      const a = rad(k.at(20, 88));
      p.arms = new Arm(p.shoulder(1).add(new V3(sin(a), -cos(a), 0.05).unit.mul(lerp(k.at(0.5, 0.6), 0.4, k.by('elbows', k.t)))), { elbow: new V3(cos(a) * 0.4, sin(a), -0.5), thumb: ahead });
      const g = new Gear().stool(p.hip).grab(p, 1).grab(p, -1);
      tower(g, p.grip(1), new V3(-0.95, 0.12, p.grip(1).z + 0.1));
      tower(g, p.grip(-1), new V3(0.95, 0.12, p.grip(1).z + 0.18));
      return new Shot(p, g);
    },
    setup: ['Sit on the edge of a bench, chest over the thighs, cables crossed.', 'Assis au bord du banc, buste sur les cuisses, câbles croisés.'],
    go: ['Raise both arms out to the sides.', 'Montez les deux bras sur les côtés.'],
    back: lowerSlowly,
    wrong: [bentArms, heaving],
  }),
  new Move('lying-cable-reverse-fly', {
    yaw: 36,
    pitch: 20,
    works: ['rearDelt'],
    helps: ['midBack', 'traps'],
    act: (k) => {
      const p = onBench(k, 0);
      const a = rad(k.at(100, 6));
      const bent = k.by('elbows', k.t);
      p.arms = new Arm(p.shoulder(1).add(new V3(cos(a), sin(a), 0.04).mul(lerp(0.6, 0.4, bent))), { elbow: new V3(sin(a) + 0.2, -cos(a) - 0.2, 0.2), thumb: behind });
      const g = new Gear().grab(p, 1).grab(p, -1);
      benchUnder(g, p, 0);
      tower(g, p.grip(1).add(new V3(0, 0, 0.02)), new V3(-1.05, 1.9, -0.36));
      tower(g, p.grip(-1).add(new V3(0, 0, -0.02)), new V3(1.05, 1.9, -0.44));
      return new Shot(p, g);
    },
    setup: ['Lie between two high pulleys, cables crossed over the chest.', 'Allongé entre deux poulies hautes, câbles croisés au-dessus de la poitrine.'],
    go: ['Open the arms wide, elbows almost straight.', 'Ouvrez grand les bras, coudes presque tendus.'],
    back: ['Let the hands come back slowly over the chest.', 'Laissez les mains revenir lentement au-dessus de la poitrine.'],
    wrong: [bentArms, rushed],
  }),
  new Move('cable-internal-rotation', {
    yaw: 12,
    pitch: 16,
    near: 1,
    works: ['frontDelt'],
    helps: ['chest'],
    act: (k) => {
      const p = standing(k, { tilt: k.by('swing', 14 * k.t) });
      p.legs = foot(0.12, 0);
      const b = rad(k.at(52, -44)),
        lift = k.by('elbows', k.t);
      p.leftArm = new Arm(
        p
          .shoulder(1)
          .add(new V3(0.1 + 0.8 * lift, -1, 0.06).unit.mul(0.29))
          .add(new V3(sin(b), 0, cos(b)).mul(0.335)),
        { elbow: new V3(0.3 + lift, -1, -0.6 * cos(b)), thumb: V3.up },
      );
      p.rightArm = idle(p, -1);
      const g = new Gear().grab(p, 1);
      tower(g, p.grip(1), new V3(1.05, 1.12, 0.2));
      return new Shot(p, g);
    },
    setup: ['Side to the pulley, elbow bent and held against the ribs.', 'Poulie sur le côté, coude plié et collé aux côtes.'],
    go: ['Turn the forearm in, towards the belly.', "Tournez l'avant-bras vers l'intérieur, vers le ventre."],
    back: ['Let the forearm open slowly.', "Laissez l'avant-bras se rouvrir lentement."],
    wrong: [new Mistake('elbows', 'elbows', ['Elbow leaving the ribs', 'Coude qui décolle'], ['Hold a small towel under the arm.', 'Coincez une petite serviette sous le bras.']), leaning],
  }),
];
