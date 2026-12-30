import { CardioEntry, PlanCardio, PlannedCardio, cardioKcal, interleave, isLeftOut } from './cardio';
import { cap, dayName, isoDate, kg, mondayOf, parseDate, plusDays, t, today, weekday } from './i18n';
import { EQUIPMENT, Equipment, Exercise, Json, MUSCLES, Muscle, muscleLabel, oneOf } from './models';

/** The server names weekdays; here they count from Monday = 1. */
const weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
const weekdayFrom = (name: string) => weekdays.indexOf(name) + 1;
export const weekdayKey = (day: number) => weekdays[day - 1];

/** "Lundi". 1 January 2024 was a Monday. */
export const weekdayName = (day: number) => cap(dayName(new Date(2024, 0, day)));

export const FOCUSES = ['push', 'pull', 'legs', 'upper', 'lower', 'fullBody', 'chest', 'back', 'shoulders', 'arms', 'legsAbs', 'custom'] as const;
export type PlanFocus = (typeof FOCUSES)[number];
export const focusLabel = (f: PlanFocus) =>
  ({
    push: 'Push',
    pull: 'Pull',
    legs: t('Legs', 'Jambes'),
    upper: t('Upper body', 'Haut du corps'),
    lower: t('Lower body', 'Bas du corps'),
    fullBody: t('Full body', 'Corps entier'),
    chest: t('Chest', 'Pectoraux'),
    back: t('Back', 'Dos'),
    shoulders: t('Shoulders', 'Épaules'),
    arms: t('Biceps and triceps', 'Biceps et triceps'),
    legsAbs: t('Legs and abs', 'Jambes et abdos'),
    custom: t('Workout', 'Séance'),
  })[f];

const legs = ['quads', 'hamstrings', 'glutes', 'calves'] as const;
export const focusMuscles: Record<PlanFocus, readonly Muscle[]> = {
  push: ['chest', 'shoulders', 'triceps'],
  pull: ['back', 'biceps', 'forearms'],
  legs,
  lower: legs,
  upper: ['chest', 'back', 'shoulders', 'biceps', 'triceps'],
  fullBody: ['quads', 'chest', 'back', 'hamstrings', 'shoulders', 'abs'],
  chest: ['chest'],
  back: ['back'],
  shoulders: ['shoulders'],
  arms: ['biceps', 'triceps'],
  legsAbs: [...legs, 'abs'],
  custom: [],
};

export const musclesLabel = (muscles: readonly Muscle[]) =>
  muscles.map((m, i) => (i ? muscleLabel(m).toLowerCase() : muscleLabel(m))).join(', ') || t('No muscle yet', 'Aucun muscle');
export const focusName = (focus: PlanFocus, muscles: readonly Muscle[]) => (focus === 'custom' && muscles.length ? musclesLabel(muscles) : focusLabel(focus));

export const ROUTINES = ['pushPullLegs', 'oneMusclePerDay', 'upperLower', 'fullBody', 'pushPullLegsUpperLower', 'custom'] as const;
export type Routine = (typeof ROUTINES)[number];
export const routineLabel = (r: Routine) =>
  ({
    pushPullLegs: 'Push Pull Legs',
    oneMusclePerDay: t('One muscle a day', 'Un muscle par jour'),
    upperLower: 'Upper / Lower',
    fullBody: 'Full body',
    pushPullLegsUpperLower: 'Push Pull Legs + Upper Lower',
    custom: t('My own split', 'Ma propre répartition'),
  })[r];
export const routineHint = (r: Routine) =>
  ({
    pushPullLegs: t('Pushing, pulling, legs. 3 or 6 days.', 'Pousser, tirer, jambes. 3 ou 6 jours.'),
    oneMusclePerDay: t('Chest, back, shoulders, biceps and triceps, legs and abs.', 'Pecs, dos, épaules, biceps et triceps, jambes et abdos.'),
    upperLower: t('Top half, bottom half. 2 or 4 days.', 'Haut du corps, bas du corps. 2 ou 4 jours.'),
    fullBody: t('Everything, every time. 2 or 3 days.', 'Tout, à chaque séance. 2 ou 3 jours.'),
    pushPullLegsUpperLower: t('Each muscle twice in 5 days.', 'Chaque muscle deux fois en 5 jours.'),
    custom: t('You choose the muscles of each day.', 'Vous choisissez les muscles de chaque jour.'),
  })[r];
export const routineSplit: Record<Routine, readonly PlanFocus[]> = {
  pushPullLegs: ['push', 'pull', 'legs'],
  oneMusclePerDay: ['chest', 'back', 'shoulders', 'arms', 'legsAbs'],
  upperLower: ['upper', 'lower'],
  fullBody: ['fullBody'],
  pushPullLegsUpperLower: ['push', 'pull', 'legs', 'upper', 'lower'],
  custom: ['custom'],
};
const usualDays: Record<Routine, readonly number[]> = {
  pushPullLegs: [1, 3, 5],
  fullBody: [1, 3, 5],
  custom: [1, 3, 5],
  oneMusclePerDay: [1, 2, 3, 4, 5],
  upperLower: [1, 2, 4, 5],
  pushPullLegsUpperLower: [1, 2, 3, 5, 6],
};

export const LEVELS = ['beginner', 'intermediate', 'advanced'] as const;
export type TrainingLevel = (typeof LEVELS)[number];
export const levelLabel = (l: TrainingLevel) => ({ beginner: t('Beginner', 'Débutant'), intermediate: t('Intermediate', 'Intermédiaire'), advanced: t('Advanced', 'Avancé') })[l];

/** "8 · 10 · 12 kg", "3 × 60 kg", or "3 × 15 reps" at bodyweight. */
export function describeWeights(weights: readonly number[], reps: number, withReps = false) {
  const n = weights.length;
  if (weights.every((w) => w === 0)) return `${n} × ${reps} reps`;
  const loads = new Set(weights).size === 1 ? `${n} × ${kg(weights[0])} kg` : `${weights.map(kg).join(' · ')} kg`;
  return withReps ? `${loads}, ${reps} reps` : loads;
}

/** Calories of one set, rest included: as Effort.cs on the server, with usual values for somebody without a plan. */
export function setKcal(met: number | undefined, reps: number, plan: Pick<Plan, 'bodyWeightKg' | 'restSeconds' | 'repPauseSeconds'> | null) {
  const { bodyWeightKg, restSeconds, repPauseSeconds } = plan ?? { bodyWeightKg: 70, restSeconds: 90, repPauseSeconds: 1 };
  return ((met ?? 3.5) * bodyWeightKg * (reps * (3 + repPauseSeconds) + restSeconds)) / 3600;
}

/** One exercise of a weekday: its sets, and what each step adds. */
export class PlanExercise {
  readonly finalWeights: readonly number[] = [];
  readonly finalReps: number = 0;
  readonly kcal: number = 0;

  constructor(
    readonly exerciseId: string,
    readonly name: string,
    readonly muscle: Muscle,
    readonly equipment: Equipment,
    readonly weights: readonly number[],
    readonly reps: number,
    /** Below zero where less is harder, as on the assisted pull-up machine. */
    readonly step: number,
    more: { finalWeights?: readonly number[]; finalReps?: number; kcal?: number } = {},
  ) {
    Object.assign(this, more);
  }

  static read(j: Json) {
    return new PlanExercise(j['exerciseId'], j['name'], oneOf(MUSCLES, j['muscle']), oneOf(EQUIPMENT, j['equipment']), j['weightsKg'], j['reps'], j['stepKg'], {
      finalWeights: j['finalWeightsKg'],
      finalReps: j['finalReps'],
      kcal: j['kcal'],
    });
  }

  get bodyweight() {
    return this.weights.every((w) => w === 0);
  }
  get stepLabel() {
    return this.bodyweight ? t('+1 rep per step', '+1 rep par palier') : `${this.step < 0 ? '−' : '+'}${kg(Math.abs(this.step))} kg ${t('per step', 'par palier')}`;
  }

  edited({ weights = this.weights, reps = this.reps, step = this.step }: { weights?: readonly number[]; reps?: number; step?: number }) {
    return new PlanExercise(this.exerciseId, this.name, this.muscle, this.equipment, weights, reps, step, { kcal: this.kcal });
  }

  /** Every set heavier or lighter by the same amount. */
  shifted(by: number) {
    return this.edited({ weights: this.weights.map((w) => Math.min(999, Math.max(0, w + by))) });
  }

  toJSON() {
    return { exerciseId: this.exerciseId, weightsKg: this.weights, reps: this.reps, stepKg: this.step };
  }
}

export class PlanWeekday {
  readonly weekday: number;
  readonly minutes: number;
  readonly kcal: number;
  readonly focus: PlanFocus;
  readonly muscles: readonly Muscle[];
  readonly exercises: readonly PlanExercise[];
  readonly cardio: readonly PlanCardio[];

  constructor(j: Json) {
    this.weekday = weekdayFrom(j['weekday']);
    this.focus = oneOf(FOCUSES, j['focus']);
    this.muscles = j['muscles'].map((m: string) => oneOf(MUSCLES, m));
    this.minutes = j['minutes'];
    this.kcal = j['kcal'];
    this.exercises = j['exercises'].map(PlanExercise.read);
    this.cardio = (j['cardio'] ?? []).map((c: Json) => ({ key: c['id'], machine: c['machine'], effort: c['effort'], at: c['at'] }));
  }

  get name() {
    return focusName(this.focus, this.muscles);
  }
}

/** What the server proposes at the end of the questions. */
export class PlanDraft {
  readonly days: readonly PlanWeekday[];
  readonly sessions: number;
  readonly startsOn: Date;
  readonly endsOn: Date;

  constructor(j: Json) {
    this.days = j['days'].map((d: Json) => new PlanWeekday(d));
    this.sessions = j['sessions'];
    this.startsOn = parseDate(j['startsOn']);
    this.endsOn = parseDate(j['endsOn']);
  }

  get kcalPerWeek() {
    return this.days.reduce((a, d) => a + d.kcal, 0);
  }
}

const STATUSES = ['upcoming', 'today', 'done', 'partial', 'missed'] as const;
export type SessionStatus = (typeof STATUSES)[number];

/** `planDay` is the day of the fixed week it belongs to: another one than its date when it was moved. `own`: made for this date only. */
export interface PlanSession { readonly date: Date; readonly focus: PlanFocus; readonly status: SessionStatus; readonly planDay: number; readonly own: boolean }
const planDay = (j: Json) => (j['planDay'] ? weekdayFrom(j['planDay']) : weekday(parseDate(j['date'])));

export class Plan {
  readonly routine!: Routine;
  readonly startsOn!: Date;
  readonly endsOn!: Date;
  readonly today!: Date;
  readonly weeks!: number;
  readonly stepWeeks!: number;
  readonly sets!: number;
  readonly reps!: number;
  readonly restSeconds!: number;
  readonly repPauseSeconds!: number;
  readonly week!: number;
  readonly sessionsDone!: number;
  readonly kcalBurned!: number;
  readonly ramp!: boolean;
  readonly level!: TrainingLevel;
  readonly bodyWeightKg!: number;
  readonly nextStepOn!: Date | null;
  readonly days!: readonly PlanWeekday[];
  readonly sessions!: readonly PlanSession[];

  constructor(j: Json) {
    Object.assign(this, j, {
      routine: oneOf(ROUTINES, j['routine']),
      level: oneOf(LEVELS, j['level']),
      startsOn: parseDate(j['startsOn']),
      endsOn: parseDate(j['endsOn']),
      today: parseDate(j['today']),
      nextStepOn: j['nextStepOn'] ? parseDate(j['nextStepOn']) : null,
      days: j['days'].map((d: Json) => new PlanWeekday(d)),
      sessions: j['sessions'].map((s: Json) => ({ date: parseDate(s['date']), focus: oneOf(FOCUSES, s['focus']), status: oneOf(STATUSES, s['status']), planDay: planDay(s), own: !!s['own'] })),
    });
  }

  get firstMonday() {
    return mondayOf(this.startsOn);
  }
  get over() {
    return this.today > this.endsOn;
  }
  get nextSession() {
    return this.sessions.find((s) => s.date > this.today) ?? null;
  }
  on(day: number) {
    return this.days.find((d) => d.weekday === day) ?? null;
  }
}

export interface PlannedSet { readonly weightKg: number; readonly reps: number; readonly done: boolean }

export class PlannedExercise {
  readonly exerciseId!: string;
  readonly name!: string;
  readonly muscle!: Muscle;
  readonly equipment!: Equipment;
  /** False for something done that day which the plan did not ask for. */
  readonly planned!: boolean;
  readonly sets!: readonly PlannedSet[];
  /** Heavier than in the period before. */
  readonly raised!: boolean;
  readonly stepKg!: number;
  readonly kcalPerSet!: number;
  readonly secondsPerSet!: number;
  readonly note!: string | null;
  /** The day was closed without the sets that are not done. */
  readonly skipped?: boolean;

  constructor(j: Json) {
    Object.assign(this, j, { muscle: oneOf(MUSCLES, j['muscle']), equipment: oneOf(EQUIPMENT, j['equipment']) });
  }

  get setsDone() {
    return this.sets.filter((s) => s.done).length;
  }
  get done() {
    return this.setsDone === this.sets.length;
  }
  /** Sets the day still counts on: without those that were left out. */
  get asked() {
    return this.skipped ? this.setsDone : this.sets.length;
  }
  /** Null unless something of it was left out. */
  get leftOut() {
    return !this.skipped || this.done ? null : this.setsDone > 0 ? t('Stopped early', 'Arrêté avant la fin') : t('Skipped', 'Non fait');
  }
  withSets(sets: readonly PlannedSet[]) {
    return new PlannedExercise({ ...this, sets });
  }
}

/** One date: what the plan asks for, and what was done. */
export class PlanDate {
  private constructor(
    readonly date: Date,
    /** The day of the fixed week this session belongs to. */
    readonly planDay: number,
    /** Null on a rest day somebody trained on anyway. */
    readonly focus: PlanFocus | null,
    readonly muscles: readonly Muscle[],
    readonly week: number,
    private readonly told: SessionStatus,
    readonly exercises: readonly PlannedExercise[],
    readonly cardio: readonly PlannedCardio[] = [],
  ) {}

  static read(j: Json) {
    return new PlanDate(
      parseDate(j['date']),
      planDay(j),
      j['focus'] ? oneOf(FOCUSES, j['focus']) : null,
      j['muscles'].map((m: string) => oneOf(MUSCLES, m)),
      j['week'],
      oneOf(STATUSES, j['status']),
      j['exercises'].map((e: Json) => new PlannedExercise(e)),
      j['cardio'] ?? [],
    );
  }

  get name() {
    return this.focus ? focusName(this.focus, this.muscles) : t('Off-plan workout', 'Séance hors planning');
  }
  private get planned() {
    return this.exercises.filter((e) => e.planned);
  }
  get sets() {
    return this.planned.reduce((a, e) => a + e.asked, 0);
  }
  get setsDone() {
    return this.planned.reduce((a, e) => a + e.setsDone, 0);
  }

  /** Everything of the day in its order. */
  get items() {
    return interleave(this.exercises, this.cardio);
  }
  /** What there is to tick: each set, and each cardio as one. */
  get tasks() {
    return this.sets + this.cardio.filter((c) => c.planCardioId && !isLeftOut(c)).length;
  }
  get tasksDone() {
    return this.setsDone + this.cardio.filter((c) => c.planCardioId && c.entryId).length;
  }

  /** What the day comes to once finished: the plan, and whatever was done on top of it. */
  get kcal() {
    return Math.round(this.exercises.reduce((a, e) => a + e.kcalPerSet * e.asked, 0) + this.cardio.reduce((a, c) => a + (isLeftOut(c) ? 0 : c.kcal), 0));
  }
  get kcalBurned() {
    return Math.round(this.exercises.reduce((a, e) => a + e.kcalPerSet * e.setsDone, 0) + this.cardio.reduce((a, c) => a + (c.entryId ? c.kcal : 0), 0));
  }
  get minutes() {
    return Math.round(this.planned.reduce((a, e) => a + e.secondsPerSet * e.asked, 0) / 60 + this.cardio.reduce((a, c) => a + (c.planCardioId && !isLeftOut(c) ? c.effort.minutes : 0), 0));
  }
  get canTick() {
    return this.told !== 'upcoming';
  }

  /** Follows the ticks before the server has seen them. */
  get status(): SessionStatus {
    const { told, tasks, tasksDone } = this;
    if (tasks === 0 || told === 'upcoming') return told;
    if (tasksDone === tasks) return 'done';
    if (told === 'today' || (told === 'done' && isoDate(this.date) === isoDate(today()))) return 'today';
    return tasksDone > 0 ? 'partial' : 'missed';
  }

  withSets(exerciseId: string, sets: readonly PlannedSet[]) {
    return this.with(this.exercises.map((e) => (e.exerciseId === exerciseId ? e.withSets(sets) : e)), this.cardio);
  }
  private with(exercises: readonly PlannedExercise[], cardio: readonly PlannedCardio[]) {
    return new PlanDate(this.date, this.planDay, this.focus, this.muscles, this.week, this.told, exercises, cardio);
  }

  /** With this entry done: in the place it ticks off, or else that of its machine, or else at the end. */
  withCardio(entry: CardioEntry, weight: number) {
    const all = this.withoutCardio(entry.id, weight).cardio, { id: entryId, machine, effort, note } = entry, kcal = cardioKcal(machine, effort, weight);
    const free = all.filter((c) => c.planCardioId && !c.entryId), place = free.find((c) => c.planCardioId === entry.planCardioId) ?? free.find((c) => c.machine === machine);
    const done = { machine, effort, note, entryId, kcal };
    return this.with(this.exercises, place ? all.map((c) => (c === place ? { ...c, ...done } : c)) : [...all, { ...done, planCardioId: null, asked: null, at: this.exercises.length + all.length }]);
  }
  withoutCardio(entryId: string, weight: number) {
    return this.with(
      this.exercises,
      this.cardio.flatMap((c) => (c.entryId !== entryId ? [c] : c.asked ? [{ ...c, entryId: null, effort: c.asked, note: null, kcal: cardioKcal(c.machine, c.asked, weight) }] : [])),
    );
  }
}

interface DayChoice { focus: PlanFocus; muscles: readonly Muscle[] }

/** What somebody answers in the onboarding, starting from what most people would say. */
export class PlanAnswers {
  routine: Routine | null = null;
  weekdays = new Set<number>();
  /** Days whose muscles were changed by hand. */
  ownDays = new Map<number, DayChoice>();
  sets = 3;
  reps = 10;
  restSeconds = 90;
  repPauseSeconds = 1;
  ramp = true;
  level: TrainingLevel = 'beginner';
  bodyWeightKg = 75;
  stepWeeks = 4;
  weeks = 52;
  startNextMonday = false;
  exerciseIds = new Set<string>();

  /** The answers behind the plan in use, to change some of them. */
  static from(p: Plan) {
    const a = new PlanAnswers(), { routine, sets, reps, restSeconds, repPauseSeconds, ramp, level, bodyWeightKg, stepWeeks, weeks } = p;
    return Object.assign(a, {
      routine, sets, reps, restSeconds, repPauseSeconds, ramp, level, bodyWeightKg, stepWeeks, weeks,
      weekdays: new Set(p.days.map((d) => d.weekday)),
      ownDays: new Map(p.days.map((d) => [d.weekday, { focus: d.focus, muscles: d.muscles }])),
      exerciseIds: new Set(p.days.flatMap((d) => d.exercises.map((e) => e.exerciseId))),
    });
  }

  choose(r: Routine) {
    if (r === this.routine) return;
    this.routine = r;
    this.weekdays = new Set(usualDays[r]);
    this.ownDays = new Map();
  }

  /** The chosen weekdays in order; the split goes round over them. */
  get days(): (DayChoice & { weekday: number })[] {
    const split = routineSplit[this.routine ?? 'custom'];
    return [...this.weekdays].sort((a, b) => a - b).map((day, i) => {
      const focus = split[i % split.length];
      return { weekday: day, ...(this.ownDays.get(day) ?? { focus, muscles: focusMuscles[focus] }) };
    });
  }

  /** In the order of the week. */
  get muscles() {
    return [...new Set(this.days.flatMap((d) => d.muscles))];
  }

  toJson(all: readonly Exercise[], exercises: ReadonlyMap<number, readonly PlanExercise[]> = new Map()) {
    const rank = (e: Exercise) => (favourites.includes(e.slug!) ? favourites.indexOf(e.slug!) : e.custom ? -1 : favourites.length);
    const chosen = all.filter((e) => this.exerciseIds.has(e.id)).sort((a, b) => rank(a) - rank(b));
    const { sets, reps, restSeconds, repPauseSeconds, ramp, level, bodyWeightKg, stepWeeks, weeks } = this;
    return {
      routine: this.routine ?? 'custom',
      days: this.days.map((d) => ({ weekday: weekdayKey(d.weekday), focus: d.focus, muscles: d.muscles, ...(exercises.has(d.weekday) ? { exercises: exercises.get(d.weekday) } : {}) })),
      sets, reps, restSeconds, repPauseSeconds, ramp, level, bodyWeightKg, stepWeeks, weeks,
      ...(this.startNextMonday ? { startsOn: isoDate(plusDays(mondayOf(today()), 7)) } : {}),
      exerciseIds: chosen.map((e) => e.id),
    };
  }
}

/** Found in nearly every gym: ticked from the start, and first to be put in the plan. */
export const favourites = [
  'bench-press', 'incline-dumbbell-press', 'pec-deck', 'cable-fly', 'chest-press',
  'lat-pulldown', 'seated-cable-row', 'barbell-row', 'lat-pullover', 'dumbbell-row',
  'dumbbell-shoulder-press', 'lateral-raise', 'face-pull', 'rear-delt-fly',
  'barbell-curl', 'hammer-curl', 'dumbbell-curl',
  'triceps-pushdown', 'overhead-triceps-extension', 'skull-crusher',
  'wrist-curl',
  'squat', 'leg-press', 'leg-extension', 'romanian-deadlift', 'lying-leg-curl', 'hip-thrust', 'standing-calf-raise', 'seated-calf-raise',
  'cable-crunch', 'hanging-leg-raise', 'crunch',
];
