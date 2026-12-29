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
import 'package:palier/features/session_page.dart';
import 'package:palier/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_test.dart' show FakeServer, SilentReminders;

Json _curls({List<bool> done = const [false, false, false], String status = 'today'}) => {
      'date': isoDate(today()), 'focus': 'arms', 'muscles': ['biceps'], 'week': 1, 'status': status,
      'exercises': [
        {
          'exerciseId': 'curl', 'name': 'Dumbbell curl', 'muscle': 'biceps', 'equipment': 'dumbbell', 'planned': true, 'raised': false, 'stepKg': 2, 'kcalPerSet': 10, 'secondsPerSet': 120,
          'sets': [for (final (i, d) in done.indexed) {'weightKg': 8 + 2 * i, 'reps': 10, 'done': d}],
        },
      ],
    };

final Json _plan = {
  'routine': 'oneMusclePerDay', 'startsOn': isoDate(today()), 'endsOn': isoDate(plusDays(today(), 363)), 'weeks': 52, 'stepWeeks': 4, 'sets': 3, 'reps': 10,
  'restSeconds': 90, 'repPauseSeconds': 1, 'ramp': true, 'level': 'beginner', 'bodyWeightKg': 80, 'today': isoDate(today()), 'week': 1,
  'sessionsDone': 0, 'sessionsMissed': 0, 'kcalBurned': 0, 'days': [], 'sessions': [],
};

void main() {
  test('a moved session keeps the day of the week it belongs to', () {
    expect(PlanDate.fromJson({..._curls(), 'date': '2026-03-02', 'planDay': 'wednesday'}).planDay, DateTime.wednesday);
    expect(PlanDate.fromJson({..._curls(), 'date': '2026-03-02'}).planDay, DateTime.monday);
  });

  test('a day closed without an exercise is done, and does not count on it any more', () {
    final curls = _curls(done: [true, true, true]), one = (curls['exercises'] as List).single as Json;
    final skipped = {...one, 'exerciseId': 'wrist', 'skipped': true, 'sets': [for (final s in one['sets'] as List) {...s as Json, 'done': false}]};
    final day = PlanDate.fromJson({...curls, 'status': 'done', 'exercises': [one, skipped]});
    expect((day.status, day.tasks, day.tasksDone, day.kcal), (SessionStatus.done, 3, 3, 30));
    expect(day.exercises.map((e) => e.leftOut), [null, 'Skipped']);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  final key = isoDate(today());

  setUp(() {
    server = FakeServer()
      ..plan = _plan
      ..planDate = _curls();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  (Auth, TrainingStore) app() {
    final api = ApiClient(client: server.client);
    final auth = Auth(api);
    return (auth, TrainingStore(api, auth, SilentReminders()));
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));
  List<PlannedSet> ticked(PlanDate day, List<bool> done) => [for (final (i, s) in day.exercises.single.sets.indexed) s.edited(done: done[i])];

  test('the split goes round over the chosen days', () {
    final a = PlanAnswers()..choose(Routine.pushPullLegs);
    expect([for (final d in a.days) (d.weekday, d.focus)], [(1, PlanFocus.push), (3, PlanFocus.pull), (5, PlanFocus.legs)]);
    a.weekdays.addAll([2, 4, 6]);
    expect([for (final d in a.days) d.focus], [PlanFocus.push, PlanFocus.pull, PlanFocus.legs, PlanFocus.push, PlanFocus.pull, PlanFocus.legs]);
    a.ownDays[6] = (focus: PlanFocus.custom, muscles: [Muscle.abs]);
    expect(a.days.last.muscles, [Muscle.abs]);
  });

  test('sets ticked without a connection stay ticked after a restart, and only their last state is sent', () async {
    final (auth, store) = app();
    await auth.signIn('sam@example.com', 'x');
    await settle();
    final day = store.dates[key]!;

    server.reachable = false;
    await store.tick(day, 'curl', ticked(day, [true, false, false]));
    await store.tick(day, 'curl', ticked(day, [true, true, false]));
    expect((store.dates[key]!.setsDone, store.dates[key]!.kcalBurned, store.waiting), (2, 20, 1));

    final (auth2, store2) = app();
    await auth2.restore();
    await settle();
    expect(store2.dates[key]!.setsDone, 2);

    server.reachable = true;
    await store2.refresh();
    expect(store2.waiting, 0);
    expect(server.ticked, hasLength(1));
    expect([for (final s in server.ticked.single['exercises'][0]['sets'] as List) s['done']], [true, true, false]);
  });

  test('quick ticks arrive in order, the last one complete', () async {
    final (auth, store) = app();
    await auth.signIn('sam@example.com', 'x');
    await settle();
    final day = store.dates[key]!;
    await Future.wait([
      store.tick(day, 'curl', ticked(day, [true, false, false])),
      store.tick(day, 'curl', ticked(day, [true, true, false])),
      store.tick(day, 'curl', ticked(day, [true, true, true])),
    ]);
    expect([for (final s in server.ticked.last['exercises'][0]['sets'] as List) s['done']], [true, true, true]);
    expect((store.dates[key]!.status, store.waiting), (SessionStatus.done, 0));
  });

  testWidgets('ticking a set starts the rest, and the last one ends the session', (tester) async {
    await initializeDateFormatting();
    final (_, store) = app();
    store
      ..plan = Plan.fromJson(_plan)
      ..dates[key] = PlanDate.fromJson(_curls(done: [false, true, false]));
    server.reachable = false;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: store,
      child: MaterialApp(theme: buildTheme(Brightness.light), home: MediaQuery(data: const MediaQueryData(size: Size(390, 844), disableAnimations: true), child: SessionPage(date: today()))),
    ));
    expect(find.textContaining('1 of 3 sets'), findsOneWidget);
    expect(find.text('Rest'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Dumbbell curl, set 1'));
    await tester.pump();
    expect(find.textContaining('2 of 3 sets'), findsOneWidget);
    expect(find.text('Rest'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Dumbbell curl, set 3'));
    await tester.pump();
    expect(find.text('Session done'), findsOneWidget);
    expect(find.text('Rest'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
}
