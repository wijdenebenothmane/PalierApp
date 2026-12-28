import { Component, computed, input, signal } from '@angular/core';
import { ago, daysBetween, isoDate, kg, mondayOf, plusDays, shortDay, t, today, tonnage } from '../core/i18n';
import { ExerciseDetail, MuscleLoad, Week, describeSets, muscleLabel } from '../core/models';
import { Drawing, Shape, blend, box, disc, line } from './drawing';
import { View, measured } from './view';

const faint = 'var(--ink3)', blue = 'var(--blue)', yellow = 'var(--yellow)';
const label = (text: string, x: number, y: number, anchor: Shape['anchor'], fill = faint, type = 'tiny'): Shape => ({ text, x, y, anchor, fill, type });

/** Follows a finger or a mouse and shows the value under it above the chart. */
@Component({
  selector: 'p-inspect',
  imports: [Drawing],
  template: `
    <p class="says clip" [class]="chosen() === null ? 'small ink2' : 'small-strong'">{{ chosen() === null ? summary() : describe()(chosen()!) }}</p>
    <p-drawing role="img" [attr.aria-label]="summary()" [shapes]="shapes()" [width]="size().width" [height]="height()" [style.height.px]="height()"
      (pointerdown)="select($event)" (pointermove)="select($event)" (pointerleave)="selected.set(null)" (pointerup)="$event.pointerType === 'mouse' || selected.set(null)" />
  `,
})
export class Inspect {
  readonly height = input.required<number>();
  readonly count = input.required<number>();
  readonly summary = input.required<string>();
  readonly indexAt = input.required<(x: number, width: number) => number>();
  readonly describe = input.required<(index: number) => string>();
  readonly draw = input.required<(width: number, height: number, selected: number | null) => Shape[]>();
  protected readonly size = measured();
  protected readonly selected = signal<number | null>(null);
  protected readonly chosen = computed(() => {
    const i = this.selected();
    return i !== null && i < this.count() ? i : null;
  });
  protected readonly shapes = computed(() => (this.size().width ? this.draw()(this.size().width, this.height(), this.chosen()) : []));

  protected select(e: PointerEvent) {
    const { left, width } = (e.currentTarget as HTMLElement).getBoundingClientRect();
    this.selected.set(this.count() ? Math.min(this.count() - 1, Math.max(0, this.indexAt()(e.clientX - left, width))) : null);
  }
}

function niceStep(raw: number) {
  const magnitude = 10 ** Math.floor(Math.log10(Math.max(raw, 0.01)));
  return ([1, 2, 2.5, 5].find((m) => raw <= m * magnitude) ?? 10) * magnitude;
}

/** Weight over time. Each tread is a stay at one weight, dots are sessions, and the dashed yellow tread is the next step on its due date. */
@Component({ selector: 'p-staircase', imports: [Inspect], template: `<p-inspect [height]="210" [count]="detail().sessions.length" [summary]="summary()" [indexAt]="indexAt()" [describe]="describe()" [draw]="draw()" />` })
export class StaircaseChart {
  readonly detail = input.required<ExerciseDetail>();
  readonly estimatedMax = input(false);
  private readonly left = 38;
  private readonly right = 6;

  private readonly plan = computed(() => {
    const { sessions, progression: p } = this.detail(), first = sessions[0].date, now = today();
    const next = !this.estimatedMax() && p && p.weightWhenDueKg > p.currentWeightKg && p.status !== 'comeback' ? p : null;
    const due = next && next.dueOn > now ? next.dueOn : now, end = next ? plusDays(due, Math.max(4, Math.floor(daysBetween(first, due) / 6))) : now;
    const span = Math.max(1, daysBetween(first, end)), x = (d: Date) => daysBetween(first, d) / span;
    return { sessions, first, now, next, xs: sessions.map((s) => x(s.date)), nowX: x(now), dueX: x(due) };
  });

  protected readonly indexAt = computed(() => (at: number, width: number) => {
    const target = (at - this.left) / (width - this.left - this.right), { xs } = this.plan();
    return xs.reduce((best, x, i) => (Math.abs(x - target) < Math.abs(xs[best] - target) ? i : best), 0);
  });

  protected readonly describe = computed(() => (i: number) => {
    const s = this.detail().sessions[i];
    return `${shortDay(s.date)}\u2002${this.estimatedMax() ? `max ≈ ${kg(s.e1RmKg)} kg` : describeSets(s.sets)}`;
  });

  protected readonly summary = computed(() => {
    const { sessions, first, now } = this.plan(), last = sessions.at(-1)!, n = sessions.length;
    if (n === 1) return t(`First session ${ago(first, now)}`, `Première séance ${ago(first, now)}`);
    if (this.estimatedMax()) return t(`From ${kg(sessions[0].e1RmKg)} to ${kg(last.e1RmKg)} kg`, `De ${kg(sessions[0].e1RmKg)} à ${kg(last.e1RmKg)} kg`);
    const a = kg(sessions[0].topWeightKg), b = kg(last.topWeightKg);
    return t(`From ${a} to ${b} kg in ${n} sessions`, `De ${a} à ${b} kg en ${n} séances`);
  });

  protected readonly draw = computed(() => (width: number, height: number, selected: number | null) => {
    const { sessions, xs, nowX, dueX, next, first } = this.plan(), estimated = this.estimatedMax(), { left, right } = this;
    const values = sessions.map((s) => (estimated ? s.e1RmKg : s.topWeightKg)), top = 8, w = width - left - right, h = height - top - 24;
    let low = Math.min(...values), high = Math.max(...values, next?.weightWhenDueKg ?? 0);
    const pad = Math.max((high - low) * 0.18, high * 0.04 + 0.5);
    low = Math.max(0, low - pad);
    high += pad;
    const px = (x: number) => left + x * w, py = (v: number) => top + h * (1 - (v - low) / (high - low)), all: Shape[] = [];

    // Recessive grid with round values.
    const step = niceStep((high - low) / 3);
    for (let v = Math.ceil(low / step) * step; v <= high; v += step) all.push({ d: `M${left} ${py(v)}H${width - right}`, stroke: 'var(--line)', width: 1 }, label(kg(v), left - 8, py(v) + 4, 'end'));
    all.push(label(shortDay(first), left, height - 3, 'start'));
    if (nowX > 0.25) all.push(label(t('today', "aujourd'hui"), px(nowX), height - 3, nowX > 0.9 ? 'end' : 'middle'));

    const points: [number, number][] = [[px(xs[0]), py(values[0])]];
    for (let i = 1; i < values.length; i++) {
      if (!estimated) points.push([px(xs[i]), py(values[i - 1])]);
      points.push([px(xs[i]), py(values[i])]);
    }
    const lastX = estimated ? xs.at(-1)! : Math.max(xs.at(-1)!, nowX);
    if (!estimated) points.push([px(lastX), py(values.at(-1)!)]);
    all.push({ d: line([...points, [px(lastX), top + h], [px(xs[0]), top + h]], true), fill: blue, opacity: 0.1 }, { d: line(points), stroke: blue, width: 2.5 });

    if (next) {
      const y = py(next.weightWhenDueKg), from = px(dueX), to = width - right;
      let dashes = '';
      for (let x = from; x < to; x += 9) dashes += box(x, y - 2, Math.min(5, to - x), 4);
      all.push({ d: box(from, y, to - from, top + h - y), fill: yellow, opacity: 0.16 }, { d: dashes, fill: yellow }, label(`${kg(next.weightWhenDueKg)} kg`, to, y - 9, 'end', 'var(--heavier)', 'small-strong'));
    }
    values.forEach((v, i) => {
      const x = px(xs[i]), y = py(v), on = i === selected;
      if (on) all.push({ d: `M${x} ${top}V${top + h}`, stroke: faint, width: 1 });
      all.push({ d: disc(x, y, on ? 7 : 5), fill: 'var(--panel)' }, { d: disc(x, y, on ? 5 : 3.2), fill: blue });
    });
    return all;
  });
}

@Component({ selector: 'p-weekly', imports: [Inspect], template: `<p-inspect [height]="150" [count]="weeks().length" [summary]="summary()" [indexAt]="indexAt" [describe]="describe()" [draw]="draw()" />` })
export class WeeklyChart {
  readonly weeks = input.required<readonly Week[]>();

  protected readonly indexAt = (x: number, width: number) => Math.floor((x / width) * this.weeks().length);
  protected readonly describe = computed(() => (i: number) => {
    const w = this.weeks()[i], day = shortDay(w.start), lifted = tonnage(w.volumeKg);
    return t(`Week of ${day}\u2002${lifted}, ${w.sessions} sessions`, `Semaine du ${day}\u2002${lifted}, ${w.sessions} séances`);
  });
  protected readonly summary = computed(() => {
    const past = this.weeks().slice(0, -1).filter((w) => w.sessions > 0), now = tonnage(this.weeks().at(-1)!.volumeKg), average = past.reduce((a, w) => a + w.volumeKg, 0) / past.length;
    if (!average) return t(`This week: ${now}`, `Cette semaine : ${now}`);
    return t(`This week: ${now}, usually ${tonnage(average)}`, `Cette semaine : ${now}, d'habitude ${tonnage(average)}`);
  });

  protected readonly draw = computed(() => (width: number, height: number, selected: number | null) => {
    const weeks = this.weeks(), top = 6, h = height - 22 - top, slot = width / weeks.length, thick = Math.min(24, slot - 4), peak = Math.max(1, ...weeks.map((w) => w.volumeKg));
    const all: Shape[] = [{ d: `M0 ${top + h}H${width}`, stroke: 'var(--line)', width: 1 }];
    weeks.forEach((w, i) => {
      const x = slot * (i + 0.5), bar = w.volumeKg ? Math.max(3, (h * w.volumeKg) / peak) : 0, strong = i === (selected ?? weeks.length - 1);
      if (bar) all.push({ d: box(x - thick / 2, top + h - bar, thick, bar, 4, 0), fill: blue, opacity: strong ? 1 : 0.42 });
      // First week of each month, as long as the labels have room.
      const late = (k: number) => weeks[Math.min(k, weeks.length - 1)].start.getDate() > 7;
      if (w.start.getDate() <= 7 || (i === 0 && late(1) && late(2))) all.push(label(shortDay(w.start), Math.max(x, 18), height - 3, 'middle'));
    });
    return all;
  });
}

/** This week's sets for each muscle on a common scale, with the 10 to 20 band most lifters grow in. */
@Component({
  selector: 'p-muscles',
  template: `
    @for (m of shown(); track m.muscle) {
      <div class="muscle" role="img" [attr.aria-label]="muscleLabel(m.muscle) + t(': ', ' : ') + says(m)" [title]="says(m)">
        <span class="name small clip">{{ muscleLabel(m.muscle) }}</span>
        <span class="track">
          <i class="band" [style.left.%]="at(10)" [style.width.%]="at(10)"></i>
          @if (m.setsThisWeek > 0) {<i class="bar-of" [style.width.%]="at(m.setsThisWeek)"></i>}
          @if (m.weeklyAverage > 0) {<i class="mean" [style.left.%]="at(m.weeklyAverage)"></i>}
        </span>
        <span class="count small-strong right">{{ kg(m.setsThisWeek) }}</span>
      </div>
    }
    <div class="row tiny ink2 mt8">
      <i style="width: 14px; height: 14px; margin-right: 6px; background: var(--inset)"></i>{{ t('10 to 20 sets a week', '10 à 20 séries par semaine') }}
      <i style="width: 3px; height: 14px; margin: 0 6px 0 16px; background: var(--ink)"></i>{{ t('your 4-week average', 'votre moyenne sur 4 semaines') }}
    </div>
  `,
})
export class MuscleChart extends View {
  readonly muscles = input.required<readonly MuscleLoad[]>();
  protected readonly shown = computed(() => this.muscles().filter((m) => m.setsThisWeek > 0 || m.weeklyAverage > 0).sort((a, b) => b.setsThisWeek - a.setsThisWeek));
  // The extra room keeps the average mark clear of the figures on the right.
  private readonly peak = computed(() => 1.08 * Math.max(20, ...this.shown().flatMap((m) => [m.setsThisWeek, m.weeklyAverage])));
  protected at(sets: number) {
    return (sets / this.peak()) * 100;
  }
  protected says({ setsThisWeek, weeklyAverage }: MuscleLoad) {
    const now = kg(setsThisWeek), usual = kg(weeklyAverage);
    return t(`${now} sets this week, ${usual} on average over 4 weeks`, `${now} séries cette semaine, ${usual} en moyenne sur 4 semaines`);
  }
}

/** Half a year of training days, one column per week, darker with more sets. */
@Component({ selector: 'p-heatmap', imports: [Drawing], template: `<p-drawing role="img" [attr.aria-label]="map().says" [shapes]="map().shapes" [width]="size().width" [height]="map().height" [style.height.px]="map().height" />`, host: { style: 'display: block' } })
export class DaysHeatmap {
  readonly days = input.required<ReadonlyMap<string, number>>();
  readonly today = input.required<Date>();
  protected readonly size = measured();
  protected readonly map = computed(() => {
    const { width } = this.size(), days = this.days(), now = this.today(), weeks = Math.max(1, Math.min(26, Math.floor(width / 15))), cell = Math.min(22, width / weeks), monday = plusDays(mondayOf(now), -7 * (weeks - 1));
    const shapes: Shape[] = [], tones = ['', '', '', ''];
    let count = 0;
    for (let i = 0; i < weeks * 7 && width; i++) {
      const day = plusDays(monday, i), column = Math.floor(i / 7), row = i % 7;
      if (day.getDate() <= 7 && row === 0 && column < weeks - 1) shapes.push(label(shortDay(day).split(' ').at(-1)!, column * cell, 12, 'start'));
      if (day > now) break;
      const sets = days.get(isoDate(day)) ?? 0;
      if (sets) count++;
      tones[sets === 0 ? 0 : sets >= 18 ? 3 : sets >= 10 ? 2 : 1] += box(column * cell, 18 + row * cell, cell - 2.5, cell - 2.5, 3);
    }
    const looks = ['var(--inset)', ...[0.45, 0.72, 1].map((k) => blend('var(--panel)', blue, k))];
    return { height: cell * 7 + 18, says: t(`${count} training days in ${weeks} weeks`, `${count} jours d'entraînement en ${weeks} semaines`), shapes: [...shapes, ...tones.map((d, i) => ({ d, fill: looks[i] }))] };
  });
}

/** The whole plan as a staircase. */
@Component({ selector: 'p-climb', imports: [Drawing], template: `<p-drawing [shapes]="shapes()" [width]="size().width" [height]="120" style="height: 120px" />`, host: { style: 'display: block' } })
export class ClimbChart {
  readonly steps = input.required<number>();
  protected readonly size = measured();
  protected readonly shapes = computed(() => {
    const n = this.steps(), slot = this.size().width / n, gap = n > 20 ? 2 : 3;
    return slot ? Array.from({ length: n }, (_, i): Shape => {
      const height = 120 * (0.14 + (0.86 * (i + 1)) / n);
      return { d: box(i * slot, 120 - height, slot - gap, height, 3), fill: blend('#55626a', '#ffc21a', n === 1 ? 1 : i / (n - 1)) };
    }) : [];
  });
}
