import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:palier/core/performer.dart';
import 'package:palier/moves/body.dart';
import 'package:palier/moves/lens.dart';
import 'package:palier/moves/move.dart';
import 'package:palier/moves/moves.dart';
import 'package:palier/moves/pose.dart';
import 'package:palier/moves/space.dart';
import 'package:palier/moves/stage.dart';
import 'package:palier/ui/move_picture.dart';

/// Exercises of the server's catalogue: the app must be able to show every one of them.
List<String> catalogue() => [
      for (final m in RegExp(r'^\s*E\("([a-z-]+)"', multiLine: true).allMatches(File('../src/Palier.Application/Catalog/ExerciseCatalog.cs').readAsStringSync())) m[1]!,
    ];

Matcher near(V3 p, double by) => predicate<V3>((q) => (p - q).length <= by, 'within $by m of (${p.x}, ${p.y}, ${p.z})');

/// Collects every problem, so that one run shows them all.
class Problems {
  final _seen = <String, String>{};

  /// [where] names the exercise and the part of the body; only the first instant is kept.
  void check(bool ok, String where, String detail) => ok ? null : _seen.putIfAbsent(where, () => detail);

  void verify() => expect([for (final MapEntry(:key, :value) in _seen.entries) '$key: $value'], isEmpty);
}

String cm(double metres) => '${(metres * 100).toStringAsFixed(1)} cm';

void main() {
  final body = BodyMesh.parse(ByteData.sublistView(File('assets/moves/body.bin').readAsBytesSync()));
  const times = [0.0, 0.25, 0.5, 0.75, 1.0];

  test('every exercise of the catalogue has a movement and a small picture by everybody who shows it', () {
    final slugs = catalogue();
    expect(slugs.length, greaterThan(60));
    expect(moves.keys.toSet(), slugs.toSet());
    for (final slug in slugs) {
      for (final cast in Cast.values) {
        final picture = File(MovePicture.asset(slug, cast));
        expect(picture.existsSync(), isTrue, reason: '$slug has no picture: run tools/mannequin/make_pictures.py ${cast == Cast.anatomy ? '' : '${cast.name} '}$slug');
        expect(picture.lengthSync(), inInclusiveRange(10 * 1024, 150 * 1024), reason: picture.path);
      }
    }
  });

  test('every guide is complete in both languages', () {
    for (final m in moves.values) {
      expect(m.works, isNotEmpty, reason: m.slug);
      expect(m.works.toSet().intersection(m.helps.toSet()), isEmpty, reason: m.slug);
      expect(m.wrong.length, inInclusiveRange(2, 3), reason: m.slug);
      expect({for (final w in m.wrong) w.flaw}.length, m.wrong.length, reason: '${m.slug} shows the same mistake twice');
      for (final (en, fr) in [m.setup, m.go, m.back, m.firstName, m.secondName, for (final w in m.wrong) ...[w.title, w.fix]]) {
        expect(en.trim(), isNotEmpty, reason: m.slug);
        expect(fr.trim(), isNotEmpty, reason: m.slug);
        expect(en, isNot(fr), reason: m.slug);
        expect('$en$fr', isNot(contains('—')), reason: m.slug);
      }
    }
  });

  test('hands and feet reach where the movement puts them', () {
    final problems = Problems();
    for (final m in moves.values) {
      for (final t in times) {
        final p = m.shot(Take(t)).pose;
        for (final (i, arm) in [p.leftArm, p.rightArm].indexed) {
          // Straight arms may fall a few centimetres short, never more.
          final off = (p.limbs[i].hand(const V3(0, -gripLength, 0)) - arm.grip).length;
          problems.check(off <= 0.04, '${m.slug}, hand $i', '${cm(off)} at $t');
        }
        for (final (i, leg) in [p.leftLeg, p.rightLeg].indexed) {
          final off = (p.legFrames[i].foot.o - leg.ankle).length;
          problems.check(off <= 0.04, '${m.slug}, foot $i', '${cm(off)} at $t');
        }
      }
    }
    problems.verify();
  });

  test('nobody goes through the floor', () {
    final problems = Problems();
    for (final m in moves.values) {
      for (final flaw in [null, for (final w in m.wrong) w.flaw]) {
        for (final t in times) {
          final p = m.shot(Take(t, flaw: flaw)).pose;
          final points = {
            'head': p.head(const V3(0, 0.12, 0)).y - 0.10,
            'hips': p.hip.y - 0.09,
            for (final i in [0, 1]) ...{
              'hand $i': p.limbs[i].hand(const V3(0, -gripLength, 0)).y,
              'elbow $i': p.limbs[i].elbow.y - 0.03,
              'knee $i': p.legFrames[i].knee.y - 0.05,
              'toe $i': p.legFrames[i].foot(const V3(0, -0.06, 0.17)).y,
              'heel $i': p.legFrames[i].foot(const V3(0, -0.06, -0.05)).y,
            },
          };
          for (final MapEntry(:key, :value) in points.entries) {
            problems.check(value > -0.03, '${m.slug} ${flaw?.name ?? 'good form'}, $key', '${cm(value)} at $t');
          }
        }
      }
    }
    problems.verify();
  });

  test('feet that stand do not slide', () {
    for (final slug in ['squat', 'deadlift', 'overhead-press', 'barbell-curl', 'leg-extension', 'bench-press', 'romanian-deadlift']) {
      final m = moves[slug]!, start = m.shot(const Take(0)).pose.hip;
      expect(start, isNotNull);
      if (slug == 'leg-extension') continue;
      final first = m.shot(const Take(0)).pose.legFrames[0].foot.o;
      for (final t in times) {
        expect(m.shot(Take(t)).pose.legFrames[0].foot.o, near(first, 0.012), reason: '$slug at $t');
      }
    }
  });

  test('movements are smooth: no joint jumps from one frame to the next', () {
    final problems = Problems();
    for (final m in moves.values) {
      for (final flaw in [null, for (final w in m.wrong) w.flaw]) {
        Pose? before;
        for (var i = 0; i <= 40; i++) {
          final p = m.shot(Take(i / 40, flaw: flaw)).pose;
          if (before case final b?) {
            for (final s in [0, 1]) {
              final who = '${m.slug} ${flaw?.name ?? 'good form'}', at = 'at ${i / 40}';
              final elbow = (p.limbs[s].elbow - b.limbs[s].elbow).length, knee = (p.legFrames[s].knee - b.legFrames[s].knee).length;
              problems.check(elbow <= 0.06, '$who, elbow $s', '${cm(elbow)} $at');
              problems.check(knee <= 0.06, '$who, knee $s', '${cm(knee)} $at');
              // The hand must not spin around its handle either.
              final spin = p.limbs[s].hand.r.x.dot(b.limbs[s].hand.r.x);
              problems.check(spin > 0.9, '$who, hand $s', 'turns $at');
            }
          }
          before = p;
        }
      }
    }
    problems.verify();
  });

  test('each mistake looks different from good form', () {
    final problems = Problems();
    for (final m in moves.values) {
      for (final w in m.wrong) {
        if (w.flaw == Flaw.rush) {
          expect(m.cycle(w.flaw), lessThan(m.cycle() - 0.5), reason: m.slug);
          continue;
        }
        var most = 0.0;
        for (final t in times) {
          final good = m.shot(Take(t)).pose, bad = m.shot(Take(t, flaw: w.flaw)).pose;
          for (final (a, b) in [
            (good.head(const V3(0, 0.15, 0)), bad.head(const V3(0, 0.15, 0))), (good.hip, bad.hip), (good.shoulder(1), bad.shoulder(1)), (good.abdomen(const V3(0, 0.15, 0)), bad.abdomen(const V3(0, 0.15, 0))),
            for (final s in [0, 1]) ...[(good.limbs[s].elbow, bad.limbs[s].elbow), (good.limbs[s].hand.o, bad.limbs[s].hand.o), (good.legFrames[s].knee, bad.legFrames[s].knee), (good.legFrames[s].foot(const V3(0, 0, -0.06)), bad.legFrames[s].foot(const V3(0, 0, -0.06)))],
          ]) {
            most = (a - b).length > most ? (a - b).length : most;
          }
        }
        problems.check(most > 0.035, '${m.slug}, ${w.title.$1}', cm(most));
      }
    }
    problems.verify();
  });

  test('one repetition goes out and back, slower without the effort', () {
    final curl = moves['barbell-curl']!, squat = moves['squat']!;
    for (final m in [curl, squat]) {
      expect(m.progress(0), 0);
      expect(m.progress(Move.pause * 1.5 + m.firstHalf(null)), 1);
      expect(m.progress(m.cycle() - 0.001), lessThan(0.01));
    }
    expect(curl.firstHalf(null), lessThan(curl.secondHalf(null)));
    expect(squat.firstHalf(null), greaterThan(squat.secondHalf(null)));
  });

  test('the picture holds the whole movement from every side', () async {
    final stage = Stage(body);
    const size = Size(320, 300);
    for (final m in moves.values) {
      if (m.zoom != 1) continue;
      for (final yaw in [m.yaw, m.yaw + 90, m.yaw + 180]) {
        final camera = m.camera(yaw: yaw, aspect: size.width / size.height);
        for (final t in [0.0, 1.0]) {
          final recorder = PictureRecorder(), shot = m.shot(Take(t));
          stage.paint(Canvas(recorder), size, shot, camera, glow: m.glow);
          recorder.endRecording().dispose();
          for (final p in [shot.pose.head(const V3(0, 0.2, 0)), shot.pose.legFrames[0].foot.o, shot.pose.legFrames[1].foot.o, shot.pose.limbs[0].elbow, shot.pose.limbs[1].elbow]) {
            final at = Lens(camera, size).project(p);
            expect((Offset.zero & size).inflate(6).contains(at), isTrue, reason: '${m.slug} from $yaw at $t: $at');
          }
        }
      }
    }
  });

  test('the bar shows the plates it is given', () {
    final squat = moves['squat']!;
    int count(List<double>? plates) => squat.shot(Take(0, plates: plates)).gear.items.length;
    expect(count([20, 20, 5]), greaterThan(count([20])));
    expect(count(const []), lessThan(count([20])));
  });
}
