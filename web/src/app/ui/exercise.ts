import { Component, computed, effect, inject, input, output, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { daysBetween, t } from '../core/i18n';
import type { Equipment, Progression } from '../core/models';
import { Cast, Performer, castFolder, castLabel } from '../core/performer';
import { Store } from '../core/store';
import { moves } from '../moves/moves';
import { Glyph, LoadVisual, plateMath } from './load';
import { Overlays } from './overlays';
import { Icon, Notches, Spinner } from './parts';
import { View, still } from './view';

/** The guide in a sheet, from anywhere an exercise is listed. */
export async function showGuide(overlays: Overlays, inputs: { slug: string; name: string; exerciseId: string | null }) {
  const { GuideSheet } = await import('../features/guide');
  void overlays.sheet(GuideSheet, inputs);
}

/** The animated picture of a movement, as large as its place, shown by whoever the user chose. */
@Component({
  selector: 'p-move',
  template: `@if (!failed()) {
    @if (still()) {<canvas #first width="240" height="240"></canvas><img hidden [src]="source()" alt="" (load)="hold($any($event.target), first)" (error)="failed.set(true)" />}
    @else {<img loading="lazy" decoding="async" [src]="source()" alt="" (error)="failed.set(true)" />}
  }`,
})
export class MovePicture {
  readonly slug = input.required<string>();
  private readonly performer = inject(Performer);
  protected readonly still = still;
  protected readonly failed = signal(false);
  protected readonly source = computed(() => `assets/moves/${castFolder[this.performer.cast()]}${this.slug()}.webp`);

  constructor() {
    effect(() => {
      this.source();
      this.failed.set(false);
    });
  }

  /** For people who do not want things to move: only the first picture. */
  protected hold(image: HTMLImageElement, on: HTMLCanvasElement) {
    const draw = on.getContext('2d')!;
    draw.clearRect(0, 0, 240, 240);
    draw.drawImage(image, 0, 0, 240, 240);
  }
}

/** The photo an admin gave to an exercise. Until it is there, and if it cannot be had, what is inside. */
@Component({ selector: 'p-photo', template: `@if (address()) {<img [src]="address()" alt="" />} @else {<ng-content />}` })
export class ExercisePhoto {
  readonly exerciseId = input.required<string>();
  readonly version = input.required<string>();
  private readonly store = inject(Store);
  protected readonly address = signal<string | null>(null);

  constructor() {
    effect((onCleanup) => {
      let wanted = true;
      onCleanup(() => (wanted = false));
      this.store.photo(this.exerciseId(), this.version()).then((a) => wanted && this.address.set(a), () => {});
    });
  }
}

/**
 * The exercise in motion, to recognise it at a glance. Touch it to see how it is done.
 * Exercises the catalogue does not know show the photo an admin gave them, or the drawing of their equipment.
 */
@Component({
  selector: 'p-thumb',
  imports: [ExercisePhoto, Glyph, Icon, MovePicture],
  template: `
    @if (known(); as slug) {
      @if (opens()) {
        <button type="button" (click)="open(slug)" [attr.aria-label]="t('How to do it: ' + name(), 'Comment faire : ' + name())" [title]="t('See how to do it', 'Voir le mouvement')"><span class="square dark" [style.width.px]="size()" [style.height.px]="size()"><p-move [slug]="slug" /></span></button>
      } @else {
        <span class="square dark" [style.width.px]="size()" [style.height.px]="size()"><p-move [slug]="slug" /></span>
      }
    } @else {
      <span class="square" [style.width.px]="size()" [style.height.px]="size()">
        @if (exercise()?.picture; as version) {
          <p-photo [exerciseId]="exerciseId()!" [version]="version"><p-glyph [equipment]="equipment()" [heavier]="heavier()" [size]="size() * 0.62" /></p-photo>
        } @else {
          <p-glyph [equipment]="equipment()" [heavier]="heavier()" [size]="size() * 0.62" />
        }
      </span>
    }
    @if (heavier() && (known() || exercise()?.picture)) {<span class="mark"><p-icon name="arrow_upward" /></span>}
  `,
  host: { '[style.width.px]': 'size()', '[style.height.px]': 'size()' },
})
export class Thumb extends View {
  readonly exerciseId = input.required<string | null>();
  readonly name = input.required<string>();
  readonly equipment = input.required<Equipment>();
  /** Marks an exercise that is ready for more weight. */
  readonly heavier = input(false);
  readonly size = input(60);
  /** Whether touching it opens the guide. */
  readonly opens = input(true);
  private readonly overlays = inject(Overlays);
  private readonly store = inject(Store);
  protected readonly exercise = computed(() => this.store.exercises()?.find((e) => e.id === this.exerciseId()));
  protected readonly known = computed(() => {
    const slug = this.exercise()?.slug;
    return slug && moves.has(slug) ? slug : null;
  });

  protected open(slug: string) {
    void showGuide(this.overlays, { slug, name: this.name(), exerciseId: this.exerciseId() });
  }
}

/** Who shows the exercises: one face for each. Without `labels`, only the faces, on the dark ground of the 3D view. */
@Component({
  selector: 'p-cast',
  imports: [Icon, Spinner],
  template: `
    @for (c of performer.casts(); track c) {
      <button type="button" [attr.aria-pressed]="performer.cast() === c" [attr.aria-label]="name(c)" [title]="name(c)" (click)="performer.set(c)">
        <span class="face">@if (c === 'own') {<p-icon name="person" [size]="24" />} @else {<img [src]="'assets/figure/' + folder[c] + 'face.webp'" alt="" />}@if (busy() && performer.cast() === c) {<p-spinner [stroke]="3" />}</span>
        @if (labels()) {<span class="small-strong clip" [class.ink2]="performer.cast() !== c">{{ name(c) }}</span>}
      </button>
    }
  `,
  host: { '[class.labels]': 'labels()', role: 'group' },
})
export class CastPicker {
  readonly labels = input(true);
  /** The one just chosen is still on the way. */
  readonly busy = input(false);
  protected readonly performer = inject(Performer);
  protected readonly folder = castFolder;
  protected name(c: Cast) {
    return t(...castLabel[c]);
  }
}

/** One exercise and what comes next for it. */
@Component({
  selector: 'p-progression',
  imports: [Icon, Notches, RouterLink, Thumb],
  template: `
    <p-thumb class="own" [exerciseId]="p().exerciseId" [name]="p().name" [equipment]="p().equipment" [heavier]="p().readyForMore" [size]="64" />
    <div class="grow">
      <a class="strong cover" [routerLink]="['/exercise', p().exerciseId]">{{ p().name }}</a>
      <p class="small ink2" style="margin-top: 1px">{{ p().currentLabel }}</p>
      @if (p().status === 'building') {
        <p-notches class="mt8" [done]="p().daysAtWeight" [total]="p().reviewDays" />
      }
      <p class="small-strong mt6" [class]="p().needsAttention ? 'heavier' : 'ink2'">{{ next() }}</p>
    </div>
    <p-icon name="chevron_right" class="ink3" style="margin-left: -12px" />
  `,
  host: { class: 'row g14 lead', style: 'padding: 14px 16px' },
})
export class ProgressionRow extends View {
  readonly p = input.required<Progression>();
  readonly today = input.required<Date>();
  protected readonly next = computed(() => {
    const p = this.p(), now = this.today(), left = daysBetween(now, p.dueOn), due = this.kg(p.weightWhenDueKg);
    if (p.needsAttention) return p.headline;
    if (p.status === 'comeback') return `${p.headline}. ${t('Last done', 'Dernière fois')} ${this.ago(p.lastDate, now)}`;
    if (p.snoozedUntil) return t(`Reminder hidden until ${this.shortDay(p.snoozedUntil)}`, `Rappel masqué jusqu'au ${this.shortDay(p.snoozedUntil)}`);
    if (p.muted) return t('Reminders off', 'Rappels désactivés');
    if (p.weightWhenDueKg <= p.currentWeightKg) return p.headline;
    return left === 1 ? t(`${due} kg tomorrow`, `${due} kg demain`) : t(`${due} kg in ${left} days`, `${due} kg dans ${left} jours`);
  });
}

/** The advice at full size: name, the next load, the picture, and why. Shared by Today and the exercise page. */
@Component({
  selector: 'p-statement',
  imports: [LoadVisual, Thumb],
  template: `
    @if (showName()) {
      <div class="row g12 mb12"><p-thumb [exerciseId]="p().exerciseId" [name]="p().name" [equipment]="p().equipment" [size]="64" /><h2 class="heading grow">{{ p().name }}</h2></div>
    }
    <div class="row top g12">
      <div class="grow">
        <p class="small quiet">{{ moves() ? t('From ' + kg(p().currentWeightKg) + ' kg to', 'De ' + kg(p().currentWeightKg) + ' kg à') : repsOnly() ? t('Aim for', 'Visez') : t('Stay at', 'Restez à') }}</p>
        <p class="figure load mt2" [style.--wide]="wide()">{{ figure() }}<small class="load quiet">{{ repsOnly() ? 'reps' : 'kg' }}</small></p>
        @if (moves()) {
          <p class="load mt6" style="font-size: 17px" [style.color]="more() > 0 ? 'var(--yellow)' : '#ff8a85'">{{ (more() > 0 ? '+' : '−') + kg(more() > 0 ? more() : -more()) }} kg</p>
        }
        <div class="mt12">
          @if (!repsOnly()) {<p class="strong">{{ t(p().sets + ' sets of ' + p().targetReps, p().sets + ' séries de ' + p().targetReps) }}</p>}
          @if (plates()) {<p class="small quiet">{{ plates() }}</p>}
          @if (p().note) {<p class="small quiet">{{ p().note }}</p>}
        </div>
      </div>
      <p-load-visual [progression]="p()" />
    </div>
    <p class="small mt14">{{ p().reason }}</p>
  `,
  host: { class: 'statement', style: 'display: block' },
})
export class Statement extends View {
  readonly p = input.required<Progression>();
  readonly showName = input(true);
  protected readonly more = computed(() => this.p().nextWeightKg - this.p().currentWeightKg);
  protected readonly moves = computed(() => this.more() !== 0);
  protected readonly repsOnly = computed(() => this.p().nextWeightKg === 0);
  protected readonly figure = computed(() => (this.repsOnly() ? String(this.p().targetRepsMin) : this.kg(this.p().nextWeightKg)));
  /** Its width in ems, so that it shrinks rather than push the picture away. */
  protected readonly wide = computed(() => [...this.figure()].reduce((w, c) => w + (/\d/.test(c) ? 0.8 : 0.4), 0));
  protected readonly plates = computed(() => plateMath(this.p().equipment, this.p().nextWeightKg));
}

/** One line of a list of exercises to choose from. */
@Component({
  selector: 'p-choose',
  imports: [Thumb],
  template: `<button type="button" class="row g14 tap" style="width: 100%; padding: 7px 20px" (click)="chosen.emit()"><p-thumb [exerciseId]="e().id" [name]="e().name" [equipment]="e().equipment" [size]="56" [opens]="false" /><span class="grow"><span class="strong" style="display: block">{{ e().name }}</span><span class="small ink2">{{ muscleLabel(e().muscle) }}, {{ equipmentLabel(e().equipment).toLowerCase() }}</span></span></button>`,
})
export class ChooseRow extends View {
  readonly e = input.required<import('../core/models').Exercise>();
  readonly chosen = output();
}
