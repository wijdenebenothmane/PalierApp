import { Injectable, inject } from '@angular/core';
import { lang, t } from './i18n';
import { Viewing } from './links';

/** The address of the server when it is not the one this page came from: `window.palierApi`, see index.html. */
const base = (window as { palierApi?: string }).palierApi ?? '';

export class ApiError extends Error {
  constructor(message: string, readonly status = 0) {
    super(message);
  }

  /** The server could not be reached, as opposed to having refused the request. */
  get offline() {
    return this.status === 0;
  }
}

/** What to tell somebody about anything that failed. */
export const messageOf = (e: unknown) => (e instanceof ApiError ? e.message : t('Something went wrong.', 'Une erreur est survenue.'));

const file = 'application/octet-stream';

/** What a linked account may look at. Everything else is always about whoever is signed in. */
const training = /^\/api\/(board|stats|workouts|plan|exercises|cardio)\b/;

/** JSON over HTTP, or a file as bytes, with the session attached. Concurrent 401s share a single token refresh. */
@Injectable({ providedIn: 'root' })
export class Api {
  private readonly viewing = inject(Viewing);
  accessToken: string | null = null;
  onRefresh?: () => Promise<string | null>;
  private refreshing: Promise<string | null> | null = null;

  get = (path: string) => this.send('GET', path);
  post = (path: string, body: unknown = {}) => this.send('POST', path, body);
  put = (path: string, body: unknown) => this.send('PUT', path, body);
  delete = (path: string) => this.send('DELETE', path);

  private async send(method: string, path: string, body?: unknown, whose = training.test(path) ? this.viewing.who() : null, retried = false): Promise<any> {
    // The server would refuse as well. Said here, it never lands on one's own account by mistake.
    if (whose && method !== 'GET') throw new ApiError(t(`Only ${whose.name} can change their profile.`, `${whose.name} est la seule personne à pouvoir modifier son profil.`), 403);
    const headers: Record<string, string> = { 'Accept-Language': lang() };
    if (this.accessToken) headers['Authorization'] = `Bearer ${this.accessToken}`;
    if (whose) headers['X-Profile'] = whose.userId;
    if (body !== undefined) headers['Content-Type'] = body instanceof Uint8Array ? file : 'application/json';

    let status: number, kind: string, bytes: ArrayBuffer;
    try {
      // Generous: a free host can take the best part of a minute to wake up.
      const response = await fetch(base + path, {
        method,
        headers,
        body: body === undefined ? undefined : body instanceof Uint8Array ? (body as Uint8Array<ArrayBuffer>) : JSON.stringify(body),
        signal: AbortSignal.timeout(70_000),
      });
      status = response.status;
      kind = response.headers.get('content-type') ?? '';
      bytes = await response.arrayBuffer();
    } catch {
      throw unreachable();
    }

    if (status === 401 && !retried && this.onRefresh && !path.startsWith('/api/auth/')) {
      this.refreshing ??= this.onRefresh().finally(() => (this.refreshing = null));
      if (await this.refreshing) return this.send(method, path, body, whose, true);
    }
    if (status < 300 && kind.includes(file)) return new Uint8Array(bytes);
    const text = new TextDecoder().decode(bytes);
    // A relay in front of a sleeping server answers in its place.
    if (status >= 502 && status <= 504 && !kind.includes('json')) throw unreachable();
    if (status >= 300) throw new ApiError(explain(status, text), status);
    if (!text) return null;
    return kind.includes('json') ? JSON.parse(text) : text;
  }
}

const unreachable = () =>
  new ApiError(t('Cannot reach the server. It may be waking up: try again in a moment.', 'Serveur injoignable. Il est peut-être en train de démarrer : réessayez dans un instant.'));

function explain(status: number, text: string): string {
  if (status === 429) return t('Too many attempts. Wait a minute.', 'Trop de tentatives. Patientez une minute.');
  try {
    const body = JSON.parse(text);
    if (body.errors && Object.keys(body.errors).length) return Object.values(body.errors).flat().join(' ');
    const message = body.detail ?? body.title;
    if (typeof message === 'string') return message;
  } catch {
    // Not JSON: nothing a person could read.
  }
  return t('Something went wrong.', 'Une erreur est survenue.');
}
