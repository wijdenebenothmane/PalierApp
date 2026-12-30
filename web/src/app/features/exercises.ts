import { NgTemplateOutlet } from '@angular/common';
import { Component, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Auth } from '../core/auth';
import { CARDIO, cardioRecords, machineName } from '../core/cardio';
import { today } from '../core/i18n';
import { Exercise, MUSCLES, Muscle } from '../core/models';
import { Store } from '../core/store';
import { MachinePicture } from '../ui/cardio';
import { Thumb } from '../ui/exercise';
import { Empty, Icon, Loading, Page, Section } from '../ui/parts';
import { View } from '../ui/view';
import { filterExercises, matches } from './picker';

@Component({
  selector: 'p-exercises',
  imports: [Empty, Icon, Loading, MachinePicture, NgTemplateOutlet, Page, RouterLink, Section, Thumb],
  template: `
    <p-page [title]="t('Exercises', 'Exercices')" [refresh]="refresh">
      <div class="field mb12"><p-icon name="search" /><input type="search" [placeholder]="t('Search by name or muscle', 'Rechercher par nom ou muscle')" [attr.aria-label]="t('Search by name or muscle', 'Rechercher par nom ou muscle')" (input)="query.set($any($event.target).value)" /></div>
      <div class="chips">
        @for (m of muscles; track m) {<button class="chip" [class.on]="muscle() === m" [class.ink2]="muscle() !== m" [attr.aria-pressed]="muscle() === m" (click)="muscle.set(m)">{{ m ? muscleLabel(m) : t('All', 'Tous') }}</button>}
      </div>
      @if (!store.exercises()) {<p-loading [error]="store.error()" (retry)="store.refresh()" />}
      @if (mine().length) {<p-section [title]="store.mine() ? t('Yours', 'Les vôtres') : t('Already done', 'Déjà faits')"><ng-container [ngTemplateOutlet]="rows" [ngTemplateOutletContext]="{ $implicit: mine() }" /></p-section>}
      @if (others().length) {<p-section [title]="mine().length ? t('Not tried yet', 'Pas encore essayés') : t('Catalogue', 'Catalogue')"><ng-container [ngTemplateOutlet]="rows" [ngTemplateOutletContext]="{ $implicit: others() }" /></p-section>}
      @if (cardio().length) {
        <p-section [title]="t('Cardio', 'Cardio')">
          <div class="cardio">
            @for (c of cardio(); track c.slug) {<a class="panel tap" [routerLink]="['/cardio', c.slug]"><p-machine [slug]="c.slug" /><span class="strong name">{{ c.name }}</span><span class="small ink2 best">{{ c.longest ? t('Record: ', 'Record : ') + c.longest : t('No record yet', 'Pas encore de record') }}</span></a>}
          </div>
        </p-section>
      }
      @if (store.exercises() && !found().length && !cardio().length) {
        <p-empty [title]="t('No exercise matches', 'Aucun exercice trouvé')" [text]="!store.mine() ? '' : user()?.isAdmin ? t('Ask Claude to add it for everybody, or log it under any name and only you will have it.', admin) : t('Log it under any name and it will be added, for you only.', 'Notez-le sous le nom de votre choix : il sera ajouté, pour vous seul.')" />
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
    .cardio p-machine { aspect-ratio: 1; border-radius: 0; }
    .name { display: block; padding: 10px 14px 0; }
    .best { display: block; padding: 2px 14px 12px; }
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
  protected readonly cardio = computed(() => {
    const muscle = this.muscle();
    if (muscle && muscle !== 'cardio') return [];
    return CARDIO.filter((c) => matches(`${c.name.join(' ')} cardio`, this.query())).map(({ slug }) => ({ slug, name: machineName(slug), longest: cardioRecords(slug, this.store.cardio(), this.store.bodyWeight())[0]?.value }));
  });
  // What someone added is theirs before they have tried it.
  private readonly isMine = (e: Exercise) => e.timesDone > 0 || e.custom;
  protected readonly mine = computed(() => this.found().filter(this.isMine));
  protected readonly others = computed(() => this.found().filter((e) => !this.isMine(e)));
  protected of(list: unknown) {
    return list as Exercise[];
  }
}
