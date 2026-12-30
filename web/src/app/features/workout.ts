import { Component, ElementRef, Injector, OnInit, afterNextRender, computed, inject, input, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { messageOf } from '../core/api';
import { cardioKcal } from '../core/cardio';
import { isoDate, parseDate, t } from '../core/i18n';
import type { SetEntry, Workout, WorkoutExercise } from '../core/models';
import { Store } from '../core/store';
import { CardioDay, swipes } from '../ui/cardio';
import { Thumb } from '../ui/exercise';
import { Nav } from '../ui/nav';
import { Overlays } from '../ui/overlays';
import { Empty, Icon, Loading, Page, Remark } from '../ui/parts';
import { Grip, Sortable, SwipeRow, moved } from '../ui/swipe';
import { View } from '../ui/view';
import { summary } from './journal';
import { pickExercise } from './picker';
import { SetsEditor } from './sets';

/** One day: read it, fix it, or delete it. */
@Component({ selector: 'p-workout', imports: [CardioDay, Empty, Grip, Icon, Loading, Page, Remark, RouterLink, SetsEditor, Sortable, SwipeRow, Thumb], templateUrl: './workout.html' })
export class WorkoutPage extends View implements OnInit {
  readonly date = input.required<string>();
  /** From the journal, to change it straight away: the exercise to begin with. */
  readonly change = input<string>();
  protected readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  private readonly nav = inject(Nav);
  private readonly injector = inject(Injector);
  private readonly host: HTMLElement = inject(ElementRef).nativeElement;
  protected readonly summary = summary;
  protected readonly swipes = swipes;
  protected readonly at = computed(() => parseDate(this.date()));
  protected readonly workout = signal<Workout | null>(null);
  protected readonly editing = signal<WorkoutExercise[] | null>(null);
  protected readonly name = signal('');
  protected readonly notes = signal('');
  protected readonly error = signal<string | null>(null);
  /** No lifting that day, as far as the server knows. */
  protected readonly none = signal(false);
  protected readonly cardio = computed(() => this.store.cardio().filter((e) => isoDate(e.date) === this.date()));
  protected readonly total = computed(() => this.workout()!.exercises.reduce((a, e) => a + this.store.kcalOf(e), 0) + this.cardio().reduce((a, c) => a + cardioKcal(c.machine, c.effort, this.store.bodyWeight()), 0));
  protected readonly saving = signal(false);

  ngOnInit() {
    void this.load().then(() => {
      if (!this.change() || !this.workout() || !this.store.mine()) return;
      this.edit();
      const at = this.workout()!.exercises.findIndex((e) => e.exerciseId === this.change());
      if (at > 0) afterNextRender(() => this.host.querySelectorAll('.sortable > *')[at]?.scrollIntoView({ block: 'center' }), { injector: this.injector });
    });
  }
  /** Back to the workout, or to the journal when it was opened from there to be changed. */
  protected done() {
    if (this.change()) this.nav.back('/journal');
    else this.editing.set(null);
  }

  protected async load() {
    this.error.set(null);
    try {
      const [found] = await this.store.workouts(this.at(), this.at());
      this.workout.set(found ?? null);
      this.none.set(!found);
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

  protected sort(by: { from: number; to: number }) {
    this.editing.update((all) => moved(all!, by));
  }
  /** Out of the list being changed: nothing is lost before it is saved. */
  protected take(i: number) {
    const e = this.editing()![i];
    this.editing.update((all) => all!.toSpliced(i, 1));
    this.overlays.toast(t(`${e.name} removed`, `${e.name} : retiré`), { label: t('Undo', 'Annuler'), run: () => this.editing.update((all) => all?.toSpliced(i, 0, e) ?? null) });
  }
  /** Out of the saved workout, with a way back. */
  protected async drop(e: WorkoutExercise) {
    const w = this.workout()!, { title, notes, exercises } = w, rest = exercises.filter((x) => x !== e);
    if (!rest.length) return this.remove();
    const put = (list: readonly WorkoutExercise[]) => this.overlays.attempt(async () => this.workout.set(await this.store.saveWorkout(this.at(), { title, notes, exercises: list })));
    if (await put(rest)) this.overlays.toast(t(`${e.name} removed`, `${e.name} : retiré`), { label: t('Undo', 'Annuler'), run: () => void put(exercises) });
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
      if (!saved) {
        this.editing.set(null);
        this.workout.set(null);
        this.none.set(true);
        if (this.change() || !this.cardio().length) this.nav.back('/journal');
        return;
      }
      this.workout.set(saved);
      this.done();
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
