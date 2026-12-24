import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import 'theme.dart';

void _label(Canvas canvas, String text, Offset at, Color color, {TextStyle? style, Alignment align = Alignment.center}) {
  final painter = TextPainter(text: TextSpan(text: text, style: (style ?? Type.tiny).copyWith(color: color)), textDirection: TextDirection.ltr)..layout();
  painter.paint(canvas, at - Offset(painter.width * (align.x + 1) / 2, painter.height * (align.y + 1) / 2));
}

/// Follows a finger or a mouse and shows the value under it above the chart.
class _Inspect extends StatefulWidget {
  const _Inspect({required this.height, required this.count, required this.indexAt, required this.describe, required this.painter, required this.summary});

  final double height;
  final int count;
  final int Function(double x, double width) indexAt;
  final String Function(int index) describe;
  final CustomPainter Function(int? selected) painter;
  final String summary;

  @override
  State<_Inspect> createState() => _InspectState();
}

class _InspectState extends State<_Inspect> {
  int? _selected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        void select(Offset p) => setState(() => _selected = widget.count == 0 ? null : widget.indexAt(p.dx, box.maxWidth).clamp(0, widget.count - 1));
        void clear() => setState(() => _selected = null);
        final selected = _selected != null && _selected! < widget.count ? _selected : null;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: 24,
            child: Text(selected == null ? widget.summary : widget.describe(selected), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: selected == null ? Type.small.copyWith(color: context.c.ink2) : Type.smallStrong),
          ),
          MouseRegion(
            onHover: (e) => select(e.localPosition),
            onExit: (_) => clear(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (e) => select(e.localPosition),
              onHorizontalDragUpdate: (e) => select(e.localPosition),
              onHorizontalDragEnd: (_) => clear(),
              child: Semantics(
                label: widget.summary,
                child: CustomPaint(size: Size(box.maxWidth, widget.height), painter: widget.painter(selected)),
              ),
            ),
          ),
        ]);
      });
}

// ── The staircase ──────────────────────────────────────────────────────────

/// Weight over time. Each tread is a stay at one weight, dots are sessions, and the dashed yellow tread is the next step on its due date.
class StaircaseChart extends StatelessWidget {
  const StaircaseChart({super.key, required this.detail, this.estimatedMax = false, this.height = 210});

  final ExerciseDetail detail;
  final bool estimatedMax;
  final double height;

  @override
  Widget build(BuildContext context) {
    final sessions = detail.sessions;
    final p = detail.progression;
    final first = sessions.first.date;
    final next = !estimatedMax && p != null && p.weightWhenDueKg > p.currentWeightKg && p.status != Status.comeback ? p : null;
    final now = today();
    var end = now;
    if (next != null) {
      final due = next.dueOn.isAfter(now) ? next.dueOn : now;
      end = due.add(Duration(days: max(4, daysBetween(first, due) ~/ 6)));
    }
    final span = max(1, daysBetween(first, end));
    double x(DateTime d) => daysBetween(first, d) / span;

    return _Inspect(
      height: height,
      count: sessions.length,
      indexAt: (dx, width) {
        final target = (dx - _StairPainter.left) / (width - _StairPainter.left - _StairPainter.right);
        var best = 0;
        for (var i = 1; i < sessions.length; i++) {
          if ((x(sessions[i].date) - target).abs() < (x(sessions[best].date) - target).abs()) best = i;
        }
        return best;
      },
      describe: (i) => '${shortDay(sessions[i].date)}   ${estimatedMax ? t('max ≈ ${kg(sessions[i].e1RmKg)} kg', 'max ≈ ${kg(sessions[i].e1RmKg)} kg') : describeSets(sessions[i].sets)}',
      summary: sessions.length == 1
          ? t('First session ${ago(first, now)}', 'Première séance ${ago(first, now)}')
          : estimatedMax
              ? t('From ${kg(sessions.first.e1RmKg)} to ${kg(sessions.last.e1RmKg)} kg', 'De ${kg(sessions.first.e1RmKg)} à ${kg(sessions.last.e1RmKg)} kg')
              : t('From ${kg(sessions.first.topWeightKg)} to ${kg(sessions.last.topWeightKg)} kg in ${sessions.length} sessions',
                  'De ${kg(sessions.first.topWeightKg)} à ${kg(sessions.last.topWeightKg)} kg en ${sessions.length} séances'),
      painter: (selected) => _StairPainter(sessions, [for (final s in sessions) x(s.date)], x(now), next, next == null ? 0 : x(next.dueOn.isAfter(now) ? next.dueOn : now), estimatedMax, selected, context.c, first, now),
    );
  }
}

class _StairPainter extends CustomPainter {
  _StairPainter(this.sessions, this.xs, this.nowX, this.next, this.dueX, this.estimatedMax, this.selected, this.c, this.first, this.now);

  static const left = 38.0, right = 6.0;
  final List<SessionPoint> sessions;
  final List<double> xs;
  final double nowX, dueX;
  final Progression? next;
  final bool estimatedMax;
  final int? selected;
  final Palette c;
  final DateTime first, now;

  @override
  void paint(Canvas canvas, Size size) {
    final values = [for (final s in sessions) estimatedMax ? s.e1RmKg : s.topWeightKg];
    var low = values.reduce(min), high = max(values.reduce(max), next?.weightWhenDueKg ?? 0);
    final pad = max((high - low) * 0.18, high * 0.04 + 0.5);
    low = max(0, low - pad);
    high += pad;

    const top = 8.0, bottom = 24.0;
    final w = size.width - left - right, h = size.height - top - bottom;
    double px(double x) => left + x * w;
    double py(double v) => top + h * (1 - (v - low) / (high - low));

    // Recessive grid with round values.
    final grid = Paint()..color = c.line..strokeWidth = 1;
    final step = _niceStep((high - low) / 3);
    for (var v = (low / step).ceil() * step; v <= high; v += step) {
      canvas.drawLine(Offset(left, py(v)), Offset(size.width - right, py(v)), grid);
      _label(canvas, kg(v), Offset(left - 8, py(v)), c.ink3, align: Alignment.centerRight);
    }
    _label(canvas, shortDay(first), Offset(left, size.height), c.ink3, align: Alignment.bottomLeft);
    if (nowX > 0.25) _label(canvas, t('today', "aujourd'hui"), Offset(px(nowX), size.height), c.ink3, align: nowX > 0.9 ? Alignment.bottomRight : Alignment.bottomCenter);

    final line = Path()..moveTo(px(xs.first), py(values.first));
    for (var i = 1; i < values.length; i++) {
      if (!estimatedMax) line.lineTo(px(xs[i]), py(values[i - 1]));
      line.lineTo(px(xs[i]), py(values[i]));
    }
    final lastX = estimatedMax ? xs.last : max(xs.last, nowX);
    if (!estimatedMax) line.lineTo(px(lastX), py(values.last));

    final area = Path.from(line)..lineTo(px(lastX), top + h)..lineTo(px(xs.first), top + h)..close();
    canvas.drawPath(area, Paint()..color = c.blue.withValues(alpha: 0.10));
    canvas.drawPath(line, Paint()..color = c.blue..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);

    if (next case final n?) {
      final y = py(n.weightWhenDueKg), from = px(dueX), to = size.width - right;
      final paint = Paint()..color = Palette.yellow..strokeWidth = 4;
      canvas.drawRect(Rect.fromLTRB(from, y, to, top + h), Paint()..color = Palette.yellow.withValues(alpha: 0.16));
      for (var x = from; x < to; x += 9) {
        canvas.drawLine(Offset(x, y), Offset(min(x + 5, to), y), paint);
      }
      _label(canvas, '${kg(n.weightWhenDueKg)} kg', Offset(to, y - 5), c.heavierInk, style: Type.smallStrong, align: Alignment.bottomRight);
    }

    for (var i = 0; i < values.length; i++) {
      final center = Offset(px(xs[i]), py(values[i]));
      final on = i == selected;
      if (on) canvas.drawLine(Offset(center.dx, top), Offset(center.dx, top + h), Paint()..color = c.ink3..strokeWidth = 1);
      canvas.drawCircle(center, on ? 7 : 5, Paint()..color = c.panel);
      canvas.drawCircle(center, on ? 5 : 3.2, Paint()..color = c.blue);
    }
  }

  @override
  bool shouldRepaint(_StairPainter old) => true;
}

double _niceStep(double raw) {
  final magnitude = pow(10, (log(max(raw, 0.01)) / ln10).floor()).toDouble();
  for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (raw <= m * magnitude) return m * magnitude;
  }
  return 10 * magnitude;
}

// ── Weekly bars ────────────────────────────────────────────────────────────

class WeeklyVolumeChart extends StatelessWidget {
  const WeeklyVolumeChart({super.key, required this.weeks, this.height = 150});

  final List<Week> weeks;
  final double height;

  @override
  Widget build(BuildContext context) {
    final past = weeks.take(weeks.length - 1).where((w) => w.sessions > 0).toList();
    final average = past.isEmpty ? 0.0 : past.fold(0.0, (a, w) => a + w.volumeKg) / past.length;
    return _Inspect(
      height: height,
      count: weeks.length,
      indexAt: (dx, width) => (dx / width * weeks.length).floor(),
      describe: (i) => t(
          'Week of ${shortDay(weeks[i].start)}   ${tonnage(weeks[i].volumeKg)}, ${weeks[i].sessions} sessions',
          'Semaine du ${shortDay(weeks[i].start)}   ${tonnage(weeks[i].volumeKg)}, ${weeks[i].sessions} séances'),
      summary: average == 0
          ? t('This week: ${tonnage(weeks.last.volumeKg)}', 'Cette semaine : ${tonnage(weeks.last.volumeKg)}')
          : t('This week: ${tonnage(weeks.last.volumeKg)}, usually ${tonnage(average)}', "Cette semaine : ${tonnage(weeks.last.volumeKg)}, d'habitude ${tonnage(average)}"),
      painter: (selected) => _BarsPainter(weeks, selected, context.c),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.weeks, this.selected, this.c);

  final List<Week> weeks;
  final int? selected;
  final Palette c;

  @override
  void paint(Canvas canvas, Size size) {
    const bottom = 22.0, top = 6.0;
    final peak = max(1.0, weeks.map((w) => w.volumeKg).reduce(max));
    final slot = size.width / weeks.length, h = size.height - bottom - top;
    final width = min(24.0, slot - 4);
    canvas.drawLine(Offset(0, top + h), Offset(size.width, top + h), Paint()..color = c.line);
    for (final (i, w) in weeks.indexed) {
      final x = slot * (i + 0.5);
      final bar = w.volumeKg == 0 ? 0.0 : max(3.0, h * w.volumeKg / peak);
      final strong = selected == null ? i == weeks.length - 1 : i == selected;
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTWH(x - width / 2, top + h - bar, width, bar), topLeft: const Radius.circular(4), topRight: const Radius.circular(4)),
        Paint()..color = c.blue.withValues(alpha: strong ? 1 : 0.42),
      );
      // First week of each month, as long as the labels have room.
      if (w.start.day <= 7 || i == 0 && weeks[1].start.day > 7 && weeks[min(2, weeks.length - 1)].start.day > 7) {
        _label(canvas, shortDay(w.start), Offset(max(x, 16), size.height), c.ink3, align: Alignment.bottomCenter);
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => true;
}

// ── Sets per muscle ────────────────────────────────────────────────────────

/// This week's sets for each muscle on a common scale, with the 10 to 20 band most lifters grow in.
class MuscleChart extends StatelessWidget {
  const MuscleChart({super.key, required this.muscles});

  final List<MuscleLoad> muscles;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shown = [for (final m in muscles) if (m.setsThisWeek > 0 || m.weeklyAverage > 0) m]..sort((a, b) => b.setsThisWeek.compareTo(a.setsThisWeek));
    // The extra room keeps the average mark clear of the figures on the right.
    final peak = 1.08 * shown.fold(20.0, (a, m) => max(a, max(m.setsThisWeek, m.weeklyAverage)));
    return Column(children: [
      for (final m in shown)
        Semantics(
          label: t('${m.muscle.label}: ${kg(m.setsThisWeek)} sets this week, ${kg(m.weeklyAverage)} on average', '${m.muscle.label} : ${kg(m.setsThisWeek)} séries cette semaine, ${kg(m.weeklyAverage)} en moyenne'),
          excludeSemantics: true,
          child: Tooltip(
            message: t('${kg(m.setsThisWeek)} sets this week, ${kg(m.weeklyAverage)} on average over 4 weeks', '${kg(m.setsThisWeek)} séries cette semaine, ${kg(m.weeklyAverage)} en moyenne sur 4 semaines'),
            child: SizedBox(
              height: 32,
              child: Row(children: [
                SizedBox(width: 92, child: Text(m.muscle.label, style: Type.small, overflow: TextOverflow.ellipsis)),
                Expanded(child: CustomPaint(size: Size.infinite, painter: _MusclePainter(m, peak, c))),
                SizedBox(width: 36, child: Text(kg(m.setsThisWeek), textAlign: TextAlign.right, style: Type.smallStrong)),
              ]),
            ),
          ),
        ),
      const SizedBox(height: 8),
      Row(children: [
        Container(width: 14, height: 14, color: c.inset),
        const SizedBox(width: 6),
        Flexible(child: Text(t('10 to 20 sets a week', '10 à 20 séries par semaine'), style: Type.tiny.copyWith(color: c.ink2))),
        const SizedBox(width: 16),
        Container(width: 3, height: 14, color: c.ink),
        const SizedBox(width: 6),
        Flexible(child: Text(t('your 4-week average', 'votre moyenne sur 4 semaines'), style: Type.tiny.copyWith(color: c.ink2))),
      ]),
    ]);
  }
}

class _MusclePainter extends CustomPainter {
  _MusclePainter(this.m, this.peak, this.c);

  final MuscleLoad m;
  final double peak;
  final Palette c;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double v) => size.width * v / peak;
    canvas.drawRect(Rect.fromLTRB(x(10), 0, x(20), size.height), Paint()..color = c.inset);
    if (m.setsThisWeek > 0) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTWH(0, size.height / 2 - 6, x(m.setsThisWeek), 12), topRight: const Radius.circular(4), bottomRight: const Radius.circular(4)),
        Paint()..color = c.blue,
      );
    }
    if (m.weeklyAverage > 0) {
      final at = x(m.weeklyAverage);
      canvas.drawRect(Rect.fromLTWH(at - 2.5, size.height / 2 - 10, 5, 20), Paint()..color = c.panel);
      canvas.drawRect(Rect.fromLTWH(at - 1.5, size.height / 2 - 10, 3, 20), Paint()..color = c.ink);
    }
  }

  @override
  bool shouldRepaint(_MusclePainter old) => true;
}

// ── Training days ──────────────────────────────────────────────────────────

/// Half a year of training days, one column per week, darker with more sets.
class DaysHeatmap extends StatelessWidget {
  const DaysHeatmap({super.key, required this.days, required this.today, this.weeks = 26});

  final Map<DateTime, int> days;
  final DateTime today;
  final int weeks;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final shown = min(weeks, (box.maxWidth / 15).floor());
        final cell = min(22.0, box.maxWidth / shown);
        final monday = DateTime(today.year, today.month, today.day - (today.weekday - 1) - 7 * (shown - 1));
        DateTime at(int i) => DateTime(monday.year, monday.month, monday.day + i);
        final count = [for (var i = 0; i < shown * 7; i++) days[at(i)] ?? 0].where((v) => v > 0).length;
        return Semantics(
          label: t('$count training days in $shown weeks', "$count jours d'entraînement en $shown semaines"),
          child: CustomPaint(size: Size(box.maxWidth, cell * 7 + 18), painter: _HeatPainter(days, today, monday, shown, cell, context.c)),
        );
      });
}

class _HeatPainter extends CustomPainter {
  _HeatPainter(this.days, this.today, this.monday, this.weeks, this.cell, this.c);

  final Map<DateTime, int> days;
  final DateTime today, monday;
  final int weeks;
  final double cell;
  final Palette c;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < weeks * 7; i++) {
      final day = DateTime(monday.year, monday.month, monday.day + i);
      final column = i ~/ 7, row = i % 7;
      if (day.day <= 7 && row == 0 && column < weeks - 1) {
        _label(canvas, shortDay(day).split(' ').last, Offset(column * cell, 0), c.ink3, align: Alignment.topLeft);
      }
      if (day.isAfter(today)) continue;
      final sets = days[day] ?? 0;
      final color = sets == 0 ? c.inset : Color.lerp(c.panel, c.blue, sets >= 18 ? 1 : sets >= 10 ? 0.72 : 0.45)!;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(column * cell, 18 + row * cell, cell - 2.5, cell - 2.5), const Radius.circular(3)), Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_HeatPainter old) => true;
}
