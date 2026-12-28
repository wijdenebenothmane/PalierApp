import type { Actor } from './actor';
import { Figure, MIDDLE, SIDE, fingerJoints } from './figure';
import { Lens } from './lens';
import { Glow, Move, REGIONS, Take } from './move';
import { Build, usualBuild } from './pose';
import { Frame, M3, V3 } from './space';

type Put = (joint: number, at: Frame, scale: V3) => void;

const middle = MIDDLE.length, side = SIDE.length + fingerJoints;

/**
 * The sculpted body, ready for the graphics chip: written by tools/mannequin/export.py for the left half, completed here, or
 * by own_figure.py and people_paint.py as a whole.
 */
export class FigureMesh {
  static readonly stride = 26;
  static readonly joints = middle + 2 * side;

  private constructor(
    readonly points: number,
    /** For each point: place 3, normal 3, picture 2 + 2, colour 4, tangent 4, joints 4, weights 4. */
    readonly vertices: Float32Array<ArrayBuffer>,
    readonly triangles: Uint16Array<ArrayBuffer>,
    /** Finger joints in the space of the left hand: as sculpted, closed around a bar, open. */
    private readonly fingers: Frame[][],
    /** Of the body it was made for, see `Actor.build`. */
    readonly build: Build,
  ) {}

  static parse(bytes: Uint8Array, build = usualBuild) {
    const data = new DataView(bytes.buffer, bytes.byteOffset, bytes.length), { stride, joints } = this;
    // Whole figures with more than 65535 triangles are PLF3: their number comes last, as four bytes.
    const kind = data.getUint32(0), many = kind === 0x504c4633;
    if (kind !== 0x504c4631 && kind !== 0x504c4632 && !many) throw new Error('Not a figure file');
    const halves = kind === 0x504c4631 ? 2 : 1;
    const n = data.getUint16(4, true), t = many ? data.getUint32(8, true) : data.getUint16(6, true), counts = many ? 6 : 8;
    if (data.getUint8(counts) !== middle || data.getUint8(counts + 1) !== side) throw new Error('The figure has other joints than figure.ts');
    let at = many ? 12 : 10;
    const i16 = () => data.getInt16((at += 2) - 2, true);
    const direction = () => {
      const x = i16() / 32767, y = i16() / 32767, z = 1 - Math.abs(x) - Math.abs(y);
      return z >= 0 ? new V3(x, y, z).unit : new V3((1 - Math.abs(y)) * (x < 0 ? -1 : 1), (1 - Math.abs(x)) * (y < 0 ? -1 : 1), z).unit;
    };

    const v = new Float32Array(halves * n * stride), half = n * stride;
    for (let o = 0; o < half; o += stride) {
      v[o] = i16() / 16000;
      v[o + 1] = i16() / 16000;
      v[o + 2] = i16() / 16000;
      v.fill(1, o + 10, o + 14);
    }
    for (const slot of [3, 14]) {
      for (let o = slot; o < half; o += stride) {
        const d = direction();
        v[o] = d.x;
        v[o + 1] = d.y;
        v[o + 2] = d.z;
      }
    }
    for (let o = 6; o < half; o += stride, at += 4) {
      v[o] = v[o + 2] = data.getUint16(at, true) / 65535;
      v[o + 1] = v[o + 3] = data.getUint16(at + 2, true) / 65535;
    }
    for (const [slot, unit] of [[18, 1], [22, 1 / 255]]) {
      for (let o = slot; o < half; o += stride) {
        for (let k = 0; k < 4; k++) {
          v[o + k] = data.getUint8(at++) * unit;
          if (slot === 18 && v[o + k] >= joints) throw new Error('A point without its joint');
        }
      }
    }
    for (let o = 17; o < half; o += stride) v[o] = data.getUint8(at++) === 1 ? 1 : -1;

    // The other half, if it is not there: the same in a mirror, following the joints of the other side.
    if (halves === 2) v.copyWithin(half, 0, half);
    for (let o = half; o < v.length; o += stride) {
      for (const k of [0, 3, 14, 17]) v[o + k] = -v[o + k];
      for (let k = o + 18; k < o + 22; k++) if (v[k] >= middle) v[k] += v[k] < middle + side ? side : -side;
    }

    at += at % 2;
    const triangles = new Uint16Array(t * 3 * halves);
    for (let i = 0; i < t * 3; i++, at += 2) {
      const p = data.getUint16(at, true);
      if (p >= n) throw new Error('A triangle without its points');
      triangles[i] = p;
      if (halves === 2) triangles[2 * t * 3 - 1 - i] = p + n;
    }

    at += (4 - (at % 4)) % 4;
    const v3 = () => new V3(data.getFloat32((at += 12) - 12, true), data.getFloat32(at - 8, true), data.getFloat32(at - 4, true));
    const fingers = [0, 1, 2].map(() => Array.from({ length: fingerJoints }, () => new Frame(new M3(v3(), v3(), v3()), v3())));
    if (fingers.flat().some((f) => [f.r.x, f.r.y, f.r.z, f.o].some((d) => !isFinite(d.length)))) throw new Error('No fingers');
    return new FigureMesh(halves * n, v, triangles, fingers, build);
  }

  /** Where every joint is, in the order the points know them. */
  place(figure: Figure, put: Put) {
    this.put(figure, null, put);
  }

  /** The same for the sculpted body. */
  rest(put: Put) {
    this.put(Figure.standing(this.build), this.fingers[0], put);
  }

  private put(figure: Figure, hand: Frame[] | null, put: Put) {
    let i = 0;
    for (const b of figure.middle) put(i++, b.at, b.scale);
    figure.sides.forEach((bones, s) => {
      for (const b of bones) put(i++, b.at, b.scale);
      const on = bones[SIDE.indexOf('hand')].at;
      for (const f of hand ?? this.fingers[figure.open[s] ? 2 : 1]) {
        const l = s === 0 ? f : new Frame(new M3(f.r.x.mirrored.neg, f.r.y.mirrored, f.r.z.mirrored), f.o.mirrored);
        put(i++, new Frame(on.r.mul(l.r), on.of(l.o)), V3.one);
      }
    });
  }

  private known?: Frame[];

  /** From the space of the sculpted body into that of each joint. */
  get back() {
    if (!this.known) {
      const all: Frame[] = [];
      this.rest((_, at) => all.push(new Frame(at.r.turned, at.r.turned.of(at.o.neg))));
      this.known = all;
    }
    return this.known;
  }

  /** Where some points of the skin are in a pose, moved the way the graphics chip does it. */
  skin(figure: Figure, some: readonly number[]) {
    const now: [Frame, V3][] = [], v = this.vertices, { back } = this;
    this.place(figure, (_, at, scale) => now.push([at, scale]));
    return some.map((i) => {
      const o = i * FigureMesh.stride, q = new V3(v[o], v[o + 1], v[o + 2]);
      let p = V3.zero;
      for (let k = 0; k < 4; k++) {
        const w = v[o + 22 + k];
        if (w === 0) continue;
        const j = v[o + 18 + k], l = back[j].of(q), [at, s] = now[j];
        p = p.add(at.of(new V3(l.x * s.x, l.y * s.y, l.z * s.z)).mul(w));
      }
      return p;
    });
  }

  private edge?: number[];

  /** The points that stick out most around each joint, in every direction: enough to know how much room a pose takes. */
  private get outline() {
    if (this.edge) return this.edge;
    const steps = [-1, 0, 1], ways = steps.flatMap((x) => steps.flatMap((y) => steps.map((z) => new V3(x, y, z)))).filter((w) => w.length > 0).map((w) => w.unit);
    const far = new Map<number, [number, number]>(), v = this.vertices;
    for (let i = 0, o = 0; i < this.points; i++, o += FigureMesh.stride) {
      ways.forEach((way, w) => {
        const key = v[o + 18] * 100 + w, d = v[o] * way.x + v[o + 1] * way.y + v[o + 2] * way.z;
        if (d > (far.get(key)?.[0] ?? -Infinity)) far.set(key, [d, i]);
      });
    }
    return (this.edge = [...new Set([...far.values()].map(([, i]) => i))]);
  }

  /** How much further away the viewer must stand than for the usual figure, so that nothing of this one is cut off. */
  room(move: Move) {
    const { build, outline } = this;
    const all = [null, ...move.spec.wrong.map((w) => w.flaw)].flatMap((flaw) => [0, 0.5, 1].flatMap((t) => this.skin(Figure.of(move.shot(new Take(t, { flaw })).pose, { build }), outline)));
    const [width, height] = [390, 330]; // like the guide on a phone
    for (let room = 1; room < 1.5; room += 0.02) {
      const lens = new Lens(move.camera({ aspect: width / height, wide: true, room }), width, height);
      if (all.every((p) => ((q) => q.x >= 0 && q.y >= 0 && q.x < width && q.y < height)(lens.project(p)))) return room;
    }
    return 1.5;
  }
}

/** The bare colours of a picture, four bytes each. */
export async function pixels(picture: Uint8Array) {
  const image = await createImageBitmap(new Blob([picture as Uint8Array<ArrayBuffer>]), { premultiplyAlpha: 'none', colorSpaceConversion: 'none' }), { width, height } = image;
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const draw = canvas.getContext('2d', { willReadFrequently: true })!;
  draw.drawImage(image, 0, 0);
  image.close();
  const { data } = draw.getImageData(0, 0, width, height);
  canvas.width = canvas.height = 0; // Safari holds on to them otherwise
  return data;
}

const linear = (byte: number) => {
  const c = byte / 255;
  return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
};
const split = (colour: number) => [linear((colour >> 16) & 255), linear((colour >> 8) & 255), linear(colour & 255)];
const table = (n: number, f: (i: number) => number) => Float64Array.from({ length: n }, (_, i) => f(i));

/** From light to screen values, by steps of 1/4095. */
const screen = Uint8Array.from(table(4096, (i) => Math.round(255 * (i / 4095 <= 0.0031308 ? (i / 4095) * 12.92 : 1.055 * (i / 4095) ** (1 / 2.4) - 0.055))));
const light = table(256, (i) => linear(i) * 4095);
const deep = table(256, (i) => Math.max(0.05, i / 150) ** 1.35);
const soft = table(256, (i) => Math.max(0.2, i / 150) ** 1.3);

const paints = [0xa7b0b8, 0x262e35, 0x323b43, 0xf1f3f5, 0xe6eaed, 0x2a66f0, 0xe9edef].flatMap(split);
const rough = [0.52, 0.86, 0.68, 0.72, 0.92, 0.6, 0.85];

/** Lets the page draw between two long pieces of work. */
export const breathe = () => new Promise<void>((done) => setTimeout(done));

/** The pictures laid on the skin: relief of the muscles, cloth and shoes, then the colours of one movement. */
export class SkinPaint {
  private constructor(
    readonly size: number,
    private readonly shade: Uint8Array,
    private readonly region: Uint8Array,
    private readonly glow: Uint8Array,
    private readonly paint: Uint8Array,
    /** The colours of a figure that brings its own; the others are painted with `paints`. */
    private readonly own: Uint8ClampedArray | undefined,
    /** Normals, and how rough each place is. */
    readonly relief: Uint8Array<ArrayBuffer>,
    readonly finish: Uint8Array<ArrayBuffer>,
  ) {}

  static async load(actor: Actor) {
    const [skin, who, own] = await Promise.all((['skin.webp', 'muscles.webp', ...(actor.coloured ? ['colour.webp' as const] : [])] as const).map((f) => actor.file(f).then(pixels)));
    const texels = who.length / 4, size = Math.round(Math.sqrt(texels));
    if (size * size !== texels || skin.length !== 3 * who.length || (own && own.length !== who.length)) throw new Error('Pictures of different sizes');
    await breathe();
    const [shade, region, glow, paint] = [0, 1, 2, 3].map(() => new Uint8Array(texels)), relief = new Uint8Array(texels * 4), finish = new Uint8Array(texels * 4);
    for (let i = 0, o = 0; i < texels; i++, o += 4) {
      const a = skin[o], b = skin[texels * 4 + o], x = a - 128, y = b - 128;
      relief[o] = a;
      relief[o + 1] = b;
      relief[o + 2] = 128 + Math.round(Math.sqrt(Math.max(0, 127 * 127 - x * x - y * y)));
      relief[o + 3] = 255;
      shade[i] = skin[texels * 8 + o];
      region[i] = Math.min(Math.round(who[o] / 12), REGIONS.length - 1);
      glow[i] = who[o + 1];
      paint[i] = Math.round(who[o + 2] / 30);
      // Hollows shine less than the top of a muscle.
      finish[o + 1] = Math.min(255, Math.max(40, Math.round(255 * (rough[paint[i]] + (150 - shade[i]) * 0.0012))));
      finish[o + 3] = 255;
    }
    return new SkinPaint(size, shade, region, glow, paint, own, relief, finish);
  }

  /** The skin for one movement: the muscles at work in colour, each as strongly as `glow` says. */
  colours(glow: Glow) {
    const { shade, region, paint, own, size } = this, n = size * size, lit = new Float64Array(REGIONS.length * 4);
    glow.forEach(([colour, strength], r) => lit.set([...split(colour), (strength * 1.15) / 255], REGIONS.indexOf(r) * 4));
    const out = new Uint8Array(n * 4);
    for (let i = 0, o = 0; i < n; i++, o += 4) {
      const s = shade[i], r = region[i] * 4;
      let red: number, green: number, blue: number;
      if (own) {
        red = light[own[o]];
        green = light[own[o + 1]];
        blue = light[own[o + 2]];
      } else {
        const p = paint[i] * 3, d = deep[s] * 4095;
        red = paints[p] * d;
        green = paints[p + 1] * d;
        blue = paints[p + 2] * d;
      }
      const g = lit[r + 3] * this.glow[i];
      if (g > 0) {
        const k = g > 1 ? 1 : g, w = soft[s] * 4095 * k, rest = 1 - k;
        red = red * rest + lit[r] * w;
        green = green * rest + lit[r + 1] * w;
        blue = blue * rest + lit[r + 2] * w;
      }
      out[o] = screen[red > 4095 ? 4095 : red | 0];
      out[o + 1] = screen[green > 4095 ? 4095 : green | 0];
      out[o + 2] = screen[blue > 4095 ? 4095 : blue | 0];
      out[o + 3] = 255;
    }
    return out;
  }

  /** The light the working muscles give off, half as large. */
  light(glow: Glow) {
    const { size } = this, half = size >> 1, out = new Uint8Array(half * half * 4), looks = REGIONS.map((r) => glow.get(r));
    for (let y = 0, o = 0; y < half; y++) {
      for (let x = 0; x < half; x++, o += 4) {
        const i = (y * size + x) * 2, look = looks[this.region[i]];
        out[o + 3] = 255;
        if (!look) continue;
        const [colour, strength] = look, k = (this.glow[i] / 255) * strength * Math.min(1, this.shade[i] / 150);
        out[o] = Math.round(((colour >> 16) & 255) * k);
        out[o + 1] = Math.round(((colour >> 8) & 255) * k);
        out[o + 2] = Math.round((colour & 255) * k);
      }
    }
    return out;
  }
}
