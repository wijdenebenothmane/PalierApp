import { Component, computed, effect, inject, signal, untracked } from '@angular/core';
import { RouterLink } from '@angular/router';
import { messageOf } from '../core/api';
import { monthName, plusDays, t, today, tonnage } from '../core/i18n';
import type { Workout } from '../core/models';
import { Store } from '../core/store';
import { DaysHeatmap } from '../ui/charts';
import { Empty, Icon, Loading, Page, Section } from '../ui/parts';
import { View } from '../ui/view';

/** Past workouts, newest first, loaded three months at a time. */
@Component({
  selector: 'p-journal',
  imports: [DaysHeatmap, Empty, Icon, Loading, Page, RouterLink, Section],
  template: `
    <p-page title="Journal" [subtitle]="subtitle()" [refresh]="reload">
      @if (store.stats()?.days?.size) {<div class="panel pad"><p-heatmap [days]="store.stats()!.days" [today]="store.stats()!.today" /></div>}
      @if (!workouts().length) {
        @if (loading() || error()) {<p-loading [error]="error()" (retry)="reload()" />}
        @else {<p-empty [title]="t('No workouts yet', 'Pas encore de séance')" [text]="t('Each day you train appears here.', &quot;Chaque jour d'entraînement apparaît ici.&quot;)"><a class="btn" routerLink="/log">{{ t('Log a workout', 'Noter une séance') }}</a></p-empty>}
      }
      @for (m of months(); track m.name) {
        <p-section [title]="m.name">
          <div class="panel rows">
            @for (w of m.workouts; track iso(w.date)) {
              <a class="row top pad tap" [routerLink]="['/workout', iso(w.date)]">
                <span class="day-number"><b class="load">{{ w.date.getDate() }}</b><span class="tiny ink3">{{ weekdayLetter(w.date) }}</span></span>
                <span class="grow"><span class="strong" style="display: block">{{ w.name }}</span><span class="small ink2 clip2 mt2">{{ names(w) }}</span><span class="tiny ink3" style="display: block; margin-top: 4px">{{ summary(w) }}</span></span>
                @if (unsure(w)) {<span class="heavier" [title]="t('Some numbers need confirming', 'Des chiffres sont à confirmer')"><p-icon name="help_outline" [size]="20" /></span>}
              </a>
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
  protected readonly workouts = signal<readonly Workout[]>([]);
  protected readonly loading = signal(false);
  protected readonly error = signal<string | null>(null);
  private from = today();

  protected readonly subtitle = computed(() => {
    const s = this.store.stats();
    return s && this.t(`${s.totalWorkouts} workouts, ${this.tonnage(s.totalVolumeKg)} lifted`, `${s.totalWorkouts} séances, ${this.tonnage(s.totalVolumeKg)} soulevés`);
  });
  protected readonly months = computed(() => {
    const all = new Map<string, Workout[]>();
    for (const w of this.workouts()) all.set(monthName(w.date), [...(all.get(monthName(w.date)) ?? []), w]);
    return [...all].map(([name, workouts]) => ({ name, workouts }));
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
    const to = replace ? today() : plusDays(this.from, -1), from = plusDays(to, -89);
    try {
      const chunk = await this.store.workouts(from, to);
      this.workouts.update((all) => (replace ? chunk : [...all, ...chunk]));
      this.from = from;
      this.error.set(null);
    } catch (e) {
      this.error.set(messageOf(e));
    } finally {
      this.loading.set(false);
    }
    if (this.again) await this.reload();
  }

  protected names(w: Workout) {
    return w.exercises.map((e) => e.name).join(', ');
  }
  protected unsure(w: Workout) {
    return w.exercises.some((e) => e.sets.some((s) => s.isAssumed));
  }
  protected summary(w: Workout) {
    return summary(w);
  }
}
export function summary(w: Workout) {
  return `${t(`${w.setCount} sets`, `${w.setCount} séries`)}, ${tonnage(w.volumeKg)}${w.fromClaude ? t(', logged with Claude', ', noté avec Claude') : ''}`;
}
