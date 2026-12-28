import type { Take } from './move';
import type { Pose } from './pose';
import { Frame, M3, V3, abs, max, mix } from './space';

/** Colours of the gym, lit by the stage. */
export const Paints = {
  steel: 0xb9c4cb, dark: 0x707d86, frame: 0x55626b, pad: 0x3a454d, rubber: 0x2f383e, iron: 0x4a555d,
  working: 0x2a66f0, helping: 0x8fb4fa,

  /** Competition plate colours. */
  plate: (kg: number) => (kg >= 25 ? 0xd8393e : kg >= 20 ? 0x2f66dd : kg >= 15 ? 0xe9b21c : kg >= 10 ? 0x23a062 : kg >= 5 ? 0xe9edef : kg >= 2.5 ? 0xd8393e : 0x9aa6ae),
  plateRadius: (kg: number) => (kg >= 20 ? 0.215 : kg >= 15 ? 0.19 : kg >= 10 ? 0.16 : kg >= 5 ? 0.12 : kg >= 2.5 ? 0.095 : 0.075),
};

/** A solid shape. `measures`: width, height, depth and rounding of a box; radius and thickness of a disc. The same measures give the same object. */
export class Solid {
  private constructor(readonly shape: 'box' | 'rod' | 'ball' | 'disc', readonly measures: number[], /** How far it reaches from its centre. */ readonly size: number) {}

  private static readonly known = new Map<string, Solid>();
  private static make(shape: Solid['shape'], measures: number[], size: number) {
    const key = shape + measures.join();
    let s = this.known.get(key);
    if (!s) this.known.set(key, (s = new Solid(shape, measures, size)));
    return s;
  }

  /** A box with rounded edges, centred. */
  static box(w: number, h: number, d: number, round = 0.012) { return this.make('box', [w, h, d, round], max(w, h, d) / 2); }

  /** A tube of radius 1 and length 1 along y, from the origin. Stretched when drawn. */
  static readonly rod = this.make('rod', [], 1);
  static readonly ball = this.make('ball', [], 1);

  /** A weight plate around y, centred. */
  static disc(radius: number, thickness: number) { return this.make('disc', [radius, thickness], max(radius, thickness / 2)); }

  /** A flat disc around y. */
  get plate() { return this.shape === 'disc'; }
}

/** `kg` is printed on weight plates; 0 on everything else. */
export interface Prop { solid: Solid; at: Frame; scale: V3; colour: number; kg: number }

/** The equipment around the mannequin at one instant. */
export class Gear {
  readonly items: Prop[] = [];

  /** Points that must stay in the picture: plates and dumbbells, not the whole machine. */
  readonly outline: V3[] = [];

  /** Part way from the equipment of one shot to that of another, when they hold the same things. */
  static between(a: Gear, b: Gear, t: number) {
    if (a.items.length !== b.items.length) return b;
    const out = new Gear();
    b.items.forEach((q, i) => {
      const p = a.items[i];
      out.items.push({ solid: q.solid, at: new Frame(M3.between(p.at.r, q.at.r, t), mix(p.at.o, q.at.o, t)), scale: mix(p.scale, q.scale, t), colour: q.colour, kg: q.kg });
    });
    return out;
  }

  add(solid: Solid, at: V3, colour: number, { r = M3.identity, scale = V3.one, kg = 0 }: { r?: M3; scale?: V3; kg?: number } = {}) {
    this.items.push({ solid, at: new Frame(r, at), scale, colour, kg });
    return this;
  }

  box(centre: V3, w: number, h: number, d: number, colour: number, { r = M3.identity, round = 0.012 }: { r?: M3; round?: number } = {}) {
    return this.add(Solid.box(w, h, d, round), centre, colour, { r });
  }

  rod(a: V3, b: V3, radius: number, colour: number, _: { around?: number } = {}) {
    const line = b.sub(a), length = line.length;
    if (length < 1e-4) return this;
    return this.add(Solid.rod, a, colour, { r: M3.along(line, abs(line.y) > 0.9 * length ? V3.forward : V3.up), scale: new V3(radius, length, radius) });
  }

  disc(centre: V3, axis: V3, radius: number, thickness: number, colour: number, { kg = 0 }: { kg?: number } = {}) {
    return this.add(Solid.disc(radius, thickness), centre, colour, { kg, r: M3.along(axis, abs(axis.y) > 0.9 ? V3.forward : V3.up) });
  }

  cable(a: V3, b: V3) { return this.rod(a, b, 0.006, Paints.steel); }

  /** A bar with its plates. `plates` are for one side, heaviest first. */
  barbell(centre: V3, { axis = V3.left, plates = [20], length = 2, inside = 0.62 }: { axis?: V3; plates?: readonly number[]; length?: number; inside?: number } = {}) {
    const a = axis.unit, at = (x: number) => centre.add(a.mul(x));
    this.rod(at(-length / 2), at(length / 2), 0.0145, Paints.steel);
    for (const s of [1, -1]) {
      this.rod(at(s * inside), at((s * length) / 2), 0.025, Paints.steel);
      this.disc(at(s * (inside - 0.008)), a, 0.04, 0.022, Paints.dark);
      let x = inside + 0.008;
      for (const kg of plates.slice(0, 5)) {
        const thick = kg >= 15 ? 0.046 : kg >= 5 ? 0.034 : 0.024, r = Paints.plateRadius(kg);
        x += thick / 2;
        this.disc(at(s * x), a, r, thick, Paints.plate(kg), { kg });
        this.disc(at(s * x), a, 0.045, thick + 0.016, Paints.steel);
        for (const d of [new V3(0, r, 0), new V3(0, -r, 0), new V3(0, 0, r), new V3(0, 0, -r)]) this.outline.push(at(s * x).add(d.across(a).mul(r)));
        x += thick / 2 + 0.004;
      }
    }
    return this;
  }

  dumbbell(centre: V3, axis: V3, { size = 1 }: { size?: number } = {}) {
    const a = axis.unit, at = (x: number) => centre.add(a.mul(x));
    this.outline.push(at(0.13 * size), at(-0.13 * size));
    this.rod(at(-0.075), at(0.075), 0.015, Paints.steel);
    for (const s of [1, -1]) {
      this.disc(at(s * (0.075 + 0.03 * size)), a, 0.058 * size, 0.062 * size, Paints.iron);
      this.disc(at(s * (0.075 + 0.03 * size)), a, 0.026 * size, 0.066 * size, Paints.steel);
    }
    return this;
  }

  kettlebell(grip: V3, down: V3) {
    const d = down.unit, side = V3.left.across(d);
    this.rod(grip.sub(side.mul(0.055)), grip.add(side.mul(0.055)), 0.016, Paints.iron);
    for (const s of [1, -1]) this.rod(grip.add(side.mul(s * 0.055)), grip.add(side.mul(s * 0.07)).add(d.mul(0.075)), 0.016, Paints.iron);
    const c = grip.add(d.mul(0.165));
    this.add(Solid.ball, c, Paints.iron, { scale: new V3(0.1, 0.1, 0.1) });
    this.disc(c.add(d.mul(0.088)), d, 0.055, 0.022, Paints.iron);
    this.outline.push(c.add(d.mul(0.1)), c.add(V3.forward.mul(0.1)));
    return this;
  }

  /** A padded board: `from` and `to` are the middle of its short edges, on the surface the body touches. */
  pad(from: V3, to: V3, facing: V3, { width = 0.28, thickness = 0.07, colour = Paints.pad }: { width?: number; thickness?: number; colour?: number } = {}) {
    const line = to.sub(from), up = facing.across(line.unit);
    return this.box(from.add(to).mul(0.5).sub(up.mul(thickness / 2)), width, line.length, thickness, colour, { r: M3.along(line, up), round: 0.022 });
  }

  legs(top: V3, { spread = 0.22, colour = Paints.frame }: { spread?: number; colour?: number } = {}) {
    return this.rod(top, new V3(top.x, 0.03, top.z), 0.025, colour).box(new V3(top.x, 0.02, top.z), spread * 2, 0.04, 0.06, colour);
  }

  /** A cable column with a pulley at `pulley`. The column stands `back` behind it (along z). */
  column(pulley: V3, { back = 0.12, height = 2.1 }: { back?: number; height?: number } = {}) {
    const z = pulley.z + back;
    return this.box(new V3(pulley.x, height / 2, z + Math.sign(back) * 0.05), 0.1, height, 0.08, Paints.frame)
      .box(new V3(pulley.x, 0.025, z), 0.5, 0.05, 0.36, Paints.frame)
      .rod(pulley, new V3(pulley.x, pulley.y, z), 0.014, Paints.dark)
      .disc(pulley, V3.left, 0.045, 0.024, Paints.dark);
  }

  // Pieces that follow the body.

  bar(p: Pose, k: Take, { length = 1.76, inside = 0.6 }: { length?: number; inside?: number } = {}) {
    return this.barbell(p.grip(1).add(p.grip(-1)).mul(0.5), { axis: p.grip(1).sub(p.grip(-1)), plates: k.plates!, length, inside });
  }

  dumbbells(p: Pose, { size = 1, left = true, right = true }: { size?: number; left?: boolean; right?: boolean } = {}) {
    if (left) this.dumbbell(p.grip(1), p.handle(1), { size });
    if (right) this.dumbbell(p.grip(-1), p.handle(-1), { size });
    return this;
  }

  /** A short handle in one hand. */
  grab(p: Pose, side: number, { length = 0.13, colour = Paints.dark }: { length?: number; colour?: number } = {}) {
    const g = p.grip(side), a = p.handle(side);
    return this.rod(g.sub(a.mul(length / 2)), g.add(a.mul(length / 2)), 0.015, colour);
  }

  stool(hip: V3, { back = 0.17, front = 0.24, width = 0.36 }: { back?: number; front?: number; width?: number } = {}) {
    const y = hip.y - 0.1;
    return this.pad(new V3(0, y, hip.z - back), new V3(0, y, hip.z + front), V3.up, { width }).legs(new V3(0, y - 0.07, hip.z + (front - back) / 2));
  }

  /** A padded back that follows the torso of `p`, from the hips up to `to`. */
  backrest(p: Pose, { from = -0.02, to = 0.52, width = 0.3 }: { from?: number; to?: number; width?: number } = {}) {
    return this.pad(p.pelvis.of(new V3(0, from, -0.112)), p.pelvis.of(new V3(0, to, -0.112)), p.pelvis.r.z, { width });
  }

  /** A bench along z, its top at `y`. */
  bench(y: number, from: number, to: number, { width = 0.28 }: { width?: number } = {}) {
    this.pad(new V3(0, y, from), new V3(0, y, to), V3.up, { width });
    for (const z of [from + (to - from) * 0.14, from + (to - from) * 0.86]) this.legs(new V3(0, y - 0.07, z), { spread: 0.2 });
    return this;
  }

  roller(centre: V3, { half = 0.17, radius = 0.052, axis = V3.left }: { half?: number; radius?: number; axis?: V3 } = {}) {
    return this.rod(centre.sub(axis.mul(half)), centre.add(axis.mul(half)), radius, Paints.pad);
  }

  /** A stack of weights, for machines: `lift` raises the top ones. */
  stack(foot: V3, lift: number) {
    for (let i = 0; i < 9; i++) this.box(new V3(foot.x, 0.09 + i * 0.062 + (i >= 4 ? lift : 0), foot.z), 0.26, 0.052, 0.15, i >= 4 ? Paints.dark : Paints.iron, { round: 0.006 });
    for (const s of [1, -1]) this.rod(new V3(foot.x + s * 0.09, 0.03, foot.z), new V3(foot.x + s * 0.09, 1.45, foot.z), 0.01, Paints.steel);
    return this.box(new V3(foot.x, 0.025, foot.z), 0.36, 0.05, 0.26, Paints.frame).box(new V3(foot.x, 1.47, foot.z), 0.36, 0.06, 0.12, Paints.frame);
  }
}
