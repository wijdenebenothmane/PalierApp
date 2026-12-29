import { Component, ElementRef, computed, inject, input, output, signal, viewChild } from '@angular/core';
import { t } from '../core/i18n';
import type { PlanDate, SessionStatus } from '../core/plan';
import { Random } from '../moves/random';
import { Drawing, Shape, line } from './drawing';
import { IconName, icons } from './icons';
import { Nav } from './nav';
import { Overlays } from './overlays';
import { Snow } from './snow';
import { View, measured } from './view';

@Component({ selector: 'p-icon', template: `<svg viewBox="0 0 24 24" aria-hidden="true"><path [attr.d]="path()" /></svg>`, host: { '[style.width.px]': 'size()', '[style.height.px]': 'size()' } })
export class Icon {
  readonly name = input.required<IconName>();
  readonly size = input<number>();
  protected readonly path = computed(() => icons[this.name()]);
}

@Component({
  selector: 'p-spinner',
  template: `<svg viewBox="0 0 36 36" fill="none" stroke="currentColor" [attr.stroke-width]="stroke()"><circle cx="18" cy="18" r="15.5" stroke-dasharray="62 100" /></svg>`,
  host: { role: 'progressbar', '[style.width.px]': 'size()', '[style.height.px]': 'size()', '[attr.aria-label]': 'label' },
})
export class Spinner {
  readonly size = input<number>();
  readonly stroke = input(4);
  protected get label() { return t('Loading', 'Chargement'); }
}

/** The mark: three plates of a stack climbing like stairs, the pin in the top one. */
@Component({
  selector: 'p-mark',
  template: `<svg viewBox="0 0 48 48" [attr.width]="size()" [attr.height]="size()" aria-hidden="true">
    <g fill="var(--ink)"><rect x="3" y="33" width="38" height="9" rx="2.5" /><rect x="14" y="21" width="27" height="9" rx="2.5" /></g>
    <g fill="var(--yellow)"><rect x="25" y="9" width="16" height="9" rx="2.5" /><rect x="41" y="11.5" width="6" height="4" rx="2" /></g>
  </svg>`,
})
export class Mark {
  readonly size = input(40);
}

/** Scrolling page with a big title, pull to refresh, and a readable width on large screens. */
@Component({
  selector: 'p-page',
  imports: [Icon, Spinner],
  template: `
    @if (pulled() > 0 || refreshing()) {
      <div class="pull" [style.transform]="'translateY(' + (refreshing() ? 24 : pulled() * 0.4) + 'px)'" [style.opacity]="refreshing() ? 1 : pulled() / 90"><p-spinner [size]="40" [stroke]="3" /></div>
    }
    <div class="page" [class.wide]="wide()">
      @if (back()) {
        <button class="icon-btn back ink" (click)="nav.back()" [attr.aria-label]="t('Back', 'Retour')" [title]="t('Back', 'Retour')"><p-icon name="arrow_back" /></button>
      }
      <header>
        <div class="grow">
          @if (subtitle()) {
            <p class="small ink2" style="margin-bottom: 4px">{{ subtitle() }}</p>
          }
          <h1 class="title">{{ title() }}</h1>
        </div>
        <ng-content select="[actions]" />
      </header>
      <ng-content />
    </div>
  `,
  host: { '(touchstart)': 'start($event)', '(touchmove)': 'move($event)', '(touchend)': 'end()', '(touchcancel)': 'pulled.set(0)' },
})
export class Page extends View {
  readonly title = input.required<string>();
  readonly subtitle = input<string | null>();
  readonly back = input(false);
  readonly wide = input(false);
  readonly refresh = input<() => Promise<unknown>>();
  protected readonly nav = inject(Nav);
  protected readonly pulled = signal(0);
  protected readonly refreshing = signal(false);
  private from: { x: number; y: number } | null = null;

  protected start(e: TouchEvent) {
    const { clientX: x, clientY: y } = e.touches[0];
    this.from = this.refresh() && !this.refreshing() && scrollY <= 0 && e.touches.length === 1 ? { x, y } : null;
  }
  protected move(e: TouchEvent) {
    if (!this.from) return;
    const down = e.touches[0].clientY - this.from.y, across = Math.abs(e.touches[0].clientX - this.from.x);
    if (scrollY > 0 || (this.pulled() === 0 && across > Math.abs(down))) this.from = null;
    this.pulled.set(this.from ? Math.min(130, Math.max(0, down - 12)) : 0);
  }
  protected async end() {
    const far = this.pulled() > 90;
    this.pulled.set(0);
    if (!far) return;
    this.refreshing.set(true);
    try {
      await this.refresh()!();
    } finally {
      this.refreshing.set(false);
    }
  }
}

@Component({
  selector: 'p-section',
  template: `
    <header>
      <div class="grow">
        <h2 class="heading">{{ title() }}</h2>
        @if (hint()) {
          <p class="small ink2 mt2">{{ hint() }}</p>
        }
      </div>
      <ng-content select="[trailing]" />
    </header>
    <ng-content />
  `,
  host: { class: 'section' },
})
export class Section {
  readonly title = input.required<string>();
  readonly hint = input<string | null>();
}

/** A short remark with an icon: something assumed, something odd, a record. */
@Component({ selector: 'p-remark', imports: [Icon], template: `<p-icon [name]="look()[0]" /><span class="grow"><ng-content /></span>`, host: { '[class]': 'look()[1]' } })
export class Remark {
  readonly kind = input<'assumed' | 'warning' | 'record'>('warning');
  protected readonly look = computed(() => ({ assumed: ['help_outline', 'heavier'], warning: ['error_outline', 'red'], record: ['military_tech', 'green'] })[this.kind()] as [IconName, string]);
}

/** What to show instead of data: why, and what to do about it. */
@Component({ selector: 'p-empty', template: `<h2 class="heading">{{ title() }}</h2><p class="body ink2 mt6 mb16">{{ text() }}</p><ng-content />` })
export class Empty {
  readonly title = input.required<string>();
  readonly text = input.required<string>();
}

@Component({
  selector: 'p-loading',
  imports: [Empty, Spinner],
  template: `
    @if (error(); as text) {
      <p-empty [title]="t('Could not load your training', 'Impossible de charger votre entraînement')" [text]="text">
        <button class="btn outline" (click)="retry.emit()">{{ t('Try again', 'Réessayer') }}</button>
      </p-empty>
    } @else {
      <div class="row" style="justify-content: center; padding: 48px"><p-spinner /></div>
    }
  `,
})
export class Loading extends View {
  readonly error = input<string | null>();
  readonly retry = output();
}

/** Recycled-rubber gym tile: near-black with coloured flecks, or with snow falling. */
@Component({ selector: 'p-tile', imports: [Drawing, Snow], template: `@if (snow()) {<p-snow />} @else {<p-drawing [shapes]="flecks()" [width]="size().width" [height]="size().height" />}<div class="in"><ng-content /></div>` })
export class Tile {
  readonly snow = input(false);
  private readonly inner = measured();
  protected readonly size = computed(() => ({ width: Math.max(1, this.inner().width + 40), height: Math.max(1, this.inner().height + 40) }));
  protected readonly flecks = computed<Shape[]>(() => {
    const { width, height } = this.size();
    if (width <= 41) return [];
    const random = new Random(20), looks = [['#6f8088', 0.36], ['#4c6fa8', 0.3], ['#a5b1b8', 0.28], ['#ffc21a', 0.2]] as const, paths = ['', '', '', ''];
    for (let i = Math.min(1400, Math.round((width * height) / 620)); i > 0; i--) {
      const x = random.double() * width, y = random.double() * height, r = 0.7 + random.double() * 1.7, turn = random.double() * Math.PI;
      const points = [0, 1, 2, 3].map((k): [number, number] => {
        const a = turn + (k * Math.PI) / 2 + random.double() * 0.7, d = r * (0.6 + random.double() * 0.8);
        return [x + Math.cos(a) * d, y + Math.sin(a) * d];
      });
      const pick = random.double();
      paths[pick < 0.5 ? 0 : pick < 0.75 ? 1 : pick < 0.95 ? 2 : 3] += line(points, true);
    }
    return paths.map((d, i) => ({ d, fill: looks[i][0], opacity: looks[i][1] }));
  });
}

/** A number with big minus and plus buttons, made for sweaty thumbs; tap the number to type it. */
@Component({
  selector: 'p-stepper',
  imports: [Icon],
  template: `
    <button type="button" [disabled]="value() - step() < min()" (click)="valueChange.emit(value() - step())" [title]="t('Less', 'Moins')" [attr.aria-label]="label() + ', ' + t('Less', 'Moins')"><p-icon name="remove" [size]="20" /></button>
    <button type="button" class="value" (click)="type()" [attr.aria-label]="label() + ' ' + kg(value()) + ' ' + (unit() ?? '')"><span><b class="load">{{ kg(value()) }}</b>@if (unit()) {<span class="tiny ink2">&nbsp;{{ unit() }}</span>}</span></button>
    <button type="button" [disabled]="value() + step() > max()" (click)="valueChange.emit(value() + step())" [title]="t('More', 'Plus')" [attr.aria-label]="label() + ', ' + t('More', 'Plus')"><p-icon name="add" [size]="20" /></button>
  `,
  host: { role: 'group', '[attr.aria-label]': 'label()' },
})
export class Stepper extends View {
  readonly value = input.required<number>();
  readonly valueChange = output<number>();
  readonly step = input(1);
  readonly min = input(0);
  readonly max = input(999);
  readonly unit = input<string>();
  readonly label = input.required<string>();
  private readonly overlays = inject(Overlays);

  protected async type() {
    const typed = await this.overlays.number(this.label(), this.value(), this.unit());
    if (typed !== null) this.valueChange.emit(Math.min(this.max(), Math.max(this.min(), typed)));
  }
}

@Component({
  selector: 'p-segments',
  template: `
    @for (o of options(); track o.value) {
      <button type="button" class="small-strong" [attr.aria-pressed]="o.value === value()" (click)="o.value !== value() && valueChange.emit(o.value)">{{ o.label }}</button>
    }
  `,
  host: { role: 'group' },
})
export class Segments<T> {
  readonly options = input.required<readonly { value: T; label: string }[]>();
  readonly value = input.required<T>();
  readonly valueChange = output<T>();
}

/** Three dots, and what one can do. */
@Component({
  selector: 'p-menu',
  imports: [Icon],
  template: `
    <button type="button" #dots class="icon-btn" aria-haspopup="menu" [attr.aria-label]="label()" [title]="label()" (click)="show(dots)"><p-icon name="more_vert" /></button>
    <div #list class="menu" popover role="menu">
      @for (i of items(); track i.label) {
        <button type="button" class="tap" role="menuitem" (click)="list.hidePopover(); i.run()">{{ i.label }}</button>
      }
    </div>
  `,
})
export class Menu {
  readonly items = input.required<readonly { label: string; run: () => unknown }[]>();
  readonly label = input.required<string>();
  private readonly list = viewChild.required<ElementRef<HTMLElement>>('list');

  protected show(dots: HTMLElement) {
    const list = this.list().nativeElement, at = dots.getBoundingClientRect();
    list.showPopover();
    list.style.left = `${Math.max(8, at.right - list.offsetWidth)}px`;
    list.style.top = `${Math.max(8, Math.min(at.top, innerHeight - list.offsetHeight - 8))}px`;
    list.querySelector('button')?.focus();
    addEventListener('scroll', () => list.matches(':popover-open') && list.hidePopover(), { once: true, passive: true });
  }
}

/** Days spent at a weight out of the review period, as notches: each one is a day. */
@Component({
  selector: 'p-notches',
  template: `@for (on of days(); track $index) {<i [class.on]="on"></i>}`,
  host: { class: 'notches', role: 'img', '[class.many]': 'total() > 21', '[attr.aria-label]': 'label()' },
})
export class Notches {
  readonly done = input.required<number>();
  readonly total = input.required<number>();
  protected readonly days = computed(() => Array.from({ length: this.total() }, (_, i) => i < this.done()));
  protected readonly label = computed(() => t(`Day ${this.done()} of ${this.total()}`, `Jour ${this.done()} sur ${this.total()}`));
}

/** A stair per step of a journey, lit up to where one stands. */
@Component({
  selector: 'p-stairs',
  template: `@for (i of steps(); track i) {<i [class.on]="i <= at()" [style.height.%]="((i + 1) / count()) * 100"></i>}`,
  host: { class: 'stairs', role: 'img', '[attr.aria-label]': 'label()' },
})
export class Stairs {
  readonly count = input.required<number>();
  readonly at = input.required<number>();
  protected readonly steps = computed(() => Array.from({ length: this.count() }, (_, i) => i));
  protected readonly label = computed(() => t(`Step ${this.at() + 1} of ${this.count()}`, `Étape ${this.at() + 1} sur ${this.count()}`));
}

export type Fact = readonly [IconName, string];

/** Time, sets and calories on one line. */
@Component({ selector: 'p-facts', imports: [Icon], template: `@for (f of facts(); track f[0]) {<span class="small-strong"><p-icon [name]="f[0]" />{{ f[1] }}</span>}`, host: { class: 'facts' } })
export class Facts {
  readonly facts = input.required<readonly Fact[]>();
}

export const minutesLabel = (m: number) => (m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, '0')}`);
export const thousands = (n: number) => (n < 1000 ? `${n}` : `${Math.floor(n / 1000)}\u00A0${String(n % 1000).padStart(3, '0')}`);

export function factsOf(day: PlanDate): Fact[] {
  const { sets, setsDone, tasks, kcal, kcalBurned } = day, all: Fact[] = [];
  if (tasks > 0) all.push(['schedule', t(`about ${minutesLabel(day.minutes)}`, `environ ${minutesLabel(day.minutes)}`)]);
  if (sets > 0) all.push(['check', t(`${setsDone} of ${sets} sets`, `${setsDone} séries sur ${sets}`)]);
  const some = kcalBurned > 0 && kcalBurned !== kcal;
  return [...all, ['local_fire_department', some ? (tasks > 0 ? t(`${kcalBurned} of ${kcal} kcal`, `${kcalBurned} kcal sur ${kcal}`) : `${kcalBurned} kcal`) : `${kcal} kcal`]];
}

export const statusLabel = (s: SessionStatus) =>
  ({ done: t('done', 'faite'), partial: t('partly done', 'faite en partie'), missed: t('missed', 'manquée'), today: t('today', "aujourd'hui"), upcoming: t('to come', 'à venir') })[s];

/** A session as a plate seen from the front: full when done. */
@Component({
  selector: 'p-dot',
  imports: [Icon],
  template: `@if (status() === 'done' && size() >= 20) {<p-icon name="check" [size]="size() * 0.6" />}`,
  host: { '[class]': 'status()', '[style.width.px]': 'size()', '[style.height.px]': 'size()', role: 'img', '[attr.aria-label]': 'label()' },
})
export class Dot {
  readonly status = input.required<SessionStatus>();
  readonly size = input(14);
  protected readonly label = computed(() => statusLabel(this.status()));
}

/** Copies its text when touched. */
@Component({ selector: 'p-copy', imports: [Icon], template: `<button type="button" class="copy" (click)="copy()"><span>{{ text() }}</span><p-icon name="copy" /></button>` })
export class Copy {
  readonly text = input.required<string>();
  private readonly overlays = inject(Overlays);
  protected async copy() {
    await navigator.clipboard.writeText(this.text());
    this.overlays.toast(t('Copied', 'Copié'));
  }
}
