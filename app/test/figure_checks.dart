import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:palier/moves/actor.dart';
import 'package:palier/moves/body.dart';
import 'package:palier/moves/figure.dart';
import 'package:palier/moves/figure_mesh.dart';
import 'package:palier/moves/lens.dart';
import 'package:palier/moves/move.dart';
import 'package:palier/moves/moves.dart';
import 'package:palier/moves/props.dart';
import 'package:palier/moves/space.dart';

/// What must hold for every figure that shows the movements. [height] is unknown for those a user brings, and they need not be [even], as
/// wide to the left as to the right. [sinks]: how deep a body lying down may press into the floor, in metres.
void checkFigure(Actor actor, {double? height, required int kilobytes, bool even = true, double sinks = 0.012}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final Uint8List file;
  late final FigureMesh mesh;
  late final List<V3> rest;
  setUpAll(() async {
    file = await actor.file('figure.bin');
    mesh = FigureMesh.parse(ByteData.sublistView(file), build: actor.build);
    rest = [for (var o = 0; o < mesh.vertices.length; o += FigureMesh.stride) V3(mesh.vertices[o], mesh.vertices[o + 1], mesh.vertices[o + 2])];
  });

  test('the figure file is whole and small', () {
    expect(file.length, lessThan(kilobytes * 1024));
    expect(mesh.points, inInclusiveRange(15000, 46000));
    expect(mesh.triangles.reduce(max), lessThan(mesh.points));
    final v = mesh.vertices;
    for (var o = 0; o < v.length; o += FigureMesh.stride) {
      expect(v[o + 22] + v[o + 23] + v[o + 24] + v[o + 25], closeTo(1, 0.001));
      expect(max(max(v[o + 18], v[o + 19]), max(v[o + 20], v[o + 21])), lessThan(FigureMesh.joints));
      expect(V3(v[o + 3], v[o + 4], v[o + 5]).length, closeTo(1, 0.001));
    }
    // A person of this height, standing on the floor.
    final heights = rest.map((p) => p.y), sides = rest.map((p) => p.x);
    expect(heights.reduce(max), height == null ? inInclusiveRange(1.5, 2.2) : closeTo(height, 0.015));
    expect(heights.reduce(min), closeTo(0, 0.02));
    if (even) expect(sides.reduce(max), closeTo(-sides.reduce(min), 0.001));
  });

  test('at rest the skin is where it was sculpted', () {
    // Open hands differ from the sculpted ones: leave them out.
    final now = mesh.skin(Figure.standing(actor.build));
    for (var i = 0; i < rest.length; i++) {
      final j = mesh.vertices[i * FigureMesh.stride + 18].toInt();
      if ((j - Middle.values.length) % (Side.values.length + fingerJoints) >= Side.values.length || j < Middle.values.length) continue;
      if (mesh.vertices[i * FigureMesh.stride + 22] < 0.99) continue;
      expect((now[i] - rest[i]).length, lessThan(0.001));
    }
  });

  test('every movement, good and bad, keeps the skin whole, above the floor and around its handles', () {
    final problems = <String, String>{};
    final t = mesh.triangles;
    double long(List<V3> p, int a, int b) => (p[a] - p[b]).length;
    for (final m in moves.values) {
      for (final (flaw, times) in [(null, const [0.0, 0.5, 1.0]), for (final w in m.wrong) (w.flaw, const [1.0])]) {
        for (final time in times) {
          final pose = m.shot(Take(time, flaw: flaw)).pose, p = mesh.skin(Figure(pose, breath: 1, effort: {for (final r in m.works) r: 1}, build: actor.build)), at = '${m.slug} ${flaw?.name ?? ''} at $time';
          if (p.any((q) => !q.length.isFinite)) problems['$at: lost'] = '';
          final lowest = p.map((q) => q.y).reduce(min);
          if (lowest < -sinks) problems.putIfAbsent('${m.slug} ${flaw?.name ?? ''}: through the floor', () => '${(lowest * 100).toStringAsFixed(1)} cm at $time');
          var torn = 0;
          for (var i = 0; i < t.length; i += 3) {
            for (final (a, b) in [(t[i], t[i + 1]), (t[i + 1], t[i + 2])]) {
              if (long(p, a, b) > 0.03 + 4 * long(rest, a, b)) torn++;
            }
          }
          if (torn > 0) problems.putIfAbsent('${m.slug} ${flaw?.name ?? ''}: torn', () => '$torn edges at $time');
        }
      }
    }
    expect([for (final e in problems.entries) '${e.key} ${e.value}'], isEmpty);
  });

  test('the whole body stays in the picture', () {
    final problems = <String>[];
    // Close-ups show what matters only.
    for (final m in moves.values.where((m) => m.zoom == 1)) {
      final room = actor.room ?? mesh.room(m);
      // The small pictures only show our own.
      for (final (size, wide) in [if (actor.room != null) (const Size(200, 200), false), (const Size(390, 330), true)]) {
        final lens = Lens(m.camera(aspect: size.width / size.height, wide: wide, room: room), size);
        var worst = 0.0;
        for (final flaw in [null, if (wide) for (final w in m.wrong) w.flaw]) {
          for (final time in const [0.0, 0.5, 1.0]) {
            for (final p in mesh.skin(Figure(m.shot(Take(time, flaw: flaw)).pose, build: actor.build))) {
              final at = lens.project(p);
              worst = [worst, -at.dx, -at.dy, at.dx - size.width, at.dy - size.height].reduce(max);
            }
          }
        }
        if (worst > 0.5) problems.add('${m.slug} ${size.width.round()}: ${worst.toStringAsFixed(1)} points outside');
      }
    }
    expect(problems, isEmpty);
  });

  test('only the muscles at work take their colour', () async {
    final paint = await SkinPaint.load(actor);
    // How many places change much, compared with a figure at ease.
    final idle = paint.colours(const {});
    int lit(Region r) {
      final p = paint.colours({r: (Paints.working, 1.0)});
      var n = 0;
      for (var i = 0; i < p.length; i += 4) {
        if (max((p[i] - idle[i]).abs(), (p[i + 2] - idle[i + 2]).abs()) > 60) n++;
      }
      return n;
    }

    expect(lit(Region.chest), inInclusiveRange(4000, 60000 * paint.size * paint.size ~/ (1024 * 1024)));
    for (final r in Region.values.skip(1)) {
      expect(lit(r), greaterThan(500), reason: r.name);
      expect(paint.light({r: (Paints.working, 1.0)}).where((v) => v > 100).length, greaterThan(400), reason: r.name);
    }
  });
}
