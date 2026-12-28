import { signal } from '@angular/core';
import { Figure } from '../moves/figure';
import { Mistake, Move, Shot, Take } from '../moves/move';
import type { Build } from '../moves/pose';
import { Gear } from '../moves/props';
import { clamp, min, part, sin } from '../moves/space';

/** What the stage is showing: the clock, the point of view and the version played. */
export class Film {
  seconds = 0;
  yaw: number;
  pitch: number;
  swaying = true;
  scrubbing = false;
  readonly playing = signal(true);
  readonly speed = signal(1);
  readonly mistake = signal<Mistake | null>(null);

  /** 0 or 1: the half of the repetition being played. */
  readonly half = signal<number>(0);
  /** Position on the time line, in small steps: the slider need not follow sixty times a second. */
  readonly mark = signal(0);

  /** A slow sway shows that the scene has depth, until someone takes hold of it. */
  private sway = 0;
  private turnTo: number | null = null;
  private before: Mistake | null = null;
  /** From 0 to 1 while one version turns into another. */
  private change = 1;

  constructor(readonly move: Move) {
    ({ yaw: this.yaw, pitch: this.pitch } = move.spec);
  }

  get cycle() { return this.move.cycle(this.mistake()?.flaw); }
  get position() { return (this.seconds % this.cycle) / this.cycle; }
  get view() { return this.yaw + (this.swaying ? 15 * sin(this.sway * 0.45) : 0); }
  get moving() { return (this.playing() && !this.scrubbing) || this.turnTo !== null || this.change < 1; }

  tick(dt: number) {
    this.change = min(1, this.change + dt / 0.5);
    if (this.playing() && !this.scrubbing) {
      this.seconds += dt * this.speed();
      if (this.swaying) this.sway += dt;
    }
    if (this.turnTo !== null) {
      const left = this.turnTo - this.yaw;
      this.yaw += left * min(1, dt * 7);
      if (Math.abs(left) < 0.3) {
        this.yaw = this.turnTo;
        this.turnTo = null;
      }
    }
    this.changed();
  }

  private changed() {
    this.half.set(this.move.half(this.seconds, this.mistake()?.flaw));
    this.mark.set(this.scrubbing ? this.position : Math.round(this.position * 90) / 90);
  }

  seek(position: number) {
    this.seconds = clamp(position, 0, 0.9999) * this.cycle;
    this.changed();
  }

  private hold() {
    if (!this.swaying) return;
    this.yaw = this.view;
    this.swaying = false;
  }

  drag(dx: number, dy: number) {
    this.hold();
    this.turnTo = null;
    this.yaw -= dx * 0.5;
    this.pitch = clamp(this.pitch + dy * 0.35, 0, 70);
  }

  /** A quarter turn around the mannequin. */
  turn() {
    this.hold();
    this.turnTo = (this.turnTo ?? this.yaw) + 90;
  }

  /** Everything to draw now, for somebody of this build: between two versions while one turns into the other. */
  now(plates: readonly number[] | null, build: Build): [Shot, Figure] {
    const { move } = this;
    const version = (m: Mistake | null): [Shot, Figure] => {
      const flaw = m?.flaw ?? null, at = this.position * move.cycle(flaw), effort = move.effort(at, flaw), shot = move.shot(new Take(move.progress(at, flaw), { flaw, plates }));
      const work = new Map([...move.spec.helps.map((r) => [r, effort * 0.6] as const), ...move.spec.works.map((r) => [r, effort] as const)]);
      return [shot, Figure.of(shot.pose, { breath: move.breath(at, flaw), effort: work, build })];
    };
    const to = version(this.mistake());
    if (this.change >= 1) return to;
    const from = version(this.before), k = part(this.change, 0, 1);
    return [new Shot(to[0].pose, Gear.between(from[0].gear, to[0].gear, k)), Figure.between(from[1], to[1], k)];
  }

  /** `still`: at once, for people who do not want things to move. */
  show(m: Mistake | null, still: boolean) {
    if (m === this.mistake()) return;
    const at = this.position;
    this.before = this.mistake();
    this.change = still ? 1 : 0;
    this.mistake.set(m);
    this.seconds = at * this.cycle;
    this.changed();
  }
}
