import { ApplicationRef, Component, Directive, ElementRef, inject, input, output, signal } from '@angular/core';
import type { IconName } from './icons';
import { Icon } from './parts';
import { still } from './view';

export interface SwipeAction { readonly icon: IconName; readonly label: string; readonly tone: 'blue' | 'green' | 'red' }

/**
 * A row to push aside: to the right for one thing, to the left for another, which shows underneath.
 * Whatever a swipe does can also be done with a button: not everybody can swipe.
 */
@Component({
  selector: 'p-swipe',
  imports: [Icon],
  template: `
    @if (x() > 0 && right(); as a) {<div class="under" [class]="a.tone" [class.sure]="far()" aria-hidden="true"><p-icon [name]="a.icon" /><span class="small-strong">{{ a.label }}</span></div>}
    @if (x() < 0 && left(); as a) {<div class="under end" [class]="a.tone" [class.sure]="far()" aria-hidden="true"><span class="small-strong">{{ a.label }}</span><p-icon [name]="a.icon" /></div>}
    <div class="front" [class.free]="!held()" [style.transform]="x() ? 'translateX(' + x() + 'px)' : null"><ng-content /></div>
  `,
  styles: `
    :host { display: block; position: relative; overflow: hidden; touch-action: pan-y; }
    .front { position: relative; background: var(--panel); }
    .front.free { transition: transform 0.2s var(--curve); }
    .under { position: absolute; inset: 0; display: flex; align-items: center; gap: 8px; padding: 0 20px; color: var(--panel); }
    .under.end { justify-content: flex-end; }
    .under > * { opacity: 0.7; transition: opacity 0.15s, transform 0.15s; }
    .under.sure > * { opacity: 1; transform: scale(1.08); }
    .blue { background: var(--blue); } .green { background: var(--green); } .red { background: var(--red); }
  `,
  host: {
    '(pointerdown)': 'down($event)',
    '(pointermove)': 'move($event)',
    '(pointerup)': 'up()',
    '(pointercancel)': 'cancel()',
    '(dragstart)': '$event.preventDefault()',
  },
})
export class SwipeRow {
  readonly right = input<SwipeAction | null>(null);
  readonly left = input<SwipeAction | null>(null);
  /** Whether the row leaves at once when pushed to the left, or waits for an answer in its place. */
  readonly leaves = input(true);
  readonly swipedRight = output();
  readonly swipedLeft = output();

  private readonly host: HTMLElement = inject(ElementRef).nativeElement;
  protected readonly x = signal(0);
  protected readonly held = signal(false);
  protected readonly far = () => Math.abs(this.x()) > this.enough();
  private from: { x: number; y: number } | null = null;

  constructor() {
    // The end of a swipe is not a touch on what lies under the finger.
    this.host.addEventListener('click', (e) => {
      if (!this.swiped) return;
      e.stopPropagation();
      e.preventDefault();
    }, true);
  }
  private swiped = false;

  private enough() {
    return Math.min(130, this.host.offsetWidth * 0.3);
  }
  protected down(e: PointerEvent) {
    this.swiped = false;
    const busy = (e.target as Element).closest('input, textarea, .grip, [popover]');
    this.from = e.isPrimary && e.button === 0 && !busy ? { x: e.clientX, y: e.clientY } : null;
  }
  protected move(e: PointerEvent) {
    if (!this.from || !e.isPrimary) return;
    const across = e.clientX - this.from.x, along = Math.abs(e.clientY - this.from.y);
    if (!this.held()) {
      if (along > 10 && along > Math.abs(across)) this.from = null;
      if (Math.abs(across) < 12 || !this.from) return;
      this.host.setPointerCapture(e.pointerId);
      this.held.set(true);
      this.swiped = true;
    }
    const was = this.far();
    this.x.set(across > 0 ? (this.right() ? across : across * 0.12) : this.left() ? across : across * 0.12);
    if (!was && this.far()) navigator.vibrate?.(10);
  }
  protected up() {
    const x = this.x(), sure = this.held() && this.far();
    this.from = null;
    this.held.set(false);
    if (!sure || (x > 0 ? !this.right() : !this.left())) return this.x.set(0);
    if (x > 0 || !this.leaves()) {
      this.x.set(0);
      return x > 0 ? this.swipedRight.emit() : this.swipedLeft.emit();
    }
    this.x.set(-this.host.offsetWidth);
    setTimeout(() => {
      this.swipedLeft.emit();
      // Still here when whoever listens kept it.
      this.x.set(0);
    }, still() ? 0 : 170);
  }
  protected cancel() {
    this.from = null;
    this.held.set(false);
    this.x.set(0);
  }
}

/** A list whose children are put in another order by their `.grip`, or with the arrow keys on it. */
@Directive({ selector: '[pSort]', host: { '(pointerdown)': 'down($event)', '(keydown)': 'key($event)' } })
export class Sortable {
  readonly sorted = output<{ from: number; to: number }>();
  private readonly host: HTMLElement = inject(ElementRef).nativeElement;
  private readonly app = inject(ApplicationRef);

  private held(e: Event) {
    const grip = (e.target as Element).closest<HTMLElement>('.grip'), items = [...this.host.children] as HTMLElement[];
    return { grip, items, from: grip ? items.findIndex((i) => i.contains(grip)) : -1 };
  }

  protected key(e: KeyboardEvent) {
    const by = e.key === 'ArrowUp' ? -1 : e.key === 'ArrowDown' ? 1 : 0, { items, from } = this.held(e), to = from + by;
    if (!by || from < 0) return;
    e.preventDefault();
    if (to < 0 || to >= items.length) return;
    this.sorted.emit({ from, to });
    this.app.tick();
    this.host.children[to].querySelector<HTMLElement>('.grip')?.focus();
  }

  protected down(e: PointerEvent) {
    const { grip, items, from } = this.held(e);
    if (!grip || from < 0 || e.button !== 0) return;
    e.preventDefault();
    grip.setPointerCapture(e.pointerId);
    const item = items[from], top = () => this.host.getBoundingClientRect().top, start = e.clientY - top();
    const places = items.map((i) => ({ top: i.offsetTop, height: i.offsetHeight }));
    // What the others move by to make room: the height of this one and the gap after it.
    const room = items.length > 1 ? (from > 0 ? places[from].top + places[from].height - places[from - 1].top - places[from - 1].height : places[1].top - places[0].top) : 0;
    let to = from, y = e.clientY, frame = 0;
    item.classList.add('lifted');

    const place = () => {
      const by = y - top() - start, middle = places[from].top + places[from].height / 2 + by;
      to = places.reduce((n, p, i) => n + (i !== from && middle > p.top + p.height / 2 ? 1 : 0), 0);
      items.forEach((i, n) => {
        if (n === from) return void (i.style.transform = `translateY(${by}px)`);
        i.style.transition = 'transform 0.18s var(--curve)';
        i.style.transform = n > from && n <= to ? `translateY(${-room}px)` : n < from && n >= to ? `translateY(${room}px)` : '';
      });
    };
    // A long list goes along when held near an edge.
    const follow = () => {
      const by = y < 90 ? y - 90 : y > innerHeight - 130 ? y - innerHeight + 130 : 0;
      if (by) {
        scrollBy(0, by / 7);
        place();
      }
      frame = requestAnimationFrame(follow);
    };
    const move = (m: PointerEvent) => {
      y = m.clientY;
      place();
    };
    const end = (up: PointerEvent) => {
      cancelAnimationFrame(frame);
      grip.removeEventListener('pointermove', move);
      grip.removeEventListener('pointerup', end);
      grip.removeEventListener('pointercancel', end);
      if (up.type === 'pointerup' && to !== from) {
        this.sorted.emit({ from, to });
        this.app.tick();
      }
      item.classList.remove('lifted');
      for (const i of items) i.style.transform = i.style.transition = '';
    };
    grip.addEventListener('pointermove', move);
    grip.addEventListener('pointerup', end);
    grip.addEventListener('pointercancel', end);
    follow();
  }
}
/** `list` with one of its members elsewhere. */
export const moved = <T>(list: readonly T[], { from, to }: { from: number; to: number }) => list.toSpliced(from, 1).toSpliced(to, 0, list[from]);

/** What to hold to move a row of a `pSort` list. */
@Component({ selector: 'button[pGrip]', imports: [Icon], template: `<p-icon name="drag_indicator" />`, host: { type: 'button', class: 'grip' } })
export class Grip {}
