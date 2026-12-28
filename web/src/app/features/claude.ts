import { Component, computed, inject, signal } from '@angular/core';
import { Api, messageOf } from '../core/api';
import { t, today } from '../core/i18n';
import { ApiKey, readApiKey } from '../core/models';
import { Overlays } from '../ui/overlays';
import { Copy, Icon, Page, Remark, Section } from '../ui/parts';
import { View } from '../ui/view';

/** Creates the key Claude uses, and says exactly where to paste it. */
@Component({ selector: 'p-claude', imports: [Copy, Icon, Page, Remark, Section], templateUrl: './claude.html' })
export class ClaudePage extends View {
  private readonly api = inject(Api);
  private readonly overlays = inject(Overlays);
  protected readonly now = today();
  protected readonly url = `${(window as { palierApi?: string }).palierApi || location.origin}/mcp`;
  protected readonly keys = signal<readonly ApiKey[]>([]);
  protected readonly secret = signal<string | null>(null);
  protected readonly key = computed(() => this.secret() ?? t('<your key>', '<votre clé>'));
  protected readonly error = signal<string | null>(null);
  protected readonly busy = signal(false);

  constructor() {
    super();
    void this.load();
  }

  private async load() {
    try {
      this.keys.set((await this.api.get('/api/api-keys')).map(readApiKey));
      this.error.set(null);
    } catch (e) {
      this.error.set(messageOf(e));
    }
  }

  protected async create() {
    this.busy.set(true);
    await this.overlays.attempt(async () => {
      this.secret.set((await this.api.post('/api/api-keys', { name: 'Claude' })).secret);
      await this.load();
    });
    this.busy.set(false);
  }

  protected async revoke(key: ApiKey) {
    const sure = await this.overlays.confirm(t('Remove this key?', 'Retirer cette clé ?'), t('Claude will no longer be able to log workouts with it.', 'Claude ne pourra plus noter de séances avec elle.'), t('Remove', 'Retirer'));
    if (sure) await this.overlays.attempt(async () => {
      await this.api.delete(`/api/api-keys/${key.id}`);
      await this.load();
    });
  }
}
