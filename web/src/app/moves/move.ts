import { Camera, Lens, axes } from './lens';
import type { Pose } from './pose';
import { Gear, Paints } from './props';
import { V3, abs, clamp, max, min, mix, part } from './space';

/** Muscles that can light up, in the order used by tools/mannequin/build_body.py. */
export const REGIONS = ['none', 'chest', 'lats', 'traps', 'midBack', 'lowerBack', 'frontDelt', 'sideDelt', 'rearDelt', 'biceps', 'triceps', 'forearms', 'quads', 'hamstrings', 'adductors', 'glutes', 'calves', 'abs', 'obliques'] as const;
export type Region = (typeof REGIONS)[number];

/** A sentence in English and in French. */
export type Say = readonly [en: string, fr: string];

/** What can go wrong. Each movement knows how to show the ones it lists. */
export type Flaw = 'half' | 'rush' | 'roundBack' | 'arch' | 'swing' | 'shrug' | 'flare' | 'elbows' | 'kneesIn' | 'heels' | 'sag' | 'drift' | 'neck' | 'wrists' | 'lock';

/** Where to look when something goes wrong. */
export type Spot = 'hands' | 'elbows' | 'shoulders' | 'neck' | 'back' | 'hips' | 'knees' | 'feet';

export class Mistake {
  constructor(readonly flaw: Flaw, readonly spot: Spot, readonly title: Say, readonly fix: Say) {}
}

/** Everything visible at one instant. */
export class Shot {
  constructor(readonly pose: Pose, readonly gear: Gear) {}
}

/** One instant to draw: how far into the movement, what goes wrong, and the plates on the bar. */
export class Take {
  readonly flaw: Flaw | null;
  /** For one side, heaviest first. The movement has its own usual load when null. */
  readonly plates: readonly number[] | null;

  constructor(readonly t: number, { flaw = null, plates = null }: { flaw?: Flaw | null; plates?: readonly number[] | null } = {}) {
    this.flaw = flaw;
    this.plates = plates;
  }

  at(a: number, b: number) { return a + (b - a) * this.t; }
  move(a: V3, b: V3) { return mix(a, b, this.t); }

  /** `amount` when showing that mistake, nothing otherwise. */
  by(f: Flaw, amount: number) { return f === this.flaw ? amount : 0; }
}

export type Glow = ReadonlyMap<Region, readonly [colour: number, strength: number]>;

export interface MoveSpec {
  act: (k: Take) => Shot;
  works: readonly Region[];
  helps?: readonly Region[];
  /** Best angle to understand the movement. */
  yaw?: number;
  pitch?: number;
  /** True when the first half is the easy one: down in a squat, down in a bench press. */
  lowerFirst?: boolean;
  /** 1 or -1 when only one side works. */
  near?: number;
  speed?: number;
  zoom?: number;
  focus?: V3 | null;
  /** Loaded with plates: the picture can show the weight you are about to lift. */
  bar?: boolean;
  /** Plates on each side when nobody's weight is known. */
  plates?: readonly number[];
  /** What the two halves are called, when up and down or effort and return do not fit. */
  names?: readonly [Say, Say] | null;
  /** Whether to draw the path of the hands. */
  path?: boolean;
  setup: Say;
  go: Say;
  back: Say;
  wrong: readonly Mistake[];
}

/** The way people move when nothing disturbs them: speed and force both start and end at nothing. */
function glide(t: number, from: number, to: number) {
  const x = clamp((t - from) / (to - from), 0, 1);
  return x * x * x * (10 - 15 * x + 6 * x * x);
}

/** A curve through (second, value) points, level at each of them. */
function through(s: number, points: [number, number][]) {
  for (let i = 1; i < points.length; i++) {
    const a = points[i - 1], b = points[i];
    if (s <= b[0]) return a[1] + (b[1] - a[1]) * part(s, a[0], b[0]);
  }
  return points[points.length - 1][1];
}

const modulo = (a: number, b: number) => ((a % b) + b) % b;

export class Move {
  /** Seconds between the two halves. Short: the body slows down long before it turns around, and never freezes. */
  static readonly pause = 0.18;

  readonly spec: Required<MoveSpec>;

  constructor(readonly slug: string, spec: MoveSpec) {
    this.spec = { helps: [], yaw: 40, pitch: 9, lowerFirst: false, near: 0, speed: 1, zoom: 1, focus: null, bar: false, plates: [20], names: null, path: true, ...spec };
  }

  shot(k: Take) {
    const { act, lowerFirst, plates } = this.spec;
    return act(new Take(k.flaw === 'half' ? k.t * (lowerFirst ? 0.45 : 0.5) : k.t, { flaw: k.flaw, plates: k.plates ?? plates }));
  }

  get firstName(): Say { return this.spec.names?.[0] ?? (this.spec.lowerFirst ? ['On the way down', 'À la descente'] : ['The effort', "L'effort"]); }
  get secondName(): Say { return this.spec.names?.[1] ?? (this.spec.lowerFirst ? ['On the way up', 'À la remontée'] : ['The way back', 'Le retour']); }

  // One repetition: the effort takes about a second, the way back is slower.
  firstHalf(flaw: Flaw | null = null) { return ((this.spec.lowerFirst ? 1.9 : 1.1) / this.spec.speed) * (flaw === 'rush' && this.spec.lowerFirst ? 0.24 : 1); }
  secondHalf(flaw: Flaw | null = null) { return ((this.spec.lowerFirst ? 1.1 : 1.9) / this.spec.speed) * (flaw === 'rush' && !this.spec.lowerFirst ? 0.24 : 1); }

  /** Seconds for one repetition. */
  cycle(flaw: Flaw | null = null) { return this.firstHalf(flaw) + this.secondHalf(flaw) + 2 * Move.pause; }

  /** How far into the movement after `seconds`, from 0 (start) to 1 (other end). */
  progress(seconds: number, flaw: Flaw | null = null) {
    const first = this.firstHalf(flaw), second = this.secondHalf(flaw), { pause } = Move;
    let s = modulo(seconds, this.cycle(flaw));
    if (s < pause) return 0;
    s -= pause;
    if (s < first) return glide(s, 0, first);
    s -= first;
    return s < pause ? 1 : 1 - glide(s - pause, 0, second);
  }

  /** How hard the muscles work after `seconds`, from 0 to 1: most when the load goes up, less when it is let down. */
  effort(seconds: number, flaw: Flaw | null = null) {
    const { pause } = Move, first = this.firstHalf(flaw), second = this.secondHalf(flaw), end = this.cycle(flaw), turn = pause + first;
    return through(modulo(seconds, end), this.spec.lowerFirst
      ? [[0, 0.35], [pause + first * 0.6, 0.55], [turn + pause * 0.5, 0.8], [turn + pause + second * 0.3, 1], [end - second * 0.25, 0.8], [end, 0.35]]
      : [[0, 0.35], [pause + first * 0.35, 1], [turn, 0.95], [turn + pause + second * 0.4, 0.6], [end, 0.35]]);
  }

  /** How full the lungs are: in during the easy half, out during the effort, as the instructions say. */
  breath(seconds: number, flaw: Flaw | null = null) {
    const end = this.cycle(flaw), s = modulo(seconds, end), turn = Move.pause * 1.5 + this.firstHalf(flaw), x = s < turn ? part(s, 0, turn) : 1 - part(s, turn, end);
    return this.spec.lowerFirst ? x : 1 - x;
  }

  /** Which half of the repetition `seconds` falls in: 0 for the first, 1 for the way back. */
  half(seconds: number, flaw: Flaw | null = null) { return modulo(seconds, this.cycle(flaw)) < Move.pause * 1.5 + this.firstHalf(flaw) ? 0 : 1; }

  get glow(): Glow {
    return new Map<Region, readonly [number, number]>([
      ...this.spec.helps.map((r) => [r, [Paints.helping, 0.85]] as const),
      ...this.spec.works.map((r) => [r, [Paints.working, 1]] as const),
    ]);
  }

  private _outline?: V3[];
  private _wide?: V3[];

  /** The outline of the whole movement, to frame it from any side. */
  private get outline() { return (this._outline ??= [0, 0.35, 0.7, 1].flatMap((t) => extent(this.shot(new Take(t))))); }

  /** The same with the mistakes, which may reach further. */
  private get wide() {
    return (this._wide ??= [...this.outline, ...this.spec.wrong.flatMap((m) => [0, 0.5, 1].flatMap((t) => extent(this.shot(new Take(t, { flaw: m.flaw })))))]);
  }

  /** Fits the movement in a picture of proportions `aspect` (width over height), seen from `yaw`. A larger figure needs more `room`. */
  camera({ yaw = this.spec.yaw, pitch = this.spec.pitch, aspect = 1, wide = false, room = 1 }: { yaw?: number; pitch?: number; aspect?: number; wide?: boolean; room?: number } = {}): Camera {
    const { f, r, u } = axes(yaw, pitch), points = wide ? this.wide : this.outline;
    let left = 1e9, right = -1e9, low = 1e9, high = -1e9, near = -1e9, far = 1e9;
    for (const q of points) {
      const a = q.dot(r), b = q.dot(u), c = q.dot(f);
      left = min(left, a);
      right = max(right, a);
      low = min(low, b);
      high = max(high, b);
      near = max(near, c);
      far = min(far, c);
    }
    const centre = r.mul((left + right) / 2).add(u.mul((low + high) / 2)).add(f.mul((near + far) / 2));
    const half = max((right - left) / 2 / max(aspect, 1), ((high - low) / 2) * min(aspect, 1)) + 0.05;
    let reach = half * 1.05;
    // What is near the viewer looks larger: step back until it fits as well.
    for (let i = 0; i < 3; i++) {
      const distance = reach * Lens.distance;
      for (const q of points) {
        const d = q.sub(centre), larger = distance / (distance - d.dot(f));
        reach = max(reach, max(abs(d.dot(r)) / max(aspect, 1), abs(d.dot(u)) * min(aspect, 1)) * larger + 0.065);
      }
    }
    return { yaw, pitch, centre: this.spec.focus ?? centre, reach: (reach / this.spec.zoom) * room };
  }

  private get sides() { return [...(this.spec.near >= 0 ? [0] : []), ...(this.spec.near <= 0 ? [1] : [])]; }

  /** Where to look for a mistake. */
  look(spot: Spot, p: Pose): V3[] {
    const both = (at: (i: number) => V3) => this.sides.map(at);
    switch (spot) {
      case 'hands': return both((i) => p.limbs[i].hand.of(new V3(0, -0.075, 0)));
      case 'elbows': return both((i) => p.limbs[i].elbow);
      case 'shoulders': return both((i) => p.shoulder(i === 0 ? 1 : -1));
      case 'neck': return [p.head.of(new V3(0, 0.02, 0))];
      case 'back': return [p.abdomen.of(new V3(0, 0.08, -0.05))];
      case 'hips': return [p.hip];
      case 'knees': return both((i) => p.legFrames[i].knee);
      case 'feet': return both((i) => p.legFrames[i].foot.of(new V3(0, -0.05, -0.02)));
    }
  }

  private readonly paths = new Map<Flaw | null, V3[][]>();

  /** Path of the hands over the movement. */
  trace(flaw: Flaw | null) {
    let known = this.paths.get(flaw);
    if (!known) {
      const poses = Array.from({ length: 13 }, (_, s) => this.shot(new Take(s / 12, { flaw })).pose);
      this.paths.set(flaw, (known = this.sides.map((i) => poses.map((p) => p.limbs[i].hand.of(new V3(0, -0.075, 0))))));
    }
    return known;
  }
}

function extent({ pose: p, gear }: Shot) {
  const out = [p.head.of(new V3(0, 0.3, 0.02)), p.head.of(new V3(0, 0.12, 0.13)), p.head.of(new V3(0, 0.12, -0.12)), p.pelvis.of(new V3(0, 0, -0.12)), p.chest.of(new V3(0, 0.1, -0.13))];
  for (const side of [0, 1]) {
    const arm = p.limbs[side], leg = p.legFrames[side];
    out.push(arm.elbow, arm.hand.of(new V3(0, -0.12, 0)), leg.knee, leg.foot.of(new V3(0, -0.08, -0.07)), leg.foot.of(new V3(0, -0.08, 0.2)));
  }
  return [...out, ...gear.outline];
}
