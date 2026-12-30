import { Component, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Auth } from '../core/auth';
import { daysBetween, isoDate, mondayOf, plusDays, sameDay, t, today } from '../core/i18n';
import type { Board, Progression } from '../core/models';
import { focusLabel } from '../core/plan';
import { Store } from '../core/store';
import { ProgressionRow, Statement } from '../ui/exercise';
import { Overlays } from '../ui/overlays';
import { Empty, Icon, Loading, Page, Section, Tile } from '../ui/parts';
import { Invitation, SessionTile } from '../ui/plan';
import { View } from '../ui/view';

const broad = matchMedia('(min-width: 1100px)');
const wide = signal(broad.matches);
broad.addEventListener('change', () => wide.set(broad.matches));

@Component({
  selector: 'p-today',
  imports: [Empty, Icon, Invitation, Loading, Page, ProgressionRow, RouterLink, Section, SessionTile, Statement, Tile],
  templateUrl: './today.html',
  styles: `
    .week { display: flex; }
    .week > div { flex: 1; display: flex; flex-direction: column; align-items: center; gap: 6px; }
    .week i { display: grid; place-items: center; width: 30px; height: 30px; border-radius: 50%; background: var(--inset); }
    .week i.today { border: 2px solid var(--ink3); }
    .week i.trained { border: 0; background: var(--blue); }
    .week i.trained::after { content: ''; width: 9px; height: 9px; border-radius: 50%; background: var(--panel); }
  `,
})
export class TodayPage extends View {
  protected readonly store = inject(Store);
  private readonly user = inject(Auth).user;
  private readonly overlays = inject(Overlays);
  protected readonly wide = wide;
  protected readonly now = today();
  protected readonly board = this.store.board;
  protected readonly plan = this.store.plan;
  protected readonly refresh = () => this.store.refresh();
  protected readonly days = computed(() => this.user()?.reviewDays ?? 14);

  private readonly day = computed(() => {
    const plan = this.plan();
    return plan ? (this.store.dates().get(isoDate(plan.today)) ?? null) : null;
  });
  protected readonly session = computed(() => (this.day()?.focus ? this.day() : null));
  protected readonly next = computed(() => {
    const plan = this.plan(), next = plan?.nextSession, now = this.session();
    return next && (!now || now.status === 'done') ? { date: next.date, name: (next.own ? null : plan!.on(next.planDay)?.name) ?? focusLabel(next.focus) } : null;
  });

  // The weights of the plan are in its sessions.
  protected readonly due = computed(() => this.board()?.due.filter((p) => !p.planned) ?? []);
  protected readonly building = computed(() => [...(this.board()?.due.filter((p) => p.planned) ?? []), ...(this.board()?.building ?? [])]);
  protected readonly index = signal(0);
  protected readonly at = computed(() => Math.min(this.index(), this.due().length - 1));
  protected from = 0;

  protected readonly week = computed(() => {
    const stats = this.store.stats()!, monday = mondayOf(stats.today);
    return [0, 1, 2, 3, 4, 5, 6].map((i) => {
      const day = plusDays(monday, i);
      return { day, trained: stats.days.has(isoDate(day)), today: sameDay(day, stats.today) };
    });
  });

  protected readonly title = computed(() => {
    const board = this.board();
    return board ? (this.planHeadline() ?? this.headline(board)) : 'Palier';
  });

  private headline(board: Board) {
    const heavier = board.due.filter((p) => p.readyForMore).length;
    if (heavier === 1) return t('One exercise is ready for more weight', 'Un exercice est prêt pour plus lourd');
    if (heavier > 1) return t(`${heavier} exercises are ready for more weight`, `${heavier} exercices sont prêts pour plus lourd`);
    if (board.due.length) return t('Time to change something', 'Il est temps de changer quelque chose');
    if (!board.exercises.length && !this.store.mine()) return t('Today', "Aujourd'hui");
    if (!board.exercises.length) return t('Log your first workout', 'Notez votre première séance');
    if (!board.building.length) return this.store.mine() ? t('Ready when you are', 'Prêt quand vous le serez') : t('Today', "Aujourd'hui");
    const days = Math.min(...board.building.map((p) => daysBetween(board.today, p.dueOn)));
    return days === 1 ? t('Next step tomorrow', 'Prochain palier demain') : t(`Next step in ${days} days`, `Prochain palier dans ${days} jours`);
  }

  /** With a plan, today's session is what the day is about. */
  private planHeadline() {
    const plan = this.plan(), day = this.session(), mine = this.store.mine();
    if (!plan || plan.over) return null;
    if (plan.week === 0) return mine ? t('Your plan starts soon', 'Votre planning commence bientôt') : t('The plan starts soon', 'Le planning commence bientôt');
    if (!day) return t('Rest day', 'Jour de repos');
    if (!mine) return day.status === 'done' ? t('Session done', 'Séance terminée') : day.tasksDone > 0 ? t('Session under way', 'Séance en cours') : t("Today's session", 'Séance du jour');
    if (day.status === 'done') return t('Session done, well played', 'Séance terminée, bien joué');
    return day.tasksDone > 0 ? t('Your session is under way', 'Votre séance est en cours') : t('Your session today', 'Votre séance du jour');
  }

  protected swipe(by: number) {
    if (Math.abs(by) > 60) this.index.set(Math.min(this.due().length - 1, Math.max(0, this.at() + (by < 0 ? 1 : -1))));
  }

  protected async snooze(p: Progression) {
    const undo = { label: t('Undo', 'Annuler'), run: () => void this.overlays.attempt(() => this.store.snooze(p.exerciseId, 0)) };
    if (await this.overlays.attempt(() => this.store.snooze(p.exerciseId, 7))) this.overlays.toast(t(`${p.name} will come back in a week`, `${p.name} reviendra dans une semaine`), undo);
  }
}
