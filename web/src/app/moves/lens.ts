import type { Pose } from './pose';
import type { Prop } from './props';
import { V3, abs, clamp, cos, max, min, mix, rad, sin, sqrt } from './space';

/** Where the viewer stands. `yaw` 0 faces the mannequin; positive walks towards its left side. `reach` is half the height of what must fit, in metres. */
export interface Camera { readonly yaw: number; readonly pitch: number; readonly centre: V3; readonly reach: number }

/** From the target towards the viewer, to the right, and up. */
export function axes(yaw: number, pitch: number) {
  const y = rad(yaw), p = rad(pitch), f = new V3(sin(y) * cos(p), sin(p), cos(y) * cos(p)), r = V3.up.cross(f).unit;
  return { f, r, u: f.cross(r) };
}

/** A camera in front of a picture of a given size. */
export class Lens {
  /** How far the viewer stands, in halves of the picture. */
  static readonly distance = 6.5;

  readonly f: V3;
  readonly r: V3;
  readonly u: V3;
  readonly far: number;
  /** Pixels per metre at the target. */
  readonly scale: number;

  constructor(readonly camera: Camera, readonly width: number, readonly height: number) {
    ({ f: this.f, r: this.r, u: this.u } = axes(camera.yaw, camera.pitch));
    this.far = camera.reach * Lens.distance;
    this.scale = min(width, height) / 2 / camera.reach;
  }

  project(p: V3) {
    const d = p.sub(this.camera.centre), k = (this.scale * this.far) / (this.far - d.dot(this.f));
    return { x: this.width / 2 + d.dot(this.r) * k, y: this.height / 2 - d.dot(this.u) * k };
  }

  /**
   * Large equipment standing between the viewer and the mannequin fades, or a machine seen from the front would hide everything.
   * Handles, dumbbells and other small things always stay solid.
   */
  opacity(p: Prop, pose: Pose) {
    const { f, r } = this;
    if (p.solid.size * p.scale.x < 0.105) return 1;
    if (p.solid.plate) return 1 - 0.86 * this.hidden(p, pose);
    const o = p.at.of(new V3(0, p.scale.y === 1 ? 0 : p.scale.y / 2, 0)), h = mix(pose.hip, pose.chest.o, 0.5);
    const dx = o.x - h.x, dz = o.z - h.z, across = abs(dx * r.x + dz * r.z), flat = sqrt(f.x * f.x + f.z * f.z);
    if (flat < 0.1) return 1;
    const ahead = (dx * f.x + dz * f.z) / flat;
    return 1 - 0.86 * clamp((ahead - 0.34) / 0.2, 0, 1) * clamp((0.43 - across) / 0.22, 0, 1);
  }

  /** How much of the trunk or the head a plate stands in front of, from 0 to 1. */
  private hidden(p: Prop, pose: Pose) {
    const axis = p.at.r.y, slant = this.f.dot(axis);
    if (abs(slant) < 0.05) return 0;
    let most = 0;
    for (const q of [pose.hip, pose.abdomen.o, pose.chest.o, pose.shoulder(1), pose.shoulder(-1), pose.head.of(new V3(0, 0.1, 0))]) {
      // Where the line from this point to the viewer goes through the plate.
      const d = q.sub(p.at.o), away = -d.dot(axis) / slant;
      if (away < 0.05) continue;
      most = max(most, clamp((p.solid.size + 0.09 - d.add(this.f.mul(away)).length) / 0.12, 0, 1));
    }
    return most;
  }
}
