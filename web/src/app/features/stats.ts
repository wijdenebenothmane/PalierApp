import { Component, computed, inject } from '@angular/core';
import { RouterLink } from '@angular/router';
import { CARDIO, cardioRecords, machineName } from '../core/cardio';
import { Store } from '../core/store';
import { MachinePicture } from '../ui/cardio';
import { MuscleChart, WeeklyChart } from '../ui/charts';
import { Empty, Icon, Loading, Page, Section } from '../ui/parts';
import { View } from '../ui/view';

@Component({ selector: 'p-stats', imports: [Empty, Icon, Loading, MachinePicture, MuscleChart, Page, RouterLink, Section, WeeklyChart], templateUrl: './stats.html' })
export class StatsPage extends View {
  protected readonly store = inject(Store);
  protected readonly refresh = () => this.store.refresh();
  protected readonly cardio = computed(() =>
    CARDIO.flatMap(({ slug }) => {
      const [longest, ...others] = cardioRecords(slug, this.store.cardio(), this.store.bodyWeight());
      return longest ? [{ slug, name: machineName(slug), longest, more: others.slice(0, 2).map((r) => r.value).join(' · ') }] : [];
    }),
  );
}
