import { Component, computed, effect, inject, input, signal, untracked } from '@angular/core';
import { Router } from '@angular/router';
import { t } from '../core/i18n';
import { EQUIPMENT, Equipment, Exercise, MUSCLES, Muscle } from '../core/models';
import { LEVELS, PlanAnswers, PlanDraft, PlanExercise, PlanWeekday, ROUTINES, Routine, favourites, focusLabel, levelLabel, musclesLabel, routineHint, routineLabel, weekdayName } from '../core/plan';
import { Store } from '../core/store';
import { moves } from '../moves/moves';
import { ClimbChart } from '../ui/charts';
import { CastPicker, MovePicture, Thumb } from '../ui/exercise';
import { Glyph } from '../ui/load';
import { Nav } from '../ui/nav';
import { Overlay, Overlays } from '../ui/overlays';
import { Fact, Facts, Icon, Loading, Page, Remark, Stairs, Stepper, Tile, minutesLabel, thousands } from '../ui/parts';
import { editPlanExercise } from '../ui/plan';
import { View } from '../ui/view';

type Changes = Partial<Omit<PlanAnswers, 'choose'>> & { choose?: Routine };
const STEPS = ['routine', 'days', 'effort', 'gym', 'you', 'pace', 'weights', 'ready'] as const;

@Component({
  template: `
    <h2 class="heading mb16">{{ t('Muscles on ' + day(), 'Muscles du ' + day().toLowerCase()) }}</h2>
    <div class="wrap">@for (m of muscles; track m) {<button class="chip answer" [class.on]="picked().includes(m)" [attr.aria-pressed]="picked().includes(m)" (click)="toggle(m)">{{ muscleLabel(m) }}</button>}</div>
    <button class="btn mt20" style="width: 100%" [disabled]="!picked().length" (click)="close(picked())">{{ t('Apply', 'Appliquer') }}</button>
  `,
})
class MusclesSheet extends Overlay<readonly Muscle[]> {
  readonly day = input.required<string>();
  readonly now = input.required<readonly Muscle[]>();
  protected readonly muscles = MUSCLES.filter((m) => m !== 'cardio');
  private readonly changed = signal<readonly Muscle[] | null>(null);
  protected readonly picked = computed(() => this.changed() ?? this.now());
  protected toggle(m: Muscle) {
    this.changed.set(this.picked().includes(m) ? this.picked().filter((x) => x !== m) : [...this.picked(), m]);
  }
}

@Component({
  template: `
    <h2 class="heading mb16">{{ t('Add a machine or an exercise', 'Ajouter une machine ou un exercice') }}</h2>
    <form (submit)="$event.preventDefault(); name.value.trim() && close({ name: name.value.trim(), equipment: equipment() })">
      <label class="field mb16"><input #name autofocus maxlength="80" placeholder=" " /><span>{{ t('Name', 'Nom') }}</span></label>
      <div class="wrap">@for (e of all; track e) {<button type="button" class="chip answer" [class.on]="equipment() === e" [attr.aria-pressed]="equipment() === e" (click)="equipment.set(e)">{{ equipmentLabel(e) }}</button>}</div>
      <div class="actions"><button type="button" class="btn text" (click)="close(null)">{{ t('Cancel', 'Annuler') }}</button><button class="btn">{{ t('Add', 'Ajouter') }}</button></div>
    </form>
  `,
})
class MachineDialog extends Overlay<{ name: string; equipment: Equipment }> {
  protected readonly all = EQUIPMENT;
  protected readonly equipment = signal<Equipment>('machine');
}

/** The questions that lead to a training plan. Right after signing up, or later to make another one. */
@Component({
  selector: 'p-onboarding',
  imports: [CastPicker, ClimbChart, Facts, Glyph, Icon, Loading, MovePicture, Page, Remark, Stairs, Stepper, Thumb, Tile],
  templateUrl: './onboarding.html',
  styles: `
    .road { position: sticky; top: 0; z-index: 4; display: flex; align-items: flex-end; gap: 8px; width: 100%; max-width: 760px; margin: 0 auto; padding: calc(env(safe-area-inset-top) + 14px) 8px 4px 20px; background: var(--floor); }
    .content { width: 100%; max-width: 760px; margin: 0 auto; padding: 16px 20px 32px; }
  `,
})
export class OnboardingPage extends View {
  /** In the address when the account was created a moment ago. */
  readonly welcome = input<string>();
  protected readonly store = inject(Store);
  protected readonly nav = inject(Nav);
  private readonly overlays = inject(Overlays);
  private readonly router = inject(Router);

  protected readonly steps = STEPS;
  protected readonly routines = ROUTINES;
  protected readonly levels = LEVELS;
  protected readonly moves = moves;
  protected readonly routineLabel = routineLabel;
  protected readonly routineHint = routineHint;
  protected readonly focusLabel = focusLabel;
  protected readonly musclesLabel = musclesLabel;
  protected readonly levelLabel = levelLabel;
  protected readonly weekdayName = weekdayName;
  protected readonly thousands = thousands;
  protected readonly round = Math.round;
  protected readonly abs = Math.abs;

  protected readonly at = signal(0);
  protected readonly step = computed(() => STEPS[this.at()]);
  protected readonly busy = signal(false);
  protected readonly answers = signal<PlanAnswers | null>(null);
  protected readonly draft = signal<PlanDraft | null>(null);
  protected readonly exercises = signal<ReadonlyMap<number, readonly PlanExercise[]>>(new Map());

  /** Weights set by hand, kept when an earlier answer changes. */
  private readonly byHand = new Map<string, PlanExercise>();

  constructor() {
    super();
    effect(() => {
      const { store } = this, all = store.exercises();
      if (!store.board() || !all || untracked(this.answers)) return;
      const plan = store.plan(), a = plan ? PlanAnswers.from(plan) : new PlanAnswers();
      if (!plan) a.exerciseIds = new Set(all.filter((e) => e.custom || e.timesDone > 0 || favourites.includes(e.slug!)).map((e) => e.id));
      this.answers.set(a);
    });
  }

  /** The answers with some changed. A copy: what is on screen follows. */
  protected put({ choose, ...changes }: Changes) {
    this.answers.update((now) => {
      const a: PlanAnswers = Object.assign(new PlanAnswers(), now, changes);
      if (choose) a.choose(choose);
      return a;
    });
  }

  protected readonly heading = computed(() => ({
    routine: [t('What does your week look like?', 'À quoi ressemble votre semaine ?'), t('Choose how you share out your muscles.', 'Choisissez comment vous répartissez vos muscles.')],
    days: [t('Which days do you train?', 'Quels jours vous entraînez-vous ?'), t('The sessions follow one another in order. Tap a session to change its muscles.', "Les séances s'enchaînent dans l'ordre. Touchez une séance pour changer ses muscles.")],
    effort: [t('Sets, reps and rest', 'Séries, reps et repos'), t('The same for every exercise to begin with. You can change each one later.', 'Les mêmes pour tous les exercices au départ. Chacun se modifie ensuite.')],
    gym: [t('What does your gym have?', 'Que trouve-t-on dans votre salle ?'), t('Tick the machines and exercises you have and like. Palier shares them out over your sessions, about six in each.', 'Cochez les machines et exercices disponibles qui vous plaisent. Palier les répartit sur vos séances, environ six par séance.')],
    you: [t('About you', 'Parlons de vous'), t('To estimate your calories and suggest weights to start with.', 'Pour estimer vos calories et proposer des poids de départ.')],
    pace: [t('How fast do you go up?', 'À quel rythme montez-vous ?'), t('At the end of each period, every set gets heavier.', 'À la fin de chaque période, chaque série devient plus lourde.')],
    weights: [t('Your starting weights', 'Vos poids de départ'), t('Set what you lift today. If in doubt, start light.', "Réglez ce que vous soulevez aujourd'hui. Dans le doute, partez léger.")],
    ready: [t('Your plan is ready', 'Votre planning est prêt'), t('Everything can still be changed once it has started.', 'Tout reste modifiable une fois lancé.')],
  })[this.step()]);

  /** Why one cannot go on yet, or null. */
  protected readonly missing = computed(() => {
    const a = this.answers()!;
    switch (this.step()) {
      case 'routine':
        return a.routine ? null : t('Choose one', 'Choisissez-en une');
      case 'days':
        if (!a.weekdays.size) return t('Choose at least one day', 'Choisissez au moins un jour');
        return a.days.some((d) => !d.muscles.length) ? t('Choose the muscles of each day', 'Choisissez les muscles de chaque jour') : null;
      case 'gym': {
        const covered = new Set((this.store.exercises() ?? []).filter((e) => a.exerciseIds.has(e.id)).map((e) => e.muscle)), empty = a.days.find((d) => !d.muscles.some((m) => covered.has(m)));
        return empty ? t(`Nothing chosen for ${weekdayName(empty.weekday)}`, `Rien de choisi pour ${weekdayName(empty.weekday).toLowerCase()}`) : null;
      }
      default:
        return null;
    }
  });

  protected go(by: number) {
    this.at.update((i) => i + by);
    scrollTo(0, 0);
  }

  protected async next() {
    if (this.step() === 'ready') return this.create();
    if (this.step() === 'pace' && !(await this.propose())) return;
    this.go(1);
  }

  private async propose() {
    this.busy.set(true);
    const worked = await this.overlays.attempt(async () => {
      const draft = await this.store.draftPlan(this.answers()!.toJson(this.store.exercises() ?? []));
      const mine = (e: PlanExercise) => {
        const own = this.byHand.get(e.exerciseId);
        return own && own.weights.length === e.weights.length && own.reps === e.reps ? own : e;
      };
      this.draft.set(draft);
      this.exercises.set(new Map(draft.days.map((d) => [d.weekday, d.exercises.map(mine)])));
    });
    this.busy.set(false);
    return worked;
  }

  private async create() {
    this.busy.set(true);
    if (await this.overlays.attempt(() => this.store.createPlan(this.answers()!.toJson(this.store.exercises() ?? [], this.exercises())))) await this.router.navigateByUrl('/plan', { replaceUrl: true });
    this.busy.set(false);
  }

  // ── The week ─────────────────────────────────────────────────────────────

  private toggled<T>(all: ReadonlySet<T>, one: T) {
    const next = new Set(all);
    if (!next.delete(one)) next.add(one);
    return next;
  }
  protected toggleDay(d: number) {
    this.put({ weekdays: this.toggled(this.answers()!.weekdays, d) });
  }
  protected async muscles(day: number, now: readonly Muscle[]) {
    const muscles = await this.overlays.sheet(MusclesSheet, { day: weekdayName(day), now });
    if (muscles) this.put({ ownDays: new Map(this.answers()!.ownDays).set(day, { focus: 'custom', muscles }) });
  }

  /** The sets as plates of growing or equal height. */
  protected bars(sets: number, ramp: boolean) {
    return Array.from({ length: sets }, (_, i) => (ramp ? 44 * (0.45 + (0.55 * (i + 1)) / sets) : 40));
  }

  // ── The gym ──────────────────────────────────────────────────────────────

  protected readonly gym = computed(() => {
    const a = this.answers()!, all = this.store.exercises() ?? [];
    const rank = (e: Exercise) => (e.custom ? -1 : favourites.includes(e.slug!) ? favourites.indexOf(e.slug!) : 1000);
    return a.muscles.map((muscle) => {
      const list = all.filter((e) => e.muscle === muscle).sort((a, b) => rank(a) - rank(b) || a.name.localeCompare(b.name));
      return { muscle, list, chosen: list.filter((e) => a.exerciseIds.has(e.id)).length };
    });
  });
  protected toggleExercise(id: string) {
    this.put({ exerciseIds: this.toggled(this.answers()!.exerciseIds, id) });
  }
  protected async addMachine(muscle: Muscle) {
    const machine = await this.overlays.dialog(MachineDialog);
    if (machine) await this.overlays.attempt(async () => {
      const added = await this.store.addExercise(machine.name, muscle, machine.equipment);
      this.put({ exerciseIds: new Set(this.answers()!.exerciseIds).add(added.id) });
    });
  }

  // ── The pace ─────────────────────────────────────────────────────────────

  protected readonly climb = computed(() => Math.ceil(this.answers()!.weeks / this.answers()!.stepWeeks));
  protected among(usual: number[], now: number) {
    return [...new Set([...usual, now])].sort((a, b) => a - b);
  }
  protected length(weeks: number) {
    return { 12: t('3 months', '3 mois'), 26: t('6 months', '6 mois'), 52: t('1 year', '1 an') }[weeks] ?? t(`${weeks} weeks`, `${weeks} semaines`);
  }

  // ── The weights, and off we go ───────────────────────────────────────────

  /** One exercise has the same weights on all its days: it is shown on the first. */
  protected readonly weighed = computed(() => {
    const seen = new Set<string>();
    return this.draft()!.days.map((day) => ({ day, list: (this.exercises().get(day.weekday) ?? []).filter((e) => !seen.has(e.exerciseId) && seen.add(e.exerciseId)) }));
  });
  protected own(e: PlanExercise) {
    this.byHand.set(e.exerciseId, e);
    this.exercises.update((all) => new Map([...all].map(([day, list]) => [day, list.map((x) => (x.exerciseId === e.exerciseId ? e : x))])));
  }
  protected async spec(e: PlanExercise) {
    const edited = await editPlanExercise(this.overlays, e);
    if (edited) this.own(edited);
  }
  protected facts(d: PlanWeekday): Fact[] {
    return [['schedule', t(`about ${minutesLabel(d.minutes)}`, `environ ${minutesLabel(d.minutes)}`)], ['local_fire_department', `${d.kcal} kcal`]];
  }
}
