import { Frame, M3, V3, abs, clamp, rad, sqrt } from './space';

// Lengths of the mannequin, as sculpted in tools/mannequin/build_body.py.
export const upperArmLength = 0.29, forearmLength = 0.26, gripLength = 0.075, thighLength = 0.44, shinLength = 0.43, ankleHeight = 0.08;
export const hipWidth = 0.095, shoulderWidth = 0.197;

/**
 * What differs from one figure to the next: from the middle to each shoulder joint, and how much further than usual the clothes
 * stand out in front of the legs, in metres.
 */
export interface Build { readonly shoulders: number; readonly front: number }
export const usualBuild: Build = { shoulders: shoulderWidth, front: 0 };

/** Where a hand is and which way the elbow points. */
export class Arm {
  /** Middle of the closed hand. */
  readonly grip: V3;
  readonly elbow: V3;
  /** Direction of the thumb along the handle: this is what makes a grip overhand, underhand or neutral. */
  readonly thumb: V3;
  /** From wrist to knuckles. Straight wrist when null. */
  readonly hand: V3 | null;
  readonly open: boolean;

  constructor(grip: V3, { elbow = new V3(0, 0, -1), thumb = new V3(-1, 0, 0), hand = null, open = false }: { elbow?: V3; thumb?: V3; hand?: V3 | null; open?: boolean } = {}) {
    this.grip = grip;
    this.elbow = elbow;
    this.thumb = thumb;
    this.hand = hand;
    this.open = open;
  }

  get mirrored() {
    return new Arm(this.grip.mirrored, { elbow: this.elbow.mirrored, thumb: this.thumb.mirrored, hand: this.hand?.mirrored, open: this.open });
  }
}

export class Leg {
  readonly ankle: V3;
  readonly knee: V3;
  /** Direction of the toes, and of the sole. */
  readonly toes: V3;
  readonly sole: V3;
  /** When set, the foot follows the shin at this angle instead (90 = relaxed right angle, more = pointed toes). */
  readonly follow: number | null;
  /** How far the toes bend back, on the ball of the foot. */
  readonly bend: number;

  constructor(ankle: V3, { knee = new V3(0, 0, 1), toes = new V3(0.12, 0, 1), sole = new V3(0, -1, 0), follow = null, bend = 0 }: { knee?: V3; toes?: V3; sole?: V3; follow?: number | null; bend?: number } = {}) {
    this.ankle = ankle;
    this.knee = knee;
    this.toes = toes;
    this.sole = sole;
    this.follow = follow;
    this.bend = bend;
  }

  moved(by: V3) { return new Leg(this.ankle.add(by), this); }

  get mirrored() {
    return new Leg(this.ankle.mirrored, { knee: this.knee.mirrored, toes: this.toes.mirrored, sole: this.sole.mirrored, follow: this.follow, bend: this.bend });
  }
}

interface Shape { hip: V3; lean?: number; turn?: number; tilt?: number; round?: number; neck?: number; shrug?: number; reach?: number; build?: Build }

/** The whole body at one instant. Angles in degrees. */
export class Pose {
  /** Middle of the hips. */
  readonly hip: V3;
  /** Forward lean of the pelvis; turn and tilt to the left. */
  readonly lean: number;
  readonly turn: number;
  readonly tilt: number;
  /** How much the back rounds forward (negative arches it). */
  readonly round: number;
  /** Head down (positive) or up. */
  readonly neck: number;
  /** Shoulders up, and forward, in metres. */
  readonly shrug: number;
  readonly reach: number;
  readonly build: Build;

  /** The hands hold a bar right in front of the legs. */
  close = false;
  leftArm!: Arm;
  rightArm!: Arm;
  leftLeg!: Leg;
  rightLeg!: Leg;

  readonly pelvis: Frame;
  readonly abdomen: Frame;
  readonly chest: Frame;
  readonly head: Frame;

  constructor({ hip, lean = 0, turn = 0, tilt = 0, round = 0, neck = 0, shrug = 0, reach = 0, build = usualBuild }: Shape) {
    this.hip = hip;
    this.lean = lean;
    this.turn = turn;
    this.tilt = tilt;
    this.round = round;
    this.neck = neck;
    this.shrug = shrug;
    this.reach = reach;
    this.build = build;
    this.pelvis = new Frame(M3.yaw(rad(turn)).mul(M3.roll(rad(tilt))).mul(M3.pitch(rad(lean))), hip);
    this.abdomen = new Frame(this.pelvis.r.mul(M3.pitch(rad(round * 0.45))), this.pelvis.of(new V3(0, 0.1, 0)));
    this.chest = new Frame(this.abdomen.r.mul(M3.pitch(rad(round * 0.55))), this.abdomen.of(new V3(0, 0.15, 0)));
    this.head = new Frame(this.chest.r.mul(M3.pitch(rad(neck))), this.chest.of(new V3(0, 0.26 + shrug * 0.15, -0.005)));
  }

  /** The same for somebody of another build: the hands stay on the bar, and the feet on the floor, a little further back in wide clothes. */
  built(build: Build) {
    const back = new V3(0, 0, this.close ? -build.front : 0);
    const p = new Pose({ hip: this.hip.add(back), lean: this.lean, turn: this.turn, tilt: this.tilt, round: this.round, neck: this.neck, shrug: this.shrug, reach: this.reach, build });
    p.close = this.close;
    p.leftArm = this.leftArm;
    p.rightArm = this.rightArm;
    p.leftLeg = this.leftLeg.moved(back);
    p.rightLeg = this.rightLeg.moved(back);
    return p;
  }

  set arms(left: Arm) {
    this.leftArm = left;
    this.rightArm = left.mirrored;
  }

  set legs(left: Leg) {
    this.leftLeg = left;
    this.rightLeg = left.mirrored;
  }

  /** `side` is 1 for left, -1 for right. */
  shoulder(side: number) { return this.chest.of(new V3(side * (this.build.shoulders - abs(this.shrug) * 0.12), 0.205 + this.shrug, -0.006 + this.reach)); }
  hipJoint(side: number) { return this.pelvis.of(new V3(side * hipWidth, 0, 0)); }

  /** A point given from the middle of the shoulders, in the directions of the chest. */
  fromShoulders(x: number, y: number, z: number) { return this.chest.of(new V3(x, 0.205 + y, z)); }

  grip(side: number) { return this.limbs[side > 0 ? 0 : 1].hand.of(new V3(0, -gripLength, 0)); }
  handle(side: number) { return this.limbs[side > 0 ? 0 : 1].hand.r.x; }

  private _limbs?: ReturnType<Pose['arm']>[];
  private _legs?: ReturnType<Pose['leg']>[];
  get limbs() { return (this._limbs ??= [this.arm(1, this.leftArm), this.arm(-1, this.rightArm)]); }
  get legFrames() { return (this._legs ??= [this.leg(1, this.leftLeg), this.leg(-1, this.rightLeg)]); }

  private arm(side: number, a: Arm) {
    const from = this.shoulder(side);
    const wrist = a.hand ? a.grip.sub(a.hand.unit.mul(gripLength)) : a.grip;
    const lower = a.hand ? forearmLength : forearmLength + gripLength;
    // The movements measure straight arms from the usual shoulders. From others the bar is a little further away: the arms get that much longer.
    const longer = this.build === usualBuild ? 1 : clamp(wrist.sub(from).length / (upperArmLength + lower - 0.0015), 1, 1.08);
    const [joint, bend, end] = reach(from, wrist, upperArmLength * longer, lower * longer, a.elbow);
    const upper = new Frame(M3.along(from.sub(joint), bend.neg), from);
    const along = joint.sub(end).unit;
    // The hand turns around the forearm so that the thumb lies along the handle.
    const thumb = a.thumb.mul(side).across(along);
    const fore = new Frame(new M3(thumb, along, thumb.cross(along)), joint);
    let hand: Frame;
    if (a.hand) {
      const y = a.hand.unit.neg, x = a.thumb.mul(side).across(y);
      hand = new Frame(new M3(x, y, x.cross(y)), end);
    } else {
      hand = new Frame(fore.r, end.add(along.mul(gripLength)));
    }
    return { upper, fore, hand, elbow: joint, open: a.open, bent: a.hand !== null };
  }

  private leg(side: number, l: Leg) {
    const from = this.hipJoint(side);
    const [joint, bend, end] = reach(from, l.ankle, thighLength, shinLength, l.knee);
    const thigh = new Frame(M3.along(from.sub(joint), bend), from);
    const shin = new Frame(M3.along(joint.sub(end), bend), joint);
    const foot = l.follow !== null ? shin.r.mul(M3.pitch(rad(l.follow - 90))) : M3.along(l.sole.neg, l.toes);
    return { thigh, shin, foot: new Frame(foot, end), knee: joint, bend: l.bend };
  }
}

/** Bends a two-bone limb so that it ends at `target`; returns the joint, the side it points to, and where it really ends. */
function reach(from: V3, target: V3, a: number, b: number, hint: V3): [V3, V3, V3] {
  const line = target.sub(from), dir = line.unit;
  const d = clamp(line.length, abs(a - b) + 0.02, a + b - 0.0015);
  const c = clamp((a * a + d * d - b * b) / (2 * a * d), -1, 1);
  const bend = hint.across(dir);
  return [from.add(dir.mul(a * c)).add(bend.mul(a * sqrt(1 - c * c))), bend, from.add(dir.mul(d))];
}
