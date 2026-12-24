import 'package:palier/core/performer.dart';

import 'figure_checks.dart';

/// The fighter of the anime mode does the same movements, on the same joints.
///
/// His back is thicker than that of the usual figure. Lying down, it presses a little deeper into the floor, which hides it.
void main() => checkFigure('assets/figure/anime', height: 1.81, kilobytes: 600, coloured: true, sinks: 0.032, room: Performer.room(anime: true));
