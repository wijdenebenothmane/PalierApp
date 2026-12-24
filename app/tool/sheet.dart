// Contact sheet of the movements, to check them by eye:
//   OUT=sheet.png ONLY=squat,lunge flutter test tool/sheet.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:palier/moves/body.dart';
import 'package:palier/moves/move.dart';
import 'package:palier/moves/moves.dart';
import 'package:palier/moves/stage.dart';

void main() => test('sheet', () async {
      final stage = Stage(BodyMesh.parse(ByteData.sublistView(File('assets/moves/body.bin').readAsBytesSync())));
      final env = Platform.environment, only = env['ONLY']?.split(',');
      final chosen = [for (final m in moves.values) if (only == null || only.contains(m.slug)) m];
      final cell = double.parse(env['CELL'] ?? '300'), views = (env['VIEWS'] ?? '0,1,bad0,bad1').split(','), wide = int.parse(env['WIDE'] ?? '2');
      final rows = (chosen.length / wide).ceil();
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder)..drawColor(const Color(0xFF1C2125), BlendMode.src);
      for (final (i, m) in chosen.indexed) {
        for (final (j, view) in views.indexed) {
          final bad = view.startsWith('bad') ? m.wrong[int.parse(view[3])] : null;
          final yaw = view.startsWith('y') ? double.parse(view.substring(1)) : null;
          final t = bad != null || yaw != null ? (m.lowerFirst || bad?.flaw != Flaw.drift ? 1.0 : 0.2) : double.parse(view);
          canvas.save();
          canvas.translate(((i % wide) * views.length + j) * cell, (i ~/ wide) * cell);
          canvas.clipRect(Rect.fromLTWH(0, 0, cell - 2, cell - 2));
          final shot = m.shot(Take(t, flaw: bad?.flaw));
          stage.paint(canvas, Size(cell, cell), shot, m.camera(yaw: yaw), glow: m.glow);
          if (bad != null) {
            for (final p in m.look(bad.spot, shot.pose)) {
              canvas.drawCircle(stage.project(p), cell * 0.07, Paint()..color = wrongColour..style = PaintingStyle.stroke..strokeWidth = 3);
            }
          }
          canvas.restore();
        }
      }
      final image = await recorder.endRecording().toImage((cell * views.length * wide).toInt(), (cell * rows).toInt());
      File(env['OUT']!).writeAsBytesSync((await image.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List());
    });
