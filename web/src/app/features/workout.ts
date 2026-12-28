import { Component, OnInit, computed, inject, input, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { messageOf } from '../core/api';
import { parseDate, t } from '../core/i18n';
import type { SetEntry, Workout, WorkoutExercise } from '../core/models';
import { Store } from '../core/store';
import { Thumb } from '../ui/exercise';
import { Nav } from '../ui/nav';
import { Overlays } from '../ui/overlays';
import { Icon, Loading, Page, Remark } from '../ui/parts';
import { View } from '../ui/view';
import { summary } from './journal';
import { pickExercise } from './picker';
import { SetsEditor } from './sets';

/** One day: read it, fix it, or delete it. */
@Component({ selector: 'p-workout', imports: [Icon, Loading, Page, Remark, RouterLink, SetsEditor, Thumb], templateUrl: './workout.html' })
export class WorkoutPage extends View implements OnInit {
  readonly date = input.required<string>();
  private readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  private readonly nav = inject(Nav);
  protected readonly summary = summary;
  protected readonly at = computed(() => parseDate(this.date()));
  protected readonly workout = signal<Workout | null>(null);
  protected readonly editing = signal<WorkoutExercise[] | null>(null);
  protected readonly name = signal('');
  protected readonly notes = signal('');
  protected readonly error = signal<string | null>(null);
  protected readonly saving = signal(false);

  ngOnInit() {
    void this.load();
  }

  protected async load() {
    this.error.set(null);
    try {
      const [found] = await this.store.workouts(this.at(), this.at());
      this.workout.set(found ?? null);
      if (!found) this.error.set(t('No workout on this day.', 'Aucune séance ce jour-là.'));
    } catch (e) {
      this.error.set(messageOf(e));
    }
  }

  protected warmups(e: WorkoutExercise) {
    return e.sets.filter((s) => s.isWarmup).length;
  }
  protected unsure(e: WorkoutExercise) {
    return e.sets.some((s) => s.isAssumed);
  }
  protected step(id: string) {
    return this.store.exercises()?.find((e) => e.id === id)?.stepKg ?? 2.5;
  }

  protected edit() {
    const w = this.workout()!;
    this.name.set(w.title ?? '');
    this.notes.set(w.notes ?? '');
    this.editing.set([...w.exercises]);
  }
  protected sets(i: number, sets: readonly SetEntry[]) {
    this.editing.update((all) => all!.with(i, { ...all![i], sets }));
  }

  protected async add() {
    const e = await pickExercise(this.overlays, t('Add an exercise', 'Ajouter un exercice'));
    if (!e) return;
    const set = { weightKg: this.store.progressionOf(e.id)?.currentWeightKg ?? 0, reps: e.repMin };
    this.editing.update((all) => [...(all ?? []), { exerciseId: e.id, name: e.name, muscle: e.muscle, equipment: e.equipment, sets: [set, { ...set }, { ...set }] }]);
  }

  protected async save(exercises: readonly WorkoutExercise[]) {
    this.saving.set(true);
    await this.overlays.attempt(async () => {
      const saved = await this.store.saveWorkout(this.at(), { title: this.name().trim(), notes: this.notes().trim(), exercises });
      if (!saved) return this.nav.back('/journal');
      this.workout.set(saved);
      this.editing.set(null);
    });
    this.saving.set(false);
  }

  protected async remove() {
    const n = this.workout()!.setCount;
    const sure = await this.overlays.confirm(
      t('Delete this workout?', 'Supprimer cette séance ?'),
      t(`Its ${n} sets will no longer count in your progress. This cannot be undone.`, `Ses ${n} séries ne compteront plus dans votre progression. C'est définitif.`),
      t('Delete', 'Supprimer'),
    );
    if (sure) await this.save([]);
  }
}
