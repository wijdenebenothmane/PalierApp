import { Injectable, computed, inject, signal } from '@angular/core';
import { Api, ApiError } from './api';
import { kept, lang, setLang } from './i18n';
import { Json, User } from './models';

const tokenKey = 'palier.refresh';

/** Who is signed in, and their preferences. */
@Injectable({ providedIn: 'root' })
export class Auth {
  private readonly api = inject(Api);

  readonly user = signal<User | null>(null);
  readonly ready = signal(false);

  /** The session exists but the server did not answer: cached data can still be shown. */
  readonly offline = signal(false);

  /** The account was created a moment ago: its questions come first. */
  readonly isNew = signal(false);
  readonly signedIn = computed(() => this.user() !== null || this.offline());
  private refreshToken: string | null = null;

  constructor() {
    this.api.onRefresh = () => this.refresh();
  }

  async restore() {
    this.refreshToken = kept.read(tokenKey);
    if (this.refreshToken) await this.loadUser();
    this.ready.set(true);
  }

  private async loadUser() {
    try {
      if (!this.api.accessToken && !(await this.refresh())) return;
      this.apply(await this.api.get('/api/me'));
      this.offline.set(false);
    } catch (e) {
      if (!(e instanceof ApiError)) throw e;
      this.offline.set(e.offline);
    }
  }

  /** Called again when the connection may be back. */
  async retry() {
    if (this.offline()) await this.loadUser();
  }

  signIn(email: string, password: string) {
    return this.open('/api/auth/login', { email, password });
  }

  async register(displayName: string, email: string, password: string) {
    const timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone;
    this.isNew.set(true);
    try {
      await this.open('/api/auth/register', { displayName, email, password, language: lang(), ...(timeZone ? { timeZone } : {}) });
    } catch (e) {
      this.isNew.set(false);
      throw e;
    }
  }

  private async open(path: string, body: Json) {
    this.api.accessToken = null;
    this.store(await this.api.post(path, body));
    this.offline.set(false);
  }

  private async refresh(): Promise<string | null> {
    // Another tab may have renewed the session since: always start from the latest token.
    const token = (this.refreshToken = kept.read(tokenKey) ?? this.refreshToken);
    if (!token) return null;
    try {
      this.api.accessToken = null;
      this.store(await this.api.post('/api/auth/refresh', { refreshToken: token }));
      return this.api.accessToken;
    } catch (e) {
      // Only a refusal ends the session; a dead connection must not sign anyone out.
      if (!(e instanceof ApiError) || e.offline) throw e;
      if (e.status === 401) this.clear();
      return null;
    }
  }

  async update(changes: Json) {
    if (changes['language']) setLang(changes['language']);
    this.apply(await this.api.put('/api/me', changes));
  }

  /** The file of the 3D figure they brought. The server gives it to nobody else. */
  figure(): Promise<Uint8Array> {
    return this.api.get('/api/me/figure');
  }

  /** Puts it in the place of the one before, and says what `user.figure` is now. */
  async keepFigure(file: Uint8Array) {
    this.apply(await this.api.put('/api/me/figure', file));
    return this.user()!.figure!;
  }

  async dropFigure() {
    this.apply(await this.api.delete('/api/me/figure'));
  }

  async changePassword(currentPassword: string, newPassword: string) {
    const { email } = this.user()!;
    await this.api.post('/api/auth/change-password', { currentPassword, newPassword });
    // Every session was closed, this one included.
    await this.signIn(email, newPassword);
  }

  async signOut() {
    try {
      if (this.refreshToken) await this.api.post('/api/auth/logout', { refreshToken: this.refreshToken });
    } catch {
      // The session here ends all the same.
    }
    this.clear();
  }

  private store(response: Json) {
    this.api.accessToken = response['accessToken'];
    this.refreshToken = response['refreshToken'];
    this.apply(response['user']);
    kept.write(tokenKey, this.refreshToken!);
  }

  private apply(user: User) {
    this.user.set(user);
    setLang(user.language);
  }

  private clear() {
    this.api.accessToken = this.refreshToken = null;
    kept.remove(tokenKey);
    this.offline.set(false);
    this.user.set(null);
  }
}
