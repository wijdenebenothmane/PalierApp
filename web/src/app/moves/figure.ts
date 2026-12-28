import type { Region } from './move';
import { Arm, Build, Leg, Pose, forearmLength, gripLength, shinLength, thighLength, upperArmLength, usualBuild } from './pose';
import { Frame, M3, V3, acos, atan2, clamp, max, mix, pi, rad, tan } from './space';

/** Joints of the skin. The body file lists its joints in this order: the middle ones, then the left side, then the right. */
export const MIDDLE = ['pelvis', 'abdomen', 'chest', 'ribs', 'neck', 'head'] as const;

/**
 * shoulder, elbow, hip and knee follow half of the bend, so that the skin folds instead of collapsing; fore to wrist share the
 * twist of the forearm. The last ones are muscles, which swell.
 */
export const SIDE = ['clavicle', 'shoulder', 'upper', 'elbow', 'fore', 'twist', 'wrist', 'hand', 'hip', 'thigh', 'knee', 'shin', 'foot', 'toes', 'pec', 'delt', 'biceps', 'triceps', 'lat', 'glute', 'quad', 'ham', 'calf'] as const;
type Side = (typeof SIDE)[number];
const at = (j: Side) => SIDE.indexOf(j);

/** Thumb, index, middle, ring and little finger, three joints each. They come after SIDE on each side. */
export const fingerJoints = 15;

/** A joint: its place, and how much the skin around it swells. */
export class Bone3 {
  constructor(readonly at: Frame, readonly scale = V3.one) {}
}

export type Effort = ReadonlyMap<Region, number>;
const none: Effort = new Map();

/** Middle of the grip, from the wrist, in the sculpted hand. */
export const palmCentre = new V3(0.004, -0.092, 0.026);

const ease = (x: number) => {
  const t = clamp(x, 0, 1);
  return t * t * (3 - 2 * t);
};

/** 0 for a straight joint, 1 when fully bent. */
const bendOf = (a: M3, b: M3) => ease((acos(clamp(a.y.dot(b.y), -1, 1)) - rad(12)) / rad(118));

/** The turn around y from `a` to `b`, which share that axis. */
const around = (a: M3, b: M3) => atan2(b.z.dot(a.x), b.z.dot(a.z));
const wrap = (a: number) => a - 2 * pi * Math.floor((a + pi) / (2 * pi));
const half = (a: M3, b: M3, t = 0.5) => M3.between(a, b, t);

// How far a bone has turned since the rest pose; muscles and folds sit between two of those.
const since = (now: M3, then?: M3) => (then ? now.mul(then.turned) : M3.identity);

/** Where the joints of the skin are, for one pose. */
export class Figure {
  private constructor(readonly middle: Bone3[], /** Left, then right, by SIDE. */ readonly sides: Bone3[][], readonly open: boolean[]) {}

  private static readonly known = new Map<Build, Figure>();

  /** How the body was sculpted: standing, arms and legs slightly open. Every joint moves relative to this. */
  static standing(build: Build) {
    let f = this.known.get(build);
    if (f) return f;
    const p = new Pose({ hip: new V3(0, 0.95, 0), build });
    const step = (from: V3, way: V3, length: number) => from.add(way.unit.mul(length));
    const elbow = step(p.shoulder(1), new V3(0.107, -0.239, -0.005), upperArmLength);
    const wrist = step(elbow, new V3(0.087, -0.216, 0.072), forearmLength);
    const palm = new V3(0.048, -0.0715, 0.047);
    p.arms = new Arm(step(wrist, palm, gripLength), { elbow: elbow.sub(p.shoulder(1).add(wrist).mul(0.5)), thumb: new V3(0.04, 0.27, 0.96), hand: palm, open: true });
    const knee = step(p.hipJoint(1), new V3(0.043, -0.404, -0.012), thighLength);
    const ankle = step(knee, new V3(0.044, -0.393, -0.028), shinLength);
    p.legs = new Leg(ankle, { knee: knee.sub(p.hipJoint(1).add(ankle).mul(0.5)), toes: new V3(0.2, 0, 1) });
    this.known.set(build, (f = this.place(p, null, 0, none)));
    return f;
  }

  /** `breath` fills the chest, 0 to 1. `effort` is how hard each muscle works right now. `build`: that of whoever shows it. */
  static of(p: Pose, { breath = 0, effort = none, build = usualBuild }: { breath?: number; effort?: Effort; build?: Build } = {}) {
    return this.place(build === p.build ? p : p.built(build), this.standing(build), breath, effort);
  }

  /** Part way from one figure to another: how good form turns into a mistake. */
  static between(a: Figure, b: Figure, t: number) {
    const all = (a: Bone3[], b: Bone3[]) => a.map((p, i) => new Bone3(new Frame(M3.between(p.at.r, b[i].at.r, t), mix(p.at.o, b[i].at.o, t)), mix(p.scale, b[i].scale, t)));
    return new Figure(all(a.middle, b.middle), [0, 1].map((s) => all(a.sides[s], b.sides[s])), t < 0.5 ? a.open : b.open);
  }

  private static place(p: Pose, rest: Figure | null, breath: number, effort: Effort) {
    const chest = p.chest, chestTurn = since(chest.r, rest?.middle[2].at.r);
    const neck = new Frame(half(chest.r, p.head.r), p.head.o);
    const middle = [
      new Bone3(p.pelvis),
      new Bone3(p.abdomen),
      new Bone3(chest),
      new Bone3(new Frame(chest.r, chest.of(new V3(0, 0.1, 0))), new V3(1 + 0.018 * breath, 1 + 0.008 * breath, 1 + 0.045 * breath)),
      new Bone3(neck),
      new Bone3(new Frame(p.head.r, neck.of(new V3(0, 0.112, 0.025)))),
    ];

    const sides = [0, 1].map((i) => {
      const side = i === 0 ? 1 : -1, arm = p.limbs[i], leg = p.legFrames[i], then = rest?.sides[i];
      const turnOf = (j: Side, now: M3) => since(now, then?.[at(j)].at.r);

      // The collar bone follows the shoulder, and rises further when the arm goes up.
      const inner = chest.of(new V3(side * 0.024, 0.25, 0.034));
      const height = acos(clamp(arm.upper.r.y.dot(chest.r.y), -1, 1));
      const raise = rad(13) * ease((height - rad(60)) / rad(110));
      const toShoulder = arm.upper.o.sub(inner);
      const collar = new Frame(M3.along(toShoulder.mul(side).add(chest.r.y.mul(toShoulder.length * tan(raise) * side)), chest.r.z), inner);
      const upperTurn = turnOf('upper', arm.upper.r), collarTurn = turnOf('clavicle', collar.r);

      // A closed hand holds the bar in the fingers, in front of the bones of the hand, with the wrist slightly back.
      let hand = arm.hand;
      if (!arm.open) {
        const back = M3.pitch(arm.bent ? 0 : rad(11));
        hand = new Frame(hand.r.mul(back), hand.of(new V3(0, -gripLength, 0).sub(back.of(palmCentre))));
      }
      const fore = new Frame(M3.along(arm.elbow.sub(hand.o), arm.upper.r.z), arm.elbow);
      // The forearm turns with the hand, more and more towards the wrist.
      const across = hand.r.x.across(fore.r.y), full = new M3(across, fore.r.y, across.cross(fore.r.y));
      const twist = around(fore.r, full), was = then ? around(then[at('fore')].at.r, then[at('wrist')].at.r) : twist;
      const more = wrap(twist - was), twisted = (t: number) => fore.r.mul(M3.yaw(was + more * t));

      const thighTurn = turnOf('thigh', leg.thigh.r), shinTurn = turnOf('shin', leg.shin.r), foreTurn = turnOf('fore', fore.r);
      const hipTurn = since(p.pelvis.r, rest?.middle[0].at.r);

      const hard = (r: Region) => effort.get(r) ?? 0;
      const elbowBend = bendOf(arm.upper.r, fore.r), kneeBend = bendOf(leg.thigh.r, leg.shin.r);
      const muscle = (on: Frame, centre: V3, thick: number, long = 0) => new Bone3(new Frame(on.r, on.of(centre)), new V3(1 + thick, 1 + long, 1 + thick));

      return [
        new Bone3(collar),
        new Bone3(new Frame(half(half(chestTurn, collarTurn), upperTurn), arm.upper.o)),
        new Bone3(arm.upper),
        new Bone3(new Frame(half(upperTurn, foreTurn), arm.elbow)),
        new Bone3(fore),
        new Bone3(new Frame(twisted(0.5), arm.elbow)),
        new Bone3(new Frame(twisted(1), arm.elbow)),
        new Bone3(hand),
        new Bone3(new Frame(half(hipTurn, thighTurn), leg.thigh.o)),
        new Bone3(leg.thigh),
        new Bone3(new Frame(half(thighTurn, shinTurn), leg.knee)),
        new Bone3(leg.shin),
        new Bone3(leg.foot),
        new Bone3(new Frame(leg.foot.r.mul(M3.pitch(rad(-leg.bend))), leg.foot.of(new V3(0, -0.052, 0.118)))),
        muscle(chest, new V3(side * 0.09, 0.15, 0.05), 0.05 * hard('chest')),
        muscle(arm.upper, new V3(0.02, -0.04, 0), 0.05 * max(hard('sideDelt'), hard('frontDelt'), hard('rearDelt'))),
        muscle(arm.upper, new V3(0, -0.17, 0.012), 0.12 * elbowBend + 0.07 * hard('biceps'), -0.05 * elbowBend),
        muscle(arm.upper, new V3(0, -0.15, -0.012), 0.05 * (1 - elbowBend) + 0.07 * hard('triceps')),
        muscle(chest, new V3(side * 0.09, 0.06, -0.03), 0.05 * hard('lats')),
        muscle(p.pelvis, new V3(side * 0.07, -0.02, -0.04), 0.05 * hard('glutes')),
        muscle(leg.thigh, new V3(0, -0.2, 0.02), 0.03 * (1 - kneeBend) + 0.05 * hard('quads')),
        muscle(leg.thigh, new V3(0, -0.22, -0.03), 0.06 * kneeBend + 0.05 * hard('hamstrings')),
        muscle(leg.shin, new V3(0, -0.13, -0.02), 0.07 * hard('calves')),
      ];
    });
    return new Figure(middle, sides, p.limbs.map((a) => a.open));
  }
}
