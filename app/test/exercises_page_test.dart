import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:palier/core/api.dart';
import 'package:palier/core/auth.dart';
import 'package:palier/core/cardio.dart';
import 'package:palier/core/models.dart';
import 'package:palier/core/store.dart';
import 'package:palier/features/exercises_page.dart';
import 'package:palier/ui/load_visual.dart';
import 'package:palier/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_test.dart' show FakeServer, SilentReminders;

Exercise _exercise(String name, {String? slug, bool custom = false, String equipment = 'machine'}) => Exercise.fromJson({
      'id': name, 'name': name, 'slug': slug, 'muscle': 'quads', 'equipment': equipment, 'repMin': 8, 'repMax': 12, 'stepKg': 5, 'reviewDays': 14,
      'aliases': [if (custom) 'the pendulum'], 'note': null, 'muted': false, 'custom': custom, 'timesDone': 0, 'lastDate': null,
    });

void main() {
  testWidgets('a machine someone added is among theirs before they have used it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(client: FakeServer().client);
    final store = TrainingStore(api, Auth(api), SilentReminders())..exercises = [_exercise('Hack squat'), _exercise('Pendulum squat', custom: true)];
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: store,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const MediaQuery(data: MediaQueryData(size: Size(390, 844), disableAnimations: true), child: Scaffold(body: ExercisesPage())),
      ),
    ));

    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Yours'), lessThan(top('Pendulum squat')));
    expect(top('Pendulum squat'), lessThan(top('Not tried yet')));
    expect(top('Not tried yet'), lessThan(top('Hack squat')));
    // It has no film of its own, so its equipment stands for it.
    expect(find.byType(LoadGlyph), findsNWidgets(2));

    await tester.enterText(find.byType(TextField), 'the pendulum');
    await tester.pump();
    expect(find.text('Pendulum squat'), findsOneWidget);
    expect(find.text('Hack squat'), findsNothing);
    expect(find.text('Rowing machine'), findsNothing);

    // The cardio machines are only pictures, whatever the server knows.
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Cardio').first);
    await tester.pump();
    expect(find.text('Hack squat'), findsNothing);
    expect(find.text('Treadmill'), findsOneWidget);
    expect(find.text('No exercise matches'), findsNothing);
    await tester.enterText(find.byType(TextField), 'rameur');
    await tester.pump();
    expect(find.text('Rowing machine'), findsOneWidget);
    expect(find.text('Treadmill'), findsNothing);
  });

  test('every cardio machine has its picture, by everybody', () {
    for (final m in cardio) {
      for (final who in ['', 'man/', 'woman/']) {
        final file = File('assets/cardio/$who${m.slug}.webp');
        expect(file.existsSync(), isTrue, reason: file.path);
        expect(file.lengthSync(), inInclusiveRange(3000, 60000), reason: file.path);
      }
    }
  });
}
