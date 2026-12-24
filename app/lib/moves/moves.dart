import 'arms.dart';
import 'back.dart';
import 'chest.dart';
import 'core.dart';
import 'legs.dart';
import 'move.dart';
import 'shoulders.dart';

/// Every movement the app can show, by the catalogue's slug.
final Map<String, Move> moves = {
  for (final m in [...backMoves, ...chestMoves, ...shoulderMoves, ...armMoves, ...legMoves, ...coreMoves]) m.slug: m,
};
