import { armMoves } from './arms';
import { backMoves } from './back';
import { cableMoves } from './cables';
import { chestMoves } from './chest';
import { coreMoves } from './core';
import { legMoves } from './legs';
import { machineMoves } from './machines';
import { Move } from './move';
import { shoulderMoves } from './shoulders';
import { smithMoves } from './smith';

/** Every movement the app can show, by the catalogue's slug. */
export const moves: ReadonlyMap<string, Move> = new Map(
  [...backMoves, ...chestMoves, ...shoulderMoves, ...armMoves, ...legMoves, ...coreMoves, ...smithMoves, ...cableMoves, ...machineMoves].map((m) => [m.slug, m]),
);
