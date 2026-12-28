/** The same numbers as Dart's Random with the same seed, so that floors and drawings look alike in both apps. */
export class Random {
  private low: bigint;
  private high: bigint;

  constructor(seed: number) {
    const all = 0xffffffffffffffffn;
    let h = 0n, s = BigInt(seed);
    do {
      // Thomas Wang's 64-bit mix.
      let n = s & all;
      n = (~n + (n << 21n)) & all;
      n ^= n >> 24n;
      n = (n * 265n) & all;
      n ^= n >> 14n;
      n = (n * 21n) & all;
      n ^= n >> 28n;
      n = (n + (n << 31n)) & all;
      h = ((h * 1037n) & all) ^ n;
      s >>= 64n;
    } while (s !== 0n);
    if (h === 0n) h = 0x5a17n;
    this.low = h & 0xffffffffn;
    this.high = h >> 32n;
    for (let i = 0; i < 4; i++) this.next();
  }

  private next() {
    const state = 0xffffda61n * this.low + this.high;
    this.low = state & 0xffffffffn;
    this.high = state >> 32n;
    return Number(this.low);
  }

  int(max: number) {
    if ((max & (max - 1)) === 0) return this.next() & (max - 1);
    let low: number, result: number;
    do {
      low = this.next();
      result = low % max;
    } while (low - result + max >= 0x100000000);
    return result;
  }

  double() {
    const high = this.next() & 0x3ffffff, low = this.next() & 0x7ffffff;
    return (high * 0x8000000 + low) / 0x20000000000000;
  }
}
