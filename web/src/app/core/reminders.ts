import { Injectable, inject } from '@angular/core';
import { Api } from './api';

/**
 * on: allowed and set up on this device. blocked: refused in the browser settings, only the user can undo it there.
 * unavailable: this device or server cannot do it. needsInstall: iPhone browser, works once the app is on the Home Screen.
 */
export type ReminderState = 'on' | 'off' | 'blocked' | 'unavailable' | 'needsInstall';

/** "Time to go heavier" on this device, by Web Push: the server knows what Claude logged a minute ago, so the reminder is always up to date. */
@Injectable({ providedIn: 'root' })
export class Reminders {
  private readonly api = inject(Api);

  /** Opens a path when a notification is tapped. */
  onOpen?: (path: string) => void;

  constructor() {
    // Browsers hide service workers from pages served without HTTPS.
    if ('serviceWorker' in navigator) navigator.serviceWorker.addEventListener('message', (e) => typeof e.data?.open === 'string' && this.onOpen?.(e.data.open));
  }

  private get supported() {
    return 'PushManager' in window && 'Notification' in window && 'serviceWorker' in navigator;
  }

  private get iosBrowser() {
    const ua = navigator.userAgent, ios = /iPhone|iPad/.test(ua) || (ua.includes('Macintosh') && navigator.maxTouchPoints > 1);
    return ios && !matchMedia('(display-mode: standalone)').matches;
  }

  private async subscription() {
    return (await (await navigator.serviceWorker.getRegistration())?.pushManager.getSubscription()) ?? null;
  }

  async state(): Promise<ReminderState> {
    if (!this.supported) return this.iosBrowser ? 'needsInstall' : 'unavailable';
    if (Notification.permission === 'denied') return 'blocked';
    try {
      return (await this.subscription()) ? 'on' : 'off';
    } catch {
      return 'off';
    }
  }

  async enable(): Promise<ReminderState> {
    if (!this.supported) return this.state();
    const key = await this.api.get('/api/push/key');
    if (key.enabled !== true) return 'unavailable';
    if ((await Notification.requestPermission()) !== 'granted') return 'blocked';

    await navigator.serviceWorker.register('push-sw.js');
    const registration = await navigator.serviceWorker.ready;
    const { endpoint, keys } = (await registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key.publicKey })).toJSON();
    await this.api.post('/api/push/subscribe', { endpoint, p256dh: keys!['p256dh'], auth: keys!['auth'] });
    await this.api.post('/api/push/test');
    return 'on';
  }

  async disable() {
    const subscription = await this.subscription();
    if (!subscription) return;
    await this.api.post('/api/push/unsubscribe', { endpoint: subscription.endpoint });
    await subscription.unsubscribe();
  }

  /** Signing out: this browser must stop receiving someone else's reminders. */
  async clear() {
    try {
      await (await this.subscription())?.unsubscribe();
    } catch {
      // There was none.
    }
  }
}
