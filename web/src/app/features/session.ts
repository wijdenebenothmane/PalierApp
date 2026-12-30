import { Component, computed, effect, inject, input, linkedSignal, signal, untracked } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { messageOf } from '../core/api';
import { PlannedCardio, describeEffort, isLeftOut, machineName } from '../core/cardio';
import { isoDate, parseDate, t, today } from '../core/i18n';
import { PlannedExercise, PlannedSet } from '../core/plan';
import { Store } from '../core/store';
import { CardioDay, CardioLog, MachinePicture, swipes } from '../ui/cardio';
import { Thumb } from '../ui/exercise';
import { plateMath } from '../ui/load';
import { Overlay, Overlays } from '../ui/overlays';
import { Empty, Facts, Icon, Loading, Page, Stepper, Tile, factsOf } from '../ui/parts';
import { SwipeAction, SwipeRow } from '../ui/swipe';
import { View } from '../ui/view';

let sound: AudioContext | null = null;

/** Two short notes. A phone only lets a page be heard once it has been touched: `sound` is made at a tick. */
function ring() {
  if (!sound) return;
  for (const [at, pitch] of [[0, 660], [0.18, 880]]) {
    const note = new OscillatorNode(sound, { frequency: pitch }), volume = new GainNode(sound, { gain: 0.0001 }), from = sound.currentTime + at;
    volume.gain.exponentialRampToValueAtTime(0.25, from + 0.02);
    volume.gain.exponentialRampToValueAtTime(0.0001, from + 0.16);
    note.connect(volume).connect(sound.destination);
    note.start(from);
    note.stop(from + 0.17);
  }
}

/** What was really lifted, when it is not what the plan says. */
@Component({
  imports: [Stepper],
  template: `
    <h2 class="heading">{{ e().name }}, {{ t('set', 'série') }} {{ index() + 1 }}</h2>
    <p class="small ink2 mb16">{{ t('Enter what you really did.', 'Indiquez ce que vous avez vraiment fait.') }}</p>
    <div class="wrap g12">
      <p-stepper [(value)]="weight" [step]="step()" unit="kg" [label]="t('Weight', 'Poids')" />
      <p-stepper [value]="reps()" [min]="1" [max]="200" unit="reps" label="Reps" (valueChange)="reps.set(round($event))" />
    </div>
    @if (plates()) {<p class="small ink2" style="margin-top: 10px">{{ plates() }}</p>}
    <div class="stack" style="margin-top: 18px">
      <button class="btn" (click)="close({ weightKg: weight(), reps: reps(), done: true })">{{ t('Tick this set', 'Valider cette série') }}</button>
      @if (set().done) {<button class="btn text" (click)="close({ weightKg: set().weightKg, reps: set().reps, done: false })">{{ t('Untick', 'Décocher') }}</button>}
    </div>
  `,
})
class SetSheet extends Overlay<PlannedSet> {
  readonly e = input.required<PlannedExercise>();
  readonly index = input.required<number>();
  protected readonly round = Math.round;
  protected readonly set = computed(() => this.e().sets[this.index()]);
  protected readonly weight = linkedSignal(() => this.set().weightKg);
  protected readonly reps = linkedSignal(() => this.set().reps);
  protected readonly step = computed(() => Math.abs(this.e().stepKg) || 2.5);
  protected readonly plates = computed(() => plateMath(this.e().equipment, this.weight()));
}

/** One session of the plan: every set to tick off, with the rest counted down in between. */
@Component({ selector: 'p-session', imports: [CardioDay, Empty, Facts, Icon, Loading, MachinePicture, Page, RouterLink, SwipeRow, Thumb, Tile], templateUrl: './session.html' })
export class SessionPage extends View {
  readonly date = input.required<string>();
  private readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  protected readonly router = inject(Router);
  protected readonly log = inject(CardioLog);
  protected readonly swipes = swipes;
  protected readonly machineName = machineName;
  protected readonly describeEffort = describeEffort;
  protected readonly isLeftOut = isLeftOut;
  protected readonly factsOf = factsOf;
  protected readonly now = today();
  protected readonly plan = this.store.plan;
  protected readonly at = computed(() => parseDate(this.date()));
  protected readonly day = computed(() => this.store.dates().get(this.date()) ?? null);
  protected readonly mine = this.store.mine;
  /** Whether this day can be ticked off, and by whoever looks at it. */
  protected readonly can = computed(() => this.mine() && !!this.day()?.canTick);
  protected readonly known = computed(() => this.store.datesKnown(this.at(), this.at()));
  protected readonly error = signal<string | null>(null);
  protected readonly open = computed(() => this.day()?.exercises.filter((e) => e.planned && !e.done && !e.skipped) ?? []);
  protected readonly openCardio = computed(() => this.day()?.cardio.filter((c) => c.planCardioId && !c.entryId && !c.skipped) ?? []);
  protected readonly subtitle = computed(() => {
    const day = this.day()!, plan = this.plan();
    return this.fullDay(day.date) + (day.focus && plan ? t(`, week ${day.week} of ${plan.weeks}`, `, semaine ${day.week} sur ${plan.weeks}`) : '');
  });

  protected readonly ends = signal<number | null>(null);
  protected readonly left = signal<number | null>(null);
  protected readonly clock = computed(() => `${Math.floor(this.left()! / 60)}:${String(this.left()! % 60).padStart(2, '0')}`);
  private loading = false;

  constructor() {
    super();
    effect(() => {
      if (!this.known() && !this.error()) untracked(() => void this.load());
    });
    effect((onCleanup) => {
      const ends = this.ends();
      if (ends === null) return this.left.set(null);
      const beat = () => {
        const left = Math.ceil((ends - Date.now()) / 1000);
        this.left.set(Math.max(0, left));
        if (left > 0) return;
        navigator.vibrate?.(300);
        ring();
        this.ends.set(null);
      };
      beat();
      const timer = setInterval(beat, 250);
      onCleanup(() => clearInterval(timer));
    });
  }

  private async load() {
    if (this.loading) return;
    this.loading = true;
    try {
      await this.store.loadDates(this.at(), this.at());
    } catch (e) {
      this.error.set(messageOf(e));
    } finally {
      this.loading = false;
    }
  }

  /** To the right: all of it done. To the left: none of it. */
  protected finish(e: PlannedExercise): SwipeAction | null {
    return this.can() && e.planned && !e.done ? { icon: 'done_all', label: t('All done', 'Tout valider'), tone: 'green' } : null;
  }
  protected reset(e: PlannedExercise): SwipeAction | null {
    return this.can() && e.planned && e.setsDone > 0 ? { icon: 'close', label: t('Untick', 'Décocher'), tone: 'red' } : null;
  }
  protected did(c: PlannedCardio): SwipeAction | null {
    return !this.can() ? null : c.entryId ? swipes.edit() : { icon: 'check', label: t('Done', 'Fait'), tone: 'green' };
  }
  protected undo(c: PlannedCardio): SwipeAction | null {
    return !c.entryId || !this.can() ? null : c.planCardioId ? { icon: 'close', label: t('Untick', 'Décocher'), tone: 'red' } : swipes.delete();
  }
  protected cardioSwiped(c: PlannedCardio) {
    if (c.entryId) void this.log.adjust(this.day()!, c);
    else this.log.tick(this.day()!, c);
  }
  protected whole() {
    this.all(this.open(), true);
    for (const c of this.openCardio()) this.log.tick(this.day()!, c, true);
  }

  protected energy(e: PlannedExercise) {
    const all = Math.round(e.kcalPerSet * e.sets.length);
    return e.setsDone > 0 && !e.done ? `${Math.round(e.kcalPerSet * e.setsDone)} / ${all} kcal` : `${all} kcal`;
  }

  protected put(e: PlannedExercise, i: number, set: PlannedSet) {
    const day = this.day()!, last = day.tasksDone + 1 >= day.tasks, rest = this.plan()?.restSeconds ?? 0, wasDone = e.sets[i].done;
    void this.store.tick(day, e.exerciseId, e.sets.with(i, set));
    if (!set.done || wasDone) return;
    navigator.vibrate?.(30);
    if (last) this.ends.set(null);
    else if (rest > 0 && this.date() === isoDate(today())) {
      sound ??= new AudioContext();
      void sound.resume();
      this.ends.set(Date.now() + rest * 1000);
    }
  }

  protected all(exercises: readonly PlannedExercise[], done: boolean) {
    for (const e of exercises) void this.store.tick(this.day()!, e.exerciseId, e.sets.map((s) => ({ ...s, done })));
    this.ends.set(null);
  }
  protected more() {
    this.ends.update((at) => at! + 15000);
  }
  protected async edit(e: PlannedExercise, index: number) {
    const set = await this.overlays.sheet(SetSheet, { e, index });
    if (set) this.put(e, index, set);
  }
}
