import { Injectable, signal } from '@angular/core';

/** Another account: linked, asked by us and not answered yet, or asking us. */
export interface Link {
  readonly id: string;
  readonly userId: string;
  readonly name: string;
  readonly email: string;
  readonly status: 'linked' | 'sent' | 'received';
}

export const initialOf = (name: string | null | undefined) => [...(name ?? '')][0]?.toUpperCase() ?? '?';
export const firstName = (name: string) => name.trim().split(/\s+/)[0];

/** Whose training is on screen. Null is one's own, the only one that can be changed. */
@Injectable({ providedIn: 'root' })
export class Viewing {
  readonly who = signal<Link | null>(null);
}
