import { Component, inject, signal } from '@angular/core';
import { messageOf } from '../core/api';
import { Auth } from '../core/auth';
import { lang, setLang } from '../core/i18n';
import { Mark, Remark } from '../ui/parts';
import { View } from '../ui/view';

@Component({
  selector: 'p-sign-in',
  imports: [Mark, Remark],
  template: `
    <form novalidate (submit)="submit($event, creating() ? nameOf($event) : '', email.value, password.value)">
      <p-mark [size]="56" />
      <h1 class="title mt20" style="font-size: 32px">{{ t('Know when to go heavier', 'Sachez quand monter en charge') }}</h1>
      <p class="body ink2 mt8" style="margin-bottom: 28px">{{ t('Palier remembers every weight you lift and tells you when to add the next one.', 'Palier retient chaque poids soulevé et vous dit quand ajouter le suivant.') }}</p>
      @if (creating()) {
        <label class="field mb12" [class.bad]="missing().has('name')"><input name="name" autocomplete="given-name" enterkeyhint="next" placeholder=" " /><span>{{ t('First name', 'Prénom') }}</span>@if (missing().has('name')) {<small>{{ t('Required', 'Obligatoire') }}</small>}</label>
      }
      <label class="field mb12" [class.bad]="missing().has('email')"><input #email type="email" name="email" autocomplete="email" enterkeyhint="next" placeholder=" " /><span>Email</span>@if (missing().has('email')) {<small>{{ t('Required', 'Obligatoire') }}</small>}</label>
      <label class="field" [class.bad]="missing().has('password')"><input #password type="password" name="password" [attr.autocomplete]="creating() ? 'new-password' : 'current-password'" placeholder=" " /><span>{{ t('Password', 'Mot de passe') }}</span>
        @if (missing().has('password')) {<small>{{ t('Required', 'Obligatoire') }}</small>} @else if (creating()) {<small>{{ t('8 characters or more, with a letter and a digit', '8 caractères ou plus, avec une lettre et un chiffre') }}</small>}</label>
      @if (error()) {<p-remark role="alert">{{ error() }}</p-remark>}
      <div class="stack g8 mt20">
        <button class="btn" [disabled]="busy()">{{ busy() ? t('One moment...', 'Un instant...') : creating() ? t('Create account', 'Créer un compte') : t('Sign in', 'Se connecter') }}</button>
        <button type="button" class="btn text" (click)="creating.set(!creating()); error.set(null); missing.set(none)">{{ creating() ? t('I already have an account', "J'ai déjà un compte") : t('Create an account', 'Créer un compte') }}</button>
        <button type="button" class="btn text muted" (click)="setLang(lang() === 'fr' ? 'en' : 'fr')">{{ lang() === 'fr' ? 'English' : 'Français' }}</button>
      </div>
    </form>
  `,
  styles: `:host { align-items: center; justify-content: center; padding: 24px; } form { width: 100%; max-width: 400px; }`,
})
export class SignInPage extends View {
  private readonly auth = inject(Auth);
  protected readonly lang = lang;
  protected readonly setLang = setLang;
  protected readonly none: ReadonlySet<string> = new Set();
  protected readonly missing = signal(this.none);
  protected readonly creating = signal(false);
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);

  protected nameOf(e: Event) {
    return String(new FormData(e.target as HTMLFormElement).get('name') ?? '');
  }

  protected async submit(e: Event, name: string, email: string, password: string) {
    e.preventDefault();
    if (this.busy()) return;
    this.missing.set(new Set(Object.entries({ email, password, ...(this.creating() ? { name } : {}) }).filter(([, v]) => !v.trim()).map(([k]) => k)));
    if (this.missing().size) return;
    this.busy.set(true);
    this.error.set(null);
    try {
      await (this.creating() ? this.auth.register(name.trim(), email.trim(), password) : this.auth.signIn(email.trim(), password));
    } catch (e) {
      this.error.set(messageOf(e));
    } finally {
      this.busy.set(false);
    }
  }
}
