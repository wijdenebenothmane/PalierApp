import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Snow falling behind what stands on a tile. It lies still for people who asked for less motion.
class Snow extends StatefulWidget {
  const Snow({super.key});

  @override
  State<Snow> createState() => _SnowState();
}

class _SnowState extends State<Snow> with SingleTickerProviderStateMixin {
  final _seconds = ValueNotifier(0.0);
  late final Ticker _ticker = createTicker((time) => _seconds.value = time.inMicroseconds / 1e6);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.still) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _SnowPainter(_seconds));
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.seconds) : super(repaint: seconds);

  final ValueNotifier<double> seconds;

  // The nearer a flake, the bigger, brighter and faster.
  static final _flakes = () {
    final random = Random(20);
    double next() => random.nextDouble();
    return [for (var i = 0; i < 120; i++) (x: next(), y: next(), near: pow(next(), 1.6).toDouble(), phase: next() * 2 * pi, pace: 0.4 + next() * 0.6)];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final s = seconds.value, paint = Paint();
    for (final f in _flakes.take((size.width * size.height / 2400).round())) {
      final y = (f.y * (size.height + 8) + s * (12 + 26 * f.near)) % (size.height + 8) - 4;
      paint.color = Color.fromRGBO(238, 244, 248, 0.22 + 0.4 * f.near);
      canvas.drawCircle(Offset(f.x * size.width + sin(s * f.pace + f.phase) * (5 + 7 * f.near), y), 0.8 + 1.9 * f.near, paint);
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => old.seconds != seconds;
}
