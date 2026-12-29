import { Component, computed, inject, input, linkedSignal, numberAttribute, signal } from '@angular/core';
import { PlanCardio, cardioKcal, describeEffort, interleave, machineName } from '../core/cardio';
import { t } from '../core/i18n';
import { PlanExercise, setKcal, weekdayName } from '../core/plan';
import { Store } from '../core/store';
import { CardioLog, MachinePicture, swipes } from '../ui/cardio';
import { Thumb } from '../ui/exercise';
import { Nav } from '../ui/nav';
import { Overlays } from '../ui/overlays';
import { Empty, Icon, Loading, Menu, Page } from '../ui/parts';
import { editPlanExercise } from '../ui/plan';
import { Grip, Sortable, SwipeRow, moved } from '../ui/swipe';
import { View } from '../ui/view';
import { pickExercise } from './picker';

/** An exercise or a cardio, in its place. */
interface Item { readonly exercise: PlanExercise | null; readonly cardio: PlanCardio | null }

/** The exercises and the cardio of one weekday, from its next session on. */
@Component({
  selector: 'p-plan-day',
  imports: [Empty, Grip, Icon, Loading, MachinePicture, Menu, Page, Sortable, SwipeRow, Thumb],
  template: `
    @if (day(); as d) {
      <p-page [back]="true" [title]="d.name" [subtitle]="t('Every ' + weekdayName(weekday()), 'Tous les ' + weekdayName(weekday()).toLowerCase() + 's')">
        <p class="small ink2 mb16">{{ t('Changes apply from the next session on. What you have done stays as it was.', 'Les changements valent dès la prochaine séance. Ce qui est fait ne change pas.') }} {{ t('Swipe a row left to remove it, right to edit it, and hold its dots to move it.', 'Glissez une ligne à gauche pour la retirer, à droite pour la modifier, et tenez ses points pour la déplacer.') }}</p>
        <div class="sortable" pSort (sorted)="sort($event)">
          @for (i of list(); track i.exercise?.exerciseId ?? i.cardio!.key) {
            <p-swipe class="panel mb10" [right]="swipes.edit()" [left]="swipes.remove()" (swipedRight)="spec($index)" (swipedLeft)="remove($index)">
              <div class="row g12" style="padding: 12px 0 12px 14px">
                @if (i.exercise; as e) {
                  <p-thumb [exerciseId]="e.exerciseId" [name]="e.name" [equipment]="e.equipment" [size]="56" />
                  <button class="grow" (click)="spec($index)"><span class="strong" style="display: block">{{ e.name }}</span><span class="small ink2" style="display: block">{{ describeWeights(e.weights, e.reps, true) }}</span><span class="tiny ink3">{{ e.stepLabel }}{{ e.stepLabel ? ' · ' : '' }}{{ kcal(i) }} kcal</span></button>
                } @else if (i.cardio; as c) {
                  <p-machine [slug]="c.machine" [size]="56" />
                  <button class="grow" (click)="spec($index)"><span class="strong" style="display: block">{{ name(i) }}</span><span class="small ink2" style="display: block">{{ describeEffort(c.machine, c.effort) }}</span><span class="tiny ink3">{{ kcal(i) }} kcal</span></button>
                }
                <span class="row"><p-menu [label]="t('Change ' + name(i), 'Modifier ' + name(i))" [items]="menus()[$index]" /><button pGrip [attr.aria-label]="t('Move ' + name(i) + ': arrow keys', 'Déplacer ' + name(i) + ' : flèches du clavier')"></button></span>
              </div>
            </p-swipe>
          }
        </div>
        @if (list().length) {<p class="small-strong ink2 mb12">{{ t('About ' + total() + ' kcal for the session', 'Environ ' + total() + ' kcal pour la séance') }}</p>}
        <div class="wrap">
          <button class="btn outline grow" [disabled]="exercises() >= 20" (click)="add()"><p-icon name="add" [size]="18" />{{ t('Add an exercise', 'Ajouter un exercice') }}</button>
          <button class="btn outline grow" [disabled]="list().length - exercises() >= 10" (click)="addCardio()"><p-icon name="directions_run" [size]="18" />{{ t('Add cardio', 'Ajouter du cardio') }}</button>
        </div>
      </p-page>
      <div class="bottom"><div><button class="btn grow" [disabled]="saving() || !list().length" (click)="save()">{{ saving() ? t('One moment...', 'Un instant...') : t('Save', 'Enregistrer') }}</button></div></div>
    } @else {
      <p-page [back]="true" [title]="weekdayName(weekday())">
        @if (store.board()) {<p-empty [title]="t('No session on this day', 'Pas de séance ce jour-là')" [text]="t('Make a new plan to change your days.', 'Refaites votre planning pour changer de jours.')" />}
        @else {<p-loading [error]="store.error()" (retry)="store.refresh()" />}
      </p-page>
    }
  `,
})
export class PlanDayPage extends View {
  readonly weekday = input.required({ transform: numberAttribute });
  protected readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  private readonly nav = inject(Nav);
  private readonly log = inject(CardioLog);
  protected readonly swipes = swipes;
  protected readonly describeEffort = describeEffort;
  protected readonly weekdayName = weekdayName;
  protected readonly saving = signal(false);
  protected readonly day = computed(() => this.store.plan()?.on(this.weekday()) ?? null);

  /** What was changed stays when the plan is loaded again. */
  protected readonly list = linkedSignal<readonly Item[] | null, readonly Item[]>({
    source: () => {
      const day = this.day();
      return day && interleave(day.exercises, day.cardio);
    },
    computation: (now, before) => (before?.source ? before.value : (now ?? [])),
  });
  protected readonly exercises = computed(() => this.list().filter((i) => i.exercise).length);
  protected readonly total = computed(() => this.list().reduce((a, i) => a + this.kcal(i), 0));

  protected name({ exercise, cardio }: Item) {
    return exercise?.name ?? machineName(cardio!.machine);
  }
  protected kcal({ exercise: e, cardio: c }: Item) {
    const plan = this.store.plan();
    if (c) return cardioKcal(c.machine, c.effort, plan?.bodyWeightKg ?? this.store.bodyWeight());
    return Math.round(setKcal(this.store.exercises()?.find((x) => x.id === e!.exerciseId)?.met, e!.reps, plan) * e!.weights.length);
  }

  protected readonly menus = computed(() => {
    const last = this.list().length - 1;
    return this.list().map(({ exercise }, i) => [
      { label: exercise ? t('Weights, sets and reps', 'Poids, séries et reps') : t('Time and settings', 'Durée et réglages'), run: () => this.spec(i) },
      { label: t('Swap for another', 'Remplacer par un autre'), run: () => (exercise ? this.swap(exercise, i) : this.swapCardio(i)) },
      ...(i > 0 ? [{ label: t('Move up', 'Monter'), run: () => this.sort({ from: i, to: i - 1 }) }] : []),
      ...(i < last ? [{ label: t('Move down', 'Descendre'), run: () => this.sort({ from: i, to: i + 1 }) }] : []),
      { label: t('Remove', 'Retirer'), run: () => this.remove(i) },
    ]);
  });

  protected sort(by: { from: number; to: number }) {
    this.list.update((l) => moved(l, by));
  }
  protected remove(i: number) {
    const was = this.list(), name = this.name(was[i]);
    this.list.set(was.toSpliced(i, 1));
    this.overlays.toast(t(`${name} removed`, `${name} : retiré`), { label: t('Undo', 'Annuler'), run: () => this.list.update((l) => l.toSpliced(i, 0, was[i])) });
  }
  protected async spec(i: number) {
    const { exercise, cardio } = this.list()[i];
    if (cardio) {
      const asked = await this.log.ask(cardio.machine, cardio.effort);
      if (asked) this.put(i, { exercise: null, cardio: { ...cardio, ...asked } });
    } else {
      const e = await editPlanExercise(this.overlays, exercise!);
      if (e) this.put(i, { exercise: e, cardio: null });
    }
  }
  private put(i: number, item: Item) {
    this.list.update((l) => l.with(i, item));
  }
  private async swapCardio(i: number) {
    const asked = await this.log.ask();
    if (asked) this.put(i, { exercise: null, cardio: { key: crypto.randomUUID(), at: i, ...asked } });
  }
  protected async addCardio() {
    const asked = await this.log.ask();
    if (asked) this.list.update((l) => [...l, { exercise: null, cardio: { key: crypto.randomUUID(), at: l.length, ...asked } }]);
  }
  private async swap(e: PlanExercise, i: number) {
    const other = await this.pick(e);
    if (other) this.put(i, { exercise: other, cardio: null });
  }
  protected async add() {
    const e = await this.pick();
    if (e) this.list.update((l) => [...l, { exercise: e, cardio: null }]);
  }

  private async pick(instead?: PlanExercise) {
    const { store, overlays } = this, plan = store.plan()!, muscles = instead ? [instead.muscle] : this.day()!.muscles;
    const title = instead ? t(`Instead of ${instead.name}`, `À la place de ${instead.name}`) : t('Add an exercise', 'Ajouter un exercice');
    const e = await pickExercise(overlays, title, (store.exercises() ?? []).filter((e) => muscles.includes(e.muscle)).map((e) => e.id));
    if (!e) return null;
    if (this.list().some((x) => x.exercise?.exerciseId === e.id)) {
      overlays.toast(t(`${e.name} is already on this day`, `${e.name} est déjà dans cette journée`));
      return null;
    }
    // Weights from the other days of the plan, or from the last workout; otherwise the user sets them now.
    const known = plan.days.flatMap((d) => d.exercises).find((x) => x.exerciseId === e.id);
    if (known) return known;
    const last = store.progressionOf(e.id)?.currentWeightKg ?? 0;
    return editPlanExercise(overlays, new PlanExercise(e.id, e.name, e.muscle, e.equipment, Array(plan.sets).fill(last), plan.reps, e.slug?.startsWith('assisted-') ? -e.stepKg : e.stepKg));
  }

  protected async save() {
    this.saving.set(true);
    const list = this.list(), exercises = list.flatMap((i) => i.exercise ?? []), cardio = list.flatMap((i, at) => (i.cardio ? { ...i.cardio, at } : []));
    if (await this.overlays.attempt(() => this.store.savePlanDay(this.weekday(), exercises, cardio))) this.nav.back('/plan');
    this.saving.set(false);
  }
}
