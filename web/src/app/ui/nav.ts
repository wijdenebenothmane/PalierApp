import { Injectable, Injector, inject } from '@angular/core';
import { ActivatedRouteSnapshot, BaseRouteReuseStrategy, DetachedRouteHandle, Router, destroyDetachedRouteHandle } from '@angular/router';
import { Location } from '@angular/common';

/** How deep in the browser's history this page is: the router counts, see `canceledNavigationResolution` in app.config.ts. */
const depth = () => (history.state as { ɵrouterPageId?: number } | null)?.ɵrouterPageId ?? 0;

@Injectable({ providedIn: 'root' })
export class Nav {
  private readonly router = inject(Router);
  private readonly location = inject(Location);

  /** Opened from a notification or a link there is nothing to go back to: then to `home`. */
  back(home = '/') {
    if (depth() > 0) this.location.back();
    else void this.router.navigateByUrl(home, { replaceUrl: true });
  }
}

interface Kept { route: ActivatedRouteSnapshot['routeConfig']; path: string; handle: DetachedRouteHandle }
const pathOf = (r: ActivatedRouteSnapshot) => r.pathFromRoot.flatMap((x) => x.url.map((u) => u.path)).join('/');

/**
 * A page left for another stays as it is until one comes back to it: a workout half entered, the rest being counted down, a
 * search. Different addresses are different pages, even of one kind.
 */
@Injectable({ providedIn: 'root' })
export class KeepPages extends BaseRouteReuseStrategy {
  private readonly injector = inject(Injector);
  private readonly pages = new Map<number, Kept>();

  /** Asked for late: the router itself is made with this. */
  private get router() {
    return this.injector.get(Router);
  }

  override shouldReuseRoute(future: ActivatedRouteSnapshot, now: ActivatedRouteSnapshot) {
    return future.routeConfig === now.routeConfig && pathOf(future) === pathOf(now) && !(this.renewing && future.component);
  }

  override shouldDetach(route: ActivatedRouteSnapshot) {
    const going = this.router.currentNavigation();
    return !!route.component && going?.trigger === 'imperative' && !going.extras.replaceUrl;
  }

  override store(route: ActivatedRouteSnapshot, handle: DetachedRouteHandle | null) {
    if (!handle) return void this.pages.delete(depth()); // it is back on screen
    // The browser is already at the next page here.
    const at = depth() - 1;
    // Going on from here ends whatever lay ahead.
    for (const other of this.pages.keys()) if (other >= at || other < at - 5) this.drop(other);
    this.pages.set(at, { route: route.routeConfig, path: pathOf(route), handle });
  }

  private here(route: ActivatedRouteSnapshot) {
    if (this.router.currentNavigation()?.trigger !== 'popstate') return null;
    const kept = this.pages.get(depth());
    return kept && kept.route === route.routeConfig && kept.path === pathOf(route) ? kept : null;
  }
  override shouldAttach(route: ActivatedRouteSnapshot) {
    return this.here(route) !== null;
  }
  override retrieve(route: ActivatedRouteSnapshot) {
    return this.here(route)?.handle ?? null;
  }

  private renewing = false;
  /** Everything is somebody else's now: the page starts afresh, here or at `to`, and none from before comes back. */
  async renew(to: string | null) {
    this.forget();
    this.renewing = true;
    try {
      await this.router.navigateByUrl(to ?? this.router.url.split('?')[0], { onSameUrlNavigation: 'reload', replaceUrl: true });
    } finally {
      this.renewing = false;
    }
  }

  /** Somebody signed out: their pages go too. */
  forget() {
    for (const at of this.pages.keys()) this.drop(at);
  }
  private drop(at: number) {
    destroyDetachedRouteHandle(this.pages.get(at)!.handle);
    this.pages.delete(at);
  }
}
