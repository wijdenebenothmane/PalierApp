import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:palier/moves/actor.dart';
import 'package:palier/moves/figure.dart';
import 'package:palier/moves/move.dart';
import 'package:palier/moves/moves.dart';
import 'package:palier/moves/props.dart';
import 'package:palier/moves/space.dart';

import 'figure_checks.dart';

void main() {
  checkFigure(Actor.usual, height: 1.78, kilobytes: 450);

  test('equipment stands on the floor, not in it', () {
    final problems = <String>[];
    for (final m in moves.values) {
      for (final flaw in [null, for (final w in m.wrong) w.flaw]) {
        var lowest = 0.0;
        for (var i = 0; i <= 10; i++) {
          for (final p in m.shot(Take(i / 10, flaw: flaw)).gear.items) {
            for (var c = 0; c < p.solid.points.length; c += 3) {
              lowest = min(lowest, p.at(V3(p.solid.points[c] * p.scale.x, p.solid.points[c + 1] * p.scale.y, p.solid.points[c + 2] * p.scale.z)).y);
            }
          }
        }
        if (lowest < -0.015) problems.add('${m.slug} ${flaw?.name ?? ''}: ${(lowest * 100).toStringAsFixed(1)} cm');
      }
    }
    expect(problems, isEmpty);
  });

  test('a mistake starts from good form and ends as itself', () {
    final m = moves['squat']!, good = m.shot(const Take(1)), bad = m.shot(Take(1, flaw: m.wrong.first.flaw)), a = Figure(good.pose), b = Figure(bad.pose);
    for (final (k, like) in [(0.0, a), (1.0, b)]) {
      final f = Figure.between(a, b, k);
      for (var i = 0; i < Middle.values.length; i++) {
        expect((f.middle[i].at.o - like.middle[i].at.o).length, lessThan(1e-6));
        expect((f.middle[i].at.r.y - like.middle[i].at.r.y).length, lessThan(1e-6));
      }
    }
    expect(Gear.between(good.gear, bad.gear, 0.5).items.length, good.gear.items.length);
  });

  test('movement, breath and effort run without a jerk', () {
    for (final m in moves.values) {
      for (final flaw in [null, for (final w in m.wrong) w.flaw]) {
        const dt = 1 / 240;
        final end = m.cycle(flaw);
        for (final (name, at, most) in [('movement', m.progress, 12.0), ('breath', m.breath, 6.0), ('effort', m.effort, 14.0)]) {
          for (var s = 0.0; s < end * 1.2; s += dt) {
            final a = at(s, flaw), b = at(s + dt, flaw);
            expect(a, inInclusiveRange(0, 1.0000001), reason: '${m.slug} $name');
            expect((b - a).abs() / dt, lessThan(most), reason: '${m.slug} ${flaw?.name} $name at $s');
          }
        }
      }
    }
  });
}
