import { Injectable, computed, effect, inject, signal, untracked } from '@angular/core';
import { Api, ApiError } from './api';
import { Auth } from './auth';
import { CardioEntry, PlanCardio, cardioJson, readCardio } from './cardio';
import { isoDate, kept, mondayOf, parseDate, plusDays, t, today } from './i18n';
import { Link, Viewing } from './links';
import { Board, Equipment, Exercise, Json, Muscle, Stats, Workout, WorkoutExercise, readDetail, readExercise, readLogged, readStats, setJson } from './models';
import { Plan, PlanDate, PlanDraft, PlanExercise, PlannedSet, setKcal, weekdayKey } from './plan';
import { Reminders } from './reminders';

const cacheKey = 'palier.cache', outboxKey = 'palier.outbox', linksKey = 'palier.links';

/**
 * Training data for the screens: shown from the last copy at once, then refreshed.
 * A workout logged without a connection waits here and is sent when it comes back.
 */
@Injectable({ providedIn: 'root' })
export class Store {
  private readonly api = inject(Api);
  private readonly auth = inject(Auth);
  private readonly reminders = inject(Reminders);

  readonly board = signal<Board | null>(null);
  readonly stats = signal<Stats | null>(null);
  readonly exercises = signal<readonly Exercise[] | null>(null);

  /** Everything done on the cardio machines, newest first. */
  readonly cardio = signal<readonly CardioEntry[]>([]);
  /** What calories are worked out from; `weightKnown` is false when it is only a usual one. */
  readonly bodyWeight = signal(70);
  readonly weightKnown = signal(false);

  /** Null without a training plan. */
  readonly plan = signal<Plan | null>(null);

  /** The days of the plan seen so far, by date. A date asked for and not in there is a day of rest. */
  readonly dates = signal<ReadonlyMap<string, PlanDate>>(new Map());
  private readonly datesLoaded = signal<ReadonlySet<string>>(new Set());
  readonly error = signal<string | null>(null);

  /** Something the user must know once, e.g. an offline workout the server refused. */
  readonly notice = signal<string | null>(null);
  readonly loading = signal(false);
  private readonly outbox = signal<readonly Json[]>([]);
  private owner: string | null = null;

  /** The other accounts: linked, or waiting for an answer. */
  readonly links = signal<readonly Link[]>([]);
  readonly linked = computed(() => this.links().filter((l) => l.status === 'linked'));
  /** Everybody whose training can be looked at, oneself (null) first. */
  readonly people = computed<readonly (Link | null)[]>(() => [null, ...this.linked()]);
  /** Whose training this is: null for one's own. */
  readonly viewed = inject(Viewing).who;
  /** Whether what is on screen can be changed: everybody changes only their own. */
  readonly mine = computed(() => !this.viewed());
  /** Goes up when the data becomes somebody else's: what was asked for before is no longer wanted. */
  private turn = 0;

  /** Workouts kept until the connection is back. The ticks of one day are one workout. */
  readonly waiting = computed(() => {
    const all = this.pending();
    return all.filter((e) => !e['tick']).length + new Set(all.map((e) => e['tick']).filter(Boolean)).size;
  });

  /** What the server has not seen yet of the training on screen. */
  private readonly pending = computed(() => (this.viewed() ? [] : this.outbox()));
  private readonly cache = () => (this.viewed() ? `${cacheKey}.${this.viewed()!.userId}` : cacheKey);

  constructor() {
    effect(() => {
      const signedIn = this.auth.signedIn(), user = this.auth.user();
      untracked(() => {
        if (!signedIn) {
          if (this.owner !== null) void this.forget();
        } else if (this.owner === null) {
          this.owner = user?.email ?? 'offline';
          try {
            this.outbox.set(JSON.parse(kept.read(outboxKey) ?? '[]'));
            this.links.set(JSON.parse(kept.read(linksKey) ?? '[]'));
          } catch {
            kept.remove(linksKey);
          }
          this.restore();
          void this.refresh();
        }
      });
    });
  }

  private restore() {
    try {
      const cached = kept.read(this.cache());
      if (cached) {
        const data = JSON.parse(cached);
        this.apply(data);
        this.applyCardio(data['cardio']);
        this.applyPlan(data);
      }
    } catch {
      kept.remove(this.cache());
    }
  }

  /** Shows the training of a linked account, or one's own again. */
  view(who: Link | null) {
    if (who?.userId === this.viewed()?.userId) return;
    this.clear();
    this.viewed.set(who);
    this.restore();
    void this.refresh();
  }

  private clear() {
    this.turn++;
    this.loading.set(false);
    this.again = false;
    clearTimeout(this.soon);
    for (const s of [this.board, this.stats, this.exercises, this.error, this.plan]) s.set(null);
    this.cardio.set([]);
    this.bodyWeight.set(70);
    this.weightKnown.set(false);
    this.dates.set(new Map());
    this.datesLoaded.set(new Set());
  }

  // ── Linked accounts ──

  private applyLinks(links: readonly Link[]) {
    this.links.set(links);
    kept.write(linksKey, JSON.stringify(links));
    // Nothing stays here of somebody who is not linked any more.
    for (const name of kept.names(`${cacheKey}.`)) if (!this.linked().some((l) => name.endsWith(l.userId))) kept.remove(name);
    const who = this.viewed();
    if (who && !this.linked().some((l) => l.userId === who.userId)) this.ended(who);
  }
  private ended(who: Link) {
    this.view(null);
    this.notice.set(t(`Your account is no longer linked to ${who.name}'s.`, `Votre compte n'est plus lié à celui de ${who.name}.`));
  }
  private async loadLinks() {
    const { owner } = this, links = await this.api.get('/api/links');
    if (owner && this.owner === owner) this.applyLinks(links);
  }
  /** Asks for a link, or accepts it when they had asked first. */
  async link(email: string): Promise<Link> {
    const link = await this.api.post('/api/links', { email });
    await this.loadLinks();
    return link;
  }
  async acceptLink(link: Link) {
    await this.api.post(`/api/links/${link.id}/accept`);
    await this.loadLinks();
  }
  async removeLink(link: Link) {
    await this.api.delete(`/api/links/${link.id}`);
    await this.loadLinks();
  }

  private apply(data: Json) {
    this.board.set(new Board(data['board']));
    this.stats.set(readStats(data['stats']));
    this.exercises.set(data['exercises'].map(readExercise));
  }

  private applyCardio(data: Json | null | undefined) {
    if (!data) return;
    this.bodyWeight.set(data['bodyWeightKg']);
    this.weightKnown.set(data['weightKnown']);
    this.cardio.set(data['entries'].map(readCardio));
    // What the server has not seen yet.
    for (const e of this.pending()) if (e['cardio']) this.place(e['cardio'], e['entry'] ? readCardio({ ...e['entry'], id: e['cardio'] }) : null, false);
  }

  /** Puts an entry on every screen, or takes it off. */
  private place(id: string, entry: CardioEntry | null, onDates = true) {
    this.cardio.update((all) => {
      const others = all.filter((e) => e.id !== id);
      if (!entry) return others;
      const at = others.findIndex((e) => e.date <= entry.date);
      return others.toSpliced(at < 0 ? others.length : at, 0, entry);
    });
    if (onDates) this.dates.update((all) => new Map([...all].map(([date, day]) => [date, this.placeOn(day, id, entry)])));
  }
  private placeOn(day: PlanDate, id: string, entry: CardioEntry | null) {
    if (entry && isoDate(entry.date) === isoDate(day.date)) return day.withCardio(entry, this.bodyWeight());
    return day.cardio.some((c) => c.entryId === id) ? day.withoutCardio(id, this.bodyWeight()) : day;
  }

  /** Weeks looked at earlier stay on screen until they are loaded again. */
  private applyPlan(data: Json) {
    this.plan.set(data['plan'] ? new Plan(data['plan']) : null);
    if (!data['plan']) this.dates.set(new Map());
    this.datesLoaded.set(new Set());
    const loaded = data['dates'];
    if (loaded) this.addDates(loaded.list, parseDate(loaded.from), parseDate(loaded.to));
  }

  private addDates(list: Json[], from: Date, to: Date) {
    const dates = new Map(this.dates()), known = new Set(this.datesLoaded());
    for (let d = from; d <= to; d = plusDays(d, 1)) {
      known.add(isoDate(d));
      dates.delete(isoDate(d));
    }
    for (const j of list) {
      const day = PlanDate.read(j);
      dates.set(isoDate(day.date), day);
    }
    // Ticks the server has not seen yet.
    for (const e of this.pending()) {
      const day = dates.get(e['tick']);
      if (day) dates.set(e['tick'], day.withSets(e['exerciseId'], e['sets']));
      if (e['cardio']) for (const [date, day] of dates) dates.set(date, this.placeOn(day, e['cardio'], e['entry'] ? readCardio({ ...e['entry'], id: e['cardio'] }) : null));
    }
    this.dates.set(dates);
    this.datesLoaded.set(known);
  }

  private async forget() {
    this.owner = null;
    this.clear();
    this.viewed.set(null);
    this.links.set([]);
    this.outbox.set([]);
    for (const name of [...kept.names(cacheKey), linksKey, outboxKey]) kept.remove(name);
    this.dropPhotos();
    await this.reminders.clear();
  }

  private again = false;

  async refresh(): Promise<void> {
    // What is being loaded may predate the change that asked for this: go round once more.
    if (this.loading()) {
      this.again = true;
      return;
    }
    this.loading.set(true);
    const { turn } = this, who = this.viewed();
    try {
      await this.auth.retry();
      await this.flushOutbox();
      if (turn !== this.turn) return;
      const { ticks } = this, monday = mondayOf(today()), from = isoDate(plusDays(monday, -7)), to = isoDate(plusDays(monday, 13));
      const [board, stats, exercises, plan, list, cardio, links] = await Promise.all([
        ...['/api/board', '/api/stats?weeks=12', '/api/exercises', '/api/plan', `/api/plan/dates?from=${from}&to=${to}`].map(this.api.get),
        // The site can be a few minutes ahead of the server.
        ...['/api/cardio', '/api/links'].map((path) => this.api.get(path).catch((e) => (e instanceof ApiError && e.status === 404 ? null : Promise.reject(e)))),
      ]);
      // Somebody signed out or went to another profile meanwhile: this is not what they look at.
      if (turn !== this.turn || this.owner === null) return;
      const data = { board, stats, exercises, plan, cardio, dates: { from, to, list } };
      this.apply(data);
      // An answer from before a tick would undo it on screen.
      if (ticks === this.ticks) {
        this.applyCardio(cardio);
        this.applyPlan(data);
      } else this.again = true;
      this.error.set(null);
      kept.write(this.cache(), JSON.stringify(data));
      if (links) this.applyLinks(links);
    } catch (e) {
      if (!(e instanceof ApiError)) throw e;
      if (turn !== this.turn || this.owner === null) return;
      if (who && e.status === 403) {
        await this.loadLinks().catch(() => {});
        if (turn === this.turn) this.ended(who);
      } else this.error.set(e.message);
    } finally {
      if (turn === this.turn) this.loading.set(false);
    }
    if (turn === this.turn && this.again) {
      this.again = false;
      await this.refresh();
    }
  }

  // ── Logging ──────────────────────────────────────────────────────────────

  async preview(text: string, date: Date) {
    const r = await this.api.post('/api/workouts/preview', { text, date: isoDate(date) });
    return (r.exercises as Json[]).map(readLogged);
  }

  /** Null when there is no connection: the workout is kept and sent later. */
  async log(items: Json[], date: Date) {
    const body = { date: isoDate(date), items };
    try {
      const r = await this.api.post('/api/workouts/log', body);
      void this.refresh();
      return (r.exercises as Json[]).map(readLogged);
    } catch (e) {
      if (!(e instanceof ApiError) || !e.offline) throw e;
      this.setOutbox([...this.outbox(), body]);
      return null;
    }
  }

  private flushing: Promise<void> | null = null;

  /** One at a time, in order, whoever asks. */
  private flushOutbox() {
    return (this.flushing ??= this.flush().finally(() => (this.flushing = null)));
  }

  private async flush() {
    // Only ever one's own, and so only from there.
    while (this.mine() && this.outbox().length) {
      const first = this.outbox()[0], date = first['tick'];
      try {
        if (first['cardio']) await (first['entry'] ? this.api.put(`/api/cardio/${first['cardio']}`, first['entry']) : this.api.delete(`/api/cardio/${first['cardio']}`));
        else if (date) await this.api.put(`/api/plan/dates/${date}`, { exercises: [{ exerciseId: first['exerciseId'], sets: first['sets'] }] });
        else await this.api.post('/api/workouts/log', first);
      } catch (e) {
        // Refused for good: keeping it would block everything behind it, but never drop it silently.
        if (!(e instanceof ApiError)) throw e;
        if (first['cardio'] && [400, 404, 409].includes(e.status)) {
          this.notice.set(t(`Your cardio (${first['name']}) was refused: ${e.message}`, `Votre cardio (${first['name']}) a été refusé : ${e.message}`));
        } else if (date && [400, 404, 409].includes(e.status)) {
          this.notice.set(t(`A change to your session of ${date} was refused (${first['name']}): ${e.message}`, `Une modification de votre séance du ${date} a été refusée (${first['name']}) : ${e.message}`));
        } else if (!date && !first['cardio'] && e.status === 400) {
          const names = first['items'].map((i: Json) => i['name']).join(', ');
          this.notice.set(t(`A workout saved offline on ${first['date']} was refused (${names}): ${e.message}`, `Une séance gardée hors ligne le ${first['date']} a été refusée (${names}) : ${e.message}`));
        } else throw e;
      }
      this.setOutbox(this.outbox().filter((e) => e !== first));
    }
  }

  private setOutbox(entries: readonly Json[]) {
    this.outbox.set(entries);
    kept.write(outboxKey, JSON.stringify(entries));
  }

  // ── The training plan ────────────────────────────────────────────────────

  private ticks = 0;
  private soon?: ReturnType<typeof setTimeout>;

  /** Shows the sets as ticked at once, then sends them, now or when the connection is back. */
  async tick(day: PlanDate, exerciseId: string, sets: readonly PlannedSet[]) {
    const date = isoDate(day.date);
    this.ticks++;
    this.dates.update((all) => new Map(all).set(date, (all.get(date) ?? day).withSets(exerciseId, sets)));
    const entry = { tick: date, exerciseId, name: day.exercises.find((e) => e.exerciseId === exerciseId)!.name, sets: sets.map(({ weightKg, reps, done }) => ({ weightKg, reps, done })) };
    // Only the last state counts. The first in line may be on its way already.
    const from = this.flushing ? 1 : 0;
    this.setOutbox([...this.outbox().filter((e, i) => i < from || e['tick'] !== date || e['exerciseId'] !== exerciseId), entry]);
    await this.sendSoon();
  }

  /** Adds or replaces what was done on a machine: on screen at once, on the server now or when the connection is back. */
  saveCardio(entry: CardioEntry, name: string) {
    this.place(entry.id, entry);
    return this.sendCardio({ cardio: entry.id, name, entry: cardioJson(entry) });
  }
  deleteCardio(id: string, name: string) {
    this.place(id, null);
    return this.sendCardio({ cardio: id, name });
  }
  private sendCardio(entry: Json) {
    this.ticks++;
    const from = this.flushing ? 1 : 0;
    this.setOutbox([...this.outbox().filter((e, i) => i < from || e['cardio'] !== entry['cardio']), entry]);
    return this.sendSoon();
  }

  private async sendSoon() {
    try {
      await this.flushOutbox();
    } catch (e) {
      if (!(e instanceof ApiError)) throw e;
      this.error.set(e.message);
    }
    // The board and the totals follow once the ticking pauses.
    clearTimeout(this.soon);
    this.soon = setTimeout(() => this.owner !== null && void this.refresh(), 2000);
  }

  datesKnown(from: Date, to: Date) {
    const known = this.datesLoaded();
    for (let d = from; d <= to; d = plusDays(d, 1)) if (!known.has(isoDate(d))) return false;
    return true;
  }

  async loadDates(from: Date, to: Date) {
    const { ticks, turn } = this, list = await this.api.get(`/api/plan/dates?from=${isoDate(from)}&to=${isoDate(to)}`);
    if (turn !== this.turn || (ticks !== this.ticks && this.datesKnown(from, to))) return;
    this.addDates(list, from, to);
  }

  async draftPlan(answers: Json) {
    return new PlanDraft(await this.api.post('/api/plan/draft', answers));
  }
  async createPlan(answers: Json) {
    await this.planChanged(await this.api.post('/api/plan', answers));
  }
  async savePlanDay(day: number, exercises: readonly PlanExercise[], cardio: readonly PlanCardio[]) {
    await this.planChanged(await this.api.put(`/api/plan/days/${weekdayKey(day)}`, { exercises, cardio: cardio.map(({ machine, effort, at }) => ({ machine, effort, at })) }));
  }
  async deletePlan() {
    await this.api.delete('/api/plan');
    await this.planChanged(null);
  }
  private planChanged(plan: Json | null) {
    this.dates.set(new Map());
    this.applyPlan({ plan });
    return this.refresh();
  }

  async addExercise(name: string, muscle: Muscle, equipment: Equipment) {
    const added = readExercise(await this.api.post('/api/exercises/own', { name, muscle, equipment }));
    this.exercises.update((all) => [added, ...(all ?? []).filter((e) => e.id !== added.id)]); // the server gives back one it already knows
    return added;
  }

  // ── Everything else ──────────────────────────────────────────────────────

  /** What the sets of an exercise burned, about. */
  kcalOf(e: WorkoutExercise) {
    const met = this.exercises()?.find((x) => x.id === e.exerciseId)?.met;
    return Math.round(e.sets.reduce((a, s) => a + setKcal(met, s.reps, this.plan()), 0));
  }

  async workouts(from: Date, to: Date): Promise<Workout[]> {
    return (await this.api.get(`/api/workouts?from=${isoDate(from)}&to=${isoDate(to)}`)).map((w: Json) => new Workout(w));
  }

  async saveWorkout(date: Date, { title = null, notes = null, exercises }: { title?: string | null; notes?: string | null; exercises: readonly WorkoutExercise[] }) {
    const r = await this.api.put(`/api/workouts/${isoDate(date)}`, { title, notes, exercises: exercises.map((e) => ({ exerciseId: e.exerciseId, note: e.note ?? null, sets: e.sets.map(setJson) })) });
    void this.refresh();
    return r ? new Workout(r) : null;
  }

  async exercise(id: string) {
    return readDetail(await this.api.get(`/api/exercises/${id}`));
  }
  async updateExercise(id: string, changes: Json) {
    await this.api.put(`/api/exercises/${id}`, changes);
    await this.refresh();
  }
  async snooze(id: string, days: number) {
    await this.api.post(`/api/exercises/${id}/snooze`, { days });
    await this.refresh();
  }
  async merge(id: string, intoId: string) {
    await this.api.post(`/api/exercises/${id}/merge`, { intoId });
    await this.refresh();
  }

  /** Takes back an added exercise. The server refuses once somebody has logged it. */
  async removeExercise(id: string) {
    await this.api.delete(`/api/exercises/${id}`);
    await this.refresh();
  }

  /** The small PNG of `smallPhoto`, or null for none. */
  async setPhoto(id: string, png: Uint8Array | null) {
    if (png) await this.api.put(`/api/exercises/${id}/picture`, png);
    else await this.api.delete(`/api/exercises/${id}/picture`);
    await this.refresh();
  }

  private readonly photos = new Map<string, Promise<string>>();

  /** The photo of an exercise as an address for an image, fetched once. `version` is `Exercise.picture`. */
  photo(id: string, version: string) {
    const name = `${id} ${version}`;
    let photo = this.photos.get(name);
    if (!photo) {
      photo = this.api.get(`/api/exercises/${id}/picture?v=${version}`).then((bytes) => URL.createObjectURL(new Blob([bytes], { type: 'image/png' })));
      this.photos.set(name, photo);
      photo.catch(() => this.photos.delete(name)); // the next look tries again
    }
    return photo;
  }

  private dropPhotos() {
    for (const p of this.photos.values()) p.then(URL.revokeObjectURL, () => {});
    this.photos.clear();
  }

  progressionOf(exerciseId: string | null | undefined) {
    return this.board()?.exercises.find((p) => p.exerciseId === exerciseId) ?? null;
  }
}
