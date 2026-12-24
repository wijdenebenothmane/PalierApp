import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:palier/moves/body.dart';
import 'package:palier/moves/figure.dart';
import 'package:palier/moves/figure_mesh.dart';
import 'package:palier/moves/lens.dart';
import 'package:palier/moves/move.dart';
import 'package:palier/moves/moves.dart';
import 'package:palier/moves/props.dart';
import 'package:palier/moves/space.dart';

/// Moves the skin the way the graphics chip does.
class Skinned {
  Skinned(this.mesh) {
    mesh.rest((i, at, _) => _back.add(Frame(at.r.turned, at.r.turned(at.o * -1.0))));
  }

  final FigureMesh mesh;
  final _back = <Frame>[];

  List<V3> pose(Figure f) {
    final joints = <(Frame, V3)>[];
    mesh.place(f, (i, at, scale) => joints.add((at, scale)));
    final v = mesh.vertices;
    return [
      for (var o = 0; o < v.length; o += FigureMesh.stride)
        () {
          var p = V3.zero;
          final q = V3(v[o], v[o + 1], v[o + 2]);
          for (var k = 0; k < 4; k++) {
            final w = v[o + 22 + k];
            if (w == 0) continue;
            final j = v[o + 18 + k].toInt(), l = _back[j](q);
            final (at, s) = joints[j];
            p += at(V3(l.x * s.x, l.y * s.y, l.z * s.z)) * w;
          }
          return p;
        }(),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final file = File('assets/figure/figure.bin');
  final mesh = FigureMesh.parse(ByteData.sublistView(file.readAsBytesSync())), skin = Skinned(mesh), rest = [
    for (var o = 0; o < mesh.vertices.length; o += FigureMesh.stride) V3(mesh.vertices[o], mesh.vertices[o + 1], mesh.vertices[o + 2]),
  ];

  test('the figure file is whole and small', () {
    expect(file.lengthSync(), lessThan(450 * 1024));
    expect(mesh.points, inInclusiveRange(15000, 30000));
    expect(mesh.triangles.reduce(max), lessThan(mesh.points));
    final v = mesh.vertices;
    for (var o = 0; o < v.length; o += FigureMesh.stride) {
      expect(v[o + 22] + v[o + 23] + v[o + 24] + v[o + 25], closeTo(1, 0.001));
      expect(max(max(v[o + 18], v[o + 19]), max(v[o + 20], v[o + 21])), lessThan(FigureMesh.joints));
      expect(V3(v[o + 3], v[o + 4], v[o + 5]).length, closeTo(1, 0.001));
    }
    // A person of 1.78 m, standing on the floor, as wide to the left as to the right.
    final heights = rest.map((p) => p.y), sides = rest.map((p) => p.x);
    expect(heights.reduce(max), closeTo(1.78, 0.03));
    expect(heights.reduce(min), closeTo(0, 0.02));
    expect(sides.reduce(max), closeTo(-sides.reduce(min), 0.001));
  });

  test('at rest the skin is where it was sculpted', () {
    // Open hands differ from the sculpted ones: leave them out.
    final now = skin.pose(Figure.rest);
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
          final pose = m.shot(Take(time, flaw: flaw)).pose, p = skin.pose(Figure(pose, breath: 1, effort: {for (final r in m.works) r: 1})), at = '${m.slug} ${flaw?.name ?? ''} at $time';
          if (p.any((q) => !q.length.isFinite)) problems['$at: lost'] = '';
          final lowest = p.map((q) => q.y).reduce(min);
          if (lowest < -0.012) problems.putIfAbsent('${m.slug} ${flaw?.name ?? ''}: through the floor', () => '${(lowest * 100).toStringAsFixed(1)} cm at $time');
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

  test('the whole body stays in the picture', () {
    final problems = <String>[];
    // Close-ups show what matters only.
    for (final m in moves.values.where((m) => m.zoom == 1)) {
      for (final (size, wide) in const [(Size(200, 200), false), (Size(390, 330), true)]) {
        final lens = Lens(m.camera(aspect: size.width / size.height, wide: wide), size);
        var worst = 0.0;
        for (final flaw in [null, if (wide) for (final w in m.wrong) w.flaw]) {
          for (final time in const [0.0, 0.5, 1.0]) {
            for (final p in skin.pose(Figure(m.shot(Take(time, flaw: flaw)).pose))) {
              final at = lens.project(p);
              worst = [worst, -at.dx, -at.dy, at.dx - size.width, at.dy - size.height].reduce(max);
            }
          }
        }
        if (worst > 0) problems.add('${m.slug} ${size.width.round()}: ${worst.toStringAsFixed(1)} points outside');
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

  test('only the muscles at work take their colour', () async {
    final paint = await SkinPaint.load();
    int blue(Uint8List p) {
      var n = 0;
      for (var i = 0; i < p.length; i += 4) {
        if (p[i + 2] > p[i] + 70) n++;
      }
      return n;
    }

    final idle = blue(paint.colours(const {})), chest = blue(paint.colours({Region.chest: (Paints.working, 1.0)}));
    expect(chest - idle, inInclusiveRange(4000, 60000));
    for (final r in Region.values.skip(1)) {
      expect(blue(paint.colours({r: (Paints.working, 1.0)})), greaterThan(idle + 500), reason: r.name);
      expect(paint.light({r: (Paints.working, 1.0)}).where((v) => v > 100).length, greaterThan(400), reason: r.name);
    }
  });
}
