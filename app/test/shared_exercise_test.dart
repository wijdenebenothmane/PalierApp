import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:palier/core/api.dart';
import 'package:palier/core/auth.dart';
import 'package:palier/core/photo.dart';
import 'package:palier/core/store.dart';
import 'package:palier/features/exercise_page.dart';
import 'package:palier/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'samples.dart';
import 'store_test.dart' show SilentReminders;

Future<Uint8List> _picture(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), ui.Paint()..color = const Color(0xFF336699));
  final image = await recorder.endRecording().toImage(width, height);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  test('a photo is made small and keeps its shape', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (from, to) in [((1600, 1200), (640, 480)), ((300, 900), (213, 640)), ((50, 20), (50, 20))]) {
      final small = await smallPhoto(await _picture(from.$1, from.$2));
      final image = (await (await ui.instantiateImageCodec(small)).getNextFrame()).image;
      expect((image.width, image.height), to);
      expect(small.sublist(1, 4), 'PNG'.codeUnits);
    }
    await expectLater(smallPhoto(Uint8List.fromList(utf8.encode('no picture'))), throwsA(anything));
  });

  for (final admin in [true, false]) {
    testWidgets('an exercise everybody has: photo and steps for all, changes for admins (admin: $admin)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final photo = (await tester.runAsync(() => _picture(40, 30)))!;
      var photos = 0;
      final exercise = {
        'id': 'p', 'name': 'Pendulum squat', 'muscle': 'quads', 'equipment': 'machine', 'repMin': 8, 'repMax': 12, 'stepKg': 5, 'reviewDays': 14,
        'aliases': [], 'muted': false, 'custom': false, 'shared': true, 'picture': 'v1', 'timesDone': 0,
      };
      final api = ApiClient(client: MockClient((request) async {
        Object body = switch (request.url.path) {
          '/api/auth/login' => {'accessToken': 'a', 'refreshToken': 'r', 'user': {...userJson, 'isAdmin': admin}},
          '/api/exercises' => [exercise],
          '/api/board' => boardJson([]),
          '/api/stats' => statsJson,
          '/api/exercises/p' => {'exercise': exercise, 'sessions': [], 'steps': [], 'records': [], 'howTo': ['Lean back.', 'Push.'], 'animationUrl': 'https://example.com/a.gif', 'pictureCredit': 'Leg press, Ann, CC BY 2.0', 'picturePage': 'https://example.com/1'},
          _ => '',
        };
        if (request.url.path.endsWith('/picture')) {
          photos++;
          return http.Response.bytes(photo, 200, headers: {'content-type': 'application/octet-stream'});
        }
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }));
      final auth = Auth(api);
      await tester.runAsync(() => auth.signIn('sam@example.com', 'secret-1'));
      final store = TrainingStore(api, auth, SilentReminders());
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const MediaQuery(data: MediaQueryData(size: Size(390, 844), disableAnimations: true), child: ExercisePage(id: 'p')),
        ),
      ));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }

      expect(find.byType(Image), findsWidgets);
      expect(photos, 1);
      expect(find.text('Push.'), findsOneWidget);
      expect(find.text('See the animation on GitHub'), findsOneWidget);
      expect(find.text('© Gym visual'), findsOneWidget);
      expect(find.text('Photo: Leg press, Ann, CC BY 2.0 (made smaller)'), findsOneWidget);

      expect(find.byTooltip('More'), admin ? findsOneWidget : findsNothing);
      if (admin) {
        await tester.tap(find.byTooltip('More'));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Change the photo'), findsOneWidget);
        expect(find.text('Remove for everybody'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
