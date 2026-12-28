import { Mistake, Take } from './move';
import { Arm, Leg, Pose, ankleHeight, forearmLength, gripLength, upperArmLength } from './pose';
import { M3, V3, cos, max, rad, sin, sqrt } from './space';

// Directions of the left thumb.
export const over = new V3(-1, 0, 0), under = new V3(1, 0, 0), ahead = new V3(0, 0, 1);

/** A direction in the plane of the body: 0 hangs down, 90 points forward, 180 up. `out` opens it to the side. */
export const swing = (degrees: number, out = 0) => new V3(sin(rad(out)), -cos(rad(degrees)) * cos(rad(out)), sin(rad(degrees)) * cos(rad(out)));

/** A foot flat on the floor. */
export const foot = (x: number, z: number, { out = 14, kneeOut = 0.25, y = 0, k = null }: { out?: number; kneeOut?: number; y?: number; k?: Take | null } = {}) =>
  new Leg(new V3(x, y + ankleHeight, z), { knee: new V3(k ? kneeOut + k.by('kneesIn', -1.35) : kneeOut, 0, 1), toes: new V3(sin(rad(out)), 0, cos(rad(out))) });

/** On the ball of the foot, heel raised by `angle`. */
export function onToes(x: number, ballZ: number, angle: number, { y = 0, kneeOut = 0.05, knee = null }: { y?: number; kneeOut?: number; knee?: V3 | null } = {}) {
  const r = M3.pitch(rad(angle));
  // The toes, which do not bend here, must not dig into the floor.
  y += 0.035 * sin(rad(max(0, angle - 30)));
  return new Leg(new V3(x, y, ballZ).add(r.of(new V3(0, ankleHeight, -0.115))), { knee: knee ?? new V3(kneeOut, 0, 1), toes: r.of(new V3(0.05, 0, 1)), sole: r.of(new V3(0, -1, 0)), bend: max(0, angle) });
}

/** A leg whose knee is at `knee`. */
export function through(hip: V3, knee: V3, ankle: V3, { follow = null, toes = V3.forward, sole = new V3(0, -1, 0) }: { follow?: number | null; toes?: V3; sole?: V3 } = {}) {
  const line = ankle.sub(hip).unit, off = knee.sub(hip).sub(line.mul(knee.sub(hip).dot(line)));
  return new Leg(ankle, { knee: off.length < 0.01 ? V3.forward : off, follow, toes, sole });
}

function straight(p: Pose, x: number, z: number, slack: number, side: number, way: number) {
  const s = p.shoulder(side), l = upperArmLength + forearmLength + gripLength - slack, dx = x - s.x, dz = z - s.z;
  return new V3(x, s.y + way * sqrt(max(0.04, l * l - dx * dx - dz * dz)), z);
}

/** Straight arms hanging to `x`, `z`. */
export const hang = (p: Pose, x: number, z: number, { slack = 0.004, side = 1 }: { slack?: number; side?: number } = {}) => straight(p, x, z, slack, side, -1);

/** Straight arms pushing up over `x`, `z`. */
export const press = (p: Pose, x: number, z: number, { slack = 0.004 }: { slack?: number } = {}) => straight(p, x, z, slack, 1, 1);

/** The upper arm points to `upper`, the forearm to `fore`: for everything where only the elbow bends. */
export function folded(p: Pose, upper: V3, fore: V3, { thumb = over, hand = null, side = 1 }: { thumb?: V3; hand?: V3 | null; side?: number } = {}) {
  const s = p.shoulder(side), elbow = s.add(upper.unit.mul(upperArmLength)), grip = elbow.add(fore.unit.mul(forearmLength + gripLength));
  return new Arm(grip, { elbow: elbow.sub(s.add(grip).mul(0.5)), thumb, hand });
}

/** The arm as a whole points to `way`, slightly bent towards `elbow`. */
export const stretched = (p: Pose, way: V3, { length = 0.614, elbow = new V3(0, 0, -1), thumb = ahead, side = 1 }: { length?: number; elbow?: V3; thumb?: V3; side?: number } = {}) =>
  new Arm(p.shoulder(side).add(way.unit.mul(length)), { elbow, thumb });

/** Arms folded on the chest. */
export const onChest = (p: Pose) =>
  new Arm(p.chest.of(new V3(-0.09, 0.17, 0.155)), { elbow: p.chest.r.of(new V3(0.5, -1, 0.35)), thumb: p.chest.r.of(new V3(0, 1, 0)), hand: p.chest.r.of(new V3(-1, 0.25, -0.25)), open: true });

/** Standing. The legs go straight down from the hips unless `z` moves them. */
export const standing = (k: Take, { hip = 0.945, z = 0, lean = 0, round = 0, neck = 0, shrug = 0, reach = 0, turn = 0, tilt = 0 }: { hip?: number; z?: number; lean?: number; round?: number; neck?: number; shrug?: number; reach?: number; turn?: number; tilt?: number } = {}) =>
  new Pose({ hip: new V3(0, hip, z), lean, turn, tilt, round: round + k.by('roundBack', 48) - k.by('arch', 34), neck: neck + k.by('neck', 34), shrug: shrug + k.by('shrug', 0.06), reach });

export const seatHeight = 0.51;

/** Sitting with the feet flat in front. */
export function seated(k: Take, { y = seatHeight, lean = 0, round = 0, neck = 0, shrug = 0, reach = 0, feet = 0.13, footZ = 0.43, legs = true }: { y?: number; lean?: number; round?: number; neck?: number; shrug?: number; reach?: number; feet?: number; footZ?: number; legs?: boolean } = {}) {
  const p = new Pose({ hip: new V3(0, y, 0), lean, round: round + k.by('roundBack', 46) - k.by('arch', 34), neck: neck + k.by('neck', 34), shrug: shrug + k.by('shrug', 0.055), reach });
  if (legs) p.legs = foot(feet, footZ, { kneeOut: 0.12 });
  return p;
}

/** Lying on the back, head towards -z, on a bench tilted by `incline`. */
export function lying(k: Take, { y = 0.55, incline = 0, round = 0, feet = 0.24, footZ = 0.36, shrug = 0, reach = 0 }: { y?: number; incline?: number; round?: number; feet?: number; footZ?: number; shrug?: number; reach?: number } = {}) {
  const p = new Pose({ hip: new V3(0, y, 0), lean: incline - 90, round: round - k.by('arch', 38), shrug: shrug + k.by('shrug', 0.055), reach });
  p.legs = foot(feet, footZ, { out: 20, kneeOut: 0.2 });
  return p;
}

// Mistakes shared by several exercises.
export const halfPull = new Mistake('half', 'hands', ['Stopping halfway', "S'arrêter à mi-chemin"], ['Lighten the load until you can go all the way, every rep.', "Allégez jusqu'à pouvoir aller au bout, à chaque répétition."]);
export const rushed = new Mistake('rush', 'hands', ['Letting the weight drop', 'Laisser retomber la charge'], ['Count two full seconds on the way back. That half builds muscle too.', 'Comptez deux vraies secondes au retour. Cette moitié construit aussi du muscle.']);
export const shrugging = new Mistake('shrug', 'shoulders', ['Shoulders creeping up to the ears', 'Épaules qui montent aux oreilles'], ['Push your shoulders down before you start, and keep the neck long.', 'Abaissez les épaules avant de commencer et gardez le cou long.']);
export const swinging = new Mistake('swing', 'back', ['Swinging the body to help', "S'aider en balançant le corps"], ['If you need momentum, the weight is too heavy. Take one step down.', "S'il vous faut de l'élan, c'est trop lourd. Descendez d'un palier."]);
export const roundedBack = new Mistake('roundBack', 'back', ['Rounding the back', 'Arrondir le dos'], ['Lift the chest, brace the belly, and keep the back as straight as a plank.', 'Sortez la poitrine, gainez le ventre, et gardez le dos droit comme une planche.']);
export const kneesCaving = new Mistake('kneesIn', 'knees', ['Knees falling inward', 'Genoux qui rentrent'], ['Push the knees out, in line with your toes, all the way.', "Poussez les genoux vers l'extérieur, dans l'axe des orteils, tout du long."]);
export const archedBack = new Mistake('arch', 'back', ['Arching the lower back', 'Creuser le bas du dos'], ['Pull the ribs down and squeeze the glutes before each rep.', 'Rentrez les côtes et serrez les fessiers avant chaque répétition.']);
export const flaring = new Mistake('flare', 'elbows', ['Elbows wide open', 'Coudes grands ouverts'], ['Bring the elbows in, about halfway between your sides and your shoulders.', 'Ramenez les coudes, à mi-chemin entre les flancs et les épaules.']);
