import { Component, computed, inject, input, signal } from '@angular/core';
import { Exercise, Muscle, muscleLabel } from '../core/models';
import { Store } from '../core/store';
import { ChooseRow } from '../ui/exercise';
import { Overlay, Overlays } from '../ui/overlays';
import { Icon } from '../ui/parts';

const fold = (s: string) => s.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '');

/** Whether `text` contains every word typed. */
export function matches(text: string, query: string) {
  const folded = fold(text);
  return fold(query).split(/\s+/).filter(Boolean).every((w) => folded.includes(w));
}

/** Exercises whose name, personal words or muscle contain every word typed. */
export function filterExercises(all: readonly Exercise[], query: string, muscle: Muscle | null = null) {
  return all.filter((e) => (!muscle || e.muscle === muscle) && matches(`${e.name} ${e.aliases.join(' ')} ${muscleLabel(e.muscle)}`, query));
}

@Component({
  imports: [ChooseRow, Icon],
  template: `
    <div class="top-of-list">
      <h2 class="heading mb12">{{ title() }}</h2>
      <div class="field"><p-icon name="search" /><input type="search" [placeholder]="t('Search', 'Rechercher')" [attr.aria-label]="t('Search', 'Rechercher')" (input)="query.set($any($event.target).value)" /></div>
    </div>
    @for (e of found(); track e.id) {<p-choose [e]="e" (chosen)="close(e)" />}
  `,
  styles: `
    :host { height: 75dvh; margin: 0; }
    :host p-choose { display: block; margin: 0 -20px; }
    .top-of-list { position: sticky; top: 0; z-index: 2; padding-bottom: 12px; background: var(--panel); }
  `,
})
class Picker extends Overlay<Exercise> {
  readonly title = input.required<string>();
  readonly suggested = input<readonly string[]>([]);
  private readonly store = inject(Store);
  protected readonly query = signal('');
  protected readonly found = computed(() => {
    const found = filterExercises(this.store.exercises() ?? [], this.query()), rank = new Map(this.suggested().map((id, i) => [id, i]));
    return this.query() ? found : found.sort((a, b) => (rank.get(a.id) ?? 1000) - (rank.get(b.id) ?? 1000));
  });
}

export const pickExercise = (overlays: Overlays, title: string, suggested: readonly string[] = []) => overlays.sheet(Picker, { title, suggested });
