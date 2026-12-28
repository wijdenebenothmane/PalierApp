// Writes where every joint and every piece of equipment is, for Blender: the rest pose, then each movement.
// Run through tools/mannequin: OUT=<file> [WHO=man|woman] [ONLY=slug,slug] [TIMES=0,0.5,1] flutter test tool/poses.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:palier/moves/actor.dart';
import 'package:palier/moves/figure.dart';
import 'package:palier/moves/move.dart';
import 'package:palier/moves/moves.dart';
import 'package:palier/moves/pose.dart';
import 'package:palier/moves/props.dart';
import 'package:palier/moves/space.dart';

double _r(double v) => (v * 1e5).roundToDouble() / 1e5;
List<double> _v(V3 v) => [_r(v.x), _r(v.y), _r(v.z)];
List<double> _frame(Frame f) => [..._v(f.r.x), ..._v(f.r.y), ..._v(f.r.z), ..._v(f.o)];
List<List<double>> _joints(Figure f) => [
      for (final b in [...f.middle, ...f.sides[0], ...f.sides[1]]) [..._frame(b.at), ..._v(b.scale)],
    ];

/// At ease, as in the drawings of the man and the woman, to compare with them.
Pose _atEase(Build build) {
  final p = Pose(hip: const V3(0, 0.95, 0), build: build);
  p.arms = Arm(p.shoulder(1) + const V3(0.118, -0.612, 0.060), elbow: const V3(0.3, 0, -1), thumb: const V3(-0.25, 0, 1), hand: const V3(0.10, -1, 0.12), open: true);
  p.legs = const Leg(V3(0.186, ankleHeight, -0.036), knee: V3(0.25, 0, 1), toes: V3(0.25, 0, 1));
  return p;
}

void main() => test('poses', () {
      final env = Platform.environment, only = env['ONLY']?.split(','), build = switch (env['WHO']) { 'woman' => Actor.woman.build, 'man' => Actor.man.build, _ => usualBuild };
      final times = [for (final t in (env['TIMES'] ?? '0,0.5,1').split(',')) double.parse(t)];
      final solids = <Solid, int>{};
      final out = <String, Object>{};
      for (final m in moves.values) {
        if (only != null && !only.contains(m.slug)) continue;
        final camera = m.camera();
        out[m.slug] = {
          'yaw': camera.yaw, 'pitch': camera.pitch, 'centre': _v(camera.centre), 'reach': camera.reach, 'lowerFirst': m.lowerFirst,
          'works': [for (final r in m.works) r.index], 'helps': [for (final r in m.helps) r.index],
          'frames': [
            for (final t in times)
              () {
                final s = m.shot(Take(t));
                final f = Figure(s.pose, effort: {for (final r in m.works) r: m.lowerFirst ? 1 - t : t}, build: build);
                return {
                  'joints': _joints(f), 'open': f.open,
                  'gear': [for (final p in s.gear.items) [solids.putIfAbsent(p.solid, () => solids.length), ..._frame(p.at), ..._v(p.scale), p.colour]],
                };
              }(),
          ],
        };
      }
      File(env['OUT']!).writeAsStringSync(jsonEncode({
        'joints': [for (final j in Middle.values) j.name, for (final s in 'LR'.split('')) for (final j in Side.values) '${j.name}.$s'],
        'rest': _joints(Figure.standing(build)),
        'ease': _joints(Figure(_atEase(build), build: build)),
        'palm': _v(Figure.palmCentre),
        'moves': out,
        'solids': [for (final s in solids.keys) {'points': [for (final p in s.points) _r(p)], 'triangles': s.triangles}],
      }));
    });
