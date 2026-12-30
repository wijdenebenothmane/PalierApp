import { Component, computed, effect, inject, untracked } from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import { ActivatedRouteSnapshot, NavigationEnd, Router, RouterLink, RouterOutlet } from '@angular/router';
import { filter, map } from 'rxjs';
import type { Place } from './app.routes';
import { Auth } from './core/auth';
import { lang, t } from './core/i18n';
import { Performer } from './core/performer';
import { Reminders } from './core/reminders';
import { Store } from './core/store';
import { Session } from './session-guard';
import type { IconName } from './ui/icons';
import { KeepPages } from './ui/nav';
import { Icon, Mark } from './ui/parts';
import { SwipeWho, Who } from './ui/people';
import { View } from './ui/view';

export function placeOf(route: ActivatedRouteSnapshot): Place {
  while (route.firstChild) route = route.firstChild;
  return route.data;
}

/** Tabs along the bottom on a phone, a menu down the side on a large screen. Logging is always one tap away. */
@Component({
  selector: 'app-root',
  imports: [Icon, Mark, RouterLink, RouterOutlet, SwipeWho, Who],
  template: `
    <div class="frame" [class.aside]="place().side">
      @if (place().side) {
        <nav class="side" aria-label="Palier">
          <div class="brand load"><p-mark [size]="30" />Palier</div>
          @for (i of entries(); track i.path) {
            <a class="item strong" [class.on]="i.path === place().entry" [attr.aria-current]="i.path === place().entry ? 'page' : null" [routerLink]="i.path"><span class="badge"><p-icon [name]="i.icon" />@if (i.path === '/' && due()) {<b>{{ due() }}</b>}</span>{{ i.label }}</a>
          }
          @if (store.mine()) {<a class="btn mt16" routerLink="/log"><p-icon name="add" [size]="18" />{{ t('Log a workout', 'Noter une séance') }}</a>}
          <span class="grow"></span>
          <a class="item strong" [class.on]="place().entry === '/profile'" routerLink="/profile"><p-icon name="settings" />{{ t('Settings', 'Réglages') }}</a>
          <button pWho class="item" [size]="36"></button>
        </nav>
      }
      <main class="stage" [class.visiting]="guest()">
        @if (guest(); as who) {
          <aside class="guest" role="status"><p-icon name="visibility" [size]="20" /><span class="small-strong grow">{{ t(who.name + "'s profile, read only", 'Profil de ' + who.name + ', lecture seule') }}</span><button class="btn text" (click)="store.view(null)">{{ t('Back to mine', 'Revenir au mien') }}</button></aside>
        }
        <router-outlet />
        @if (place().tabs) {
          <nav pSwipeWho class="tabs" aria-label="Palier">
            @for (i of entries(); track i.path) {
              @if ($index === 2 && store.mine()) {<a class="add" routerLink="/log" [attr.aria-label]="t('Log a workout', 'Noter une séance')" [title]="t('Log a workout', 'Noter une séance')"><p-icon name="add" [size]="26" /></a>}
              <a class="item" [class.on]="i.path === place().entry" [attr.aria-current]="i.path === place().entry ? 'page' : null" [routerLink]="i.path"><div class="badge"><p-icon [name]="i.icon" />@if (i.path === '/' && due()) {<b>{{ due() }}</b>}</div><span class="tiny">{{ i.label }}</span></a>
            }
            <button pWho class="item"></button>
          </nav>
        }
      </main>
    </div>
  `,
})
export class App extends View {
  private readonly router = inject(Router);
  protected readonly store = inject(Store);
  private readonly pages = inject(KeepPages);
  protected readonly place = toSignal(this.router.events.pipe(filter((e) => e instanceof NavigationEnd), map(() => placeOf(this.router.routerState.snapshot.root))), { initialValue: {} as Place });
  /** Whose training is on screen when it is not one's own. The settings are always one's own. */
  protected readonly guest = computed(() => (this.place().entry && this.place().entry !== '/profile' ? this.store.viewed() : null));
  protected readonly due = computed(() => this.store.board()?.due.length ?? 0);
  protected readonly entries = computed<{ path: string; icon: IconName; label: string }[]>(() => [
    { path: '/', icon: 'fitness_center', label: t('Today', "Aujourd'hui") },
    { path: '/plan', icon: 'event_available', label: t('Plan', 'Planning') },
    { path: '/exercises', icon: 'format_list_bulleted', label: t('Exercises', 'Exercices') },
    { path: '/journal', icon: 'calendar_month', label: 'Journal' },
    { path: '/progress', icon: 'stairs', label: t('Progress', 'Progrès') },
  ]);

  private readonly signedIn = inject(Auth).signedIn;

  constructor() {
    super();
    inject(Session);
    inject(Performer); // the figure of whoever signs in comes along
    inject(Reminders).onOpen = (path) => {
      this.store.view(null); // a reminder is about oneself
      void this.router.navigateByUrl(path);
    };
    let whose = this.store.viewed();
    effect(() => {
      const now = this.store.viewed();
      if (now?.userId === whose?.userId) return;
      whose = now;
      untracked(() => this.signedIn() && void this.pages.renew(this.place().tabs ? null : (this.place().entry ?? '/').replace('/profile', '/')));
    });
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
