import { provideBrowserGlobalErrorListeners } from '@angular/core';
import { bootstrapApplication } from '@angular/platform-browser';
import { RouteReuseStrategy, provideRouter, withComponentInputBinding, withInMemoryScrolling, withRouterConfig, withViewTransitions } from '@angular/router';
import { App, placeOf } from './app/app';
import { routes } from './app/app.routes';
import { KeepPages } from './app/ui/nav';

bootstrapApplication(App, {
  providers: [
    provideBrowserGlobalErrorListeners(),
    provideRouter(
      routes,
      withComponentInputBinding(),
      withInMemoryScrolling({ scrollPositionRestoration: 'enabled' }),
      withRouterConfig({ canceledNavigationResolution: 'computed' }),
      // Going from tab to tab is instant.
      withViewTransitions({ skipInitialTransition: true, onViewTransitionCreated: ({ transition, from, to }) => void (placeOf(from).tabs && placeOf(to).tabs && transition.skipTransition()) }),
    ),
    { provide: RouteReuseStrategy, useExisting: KeepPages },
  ],
}).catch((e) => console.error(e));
