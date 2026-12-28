import { Component, ElementRef, afterNextRender, inject, DestroyRef } from '@angular/core';
import { Random } from '../moves/random';

/** Snow falling behind what stands on a tile. It lies still for people who asked for less motion, and stops when out of sight. */
@Component({ selector: 'p-snow', template: '<canvas aria-hidden="true"></canvas>', styles: ':host { position: absolute; inset: 0; } canvas { display: block; width: 100%; height: 100%; }' })
export class Snow {
  constructor() {
    const host: HTMLElement = inject(ElementRef).nativeElement, destroyed = inject(DestroyRef);
    afterNextRender(() => {
      const canvas = host.querySelector('canvas')!, c = canvas.getContext('2d')!, calm = matchMedia('(prefers-reduced-motion: reduce)');
      const random = new Random(20), next = () => random.double();
      // The nearer a flake, the bigger, brighter and faster.
      const flakes = Array.from({ length: 120 }, () => ({ x: next(), y: next(), near: next() ** 1.6, phase: next() * 2 * Math.PI, pace: 0.4 + next() * 0.6 }));
      let width = 0, height = 0, frame = 0, seen = false;
      const draw = (ms: number) => {
        const s = calm.matches ? 0 : ms / 1000;
        c.clearRect(0, 0, width, height);
        c.fillStyle = '#eef4f8';
        for (const f of flakes.slice(0, Math.round((width * height) / 2400))) {
          const r = 0.8 + 1.9 * f.near, y = ((f.y * (height + 8) + s * (12 + 26 * f.near)) % (height + 8)) - 4;
          c.globalAlpha = 0.22 + 0.4 * f.near;
          c.beginPath();
          c.arc(f.x * width + Math.sin(s * f.pace + f.phase) * (5 + 7 * f.near), y, r, 0, 2 * Math.PI);
          c.fill();
        }
      };
      const run = (ms: number) => {
        draw(ms);
        frame = seen && !calm.matches ? requestAnimationFrame(run) : 0;
      };
      const wake = () => (cancelAnimationFrame(frame), run(performance.now()));
      const size = new ResizeObserver(() => {
        const sharp = devicePixelRatio;
        [width, height] = [host.clientWidth, host.clientHeight];
        [canvas.width, canvas.height] = [Math.round(width * sharp), Math.round(height * sharp)];
        c.setTransform(sharp, 0, 0, sharp, 0, 0);
        draw(performance.now());
      });
      const sight = new IntersectionObserver((e) => ((seen = e.at(-1)!.isIntersecting), wake()));
      size.observe(host);
      sight.observe(host);
      calm.addEventListener('change', wake);
      destroyed.onDestroy(() => (cancelAnimationFrame(frame), size.disconnect(), sight.disconnect(), calm.removeEventListener('change', wake)));
    });
  }
}
