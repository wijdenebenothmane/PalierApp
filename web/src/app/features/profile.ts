import { Component, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Api, ApiError } from '../core/api';
import { Auth } from '../core/auth';
import { t } from '../core/i18n';
import type { Json } from '../core/models';
import { Performer } from '../core/performer';
import { ReminderState, Reminders } from '../core/reminders';
import { Store } from '../core/store';
import { NotAFigure } from '../moves/actor';
import { CastPicker } from '../ui/exercise';
import { Overlay, Overlays } from '../ui/overlays';
import { Icon, Loading, Page, Section, Segments, Spinner, Stepper } from '../ui/parts';
import { Links } from '../ui/people';
import { View } from '../ui/view';

@Component({
  template: `
    <h2 class="heading mb16">{{ t('Change password', 'Changer de mot de passe') }}</h2>
    <form (submit)="$event.preventDefault(); close({ now: now.value, next: next.value })">
      <label class="field mb12"><input #now autofocus type="password" autocomplete="current-password" placeholder=" " /><span>{{ t('Current password', 'Mot de passe actuel') }}</span></label>
      <label class="field"><input #next type="password" autocomplete="new-password" placeholder=" " /><span>{{ t('New password', 'Nouveau mot de passe') }}</span></label>
      <div class="actions"><button type="button" class="btn text" (click)="close(null)">{{ t('Cancel', 'Annuler') }}</button><button class="btn">{{ t('Change', 'Changer') }}</button></div>
    </form>
  `,
})
class PasswordDialog extends Overlay<{ now: string; next: string }> {}

@Component({ selector: 'p-profile', imports: [CastPicker, Icon, Links, Loading, Page, RouterLink, Section, Segments, Spinner, Stepper], templateUrl: './profile.html' })
export class ProfilePage extends View {
  protected readonly auth = inject(Auth);
  protected readonly store = inject(Store);
  protected readonly performer = inject(Performer);
  private readonly api = inject(Api);
  private readonly overlays = inject(Overlays);
  private readonly pushes = inject(Reminders);
  protected readonly user = this.auth.user;
  protected readonly round = Math.round;
  protected readonly languages = [{ value: 'en', label: 'English' }, { value: 'fr', label: 'Français' }];
  protected readonly state = signal<ReminderState | null>(null);
  protected readonly busy = signal(false);
  protected readonly fetching = signal(false);

  constructor() {
    super();
    void this.pushes.state().then((s) => this.state.set(s));
  }

  protected readonly about = computed(() => {
    switch (this.state()) {
      case 'blocked':
        return t('Blocked. Allow notifications for Palier in your settings, then come back.', 'Bloqués. Autorisez les notifications de Palier dans vos réglages, puis revenez.');
      case 'unavailable':
        return t('Not available on this device or server.', 'Pas disponible sur cet appareil ou ce serveur.');
      case 'needsInstall':
        return t('On iPhone: Share, then "Add to Home Screen", and open Palier from there.', "Sur iPhone : Partager, puis « Sur l'écran d'accueil », et ouvrez Palier de là.");
      default:
        return t('A notification on this device', 'Une notification sur cet appareil');
    }
  });

  /** Whom the model is by, as its licence asks. */
  protected readonly credit = computed(() => {
    const own = this.performer.own();
    if (!own) return t('Shows the exercises in the 3D guide on all your devices. Choose a .palier file: nobody else will see it.', "Montre les exercices dans le guide 3D sur tous vos appareils. Choisissez un fichier .palier : personne d'autre ne le verra.");
    const by = [own.name, own.author && t(`by ${own.author}`, `par ${own.author}`), own.licence].filter(Boolean).join(', ');
    return `${by}. ${t('Adapted for this app. Nobody else sees it.', "Adapté pour cette app. Personne d'autre ne le voit.")}`;
  });

  protected async update(changes: Json) {
    await this.overlays.attempt(async () => {
      await this.auth.update(changes);
      await this.store.refresh();
    });
  }

  protected async reminders(toggle: HTMLInputElement) {
    this.busy.set(true);
    try {
      if (toggle.checked) {
        this.state.set(await this.pushes.enable());
        if (this.state() === 'on') await this.update({ notificationsEnabled: true });
      } else {
        await this.pushes.disable();
        this.state.set('off');
        await this.store.refresh();
      }
    } catch (e) {
      console.warn(e);
      this.overlays.toast(e instanceof ApiError ? e.message : t('Notifications could not be turned on.', "Impossible d'activer les notifications."));
    } finally {
      this.busy.set(false);
      toggle.checked = this.state() === 'on';
    }
  }

  protected async password() {
    const typed = await this.overlays.dialog(PasswordDialog);
    if (typed && (await this.overlays.attempt(() => this.auth.changePassword(typed.now, typed.next)))) this.overlays.toast(t('Password changed', 'Mot de passe changé'));
  }

  protected async copyAll() {
    await this.overlays.attempt(async () => {
      const text = this.api.get('/api/me/export.csv').then(String);
      // Safari only lets a page copy at the touch itself: it gets the promise of a text.
      if (typeof ClipboardItem === 'undefined') await navigator.clipboard.writeText(await text);
      else await navigator.clipboard.write([new ClipboardItem({ 'text/plain': text.then((s) => new Blob([s], { type: 'text/plain' })) })]);
      this.overlays.toast(t('Copied. Paste it into a spreadsheet.', 'Copié. Collez-le dans un tableur.'));
    });
  }

  /** Takes in a figure made from a 3D model of the user's own. */
  protected async bring(chooser: HTMLInputElement) {
    const file = chooser.files?.[0];
    chooser.value = '';
    if (!file) return;
    this.fetching.set(true);
    try {
      await this.performer.bring(new Uint8Array(await file.arrayBuffer()));
      this.overlays.toast(t('Your figure shows the exercises now.', 'Votre personnage montre maintenant les exercices.'));
    } catch (e) {
      console.warn('The figure was not taken in', e);
      this.overlays.toast(
        e instanceof ApiError ? e.message
          : e instanceof NotAFigure ? t('This is not a .palier figure, or the file is damaged.', "Ce n'est pas un personnage .palier, ou le fichier est abîmé.")
            : t('This file could not be read.', "Ce fichier n'a pas pu être lu."),
      );
    } finally {
      this.fetching.set(false);
    }
  }

  protected async dismiss() {
    const sure = await this.overlays.confirm(
      t('Remove your figure?', 'Retirer votre personnage ?'),
      t('Its file is deleted from your account and your devices, and the man takes over again.', "Son fichier est supprimé de votre compte et de vos appareils, et l'homme reprend sa place."),
      t('Remove', 'Retirer'),
    );
    if (!sure) return;
    this.fetching.set(true);
    await this.overlays.attempt(() => this.performer.dismiss());
    this.fetching.set(false);
  }
}
