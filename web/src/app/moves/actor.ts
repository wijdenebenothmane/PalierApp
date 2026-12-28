import { deviceFiles } from '../core/device-files';
import type { Json } from '../core/models';
import { Build, shoulderWidth, usualBuild } from './pose';

export type FigureFile = 'figure.bin' | 'skin.webp' | 'muscles.webp' | 'colour.webp' | 'plates.webp';

/** Somebody who can show the movements. */
export interface Actor {
  /** Whether the figure brings its own colours. The app paints the others. */
  readonly coloured: boolean;
  /** Whether it is painted after drawings that have their own shadows: then the light comes from all around more than from the lamp. */
  readonly soft: boolean;
  /** How much more room it needs in a picture than the usual figure, with its shoulders and its hair. If nobody knows, the studio looks. */
  readonly room: number | null;
  /** tools/mannequin fits the body to it. */
  readonly build: Build;
  file(name: FigureFile): Promise<Uint8Array>;
}

class Ours implements Actor {
  constructor(private readonly folder: string, readonly coloured: boolean, readonly soft: boolean, readonly room: number, readonly build = usualBuild) {}

  async file(name: FigureFile) {
    const response = await fetch(`assets/figure/${this.folder}${name}`);
    if (!response.ok) throw new Error(`${name} did not come: ${response.status}`);
    return new Uint8Array(await response.arrayBuffer());
  }
}

export const man: Actor = new Ours('man/', true, true, 1.04, { shoulders: shoulderWidth, front: 0.07 });
export const woman: Actor = new Ours('woman/', true, true, 1.04, { shoulders: 0.155, front: 0.04 });
/** A grey one that shows the muscles best. */
export const anatomy: Actor = new Ours('', false, false, 1);
export const azren: Actor = new Ours('anime/', true, false, 1.07);

/** The browser has cleared the file away. */
export class OwnFigureGone extends Error {}
/** The file is something else than a figure. */
export class NotAFigure extends Error {}

const keptAs = 'own.palier', files = ['figure.bin', 'colour.webp', 'skin.webp', 'muscles.webp'] as const, most = 5 << 20; // like FigureService.cs

/** Only letters the app can write; addresses in brackets are left out. */
function clean(s: unknown) {
  const text = String(s ?? '').split(' (http')[0].replace(/[^\x20-\x7E\u00A0-\u024F]/g, '').trim();
  return text.length > 60 ? `${text.slice(0, 60)}…` : text;
}

/**
 * A figure the user made from a 3D model of their own, with tools/mannequin/own_figure.py. Only they get to see it: many
 * models may be adapted for oneself but not passed on.
 */
export class OwnFigure implements Actor {
  readonly coloured = true;
  readonly soft = false;
  readonly room = null;
  readonly build = usualBuild;
  readonly name: string;
  /** Whom the model is by, and what the author allows. */
  readonly author: string;
  readonly licence: string;
  private opened: Map<string, Uint8Array> | null = null;

  private constructor(about: Json, /** What the account calls this file, or null if it only exists here. */ public version: string | null = null) {
    this.name = clean(about['name']);
    this.author = clean(about['credits']?.author);
    this.licence = clean(about['credits']?.license);
  }

  /** From what `about` gave. */
  static known(about: string | null) {
    try {
      const j = about && JSON.parse(about);
      return j ? new OwnFigure(j, j.version ?? null) : null;
    } catch {
      return null;
    }
  }

  get about() {
    return JSON.stringify({ name: this.name, credits: { author: this.author, license: this.licence }, version: this.version });
  }

  /** Reads what own_figure.py wrote: PLOF, the length of the text, the text, then the files it names one after the other. */
  static parse(bytes: Uint8Array) {
    try {
      const data = new DataView(bytes.buffer, bytes.byteOffset, bytes.length);
      if (bytes.length > most || data.getUint32(0) !== 0x504c4f46) throw new NotAFigure('Not a figure');
      let at = 8 + data.getUint32(4, true);
      const about = JSON.parse(new TextDecoder().decode(bytes.subarray(8, at))), opened = new Map<string, Uint8Array>();
      for (const [name, size] of Object.entries<number>(about.files)) opened.set(name, bytes.subarray(at, (at += size)));
      if (at !== bytes.length || !files.every((f) => opened.has(f))) throw new NotAFigure('Files are missing');
      const figure = new OwnFigure(about);
      figure.opened = opened;
      return figure;
    } catch (e) {
      throw e instanceof NotAFigure ? e : new NotAFigure(`Damaged: ${e}`);
    }
  }

  /** Reads a file and makes sure that this figure can really go on stage. */
  static async check(bytes: Uint8Array) {
    const figure = OwnFigure.parse(bytes);
    try {
      const { FigureMesh, SkinPaint } = await import('./figure-mesh');
      FigureMesh.parse(await figure.file('figure.bin'));
      await SkinPaint.load(figure);
    } catch (e) {
      throw new NotAFigure(`Damaged: ${e}`);
    }
    return figure;
  }

  /** Keeps the file it came from on this device, in the place of the one before. */
  keep(bytes: Uint8Array) {
    return deviceFiles.write(keptAs, bytes);
  }
  static forget() {
    return deviceFiles.delete(keptAs);
  }

  /** Fetches it from where it is kept. Throws `OwnFigureGone` if it is not there any more. */
  async open() {
    if (this.opened) return;
    const bytes = await deviceFiles.read(keptAs);
    if (!bytes) throw new OwnFigureGone();
    this.opened = OwnFigure.parse(bytes).opened;
  }

  /** The studio has what it needs. */
  close() {
    this.opened = null;
  }

  async file(name: FigureFile) {
    await this.open();
    return this.opened!.get(name)!;
  }
}
