import { kg, parseDate, t } from './i18n';

/** Whatever the server or the browser hands over, before it is read. */
export type Json = Record<string, any>;

const dateOrNull = (v: string | null | undefined) => (v ? parseDate(v) : null);
export const oneOf = <T extends string>(values: readonly T[], name: string): T => (values.includes(name as T) ? (name as T) : values[values.length - 1]);

export const MUSCLES = ['chest', 'back', 'shoulders', 'biceps', 'triceps', 'forearms', 'quads', 'hamstrings', 'glutes', 'calves', 'abs', 'cardio'] as const;
export type Muscle = (typeof MUSCLES)[number];
export const muscleLabel = (m: Muscle) =>
  ({
    chest: t('Chest', 'Pectoraux'),
    back: t('Back', 'Dos'),
    shoulders: t('Shoulders', 'Épaules'),
    biceps: 'Biceps',
    triceps: 'Triceps',
    forearms: t('Forearms', 'Avant-bras'),
    quads: t('Quads', 'Quadriceps'),
    hamstrings: t('Hamstrings', 'Ischios'),
    glutes: t('Glutes', 'Fessiers'),
    calves: t('Calves', 'Mollets'),
    abs: t('Abs', 'Abdos'),
    cardio: 'Cardio',
  })[m];

export const EQUIPMENT = ['cable', 'barbell', 'dumbbell', 'kettlebell', 'bodyweight', 'machine'] as const;
export type Equipment = (typeof EQUIPMENT)[number];
export const equipmentLabel = (e: Equipment) =>
  ({
    cable: t('Cable', 'Poulie'),
    machine: 'Machine',
    barbell: t('Barbell', 'Barre'),
    dumbbell: t('Dumbbells', 'Haltères'),
    kettlebell: 'Kettlebell',
    bodyweight: t('Bodyweight', 'Poids du corps'),
  })[e];

const STATUSES = ['ready', 'due', 'stalled', 'comeback', 'building'] as const;
export type Status = (typeof STATUSES)[number];
const ADVICE = ['addWeight', 'deload', 'resume', 'addReps'] as const;
export type Advice = (typeof ADVICE)[number];

export interface User {
  readonly email: string;
  readonly displayName: string;
  readonly language: string;
  readonly timeZone: string;
  /** Changes with the 3D figure they brought. Null without one. */
  readonly figure: string | null;
  readonly reviewDays: number;
  readonly weeklySessionsGoal: number;
  readonly notifyHour: number;
  readonly notificationsEnabled: boolean;
  /** May add exercises for everybody. */
  readonly isAdmin?: boolean;
}

export interface ApiKey { readonly id: string; readonly name: string; readonly prefix: string; readonly createdAt: Date; readonly lastUsedAt: Date | null }
export const readApiKey = (j: Json): ApiKey => ({ id: j['id'], name: j['name'], prefix: j['prefix'], createdAt: parseDate(j['createdAt']), lastUsedAt: dateOrNull(j['lastUsedAt']) });

export interface SetEntry {
  readonly weightKg: number;
  readonly reps: number;
  readonly rpe?: number | null;
  readonly isWarmup?: boolean;
  readonly isAssumed?: boolean;
}
/** Touching a set confirms it. */
export const editedSet = (s: SetEntry, by: Partial<SetEntry>): SetEntry => ({ ...s, ...by, isAssumed: false });
export const setJson = (s: SetEntry) => ({ weightKg: s.weightKg, reps: s.reps, ...(s.rpe != null ? { rpe: s.rpe } : {}), isWarmup: s.isWarmup ?? false, isAssumed: s.isAssumed ?? false });

/** "3 × 10 at 60 kg", or "60 × 10, 10, 8" when sets differ. */
export function describeSets(sets: readonly SetEntry[]) {
  const work = sets.filter((s) => !s.isWarmup);
  if (!work.length) return t('Warm-up only', 'Échauffement seul');
  const groups = new Map<number, number[]>();
  for (const s of work) groups.set(s.weightKg, [...(groups.get(s.weightKg) ?? []), s.reps]);
  return [...groups]
    .map(([weight, all]) => {
      const reps = new Set(all).size === 1 ? `${all.length} × ${all[0]}` : all.join(', ');
      return weight === 0 ? `${reps} reps` : t(`${reps} at ${kg(weight)} kg`, `${reps} à ${kg(weight)} kg`);
    })
    .join('  ·  ');
}

export interface WorkoutExercise {
  readonly exerciseId: string;
  readonly name: string;
  readonly muscle: Muscle;
  readonly equipment: Equipment;
  readonly note?: string | null;
  readonly sets: readonly SetEntry[];
}

/** Reads the muscle and the equipment of anything that has them. */
const kinds = (j: Json) => ({ muscle: oneOf(MUSCLES, j['muscle']), equipment: oneOf(EQUIPMENT, j['equipment']) });

export class Workout {
  readonly date: Date;
  readonly title: string | null;
  readonly notes: string | null;
  readonly fromClaude: boolean;
  readonly exercises: readonly WorkoutExercise[];
  readonly setCount: number;
  readonly volumeKg: number;

  constructor(j: Json) {
    this.date = parseDate(j['date']);
    this.title = j['title'];
    this.notes = j['notes'];
    this.fromClaude = j['source'] === 'claude';
    this.exercises = (j['exercises'] ?? []).map((e: Json) => ({ ...e, ...kinds(e) }));
    this.setCount = j['setCount'];
    this.volumeKg = j['volumeKg'];
  }

  /** The given title, or the muscles trained the most. */
  get name() {
    if (this.title) return this.title;
    const count = new Map<Muscle, number>();
    for (const e of this.exercises) count.set(e.muscle, (count.get(e.muscle) ?? 0) + e.sets.length);
    const top = [...count].sort((a, b) => b[1] - a[1]).slice(0, 2).map(([m]) => muscleLabel(m));
    if (!top.length) return t('Workout', 'Séance');
    return top.length === 1 ? top[0] : t(`${top[0]} and ${top[1].toLowerCase()}`, `${top[0]} et ${top[1].toLowerCase()}`);
  }
}

export interface Exercise {
  readonly id: string;
  readonly name: string;
  /** Known name in the catalogue; it finds the picture and the guide. */
  readonly slug: string | null;
  readonly muscle: Muscle;
  readonly equipment: Equipment;
  /** How much it costs, see `setKcal`. */
  readonly met?: number;
  readonly repMin: number;
  readonly repMax: number;
  readonly reviewDays: number;
  readonly timesDone: number;
  readonly stepKg: number;
  readonly aliases: readonly string[];
  readonly note: string | null;
  readonly muted: boolean;
  /** Custom: only this person has it. Shared: an admin added it for everybody. */
  readonly custom: boolean;
  readonly shared: boolean;
  /** Changes with the photo an admin gave it. Null without one. */
  readonly picture: string | null;
  readonly lastDate: Date | null;
}
export const readExercise = (j: Json) => ({ ...j, ...kinds(j), aliases: j['aliases'] ?? [], shared: j['shared'] ?? false, picture: j['picture'] ?? null, lastDate: dateOrNull(j['lastDate']) }) as Exercise;

export class Progression {
  readonly exerciseId!: string;
  readonly name!: string;
  readonly headline!: string;
  readonly reason!: string;
  readonly headlineWhenDue!: string;
  readonly muscle!: Muscle;
  readonly equipment!: Equipment;
  readonly status!: Status;
  readonly action!: Advice;
  readonly currentWeightKg!: number;
  readonly nextWeightKg!: number;
  readonly stepKg!: number;
  readonly weightWhenDueKg!: number;
  readonly currentReps!: readonly number[];
  readonly targetRepsMin!: number;
  readonly targetRepsMax!: number;
  readonly expectedReps!: number;
  readonly sets!: number;
  readonly daysAtWeight!: number;
  readonly reviewDays!: number;
  readonly dueOn!: Date;
  readonly lastDate!: Date;
  readonly snoozedUntil!: Date | null;
  readonly note!: string | null;
  readonly muted!: boolean;
  readonly needsAttention!: boolean;
  /** The training plan decides about it. */
  readonly planned!: boolean;

  constructor(j: Json) {
    Object.assign(this, j, kinds(j), {
      status: oneOf(STATUSES, j['status']),
      action: oneOf(ADVICE, j['action']),
      dueOn: parseDate(j['dueOn']),
      lastDate: parseDate(j['lastDate']),
      snoozedUntil: dateOrNull(j['snoozedUntil']),
      planned: j['planned'] ?? false,
    });
  }

  /** Due, and upwards: a due exercise can also be one to rebuild with less weight. */
  get readyForMore() {
    return this.needsAttention && this.action === 'addWeight';
  }
  get currentLabel() {
    const reps = this.currentReps.join(', ');
    return this.currentWeightKg === 0 ? `${reps} reps` : `${kg(this.currentWeightKg)} kg × ${reps}`;
  }
  get targetReps() {
    const { targetRepsMin: a, targetRepsMax: b } = this;
    return a === b ? `${a}` : t(`${a} to ${b}`, `${a} à ${b}`);
  }
}

export class Board {
  readonly today: Date;
  readonly exercises: readonly Progression[];
  readonly lastWorkout: Workout | null;
  readonly sessionsThisWeek: number;

  constructor(j: Json) {
    this.today = parseDate(j['today']);
    this.exercises = (j['exercises'] ?? []).map((e: Json) => new Progression(e));
    this.lastWorkout = j['lastWorkout'] ? new Workout(j['lastWorkout']) : null;
    this.sessionsThisWeek = j['sessionsThisWeek'];
  }

  get due() {
    return this.exercises.filter((p) => p.needsAttention);
  }
  get building() {
    return this.exercises.filter((p) => !p.needsAttention && p.status !== 'comeback');
  }
  get resting() {
    return this.exercises.filter((p) => !p.needsAttention && p.status === 'comeback');
  }
}

export interface PersonalRecord { readonly exerciseId: string; readonly exerciseName: string; readonly date: Date; readonly text: string }
const readRecord = (j: Json) => ({ ...j, date: parseDate(j['date']) }) as PersonalRecord;

export interface LoggedExercise {
  readonly said: string;
  readonly exercise: Exercise;
  readonly isNew: boolean;
  readonly similar: readonly { id: string; name: string }[];
  readonly sets: readonly SetEntry[];
  readonly previous: readonly SetEntry[] | null;
  readonly previousDate: Date | null;
  readonly assumptions: readonly string[];
  readonly warnings: readonly string[];
  readonly records: readonly PersonalRecord[];
  /** What was probably meant, when the reps look like a slip. */
  readonly suggestedReps: number | null;
  readonly next: Progression | null;
}
export const readLogged = (j: Json) =>
  ({
    ...j,
    exercise: readExercise(j['exercise']),
    previous: j['previous']?.sets ?? null,
    previousDate: dateOrNull(j['previous']?.date),
    records: j['records'].map(readRecord),
    next: j['next'] ? new Progression(j['next']) : null,
  }) as unknown as LoggedExercise;

export interface SessionPoint { readonly date: Date; readonly topWeightKg: number; readonly e1RmKg: number; readonly sets: readonly SetEntry[] }
export interface WeightStep { readonly from: Date; readonly to: Date; readonly weightKg: number; readonly sessions: number }

export interface ExerciseDetail {
  readonly exercise: Exercise;
  readonly progression: Progression | null;
  readonly sessions: readonly SessionPoint[];
  readonly steps: readonly WeightStep[];
  readonly records: readonly PersonalRecord[];
  /** Instructions of an added exercise. The catalogue's have the 3D guide. */
  readonly howTo: readonly string[];
  readonly animationUrl: string | null;
  /** Who made the photo, and the page it is from. Null when an admin took it. */
  readonly pictureCredit: string | null;
  readonly picturePage: string | null;
}
export const readDetail = (j: Json) =>
  ({
    ...j,
    exercise: readExercise(j['exercise']),
    progression: j['progression'] ? new Progression(j['progression']) : null,
    sessions: j['sessions'].map((s: Json) => ({ ...s, date: parseDate(s['date']) })),
    steps: j['steps'].map((s: Json) => ({ ...s, from: parseDate(s['from']), to: parseDate(s['to']) })),
    records: j['records'].map(readRecord),
    howTo: j['howTo'] ?? [],
  }) as unknown as ExerciseDetail;

export interface Week { readonly start: Date; readonly sessions: number; readonly sets: number; readonly volumeKg: number }
export interface MuscleLoad { readonly muscle: Muscle; readonly setsThisWeek: number; readonly weeklyAverage: number }
export interface Climb { readonly date: Date; readonly exerciseId: string; readonly name: string; readonly fromKg: number; readonly toKg: number }

export interface Stats {
  readonly today: Date;
  readonly weeks: readonly Week[];
  readonly muscles: readonly MuscleLoad[];
  /** Sets by date, as in the address of a workout. */
  readonly days: ReadonlyMap<string, number>;
  readonly streakWeeks: number;
  readonly weeklySessionsGoal: number;
  readonly totalWorkouts: number;
  readonly climbsLast30Days: number;
  readonly totalVolumeKg: number;
  readonly climbs: readonly Climb[];
  readonly records: readonly PersonalRecord[];
}
export const readStats = (j: Json) =>
  ({
    ...j,
    today: parseDate(j['today']),
    weeks: j['weeks'].map((w: Json) => ({ ...w, start: parseDate(w['start']) })),
    muscles: j['muscles'].map((m: Json) => ({ ...m, muscle: oneOf(MUSCLES, m['muscle']) })),
    days: new Map(j['days'].map((d: Json) => [d['date'], d['sets']])),
    climbs: j['climbs'].map((c: Json) => ({ ...c, date: parseDate(c['date']) })),
    records: j['records'].map(readRecord),
  }) as unknown as Stats;
