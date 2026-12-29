import type { Take } from './move';
import type { Pose } from './pose';
import { Gear, Paints } from './props';
import { M3, V3, rad } from './space';

/** The frame of a Smith machine around a bar that slides at `bar`. The posts stand at `post`, along z. */
export function smith(g: Gear, bar: V3, { post = -0.46 }: { post?: number } = {}) {
  for (const s of [1, -1]) {
    g.rod(new V3(s * 0.54, 0.03, bar.z), new V3(s * 0.54, 1.98, bar.z), 0.018, Paints.steel)
      .box(new V3(s * 0.54, bar.y, bar.z), 0.06, 0.1, 0.07, Paints.dark)
      .box(new V3(s * 0.54, 0.025, post + 0.36), 0.1, 0.05, 0.9, Paints.frame)
      .box(new V3(s * 0.54, 1, post), 0.08, 2, 0.08, Paints.frame)
      .rod(new V3(s * 0.54, 1.98, bar.z), new V3(s * 0.54, 1.98, post), 0.024, Paints.frame);
  }
  g.rod(new V3(-0.54, 1.98, post), new V3(0.54, 1.98, post), 0.024, Paints.frame);
}

/** A cable from `hand` to a pulley at the side, on its own post. */
export function tower(g: Gear, hand: V3, pulley: V3) {
  const x = pulley.x + (pulley.x > 0 ? 0.08 : -0.08);
  g.cable(hand, pulley)
    .disc(pulley, V3.forward, 0.045, 0.03, Paints.dark)
    .box(new V3(x, 1.03, pulley.z), 0.09, 2.06, 0.09, Paints.frame)
    .box(new V3(x, 0.025, pulley.z), 0.16, 0.05, 0.5, Paints.frame);
}

/** A cable from `hand` to a pulley in front (or behind, when `z` is negative) at height `y`, with its post and weights. */
export function pulley(g: Gear, k: Take, hand: V3, { y = 0.16, z = 0.6 }: { y?: number; z?: number } = {}) {
  const way = z > 0 ? 1.0 : -1.0;
  g.cable(hand, new V3(0, y, z))
    .disc(new V3(0, y, z), V3.left, 0.045, 0.03, Paints.dark)
    .box(new V3(0, 1, z + 0.1 * way), 0.09, 2, 0.09, Paints.frame)
    .box(new V3(0, 0.025, z + 0.12 * way), 0.5, 0.05, 0.36, Paints.frame)
    .stack(new V3(0, 0, z + 0.3 * way), k.t * 0.34);
}

/** A rope held by both hands, hooked at `link`. */
export function rope(g: Gear, p: Pose, link: V3) {
  for (const s of [1, -1]) {
    g.rod(p.grip(s).sub(p.handle(s).mul(s * 0.055)), p.grip(s).add(p.handle(s).mul(s * 0.055)), 0.016, Paints.dark).rod(p.grip(s), link, 0.012, Paints.pad);
  }
}

/** A straight bar through both hands, `half` metres to each side. */
export function handlebar(g: Gear, p: Pose, half: number) {
  const mid = p.grip(1).add(p.grip(-1)).mul(0.5);
  g.rod(mid.sub(new V3(half, 0, 0)), mid.add(new V3(half, 0, 0)), 0.015, Paints.steel);
  return mid;
}

/** The seat, pads and post of a lat pulldown, its cable down to `link`. */
export function pulldown(g: Gear, k: Take, p: Pose, link: V3) {
  g.stool(p.hip)
    .roller(new V3(0, 0.665, 0.27), { half: 0.22 })
    .rod(new V3(0, 0.665, 0.27), new V3(0, 0.665, 0.66), 0.02, Paints.frame)
    .cable(link, new V3(0, 2.02, 0.12))
    .rod(new V3(0, 2.05, 0.1), new V3(0, 2.05, 0.68), 0.03, Paints.frame)
    .disc(new V3(0, 2.03, 0.12), V3.left, 0.05, 0.03, Paints.dark)
    .box(new V3(0, 1.04, 0.7), 0.09, 2.08, 0.09, Paints.frame)
    .stack(new V3(0, 0, 0.84), k.t * 0.4);
  g.outline.push(new V3(0, 1.95, 0.1));
}

/** The bench, foot plate and post of a seated cable row, its cable to `link`. */
export function rowing(g: Gear, k: Take, link: V3) {
  g.pad(new V3(0, 0.35, -0.3), new V3(0, 0.35, 0.32), V3.up, { width: 0.34 })
    .legs(new V3(0, 0.28, -0.2))
    .box(new V3(0, 0.36, 0.9), 0.52, 0.34, 0.04, Paints.dark, { r: M3.pitch(rad(8)) })
    .cable(link, new V3(0, 0.62, 1.12))
    .disc(new V3(0, 0.6, 1.14), V3.left, 0.05, 0.03, Paints.dark)
    .box(new V3(0, 0.8, 1.22), 0.09, 1.6, 0.09, Paints.frame)
    .stack(new V3(0, 0, 1.38), k.t * 0.36);
}
