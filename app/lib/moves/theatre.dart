import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'body.dart';
import 'figure.dart';
import 'lens.dart';
import 'move.dart';
import 'pose.dart';
import 'stage.dart';

/// Draws the mannequin and its equipment with the graphics chip. Behind an interface so that a browser fetches studio.dart, and the
/// engine under it, only when a guide is opened.
abstract interface class Theatre {
  /// Gets a movement ready: its colours on the skin, and everything compiled, so that the first picture is not late.
  Future<void> prepare(Shot shot, Figure figure, Lens lens, Map<Region, (int, double)> glow);

  /// [effort] from 0 to 1 is how brightly the muscles at work shine.
  void paint(Canvas canvas, Lens lens, double ratio, Shot shot, Figure figure, {double effort = 1});

  /// How much more room than the usual figure this one needs to stay in the picture of a movement.
  double room(Move move);

  /// That of whoever stands on it: figures for [paint] must be made for it, see [Figure].
  Build get build;

  /// Asks to be painted again. When the graphics chip is behind, [paint] shows the picture before, or nothing at all.
  Listenable get again;

  void dispose();
}
