import { Component, computed, inject, input } from '@angular/core';
import { cardioKcal, cardioRecords, durationLabel, machineName } from '../core/cardio';
import { t } from '../core/i18n';
import { weekdayName } from '../core/plan';
import { Store } from '../core/store';
import { CardioLog, CardioRows, MachinePicture } from '../ui/cardio';
import { Overlays } from '../ui/overlays';
import { Icon, Menu, Page, Section, thousands } from '../ui/parts';
import { View } from '../ui/view';

/** One cardio machine: log it, its records and everything done on it. */
@Component({
  selector: 'p-machine-page',
  imports: [CardioRows, Icon, MachinePicture, Menu, Page, Section],
  template: `
    <p-page [back]="true" [title]="name()" [subtitle]="t('Cardio', 'Cardio')">
      @if (days().length) {<p-menu actions [label]="t('Add to the plan', 'Ajouter au planning')" [items]="days()" />}
      <p-machine class="picture" [slug]="slug()" />
      @if (mine()) {<button class="btn mt16" style="width: 100%" (click)="log.add(undefined, slug())"><p-icon name="add" [size]="18" />{{ t('Log a session', 'Noter une séance') }}</button>}
      @if (entries().length) {
        <p-section [title]="t('Records', 'Records')">
          <div class="records">
            @for (r of records(); track r.label) {<div class="panel pad"><p class="load" style="font-size: 22px" [class.green]="$first">{{ r.value }}</p><p class="small-strong mt6">{{ r.label }}</p><p class="tiny ink3">{{ shortDay(r.date) }}</p></div>}
          </div>
        </p-section>
        <p-section [title]="t('History', 'Historique')" [hint]="total()"><p-cardio-rows [entries]="entries()" [dated]="true" /></p-section>
      } @else {
        <p class="body ink2 mt16">{{ mine() ? t('Log it once and your records start here.', 'Notez une première séance : vos records commencent ici.') : t('Not done yet.', 'Pas encore fait.') }}</p>
      }
    </p-page>
  `,
  styles: `
    .picture { width: 100%; height: 260px; --fit: contain; border-radius: 18px; }
    .records { display: grid; grid-template-columns: repeat(auto-fill, minmax(140px, 1fr)); gap: 10px; }
  `,
})
export class MachinePage extends View {
  readonly slug = input.required<string>();
  private readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  protected readonly log = inject(CardioLog);
  protected readonly mine = this.store.mine;
  protected readonly name = computed(() => machineName(this.slug()));
  protected readonly entries = computed(() => this.store.cardio().filter((e) => e.machine === this.slug()));
  protected readonly records = computed(() => cardioRecords(this.slug(), this.entries(), this.store.bodyWeight()));
  protected readonly total = computed(() => {
    const all = this.entries(), kcal = all.reduce((a, e) => a + cardioKcal(e.machine, e.effort, this.store.bodyWeight()), 0), time = durationLabel(all.reduce((a, e) => a + e.effort.minutes, 0));
    return `${t(all.length === 1 ? '1 session' : `${all.length} sessions`, all.length === 1 ? '1 séance' : `${all.length} séances`)}, ${time}, ${thousands(kcal)} kcal`;
  });

  protected readonly days = computed(() =>
    ((this.mine() && this.store.plan()?.days) || []).map((d) => ({ label: t(`Every ${weekdayName(d.weekday)}`, `Tous les ${weekdayName(d.weekday).toLowerCase()}s`), run: () => this.plan(d.weekday) })),
  );
  private async plan(weekday: number) {
    const asked = await this.log.ask(this.slug()), day = this.store.plan()?.on(weekday);
    if (!asked || !day) return;
    const at = day.exercises.length + day.cardio.length;
    if (await this.overlays.attempt(() => this.store.savePlanDay(weekday, day.exercises, [...day.cardio, { key: '', at, ...asked }]))) this.overlays.toast(t(`${this.name()} is on the plan`, `${this.name()} est au planning`));
  }
}
