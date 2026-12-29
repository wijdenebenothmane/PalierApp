import { Component, computed, effect, inject, signal, untracked } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { messageOf } from '../core/api';
import { CardioEntry, cardioKcal, durationLabel, machineName } from '../core/cardio';
import { isoDate, monthName, plusDays, t, today, tonnage } from '../core/i18n';
import type { Workout } from '../core/models';
import { Store } from '../core/store';
import { swipes } from '../ui/cardio';
import { DaysHeatmap } from '../ui/charts';
import { Overlays } from '../ui/overlays';
import { Empty, Icon, Loading, Page, Section } from '../ui/parts';
import { SwipeRow } from '../ui/swipe';
import { View } from '../ui/view';

/** What was done on one date. */
interface Day { readonly date: Date; readonly workout: Workout | null; readonly cardio: readonly CardioEntry[] }

/** Past workouts and cardio, newest first, loaded three months at a time. */
@Component({
  selector: 'p-journal',
  imports: [DaysHeatmap, Empty, Icon, Loading, Page, RouterLink, Section, SwipeRow],
  template: `
    <p-page title="Journal" [subtitle]="subtitle()" [refresh]="reload">
      @if (store.stats()?.days?.size) {<div class="panel pad"><p-heatmap [days]="store.stats()!.days" [today]="store.stats()!.today" /></div>}
      @if (!days().length) {
        @if (loading() || error()) {<p-loading [error]="error()" (retry)="reload()" />}
        @else {<p-empty [title]="t('No workouts yet', 'Pas encore de séance')" [text]="t('Each day you train appears here.', &quot;Chaque jour d'entraînement apparaît ici.&quot;)"><a class="btn" routerLink="/log">{{ t('Log a workout', 'Noter une séance') }}</a></p-empty>}
      }
      @for (m of months(); track m.name) {
        <p-section [title]="m.name">
          <div class="panel rows">
            @for (d of m.days; track iso(d.date)) {
              <p-swipe [right]="swipes.edit()" [left]="swipes.delete()" [leaves]="false" (swipedRight)="edit(d)" (swipedLeft)="remove(d)"><a class="row top pad tap" [routerLink]="['/workout', iso(d.date)]">
                <span class="day-number"><b class="load">{{ d.date.getDate() }}</b><span class="tiny ink3">{{ weekdayLetter(d.date) }}</span></span>
                <span class="grow"><span class="strong" style="display: block">{{ d.workout?.name ?? t('Cardio', 'Cardio') }}</span><span class="small ink2 clip2 mt2">{{ names(d) }}</span><span class="tiny ink3" style="display: block; margin-top: 4px">{{ summary(d) }}</span></span>
                @if (unsure(d)) {<span class="heavier" [title]="t('Some numbers need confirming', 'Des chiffres sont à confirmer')"><p-icon name="help_outline" [size]="20" /></span>}
              </a></p-swipe>
            }
          </div>
        </p-section>
      }
      @if (workouts().length && workouts().length < (store.stats()?.totalWorkouts ?? 0)) {
        <button class="btn outline mt16" style="width: 100%" [disabled]="loading()" (click)="more()">{{ t('Show older workouts', 'Afficher les séances plus anciennes') }}</button>
      }
    </p-page>
  `,
})
export class JournalPage extends View {
  protected readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  private readonly router = inject(Router);
  protected readonly swipes = swipes;
  protected readonly workouts = signal<readonly Workout[]>([]);
  protected readonly loading = signal(false);
  protected readonly error = signal<string | null>(null);
  private readonly from = signal(today());

  protected readonly subtitle = computed(() => {
    const s = this.store.stats();
    return s && this.t(`${s.totalWorkouts} workouts, ${this.tonnage(s.totalVolumeKg)} lifted`, `${s.totalWorkouts} séances, ${this.tonnage(s.totalVolumeKg)} soulevés`);
  });
  protected readonly months = computed(() => {
    const all = new Map<string, Day[]>();
    for (const d of this.days()) all.set(monthName(d.date), [...(all.get(monthName(d.date)) ?? []), d]);
    return [...all].map(([name, days]) => ({ name, days }));
  });
  /** The cardio is all here: only that of the time on screen is shown, or all of it once every workout is. */
  protected readonly days = computed(() => {
    const all = new Map<string, Day>(this.workouts().map((w) => [isoDate(w.date), { date: w.date, workout: w, cardio: [] }])), whole = this.workouts().length >= (this.store.stats()?.totalWorkouts ?? 0);
    for (const e of this.store.cardio()) {
      const key = isoDate(e.date), day = all.get(key);
      if (day || whole || e.date >= this.from()) all.set(key, { date: e.date, workout: day?.workout ?? null, cardio: [...(day?.cardio ?? []), e] });
    }
    return [...all.values()].sort((a, b) => b.date.getTime() - a.date.getTime());
  });

  constructor() {
    super();
    // Anything new on the board means the journal is out of date.
    effect(() => {
      this.store.board();
      untracked(() => void this.reload());
    });
  }

  private again = false;
  protected readonly reload = async () => {
    this.again = this.loading();
    if (!this.again) await this.more(true);
  };

  protected async more(replace = false): Promise<void> {
    if (this.loading()) return;
    this.loading.set(true);
    const to = replace ? today() : plusDays(this.from(), -1), from = plusDays(to, -89);
    try {
      const chunk = await this.store.workouts(from, to);
      this.workouts.update((all) => (replace ? chunk : [...all, ...chunk]));
      this.from.set(from);
      this.error.set(null);
    } catch (e) {
      this.error.set(messageOf(e));
    } finally {
      this.loading.set(false);
    }
    if (this.again) await this.reload();
  }

  protected names({ workout, cardio }: Day) {
    return [...(workout?.exercises.map((e) => e.name) ?? []), ...new Set(cardio.map((c) => machineName(c.machine)))].join(', ');
  }
  protected unsure({ workout }: Day) {
    return workout?.exercises.some((e) => e.sets.some((s) => s.isAssumed)) ?? false;
  }
  protected summary({ workout, cardio }: Day) {
    const kcal = cardio.reduce((a, c) => a + cardioKcal(c.machine, c.effort, this.store.bodyWeight()), 0), time = durationLabel(cardio.reduce((a, c) => a + c.effort.minutes, 0));
    return [...(workout ? [summary(workout)] : []), ...(cardio.length ? [t(`${time} of cardio, ${kcal} kcal`, `${time} de cardio, ${kcal} kcal`)] : [])].join(' · ');
  }

  protected edit({ date }: Day) {
    void this.router.navigate(['/workout', isoDate(date)], { queryParams: { change: 1 } });
  }
  protected async remove({ date, workout, cardio }: Day) {
    const sure = await this.overlays.confirm(t('Delete this day?', 'Supprimer cette journée ?'), t(`Everything noted on ${this.fullDay(date)} goes, and no longer counts in your progress. This cannot be undone.`, `Tout ce qui est noté le ${this.fullDay(date).toLowerCase()} disparaît et ne compte plus dans votre progression. C'est définitif.`), t('Delete', 'Supprimer'));
    if (!sure) return;
    if (workout && !(await this.overlays.attempt(() => this.store.saveWorkout(date, { exercises: [] })))) return;
    if (workout) this.workouts.update((all) => all.filter((w) => w !== workout));
    for (const c of cardio) void this.store.deleteCardio(c.id, machineName(c.machine));
  }
}
export function summary(w: Workout) {
  return `${t(`${w.setCount} sets`, `${w.setCount} séries`)}, ${tonnage(w.volumeKg)}${w.fromClaude ? t(', logged with Claude', ', noté avec Claude') : ''}`;
}
