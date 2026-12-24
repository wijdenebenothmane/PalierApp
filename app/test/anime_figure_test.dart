import 'package:palier/moves/actor.dart';

import 'figure_checks.dart';

/// The fighter of the anime mode does the same movements, on the same joints.
///
/// His back is thicker than that of the usual figure. Lying down, it presses a little deeper into the floor, which hides it.
void main() => checkFigure(Actor.azren, height: 1.81, kilobytes: 600, sinks: 0.032);
