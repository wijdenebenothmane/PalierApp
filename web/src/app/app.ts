import { Component, computed, effect, inject } from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import { ActivatedRouteSnapshot, NavigationEnd, Router, RouterLink, RouterOutlet } from '@angular/router';
import { filter, map } from 'rxjs';
import type { Place } from './app.routes';
import { lang, t } from './core/i18n';
import { Performer } from './core/performer';
import { Reminders } from './core/reminders';
import { Store } from './core/store';
import { Session } from './session-guard';
import type { IconName } from './ui/icons';
import { Icon, Mark } from './ui/parts';
import { View } from './ui/view';

export function placeOf(route: ActivatedRouteSnapshot): Place {
  while (route.firstChild) route = route.firstChild;
  return route.data;
}

/** Tabs along the bottom on a phone, a menu down the side on a large screen. Logging is always one tap away. */
@Component({
  selector: 'app-root',
  imports: [Icon, Mark, RouterLink, RouterOutlet],
  template: `
    <div class="frame" [class.aside]="place().side">
      @if (place().side) {
        <nav class="side" aria-label="Palier">
          <div class="brand load"><p-mark [size]="30" />Palier</div>
          @for (i of entries(); track i.path) {
            <a class="item strong" [class.on]="i.path === place().entry" [attr.aria-current]="i.path === place().entry ? 'page' : null" [routerLink]="i.path"><span class="badge"><p-icon [name]="i.icon" />@if (i.path === '/' && due()) {<b>{{ due() }}</b>}</span>{{ i.label }}</a>
          }
          <a class="btn mt16" routerLink="/log"><p-icon name="add" [size]="18" />{{ t('Log a workout', 'Noter une séance') }}</a>
          <span class="grow"></span>
          <a class="item strong" [class.on]="place().entry === '/profile'" routerLink="/profile"><p-icon name="settings" />{{ t('Profile', 'Profil') }}</a>
        </nav>
      }
      <main class="stage">
        <router-outlet />
        @if (place().tabs) {
          <nav class="tabs" aria-label="Palier">
            @for (i of entries(); track i.path) {
              @if ($index === 2) {<a class="add" routerLink="/log" [attr.aria-label]="t('Log a workout', 'Noter une séance')" [title]="t('Log a workout', 'Noter une séance')"><p-icon name="add" [size]="26" /></a>}
              <a class="item" [class.on]="i.path === place().entry" [attr.aria-current]="i.path === place().entry ? 'page' : null" [routerLink]="i.path"><div class="badge"><p-icon [name]="i.icon" />@if (i.path === '/' && due()) {<b>{{ due() }}</b>}</div><span class="tiny">{{ i.label }}</span></a>
            }
          </nav>
        }
      </main>
    </div>
  `,
})
export class App extends View {
  private readonly router = inject(Router);
  private readonly store = inject(Store);
  protected readonly place = toSignal(this.router.events.pipe(filter((e) => e instanceof NavigationEnd), map(() => placeOf(this.router.routerState.snapshot.root))), { initialValue: {} as Place });
  protected readonly due = computed(() => this.store.board()?.due.length ?? 0);
  protected readonly entries = computed<{ path: string; icon: IconName; label: string }[]>(() => [
    { path: '/', icon: 'fitness_center', label: t('Today', "Aujourd'hui") },
    { path: '/plan', icon: 'event_available', label: t('Plan', 'Planning') },
    { path: '/exercises', icon: 'format_list_bulleted', label: t('Exercises', 'Exercices') },
    { path: '/journal', icon: 'calendar_month', label: 'Journal' },
    { path: '/progress', icon: 'stairs', label: t('Progress', 'Progrès') },
  ]);

  constructor() {
    super();
    inject(Session);
    inject(Performer); // the figure of whoever signs in comes along
    inject(Reminders).onOpen = (path) => void this.router.navigateByUrl(path);
    effect(() => {
      document.documentElement.lang = lang();
    });
    this.router.events.pipe(filter((e) => e instanceof NavigationEnd)).subscribe(() => document.getElementById('loading')?.remove());

    // Coming back from Claude: show what was just logged there.
    let left = Date.now();
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) left = Date.now();
      else if (Date.now() - left > 5000) void this.store.refresh();
    });
  }
}
