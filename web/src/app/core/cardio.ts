import { isoDate, kg, parseDate, t } from './i18n';
import type { Json } from './models';

export const FIELDS = ['speedKmh', 'inclinePercent', 'level', 'cadence', 'watts', 'distanceKm', 'floors', 'heartRate', 'kcal'] as const;
export type CardioField = (typeof FIELDS)[number];
/** How long and how hard. Only the minutes are always there. */
export type CardioEffort = { readonly minutes: number } & { readonly [F in CardioField]?: number | null };

/** The settings of a machine: always asked for, or when wanted. */
export interface CardioMachine {
  readonly slug: string;
  readonly name: readonly [en: string, fr: string];
  readonly main: readonly CardioField[];
  readonly more: readonly CardioField[];
  /** Where to begin the first time. */
  readonly start: CardioEffort;
}

const measured = ['heartRate', 'kcal'] as const;
const bike = { main: ['level', 'cadence'], more: ['watts', 'distanceKm', ...measured] } as const;
const erg = { main: ['level', 'cadence', 'distanceKm'], more: ['watts', ...measured] } as const;

/** The server has the same machines in CardioCatalog.cs, and the Flutter app in core/cardio.dart. */
export const CARDIO: readonly CardioMachine[] = [
  { slug: 'treadmill', name: ['Treadmill', 'Tapis de course'], main: ['speedKmh', 'inclinePercent'], more: ['distanceKm', ...measured], start: { minutes: 20, speedKmh: 8, inclinePercent: 1 } },
  { slug: 'incline-walk', name: ['Incline walk', 'Marche inclinée'], main: ['speedKmh', 'inclinePercent'], more: ['distanceKm', ...measured], start: { minutes: 30, speedKmh: 5, inclinePercent: 10 } },
  { slug: 'upright-bike', name: ['Upright bike', 'Vélo droit'], ...bike, start: { minutes: 20, level: 5, cadence: 70 } },
  { slug: 'spin-bike', name: ['Spin bike', 'Vélo de spinning'], ...bike, start: { minutes: 30, level: 8, cadence: 80 } },
  { slug: 'recumbent-bike', name: ['Recumbent bike', 'Vélo semi-allongé'], ...bike, start: { minutes: 20, level: 5, cadence: 65 } },
  { slug: 'air-bike', name: ['Air bike', 'Vélo à air'], main: ['cadence'], more: ['watts', 'distanceKm', ...measured], start: { minutes: 10, cadence: 55 } },
  { slug: 'elliptical', name: ['Elliptical', 'Vélo elliptique'], main: ['level', 'cadence'], more: ['inclinePercent', 'distanceKm', ...measured], start: { minutes: 20, level: 5, cadence: 60 } },
  { slug: 'stair-climber', name: ['Stair climber', "Simulateur d'escalier"], main: ['level'], more: ['cadence', 'floors', ...measured], start: { minutes: 15, level: 5 } },
  { slug: 'rowing-machine', name: ['Rowing machine', 'Rameur'], ...erg, start: { minutes: 15, level: 5, cadence: 24, distanceKm: 3 } },
  { slug: 'ski-machine', name: ['Ski machine', 'Machine de ski'], ...erg, start: { minutes: 10, level: 5, cadence: 35, distanceKm: 2 } },
];

/** One the app does not know yet still has a name and its minutes. */
export const machineOf = (slug: string): CardioMachine => CARDIO.find((m) => m.slug === slug) ?? { slug, name: [slug, slug], main: [], more: FIELDS, start: { minutes: 20 } };
export const machineName = (slug: string) => t(...machineOf(slug).name);

/** What a setting is called on that machine, and how it moves. `start`: when it is added. */
export function fieldOf(field: CardioField, slug: string): { label: string; unit?: string; step: number; max: number; start: number } {
  const strokes = slug === 'rowing-machine' || slug === 'ski-machine', stairs = slug === 'stair-climber';
  switch (field) {
    case 'speedKmh': return { label: t('Speed', 'Vitesse'), unit: 'km/h', step: 0.5, max: 60, start: 6 };
    case 'inclinePercent': return { label: t('Incline', 'Inclinaison'), unit: '%', step: 0.5, max: 40, start: 5 };
    case 'level': return { label: strokes ? t('Damper', 'Volet') : stairs ? t('Level', 'Niveau') : t('Resistance', 'Résistance'), step: 1, max: strokes ? 10 : 50, start: 5 };
    case 'cadence':
      return strokes ? { label: t('Strokes', 'Cadence'), unit: t('/min', 'coups/min'), step: 1, max: 100, start: 24 }
        : stairs ? { label: t('Steps', 'Marches'), unit: '/min', step: 5, max: 200, start: 60 }
        : { label: t('Cadence', 'Cadence'), unit: t('rpm', 'tr/min'), step: 5, max: 200, start: 60 };
    case 'watts': return { label: t('Power', 'Puissance'), unit: 'W', step: 10, max: 2000, start: 100 };
    case 'distanceKm': return { label: 'Distance', unit: 'km', step: 0.1, max: 300, start: 3 };
    case 'floors': return { label: t('Floors', 'Étages'), step: 1, max: 1000, start: 30 };
    case 'heartRate': return { label: t('Heart rate', 'Fréquence cardiaque'), unit: 'bpm', step: 5, max: 250, start: 130 };
    case 'kcal': return { label: t('Calories on the machine', 'Calories de la machine'), unit: 'kcal', step: 10, max: 9999, start: 100 };
  }
}

/** "15 min", "1 h 05". */
export const durationLabel = (minutes: number) => (minutes < 60 ? `${kg(minutes)} min` : `${Math.floor(minutes / 60)} h ${String(Math.round(minutes % 60)).padStart(2, '0')}`);

/** "15 min · 5 km/h · 4.5 %". */
export function describeEffort(slug: string, e: CardioEffort) {
  const { main, more } = machineOf(slug);
  const parts = [...main, ...more].flatMap((f) => {
    const value = e[f];
    if (value == null || f === 'kcal' || (f === 'inclinePercent' && value === 0)) return [];
    const { label, unit } = fieldOf(f, slug);
    return [unit ? `${kg(value)} ${unit}` : `${label.toLowerCase()} ${kg(value)}`];
  });
  return [durationLabel(e.minutes), ...parts].join(' · ');
}

/** Given, or worked out from the speed. */
export const distanceOf = (e: CardioEffort) => e.distanceKm ?? (e.speedKmh ? (e.speedKmh * e.minutes) / 60 : null);
const speedOf = (e: CardioEffort) => e.speedKmh ?? (e.distanceKm ? (e.distanceKm * 60) / e.minutes : null);

const clamp = (v: number, least: number, most: number) => Math.min(most, Math.max(least, v));

/** The same as the server in CardioEnergy.cs, which explains it: to show the calories while one types, and without a connection. */
function met(slug: string, e: CardioEffort, weight: number) {
  const { minutes, level, cadence } = e, pace = (usual: number) => clamp((cadence ?? usual) / usual, 0.5, 1.6);
  let watts = e.watts;
  switch (slug) {
    case 'treadmill':
    case 'incline-walk': {
      const speed = speedOf(e) ?? 5, v = (speed * 1000) / 60, grade = (e.inclinePercent ?? 0) / 100;
      const walk = 0.1 * v + 1.8 * v * grade, run = 0.2 * v + 0.9 * v * grade;
      return (walk + (run - walk) * clamp((speed - 6) / 2, 0, 1) + 3.5) / 3.5;
    }
    case 'elliptical':
      return 1 + (3 + 0.3 * (level ?? 5) + 0.1 * (e.inclinePercent ?? 0)) * pace(60);
    case 'stair-climber':
      return (0.56 * (cadence ?? 20 + 8 * (level ?? 5)) + 3.5) / 3.5;
    case 'rowing-machine':
    case 'ski-machine': {
      if (watts == null && e.distanceKm) watts = 2.8 / ((minutes * 60) / (e.distanceKm * 1000)) ** 3;
      const usual = slug === 'rowing-machine' ? 24 : 35;
      return watts != null ? (3.4416 * watts + 3.779 * weight) / weight : Math.max(3, 7 + ((cadence ?? usual) - usual) * 0.25);
    }
    default:
      if (watts != null) return ((10.8 * watts) / weight + 7) / 3.5;
      return slug === 'air-bike' ? Math.max(3, 8.5 + ((cadence ?? 60) - 60) * 0.15) : 1 + (2.5 + 0.4 * (level ?? 5)) * pace(70) * (slug === 'recumbent-bike' ? 0.9 : 1);
  }
}
export const cardioKcal = (slug: string, e: CardioEffort, weight: number) => Math.round(e.kcal ?? (clamp(met(slug, e, weight), 1, 25) * weight * e.minutes) / 60);

/** One go on a machine. */
export interface CardioEntry {
  readonly id: string;
  readonly date: Date;
  readonly machine: string;
  readonly effort: CardioEffort;
  readonly note: string | null;
  /** The cardio of the plan it ticks off. */
  readonly planCardioId: string | null;
}
export const readCardio = (j: Json): CardioEntry => ({ id: j['id'], date: parseDate(j['date']), machine: j['machine'], effort: j['effort'], note: j['note'] ?? null, planCardioId: j['planCardioId'] ?? null });
export const cardioJson = ({ date, machine, effort, note, planCardioId }: CardioEntry) => ({ date: isoDate(date), machine, effort, note, planCardioId });

export interface CardioRecord { readonly label: string; readonly value: string; readonly date: Date }

/** The best of each kind on one machine, the longest time first. */
export function cardioRecords(slug: string, entries: readonly CardioEntry[], weight: number): CardioRecord[] {
  const own = entries.filter((e) => e.machine === slug), { main, more } = machineOf(slug), has = (f: CardioField) => main.includes(f) || more.includes(f);
  const best = (label: string, of: (e: CardioEffort) => number | null | undefined, say: (v: number) => string): CardioRecord[] => {
    let top: CardioEntry | null = null, most = 0;
    // The first to get there keeps it.
    for (const e of [...own].sort((a, b) => a.date.getTime() - b.date.getTime())) {
      const value = of(e.effort) ?? 0;
      if (value > most) [top, most] = [e, value];
    }
    return top ? [{ label, value: say(most), date: top.date }] : [];
  };
  return [
    ...best(t('Longest time', 'Temps max'), (e) => e.minutes, durationLabel),
    ...best(t('Distance', 'Distance max'), distanceOf, (v) => `${kg(Math.round(v * 100) / 100)} km`),
    ...(has('speedKmh') ? best(t('Top speed', 'Vitesse max'), (e) => e.speedKmh, (v) => `${kg(v)} km/h`) : []),
    ...(has('inclinePercent') ? best(t('Steepest', 'Inclinaison max'), (e) => e.inclinePercent, (v) => `${kg(v)} %`) : []),
    ...(has('level') ? best(t('Highest level', 'Niveau max'), (e) => e.level, kg) : []),
    ...(has('watts') ? best(t('Power', 'Puissance max'), (e) => e.watts, (v) => `${kg(v)} W`) : []),
    ...best(t('Calories', 'Calories max'), (e) => cardioKcal(slug, e, weight), (v) => `${v} kcal`),
  ];
}
/** The longest time before this one, or null the first time. */
export function longestBefore(slug: string, entries: readonly CardioEntry[], except?: string) {
  const times = entries.filter((e) => e.machine === slug && e.id !== except).map((e) => e.effort.minutes);
  return times.length ? Math.max(...times) : null;
}

/** Cardio of a weekday of the plan. */
export interface PlanCardio { readonly key: string; readonly machine: string; readonly effort: CardioEffort; readonly at: number }

/** Cardio on one date: `effort` is what was done or, until then, what is asked. */
export interface PlannedCardio {
  readonly planCardioId: string | null;
  readonly entryId: string | null;
  readonly machine: string;
  readonly asked: CardioEffort | null;
  readonly effort: CardioEffort;
  readonly at: number;
  readonly kcal: number;
  readonly note: string | null;
  /** The day was closed without it. */
  readonly skipped?: boolean;
}
export const isLeftOut = (c: PlannedCardio) => !!c.skipped && !c.entryId;

/** The exercises of a day with its cardio at its places among them. */
export function interleave<E, C extends { readonly at: number }>(exercises: readonly E[], cardio: readonly C[]) {
  const all: { exercise: E | null; cardio: C | null }[] = exercises.map((exercise) => ({ exercise, cardio: null }));
  for (const c of [...cardio].sort((a, b) => a.at - b.at)) all.splice(Math.min(c.at, all.length), 0, { exercise: null, cardio: c });
  return all;
}
