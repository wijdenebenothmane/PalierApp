import { Component, computed, effect, input, signal, untracked } from '@angular/core';
import { kg, t } from '../core/i18n';
import type { Equipment, Progression } from '../core/models';
import { Random } from '../moves/random';
import { Drawing, Shape, baseline, blend, box, disc, line } from './drawing';
import { measured, still } from './view';

const steel = '#cad3d8', steelMid = '#8b979e', steelDark = '#3a444a', shadow = '#0e1113', yellow = '#ffc21a', onYellow = '#1b1f22';

/** Plates for one side of a 20 kg bar, heaviest first. */
export function platesPerSide(total: number, bar = 20) {
  let left = (total - bar) / 2;
  const plates: number[] = [];
  for (const plate of [25, 20, 15, 10, 5, 2.5, 1.25]) for (; left >= plate - 0.001; left -= plate) plates.push(plate);
  return plates;
}

/** "Each side: 20 + 2.5", or null when the load is not made of plates. */
export function plateMath(equipment: Equipment, weight: number) {
  if (equipment !== 'barbell' || weight < 20) return null;
  const plates = platesPerSide(weight);
  if (!plates.length) return t('Empty bar', 'Barre à vide');
  const exact = 20 + 2 * plates.reduce((a, b) => a + b, 0), list = plates.map(kg).join(' + ');
  return Math.abs(exact - weight) < 0.01 ? t(`Each side: ${list}`, `De chaque côté : ${list}`) : t(`Each side: about ${list}`, `De chaque côté : environ ${list}`);
}

/** The curve of CSS `cubic-bezier`. */
const bezier = (x1: number, y1: number, x2: number, y2: number) => (x: number) => {
  if (x <= 0 || x >= 1) return x <= 0 ? 0 : 1;
  const at = (a: number, b: number, s: number) => 3 * a * s * (1 - s) ** 2 + 3 * b * s * s * (1 - s) + s ** 3;
  let low = 0, high = 1;
  for (let i = 0; i < 20; i++) {
    const s = (low + high) / 2;
    if (at(x1, x2, s) < x) low = s;
    else high = s;
  }
  return at(y1, y2, low);
};
const inOut = bezier(0.645, 0.045, 0.355, 1), out = bezier(0.215, 0.61, 0.355, 1), outBack = bezier(0.175, 0.885, 0.32, 1.275);
const phase = (at: number, from: number, to: number, curve = inOut) => curve((at - from) / (to - from));

interface Size { width: number; height: number }
type Painter = (p: Progression, at: number, size: Size) => Shape[];

/** Loads are wide figures: 0.72 of their size each, and 0.33 for a comma. */
function word(text: string, x: number, y: number, size: number, fill: string, opacity = 1, most = 200): Shape {
  const width = [...text].reduce((a, ch) => a + (/\d/.test(ch) ? 0.72 : 0.33), 0) * size;
  size *= Math.min(1, most / width);
  return { text, x, y: y + size * baseline, size, fill, opacity };
}

/** The pin drops one plate down the stack. */
const stack: Painter = (p, at, size) => {
  const visible = 8, current = 4, step = p.stepKg, move = Math.min(visible - 1 - current, Math.max(-current, Math.round((p.nextWeightKg - p.currentWeightKg) / step))), target = current + move;
  const gap = 3, lift = 11, top = 16, plate = (size.height - top - lift - gap * (visible - 1)) / visible, right = size.width - 30;
  // Cable and guide rods.
  const all: Shape[] = [{ d: box(right / 2 - 1.5, 0, 3, top + lift), fill: steelMid }, { d: box(right * 0.13 - 2.5, 4, 5, size.height - 4) + box(right * 0.87 - 2.5, 4, 5, size.height - 4), fill: steelDark }];
  const pulled = phase(at, 0, 0.28), down = phase(at, 0.28, 0.6), into = phase(at, 0.6, 0.8, out), rise = phase(at, 0.8, 1, outBack);
  const plateTop = (i: number, lifted: number) => top + i * (plate + gap) + (1 - lifted) * lift;
  for (let i = 0; i < visible; i++) {
    const weight = p.currentWeightKg + (i - current) * step;
    if (weight <= 0) continue;
    const before = i <= current ? 1 : 0, after = i <= target ? 1 : 0, lifted = before + (after - before) * rise, isTarget = i === target && move !== 0;
    const y = plateTop(i, lifted), fill = blend(steelDark, steel, lifted), strong = i === current || i === target, dark = (isTarget && into > 0.5) || lifted > 0.5;
    all.push(
      { d: box(0, y, right, plate, 4), fill: isTarget ? blend(fill, yellow, into) : fill },
      { d: disc(right - 15, y + plate / 2, 3.6), fill: shadow, opacity: 0.55 },
      word(kg(weight), right / 2 - 6, y + plate / 2, plate * (strong ? 0.66 : 0.52), dark ? onYellow : steel, dark ? (strong ? 1 : 0.62) : 0.75),
    );
  }
  const fromY = plateTop(current, 1) + plate / 2, toY = plateTop(target, target <= current ? 1 : rise) + plate / 2, y = fromY + (toY - fromY) * down;
  const x = move === 0 ? 0 : 22 * Math.min(1, Math.max(0, pulled - into));
  return [...all, { d: box(right - 17 + x, y - 2, 24, 4, 2), fill: steel }, { d: box(right + 5 + x, y - 9, 13, 18, 5), fill: yellow }];
};

/** Competition colours; share of the full height and thickness. */
const looks: Record<number, [string, number, number]> = {
  25: ['#d8393e', 1, 1], 20: ['#2f66dd', 1, 0.86], 15: ['#e9b21c', 0.88, 0.74], 10: ['#23a062', 0.74, 0.64], 5: ['#e9edef', 0.54, 0.54], 2.5: ['#d8393e', 0.42, 0.44], 1.25: [steelMid, 0.34, 0.4],
};

/** Small plates slide on the bar. */
const barbell: Painter = (p, at, size) => {
  const take = (from: number[], plate: number) => {
    const i = from.indexOf(plate);
    if (i >= 0) from.splice(i, 1);
    return i >= 0;
  };
  // Plates to add come last, wherever they fit in the pile; a smaller plate may have been swapped out.
  const after = platesPerSide(p.nextWeightKg), kept = platesPerSide(p.currentWeightKg), added = after.filter((plate) => !take(kept, plate)), stay = [...after];
  for (const plate of added) take(stay, plate);

  const w = size.width, cy = size.height * 0.46, full = size.height * 0.84;
  const shapes: Shape[] = [{ d: box(0, cy - 4, w * 0.2, 8), fill: steelMid }, { d: box(w * 0.17, cy - 13, 8, 26, 3) + box(w * 0.2, cy - 7, w * 0.8, 14, 4), fill: steel }];
  const pile = [...stay, ...added], natural = pile.reduce((a, plate) => a + 26 * looks[plate][2] + 3, 0), scale = Math.min(1, (w * 0.72) / natural);
  let x = w * 0.17 + 11;
  pile.forEach((plate, i) => {
    const [fill, height, thickness] = looks[plate], nth = i - stay.length, isNew = nth >= 0, arrive = isNew ? phase(at, 0.15 + 0.12 * nth, 0.75 + 0.12 * nth, out) : 1;
    const thick = 26 * thickness * scale, left = x + (1 - arrive) * w, tall = full * height, top = cy - tall / 2;
    shapes.push({ d: box(left, top, thick, tall, Math.min(5, thick / 3)), fill }, { d: box(left + thick * 0.16, top + 5, thick * 0.14, tall - 10, 2), fill: '#fff', opacity: 0.22 });
    if (isNew && p.nextWeightKg > p.currentWeightKg) {
      // A yellow underline marks what to pick up, with its weight.
      const opacity = phase(at, 0.75, 1), y = cy + tall / 2 + 7;
      shapes.push({ d: box(left - 2, y, thick + 4, 4, 2), fill: yellow, opacity }, word(kg(plate), left + thick / 2, y + 15, 13, yellow, opacity));
    }
    x += thick + 3 * scale;
  });
  return shapes;
};

/** The next dumbbell comes off the rack: two shelves of three, the current weight in the middle of the top one. */
const rack: Painter = (p, at, size) => {
  const move = Math.round((p.nextWeightKg - p.currentWeightKg) / p.stepKg), raise = phase(at, 0.2, 0.9, outBack), cell = size.width / 3, radius = Math.min(cell * 0.52, size.height * 0.15), shapes: Shape[] = [];
  for (const row of [0, 1]) {
    const shelf = size.height * (row ? 0.95 : 0.47);
    shapes.push({ d: box(-4, shelf, size.width + 8, 7, 3), fill: steelDark });
    for (const column of [0, 1, 2]) {
      const offset = row * 3 + column - 1, weight = p.currentWeightKg + offset * p.stepKg;
      if (weight <= 0) continue;
      const isTarget = offset === move && move !== 0, isCurrent = offset === 0, x = cell * (column + 0.5), y = shelf - radius * 0.93 - (isTarget ? raise * radius * 0.55 : 0);
      const fill = isTarget ? blend(steelMid, yellow, raise) : isCurrent ? steel : steelMid, opacity = isTarget || isCurrent ? 1 : 0.45;
      if (p.equipment === 'kettlebell') shapes.push({ d: disc(x, y - radius * 0.75, radius * 0.5), stroke: fill, width: radius * 0.26, opacity }, { d: disc(x, y + radius * 0.08, radius * 0.84), fill, opacity });
      else shapes.push({ d: line([0, 1, 2, 3, 4, 5].map((i) => [x + Math.cos((Math.PI / 3) * i) * radius, y + Math.sin((Math.PI / 3) * i) * radius]), true), fill, opacity });
      shapes.push(word(kg(weight), x, y, radius * 0.62, isTarget || isCurrent ? onYellow : steel, isTarget || isCurrent ? 1 : 0.8, radius * 1.5));
    }
  }
  return shapes;
};

/** Bodyweight is counted in chalk: five strokes to a bundle, the ones to win in yellow. */
const tally: Painter = (p, at, size) => {
  const done = p.currentReps.length ? Math.min(...p.currentReps) : 0, total = Math.min(25, Math.max(done, p.nextWeightKg > 0 ? done : p.targetRepsMin));
  const rows = Math.max(1, Math.ceil(total / 5)), row = Math.min(size.height / Math.max(rows, 3), 62), top = (size.height - rows * row) / 2, random = new Random(7), wobble = () => (random.double() - 0.5) * 5;
  const left = size.width * 0.16, gap = size.width * 0.17, h = row * 0.72, shapes: Shape[] = [];
  for (let i = 0; i < total; i++) {
    const isNew = i >= done, show = isNew ? phase(at, 0.2 + 0.2 * (i - done), 0.6 + 0.2 * (i - done)) : 1, y = top + Math.floor(i / 5) * row, x = left + gap * (i % 5);
    const a: [number, number] = i % 5 === 4 ? [left - 14, y + h * 0.82] : [x + wobble(), y], b: [number, number] = i % 5 === 4 ? [left + gap * 3 + 14, y + h * 0.2] : [x + wobble(), y + h];
    if (show > 0) shapes.push({ d: line([a, [a[0] + (b[0] - a[0]) * show, a[1] + (b[1] - a[1]) * show]]), stroke: isNew ? yellow : '#e4e9eb', width: 6 });
  }
  return shapes;
};

const painters: Record<Equipment, Painter> = { cable: stack, machine: stack, barbell, dumbbell: rack, kettlebell: rack, bodyweight: tally };

/** The load as you meet it in the gym, moving from today's weight to the next. */
@Component({
  selector: 'p-load-visual',
  imports: [Drawing],
  template: `<p-drawing [shapes]="shapes()" [width]="size().width" [height]="size().height" />`,
  host: { role: 'img', '[attr.aria-label]': 'label()', '(click)': 'play(0)' },
})
export class LoadVisual {
  readonly progression = input.required<Progression>();
  protected readonly size = measured();
  private readonly at = signal(still() ? 1 : 0);
  private readonly shown = computed(() => `${this.progression().exerciseId} ${this.progression().nextWeightKg}`);
  protected readonly shapes = computed(() => (this.size().width ? painters[this.progression().equipment](this.progression(), this.at(), this.size()) : []));
  protected readonly label = computed(() => {
    const p = this.progression(), a = kg(p.currentWeightKg), b = kg(p.nextWeightKg);
    return p.nextWeightKg === p.currentWeightKg ? p.currentLabel : t(`From ${a} to ${b} kg`, `De ${a} à ${b} kg`);
  });
  private frame = 0;

  constructor() {
    effect((onCleanup) => {
      this.shown();
      untracked(() => this.play(500));
      onCleanup(() => cancelAnimationFrame(this.frame));
    });
  }

  protected play(wait: number) {
    cancelAnimationFrame(this.frame);
    if (still()) return this.at.set(1);
    this.at.set(0);
    const from = performance.now() + wait;
    const step = (now: number) => {
      this.at.set(Math.min(1, Math.max(0, (now - from) / 1500)));
      if (this.at() < 1) this.frame = requestAnimationFrame(step);
    };
    this.frame = requestAnimationFrame(step);
  }
}

/** Small still version for lists. */
@Component({ selector: 'p-glyph', imports: [Drawing], template: `<p-drawing [shapes]="shapes()" [width]="40" [height]="40" [style.width.px]="size()" [style.height.px]="size()" />` })
export class Glyph {
  readonly equipment = input.required<Equipment>();
  readonly heavier = input(false);
  readonly size = input(40);
  protected readonly shapes = computed<Shape[]>(() => {
    const ink = 'var(--ink)', accent = this.heavier() ? yellow : 'var(--blue)', off = (d: string): Shape => ({ d, fill: 'var(--ink3)', opacity: 0.45 });
    switch (this.equipment()) {
      case 'barbell':
        return [off(box(2, 18.5, 36, 3, 1.5)), { d: box(9, 5, 6, 30, 2) + box(17, 10, 5, 20, 2), fill: ink }, { d: box(24, 14, 4, 12, 1.5), fill: accent }];
      case 'dumbbell':
        return [off(box(10, 18, 20, 4, 1.5)), { d: box(4, 11, 7, 18, 2), fill: ink }, { d: box(29, 11, 7, 18, 2), fill: accent }];
      case 'kettlebell':
        return [{ d: disc(20, 14, 7.5), stroke: ink, width: 4 }, { d: disc(20, 25, 10.5), fill: ink }, { d: disc(20, 25, 3.5), fill: accent }];
      case 'bodyweight':
        return [{ d: [8, 15.5, 23, 30.5].map((x) => `M${x} 8v24`).join(''), stroke: ink, width: 3.2 }, { d: 'M4 27L36 13', stroke: accent, width: 3.2 }];
      default:
        return [{ d: [4, 9.5, 15, 20.5].map((y) => box(5, y, 24, 4, 1.5)).join(''), fill: ink }, off(box(5, 27.5, 24, 4, 1.5) + box(5, 33, 24, 4, 1.5)), { d: box(27, 20.8, 9, 3.4, 1.5), fill: accent }];
    }
  });
}
