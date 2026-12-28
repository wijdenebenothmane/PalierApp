import { DestroyRef, ElementRef, inject, signal } from '@angular/core';
import { ago, cap, count, fullDay, isoDate, kg, shortDay, t, tonnage, weekdayLetter } from '../core/i18n';
import { describeSets, equipmentLabel, muscleLabel } from '../core/models';
import { describeWeights } from '../core/plan';

/** What every template may call. They read the language, so a page follows it by itself. */
export abstract class View {
  protected readonly t = t;
  protected readonly kg = kg;
  protected readonly count = count;
  protected readonly tonnage = tonnage;
  protected readonly cap = cap;
  protected readonly ago = ago;
  protected readonly iso = isoDate;
  protected readonly fullDay = fullDay;
  protected readonly shortDay = shortDay;
  protected readonly weekdayLetter = weekdayLetter;
  protected readonly muscleLabel = muscleLabel;
  protected readonly equipmentLabel = equipmentLabel;
  protected readonly describeSets = describeSets;
  protected readonly describeWeights = describeWeights;
}

const query = matchMedia('(prefers-reduced-motion: reduce)');
/** Whether this person prefers things not to move. */
export const still = signal(query.matches);
query.addEventListener('change', () => still.set(query.matches));

/** The size of the component that asks, as it changes. */
export function measured() {
  const host: HTMLElement = inject(ElementRef).nativeElement, size = signal({ width: 0, height: 0 });
  const watch = new ResizeObserver(([{ contentRect: { width, height } }]) => {
    if (width !== size().width || height !== size().height) size.set({ width, height });
  });
  watch.observe(host);
  inject(DestroyRef).onDestroy(() => watch.disconnect());
  return size;
}
