import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:palier/core/api.dart';
import 'package:palier/core/auth.dart';
import 'package:palier/core/i18n.dart';
import 'package:palier/core/models.dart';
import 'package:palier/core/plan.dart';
import 'package:palier/core/store.dart';
import 'package:palier/features/journal_page.dart';
import 'package:palier/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_test.dart' show FakeServer, SilentReminders;

Workout _workout(DateTime date, List<String> names) => Workout.fromJson({
      'date': isoDate(date), 'title': null, 'notes': null, 'source': 'app', 'setCount': names.length, 'volumeKg': 600,
      'exercises': [
        for (final n in names) {'exerciseId': n, 'name': n, 'muscle': 'quads', 'equipment': 'machine', 'note': null, 'sets': [{'weightKg': 60, 'reps': 10}]},
      ],
    });

/// Bench press a week ago, and nothing else.
class _Store extends TrainingStore {
  _Store(super.api, super.auth, super.reminders);

  final asked = <String>[];
  final day = plusDays(today(), -7);
  var names = ['Bench press', 'Leg press'];

  @override
  Future<List<Workout>> workouts(DateTime from, DateTime to) async {
    asked.add(isoDate(from));
    return [if (!day.isBefore(from) && !day.isAfter(to) && names.isNotEmpty) _workout(day, names)];
  }

  @override
  Future<Workout?> saveWorkout(DateTime date, {String? title, String? notes, required List<WorkoutExercise> exercises}) async {
    names = [for (final e in exercises) e.name];
    return names.isEmpty ? null : _workout(date, names);
  }
}

void main() {
  setUpAll(initializeDateFormatting);

  testWidgets('the journal opens on today, and shows the day one chooses', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final api = ApiClient(client: FakeServer().client), store = _Store(api, Auth(api), SilentReminders());
    await tester.pumpWidget(ChangeNotifierProvider<TrainingStore>.value(
      value: store,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const MediaQuery(data: MediaQueryData(size: Size(390, 844), disableAnimations: true), child: Scaffold(body: JournalPage())),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text(fullDay(today())), findsOneWidget);
    expect(find.text('Nothing noted yet today.'), findsOneWidget);
    expect(find.text('Bench press'), findsNothing);
    expect(find.byTooltip('Back to today'), findsNothing);

    // The same day a week before.
    await tester.tap(find.byTooltip('Previous week'));
    await tester.pumpAndSettle();
    expect(find.text(fullDay(store.day)), findsOneWidget);
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('Leg press'), findsOneWidget);
    expect(find.text('Edit'), findsNWidgets(2));
    expect(store.asked, [isoDate(mondayOf(today())), isoDate(mondayOf(store.day))]);

    // Out with a swipe, and back.
    await tester.drag(find.text('Bench press'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Bench press'), findsNothing);
    expect(find.text('Leg press'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Bench press'), findsOneWidget);

    // The week is known by now.
    await tester.tap(find.byTooltip('Back to today'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing noted yet today.'), findsOneWidget);
    expect(store.asked, hasLength(2));

    // The week pushed aside, as a page is turned.
    await tester.drag(find.text('${today().day}'), const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(find.text('Bench press'), findsOneWidget);
    // From between two days too.
    final week = tester.getRect(find.ancestor(of: find.text('${store.day.day}'), matching: find.byType(GestureDetector)).last);
    expect(week.height, inInclusiveRange(50, 90));
    await tester.dragFrom(Offset(week.left + (week.width - 36) / 7 * 3 + 15, week.center.dy), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.text('Nothing noted yet today.'), findsOneWidget);
  });
}
