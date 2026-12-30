import { Component, ElementRef, computed, inject, input, signal } from '@angular/core';
import { Router } from '@angular/router';
import { ApiError, messageOf } from '../core/api';
import { Auth } from '../core/auth';
import { t } from '../core/i18n';
import { Link, firstName, initialOf } from '../core/links';
import { Store } from '../core/store';
import { Overlay, Overlays } from './overlays';
import { Icon, Remark } from './parts';
import { View } from './view';

/** Somebody, by their initial. One's own is blue, a linked account's is yellow: one look tells whose training this is. */
@Component({ selector: 'p-avatar', template: `{{ initial() }}`, host: { 'aria-hidden': 'true', '[class.other]': 'other()', '[style.--size.px]': 'size()' } })
export class Avatar {
  readonly name = input<string | null>();
  readonly other = input(false);
  readonly size = input(40);
  protected readonly initial = computed(() => initialOf(this.name()));
}

@Component({
  imports: [Remark],
  template: `
    <h2 class="heading">{{ t('Link an account', 'Lier un compte') }}</h2>
    <p class="small ink2 mt8 mb16">{{ t('They receive your request in Palier. Once they accept, each of you can look at the training of the other, and change only your own.', "La personne reçoit votre demande dans Palier. Dès qu'elle accepte, chacun peut voir l'entraînement de l'autre, et ne modifie que le sien.") }}</p>
    <form (submit)="$event.preventDefault(); ask(email.value)">
      <label class="field"><input #email autofocus type="email" autocomplete="off" autocapitalize="none" required maxlength="256" placeholder=" " /><span>{{ t('Email of their account', 'Email de son compte') }}</span></label>
      @if (error()) {<p-remark>{{ error() }}</p-remark>}
      <div class="actions"><button type="button" class="btn text" (click)="close(null)">{{ t('Cancel', 'Annuler') }}</button><button class="btn" [disabled]="busy()">{{ t('Send', 'Envoyer') }}</button></div>
    </form>
  `,
})
class LinkDialog extends Overlay<Link> {
  private readonly store = inject(Store);
  protected readonly error = signal<string | null>(null);
  protected readonly busy = signal(false);

  protected async ask(email: string) {
    this.busy.set(true);
    this.error.set(null);
    try {
      this.close(await this.store.link(email.trim()));
    } catch (e) {
      // The site can be a few minutes ahead of the server.
      const early = e instanceof ApiError && e.status === 404 && !e.message.includes('email');
      this.error.set(early ? t('The server does not know this yet. Try again in a few minutes.', 'Le serveur ne connaît pas encore cette fonction. Réessayez dans quelques minutes.') : messageOf(e));
    }
    this.busy.set(false);
  }
}

/** The linked accounts and the requests, with what can be done about each. */
@Component({
  selector: 'p-links',
  imports: [Avatar, Icon],
  template: `
    @for (l of shown(); track l.id) {
      <div class="line"><p-avatar [name]="l.name" [other]="true" />
        <div class="grow"><p class="strong clip">{{ l.name }}</p><p class="small ink2 clip">{{ l.status === 'received' ? t('Wants to link', 'Demande de lien') : l.status === 'sent' ? t('Waiting for their answer', 'En attente de sa réponse') : l.email }}</p></div>
        @if (l.status === 'received') {<button type="button" class="btn small-btn" [disabled]="busy()" (click)="accept(l)">{{ t('Accept', 'Accepter') }}</button>}
        <button type="button" class="icon-btn" [disabled]="busy()" (click)="remove(l)" [attr.aria-label]="undo(l)" [title]="undo(l)"><p-icon name="close" [size]="20" /></button>
      </div>
    }
    <button type="button" class="line tap" (click)="ask()"><span class="ring"><p-icon name="add" [size]="20" /></span><span class="grow strong">{{ t('Link an account', 'Lier un compte') }}</span></button>
  `,
  styles: `
    .small-btn { padding: 6px 12px; }
    .ring { display: grid; place-items: center; width: 40px; height: 40px; border-radius: 50%; background: var(--inset); color: var(--ink2); }
  `,
  host: { class: 'panel rows' },
})
export class Links extends View {
  /** Only what waits for an answer: the others are above. */
  readonly waiting = input(false);
  private readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  protected readonly busy = signal(false);
  protected readonly shown = computed(() => this.store.links().filter((l) => !this.waiting() || l.status !== 'linked'));

  protected undo(l: Link) {
    return l.status === 'linked' ? t(`Unlink ${l.name}`, `Délier ${l.name}`) : l.status === 'sent' ? t('Take the request back', 'Annuler la demande') : t(`Refuse ${l.name}`, `Refuser ${l.name}`);
  }
  protected async ask() {
    const link = await this.overlays.dialog(LinkDialog);
    if (link) this.overlays.toast(link.status === 'linked' ? this.done(link) : t(`Request sent to ${link.name}`, `Demande envoyée à ${link.name}`));
  }
  private done(l: Link) {
    return t(`Your account is linked to ${l.name}'s`, `Votre compte est lié à celui de ${l.name}`);
  }
  protected async accept(l: Link) {
    this.busy.set(true);
    if (await this.overlays.attempt(() => this.store.acceptLink(l))) this.overlays.toast(this.done(l));
    this.busy.set(false);
  }
  protected async remove(l: Link) {
    if (l.status === 'linked' && !(await this.overlays.confirm(t(`Unlink ${l.name}?`, `Délier ${l.name} ?`), t('Neither of you will see the training of the other any more.', "Aucun de vous deux ne verra plus l'entraînement de l'autre."), t('Unlink', 'Délier')))) return;
    this.busy.set(true);
    await this.overlays.attempt(() => this.store.removeLink(l));
    this.busy.set(false);
  }
}

/** Whose training to look at, and the way to one's settings. */
@Component({
  imports: [Avatar, Icon, Links],
  template: `
    <h2 class="heading mb12">{{ t('Profiles', 'Profils') }}</h2>
    <div class="panel rows on mb12">
      @for (p of store.people(); track p?.userId) {
        <button type="button" class="line tap" [attr.aria-pressed]="p?.userId === store.viewed()?.userId" (click)="go(p)"><p-avatar [name]="p ? p.name : me()" [other]="!!p" />
          <span class="grow"><span class="strong clip" style="display: block">{{ p ? p.name : me() }}</span><span class="small ink2">{{ p ? t('Read only', 'Lecture seule') : t('You', 'Vous') }}</span></span>
          @if (p?.userId === store.viewed()?.userId) {<p-icon name="check_circle" class="blue" />}
        </button>
      }
    </div>
    @if (store.linked().length) {<p class="small ink3 mb12">{{ t('Swiping the bar with the tabs switches too.', "Faire glisser la barre d'onglets change aussi de profil.") }}</p>}
    <p-links class="on mb12" [waiting]="true" />
    <button type="button" class="panel line tap on" (click)="settings()"><span class="ring"><p-icon name="settings" [size]="20" /></span><span class="grow strong">{{ t('My profile and settings', 'Mon profil et réglages') }}</span><p-icon name="chevron_right" class="ink3" /></button>
  `,
  styles: `
    .on { background: var(--floor); }
    .panel.line { display: flex; }
    .ring { display: grid; place-items: center; width: 40px; height: 40px; border-radius: 50%; background: var(--inset); color: var(--ink2); }
  `,
})
class PeopleSheet extends Overlay<void> {
  protected readonly store = inject(Store);
  private readonly user = inject(Auth).user;
  private readonly router = inject(Router);
  protected readonly me = computed(() => this.user()?.displayName ?? t('You', 'Vous'));

  protected go(who: Link | null) {
    this.close(null);
    this.store.view(who);
  }
  protected settings() {
    this.close(null);
    void this.router.navigateByUrl('/profile');
  }
}

/** Who is on screen, in the bar or the menu: touch it for the others. */
@Component({
  selector: 'button[pWho]',
  imports: [Avatar],
  template: `
    <span class="badge"><p-avatar [name]="name()" [other]="!!store.viewed()" [size]="size()" />@if (asking(); as n) {<b>{{ n }}</b>}</span>
    <span [class]="size() > 30 ? 'strong clip' : 'tiny clip'">{{ short() }}</span>
  `,
  host: { type: 'button', 'aria-haspopup': 'dialog', '[attr.aria-label]': 'label()', '[title]': 'label()', '(click)': 'open()' },
})
export class Who extends View {
  readonly size = input(26);
  protected readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  private readonly user = inject(Auth).user;
  protected readonly name = computed(() => this.store.viewed()?.name ?? this.user()?.displayName ?? '');
  protected readonly short = computed(() => firstName(this.name()) || t('You', 'Vous'));
  protected readonly asking = computed(() => this.store.links().filter((l) => l.status === 'received').length);
  protected readonly label = computed(() => t(`Profile of ${this.name()}. Switch`, `Profil de ${this.name()}. Changer`));

  protected open() {
    void this.overlays.sheet(PeopleSheet);
  }
}

/** Swiped sideways, goes to the next profile. The switcher does the same for whoever cannot swipe. */
@Component({
  selector: 'nav[pSwipeWho]',
  imports: [Avatar],
  template: `
    @if (next(); as n) {
      <div class="peek" [class.sure]="far()" [style.opacity]="along()" [style.transform]="'translateX(calc(-50% + ' + x() * 0.4 + 'px))'" aria-hidden="true"><p-avatar [name]="n.name" [other]="!n.me" [size]="28" /><span class="small-strong">{{ n.name }}</span></div>
    }
    <ng-content />
  `,
  styles: `
    :host { touch-action: pan-y; }
    .peek { position: absolute; bottom: calc(100% + 12px); left: 50%; z-index: 6; display: flex; align-items: center; gap: 10px; padding: 8px 16px 8px 8px; border-radius: 100px; background: var(--panel); box-shadow: 0 2px 12px rgb(0 0 0 / 0.25); white-space: nowrap; pointer-events: none; }
    .peek.sure { outline: 2px solid var(--blue); }
  `,
  host: {
    '(pointerdown)': 'down($event)',
    '(pointermove)': 'move($event)',
    '(pointerup)': 'up()',
    '(pointercancel)': 'drop()',
    '(dragstart)': '$event.preventDefault()',
  },
})
export class SwipeWho {
  private readonly store = inject(Store);
  private readonly user = inject(Auth).user;
  private readonly host: HTMLElement = inject(ElementRef).nativeElement;
  protected readonly x = signal(0);
  protected readonly far = computed(() => Math.abs(this.x()) > 70);
  protected readonly along = computed(() => Math.min(1, Math.abs(this.x()) / 60));
  private from: { x: number; y: number } | null = null;
  private swiped = false;

  /** To the left, the one after; to the right, the one before; round and round. */
  private readonly to = computed(() => {
    const all = this.store.people(), at = all.findIndex((p) => p?.userId === this.store.viewed()?.userId);
    return this.x() && all.length > 1 ? { who: all[(at + (this.x() < 0 ? 1 : -1) + all.length) % all.length] } : null;
  });
  protected readonly next = computed(() => {
    const to = this.to();
    return to && { me: !to.who, name: to.who?.name ?? this.user()?.displayName ?? '' };
  });

  constructor() {
    // The end of a swipe is not a touch on the tab under the finger.
    this.host.addEventListener('click', (e) => {
      if (!this.swiped) return;
      e.stopPropagation();
      e.preventDefault();
    }, true);
  }

  protected down(e: PointerEvent) {
    this.swiped = false;
    this.from = e.isPrimary && e.button === 0 && this.store.linked().length ? { x: e.clientX, y: e.clientY } : null;
  }
  protected move(e: PointerEvent) {
    if (!this.from || !e.isPrimary) return;
    const across = e.clientX - this.from.x;
    if (!this.swiped) {
      if (Math.abs(across) < 12) return;
      if (Math.abs(e.clientY - this.from.y) > Math.abs(across)) return void (this.from = null);
      this.host.setPointerCapture(e.pointerId);
      this.swiped = true;
    }
    const was = this.far();
    this.x.set(across);
    if (!was && this.far()) navigator.vibrate?.(10);
  }
  protected up() {
    const to = this.far() ? this.to() : null;
    this.drop();
    setTimeout(() => (this.swiped = false)); // the touch that ends it comes first
    if (to) this.store.view(to.who);
  }
  protected drop() {
    this.from = null;
    this.x.set(0);
  }
}
