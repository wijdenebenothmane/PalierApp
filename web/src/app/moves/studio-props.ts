import { BufferAttribute, BufferGeometry, Color, DataTexture, LinearFilter, LinearMipmapLinearFilter, MeshStandardMaterial, NoColorSpace, RepeatWrapping, SRGBColorSpace, Texture } from 'three';
import { anatomy } from './actor';
import { pixels } from './figure-mesh';
import { Paints, Prop, Solid } from './props';
import { Random } from './random';
import { clamp } from './space';

type Bytes = Uint8Array<ArrayBuffer>;
type Point = readonly [radius: number, height: number];

/** A picture for the graphics chip. `colour`: it holds colours for the screen, and not measures. */
export function texture(data: Bytes, width: number, height: number, colour: boolean) {
  const t = new DataTexture(data, width, height);
  t.colorSpace = colour ? SRGBColorSpace : NoColorSpace;
  t.wrapS = t.wrapT = RepeatWrapping;
  t.magFilter = LinearFilter;
  t.minFilter = LinearMipmapLinearFilter;
  t.generateMipmaps = true;
  t.anisotropy = 4;
  t.needsUpdate = true;
  return t;
}

/** Shapes and materials of the equipment and the floor, for studio.ts. */
export class PropMaker {
  private readonly random = new Random(7);
  private readonly grain = texture(relief(128, noise(128, this.random, 3), 0.55), 128, 128, false);
  private readonly leather = texture(relief(192, cells(192, 13, this.random), 2.4), 192, 192, false);
  private readonly bar: Texture;
  private readonly barFinish: Texture;
  readonly floorLook: MeshStandardMaterial;
  readonly floor = floor();

  private constructor(private readonly prints: ReadonlyMap<number, Texture>) {
    const [bar, finish] = barPixels();
    this.bar = texture(bar, 4, 512, true);
    this.barFinish = texture(finish, 4, 512, false);
    const map = texture(flecks(512, this.random), 512, 512, true), normalMap = texture(relief(256, noise(256, this.random, 2), 0.9), 256, 256, false);
    this.floorLook = new MeshStandardMaterial({ map, normalMap, metalness: 0, roughness: 0.86, transparent: true, vertexColors: true });
    this.floorLook.normalScale.set(1, -1);
  }

  static async make() {
    return new PropMaker(await faces());
  }

  // ── Materials ──

  private readonly looks = new Map<string, MeshStandardMaterial>();

  look(p: Prop) {
    const key = `${p.colour} ${p.kg} ${p.solid.shape}`;
    let m = this.looks.get(key);
    if (!m) this.looks.set(key, (m = this.paint(p)));
    return m;
  }

  private paint({ colour, kg, solid }: Prop) {
    const make = (color: number, metalness: number, roughness: number, normalMap: Texture | null = null, depth = 1, more: { map?: Texture; roughnessMap?: Texture; metalnessMap?: Texture } = {}) => {
      const m = new MeshStandardMaterial({ color: new Color(color), metalness, roughness, normalMap, ...more });
      // Pictures run downwards, and these shapes bring no directions of their own.
      m.normalScale.set(depth, -depth);
      return m;
    };
    const print = this.prints.get(kg);
    if (print) return make(0xffffff, 0, 0.5, this.grain, 0.35, { map: print });
    switch (colour) {
      case Paints.steel:
        return solid.shape === 'rod' ? make(0xffffff, 1, 1, null, 1, { map: this.bar, roughnessMap: this.barFinish, metalnessMap: this.barFinish }) : make(0xc6ced3, 1, 0.3);
      case Paints.dark:
        return make(colour, 0.85, 0.42);
      case Paints.frame:
        return make(colour, 0.25, 0.46, this.grain, 0.5);
      case Paints.pad:
        return make(0x2a3238, 0, 0.5, this.leather, 0.8);
      case Paints.rubber:
      case Paints.iron:
        return make(0x343d43, 0.15, 0.62, this.grain, 0.9);
      default:
        return make(colour, 0, 0.5, this.grain, 0.35);
    }
  }

  // ── Shapes ──

  private readonly shapes = new Map<Solid, BufferGeometry>();

  geometry({ solid }: Prop) {
    let g = this.shapes.get(solid);
    if (!g) this.shapes.set(solid, (g = shape(solid)));
    return g;
  }
}

const { PI, sin, cos, min, max } = Math;
const steps = <T>(n: number, f: (i: number) => T) => Array.from({ length: n + 1 }, (_, i) => f(i));

function shape({ shape, measures }: Solid) {
  switch (shape) {
    case 'rod': return lathe([[[0, 0], [1, 0]], [[1, 0], [1, 1]], [[1, 1], [0, 1]]], 28, true);
    case 'ball': return lathe([steps(20, (i) => [sin((PI * i) / 20), -cos((PI * i) / 20)])], 36);
    case 'box': return box(measures);
    case 'disc': return disc(measures[0], measures[1]);
  }
}

const rounded = (r: number, y: number, edge: number, up: boolean) =>
  steps(5, (i): Point => {
    const a = ((PI / 2) * i) / 5;
    return up ? [r - edge + edge * sin(a), y - edge + edge * cos(a)] : [r - edge + edge * cos(a), y + edge - edge * sin(a)];
  });

/** A bumper plate has a raised rim and hub around a hollow web; small discs only a rounded edge. */
function disc(r: number, thickness: number) {
  const h = thickness / 2, edge = min(0.009, h * 0.55), low = rounded(r, -h, edge, false), high = rounded(r, h, edge, true);
  const side: Point[] = [low[0], high[high.length - 1]], under = low.toReversed();
  if (r < 0.07) {
    return lathe([
      [[0, -h], [r * 0.62, -h]],
      [[r * 0.62, -h], [r * 0.7, -h * 0.97], ...under],
      side,
      [...high.toReversed(), [r * 0.7, h * 0.97], [r * 0.62, h]],
      [[r * 0.62, h], [0, h]],
    ], 48);
  }
  const web = h * 0.62, hub = r * 0.34;
  const face = (s: number): Point[][] => [
    [[0, s * h * 0.96], [hub, s * h * 0.96]],
    [[hub, s * h * 0.96], [hub + r * 0.05, s * web]],
    [[hub + r * 0.05, s * web], [r * 0.76, s * web]],
    [[r * 0.76, s * web], [r * 0.81, s * h]],
    [[r * 0.81, s * h], ...(s < 0 ? under : high)],
  ];
  return lathe([...face(-1), side, ...face(1).toReversed().map((part) => part.toReversed())], 72);
}

/**
 * Turns outlines, given as (radius, height) from bottom to top, around y. Corners between two outlines stay sharp.
 * Pictures lie flat on it, seen from above and from below; `tall` ones run along y instead.
 */
function lathe(outlines: readonly (readonly Point[])[], around: number, tall = false) {
  const p: number[] = [], n: number[] = [], uv: number[] = [], t: number[] = [], reach = max(...outlines.flat().map((q) => q[0]));
  for (const line of outlines) {
    const base = p.length / 3;
    line.forEach(([r, y], j) => {
      const a = line[max(0, j - 1)], b = line[min(line.length - 1, j + 1)];
      let out = b[1] - a[1], up = a[0] - b[0];
      const l = Math.hypot(out, up);
      [out, up] = l < 1e-9 ? [0, 1] : [out / l, up / l];
      for (let i = 0; i <= around; i++) {
        const c = cos((2 * PI * i) / around), s = sin((2 * PI * i) / around);
        p.push(r * c, y, r * s);
        n.push(out * c, up, out * s);
        if (tall) uv.push(i / around, y);
        else uv.push(0.5 - ((up >= 0 ? 1 : -1) * r * c) / reach / 2, 0.5 - (r * s) / reach / 2);
      }
    });
    for (let j = 0; j < line.length - 1; j++) {
      for (let i = 0; i < around; i++) {
        const a = base + j * (around + 1) + i, c = a + around + 1;
        t.push(a, c, c + 1, a, c + 1, a + 1);
      }
    }
  }
  return mesh(p, n, uv, t);
}

function box(measures: readonly number[]) {
  const half = measures.slice(0, 3).map((m) => m / 2), r = min(measures[3], min(...half) * 0.98);
  const p: number[] = [], n: number[] = [], uv: number[] = [], t: number[] = [];
  // Even steps around the rounding.
  const bend = steps(3, (i) => r * Math.tan(((PI / 4) * i) / 3)), ticks = (h: number) => [...bend.toReversed().map((b) => -h + r - b), ...bend.map((b) => h - r + b)];
  for (let axis = 0; axis < 3; axis++) {
    const u = (axis + 1) % 3, v = (axis + 2) % 3, us = ticks(half[u]), vs = ticks(half[v]);
    for (const side of [1, -1]) {
      const base = p.length / 3;
      for (const a of us) {
        for (const b of vs) {
          const q = [0, 0, 0];
          q[axis] = side * half[axis];
          q[u] = a;
          q[v] = b;
          const c = q.map((x, i) => clamp(x, -half[i] + r, half[i] - r)), m = q.map((x, i) => x - c[i]), l = Math.hypot(...m);
          for (let i = 0; i < 3; i++) {
            n.push(m[i] / l);
            p.push(c[i] + (m[i] / l) * r);
          }
          uv.push(a / 0.16, b / 0.16);
        }
      }
      for (let i = 0; i < us.length - 1; i++) {
        for (let j = 0; j < vs.length - 1; j++) {
          const a = base + i * vs.length + j, b = a + vs.length;
          if (side > 0) t.push(a, b, b + 1, a, b + 1, a + 1);
          else t.push(a, b + 1, b, a, a + 1, b + 1);
        }
      }
    }
  }
  return mesh(p, n, uv, t);
}

function mesh(p: number[], n: number[], uv: number[], t: number[], colours?: number[]) {
  const g = new BufferGeometry(), put = (name: string, values: number[], size: number) => g.setAttribute(name, new BufferAttribute(new Float32Array(values), size));
  put('position', p, 3);
  put('normal', n, 3);
  put('uv', uv, 2);
  if (colours) put('color', colours, 4);
  g.setIndex(t);
  return g;
}

/** The rubber floor, one unit around: solid under the mannequin, fading out towards its edge. */
function floor() {
  const p: number[] = [], n: number[] = [], uv: number[] = [], c: number[] = [], t: number[] = [], around = 64;
  [0, 0.35, 0.6, 0.7, 0.78, 0.85, 0.91, 0.96, 1].forEach((r, j) => {
    const clear = clamp((r - 0.55) / 0.45, 0, 1), solid = 1 - clear * clear * (3 - 2 * clear);
    for (let i = 0; i <= around; i++) {
      const x = r * cos((2 * PI * i) / around), z = r * sin((2 * PI * i) / around);
      p.push(x, 0, z);
      n.push(0, 1, 0);
      uv.push(x * 1.4, z * 1.4);
      c.push(1, 1, 1, solid);
      if (j === 0 || i === around) continue;
      const q = j * (around + 1) + i, inner = q - around - 1;
      t.push(inner, inner + 1, q + 1, inner, q + 1, q);
    }
  });
  return mesh(p, n, uv, t, c);
}

// ── Pictures ──

/** Smooth noise that repeats, from 0 to 1; `cell` is the size of its grains in pixels. */
function noise(size: number, random: Random, cell: number) {
  const g = Math.floor(size / cell), dots = Float64Array.from({ length: g * g }, () => random.double()), out = new Float64Array(size * size);
  const ease = (k: number) => k * k * (3 - 2 * k), at = (p: number, q: number) => dots[(q % g) * g + (p % g)];
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const u = (x * g) / size, v = (y * g) / size, i = Math.floor(u), j = Math.floor(v), a = ease(u - i), b = ease(v - j);
      out[y * size + x] = (at(i, j) * (1 - a) + at(i + 1, j) * a) * (1 - b) + (at(i, j + 1) * (1 - a) + at(i + 1, j + 1) * a) * b;
    }
  }
  return out;
}

/** The grain of leather: small cushions with creases between them. Repeats too. */
function cells(size: number, across: number, random: Random) {
  const seeds = Array.from({ length: across * across }, () => [random.double(), random.double()]), out = new Float64Array(size * size);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const u = (x * across) / size, v = (y * across) / size, i = Math.floor(u), j = Math.floor(v);
      let first = 9, second = 9;
      for (let q = j - 1; q <= j + 1; q++) {
        for (let p = i - 1; p <= i + 1; p++) {
          const s = seeds[((q + across) % across) * across + ((p + across) % across)], dx = p + s[0] - u, dy = q + s[1] - v, d = Math.sqrt(dx * dx + dy * dy);
          if (d < first) {
            second = first;
            first = d;
          } else if (d < second) second = d;
        }
      }
      out[y * size + x] = min(1, (second - first) * 2.6);
    }
  }
  return out;
}

function relief(size: number, height: Float64Array, depth: number) {
  const out = new Uint8Array(size * size * 4), at = (p: number, q: number) => height[((q + size) % size) * size + ((p + size) % size)];
  for (let y = 0, o = 0; y < size; y++) {
    for (let x = 0; x < size; x++, o += 4) {
      const a = (at(x - 1, y) - at(x + 1, y)) * depth, b = (at(x, y + 1) - at(x, y - 1)) * depth, l = Math.sqrt(a * a + b * b + 1);
      out[o] = Math.round(128 + (127 * a) / l);
      out[o + 1] = Math.round(128 + (127 * b) / l);
      out[o + 2] = Math.round(128 + 127 / l);
      out[o + 3] = 255;
    }
  }
  return out;
}

/** A barbell from end to end: rough where hands go, polished elsewhere, with the rings that tell where to hold it. */
function barPixels(): [Bytes, Bytes] {
  const colour = new Uint8Array(4 * 512 * 4), finish = new Uint8Array(4 * 512 * 4);
  for (let y = 0, o = 0; y < 512; y++) {
    const out = Math.abs(y / 511 - 0.5) * 2; // from the middle to the end
    const grip = (out > 0.1 && out < 0.6 && Math.abs(out - 0.405) > 0.006) || out < 0.06;
    for (let x = 0; x < 4; x++, o += 4) {
      colour.set(grip ? [150, 158, 164, 255] : [200, 208, 213, 255], o);
      finish.set([0, grip ? 118 : 62, 255, 255], o);
    }
  }
  return [colour, finish];
}

/** Black rubber tiles with flecks of grey and blue. */
function flecks(size: number, random: Random) {
  const out = new Uint8Array(size * size * 4);
  for (let o = 0; o < out.length; o += 4) {
    const k = random.int(7);
    out[o] = 40 + k;
    out[o + 1] = 48 + k;
    out[o + 2] = 54 + k;
    out[o + 3] = 255;
  }
  for (let f = 0; f < 2600; f++) {
    const x = random.int(size), y = random.int(size), blue = random.int(4) === 0, k = 24 + random.int(46);
    const colour = blue ? [34 + Math.floor(k / 3), 62 + (k >> 1), 110 + k, 255] : [50 + k, 58 + k, 64 + k, 255];
    // The end is drawn anew each time round, as in Flutter.
    for (let d = 0; d < 2 + random.int(5); d++) {
      const row = (y + random.int(3)) % size;
      out.set(colour, (row * size + ((x + random.int(3)) % size)) * 4);
    }
  }
  return out;
}

/** The faces of the plates, painted by tools/mannequin/plates.py. */
async function faces() {
  const kinds = [25, 20, 15, 10, 5], all = await pixels(await anatomy.file('plates.webp')), size = Math.round(Math.sqrt(all.length / 4 / kinds.length)), wide = size * kinds.length;
  return new Map(
    kinds.map((kg, i) => {
      const face = new Uint8Array(size * size * 4);
      for (let y = 0; y < size; y++) face.set(all.subarray((y * wide + i * size) * 4, (y * wide + (i + 1) * size) * 4), y * size * 4);
      return [kg, texture(face, size, size, true)] as const;
    }),
  );
}
