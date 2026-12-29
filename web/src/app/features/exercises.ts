import { NgTemplateOutlet } from '@angular/common';
import { Component, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Auth } from '../core/auth';
import { CARDIO } from '../core/cardio';
import { t, today } from '../core/i18n';
import { Exercise, MUSCLES, Muscle } from '../core/models';
import { Performer, castFolder } from '../core/performer';
import { Store } from '../core/store';
import { Thumb } from '../ui/exercise';
import { Empty, Icon, Loading, Page, Section } from '../ui/parts';
import { View } from '../ui/view';
import { filterExercises, matches } from './picker';

@Component({
  selector: 'p-exercises',
  imports: [Empty, Icon, Loading, NgTemplateOutlet, Page, RouterLink, Section, Thumb],
  template: `
    <p-page [title]="t('Exercises', 'Exercices')" [refresh]="refresh">
      <div class="field mb12"><p-icon name="search" /><input type="search" [placeholder]="t('Search by name or muscle', 'Rechercher par nom ou muscle')" [attr.aria-label]="t('Search by name or muscle', 'Rechercher par nom ou muscle')" (input)="query.set($any($event.target).value)" /></div>
      <div class="chips">
        @for (m of muscles; track m) {<button class="chip" [class.on]="muscle() === m" [class.ink2]="muscle() !== m" [attr.aria-pressed]="muscle() === m" (click)="muscle.set(m)">{{ m ? muscleLabel(m) : t('All', 'Tous') }}</button>}
      </div>
      @if (!store.exercises()) {<p-loading [error]="store.error()" (retry)="store.refresh()" />}
      @if (mine().length) {<p-section [title]="t('Yours', 'Les vôtres')"><ng-container [ngTemplateOutlet]="rows" [ngTemplateOutletContext]="{ $implicit: mine() }" /></p-section>}
      @if (others().length) {<p-section [title]="mine().length ? t('Not tried yet', 'Pas encore essayés') : t('Catalogue', 'Catalogue')"><ng-container [ngTemplateOutlet]="rows" [ngTemplateOutletContext]="{ $implicit: others() }" /></p-section>}
      @if (cardio().length) {
        <p-section [title]="t('Cardio', 'Cardio')">
          <div class="cardio">
            @for (c of cardio(); track c.slug) {<figure class="panel"><img loading="lazy" decoding="async" width="320" height="320" [src]="c.picture" alt="" /><figcaption class="strong">{{ c.name }}</figcaption></figure>}
          </div>
        </p-section>
      }
      @if (store.exercises() && !found().length && !cardio().length) {
        <p-empty [title]="t('No exercise matches', 'Aucun exercice trouvé')" [text]="user()?.isAdmin ? t('Ask Claude to add it for everybody, or log it under any name and only you will have it.', admin) : t('Log it under any name and it will be added, for you only.', 'Notez-le sous le nom de votre choix : il sera ajouté, pour vous seul.')" />
      }
    </p-page>
    <ng-template #rows let-list>
      <div class="panel rows">
        @for (e of of(list); track e.id) {
          @let p = store.progressionOf(e.id);
          <div class="row g14 lead" style="padding: 9px 14px">
            <p-thumb class="own" [exerciseId]="e.id" [name]="e.name" [equipment]="e.equipment" [heavier]="p?.readyForMore ?? false" />
            <div class="grow"><a class="strong cover" [routerLink]="['/exercise', e.id]">{{ e.name }}</a><p class="small ink2">{{ muscleLabel(e.muscle) }}, {{ e.lastDate ? ago(e.lastDate, store.board()?.today ?? now) : equipmentLabel(e.equipment).toLowerCase() }}</p></div>
            @if (p) {<span class="load" style="font-size: 16px" [class.heavier]="p.readyForMore">{{ p.currentWeightKg === 0 ? p.currentReps[0] + ' reps' : kg(p.currentWeightKg) + ' kg' }}</span>}
          </div>
        }
      </div>
    </ng-template>
  `,
  styles: `
    .cardio { display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 12px; }
    figure { margin: 0; }
    figure img { display: block; width: 100%; height: auto; aspect-ratio: 1; background: var(--rubber); }
    figcaption { padding: 10px 14px 12px; }
  `,
})
export class ExercisesPage extends View {
  protected readonly store = inject(Store);
  protected readonly user = inject(Auth).user;
  protected readonly refresh = () => this.store.refresh();
  protected readonly now = today();
  protected readonly admin = "Demandez à Claude de l'ajouter pour tout le monde, ou notez-le sous le nom de votre choix : vous seul l'aurez.";
  protected readonly muscles: readonly (Muscle | null)[] = [null, 'cardio', ...MUSCLES.filter((m) => m !== 'cardio')];
  protected readonly query = signal('');
  protected readonly muscle = signal<Muscle | null>(null);
  protected readonly found = computed(() => filterExercises(this.store.exercises() ?? [], this.query(), this.muscle()));
  private readonly performer = inject(Performer);
  /** Pictures only, shown by whoever the user chose. */
  protected readonly cardio = computed(() => {
    const muscle = this.muscle();
    if (muscle && muscle !== 'cardio') return [];
    return CARDIO.filter((c) => matches(`${c.name.join(' ')} cardio`, this.query())).map((c) => ({ slug: c.slug, name: t(...c.name), picture: `assets/cardio/${castFolder[this.performer.cast()]}${c.slug}.webp` }));
  });
  // What someone added is theirs before they have tried it.
  private readonly isMine = (e: Exercise) => e.timesDone > 0 || e.custom;
  protected readonly mine = computed(() => this.found().filter(this.isMine));
  protected readonly others = computed(() => this.found().filter((e) => !this.isMine(e)));
  protected of(list: unknown) {
    return list as Exercise[];
  }
}
