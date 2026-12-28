import { ApplicationRef, Component, EnvironmentInjector, Injectable, Type, createComponent, inject, input, signal } from '@angular/core';
import { NavigationStart, Router } from '@angular/router';
import { messageOf } from '../core/api';
import { kg, t } from '../core/i18n';
import { View } from './view';

/** Something that opens over the page and answers when it closes; null when it was only dismissed. */
export abstract class Overlay<R> extends View {
  close!: (answer: R | null) => void;
}

@Component({
  template: `
    <h2 class="heading">{{ title() }}</h2>
    <p class="mt16 small ink2">{{ text() }}</p>
    <div class="actions">
      <button class="btn text" (click)="close(false)">{{ t('Cancel', 'Annuler') }}</button>
      <button class="btn danger" (click)="close(true)">{{ action() }}</button>
    </div>
  `,
})
class Confirm extends Overlay<boolean> {
  readonly title = input.required<string>();
  readonly text = input.required<string>();
  readonly action = input.required<string>();
}

@Component({
  template: `
    <h2 class="heading">{{ label() }}</h2>
    <form class="mt16" (submit)="$event.preventDefault(); close(field.value)">
      <div class="field row g8"><input #field autofocus class="grow" inputmode="decimal" [value]="value()" [attr.aria-label]="label()" (focus)="field.select()" /> {{ unit() }}</div>
      <div class="actions">
        <button type="button" class="btn text" (click)="close(null)">{{ t('Cancel', 'Annuler') }}</button>
        <button class="btn">OK</button>
      </div>
    </form>
  `,
})
class TypeNumber extends Overlay<string> {
  readonly label = input.required<string>();
  readonly value = input.required<string>();
  readonly unit = input<string>();
}

/** Sheets, dialogs and passing messages. */
@Injectable({ providedIn: 'root' })
export class Overlays {
  private readonly app = inject(ApplicationRef);
  private readonly injector = inject(EnvironmentInjector);
  private readonly stack = signal<readonly HTMLDialogElement[]>([]);
  private readonly dismissals = new Map<HTMLDialogElement, () => void>();

  constructor() {
    // The page below is about to change: nothing stays over it.
    inject(Router).events.subscribe((e) => e instanceof NavigationStart && [...this.dismissals.values()].reverse().forEach((dismiss) => dismiss()));
  }

  /** Whether `element` can be touched now: nothing lies over it. */
  reaches(element: Element) {
    return (this.stack().at(-1) ?? null) === element.closest('dialog');
  }

  sheet<R>(type: Type<Overlay<R>>, inputs: Record<string, unknown> = {}) {
    return this.open(type, inputs, 'sheet');
  }
  dialog<R>(type: Type<Overlay<R>>, inputs: Record<string, unknown> = {}) {
    return this.open(type, inputs, 'box-dialog');
  }

  private open<R>(type: Type<Overlay<R>>, inputs: Record<string, unknown>, kind: 'sheet' | 'box-dialog') {
    return new Promise<R | null>((answer) => {
      const content = createComponent(type, { environmentInjector: this.injector }), dialog = document.createElement('dialog');
      let open = true;
      const close = (value: R | null) => {
        if (!open) return;
        open = false;
        this.dismissals.delete(dialog);
        this.stack.update((all) => all.filter((d) => d !== dialog));
        dialog.classList.add('leaving');
        setTimeout(() => {
          dialog.close();
          dialog.remove();
          content.destroy();
        }, 170);
        answer(value);
      };
      content.instance.close = close;
      for (const [name, value] of Object.entries(inputs)) content.setInput(name, value);
      dialog.className = kind;
      dialog.tabIndex = -1;
      if (kind === 'sheet') dialog.append(this.handle(dialog, () => close(null)));
      dialog.append(content.location.nativeElement);
      this.app.attachView(content.hostView);
      content.changeDetectorRef.detectChanges();
      dialog.ariaLabel = dialog.querySelector('h2')?.textContent ?? null;
      dialog.addEventListener('cancel', (e) => {
        if (e.target !== dialog) return; // a file chooser inside says the same
        e.preventDefault();
        close(null);
      });
      // Only a press that both starts and ends beside it closes it, not a selection that slips out.
      let beside = false;
      const isBeside = (e: MouseEvent) => {
        const r = dialog.getBoundingClientRect();
        return e.target === dialog && (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom);
      };
      dialog.addEventListener('pointerdown', (e) => (beside = isBeside(e)));
      dialog.addEventListener('click', (e) => beside && isBeside(e) && close(null));
      document.body.append(dialog);
      this.dismissals.set(dialog, () => close(null));
      this.stack.update((all) => [...all, dialog]);
      dialog.showModal();
      (dialog.querySelector<HTMLElement>('[autofocus]') ?? dialog).focus();
    });
  }

  /** The grip of a sheet: pull it down to close. */
  private handle(dialog: HTMLElement, dismiss: () => void) {
    const grip = document.createElement('div');
    grip.className = 'grab';
    let from = 0;
    grip.addEventListener('pointerdown', (e) => {
      from = e.clientY;
      grip.setPointerCapture(e.pointerId);
    });
    grip.addEventListener('pointermove', (e) => grip.hasPointerCapture(e.pointerId) && (dialog.style.translate = `0 ${Math.max(0, e.clientY - from)}px`));
    const end = (e: PointerEvent) => (e.type === 'pointerup' && e.clientY - from > 90 ? dismiss() : (dialog.style.translate = ''));
    grip.addEventListener('pointerup', end);
    grip.addEventListener('pointercancel', end);
    return grip;
  }

  async confirm(title: string, text: string, action: string) {
    return (await this.dialog(Confirm, { title, text, action })) ?? false;
  }

  /** Null when nothing, or no number, was typed. */
  async number(label: string, value: number, unit?: string) {
    const typed = (await this.dialog(TypeNumber, { label, value: kg(value), unit }))?.replace(',', '.').trim(), n = Number(typed);
    return typed && Number.isFinite(n) ? n : null;
  }

  private note: HTMLElement | null = null;
  private gone?: ReturnType<typeof setTimeout>;

  toast(message: string, action?: { label: string; run: () => void }) {
    this.note?.remove();
    clearTimeout(this.gone);
    const note = (this.note = document.createElement('div')), text = document.createElement('span');
    note.className = 'toast small';
    note.role = 'status';
    note.popover = 'manual';
    text.className = 'grow';
    note.append(text);
    if (action) {
      const button = document.createElement('button');
      button.className = 'small-strong';
      button.textContent = action.label;
      button.onclick = () => {
        note.remove();
        action.run();
      };
      note.append(button);
    }
    // Inside a dialog, or what is said could be neither heard nor touched.
    (this.stack().at(-1) ?? document.body).append(note);
    note.showPopover();
    text.textContent = message;
    this.gone = setTimeout(() => note.remove(), 4000);
  }

  /** Does something with the server; what went wrong is said at the bottom of the screen. True when it worked. */
  async attempt(work: () => Promise<unknown>) {
    try {
      await work();
      return true;
    } catch (e) {
      console.warn(e);
      this.toast(messageOf(e));
      return false;
    }
  }
}
