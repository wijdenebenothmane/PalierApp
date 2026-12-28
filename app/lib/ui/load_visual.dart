import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'snow.dart';
import 'theme.dart';

const _steel = Color(0xFFCAD3D8), _steelMid = Color(0xFF8B979E), _steelDark = Color(0xFF3A444A), _shadow = Color(0xFF0E1113);

/// Plates for one side of a 20 kg bar, heaviest first.
List<double> platesPerSide(double total, {double bar = 20}) {
  var left = (total - bar) / 2;
  final plates = <double>[];
  for (final plate in const [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25]) {
    for (; left >= plate - 0.001; left -= plate) {
      plates.add(plate);
    }
  }
  return plates;
}

/// "Each side: 20 + 2.5", or null when the load is not made of plates.
String? plateMath(Equipment equipment, double weight) {
  if (equipment != Equipment.barbell || weight < 20) return null;
  final plates = platesPerSide(weight);
  if (plates.isEmpty) return t('Empty bar', 'Barre à vide');
  final exact = 20 + 2 * plates.fold(0.0, (a, b) => a + b);
  final list = plates.map(kg).join(' + ');
  return (exact - weight).abs() < 0.01 ? t('Each side: $list', 'De chaque côté : $list') : t('Each side: about $list', 'De chaque côté : environ $list');
}

/// The load as you meet it in the gym, moving from today's weight to the next: the pin drops one plate down the stack,
/// small plates slide on the bar, the next dumbbell comes off the rack.
class LoadVisual extends StatefulWidget {
  const LoadVisual({super.key, required this.progression, this.size = const Size(150, 220)});

  final Progression progression;
  final Size size;

  @override
  State<LoadVisual> createState() => _LoadVisualState();
}

class _LoadVisualState extends State<LoadVisual> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    context.still ? _controller.value = 1 : _play();
  }

  @override
  void didUpdateWidget(LoadVisual old) {
    super.didUpdateWidget(old);
    final (a, b) = (old.progression, widget.progression);
    if (a.exerciseId != b.exerciseId || a.nextWeightKg != b.nextWeightKg) context.still ? _controller.value = 1 : _play();
  }

  Future<void> _play() async {
    _controller.value = 0;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (mounted) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.progression;
    final painter = switch (p.equipment) {
      Equipment.cable || Equipment.machine => _StackPainter(p, _controller),
      Equipment.barbell => _BarbellPainter(p, _controller),
      Equipment.dumbbell || Equipment.kettlebell => _RackPainter(p, _controller),
      Equipment.bodyweight => _TallyPainter(p, _controller),
    };
    return Semantics(
      image: true,
      label: p.nextWeightKg == p.currentWeightKg ? p.currentLabel : t('From ${kg(p.currentWeightKg)} to ${kg(p.nextWeightKg)} kg', 'De ${kg(p.currentWeightKg)} à ${kg(p.nextWeightKg)} kg'),
      child: GestureDetector(
        onTap: context.still ? null : () => _controller.forward(from: 0),
        child: RepaintBoundary(child: CustomPaint(size: widget.size, painter: painter)),
      ),
    );
  }
}

double _phase(double t, double from, double to, [Curve curve = Curves.easeInOutCubic]) => curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

void _text(Canvas canvas, String text, Offset center, double size, Color color, {double maxWidth = 200}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: Type.load(size).copyWith(color: color)),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final scale = min(1.0, maxWidth / painter.width);
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(scale);
  painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  canvas.restore();
}

abstract class _LoadPainter extends CustomPainter {
  _LoadPainter(this.p, this.animation) : super(repaint: animation);

  final Progression p;
  final Animation<double> animation;
  double get at => animation.value;

  @override
  bool shouldRepaint(_LoadPainter old) => old.p != p;
}

class _StackPainter extends _LoadPainter {
  _StackPainter(super.p, super.animation);

  static const _visible = 8, _current = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final step = p.stepKg;
    final move = ((p.nextWeightKg - p.currentWeightKg) / step).round().clamp(-_current, _visible - 1 - _current);
    final target = _current + move;
    const gap = 3.0, lift = 11.0, top = 16.0;
    final plateHeight = (size.height - top - lift - gap * (_visible - 1)) / _visible;
    final right = size.width - 30;

    final paint = Paint()..isAntiAlias = true;
    // Cable and guide rods.
    paint.color = _steelMid;
    canvas.drawRect(Rect.fromLTWH(right / 2 - 1.5, 0, 3, top + lift), paint);
    paint.color = _steelDark;
    for (final x in [right * 0.13, right * 0.87]) {
      canvas.drawRect(Rect.fromLTWH(x - 2.5, 4, 5, size.height - 4), paint);
    }

    final out = _phase(at, 0, 0.28), down = _phase(at, 0.28, 0.6), into = _phase(at, 0.6, 0.8, Curves.easeOutCubic), rise = _phase(at, 0.8, 1, Curves.easeOutBack);
    double plateTop(int i, double lifted) => top + i * (plateHeight + gap) + (1 - lifted) * lift;

    for (var i = 0; i < _visible; i++) {
      final weight = p.currentWeightKg + (i - _current) * step;
      if (weight <= 0) continue;
      final before = i <= _current ? 1.0 : 0.0, after = i <= target ? 1.0 : 0.0;
      final lifted = before + (after - before) * rise;
      final isTarget = i == target && move != 0;
      final rect = Rect.fromLTWH(0, plateTop(i, lifted), right, plateHeight);
      final fill = Color.lerp(_steelDark, _steel, lifted.clamp(0, 1))!;
      paint.color = isTarget ? Color.lerp(fill, Palette.yellow, into)! : fill;
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)), paint);
      paint.color = _shadow.withValues(alpha: 0.55);
      canvas.drawCircle(Offset(right - 15, rect.center.dy), 3.6, paint);
      final strong = i == _current || i == target;
      _text(canvas, kg(weight), Offset(right / 2 - 6, rect.center.dy), plateHeight * (strong ? 0.66 : 0.52),
          isTarget && into > 0.5 || lifted > 0.5 ? Palette.onYellow.withValues(alpha: strong ? 1 : 0.62) : _steel.withValues(alpha: 0.75));
    }

    // The selector pin.
    final fromY = plateTop(_current, 1) + plateHeight / 2;
    final toY = plateTop(target, target <= _current ? 1 : rise) + plateHeight / 2;
    final y = fromY + (toY - fromY) * down;
    final x = move == 0 ? 0.0 : 22 * (out - into).clamp(0.0, 1.0);
    paint.color = _steel;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(right - 17 + x, y - 2, 24, 4), const Radius.circular(2)), paint);
    paint.color = Palette.yellow;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(right + 5 + x, y - 9, 13, 18), const Radius.circular(5)), paint);
  }
}

class _BarbellPainter extends _LoadPainter {
  _BarbellPainter(super.p, super.animation);

  /// Competition colours; share of the full height and thickness.
  static (Color, double, double) _look(double plate) => switch (plate) {
        25 => (const Color(0xFFD8393E), 1.0, 1.0),
        20 => (const Color(0xFF2F66DD), 1.0, 0.86),
        15 => (const Color(0xFFE9B21C), 0.88, 0.74),
        10 => (const Color(0xFF23A062), 0.74, 0.64),
        5 => (const Color(0xFFE9EDEF), 0.54, 0.54),
        2.5 => (const Color(0xFFD8393E), 0.42, 0.44),
        _ => (_steelMid, 0.34, 0.4),
      };

  @override
  void paint(Canvas canvas, Size size) {
    final before = platesPerSide(p.currentWeightKg), after = platesPerSide(p.nextWeightKg);
    // Plates to add come last, wherever they fit in the pile; a smaller plate may have been swapped out.
    final kept = [...before];
    final added = <double>[];
    for (final plate in after) {
      kept.remove(plate) ? null : added.add(plate);
    }
    final stay = [...after];
    for (final plate in added) {
      stay.remove(plate);
    }

    final cy = size.height * 0.46;
    final full = size.height * 0.84;
    final paint = Paint()..isAntiAlias = true;
    paint.color = _steelMid;
    canvas.drawRect(Rect.fromLTWH(0, cy - 4, size.width * 0.2, 8), paint);
    paint.color = _steel;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(size.width * 0.17, cy - 13, 8, 26), const Radius.circular(3)), paint);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(size.width * 0.2, cy - 7, size.width * 0.8, 14), const Radius.circular(4)), paint);

    final all = [...stay, ...added];
    final available = size.width * 0.72;
    final natural = all.fold(0.0, (a, plate) => a + 26 * _look(plate).$3 + 3);
    final scale = natural > available ? available / natural : 1.0;
    var x = size.width * 0.17 + 11;
    for (final (i, plate) in all.indexed) {
      final (color, height, thickness) = _look(plate);
      final isNew = i >= stay.length;
      final arrive = isNew ? _phase(at, 0.15 + 0.12 * (i - stay.length), 0.75 + 0.12 * (i - stay.length), Curves.easeOutCubic) : 1.0;
      final w = 26 * thickness * scale;
      final rect = Rect.fromCenter(center: Offset(x + w / 2 + (1 - arrive) * size.width, cy), width: w, height: full * height);
      paint.color = color;
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(min(5, w / 3))), paint);
      paint.color = Colors.white.withValues(alpha: 0.22);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rect.left + w * 0.16, rect.top + 5, w * 0.14, rect.height - 10), const Radius.circular(2)), paint);
      if (isNew && p.nextWeightKg > p.currentWeightKg) {
        // A yellow underline marks what to pick up, with its weight.
        final fade = _phase(at, 0.75, 1);
        paint.color = Palette.yellow.withValues(alpha: fade);
        final y = cy + full * height / 2 + 7;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rect.left - 2, y, w + 4, 4), const Radius.circular(2)), paint);
        _text(canvas, kg(plate), Offset(rect.center.dx, y + 15), 13, Palette.yellow.withValues(alpha: fade));
      }
      x += w + 3 * scale;
    }
  }
}

class _RackPainter extends _LoadPainter {
  _RackPainter(super.p, super.animation);

  @override
  void paint(Canvas canvas, Size size) {
    final move = ((p.nextWeightKg - p.currentWeightKg) / p.stepKg).round();
    final paint = Paint()..isAntiAlias = true;
    final raise = _phase(at, 0.2, 0.9, Curves.easeOutBack);
    // Two shelves of three, the current weight in the middle of the top one.
    final cell = size.width / 3;
    final radius = min(cell * 0.52, size.height * 0.15);
    for (var row = 0; row < 2; row++) {
      final shelf = size.height * (row == 0 ? 0.47 : 0.95);
      paint.color = _steelDark;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-4, shelf, size.width + 8, 7), const Radius.circular(3)), paint);
      for (var column = 0; column < 3; column++) {
        final offset = row * 3 + column - 1;
        final weight = p.currentWeightKg + offset * p.stepKg;
        if (weight <= 0) continue;
        final isTarget = offset == move && move != 0, isCurrent = offset == 0;
        final lift = isTarget ? raise * radius * 0.55 : 0.0;
        final center = Offset(cell * (column + 0.5), shelf - radius * 0.93 - lift);
        final fill = isTarget ? Color.lerp(_steelMid, Palette.yellow, raise.clamp(0, 1))! : isCurrent ? _steel : _steelMid.withValues(alpha: 0.45);
        if (p.equipment == Equipment.kettlebell) {
          canvas.drawCircle(center - Offset(0, radius * 0.75), radius * 0.5, Paint()..color = fill..style = PaintingStyle.stroke..strokeWidth = radius * 0.26);
          canvas.drawCircle(center + Offset(0, radius * 0.08), radius * 0.84, paint..color = fill);
        } else {
          final hex = Path();
          for (var i = 0; i < 6; i++) {
            final a = pi / 3 * i;
            final v = center + Offset(cos(a), sin(a)) * radius;
            i == 0 ? hex.moveTo(v.dx, v.dy) : hex.lineTo(v.dx, v.dy);
          }
          canvas.drawPath(hex..close(), paint..color = fill);
        }
        _text(canvas, kg(weight), center, radius * 0.62, isTarget || isCurrent ? Palette.onYellow : _steel.withValues(alpha: 0.8), maxWidth: radius * 1.5);
      }
    }
  }
}

/// Bodyweight is counted in chalk: five strokes to a bundle, the ones to win in yellow.
class _TallyPainter extends _LoadPainter {
  _TallyPainter(super.p, super.animation);

  @override
  void paint(Canvas canvas, Size size) {
    final done = p.currentReps.isEmpty ? 0 : p.currentReps.reduce(min);
    final total = max(done, p.nextWeightKg > 0 ? done : p.targetRepsMin).clamp(0, 25);
    final rows = max(1, (total / 5).ceil());
    final rowHeight = min(size.height / max(rows, 3), 62.0);
    final startY = (size.height - rows * rowHeight) / 2;
    final random = Random(7);
    double wobble() => (random.nextDouble() - 0.5) * 5;

    for (var i = 0; i < total; i++) {
      final isNew = i >= done;
      final show = isNew ? _phase(at, 0.2 + 0.2 * (i - done), 0.6 + 0.2 * (i - done)) : 1.0;
      final paint = Paint()
        ..color = isNew ? Palette.yellow : const Color(0xFFE4E9EB)
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round;
      final y = startY + (i ~/ 5) * rowHeight, h = rowHeight * 0.72;
      final left = size.width * 0.16, gap = size.width * 0.17;
      final (a, b) = i % 5 == 4
          ? (Offset(left - 14, y + h * 0.82), Offset(left + gap * 3 + 14, y + h * 0.2))
          : (Offset(left + gap * (i % 5) + wobble(), y), Offset(left + gap * (i % 5) + wobble(), y + h));
      if (show > 0) canvas.drawLine(a, Offset.lerp(a, b, show)!, paint);
    }
  }
}

/// Small still version for lists.
class LoadGlyph extends StatelessWidget {
  const LoadGlyph({super.key, required this.equipment, this.heavier = false, this.size = 40});

  final Equipment equipment;
  final bool heavier;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(size: Size.square(size), painter: _GlyphPainter(equipment, heavier, context.c)),
      );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.equipment, this.heavier, this.c);

  final Equipment equipment;
  final bool heavier;
  final Palette c;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 40;
    canvas.scale(s);
    final on = Paint()..color = c.ink;
    final off = Paint()..color = c.ink3.withValues(alpha: 0.45);
    final accent = Paint()..color = heavier ? Palette.yellow : c.blue;
    RRect bar(double x, double y, double w, double h, [double r = 1.5]) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

    switch (equipment) {
      case Equipment.cable || Equipment.machine:
        for (var i = 0; i < 6; i++) {
          canvas.drawRRect(bar(5, 4 + i * 5.5 + (i > 3 ? 1.5 : 0), 24, 4), i < 4 ? on : off);
        }
        canvas.drawRRect(bar(27, 20.8, 9, 3.4), accent);
      case Equipment.barbell:
        canvas.drawRRect(bar(2, 18.5, 36, 3), off);
        canvas.drawRRect(bar(9, 5, 6, 30, 2), on);
        canvas.drawRRect(bar(17, 10, 5, 20, 2), on);
        canvas.drawRRect(bar(24, 14, 4, 12), accent);
      case Equipment.dumbbell:
        canvas.drawRRect(bar(10, 18, 20, 4), off);
        canvas.drawRRect(bar(4, 11, 7, 18, 2), on);
        canvas.drawRRect(bar(29, 11, 7, 18, 2), accent);
      case Equipment.kettlebell:
        canvas.drawCircle(const Offset(20, 14), 7.5, Paint()..color = c.ink..style = PaintingStyle.stroke..strokeWidth = 4);
        canvas.drawCircle(const Offset(20, 25), 10.5, on);
        canvas.drawCircle(const Offset(20, 25), 3.5, accent);
      case Equipment.bodyweight:
        final stroke = Paint()..color = c.ink..strokeWidth = 3.2..strokeCap = StrokeCap.round;
        for (var i = 0; i < 4; i++) {
          canvas.drawLine(Offset(8 + i * 7.5, 8), Offset(8 + i * 7.5, 32), stroke);
        }
        canvas.drawLine(const Offset(4, 27), const Offset(36, 13), stroke..color = accent.color);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.equipment != equipment || old.heavier != heavier || old.c != c;
}

/// Recycled-rubber gym tile: near-black with coloured flecks, or with snow falling.
class RubberTile extends StatelessWidget {
  const RubberTile({super.key, required this.child, this.radius = 18, this.padding = const EdgeInsets.all(20), this.snow = false});

  final Widget child;
  final double radius;
  final EdgeInsets padding;
  final bool snow;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: ColoredBox(
          color: Palette.rubber,
          child: Stack(children: [
            Positioned.fill(child: RepaintBoundary(child: snow ? const Snow() : const CustomPaint(painter: _FleckPainter()))),
            Padding(padding: padding, child: DefaultTextStyle.merge(style: const TextStyle(color: Palette.onRubber), child: child)),
          ]),
        ),
      );
}

class _FleckPainter extends CustomPainter {
  const _FleckPainter();

  static const _colors = [Color(0x5C6F8088), Color(0x4D4C6FA8), Color(0x47A5B1B8), Color(0x33FFC21A)];

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(20);
    final count = (size.width * size.height / 620).round().clamp(0, 1400);
    for (var i = 0; i < count; i++) {
      final center = Offset(random.nextDouble() * size.width, random.nextDouble() * size.height);
      final r = 0.7 + random.nextDouble() * 1.7;
      final turn = random.nextDouble() * pi;
      final path = Path();
      for (var k = 0; k < 4; k++) {
        final a = turn + k * pi / 2 + random.nextDouble() * 0.7;
        final v = center + Offset(cos(a), sin(a)) * (r * (0.6 + random.nextDouble() * 0.8));
        k == 0 ? path.moveTo(v.dx, v.dy) : path.lineTo(v.dx, v.dy);
      }
      final pick = random.nextDouble();
      canvas.drawPath(path..close(), Paint()..color = _colors[pick < 0.5 ? 0 : pick < 0.75 ? 1 : pick < 0.95 ? 2 : 3]);
    }
  }

  @override
  bool shouldRepaint(_FleckPainter old) => false;
}
