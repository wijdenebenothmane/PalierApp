import { inject } from '@angular/core';
import { ActivatedRouteSnapshot, Router, RouterStateSnapshot, Routes } from '@angular/router';
import { Session } from './session-guard';
import { CARDIO } from './core/cardio';
import { dateIn } from './core/i18n';
import { Store } from './core/store';
import { TodayPage } from './features/today';

/** Where a page belongs in the menu, and whether the menu or the tabs are around it. */
export interface Place { readonly entry?: string; readonly side?: boolean; readonly tabs?: boolean }
const tab = (entry: string): Place => ({ entry, side: true, tabs: true });
const under = (entry: string): Place => ({ entry, side: true });

const signedIn = (_: ActivatedRouteSnapshot, to: RouterStateSnapshot) => inject(Session).allows(to.url);
const signedOut = () => inject(Session).asks();
/** Only one's own training can be changed. */
const own = () => (inject(Store).mine() ? true : inject(Router).parseUrl('/'));
/** Anything but a date leads back to `home`. */
const dated = (home: string) => (to: ActivatedRouteSnapshot) => (dateIn(to.params['date']) ? true : inject(Router).parseUrl(home));
const weekday = (to: ActivatedRouteSnapshot) => (/^[1-7]$/.test(to.params['weekday']) ? true : inject(Router).parseUrl('/plan'));
const machine = (to: ActivatedRouteSnapshot) => (CARDIO.some((m) => m.slug === to.params['slug']) ? true : inject(Router).parseUrl('/exercises'));

export const routes: Routes = [
  { path: 'sign-in', canActivate: [signedOut], loadComponent: async () => (await import('./features/auth')).SignInPage },
  {
    path: '',
    canActivateChild: [signedIn],
    children: [
      { path: '', data: tab('/'), component: TodayPage },
      { path: 'plan', data: tab('/plan'), loadComponent: async () => (await import('./features/plan')).PlanPage },
      { path: 'exercises', data: tab('/exercises'), loadComponent: async () => (await import('./features/exercises')).ExercisesPage },
      { path: 'journal', data: tab('/journal'), loadComponent: async () => (await import('./features/journal')).JournalPage },
      { path: 'progress', data: tab('/progress'), loadComponent: async () => (await import('./features/stats')).StatsPage },
      { path: 'log', canActivate: [own], loadComponent: async () => (await import('./features/log')).LogPage },
      { path: 'plan/new', canActivate: [own], loadComponent: async () => (await import('./features/onboarding')).OnboardingPage },
      { path: 'plan/day/:weekday', data: under('/plan'), canActivate: [own, weekday], loadComponent: async () => (await import('./features/plan-day')).PlanDayPage },
      { path: 'plan/:date', data: under('/plan'), canActivate: [dated('/plan')], loadComponent: async () => (await import('./features/session')).SessionPage },
      { path: 'exercise/:id', data: under('/exercises'), loadComponent: async () => (await import('./features/exercise')).ExercisePage },
      { path: 'cardio/:slug', data: under('/exercises'), canActivate: [machine], loadComponent: async () => (await import('./features/machine')).MachinePage },
      { path: 'workout/:date', data: under('/journal'), canActivate: [dated('/journal')], loadComponent: async () => (await import('./features/workout')).WorkoutPage },
      { path: 'profile', data: under('/profile'), loadComponent: async () => (await import('./features/profile')).ProfilePage },
      { path: 'profile/claude', data: under('/profile'), loadComponent: async () => (await import('./features/claude')).ClaudePage },
      { path: '**', loadComponent: async () => (await import('./features/not-found')).NotFoundPage },
    ],
  },
];
