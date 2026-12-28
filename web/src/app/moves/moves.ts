import { armMoves } from './arms';
import { backMoves } from './back';
import { chestMoves } from './chest';
import { coreMoves } from './core';
import { legMoves } from './legs';
import { Move } from './move';
import { shoulderMoves } from './shoulders';

/** Every movement the app can show, by the catalogue's slug. */
export const moves: ReadonlyMap<string, Move> = new Map([...backMoves, ...chestMoves, ...shoulderMoves, ...armMoves, ...legMoves, ...coreMoves].map((m) => [m.slug, m]));
