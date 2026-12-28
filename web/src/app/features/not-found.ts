import { Component } from '@angular/core';
import { RouterLink } from '@angular/router';
import { View } from '../ui/view';

@Component({
  selector: 'p-not-found',
  imports: [RouterLink],
  template: `<h1 class="heading mb16">{{ t('This page does not exist', "Cette page n'existe pas") }}</h1><a class="btn" routerLink="/">{{ t("Go to today's plan", 'Voir le programme du jour') }}</a>`,
  styles: `:host { align-items: center; justify-content: center; padding: 24px; }`,
})
export class NotFoundPage extends View {}
