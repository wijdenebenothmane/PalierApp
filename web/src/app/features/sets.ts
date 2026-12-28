import { Component, computed, input, output } from '@angular/core';
import { SetEntry, editedSet } from '../core/models';
import { Icon, Stepper } from '../ui/parts';
import { View } from '../ui/view';

/** Edits sets one by one. Changing a weight also changes the sets after it that had the same one. */
@Component({
  selector: 'p-sets',
  imports: [Icon, Stepper],
  template: `
    @for (s of sets(); track $index) {
      <div class="set-line">
        <button class="nth small-strong" [class]="s.isAssumed ? 'heavier' : s.isWarmup ? 'ink3' : 'ink2'" (click)="put($index, { isWarmup: !s.isWarmup })" [title]="s.isWarmup ? t('Warm-up set. Tap to count it.', warmup) : t('Tap to mark as warm-up', 'Touchez pour marquer comme échauffement')">{{ names()[$index] }}</button>
        <p-stepper [value]="s.weightKg" [step]="step()" unit="kg" [label]="t('Weight, set ', 'Poids, série ') + ($index + 1)" (valueChange)="weight($index, $event)" />
        <p-stepper [value]="s.reps" [min]="1" [max]="200" unit="reps" [label]="t('Reps, set ', 'Reps, série ') + ($index + 1)" (valueChange)="put($index, { reps: round($event) })" />
        @if (sets().length > 1) {<button class="ink3" style="padding: 10px 4px" (click)="setsChange.emit(sets().toSpliced($index, 1))" [attr.aria-label]="t('Remove set ', 'Retirer la série ') + ($index + 1)"><p-icon name="remove_circle_outline" [size]="18" /></button>}
      </div>
    }
    <div class="row">
      <button class="btn text" [disabled]="sets().length >= 30" (click)="add()"><p-icon name="add" [size]="18" />{{ t('Add a set', 'Ajouter une série') }}</button>
      @if (assumed()) {<button class="btn text" (click)="confirm()">{{ t('These are right', "C'est bien ça") }}</button>}
    </div>
  `,
  host: { class: 'sets', style: 'display: block' },
})
export class SetsEditor extends View {
  readonly sets = input.required<readonly SetEntry[]>();
  readonly setsChange = output<readonly SetEntry[]>();
  readonly step = input.required<number>();
  protected readonly round = Math.round;
  protected readonly warmup = "Série d'échauffement. Touchez pour la compter.";
  protected readonly assumed = computed(() => this.sets().some((s) => s.isAssumed));
  protected readonly names = computed(() => {
    let n = 0;
    return this.sets().map((s) => (s.isWarmup ? this.t('W', 'É') : `${++n}`));
  });

  protected put(i: number, by: Partial<SetEntry>) {
    this.setsChange.emit(this.sets().with(i, editedSet(this.sets()[i], by)));
  }
  protected weight(i: number, weightKg: number) {
    const was = this.sets()[i];
    this.setsChange.emit(this.sets().map((s, k) => (k === i || (k > i && s.weightKg === was.weightKg && !!s.isWarmup === !!was.isWarmup) ? editedSet(s, { weightKg }) : s)));
  }
  protected add() {
    const { weightKg, reps } = this.sets().at(-1)!;
    this.setsChange.emit([...this.sets(), { weightKg, reps }]);
  }
  protected confirm() {
    this.setsChange.emit(this.sets().map((s) => editedSet(s, {})));
  }
}
