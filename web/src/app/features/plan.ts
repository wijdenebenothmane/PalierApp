import { Component, computed, effect, inject, signal, untracked } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { messageOf } from '../core/api';
import { durationLabel, isLeftOut, machineName } from '../core/cardio';
import { daysBetween, isoDate, mondayOf, plusDays, sameDay, t } from '../core/i18n';
import { PlanSession, PlannedExercise, SessionStatus, describeWeights, routineLabel } from '../core/plan';
import { Store } from '../core/store';
import { Thumb } from '../ui/exercise';
import { Overlays } from '../ui/overlays';
import { Dot, Empty, Facts, Icon, Loading, Menu, Page, Section, Segments, Tile, factsOf, statusLabel, thousands } from '../ui/parts';
import { Invitation } from '../ui/plan';
import { View } from '../ui/view';

/** The training plan: week by week with every exercise, or all of it at a glance. */
@Component({
  selector: 'p-plan',
  imports: [Dot, Empty, Facts, Icon, Invitation, Loading, Menu, Page, RouterLink, Section, Segments, Thumb, Tile],
  templateUrl: './plan.html',
  styles: `
    a.now { box-shadow: inset 0 0 0 2px var(--blue); }
    a.panel { display: flex; }
    .period { width: 100%; padding: 12px 16px; }
    .period.now { background: var(--heavier-wash); }
    .when { width: 112px; flex: none; }
  `,
})
export class PlanPage extends View {
  protected readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  private readonly router = inject(Router);
  protected readonly plan = this.store.plan;
  protected readonly refresh = () => this.store.refresh();
  protected readonly routineLabel = routineLabel;
  protected readonly statusLabel = statusLabel;
  protected readonly factsOf = factsOf;
  protected readonly machineName = machineName;
  protected readonly isLeftOut = isLeftOut;
  protected readonly durationLabel = durationLabel;
  protected readonly plusDays = plusDays;
  protected readonly mondayOf = mondayOf;
  protected readonly legend: SessionStatus[] = ['done', 'partial', 'missed', 'upcoming'];

  protected readonly whole = signal(false);
  protected readonly error = signal<string | null>(null);
  private readonly chosen = signal<Date | null>(null);
  /** Monday of the week on screen. */
  protected readonly monday = computed(() => this.clamp(this.chosen() ?? mondayOf(this.plan()!.today)));
  protected readonly week = computed(() => Math.floor(daysBetween(this.plan()!.firstMonday, this.monday()) / 7) + 1);
  protected readonly days = computed(() => {
    const dates = this.store.dates(), { today } = this.plan()!;
    return [0, 1, 2, 3, 4, 5, 6].map((i) => {
      const date = plusDays(this.monday(), i);
      return { date, day: dates.get(isoDate(date)), today: sameDay(date, today) };
    });
  });
  protected readonly shown = computed(() => this.days().flatMap((d) => d.day ?? []));
  protected readonly known = computed(() => this.store.datesKnown(this.monday(), plusDays(this.monday(), 6)));
  protected readonly energy = computed(() => {
    const kcal = this.shown().reduce((a, d) => a + d.kcal, 0), burned = this.shown().reduce((a, d) => a + d.kcalBurned, 0);
    return burned > 0 ? t(`This week: about ${burned} of ${kcal} kcal`, `Cette semaine : environ ${burned} kcal sur ${kcal}`) : t(`This week: about ${kcal} kcal`, `Cette semaine : environ ${kcal} kcal`);
  });

  protected readonly figures = computed(() => {
    const p = this.plan()!, left = p.sessions.filter((s) => s.status === 'upcoming' || s.status === 'today').length;
    return [[p.sessionsDone, t('sessions done', 'séances faites')], [left, t('to go', 'à faire')], [thousands(p.kcalBurned), t('kcal burned', 'kcal brûlées')]];
  });
  protected readonly periods = computed(() => {
    const p = this.plan()!, now = p.week === 0 ? -1 : Math.floor((p.week - 1) / p.stepWeeks), long = p.stepWeeks * 7, all: PlanSession[][] = Array.from({ length: Math.ceil(p.weeks / p.stepWeeks) }, () => []);
    for (const s of p.sessions) all[Math.floor(daysBetween(p.firstMonday, s.date) / long)]?.push(s);
    return all.map((sessions, i) => {
      const from = plusDays(p.firstMonday, i * long), to = plusDays(from, long - 1);
      return { sessions, from, to: to < p.endsOn ? to : p.endsOn, now: i === now };
    });
  });
  protected readonly exercises = computed(() => [...new Map(this.plan()!.days.flatMap((d) => d.exercises).reverse().map((e) => [e.exerciseId, e])).values()].reverse());

  protected readonly options = computed(() => [
    { label: t('Make a new plan', 'Refaire mon planning'), run: () => this.router.navigateByUrl('/plan/new') },
    { label: t('Delete the plan', 'Supprimer le planning'), run: () => this.remove() },
  ]);

  private loading = false;
  constructor() {
    super();
    // Whenever the week on screen is not here yet, and one at a time.
    effect(() => {
      if (this.plan() && !this.known() && !this.error()) untracked(() => void this.load());
    });
  }

  private async load() {
    if (this.loading) return;
    this.loading = true;
    try {
      // Somebody leafing through does not wait for each week.
      while (this.plan() && !this.known()) await this.store.loadDates(this.monday(), plusDays(this.monday(), 6));
    } catch (e) {
      this.error.set(messageOf(e));
    } finally {
      this.loading = false;
    }
  }

  protected clamp(monday: Date) {
    const { firstMonday, endsOn } = this.plan()!, last = mondayOf(endsOn);
    return monday < firstMonday ? firstMonday : monday > last ? last : monday;
  }
  protected show(monday: Date) {
    this.chosen.set(monday);
    this.whole.set(false);
    this.error.set(null);
  }
  protected weights(e: PlannedExercise) {
    return describeWeights(e.sets.map((s) => s.weightKg), e.sets[0]?.reps ?? 0);
  }

  private async remove() {
    const sure = await this.overlays.confirm(t('Delete the plan?', 'Supprimer le planning ?'), t('The workouts you have done stay in the journal.', 'Les séances déjà faites restent dans le journal.'), t('Delete', 'Supprimer'));
    if (sure) await this.overlays.attempt(() => this.store.deletePlan());
  }
}
