import { Component, inject } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Store } from '../core/store';
import { MuscleChart, WeeklyChart } from '../ui/charts';
import { Empty, Icon, Loading, Page, Section } from '../ui/parts';
import { View } from '../ui/view';

@Component({ selector: 'p-stats', imports: [Empty, Icon, Loading, MuscleChart, Page, RouterLink, Section, WeeklyChart], templateUrl: './stats.html' })
export class StatsPage extends View {
  protected readonly store = inject(Store);
  protected readonly refresh = () => this.store.refresh();
}
