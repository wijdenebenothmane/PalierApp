import { Component, DestroyRef, ElementRef, OnInit, computed, effect, inject, input, signal, untracked, viewChild } from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { messageOf } from '../core/api';
import { dateIn, lang, t, today } from '../core/i18n';
import { Equipment, LoggedExercise, Progression, SetEntry, editedSet, setJson } from '../core/models';
import { Store } from '../core/store';
import { CardioDay, swipes } from '../ui/cardio';
import { Thumb } from '../ui/exercise';
import { LoadVisual } from '../ui/load';
import { Nav } from '../ui/nav';
import { Overlays } from '../ui/overlays';
import { Empty, Icon, Page, Remark, Section, Spinner, Tile } from '../ui/parts';
import { SwipeRow } from '../ui/swipe';
import { View } from '../ui/view';
import { pickExercise } from './picker';
import { SetsEditor } from './sets';

/** One exercise being logged, before it is saved. */
interface Draft {
  readonly key: number;
  readonly said: string;
  readonly id: string | null;
  readonly name: string;
  readonly equipment: Equipment;
  readonly step: number;
  readonly sets: readonly SetEntry[];
  readonly isNew: boolean;
  readonly similar: readonly { id: string; name: string }[];
  readonly assumptions: readonly string[];
  readonly warnings: readonly string[];
  readonly suggestedReps: number | null;
}
let keys = 0;
const usual = { said: '', isNew: false, similar: [], assumptions: [], warnings: [], suggestedReps: null };

/** What browsers offer under two names, and TypeScript under none. */
interface Recognition {
  lang: string;
  interimResults: boolean;
  onresult: (e: { results: ArrayLike<ArrayLike<{ transcript: string }>> }) => void;
  onend: () => void;
  onerror: (e: { error: string }) => void;
  start(): void;
  stop(): void;
  abort(): void;
}

@Component({
  selector: 'p-log',
  imports: [CardioDay, Empty, Icon, LoadVisual, Page, Remark, RouterLink, Section, SetsEditor, Spinner, SwipeRow, Thumb, Tile],
  templateUrl: './log.html',
  styles: `
    .content { flex: 1; width: 100%; max-width: 720px; margin: 0 auto; padding: 8px 20px 20px; }
    .composer > div { max-width: 688px; margin: 0 auto; }
    .composer > div > .btn { width: 100%; }
    .composer textarea { field-sizing: content; max-height: 8.6em; }
    .mic { display: grid; place-items: center; width: 50px; height: 50px; border-radius: 10px; background: var(--inset); }
    .mic.on { background: var(--red); color: var(--panel); }
    .date { position: relative; font-size: 14px; }
    .date input { position: absolute; inset: 0; opacity: 0; cursor: pointer; }
  `,
})
export class LogPage extends View implements OnInit {
  /** Exercise id to begin with, from "Log it". */
  readonly exercise = input<string>();
  /** The day to begin with, from the journal. */
  readonly on = input<string>();
  private readonly store = inject(Store);
  private readonly overlays = inject(Overlays);
  private readonly nav = inject(Nav);
  private readonly router = inject(Router);
  private readonly field = viewChild<ElementRef<HTMLTextAreaElement>>('field');

  protected readonly swipes = swipes;
  protected readonly now = today();
  protected readonly date = signal(this.now);
  protected readonly text = signal('');
  protected readonly drafts = signal<readonly Draft[]>([]);
  protected readonly reading = signal(false);
  protected readonly saving = signal(false);
  protected readonly listening = signal(false);
  protected readonly error = signal<string | null>(null);

  protected readonly planned = computed(() => {
    const board = this.store.board(), taken = new Set(this.drafts().map((d) => d.id));
    return board ? [...board.due, ...board.building].filter((p) => !taken.has(p.exerciseId)).slice(0, 10) : [];
  });

  /** After saving: what was beaten, and what to do next time. */
  protected readonly result = signal<readonly LoggedExercise[] | null>(null);
  protected readonly records = computed(() => this.result()!.reduce((a, e) => a + e.records.length, 0));
  protected readonly star = computed(() => this.result()!.find((e) => e.records.length && e.next));

  constructor() {
    super();
    // Opened from a link, the board may still be loading.
    let started = false;
    effect(() => {
      if (started || !this.store.board()) return;
      started = true;
      const p = this.store.progressionOf(this.exercise());
      if (p) untracked(() => this.addPlanned(p));
      else setTimeout(() => this.field()?.nativeElement.focus());
    });
    inject(DestroyRef).onDestroy(() => this.speech?.abort());
  }

  ngOnInit() {
    this.pickDate(this.on() ?? '');
  }

  protected addPlanned(p: Progression) {
    const set = { weightKg: p.nextWeightKg, reps: p.action === 'addReps' ? p.targetRepsMin : p.expectedReps };
    this.drafts.update((all) => [...all, { ...usual, key: keys++, id: p.exerciseId, name: p.name, equipment: p.equipment, step: p.stepKg, sets: Array.from({ length: p.sets }, () => ({ ...set })) }]);
  }
  private put(d: Draft, by: Partial<Draft>) {
    this.drafts.update((all) => all.map((x) => (x.key === d.key ? { ...x, ...by } : x)));
  }
  protected drop(d: Draft) {
    const at = this.drafts().indexOf(d);
    this.drafts.update((all) => all.filter((x) => x.key !== d.key));
    this.overlays.toast(t(`${d.name} removed`, `${d.name} : retiré`), { label: t('Undo', 'Annuler'), run: () => this.drafts.update((all) => all.toSpliced(at, 0, d)) });
  }
  protected edit(d: Draft, sets: readonly SetEntry[]) {
    this.put(d, { sets, warnings: [], suggestedReps: null, assumptions: sets.some((s) => s.isAssumed) ? d.assumptions : [] });
  }
  protected setReps(d: Draft, reps: number) {
    this.put(d, { sets: d.sets.map((s) => (s.isWarmup ? s : editedSet(s, { reps }))), warnings: [], suggestedReps: null });
  }
  protected remark(d: Draft) {
    if (d.isNew) return t('New exercise. Tap if it is one you already do.', "Nouvel exercice. Touchez s'il existe déjà.");
    if (d.said && d.said.toLowerCase() !== d.name.toLowerCase()) return t(`You said "${d.said}"`, `Vous avez dit « ${d.said} »`);
    return t('Tap to change', 'Toucher pour changer');
  }

  protected async change(d: Draft) {
    const said = d.said || d.name, e = await pickExercise(this.overlays, t(`Which exercise is "${said}"?`, `Quel exercice est « ${said} » ?`), d.similar.map((s) => s.id));
    if (e) this.put(d, { id: e.id, name: e.name, equipment: e.equipment, step: e.stepKg, isNew: false, warnings: [], assumptions: [] });
  }

  protected pickDate(value: string) {
    const date = dateIn(value);
    if (date && date <= this.now) this.date.set(date);
  }

  private speech: Recognition | null = null;
  protected listen() {
    if (this.listening()) return this.speech?.stop();
    const kinds = window as unknown as Record<string, (new () => Recognition) | undefined>, Kind = kinds['SpeechRecognition'] ?? kinds['webkitSpeechRecognition'];
    const unheard = () => this.error.set(t('The microphone is not available here. Type instead, or dictate to Claude.', "Le micro n'est pas disponible ici. Écrivez, ou dictez à Claude."));
    if (!Kind) return unheard();
    const speech = (this.speech = new Kind());
    let failed = false;
    speech.lang = lang() === 'fr' ? 'fr-FR' : 'en-US';
    speech.interimResults = true;
    speech.onresult = ({ results }) => this.text.set(Array.from(results, (r) => r[0].transcript).join(' '));
    speech.onerror = ({ error }) => {
      failed = true;
      if (error !== 'no-speech' && error !== 'aborted') unheard();
    };
    speech.onend = () => {
      this.listening.set(false);
      if (!failed) void this.read();
    };
    this.error.set(null);
    this.listening.set(true);
    try {
      speech.start();
    } catch {
      this.listening.set(false);
      unheard();
    }
  }

  protected async read() {
    const text = this.text().trim();
    if (!text || this.reading()) return;
    this.reading.set(true);
    this.error.set(null);
    try {
      const all = [...this.drafts()];
      const read = await this.store.preview(text, this.date());
      for (const { exercise: e, said, isNew, similar, sets, assumptions, warnings, suggestedReps } of read) {
        const draft: Draft = { key: keys++, said, id: isNew ? null : e.id, name: e.name, equipment: e.equipment, step: e.stepKg, sets, isNew, similar, assumptions, warnings, suggestedReps };
        // Saying an exercise again replaces it: easier than hunting for the right field.
        const same = all.findIndex((d) => d.id !== null && d.id === draft.id);
        if (same >= 0) all[same] = draft;
        else all.push(draft);
      }
      this.drafts.set(all);
      this.text.set('');
      this.field()?.nativeElement.focus();
    } catch (e) {
      this.error.set(messageOf(e));
    } finally {
      this.reading.set(false);
    }
  }

  protected async save() {
    if (!this.drafts().length || this.saving()) return;
    this.saving.set(true);
    this.error.set(null);
    try {
      const items = this.drafts().map((d) => ({ name: d.said || d.name, ...(d.id ? { exerciseId: d.id } : {}), sets: d.sets.map((s) => ({ ...setJson(s), count: 1 })) }));
      const result = await this.store.log(items, this.date());
      if (result) {
        this.result.set(result);
        scrollTo(0, 0);
        return;
      }
      await this.router.navigateByUrl('/');
      this.overlays.toast(t('No connection. Your workout is kept here and will be sent later.', 'Pas de connexion. Votre séance est gardée ici et sera envoyée plus tard.'));
    } catch (e) {
      this.error.set(messageOf(e));
    } finally {
      this.saving.set(false);
    }
  }

  protected async leave() {
    const lost = this.drafts().length > 0;
    if (!lost || (await this.overlays.confirm(t('Leave without saving?', 'Quitter sans enregistrer ?'), t('The exercises you added here will be lost.', 'Les exercices ajoutés ici seront perdus.'), t('Leave', 'Quitter')))) this.nav.back();
  }
}
