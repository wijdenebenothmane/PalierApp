import { Component, computed, input } from '@angular/core';

/** An outline, or a word with its baseline at x and y. Colours may be those of the theme: `var(--blue)`. */
export interface Shape {
  d?: string;
  text?: string;
  x?: number;
  y?: number;
  size?: number;
  type?: string;
  anchor?: 'start' | 'middle' | 'end';
  fill?: string;
  stroke?: string;
  width?: number;
  opacity?: number;
}

const n = (x: number) => +x.toFixed(2);

export function box(x: number, y: number, w: number, h: number, r = 0, bottom = r) {
  r = Math.max(0, Math.min(r, w / 2, h / 2));
  bottom = Math.min(bottom, r);
  const arc = (r: number, dx: number, dy: number) => (r ? `a${n(r)} ${n(r)} 0 0 1 ${n(dx * r)} ${n(dy * r)}` : '');
  return `M${n(x + r)} ${n(y)}h${n(w - 2 * r)}${arc(r, 1, 1)}v${n(h - r - bottom)}${arc(bottom, -1, 1)}h${n(2 * bottom - w)}${arc(bottom, -1, -1)}v${n(r + bottom - h)}${arc(r, 1, -1)}z`;
}
export const disc = (x: number, y: number, r: number) => `M${n(x - r)} ${n(y)}a${n(r)} ${n(r)} 0 1 0 ${n(2 * r)} 0a${n(r)} ${n(r)} 0 1 0 ${n(-2 * r)} 0z`;
export const line = (points: readonly (readonly [number, number])[], close = false) => 'M' + points.map(([x, y]) => `${n(x)} ${n(y)}`).join('L') + (close ? 'z' : '');

/** From `a` at 0 to `b` at 1. */
export const blend = (a: string, b: string, k: number) => (k <= 0 ? a : k >= 1 ? b : `color-mix(in srgb, ${b} ${(k * 100).toFixed(1)}%, ${a})`);

/** Where the baseline of Archivo lies in a line of this height, from its middle. */
export const baseline = 0.307;

/** Shapes one over the other. */
@Component({
  selector: 'p-drawing',
  template: `
    <svg [attr.viewBox]="view()" aria-hidden="true">
      @for (s of shapes(); track $index) {
        @if (s.text !== undefined) {
          <text [class]="s.type ?? 'load'" [attr.x]="s.x" [attr.y]="s.y" [style.font-size.px]="s.size" [style.text-anchor]="s.anchor ?? 'middle'" [style.fill]="s.fill" [style.opacity]="s.opacity">{{ s.text }}</text>
        } @else {
          <path [attr.d]="s.d" [style.fill]="s.fill ?? 'none'" [style.stroke]="s.stroke" [style.stroke-width]="s.width" [style.opacity]="s.opacity" stroke-linecap="round" stroke-linejoin="round" />
        }
      }
    </svg>
  `,
})
export class Drawing {
  readonly shapes = input.required<readonly Shape[]>();
  readonly width = input.required<number>();
  readonly height = input.required<number>();
  protected readonly view = computed(() => `0 0 ${this.width()} ${this.height()}`);
}
