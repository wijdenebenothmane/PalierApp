// Draws the frames of the exercise GIFs. Run through tools/mannequin/make_gifs.py, which turns them into GIFs.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:palier/moves/body.dart';
import 'package:palier/moves/move.dart';
import 'package:palier/moves/moves.dart';
import 'package:palier/moves/stage.dart';

void main() => test('frames', () async {
      final env = Platform.environment, size = double.parse(env['SIZE']!), out = env['OUT']!;
      final only = env['ONLY']?.split(','), share = int.parse(env['SHARE'] ?? '0'), of = int.parse(env['OF'] ?? '1');
      final stage = Stage(BodyMesh.parse(ByteData.sublistView(File('assets/moves/body.bin').readAsBytesSync())));
      for (final (i, m) in moves.values.indexed) {
        if (i % of != share || (only != null && !only.contains(m.slug))) continue;
        // The far end of the movement comes first: a squat is easier to recognise at the bottom than standing up.
        const effort = 9, easy = 13;
        final first = m.lowerFirst ? easy : effort, second = m.lowerFirst ? effort : easy;
        final times = [
          1.0,
          for (var f = 1; f < second; f++) 1 - part(f / second, 0, 1),
          0.0,
          for (var f = 1; f < first; f++) part(f / first, 0, 1),
        ];
        final recorder = PictureRecorder(), canvas = Canvas(recorder)..drawColor(const Color(0xFF1C2125), BlendMode.src);
        final camera = m.camera();
        for (final (f, t) in times.indexed) {
          canvas.save();
          canvas.translate(f * size, 0);
          canvas.clipRect(Rect.fromLTWH(0, 0, size, size));
          stage.paint(canvas, Size(size, size), m.shot(Take(t)), camera, glow: m.glow);
          canvas.restore();
        }
        final image = await recorder.endRecording().toImage((size * times.length).toInt(), size.toInt());
        // The second pause is where the frame count changes: its position is in the name.
        File('$out/${m.slug}.$second.png').writeAsBytesSync((await image.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List());
        image.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 5)));
