import 'arms.dart';
import 'back.dart';
import 'cables.dart';
import 'chest.dart';
import 'core.dart';
import 'legs.dart';
import 'levers.dart';
import 'machines.dart';
import 'move.dart';
import 'rails.dart';
import 'ropes.dart';
import 'shoulders.dart';
import 'smith.dart';
import 'wires.dart';

/// Every movement the app can show, by the catalogue's slug.
final Map<String, Move> moves = {
  for (final m in [...backMoves, ...chestMoves, ...shoulderMoves, ...armMoves, ...legMoves, ...coreMoves, ...smithMoves, ...cableMoves, ...machineMoves, ...railMoves, ...leverMoves, ...wireMoves, ...ropeMoves])
    m.slug: m,
};
