import { Injectable, computed, effect, inject, signal, untracked } from '@angular/core';
import { Actor, OwnFigure, anatomy, man, woman } from '../moves/actor';
import type { Say } from '../moves/move';
import { Auth } from './auth';
import { kept } from './i18n';

/** Who can show the movements. */
export const CASTS = ['man', 'woman', 'anatomy', 'own'] as const;
export type Cast = (typeof CASTS)[number];

/** Where the small pictures are, in assets/moves, and the face, in assets/figure. A figure the user brought has none: the grey figure is on them. */
export const castFolder: Record<Cast, string> = { man: 'man/', woman: 'woman/', anatomy: '', own: '' };
export const castLabel: Record<Cast, Say> = { man: ['Man', 'Homme'], woman: ['Woman', 'Femme'], anatomy: ['Anatomy', 'Anatomie'], own: ['Mine', 'Le mien'] };

const key = 'palier.performer', ownKey = 'palier.ownFigure';

/**
 * Who shows the movements: a man, a woman, the grey figure or a figure the user brought.
 * The choice is kept on this device. The user's figure is kept in their account: it comes along to every device where they
 * sign in, and nobody else gets it.
 */
@Injectable({ providedIn: 'root' })
export class Performer {
  private readonly auth = inject(Auth);

  // There used to be an anime fighter, whose place a figure of one's own took.
  private readonly chosen = signal<Cast>(kept.read(key) === 'anime' ? 'own' : (CASTS.find((c) => c === kept.read(key)) ?? 'man'));
  readonly own = signal(OwnFigure.known(kept.read(ownKey)));

  /** Whoever chose a figure of their own sees the man for as long as it is not there. */
  readonly cast = computed<Cast>(() => (this.chosen() === 'own' && !this.own() ? 'man' : this.chosen()));
  /** Everybody there is to choose from. */
  readonly casts = computed(() => CASTS.filter((c) => c !== 'own' || this.own()));

  /** Who is on stage now. */
  readonly actor = computed<Actor>(() => ({ man, woman, anatomy, own: this.own()! })[this.cast()]);

  /** Bringing, fetching and removing a figure touch the same file, so they wait for each other. */
  private last: Promise<unknown> = Promise.resolve();

  constructor() {
    // From now on, this device has the figure of whoever is signed in.
    effect(() => {
      const ready = this.auth.ready(), user = this.auth.user();
      this.auth.offline();
      if (ready) untracked(() => (user?.figure ?? null) !== (this.own()?.version ?? null) && void this.inTurn(() => this.fetch()).catch(() => {}));
    });
  }

  set(cast: Cast) {
    this.chosen.set(cast);
    kept.write(key, cast);
  }

  /** Whoever was chosen cannot come, perhaps for want of a connection: the grey figure stands in until the next start. */
  standIn() {
    this.chosen.set('anatomy');
  }

  /**
   * Puts a figure from a file into the account and on stage. Throws `NotAFigure` if the file is something else and an
   * ApiError if the server cannot take it, and then changes nothing.
   */
  bring(file: Uint8Array) {
    return this.inTurn(async () => {
      const figure = await OwnFigure.check(file);
      await this.take(figure, file, await this.auth.keepFigure(file));
      this.set('own');
    });
  }

  /** Removes the user's figure from the account, and so from all their devices; the man is back. */
  dismiss() {
    return this.inTurn(async () => {
      await this.auth.dropFigure();
      await this.forget();
    });
  }

  /** The browser cleared the file of `gone` away. The account still has it; if that is out of reach, the man stands in for now. */
  recover(gone: OwnFigure) {
    return this.inTurn(async () => {
      if (this.own() !== gone) return;
      await this.forget();
      await this.fetch();
    });
  }

  /** Brings this device in line with the account. */
  private async fetch() {
    const user = this.auth.user(), version = user?.figure ?? null;
    // Signed in, but without a connection: what is here stays.
    if ((!user && this.auth.signedIn()) || version === (this.own()?.version ?? null)) return;
    if (!version) return this.forget();
    try {
      const file = await this.auth.figure();
      await this.take(await OwnFigure.check(file), file, version);
      // Where nobody has chosen yet, it goes on stage at once.
      if (!kept.read(key)) this.set('own');
    } catch (e) {
      console.warn('The figure did not come along', e); // the next start tries again
    }
  }

  private async take(figure: OwnFigure, file: Uint8Array, version: string) {
    figure.version = version;
    try {
      await figure.keep(file);
      kept.write(ownKey, figure.about);
    } catch (e) {
      // No room, or a private window: it is in memory now, and the next start fetches it again.
      console.warn('Not kept on this device', e);
    }
    this.own.set(figure);
  }

  private async forget() {
    this.own.set(null);
    kept.remove(ownKey);
    await OwnFigure.forget().catch(() => {});
  }

  private inTurn<T>(work: () => Promise<T>) {
    const mine = this.last.then(work);
    this.last = mine.catch(() => {});
    return mine;
  }
}
