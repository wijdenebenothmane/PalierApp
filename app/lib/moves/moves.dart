import 'arms.dart';
import 'back.dart';
import 'cables.dart';
import 'chest.dart';
import 'core.dart';
import 'legs.dart';
import 'machines.dart';
import 'move.dart';
import 'shoulders.dart';
import 'smith.dart';

/// Every movement the app can show, by the catalogue's slug.
final Map<String, Move> moves = {
  for (final m in [...backMoves, ...chestMoves, ...shoulderMoves, ...armMoves, ...legMoves, ...coreMoves, ...smithMoves, ...cableMoves, ...machineMoves]) m.slug: m,
};
