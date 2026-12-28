import 'package:flutter_test/flutter_test.dart';
import 'package:palier/moves/actor.dart';

import 'figure_checks.dart';

/// The man and the woman do the same movements, on the same joints. Loose cloth and long hair may go into the floor or the bench, which hide them.
void main() {
  group('man', () => checkFigure(Actor.man, height: 1.78, kilobytes: 1700, even: false, sinks: 0.04));
  group('woman', () => checkFigure(Actor.woman, height: 1.78, kilobytes: 1700, even: false, sinks: 0.20));
}
