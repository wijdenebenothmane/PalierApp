import { Component, computed, inject, input, linkedSignal, numberAttribute, signal } from '@angular/core';
import { t } from '../core/i18n';
import { PlanExercise, weekdayName } from '../core/plan';
import { Store } from '../core/store';
import { Thumb } from '../ui/exercise';
import { Nav } from '../ui/nav';
import { Overlays } from '../ui/overlays';
import { Empty, Icon, Loading, Menu, Page } from '../ui/parts';
import { editPlanExercise } from '../ui/plan';
import { View } from '../ui/view';
import { pickExercise } from './picker';

/** The exercises of one weekday, from its next session on. */
@Component({
  selector: 'p-plan-day',
  imports: [Empty, Icon, Loading, Menu, Page, Thumb],
  template: `
    @if (day(); as d) {
      <p-page [back]="true" [title]="d.name" [subtitle]="t('Every ' + weekdayName(weekday()), 'Tous les ' + weekdayName(weekday()).toLowerCase() + 's')">
        <p class="small ink2 mb16">{{ t('Changes apply from the next session on. What you have done stays as it was.', 'Les changements valent dès la prochaine séance. Ce qui est fait ne change pas.') }}</p>
        @for (e of list(); track e.exerciseId) {
          <div class="panel row g12 mb10" style="display: flex; padding: 12px 4px 12px 14px">
            <p-thumb [exerciseId]="e.exerciseId" [name]="e.name" [equipment]="e.equipment" [size]="56" />
            <button class="grow" (click)="spec($index)"><span class="strong" style="display: block">{{ e.name }}</span><span class="small ink2" style="display: block">{{ describeWeights(e.weights, e.reps, true) }}</span><span class="tiny ink3">{{ e.stepLabel }}</span></button>
            <p-menu [label]="t('Change ' + e.name, 'Modifier ' + e.name)" [items]="menus()[$index]" />
          </div>
        }
        <button class="btn outline" style="width: 100%" [disabled]="list().length >= 20" (click)="add()"><p-icon name="add" [size]="18" />{{ t('Add an exercise', 'Ajouter un exercice') }}</button>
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
  protected readonly weekdayName = weekdayName;
  protected readonly saving = signal(false);
  protected readonly day = computed(() => this.store.plan()?.on(this.weekday()) ?? null);

  /** What was changed stays when the plan is loaded again. */
  protected readonly list = linkedSignal<readonly PlanExercise[] | null, readonly PlanExercise[]>({ source: () => this.day()?.exercises ?? null, computation: (now, before) => (before?.source ? before.value : (now ?? [])) });

  protected readonly menus = computed(() => {
    const last = this.list().length - 1;
    return this.list().map((e, i) => [
      { label: t('Weights, sets and reps', 'Poids, séries et reps'), run: () => this.spec(i) },
      { label: t('Swap for another', 'Remplacer par un autre'), run: () => this.swap(e, i) },
      ...(i > 0 ? [{ label: t('Move up', 'Monter'), run: () => this.move(i, i - 1) }] : []),
      ...(i < last ? [{ label: t('Move down', 'Descendre'), run: () => this.move(i, i + 1) }] : []),
      { label: t('Remove', 'Retirer'), run: () => this.list.update((l) => l.toSpliced(i, 1)) },
    ]);
  });

  private move(from: number, to: number) {
    this.list.update((l) => l.toSpliced(from, 1).toSpliced(to, 0, l[from]));
  }
  protected async spec(i: number) {
    const e = await editPlanExercise(this.overlays, this.list()[i]);
    if (e) this.list.update((l) => l.with(i, e));
  }
  private async swap(e: PlanExercise, i: number) {
    const other = await this.pick(e);
    if (other) this.list.update((l) => l.with(i, other));
  }
  protected async add() {
    const e = await this.pick();
    if (e) this.list.update((l) => [...l, e]);
  }

  private async pick(instead?: PlanExercise) {
    const { store, overlays } = this, plan = store.plan()!, muscles = instead ? [instead.muscle] : this.day()!.muscles;
    const title = instead ? t(`Instead of ${instead.name}`, `À la place de ${instead.name}`) : t('Add an exercise', 'Ajouter un exercice');
    const e = await pickExercise(overlays, title, (store.exercises() ?? []).filter((e) => muscles.includes(e.muscle)).map((e) => e.id));
    if (!e) return null;
    if (this.list().some((x) => x.exerciseId === e.id)) {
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
    if (await this.overlays.attempt(() => this.store.savePlanDay(this.weekday(), this.list()))) this.nav.back('/plan');
    this.saving.set(false);
  }
}
