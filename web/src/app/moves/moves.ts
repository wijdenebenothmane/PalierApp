import { armMoves } from './arms';
import { backMoves } from './back';
import { cableMoves } from './cables';
import { chestMoves } from './chest';
import { coreMoves } from './core';
import { legMoves } from './legs';
import { leverMoves } from './levers';
import { machineMoves } from './machines';
import { Move } from './move';
import { railMoves } from './rails';
import { ropeMoves } from './ropes';
import { shoulderMoves } from './shoulders';
import { smithMoves } from './smith';
import { wireMoves } from './wires';

/** Every movement the app can show, by the catalogue's slug. */
export const moves: ReadonlyMap<string, Move> = new Map(
  [...backMoves, ...chestMoves, ...shoulderMoves, ...armMoves, ...legMoves, ...coreMoves, ...smithMoves, ...cableMoves, ...machineMoves, ...railMoves, ...leverMoves, ...wireMoves, ...ropeMoves].map(
    (m) => [m.slug, m],
  ),
);
