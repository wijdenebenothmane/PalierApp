import { Component, Injectable, computed, inject, input, linkedSignal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { CARDIO, CardioEffort, CardioEntry, CardioField, PlannedCardio, cardioKcal, describeEffort, distanceOf, durationLabel, fieldOf, longestBefore, machineName, machineOf } from '../core/cardio';
import { dateIn, isoDate, t, today } from '../core/i18n';
import type { PlanDate } from '../core/plan';
import { Performer, castFolder } from '../core/performer';
import { Store } from '../core/store';
import { Overlay, Overlays } from './overlays';
import { Icon, Remark, Stepper } from './parts';
import { SwipeAction, SwipeRow } from './swipe';
import { View } from './view';

export const swipes = {
  edit: (): SwipeAction => ({ icon: 'edit', label: t('Edit', 'Modifier'), tone: 'blue' }),
  remove: (): SwipeAction => ({ icon: 'delete_outline', label: t('Remove', 'Retirer'), tone: 'red' }),
  delete: (): SwipeAction => ({ icon: 'delete_outline', label: t('Delete', 'Supprimer'), tone: 'red' }),
};

/** A machine, used by whoever the user chose. */
@Component({ selector: 'p-machine', template: `<img [src]="source()" loading="lazy" decoding="async" alt="" />`, host: { class: 'square dark', '[style.width.px]': 'size()', '[style.height.px]': 'size()' }, styles: `:host { flex: none; } img { width: 100%; height: 100%; object-fit: var(--fit, cover); }` })
export class MachinePicture {
  readonly slug = input.required<string>();
  /** Without one it fills its place. */
  readonly size = input<number>();
  private readonly performer = inject(Performer);
  protected readonly source = computed(() => `assets/cardio/${castFolder[this.performer.cast()]}${this.slug()}.webp`);
}

@Component({
  imports: [MachinePicture],
  template: `
    <h2 class="heading mb12">{{ t('Which machine?', 'Quelle machine ?') }}</h2>
    <div class="gym">
      @for (m of machines(); track m) {<button type="button" (click)="close(m)" style="background: var(--floor)"><p-machine [slug]="m" style="width: 100%; border-radius: 0" /><span class="name strong">{{ name(m) }}</span></button>}
    </div>
  `,
})
class MachineSheet extends Overlay<string> {
  private readonly store = inject(Store);
  protected readonly name = machineName;
  /** The ones used most lately first. */
  protected readonly machines = computed(() => {
    const used = this.store.cardio().map((e) => e.machine), rank = (m: string) => (used.includes(m) ? used.indexOf(m) : used.length);
    return CARDIO.map((m) => m.slug).sort((a, b) => rank(a) - rank(b));
  });
}
export const pickMachine = (overlays: Overlays) => overlays.sheet(MachineSheet);

interface Done { effort: CardioEffort; date: Date; note: string | null }

/** How long, at which settings, and what it burns. */
@Component({
  imports: [Icon, MachinePicture, Remark, Stepper],
  template: `
    <div class="row g14 mb16"><p-machine [slug]="slug()" [size]="72" /><div class="grow"><h2 class="heading">{{ name() }}</h2><p class="small ink2">{{ planned() ? t('What the plan asks for', 'Ce que demande le planning') : t('What you did', 'Ce que vous avez fait') }}</p></div></div>
    <div class="row mb8"><span class="strong grow">{{ t('Time', 'Durée') }}</span><p-stepper [value]="effort().minutes" [min]="1" [max]="600" unit="min" [label]="t('Time', 'Durée')" (valueChange)="time($event)" /></div>
    <div class="wrap mb16">@for (m of times; track m) {<button type="button" class="chip answer" [class.on]="effort().minutes === m" [attr.aria-pressed]="effort().minutes === m" (click)="time(m)">{{ m }} min</button>}</div>
    @for (f of shown(); track f.field) {
      <div class="row g8 mb10">
        <span class="strong grow">{{ f.label }}</span>
        <p-stepper [value]="f.value" [step]="f.step" [max]="f.max" [unit]="f.unit" [label]="f.label" (valueChange)="put(f.field, $event)" />
        @if (f.extra) {<button type="button" class="icon-btn" style="margin-right: -10px" (click)="put(f.field, null)" [attr.aria-label]="t('Remove: ', 'Retirer : ') + f.label"><p-icon name="remove_circle_outline" [size]="18" /></button>}
      </div>
    }
    @if (others().length) {
      <div class="wrap mt12">@for (f of others(); track f.field) {<button type="button" class="chip answer ink2" (click)="put(f.field, f.start)">+ {{ f.label }}</button>}</div>
    }
    @if (!planned()) {
      <div class="row g8 mt16"><span class="strong grow">Date</span><input #day type="date" class="day" [value]="iso(date())" [max]="iso(now)" (change)="pick(day.value)" [attr.aria-label]="'Date'" /></div>
      <label class="field mt12"><input #words maxlength="300" placeholder=" " [value]="note()" (input)="note.set(words.value)" /><span>Note</span></label>
    }
    <div class="burn mt16">
      <p-icon name="local_fire_department" [size]="28" />
      <span class="grow"><b class="load">{{ kcal() }}</b> kcal@if (distance(); as d) {<span class="ink2">, {{ kg(d) }} km</span>}</span>
    </div>
    @if (!store.weightKnown() && effort().kcal == null) {<p class="tiny ink2 mt6">{{ t('Worked out for 70 kg: your plan is where to give your weight.', 'Calculé pour 70 kg : indiquez votre poids en créant votre planning.') }}</p>}
    @if (record(); as r) {<p-remark kind="record">{{ r }}</p-remark>}
    <button class="btn mt16" style="width: 100%" (click)="done()">{{ planned() ? t('Apply', 'Appliquer') : t('Save', 'Enregistrer') }}</button>
  `,
  styles: `
    .burn { display: flex; align-items: center; gap: 10px; padding: 14px; border-radius: 12px; background: var(--heavier-wash); }
    .burn p-icon { color: var(--heavier); } .burn b { font-size: 26px; }
    .day { padding: 8px 10px; border: 1px solid var(--line); border-radius: 10px; background: var(--floor); }
  `,
})
class EffortSheet extends Overlay<Done> {
  readonly slug = input.required<string>();
  readonly start = input.required<CardioEffort>();
  readonly on = input<Date>(today());
  readonly words = input<string | null>(null);
  /** Being changed: not a record to beat. */
  readonly entryId = input<string>();
  readonly planned = input(false);
  protected readonly store = inject(Store);
  protected readonly now = today();
  protected readonly times = [10, 15, 20, 30, 45, 60];
  protected readonly effort = linkedSignal(() => this.start());
  protected readonly date = linkedSignal(() => this.on());
  protected readonly note = linkedSignal(() => this.words() ?? '');
  protected readonly name = computed(() => machineName(this.slug()));

  private readonly fields = computed(() => {
    const { main, more } = machineOf(this.slug());
    return [...main, ...more].filter((f) => !this.planned() || (f !== 'kcal' && f !== 'heartRate')).map((field) => ({ field, extra: !main.includes(field), ...fieldOf(field, this.slug()) }));
  });
  protected readonly shown = computed(() => this.fields().flatMap((f) => (this.effort()[f.field] == null ? [] : [{ ...f, value: this.effort()[f.field]! }])));
  protected readonly others = computed(() => this.fields().filter((f) => this.effort()[f.field] == null).map((f) => (f.field === 'kcal' ? { ...f, start: this.kcal() } : f)));
  protected readonly kcal = computed(() => cardioKcal(this.slug(), this.effort(), this.store.bodyWeight()));
  protected readonly distance = computed(() => (this.effort().distanceKm ? null : Math.round((distanceOf(this.effort()) ?? 0) * 100) / 100));
  protected readonly record = computed(() => {
    const best = longestBefore(this.slug(), this.store.cardio(), this.entryId());
    if (this.planned() || best === null) return null;
    return this.effort().minutes > best ? t(`New longest time (it was ${durationLabel(best)})`, `Nouveau record de temps (c'était ${durationLabel(best)})`) : null;
  });

  private paced = true;
  /** Where the distance is always given, it goes with the time until it is typed. */
  protected time(minutes: number) {
    const { distanceKm, minutes: was } = this.start(), follows = this.paced && distanceKm && machineOf(this.slug()).main.includes('distanceKm');
    this.effort.update((e) => ({ ...e, minutes, ...(follows ? { distanceKm: Math.round((distanceKm * minutes * 10) / was) / 10 } : {}) }));
  }
  protected put(field: CardioField, value: number | null) {
    if (field === 'distanceKm') this.paced = false;
    this.effort.update((e) => ({ ...e, [field]: value === null ? undefined : Math.round(value * 100) / 100 }));
  }
  protected pick(value: string) {
    const date = dateIn(value);
    if (date && date <= this.now) this.date.set(date);
  }
  protected done() {
    this.close({ effort: this.effort(), date: this.date(), note: this.note().trim() || null });
  }
}

/** Logging, changing and taking back cardio, from wherever it is shown. */
@Injectable({ providedIn: 'root' })
export class CardioLog {
  private readonly store = inject(Store);
  private readonly overlays = inject(Overlays);

  /** The settings of last time on that machine, without what was only measured. */
  private usual(slug: string): CardioEffort {
    const { main, start } = machineOf(slug), last = this.store.cardio().find((e) => e.machine === slug)?.effort;
    if (!last) return start;
    const { kcal, heartRate, floors, distanceKm, ...settings } = last;
    return main.includes('distanceKm') && distanceKm ? { ...settings, distanceKm } : settings;
  }

  async add(date = today(), slug?: string | null) {
    if (!this.store.mine()) return;
    slug ??= await pickMachine(this.overlays);
    if (!slug) return;
    const done = await this.overlays.sheet(EffortSheet, { slug, start: this.usual(slug), on: date });
    if (done) this.save({ id: crypto.randomUUID(), machine: slug, planCardioId: null, ...done });
  }
  async edit(entry: CardioEntry) {
    if (!this.store.mine()) return;
    const done = await this.overlays.sheet(EffortSheet, { slug: entry.machine, start: entry.effort, on: entry.date, words: entry.note, entryId: entry.id });
    // On another day it is no longer that of the plan.
    if (done) this.save({ ...entry, ...done, planCardioId: isoDate(done.date) === isoDate(entry.date) ? entry.planCardioId : null });
  }
  remove(entry: CardioEntry) {
    if (!this.store.mine()) return;
    const name = machineName(entry.machine);
    void this.store.deleteCardio(entry.id, name);
    this.overlays.toast(t(`${name} removed`, `${name} : retiré`), { label: t('Undo', 'Annuler'), run: () => void this.store.saveCardio(entry, name) });
  }

  private save(entry: CardioEntry) {
    const best = longestBefore(entry.machine, this.store.cardio(), entry.id), name = machineName(entry.machine);
    void this.store.saveCardio(entry, name);
    const { minutes } = entry.effort, kcal = cardioKcal(entry.machine, entry.effort, this.store.bodyWeight());
    navigator.vibrate?.(30);
    this.overlays.toast(best !== null && minutes > best ? t(`New record on ${name}: ${durationLabel(minutes)}, ${kcal} kcal`, `Nouveau record, ${name} : ${durationLabel(minutes)}, ${kcal} kcal`) : `${name} : ${durationLabel(minutes)}, ${kcal} kcal`);
  }

  // ── The cardio of a day ──

  private entryOf(day: PlanDate, c: PlannedCardio): CardioEntry {
    return { id: c.entryId ?? crypto.randomUUID(), date: day.date, machine: c.machine, effort: c.effort, note: c.note, planCardioId: c.planCardioId };
  }
  /** Done as asked, or not done after all. */
  tick(day: PlanDate, c: PlannedCardio, done = !c.entryId) {
    if (done === !!c.entryId || !this.store.mine()) return;
    if (done) this.save(this.entryOf(day, c));
    else this.remove(this.entryOf(day, c));
  }
  adjust(day: PlanDate, c: PlannedCardio) {
    return this.edit(this.entryOf(day, c));
  }

  /** What the plan should ask for: null when closed without a choice. */
  async ask(slug?: string | null, effort?: CardioEffort) {
    slug ??= await pickMachine(this.overlays);
    const done = slug && (await this.overlays.sheet(EffortSheet, { slug, start: effort ?? this.usual(slug), planned: true }));
    return done ? { machine: slug!, effort: done.effort } : null;
  }
}

/** Some entries, one under the other: swipe to change or delete, touch to change. */
@Component({
  selector: 'p-cardio-rows',
  imports: [Icon, MachinePicture, RouterLink, SwipeRow],
  template: `
    @for (e of entries(); track e.id) {
      <p-swipe [right]="mine() ? swipes.edit() : null" [left]="mine() ? swipes.delete() : null" (swipedRight)="log.edit(e)" (swipedLeft)="log.remove(e)">
        <div class="row g12" style="padding: 10px 6px 10px 14px">
          @if (!dated()) {<a [routerLink]="['/cardio', e.machine]" [attr.aria-label]="name(e)"><p-machine [slug]="e.machine" [size]="56" /></a>}
          <button type="button" class="grow" [disabled]="!mine()" (click)="log.edit(e)"><span class="strong" style="display: block">{{ dated() ? fullDay(e.date) : name(e) }}</span><span class="small ink2" style="display: block">{{ describe(e.machine, e.effort) }}</span><span class="tiny ink3">{{ kcal(e) }} kcal{{ e.note ? ' · ' + e.note : '' }}</span></button>
          @if (mine()) {<button type="button" class="icon-btn" (click)="log.remove(e)" [attr.aria-label]="t('Delete ', 'Supprimer ') + name(e)"><p-icon name="delete_outline" [size]="20" /></button>}
        </div>
      </p-swipe>
    }
  `,
  host: { class: 'panel rows' },
})
export class CardioRows extends View {
  readonly entries = input.required<readonly CardioEntry[]>();
  /** All of one machine: the day tells them apart. */
  readonly dated = input(false);
  protected readonly log = inject(CardioLog);
  private readonly store = inject(Store);
  protected readonly mine = this.store.mine;
  protected readonly swipes = swipes;
  protected readonly describe = describeEffort;
  protected name(e: CardioEntry) {
    return machineName(e.machine);
  }
  protected kcal(e: CardioEntry) {
    return cardioKcal(e.machine, e.effort, this.store.bodyWeight());
  }
}

/** What was done on the machines that day, with the way to add more. */
@Component({
  selector: 'p-cardio-day',
  imports: [CardioRows, Icon],
  template: `
    @if (entries().length) {<p-cardio-rows class="mb12" [entries]="entries()" />}
    @if (mine()) {<button type="button" class="btn outline" style="width: 100%" (click)="log.add(date())"><p-icon name="directions_run" [size]="18" />{{ t('Add cardio', 'Ajouter du cardio') }}</button>}
  `,
  host: { style: 'display: block' },
})
export class CardioDay extends View {
  readonly date = input.required<Date>();
  protected readonly log = inject(CardioLog);
  private readonly store = inject(Store);
  protected readonly mine = this.store.mine;
  protected readonly entries = computed(() => this.store.cardio().filter((e) => isoDate(e.date) === isoDate(this.date())));
}
