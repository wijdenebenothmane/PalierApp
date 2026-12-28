export const { sin, cos, tan, sqrt, asin, acos, atan2, max, min, abs, PI: pi } = Math;

export const clamp = (x: number, low: number, high: number) => (x < low ? low : x > high ? high : x);
export const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
export const rad = (degrees: number) => (degrees * pi) / 180;

/** Runs `then` on a thing and gives the thing back. */
export function tap<T>(thing: T, then: (it: T) => void): T {
  then(thing);
  return thing;
}

/** Progress of one part of a movement, running from `from` to `to`, with a soft start and end. */
export function part(t: number, from: number, to: number) {
  const x = clamp((t - from) / (to - from), 0, 1);
  return x * x * (3 - 2 * x);
}

/** A point or direction. x to the mannequin's left, y up, z forward; metres. */
export class V3 {
  constructor(readonly x: number, readonly y: number, readonly z: number) {}

  static readonly zero = new V3(0, 0, 0);
  static readonly one = new V3(1, 1, 1);
  static readonly up = new V3(0, 1, 0);
  static readonly forward = new V3(0, 0, 1);
  static readonly left = new V3(1, 0, 0);

  add(o: V3) { return new V3(this.x + o.x, this.y + o.y, this.z + o.z); }
  sub(o: V3) { return new V3(this.x - o.x, this.y - o.y, this.z - o.z); }
  mul(k: number) { return new V3(this.x * k, this.y * k, this.z * k); }
  get neg() { return new V3(-this.x, -this.y, -this.z); }
  dot(o: V3) { return this.x * o.x + this.y * o.y + this.z * o.z; }
  cross(o: V3) { return new V3(this.y * o.z - this.z * o.y, this.z * o.x - this.x * o.z, this.x * o.y - this.y * o.x); }
  get length() { return sqrt(this.dot(this)); }

  get unit() {
    const l = this.length;
    return l < 1e-9 ? V3.up : this.mul(1 / l);
  }

  /** What is left of this direction once the part along `axis` (a unit vector) is removed. */
  across(axis: V3) {
    const r = this.sub(axis.mul(this.dot(axis)));
    return r.length > 1e-4 ? r.unit : (abs(axis.y) < 0.9 ? V3.up : V3.forward).cross(axis).unit;
  }

  /** The same place on the other side of the body. */
  get mirrored() { return new V3(-this.x, this.y, this.z); }
}

export const mix = (a: V3, b: V3, t: number) => new V3(lerp(a.x, b.x, t), lerp(a.y, b.y, t), lerp(a.z, b.z, t));

/** A rotation, by its three axes. */
export class M3 {
  constructor(readonly x: V3, readonly y: V3, readonly z: V3) {}

  static readonly identity = new M3(V3.left, V3.up, V3.forward);

  /** Leaning forward by `a` radians: up goes towards forward. */
  static pitch(a: number) { return new M3(V3.left, new V3(0, cos(a), sin(a)), new V3(0, -sin(a), cos(a))); }

  /** Turning to the left by `a`. */
  static yaw(a: number) { return new M3(new V3(cos(a), 0, -sin(a)), V3.up, new V3(sin(a), 0, cos(a))); }

  /** Tilting to the left by `a`. */
  static roll(a: number) { return new M3(new V3(cos(a), -sin(a), 0), new V3(sin(a), cos(a), 0), V3.forward); }

  /** Axis y along `y`, z as close as possible to `z`. */
  static along(y: V3, z: V3) {
    const up = y.unit, front = z.across(up);
    return new M3(up.cross(front), up, front);
  }

  /** The rotation part way from `a` to `b`, by the shortest way. */
  static between(a: M3, b: M3, t: number) {
    const p = a.turn, q = b.turn;
    const dot = p[0] * q[0] + p[1] * q[1] + p[2] * q[2] + p[3] * q[3], sign = dot < 0 ? -1 : 1, c = abs(dot);
    let u = 1 - t, v = t * sign;
    if (c < 0.9995) {
      const angle = acos(c), s = sin(angle);
      u = sin((1 - t) * angle) / s;
      v = (sin(t * angle) / s) * sign;
    }
    let w = p[0] * u + q[0] * v, x = p[1] * u + q[1] * v, y = p[2] * u + q[2] * v, z = p[3] * u + q[3] * v;
    const l = 1 / sqrt(w * w + x * x + y * y + z * z);
    w *= l; x *= l; y *= l; z *= l;
    return new M3(
      new V3(1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y)),
      new V3(2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x)),
      new V3(2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y)),
    );
  }

  /** As a quaternion: w, x, y, z. */
  private get turn(): [number, number, number, number] {
    const { x, y, z } = this, trace = x.x + y.y + z.z;
    if (trace > 0) {
      const s = 2 * sqrt(trace + 1);
      return [s / 4, (y.z - z.y) / s, (z.x - x.z) / s, (x.y - y.x) / s];
    }
    if (x.x > y.y && x.x > z.z) {
      const s = 2 * sqrt(1 + x.x - y.y - z.z);
      return [(y.z - z.y) / s, s / 4, (y.x + x.y) / s, (z.x + x.z) / s];
    }
    if (y.y > z.z) {
      const s = 2 * sqrt(1 + y.y - x.x - z.z);
      return [(z.x - x.z) / s, (y.x + x.y) / s, s / 4, (z.y + y.z) / s];
    }
    const s = 2 * sqrt(1 + z.z - x.x - y.y);
    return [(x.y - y.x) / s, (z.x + x.z) / s, (z.y + y.z) / s, s / 4];
  }

  /** The opposite rotation. */
  get turned() {
    const { x, y, z } = this;
    return new M3(new V3(x.x, y.x, z.x), new V3(x.y, y.y, z.y), new V3(x.z, y.z, z.z));
  }

  of(v: V3) {
    const { x, y, z } = this;
    return new V3(x.x * v.x + y.x * v.y + z.x * v.z, x.y * v.x + y.y * v.y + z.y * v.z, x.z * v.x + y.z * v.y + z.z * v.z);
  }

  mul(o: M3) { return new M3(this.of(o.x), this.of(o.y), this.of(o.z)); }
}

/** A rotation and a place. */
export class Frame {
  constructor(readonly r: M3, readonly o: V3) {}

  of(v: V3) { return this.r.of(v).add(this.o); }
}
