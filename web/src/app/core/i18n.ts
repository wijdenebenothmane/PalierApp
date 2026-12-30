import { signal } from '@angular/core';

export type Lang = 'en' | 'fr';
const key = 'palier.lang';

/** What the browser keeps for this site; a private window may refuse. */
export const kept = {
  read(name: string) {
    try {
      return localStorage.getItem(name);
    } catch {
      return null;
    }
  },
  write(name: string, value: string) {
    try {
      localStorage.setItem(name, value);
    } catch {
      // Then it only lasts as long as the page.
    }
  },
  /** What is kept under names that begin like this. */
  names(start: string) {
    try {
      return Object.keys(localStorage).filter((name) => name.startsWith(start));
    } catch {
      return [];
    }
  },
  remove(name: string) {
    try {
      localStorage.removeItem(name);
    } catch {
      // Nothing was kept.
    }
  },
};

const saved = kept.read(key);

/** Interface language. Both versions of a sentence sit side by side where they are used: t('Save', 'Enregistrer'). */
export const lang = signal<Lang>(saved === 'en' || saved === 'fr' ? saved : navigator.language.startsWith('fr') ? 'fr' : 'en');

export function setLang(to: string) {
  if (to === lang() || (to !== 'en' && to !== 'fr')) return;
  lang.set(to);
  kept.write(key, to);
}

/** French puts a space before : ; ! ? and inside « », which must never end up at the start or end of a line. */
export const t = (en: string, fr: string) => (lang() === 'fr' ? fr.replace(/(«) | ([»:;!?])/g, (_, open, close) => (open ? '«\u00A0' : '\u00A0' + close)) : en);

/** 62.5 → "62.5" / "62,5"; 60.0 → "60". */
export function kg(value: number) {
  const s = Number.isInteger(value) ? String(value) : value.toFixed(2).replace(/\.?0+$/, '');
  return lang() === 'fr' ? s.replace('.', ',') : s;
}

export const count = (value: number) => new Intl.NumberFormat(lang()).format(Math.round(value));

/** Big totals: 1 240 kg, 12.4 t. */
export const tonnage = (value: number) => (value >= 10000 ? `${kg(Math.round(value / 100) / 10)} t` : `${count(value)} kg`);

export const cap = (s: string) => (s ? s[0].toUpperCase() + s.slice(1) : s);

const formats = new Map<string, Intl.DateTimeFormat>();
function piece(d: Date, options: Intl.DateTimeFormatOptions) {
  const id = lang() + JSON.stringify(options);
  let f = formats.get(id);
  if (!f) formats.set(id, (f = new Intl.DateTimeFormat(lang() === 'fr' ? 'fr-FR' : 'en-US', options)));
  return f.format(d);
}
export const dayName = (d: Date) => piece(d, { weekday: 'long' });
const month = (d: Date) => piece(d, { month: 'long' });

export const fullDay = (d: Date) => cap(`${dayName(d)} ${d.getDate()} ${month(d)}`);
export const shortDay = (d: Date) => `${d.getDate()} ${piece(d, { month: 'short' })}`;
export const monthName = (d: Date) => cap(`${month(d)} ${d.getFullYear()}`);
export const weekdayLetter = (d: Date) => piece(d, { weekday: 'narrow' }).toUpperCase();
export const shortWeekday = (d: Date) => piece(d, { weekday: 'short' });

/** "today", "yesterday", "5 days ago", "3 Dec". */
export function ago(date: Date, now: Date) {
  const days = daysBetween(date, now);
  if (days === 0) return t('today', "aujourd'hui");
  if (days === 1) return t('yesterday', 'hier');
  if (days < 14) return t(`${days} days ago`, `il y a ${days} jours`);
  return t(`on ${shortDay(date)}`, `le ${shortDay(date)}`);
}

// Dates are midnights of this device.
export const daysBetween = (a: Date, b: Date) => (Date.UTC(b.getFullYear(), b.getMonth(), b.getDate()) - Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())) / 864e5;
export const isoDate = (d: Date) => `${String(d.getFullYear()).padStart(4, '0')}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
export const plusDays = (d: Date, days: number) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + days);
export const today = () => plusDays(new Date(), 0);
export const sameDay = (a: Date, b: Date) => isoDate(a) === isoDate(b);
/** Monday = 1 to Sunday = 7. */
export const weekday = (d: Date) => d.getDay() || 7;
export const mondayOf = (d: Date) => plusDays(d, 1 - weekday(d));

/** "2026-12-28", or a date with its hour. */
export function parseDate(s: string) {
  const m = /^(\d{4})-(\d\d)-(\d\d)$/.exec(s);
  return m ? new Date(+m[1], +m[2] - 1, +m[3]) : new Date(s);
}
/** The date in an address, or null for anything else. */
export function dateIn(s: string | null | undefined) {
  if (!s || !/^\d{4}-\d\d-\d\d$/.test(s)) return null;
  const d = parseDate(s);
  return isoDate(d) === s ? d : null;
}
