import { Injectable, effect, inject, untracked } from '@angular/core';
import { Router } from '@angular/router';
import { Auth } from './core/auth';
import { KeepPages } from './ui/nav';

/** Who may see what: everything but the way in is for people who are signed in. */
@Injectable({ providedIn: 'root' })
export class Session {
  private readonly auth = inject(Auth);
  private readonly router = inject(Router);
  private readonly pages = inject(KeepPages);
  private readonly restored = this.auth.restore();
  /** The page somebody asked for before they were signed in. */
  private wanted: string | null = null;

  constructor() {
    // Signing in and out leads on by itself.
    effect(() => {
      const signedIn = this.auth.signedIn();
      if (!this.auth.ready()) return;
      untracked(() => {
        const here = this.router.url.split('?')[0] === '/sign-in';
        if (!this.router.navigated || here !== signedIn) return;
        if (!signedIn) this.pages.forget();
        void this.router.navigateByUrl(signedIn ? this.first() : '/sign-in', { replaceUrl: true });
      });
    });
  }

  private first() {
    const to = this.auth.isNew() ? '/plan/new?welcome=1' : (this.wanted ?? '/');
    this.auth.isNew.set(false);
    this.wanted = null;
    return to;
  }

  async allows(url: string) {
    await this.restored;
    if (this.auth.signedIn()) return true;
    this.wanted = url;
    return this.router.parseUrl('/sign-in');
  }

  async asks() {
    await this.restored;
    return this.auth.signedIn() ? this.router.parseUrl('/') : true;
  }
}
