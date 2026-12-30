import { Component, computed, inject, input, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { machineName } from '../core/cardio';
import { t } from '../core/i18n';
import { PlanDate, PlanExercise } from '../core/plan';
import { Store } from '../core/store';
import { MachinePicture } from './cardio';
import { Thumb } from './exercise';
import { plateMath } from './load';
import { Overlay, Overlays } from './overlays';
import { Facts, Icon, Stepper, Tile, factsOf } from './parts';
import { View } from './view';

/** The session of a day on a snowy tile, with the way in. */
@Component({
  selector: 'p-session-tile',
  imports: [Facts, Icon, MachinePicture, RouterLink, Thumb, Tile],
  template: `
    <p-tile [snow]="true">
      <h2 class="title mb8">{{ day().name }}</h2>
      <p-facts class="quiet" [facts]="facts()" />
      <div class="chips mt16 mb16">
        @for (i of day().items; track $index) {
          @if (i.cardio; as c) {<a class="one" [routerLink]="['/cardio', c.machine]" [attr.aria-label]="name(c.machine)"><p-machine [class.past]="c.entryId || c.skipped" [slug]="c.machine" [size]="64" />@if (c.entryId) {<p-icon name="check_circle" class="lit-green" [size]="28" />}</a>}
          @else if (i.exercise; as e) {
          <span class="one"><p-thumb [class.past]="e.done || e.skipped" [exerciseId]="e.exerciseId" [name]="e.name" [equipment]="e.equipment" [size]="64" [heavier]="e.raised && !e.done" />@if (e.done) {<p-icon name="check_circle" class="lit-green" [size]="28" />}</span>
          }
        }
      </div>
      <div class="bar" role="progressbar" [attr.aria-label]="t('Done so far', 'Déjà fait')" [attr.aria-valuenow]="day().tasksDone" [attr.aria-valuemax]="day().tasks"><i [style.width.%]="day().tasks ? (day().tasksDone / day().tasks) * 100 : 0"></i></div>
      <a class="btn yellow mt16" [routerLink]="['/plan', iso(day().date)]">{{ day().status === 'done' || !mine() ? t('See the session', 'Voir la séance') : day().tasksDone > 0 ? t('Carry on', 'Continuer la séance') : t('Start the session', 'Commencer la séance') }}</a>
    </p-tile>
  `,
  styles: `
    :host { display: block; }
    .chips { padding-block: 5px; margin-block: 11px; }
    .one { position: relative; flex: none; }
    .past { opacity: 0.45; }
    .one > p-icon { position: absolute; left: 18px; top: 18px; pointer-events: none; }
  `,
})
export class SessionTile extends View {
  readonly day = input.required<PlanDate>();
  protected readonly mine = inject(Store).mine;
  protected readonly facts = computed(() => factsOf(this.day()));
  protected readonly name = machineName;
}

/** No plan yet: what it is, and the way to one. */
@Component({
  selector: 'p-invitation',
  imports: [RouterLink, Tile],
  template: `
    <p-tile>
      <h2 class="heading">{{ t('Your training, planned for the year', "Votre entraînement, planifié pour l'année") }}</h2>
      <p class="small quiet mt8 mb16">{{ t('Answer a few questions. Palier fixes your week, your exercises and your weights, and moves them up step by step. All you do is tick.', "Répondez à quelques questions. Palier fixe votre semaine, vos exercices et vos poids, puis les fait monter palier par palier. Vous n'avez plus qu'à cocher.") }}</p>
      <a class="btn yellow start" routerLink="/plan/new">{{ t('Make my plan', 'Créer mon planning') }}</a>
    </p-tile>
  `,
  host: { style: 'display: block' },
})
export class Invitation extends View {}

/** Weights, reps and step of one exercise. */
@Component({
  imports: [Icon, Stepper],
  template: `
    <h2 class="heading mb16">{{ e().name }}</h2>
    @for (w of e().weights; track $index) {
      <div class="row mb10">
        <span class="strong grow">{{ t('Set', 'Série') }} {{ $index + 1 }}</span>
        <p-stepper [value]="w" [step]="unit()" unit="kg" [label]="t('Weight, set ', 'Poids, série ') + ($index + 1)" (valueChange)="weight($index, $event)" />
        <button class="icon-btn" [disabled]="e().weights.length === 1" (click)="remove($index)" [attr.aria-label]="t('Remove set ', 'Retirer la série ') + ($index + 1)"><p-icon name="remove_circle_outline" [size]="18" /></button>
      </div>
    }
    <button class="btn text" [disabled]="e().weights.length >= 10" (click)="set({ weights: e().weights.concat(e().weights.at(-1)!) })"><p-icon name="add" [size]="18" />{{ t('Add a set', 'Ajouter une série') }}</button>
    <div style="border-top: 1px solid var(--line); margin-bottom: 14px"></div>
    <div class="row mb10"><span class="strong grow">{{ t('Reps', 'Répétitions') }}</span><p-stepper [value]="e().reps" [min]="1" [max]="50" [label]="t('Reps', 'Répétitions')" (valueChange)="set({ reps: round($event) })" /></div>
    @if (!e().bodyweight) {
      <div class="row g10 mb10"><span class="strong grow">{{ e().step < 0 ? t('Less help at each step', 'Aide en moins à chaque palier') : t('Added at each step', 'Ajouté à chaque palier') }}</span><p-stepper [value]="size()" [step]="0.5" [max]="50" unit="kg" [label]="t('Added at each step', 'Ajouté à chaque palier')" (valueChange)="set({ step: exercise().step < 0 ? -$event : $event })" /></div>
    }
    @if (plates(); as p) {<p class="small ink2">{{ t('Last set.', 'Dernière série.') }} {{ p }}</p>}
    <button class="btn mt16" style="width: 100%" (click)="close(e())">{{ t('Apply', 'Appliquer') }}</button>
  `,
})
class SpecSheet extends Overlay<PlanExercise> {
  readonly exercise = input.required<PlanExercise>();
  private readonly edited = signal<PlanExercise | null>(null);
  protected readonly round = Math.round;
  protected readonly e = computed(() => this.edited() ?? this.exercise());
  protected readonly size = computed(() => Math.abs(this.e().step));
  protected readonly unit = computed(() => this.size() || 2.5);
  protected readonly plates = computed(() => plateMath(this.e().equipment, this.e().weights.at(-1)!));

  protected set(changes: Parameters<PlanExercise['edited']>[0]) {
    this.edited.set(this.e().edited(changes));
  }
  protected weight(i: number, w: number) {
    this.set({ weights: this.e().weights.with(i, w) });
  }
  protected remove(i: number) {
    this.set({ weights: this.e().weights.toSpliced(i, 1) });
  }
}

/** Null when closed without saving. */
export const editPlanExercise = (overlays: Overlays, exercise: PlanExercise) => overlays.sheet(SpecSheet, { exercise });
