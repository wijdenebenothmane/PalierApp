import { benchPress } from './chest';
import { hipThrust } from './legs';
import { Mistake, Move, Shot, Take } from './move';
import { Arm, Leg, Pose, ankleHeight } from './pose';
import { Gear, Paints } from './props';
import { archedBack, flaring, foot, halfPull, hang, kneesCaving, onToes, over, press, roundedBack, seated } from './rig';
import { V3, cos, lerp, part, pi, rad, sin } from './space';
import { smith } from './stations';

/** The bar on the upper back, exactly over `z`: the hips move so that it stays on its rails. */
export const underBar = (y: number, lean: number, z: number, neck: number, { round = 0 }: { round?: number } = {}) => {
  const bar = new V3(0, 0.235, -0.135);
  const off = new Pose({ hip: new V3(0, y, 0), lean, round }).chest.of(bar).z;
  const p = new Pose({ hip: new V3(0, y, z - off), lean, neck, round });
  const at = p.chest.of(bar);
  p.arms = new Arm(new V3(0.37, at.y, at.z), { elbow: p.chest.r.of(new V3(0.15, -1, -0.45)), thumb: over });
  return p;
};

/** One foot in front of the other. `stepping`: the back foot leaves from beside the front one. */
const split = (k: Take, { stepping = false }: { stepping?: boolean } = {}) => {
  const step = part(k.t, 0, 0.7),
    drop = stepping ? part(k.t, 0.2, 1) : k.t;
  const p = underBar(lerp(stepping ? 0.92 : 0.83, 0.535, drop), lerp(2, 12, drop) + k.by('swing', 28 * drop), -0.1, -4);
  const front = stepping ? 0.22 : 0.3;
  p.leftLeg = new Leg(new V3(0.1, ankleHeight, front), { knee: new V3(0.1 + k.by('kneesIn', -0.75), 0, 1), toes: new V3(0.06, 0, 1) });
  const rear = stepping
    ? onToes(0.1, lerp(front + 0.115, -0.5, step), lerp(0, 62, step), { y: 0.09 * sin(pi * step), knee: new V3(0, -0.5, 1) })
    : onToes(0.1, -0.5, lerp(46, 62, k.t), { knee: new V3(0, -0.5, 1) });
  p.rightLeg = rear.mirrored;
  const g = new Gear().bar(p, k);
  smith(g, p.grip(1));
  return new Shot(p, g);
};

const _folding = new Mistake(
  'swing',
  'back',
  ['Folding over the front leg', 'Se plier sur la jambe avant'],
  ['Keep the chest open. The hips go straight down, along the rails.', 'Gardez la poitrine ouverte. Le bassin descend à la verticale, le long des rails.'],
);

/** Bent over, pulling the bar of a Smith machine up to `high`. */
export const railRow = (
  k: Take,
  { width = 0.29, high = 0.875, lean = 55, thumb = over, elbow = new V3(0.4, -0.2, -1) }: { width?: number; high?: number; lean?: number; thumb?: V3; elbow?: V3 } = {},
) => {
  const p = new Pose({ hip: new V3(0, 0.865, -0.19), lean: lean - k.by('swing', 30 * k.t), round: k.by('roundBack', 50), neck: -18, reach: k.at(0.035, -0.015) });
  p.legs = foot(0.13, 0, { kneeOut: 0.1 });
  p.arms = new Arm(k.move(hang(p, width, 0.13), new V3(width, high + k.by('swing', 0.12), 0.13)), { elbow: p.chest.r.of(elbow), thumb });
  const g = new Gear().bar(p, k);
  smith(g, p.grip(1));
  return new Shot(p, g);
};

export const smithMoves = [
  new Move('smith-row', {
    yaw: 62,
    bar: true,
    works: ['lats', 'midBack'],
    helps: ['biceps', 'rearDelt', 'lowerBack'],
    act: (k) => railRow(k),
    setup: ['Bar low on its rails, soft knees, hips back, torso well forward, arms long.', 'Barre basse sur ses rails, genoux souples, hanches en arrière, buste bien penché, bras longs.'],
    go: ['Pull the bar up to the lower ribs, elbows going up and back.', "Tirez la barre vers le bas des côtes, coudes vers le haut et l'arrière."],
    back: ['Let it slide down slowly until the arms are straight.', "Laissez-la redescendre lentement jusqu'aux bras tendus."],
    wrong: [
      roundedBack,
      new Mistake(
        'swing',
        'back',
        ['Standing up to lift it', 'Se redresser pour monter la barre'],
        ['The torso keeps its angle. Take weight off if it rises.', "Le buste garde son angle. S'il se relève, allégez."],
      ),
    ],
  }),

  new Move('inverted-row', {
    yaw: 70,
    pitch: 10,
    works: ['midBack', 'lats'],
    helps: ['biceps', 'rearDelt', 'abs'],
    act: (k) => {
      const a = rad(k.at(8.7, 30)),
        sag = k.by('sag', 1);
      const way = new V3(0, sin(a), -cos(a));
      const ankle = new V3(0.09, 0.1, 0.8);
      const hip = new V3(0, 0.1, 0.8).add(way.mul(0.865)).add(new V3(0, -0.12 * sag * k.at(0.4, 1), 0));
      const p = new Pose({ hip, lean: k.at(8.7, 30) - 90 + 9 * sag, round: 24 * sag, neck: 8 });
      p.legs = new Leg(ankle, { knee: new V3(0.1, 1, 0), toes: new V3(0.15, 1, 0.25), sole: new V3(0, -0.25, 1) });
      const bar = new V3(0, 0.82, -0.19);
      p.arms = new Arm(new V3(0.34, bar.y, bar.z), { elbow: new V3(0.45, -1, -0.45), thumb: over });
      const g = new Gear().barbell(bar, { plates: [], length: 1.76, inside: 0.6 });
      smith(g, bar, { post: -0.6 });
      return new Shot(p, g);
    },
    setup: [
      'Bar locked at hip height, hang under it with straight arms, heels on the floor, body like a plank.',
      'Barre bloquée à hauteur de hanches, suspendu dessous bras tendus, talons au sol, corps gainé comme une planche.',
    ],
    go: ['Pull the chest to the bar and squeeze the shoulder blades.', 'Tirez la poitrine vers la barre et serrez les omoplates.'],
    back: ['Lower yourself slowly, the body still in one line.', 'Redescendez lentement, le corps toujours aligné.'],
    wrong: [
      new Mistake('sag', 'hips', ['Hips dropping', 'Bassin qui tombe'], ['Squeeze the glutes. Bend the knees if it is too hard.', "Serrez les fessiers. Pliez les genoux si c'est trop dur."]),
      halfPull,
    ],
  }),

  new Move('smith-bench-press', {
    yaw: 52,
    pitch: 16,
    lowerFirst: true,
    bar: true,
    works: ['chest'],
    helps: ['triceps', 'frontDelt'],
    act: (k) => benchPress(k, { rails: true, touch: 0.33 }),
    setup: ['Bench placed so the bar comes down on the lower chest. Shoulder blades pinched.', 'Banc placé pour que la barre arrive sur le bas des pectoraux. Omoplates serrées.'],
    go: ['Unhook the bar and lower it slowly to the chest.', "Décrochez la barre et descendez-la lentement jusqu'à la poitrine."],
    back: ['Push straight up along the rails, without locking hard.', 'Poussez à la verticale le long des rails, sans verrouiller brutalement.'],
    wrong: [flaring, halfPull],
  }),

  new Move('smith-incline-press', {
    yaw: 56,
    pitch: 12,
    lowerFirst: true,
    bar: true,
    works: ['chest', 'frontDelt'],
    helps: ['triceps'],
    act: (k) => benchPress(k, { rails: true, incline: 32, touch: 0.39 }),
    setup: ['Bench at about 30 degrees, bar in line with the top of the chest.', 'Banc à environ 30 degrés, barre alignée avec le haut de la poitrine.'],
    go: ['Lower the bar just under the collarbones, elbows below it.', 'Descendez la barre juste sous les clavicules, coudes en dessous.'],
    back: ['Push up until the arms are almost straight.', "Poussez jusqu'à presque tendre les bras."],
    wrong: [flaring, archedBack],
  }),

  new Move('smith-decline-press', {
    yaw: 56,
    pitch: 14,
    lowerFirst: true,
    bar: true,
    works: ['chest'],
    helps: ['triceps', 'frontDelt'],
    act: (k) => benchPress(k, { rails: true, incline: -14, touch: 0.29 }),
    setup: ['Legs hooked under the rollers, head lower than the hips, shoulder blades pinched.', 'Jambes calées sous les boudins, tête plus basse que le bassin, omoplates serrées.'],
    go: ['Lower the bar to the very bottom of the chest.', 'Descendez la barre tout en bas des pectoraux.'],
    back: ['Push up along the rails and squeeze the chest.', 'Poussez le long des rails et serrez les pectoraux.'],
    wrong: [flaring, halfPull],
  }),

  new Move('smith-close-grip-press', {
    yaw: 52,
    pitch: 16,
    lowerFirst: true,
    bar: true,
    works: ['triceps', 'chest'],
    helps: ['frontDelt'],
    act: (k) => benchPress(k, { rails: true, width: 0.215, touch: 0.29, elbow: new V3(0.12, -1, 0.7) }),
    setup: ['On the bench, hands at shoulder width, wrists straight, elbows close.', "Sur le banc, mains à largeur d'épaules, poignets droits, coudes serrés."],
    go: ['Lower to the bottom of the chest, elbows brushing the ribs.', 'Descendez vers le bas de la poitrine, coudes qui frôlent les côtes.'],
    back: ['Push until the arms are straight and squeeze the triceps.', "Poussez jusqu'à tendre les bras et contractez les triceps."],
    wrong: [flaring, halfPull],
  }),

  new Move('smith-shoulder-press', {
    yaw: 40,
    pitch: 5,
    bar: true,
    works: ['frontDelt', 'sideDelt'],
    helps: ['triceps', 'traps'],
    act: (k) => {
      const p = seated(k, { y: 0.53, lean: -8, shrug: k.at(0, 0.03), feet: 0.22, footZ: 0.38 });
      p.arms = new Arm(k.move(new V3(0.36, 1.1, 0.12), press(p, 0.36, 0.12)), { elbow: new V3(0.3, -1, 0.2), thumb: over });
      const g = new Gear()
        .stool(p.hip, { back: 0.14 })
        .backrest(seated(new Take(0), { y: 0.53, lean: -8 }), { from: 0.03, to: 0.56 })
        .rod(new V3(0, 0.8, -0.22), new V3(0, 0.05, -0.34), 0.024, Paints.frame)
        .box(new V3(0, 0.025, -0.34), 0.46, 0.05, 0.07, Paints.frame)
        .bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Seat upright, bar just in front of the face, level with the chin, elbows under it.', 'Dossier droit, barre juste devant le visage, à hauteur du menton, coudes dessous.'],
    go: ['Push straight up until the arms are almost straight.', "Poussez à la verticale jusqu'à presque tendre les bras."],
    back: ['Lower slowly to chin height.', "Redescendez lentement jusqu'au menton."],
    wrong: [archedBack, halfPull],
  }),

  new Move('smith-lunge', {
    yaw: 64,
    lowerFirst: true,
    bar: true,
    path: false,
    near: 1,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: (k) => split(k, { stepping: true }),
    setup: ['Bar on the upper back, both feet a little ahead of it, belly tight.', 'Barre sur le haut du dos, les deux pieds un peu devant, ventre gainé.'],
    go: ['Step one foot far back and lower until the knee almost touches the floor.', "Reculez un pied loin derrière et descendez jusqu'à ce que le genou frôle le sol."],
    back: ['Push on the front foot and bring the back foot home.', "Poussez sur le pied avant et ramenez l'autre pied."],
    wrong: [kneesCaving, _folding],
  }),

  new Move('smith-split-squat', {
    yaw: 64,
    lowerFirst: true,
    bar: true,
    path: false,
    near: 1,
    works: ['quads', 'glutes'],
    helps: ['hamstrings', 'adductors'],
    act: (k) => split(k),
    setup: ['One foot ahead, one behind on its toes. They stay there for the whole set.', "Un pied devant, l'autre derrière sur la pointe. Ils ne bougent plus de la série."],
    go: ['Drop straight down until both knees are at right angles.', "Descendez à la verticale jusqu'à avoir les deux genoux à angle droit."],
    back: ['Push through the whole front foot.', 'Poussez avec tout le pied avant.'],
    wrong: [kneesCaving, _folding],
  }),

  new Move('smith-romanian-deadlift', {
    yaw: 112,
    lowerFirst: true,
    bar: true,
    works: ['hamstrings', 'glutes'],
    helps: ['lowerBack', 'lats'],
    act: (k) => {
      const squat = k.by('swing', k.t);
      const p = new Pose({ hip: new V3(0, k.at(0.945, 0.865) - 0.2 * squat, k.at(0, -0.225) + 0.03 * squat), lean: k.at(0, 66) - 22 * squat, round: k.by('roundBack', 50 * k.t), neck: k.at(0, -24) });
      p.legs = foot(0.12, 0, { kneeOut: 0.1 });
      p.close = true;
      p.arms = new Arm(hang(p, 0.265, 0.11), { elbow: new V3(0.3, 0, -1), thumb: over });
      const g = new Gear().bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Bar against the thighs, feet right under it, knees soft.', 'Barre contre les cuisses, pieds juste dessous, genoux souples.'],
    go: ['Push the hips back and let the bar slide down until the hamstrings pull.', "Reculez les hanches et laissez glisser la barre jusqu'à sentir les ischios tirer."],
    back: ['Squeeze the glutes and bring the hips to the bar.', 'Serrez les fessiers et ramenez les hanches vers la barre.'],
    wrong: [
      roundedBack,
      new Mistake(
        'swing',
        'knees',
        ['Turning it into a squat', 'Le transformer en squat'],
        ['The knees barely bend. It is the hips that travel, backwards.', 'Les genoux plient à peine. Ce sont les hanches qui reculent.'],
      ),
    ],
  }),

  new Move('smith-hip-thrust', {
    plates: [15],
    yaw: 48,
    pitch: 12,
    bar: true,
    path: false,
    works: ['glutes'],
    helps: ['hamstrings'],
    act: (k) => hipThrust(k, { rails: true }),
    setup: ['Shoulder blades on the bench, padded bar in the fold of the hips, feet flat.', 'Omoplates sur le banc, barre protégée dans le pli des hanches, pieds à plat.'],
    go: ['Push through the heels until thighs and torso are in line, and squeeze.', "Poussez dans les talons jusqu'à aligner cuisses et buste, et serrez."],
    back: ['Lower the hips slowly, keeping the bar on its rails under control.', 'Redescendez le bassin lentement, en retenant la barre sur ses rails.'],
    wrong: [
      new Mistake(
        'arch',
        'back',
        ['Arching at the top', 'Creuser le dos en haut'],
        ['Chin tucked, ribs down: the glutes do the work.', 'Menton rentré, côtes basses : ce sont les fessiers qui travaillent.'],
      ),
      new Mistake(
        'drift',
        'feet',
        ['Feet too far away', 'Pieds trop loin'],
        ['Bring them closer until the shins are vertical at the top.', "Rapprochez-les jusqu'à avoir les tibias verticaux en haut."],
      ),
    ],
  }),

  new Move('smith-calf-raise', {
    yaw: 142,
    bar: true,
    path: false,
    works: ['calves'],
    act: (k) => {
      const leg = onToes(0.1, 0.06, k.at(-20, 38), { y: 0.125 });
      const bend = k.by('lock', 1) * (1 - k.t);
      const p = underBar(leg.ankle.y + 0.863 - 0.1 * bend, 2, -0.165, 0);
      p.legs = new Leg(leg.ankle, { knee: new V3(0.05, 0, 1), toes: leg.toes, sole: leg.sole });
      const g = new Gear().box(new V3(0, 0.0625, 0.11), 0.7, 0.125, 0.18, Paints.frame).bar(p, k);
      smith(g, p.grip(1));
      return new Shot(p, g);
    },
    setup: ['Bar on the upper back, balls of the feet on a step, heels hanging.', 'Barre sur le haut du dos, avant des pieds sur une marche, talons dans le vide.'],
    go: ['Rise as high as you can and hold a second.', 'Montez le plus haut possible et tenez une seconde.'],
    back: ['Lower the heels slowly, below the step.', 'Redescendez les talons lentement, sous la marche.'],
    wrong: [
      new Mistake('half', 'feet', ['Stopping halfway', "S'arrêter à mi-chemin"], ['Lighten the bar until you can go all the way up.', "Allégez jusqu'à pouvoir monter jusqu'en haut."]),
      new Mistake('lock', 'knees', ['Bouncing with the knees', 'Rebondir avec les genoux'], ['Keep the legs still. Only the ankles move.', 'Gardez les jambes fixes. Seules les chevilles bougent.']),
    ],
  }),
];
