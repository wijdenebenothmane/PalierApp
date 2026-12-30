import { Component, ElementRef, computed, inject, input, resource, signal, viewChild } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { ApiError, messageOf } from '../core/api';
import { Auth } from '../core/auth';
import { t } from '../core/i18n';
import { EQUIPMENT, Equipment, Exercise, MUSCLES, Muscle } from '../core/models';
import { smallPhoto } from '../core/photo';
import { Store } from '../core/store';
import { moves } from '../moves/moves';
import { StaircaseChart } from '../ui/charts';
import { ExercisePhoto, Statement } from '../ui/exercise';
import { Nav } from '../ui/nav';
import { Overlay, Overlays } from '../ui/overlays';
import { Empty, Icon, Loading, Menu, Page, Remark, Section, Segments, Spinner, Stepper, Tile } from '../ui/parts';
import { View } from '../ui/view';
import { Guide } from './guide';
import { pickExercise } from './picker';

@Component({
  selector: 'p-exercise',
  imports: [Empty, ExercisePhoto, Guide, Icon, Loading, Menu, Page, RouterLink, Section, Segments, Spinner, StaircaseChart, Statement, Tile],
  templateUrl: './exercise.html',
  styles: `.photo { height: 300px; border-radius: 16px; overflow: hidden; background: var(--panel); }`,
})
export class ExercisePage extends View {
  readonly id = input.required<string>();
  protected readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  private readonly router = inject(Router);
  private readonly nav = inject(Nav);
  private readonly file = viewChild.required<ElementRef<HTMLInputElement>>('file');
  protected readonly moves = moves;
  private readonly user = inject(Auth).user;
  protected readonly admin = computed(() => this.user()?.isAdmin ?? false);
  protected readonly max = signal(false);
  protected readonly sending = signal(false);

  private readonly page = resource({ params: () => this.id(), loader: ({ params }) => this.store.exercise(params) });
  protected readonly detail = computed(() => (this.page.hasValue() ? this.page.value() : null));
  protected readonly error = computed(() => (this.page.error() ? messageOf(this.page.error()!.cause ?? this.page.error()) : null));
  protected readonly sessions = computed(() => this.detail()!.sessions.slice(-30).reverse().map((s) => ({ ...s, assumed: s.sets.some((x) => x.isAssumed) })));
  protected readonly load = async () => void this.page.reload();

  protected readonly menu = computed(() => {
    const e = this.detail()!.exercise, one = (en: string, fr: string, run: () => unknown) => ({ label: t(en, fr), run });
    if (e.custom) return [one('Merge into another exercise', 'Fusionner dans un autre exercice', () => this.merge())];
    if (!this.admin() || !e.shared) return [];
    return [
      ...(e.picture ? [one('Change the photo', 'Changer la photo', () => this.file().nativeElement.click()), one('Remove the photo', 'Retirer la photo', () => this.dropPhoto())] : []),
      one('Remove for everybody', 'Retirer pour tout le monde', () => this.remove()),
    ];
  });

  protected async settings() {
    if (await this.overlays.sheet(SettingsSheet, { e: this.detail()!.exercise })) await this.load();
  }

  private async merge() {
    const from = this.detail()!.exercise, into = await pickExercise(this.overlays, t(`Merge "${from.name}" into`, `Fusionner « ${from.name} » dans`));
    if (!into || into.id === from.id) return;
    const sure = await this.overlays.confirm(
      t(`Merge into ${into.name}?`, `Fusionner dans ${into.name} ?`),
      t(`All its sets move to ${into.name}, and "${from.name}" is removed. This cannot be undone.`, `Toutes ses séries passent dans ${into.name}, et « ${from.name} » est supprimé. C'est définitif.`),
      t('Merge', 'Fusionner'),
    );
    if (sure && (await this.overlays.attempt(() => this.store.merge(from.id, into.id)))) await this.router.navigate(['/exercise', into.id], { replaceUrl: true });
  }

  /** Everybody sees the photo. It is made small here, before it leaves the device. */
  protected async addPhoto(chooser: HTMLInputElement) {
    const file = chooser.files?.[0];
    chooser.value = '';
    if (!file) return;
    this.sending.set(true);
    try {
      await this.store.setPhoto(this.id(), await smallPhoto(file));
      await this.load();
      this.overlays.toast(t('Everybody sees this photo now.', 'Tout le monde voit maintenant cette photo.'));
    } catch (e) {
      console.warn('The photo was not taken in', e);
      this.overlays.toast(e instanceof ApiError ? e.message : t('This photo could not be read. Try a JPEG or PNG.', "Cette photo n'a pas pu être lue. Essayez en JPEG ou PNG."));
    } finally {
      this.sending.set(false);
    }
  }

  private async dropPhoto() {
    const sure = await this.overlays.confirm(t('Remove this photo?', 'Retirer cette photo ?'), t('Nobody will see it any more.', 'Plus personne ne la verra.'), t('Remove', 'Retirer'));
    if (sure && (await this.overlays.attempt(() => this.store.setPhoto(this.id(), null)))) await this.load();
  }

  private async remove() {
    const e = this.detail()!.exercise;
    const sure = await this.overlays.confirm(
      t(`Remove ${e.name}?`, `Retirer ${e.name} ?`),
      t('It disappears for everybody. This only works while nobody has logged it.', "Il disparaît pour tout le monde. C'est possible tant que personne ne l'a noté."),
      t('Remove', 'Retirer'),
    );
    if (sure && (await this.overlays.attempt(() => this.store.removeExercise(e.id)))) this.nav.back('/exercises');
  }
}

@Component({
  imports: [Remark, Stepper],
  template: `
    <h2 class="heading mb8">{{ e().name }}</h2>
    @if (editable()) {
      @if (e().shared) {<p class="small ink2 mb16">{{ t('Name, muscle and equipment change for everybody. The rest is only yours.', 'Le nom, le muscle et le matériel changent pour tout le monde. Le reste ne concerne que vous.') }}</p>}
      <label class="field mt16"><input #name [value]="e().name" placeholder=" " (input)="set({ name: name.value })" /><span>{{ t('Name', 'Nom') }}</span></label>
      <label class="line" style="padding: 8px 0"><span class="strong grow">Muscle</span><select (change)="set({ muscle: $any($event.target).value })">@for (m of muscles; track m) {<option [value]="m" [selected]="m === now().muscle">{{ muscleLabel(m) }}</option>}</select></label>
      <label class="line" style="padding: 8px 0"><span class="strong grow">{{ t('Equipment', 'Matériel') }}</span><select (change)="set({ equipment: $any($event.target).value })">@for (m of equipment; track m) {<option [value]="m" [selected]="m === now().equipment">{{ equipmentLabel(m) }}</option>}</select></label>
    }
    @for (l of lines(); track l.title) {
      <div class="line" style="padding: 8px 0"><div class="grow"><p class="strong">{{ l.title }}</p><p class="small ink2">{{ l.hint }}</p></div><p-stepper [value]="l.value" [step]="l.step" [min]="l.min" [max]="l.max" [unit]="l.unit" [label]="l.title" (valueChange)="l.set($event)" /></div>
    }
    <label class="line" style="padding: 8px 0"><span class="strong grow">{{ t('Reminders', 'Rappels') }}</span><input type="checkbox" role="switch" class="switch" [checked]="!now().muted" (change)="set({ muted: !now().muted })" /></label>
    <label class="field mt16 mb12"><input #note maxlength="300" [value]="e().note ?? ''" [placeholder]="t('Seat 4, wide grip', 'Siège 4, prise large')" (input)="set({ note: note.value })" /><span>{{ t('Machine settings', 'Réglages de la machine') }}</span></label>
    <label class="field mt20"><input #words [value]="e().aliases.join(', ')" placeholder="long pull, tirage" (input)="set({ words: words.value })" /><span>{{ t('What you call it', "Comment vous l'appelez") }}</span><small>{{ t('Separated by commas. Used to understand what you say.', 'Séparé par des virgules. Sert à comprendre ce que vous dites.') }}</small></label>
    @if (error()) {<p-remark>{{ error() }}</p-remark>}
    <button class="btn mt20" style="width: 100%" [disabled]="saving()" (click)="save()">{{ t('Save', 'Enregistrer') }}</button>
  `,
})
class SettingsSheet extends Overlay<boolean> {
  readonly e = input.required<Exercise>();
  private readonly store = inject(Store);
  private readonly user = inject(Auth).user;
  protected readonly muscles = MUSCLES;
  protected readonly equipment = EQUIPMENT;
  protected readonly error = signal<string | null>(null);
  protected readonly saving = signal(false);

  /** Whether the exercise itself is theirs to change, and not only how they train it. */
  protected readonly editable = computed(() => this.e().custom || (this.e().shared && (this.user()?.isAdmin ?? false)));
  private readonly changes = signal<Partial<Settings>>({});
  protected readonly now = computed<Settings>(() => {
    const { name, muscle, equipment, repMin, repMax, stepKg, reviewDays, muted, note, aliases } = this.e();
    return { name, muscle, equipment, repMin, repMax, stepKg, reviewDays, muted, note: note ?? '', words: aliases.join(', '), ...this.changes() };
  });
  protected set(changes: Partial<Settings>) {
    this.changes.update((all) => ({ ...all, ...changes }));
  }

  protected readonly lines = computed(() => {
    const { repMin, repMax, stepKg, reviewDays } = this.now();
    return [
      { title: t('Lowest reps', 'Reps minimum'), hint: t('Below this, the weight stays', 'En dessous, le poids ne bouge pas'), value: repMin, step: 1, min: 1, max: 50, set: (v: number) => this.set({ repMin: Math.round(v), repMax: Math.max(repMax, Math.round(v)) }) },
      { title: t('Highest reps', 'Reps maximum'), hint: t('Reach it on every set to go heavier early', 'Atteintes à chaque série, vous montez plus tôt'), value: repMax, step: 1, min: 1, max: 100, set: (v: number) => this.set({ repMax: Math.round(v), repMin: Math.min(repMin, Math.round(v)) }) },
      { title: t('Step', 'Palier'), hint: t('Smallest jump on this equipment', 'Plus petit saut sur ce matériel'), value: stepKg, step: 0.25, min: 0.25, max: 50, unit: 'kg', set: (v: number) => this.set({ stepKg: v }) },
      { title: t('Review after', 'Bilan après'), hint: t('Time at one weight before the reminder', 'Temps au même poids avant le rappel'), value: reviewDays, step: 1, min: 3, max: 90, unit: t('days', 'jours'), set: (v: number) => this.set({ reviewDays: Math.round(v) }) },
    ];
  });

  protected async save() {
    const { name, muscle, equipment, words, note, ...rest } = this.now();
    this.saving.set(true);
    try {
      await this.store.updateExercise(this.e().id, { ...rest, note: note.trim(), aliases: words.split(',').map((w) => w.trim()).filter(Boolean), ...(this.editable() ? { name: name.trim(), muscle, equipment } : {}) });
      this.close(true);
    } catch (e) {
      this.error.set(messageOf(e));
      this.saving.set(false);
    }
  }
}
interface Settings { name: string; muscle: Muscle; equipment: Equipment; repMin: number; repMax: number; stepKg: number; reviewDays: number; muted: boolean; note: string; words: string }
