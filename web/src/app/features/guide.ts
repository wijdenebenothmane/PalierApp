import { Component, DestroyRef, ElementRef, computed, effect, inject, input, signal, untracked, viewChild } from '@angular/core';
import { Router } from '@angular/router';
import type { Progression } from '../core/models';
import { Performer } from '../core/performer';
import { Store } from '../core/store';
import { Actor, OwnFigure, OwnFigureGone, anatomy } from '../moves/actor';
import { Lens } from '../moves/lens';
import { Flaw, Move, Region, Say } from '../moves/move';
import { moves } from '../moves/moves';
import type { V3 } from '../moves/space';
import type { Studio } from '../moves/studio';
import { CastPicker, MovePicture } from '../ui/exercise';
import { platesPerSide } from '../ui/load';
import { Overlay, Overlays } from '../ui/overlays';
import { Icon } from '../ui/parts';
import { View, still } from '../ui/view';
import { Film } from './film';

const regionNames: Record<Region, Say> = {
  none: ['', ''], chest: ['Chest', 'Pectoraux'], lats: ['Lats', 'Grands dorsaux'], traps: ['Traps', 'Trapèzes'], midBack: ['Mid back', 'Milieu du dos'], lowerBack: ['Lower back', 'Lombaires'],
  frontDelt: ['Front of the shoulders', 'Avant des épaules'], sideDelt: ['Side of the shoulders', 'Côté des épaules'], rearDelt: ['Back of the shoulders', 'Arrière des épaules'],
  biceps: ['Biceps', 'Biceps'], triceps: ['Triceps', 'Triceps'], forearms: ['Forearms', 'Avant-bras'], quads: ['Quads', 'Quadriceps'], hamstrings: ['Hamstrings', 'Ischios'], adductors: ['Inner thighs', 'Adducteurs'],
  glutes: ['Glutes', 'Fessiers'], calves: ['Calves', 'Mollets'], abs: ['Abs', 'Abdominaux'], obliques: ['Obliques', 'Obliques'],
};

/** Whether the graphics chip draws. Off once it proved too slow, so that the next guide does not try again. */
let graphics = true;

/** How to do an exercise: a mannequin repeats it in 3D, in good form or making the usual mistakes, next to the instructions. */
@Component({ selector: 'p-guide', imports: [CastPicker, Icon, MovePicture], templateUrl: './guide.html', host: { style: 'display: block' } })
export class Guide extends View {
  readonly slug = input.required<string>();
  readonly name = input.required<string>();
  /** When known, the bar carries the user's next weight. */
  readonly progression = input<Progression | null>(null);

  protected readonly still = still;
  protected readonly move = computed(() => moves.get(this.slug())!);
  protected readonly film = computed(() => {
    const move = this.move();
    return untracked(() => this.begin(move));
  });
  private begin(move: Move) {
    const film = new Film(move);
    if (still()) {
      // Nothing moves until asked: start on the most telling position.
      film.playing.set(false);
      film.swaying = false;
      film.seek((Move.pause * 1.4 + move.firstHalf()) / move.cycle());
    }
    return film;
  }
  protected readonly plates = computed(() => {
    const p = this.progression();
    return p && this.move().spec.bar && p.equipment === 'barbell' && p.nextWeightKg >= 20 && this.slug() !== 't-bar-row' ? platesPerSide(p.nextWeightKg) : null;
  });
  protected readonly steps = computed(() => {
    const m = this.move(), breath = (half: number) => (half === (m.spec.lowerFirst ? 1 : 0) ? this.t('Breathe out', 'Soufflez') : this.t('Breathe in', 'Inspirez'));
    return [
      { half: -1, title: this.t('Getting set', 'La mise en place'), text: this.say(m.spec.setup), breath: null },
      { half: 0, title: this.say(m.firstName), text: this.say(m.spec.go), breath: breath(0) },
      { half: 1, title: this.say(m.secondName), text: this.say(m.spec.back), breath: breath(1) },
    ];
  });
  protected say(s: Say) {
    return this.t(...s);
  }
  protected regions(all: readonly Region[]) {
    return all.map((r, i) => (i ? this.say(regionNames[r]).toLowerCase() : this.say(regionNames[r]))).join(', ');
  }

  private readonly performer = inject(Performer);
  private readonly overlays = inject(Overlays);
  private readonly scene = viewChild.required<ElementRef<HTMLElement>>('scene');
  private readonly live = viewChild.required<ElementRef<HTMLElement>>('live');
  private readonly marks = viewChild.required<ElementRef<HTMLCanvasElement>>('marks');

  /** The first picture is ready. */
  protected readonly prepared = signal(false);
  /** Without the graphics chip there is only the small picture. */
  protected readonly alone = signal(!graphics);
  /** Somebody else is on the way. */
  protected readonly changing = signal(false);
  /** Something changed that no clock shows. */
  protected stale = true;
  protected held: { x: number; y: number } | null = null;

  private studio: Studio | null = null;
  private actor: Actor | null = null;
  private visible = false;
  private gone = false;
  private frame = 0;
  private last = 0;
  private struggle = 0;

  constructor() {
    super();
    const watch = new IntersectionObserver(([e]) => {
      this.visible = e.isIntersecting;
      this.stale = true;
    }, { rootMargin: '60px' });
    effect(() => {
      const el = this.scene().nativeElement;
      watch.observe(el);
    });
    // Another movement: its muscles light up, then it is shown.
    effect(() => {
      this.move();
      untracked(() => {
        this.prepared.set(false);
        void (this.studio ? this.prepare().catch((e) => this.giveUp(e)) : this.open());
      });
    });
    // The other figure takes over, in the middle of the movement.
    effect(() => {
      this.performer.actor();
      if (this.prepared() && !this.changing()) untracked(() => void this.recast());
    });
    effect(() => {
      this.film().mistake();
      this.plates();
      this.stale = true;
    });
    const step = (now: number) => {
      this.frame = requestAnimationFrame(step);
      this.beat(now);
    };
    this.frame = requestAnimationFrame(step);
    inject(DestroyRef).onDestroy(() => {
      this.gone = true;
      cancelAnimationFrame(this.frame);
      watch.disconnect();
    });
  }

  private opening = false;
  private async open() {
    if (!graphics || this.opening) return;
    this.opening = true;
    try {
      this.studio = await this.cast();
      if (!this.gone) await this.prepare();
    } catch (e) {
      this.giveUp(e);
    } finally {
      this.opening = false;
    }
  }

  private async cast(): Promise<Studio> {
    const { openStudio } = await import('../moves/studio'), actor = (this.actor = this.performer.actor());
    try {
      return await openStudio(actor);
    } catch (e) {
      if (actor === anatomy) throw e;
      console.warn('The one chosen cannot come', e);
      if (actor instanceof OwnFigure && e instanceof OwnFigureGone) {
        await this.performer.recover(actor);
        return this.cast();
      }
      // The usual figure is better than none.
      const usual = await openStudio(anatomy);
      this.actor = anatomy;
      this.performer.standIn();
      return usual;
    }
  }

  /** Colours, light and everything compiled, for the movement of now. */
  private async ready(studio: Studio) {
    const film = this.film(), [shot, figure] = film.now(this.plates(), studio.build);
    await studio.prepare(shot, figure, this.lens(400, 400, studio), film.move.glow);
    return !this.gone && film === this.film();
  }

  private async prepare() {
    if (!(await this.ready(this.studio!))) return;
    this.last = 0;
    this.stale = true;
    this.prepared.set(true);
  }

  private async recast() {
    if (!this.studio || this.actor === this.performer.actor()) return;
    this.changing.set(true);
    try {
      const next = await this.cast();
      if (!(await this.ready(next))) return;
      if (!still()) this.leaveTrace();
      this.studio = next;
      this.stale = true;
    } catch (e) {
      console.warn('The figure stays', e);
    } finally {
      this.changing.set(false); // and looks again: perhaps somebody else was chosen meanwhile
    }
  }

  /** The figure before fades out over the new one. */
  private leaveTrace() {
    const canvas = this.paint();
    if (!canvas) return;
    const old = document.createElement('canvas');
    old.className = 'old';
    ({ width: old.width, height: old.height } = canvas);
    old.getContext('2d')!.drawImage(canvas, 0, 0);
    this.live().nativeElement.after(old);
    setTimeout(() => old.remove(), 345);
  }

  /** No graphics chip, or one too slow. The small picture and the instructions remain. */
  private giveUp(why: unknown) {
    console.warn('No 3D here', why);
    graphics = false;
    this.studio = null;
    if (this.gone) return;
    this.prepared.set(false);
    this.alone.set(true);
  }

  private beat(now: number) {
    if (!this.studio || !this.prepared() || !this.visible || document.hidden || !this.overlays.reaches(this.scene().nativeElement)) {
      this.last = 0;
      this.stale = true; // the one canvas may have been elsewhere
      return;
    }
    const film = this.film(), dt = this.last ? (now - this.last) / 1000 : 0;
    this.last = now;
    if (!film.moving && !this.stale) return;
    // The studio lowers its own quality on slow phones. Where not even that helps, there is no real graphics chip.
    this.struggle = dt > 0.12 ? this.struggle + Math.min(dt, 0.6) : Math.max(0, this.struggle - dt);
    if (this.struggle > 3.5) return this.giveUp('too slow');
    if (film.moving) film.tick(Math.min(dt, 0.1));
    this.stale = false;
    this.paint();
  }

  private lens(width: number, height: number, studio: Studio) {
    const film = this.film(), { move } = film;
    return new Lens(move.camera({ yaw: film.view, pitch: film.pitch, aspect: width / height, wide: true, room: studio.room(move) }), width, height);
  }

  private paint() {
    const { studio } = this, { clientWidth: width, clientHeight: height } = this.scene().nativeElement;
    if (!studio || !width) return null;
    const film = this.film(), { move } = film, flaw = film.mistake()?.flaw ?? null, [shot, figure] = film.now(this.plates(), studio.build), lens = this.lens(width, height, studio);
    studio.paint(this.live().nativeElement, lens, Math.min(2.5, Math.max(1.6, devicePixelRatio)), shot, figure, move.effort(film.seconds, flaw));

    const marks = this.marks().nativeElement, ratio = devicePixelRatio, w = Math.round(width * ratio), h = Math.round(height * ratio);
    if (marks.width !== w || marks.height !== h) Object.assign(marks, { width: w, height: h });
    const draw = marks.getContext('2d')!;
    draw.setTransform(ratio, 0, 0, ratio, 0, 0);
    draw.clearRect(0, 0, width, height);
    const disc = (p: V3, r: number) => {
      const at = lens.project(p);
      draw.beginPath();
      draw.arc(at.x, at.y, r, 0, 7);
    };
    if (move.spec.path) {
      draw.fillStyle = '#f1f4f580';
      for (const path of move.trace(flaw as Flaw | null)) for (const p of path) {
        disc(p, 1.6);
        draw.fill();
      }
    }
    const m = film.mistake();
    if (m) {
      draw.lineWidth = 3;
      for (const p of move.look(m.spot, shot.pose)) {
        disc(p, Math.min(width, height) * 0.066);
        draw.fillStyle = '#f0484d33';
        draw.fill();
        draw.strokeStyle = '#f0484d';
        draw.stroke();
      }
    }
    return studio.canvas;
  }

  protected grab(e: PointerEvent) {
    if (!this.prepared() || (e.pointerType === 'mouse' && e.button)) return;
    this.held = { x: e.clientX, y: e.clientY };
    this.scene().nativeElement.setPointerCapture(e.pointerId);
  }
  protected pull(e: PointerEvent) {
    if (!this.held) return;
    this.film().drag(e.clientX - this.held.x, e.clientY - this.held.y);
    this.held = { x: e.clientX, y: e.clientY };
    this.stale = true;
  }
}

/** The guide by itself, over whatever listed the exercise. */
@Component({
  imports: [Guide],
  template: `
    <h2 class="heading mb12">{{ name() }}</h2>
    <p-guide [slug]="slug()" [name]="name()" [progression]="progression()" />
    @if (exerciseId(); as id) {
      <button class="btn outline mt20" style="width: 100%" (click)="router.navigate(['/exercise', id])">{{ t('Your progress on this exercise', 'Vos progrès sur cet exercice') }}</button>
    }
  `,
})
export class GuideSheet extends Overlay<void> {
  readonly slug = input.required<string>();
  readonly name = input.required<string>();
  readonly exerciseId = input<string | null>(null);
  protected readonly router = inject(Router);
  private readonly store = inject(Store);
  protected readonly progression = computed(() => this.store.progressionOf(this.exerciseId()));
}
