import { Component, computed, effect, inject, signal, untracked } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { messageOf } from '../core/api';
import { CardioEntry, cardioKcal, describeEffort, durationLabel, machineName } from '../core/cardio';
import { dateIn, isoDate, mondayOf, monthName, plusDays, sameDay, shortWeekday, t, today, tonnage } from '../core/i18n';
import type { Workout, WorkoutExercise } from '../core/models';
import { Store } from '../core/store';
import { CardioLog, MachinePicture, swipes } from '../ui/cardio';
import { DaysHeatmap } from '../ui/charts';
import { Thumb } from '../ui/exercise';
import { Overlays } from '../ui/overlays';
import { Icon, Loading, Page, Remark, Section } from '../ui/parts';
import { SwipeRow } from '../ui/swipe';
import { View } from '../ui/view';

/** One day at a time, chosen in its week or in a calendar: what was done, and the way to change it. */
@Component({
  selector: 'p-journal',
  imports: [DaysHeatmap, Icon, Loading, MachinePicture, Page, Remark, RouterLink, Section, SwipeRow, Thumb],
  template: `
    <p-page title="Journal" [subtitle]="subtitle()" [refresh]="reload">
      @if (store.mine()) {<a actions class="btn text" routerLink="/log" [queryParams]="{ on: iso(date()) }"><p-icon name="add" [size]="18" />{{ t('Add', 'Ajouter') }}</a>}
      <div class="row mb8">
        <label class="btn text month"><p-icon name="calendar_month" [size]="20" /><span>{{ monthName(date()) }}</span>
          <input #day type="date" [value]="iso(date())" [max]="iso(now)" (change)="pick(day.value)" (click)="day.showPicker()" [attr.aria-label]="t('Choose a day', 'Choisir un jour')" /></label>
        @if (!sameDay(date(), now)) {<button class="icon-btn blue" (click)="date.set(now)" [attr.aria-label]="t('Back to today', &quot;Revenir à aujourd'hui&quot;)" [title]="t('Back to today', &quot;Revenir à aujourd'hui&quot;)"><p-icon name="today" /></button>}
        <button class="icon-btn" (click)="week(-1)" [attr.aria-label]="t('Previous week', 'Semaine précédente')"><p-icon name="chevron_left" /></button>
        <button class="icon-btn" [disabled]="last()" (click)="week(1)" [attr.aria-label]="t('Next week', 'Semaine suivante')"><p-icon name="chevron_right" /></button>
      </div>
      <div class="days" role="group" [attr.aria-label]="t('Days of the week', 'Jours de la semaine')" (pointerdown)="from = $event.clientX" (pointerup)="swiped($event.clientX)">
        @for (d of strip(); track iso(d.date)) {
          <button [class.on]="d.on" [class.now]="d.now" [disabled]="d.date > now" [attr.aria-pressed]="d.on" (click)="date.set(d.date)" [attr.aria-label]="fullDay(d.date) + (d.done ? t(', trained', ', entraînement noté') : '')">
            <b class="load">{{ d.date.getDate() }}</b><span class="tiny">{{ shortWeekday(d.date) }}</span><i [class.done]="d.done"></i>
          </button>
        }
      </div>

      <p-section [title]="title()">
        @if (some()) {
          <div trailing class="row">
            <a class="btn text" [routerLink]="['/workout', iso(date())]">{{ t('See all', 'Voir tout') }}</a>
            @if (store.mine()) {<button class="icon-btn" (click)="removeDay()" [attr.aria-label]="t('Delete this day', 'Supprimer cette journée')" [title]="t('Delete this day', 'Supprimer cette journée')"><p-icon name="delete_outline" [size]="20" /></button>}
          </div>
        }
        <div class="panel">
          <div class="head">
            <span class="date small-strong"><p-icon name="calendar_today" [size]="16" />{{ fullDay(date()) }}</span>
            @if (some()) {<p class="small ink2 mt8">{{ totals() }}</p>}
          </div>
          @if (!known() && !cardio().length) {
            <p-loading class="pad" [error]="error()" (retry)="reload()" />
          } @else if (!some()) {
            <div class="none">
              <p class="body ink2">{{ sameDay(date(), now) ? t('Nothing noted yet today.', "Rien de noté pour l'instant aujourd'hui.") : t('Nothing noted on this day.', 'Rien de noté ce jour-là.') }}</p>
              @if (store.mine()) {<a class="btn mt14" routerLink="/log" [queryParams]="{ on: iso(date()) }"><p-icon name="add" [size]="18" />{{ t('Log a workout', 'Noter une séance') }}</a>}
            </div>
          } @else {
            <div class="rows">
              @for (e of workout()?.exercises; track e.exerciseId) {
                <p-swipe [right]="store.mine() ? swipes.edit() : null" [left]="store.mine() ? swipes.remove() : null" [leaves]="false" (swipedRight)="edit(e)" (swipedLeft)="drop(e)"><div class="one">
                  <p-thumb [exerciseId]="e.exerciseId" [name]="e.name" [equipment]="e.equipment" [size]="56" />
                  <a class="grow" [routerLink]="['/exercise', e.exerciseId]">
                    <span class="strong">{{ e.name }}</span><span class="small-strong green">{{ store.kcalOf(e) }} kcal</span><span class="small ink2">{{ describeSets(e.sets) }}</span>
                    @if (unsure(e)) {<p-remark kind="assumed">{{ t('To confirm', 'À confirmer') }}</p-remark>}
                  </a>
                  @if (store.mine()) {<button class="btn text" (click)="edit(e)" [attr.aria-label]="t('Edit ', 'Modifier ') + e.name">{{ t('Edit', 'Modifier') }}</button>}
                </div></p-swipe>
              }
              @for (e of cardio(); track e.id) {
                <p-swipe [right]="store.mine() ? swipes.edit() : null" [left]="store.mine() ? swipes.delete() : null" (swipedRight)="log.edit(e)" (swipedLeft)="log.remove(e)"><div class="one">
                  <p-machine [slug]="e.machine" [size]="56" />
                  <a class="grow" [routerLink]="['/cardio', e.machine]">
                    <span class="strong">{{ machineName(e.machine) }}</span><span class="small-strong green">{{ kcal(e) }} kcal</span><span class="small ink2">{{ describeEffort(e.machine, e.effort) }}</span>
                  </a>
                  @if (store.mine()) {<button class="btn text" (click)="log.edit(e)" [attr.aria-label]="t('Edit ', 'Modifier ') + machineName(e.machine)">{{ t('Edit', 'Modifier') }}</button>}
                </div></p-swipe>
              }
            </div>
          }
        </div>
      </p-section>
      @if (store.stats()?.days?.size) {
        <p-section [title]="t('Last months', 'Les derniers mois')"><div class="panel pad"><p-heatmap [days]="store.stats()!.days" [today]="store.stats()!.today" /></div></p-section>
      }
    </p-page>
  `,
  styles: `
    .month { position: relative; margin: 0 auto 0 -12px; min-width: 0; color: var(--ink); }
    .month span { overflow: hidden; white-space: nowrap; text-overflow: ellipsis; }
    .month input { position: absolute; inset: 0; width: 100%; opacity: 0; cursor: pointer; }
    .days { display: grid; grid-template-columns: repeat(7, 1fr); gap: 6px; touch-action: pan-y; }
    .days button { display: flex; flex-direction: column; align-items: center; gap: 6px; padding: 12px 0 8px; border-radius: 12px; background: var(--panel); box-shadow: inset 0 0 0 1px var(--line); transition: background-color 0.15s, color 0.15s; }
    .days b { font-size: clamp(15px, 4.6vw, 20px); }
    .days span { color: var(--ink2); }
    .days i { width: 5px; height: 5px; border-radius: 50%; }
    .days i.done { background: var(--green); }
    .days .now { box-shadow: inset 0 0 0 1.5px var(--blue); }
    .days .on { background: var(--blue); color: var(--on-blue); }
    .days .on span { color: inherit; }
    .days .on i.done { background: currentColor; }
    .days :disabled { opacity: 0.4; }
    .head { padding: 14px 16px 10px; }
    .date { display: inline-flex; align-items: center; gap: 8px; padding: 6px 12px; border-radius: 100px; box-shadow: inset 0 0 0 1px var(--line); }
    .none { padding: 6px 16px 20px; }
    .one { display: flex; align-items: center; gap: 14px; padding: 12px 6px 12px 16px; }
    .one a > span { display: block; }
  `,
})
export class JournalPage extends View {
  protected readonly store = inject(Store);
  protected readonly log = inject(CardioLog);
  private readonly overlays = inject(Overlays);
  private readonly router = inject(Router);
  protected readonly swipes = swipes;
  protected readonly monthName = monthName;
  protected readonly shortWeekday = shortWeekday;
  protected readonly sameDay = sameDay;
  protected readonly machineName = machineName;
  protected readonly describeEffort = describeEffort;

  protected readonly now = today();
  protected readonly date = signal(this.now);
  private readonly monday = computed(() => mondayOf(this.date()), { equal: sameDay });
  /** The workouts of the weeks looked at, by their Monday. */
  private readonly weeks = signal<ReadonlyMap<string, readonly Workout[]>>(new Map());
  protected readonly error = signal<string | null>(null);

  protected readonly subtitle = computed(() => {
    const s = this.store.stats();
    return s && this.t(`${s.totalWorkouts} workouts, ${this.tonnage(s.totalVolumeKg)} lifted`, `${s.totalWorkouts} séances, ${this.tonnage(s.totalVolumeKg)} soulevés`);
  });
  protected readonly last = computed(() => plusDays(this.monday(), 7) > this.now);
  protected readonly known = computed(() => this.weeks().has(isoDate(this.monday())));
  private readonly lifted = computed(() => this.weeks().get(isoDate(this.monday())) ?? []);
  protected readonly strip = computed(() => {
    const done = new Set([...this.lifted(), ...this.store.cardio()].map((x) => isoDate(x.date)));
    return Array.from({ length: 7 }, (_, i) => plusDays(this.monday(), i)).map((date) => ({ date, on: sameDay(date, this.date()), now: sameDay(date, this.now), done: done.has(isoDate(date)) }));
  });
  protected readonly workout = computed(() => this.lifted().find((w) => sameDay(w.date, this.date())) ?? null);
  protected readonly cardio = computed(() => this.store.cardio().filter((e) => sameDay(e.date, this.date())));
  protected readonly some = computed(() => !!this.workout() || this.cardio().length > 0);
  protected readonly title = computed(() => this.workout()?.name ?? (this.cardio().length ? 'Cardio' : t('Exercises', 'Exercices')));
  protected readonly totals = computed(() => {
    const w = this.workout(), cardio = this.cardio(), time = durationLabel(cardio.reduce((a, c) => a + c.effort.minutes, 0));
    const kcal = (w?.exercises ?? []).reduce((a, e) => a + this.store.kcalOf(e), 0) + cardio.reduce((a, c) => a + this.kcal(c), 0);
    return [...(w ? [summary(w)] : []), ...(cardio.length ? [t(`${time} of cardio`, `${time} de cardio`)] : []), t(`about ${kcal} kcal`, `environ ${kcal} kcal`)].join(' · ');
  });

  constructor() {
    super();
    let seen = this.store.board();
    effect(() => {
      const board = this.store.board(), key = isoDate(this.monday());
      untracked(() => {
        // Anything new on the board means the weeks are out of date; the one on screen stays until it is loaded again.
        const changed = board !== seen;
        seen = board;
        if (changed) this.weeks.update((all) => new Map([...all].filter(([k]) => k === key)));
        if (changed || !this.known()) void this.reload();
      });
    });
  }

  private asked = 0;
  protected readonly reload = async () => {
    const monday = this.monday(), turn = ++this.asked;
    this.error.set(null);
    try {
      const found = await this.store.workouts(monday, plusDays(monday, 6));
      // Asked again since: that answer is the right one.
      if (turn === this.asked || !this.weeks().has(isoDate(monday))) this.weeks.update((all) => new Map(all).set(isoDate(monday), found));
    } catch (e) {
      if (turn === this.asked) this.error.set(messageOf(e));
    }
  };

  protected pick(value: string) {
    const date = dateIn(value);
    if (date && date <= this.now) this.date.set(date);
  }
  /** The same day of another week, or today when that is still to come. */
  protected week(by: number) {
    const to = plusDays(this.date(), 7 * by);
    if (by < 0 || !this.last()) this.date.set(to > this.now ? this.now : to);
  }
  protected from = 0;
  protected swiped(x: number) {
    if (Math.abs(x - this.from) > 60) this.week(x > this.from ? -1 : 1);
  }

  protected unsure(e: WorkoutExercise) {
    return e.sets.some((s) => s.isAssumed);
  }
  protected kcal(e: CardioEntry) {
    return cardioKcal(e.machine, e.effort, this.store.bodyWeight());
  }
  protected edit(e: WorkoutExercise) {
    void this.router.navigate(['/workout', isoDate(this.date())], { queryParams: { change: e.exerciseId } });
  }

  private save({ date, title, notes }: Workout, exercises: readonly WorkoutExercise[]) {
    return this.overlays.attempt(async () => {
      const saved = await this.store.saveWorkout(date, { title, notes, exercises }), key = isoDate(mondayOf(date));
      this.weeks.update((all) => new Map(all).set(key, [...(all.get(key) ?? []).filter((w) => !sameDay(w.date, date)), ...(saved ? [saved] : [])]));
    });
  }
  /** Out of the workout, with a way back. */
  protected async drop(e: WorkoutExercise) {
    const w = this.workout()!;
    if (await this.save(w, w.exercises.filter((x) => x !== e))) this.overlays.toast(t(`${e.name} removed`, `${e.name} : retiré`), { label: t('Undo', 'Annuler'), run: () => void this.save(w, w.exercises) });
  }
  protected async removeDay() {
    const date = this.date(), workout = this.workout(), cardio = this.cardio();
    const sure = await this.overlays.confirm(t('Delete this day?', 'Supprimer cette journée ?'), t(`Everything noted on ${this.fullDay(date)} goes, and no longer counts in your progress. This cannot be undone.`, `Tout ce qui est noté le ${this.fullDay(date).toLowerCase()} disparaît et ne compte plus dans votre progression. C'est définitif.`), t('Delete', 'Supprimer'));
    if (!sure || (workout && !(await this.save(workout, [])))) return;
    for (const c of cardio) void this.store.deleteCardio(c.id, machineName(c.machine));
  }
}
export function summary(w: Workout) {
  return `${t(`${w.setCount} sets`, `${w.setCount} séries`)}, ${tonnage(w.volumeKg)}${w.fromClaude ? t(', logged with Claude', ', noté avec Claude') : ''}`;
}
