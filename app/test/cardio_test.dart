import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:palier/core/api.dart';
import 'package:palier/core/auth.dart';
import 'package:palier/core/cardio.dart';
import 'package:palier/core/i18n.dart';
import 'package:palier/core/plan.dart';
import 'package:palier/core/store.dart';
import 'package:palier/ui/cardio_widgets.dart';
import 'package:palier/ui/swipe.dart';
import 'package:palier/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store_test.dart' show FakeServer, SilentReminders;

CardioEntry _entry(String id, double minutes, {String machine = 'treadmill', int day = 1, Map<CardioField, double> settings = const {CardioField.speedKmh: 5}, String? planned}) =>
    CardioEntry(id: id, date: DateTime(2026, 3, day), machine: machine, effort: CardioEffort(minutes, settings), planCardioId: planned);

/// A Tuesday that asks for 20 minutes of rowing between two exercises.
Map<String, dynamic> _day() => {
      'date': '2026-03-10', 'focus': 'push', 'muscles': ['chest'], 'week': 1, 'status': 'today',
      'exercises': [
        for (final id in ['a', 'b'])
          {'exerciseId': id, 'name': id, 'muscle': 'chest', 'equipment': 'machine', 'planned': true, 'raised': false, 'stepKg': 2.5, 'kcalPerSet': 10, 'secondsPerSet': 60, 'note': null,
           'sets': [{'weightKg': 20, 'reps': 10, 'done': false}]},
      ],
      'cardio': [
        {'planCardioId': 'p', 'entryId': null, 'machine': 'rowing-machine', 'asked': {'minutes': 20, 'cadence': 27}, 'effort': {'minutes': 20, 'cadence': 27}, 'at': 1, 'kcal': 207, 'note': null},
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializeDateFormatting);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('calories are those of the server', () {
    // The same lines as in CardioTests.cs.
    const f = CardioField.values;
    void check(int kcal, String machine, double minutes, Map<String, double> settings, [double weight = 80]) =>
        expect(cardioKcal(machine, CardioEffort(minutes, {for (final e in settings.entries) f.byName(e.key): e.value}), weight), kcal, reason: '$machine $minutes $settings');
    check(106, 'treadmill', 15, {'speedKmh': 5, 'inclinePercent': 4.5});
    check(132, 'treadmill', 15, {'speedKmh': 5, 'kcal': 132});
    check(421, 'treadmill', 30, {'speedKmh': 10});
    check(421, 'treadmill', 30, {'distanceKm': 5});
    check(194, 'treadmill', 20, {'speedKmh': 7, 'inclinePercent': 1}, 90);
    check(443, 'incline-walk', 40, {'speedKmh': 5, 'inclinePercent': 12}, 78);
    check(220, 'upright-bike', 30, {'level': 5, 'cadence': 70});
    check(260, 'spin-bike', 30, {'watts': 116.7, 'level': 9});
    check(177, 'recumbent-bike', 30, {'level': 4, 'cadence': 65});
    check(170, 'air-bike', 15, {'cadence': 60});
    check(301, 'elliptical', 30, {'level': 7, 'cadence': 70, 'inclinePercent': 5});
    check(283, 'stair-climber', 20, {'cadence': 60});
    check(283, 'stair-climber', 20, {'level': 5});
    check(270, 'rowing-machine', 20, {'distanceKm': 4.5});
    check(207, 'rowing-machine', 20, {'cadence': 27});
    check(187, 'ski-machine', 20, {});
  });

  test('the longest time is the first record, and the first to reach it keeps it', () {
    final records = cardioRecords('treadmill', [_entry('c', 30, day: 9), _entry('b', 30, day: 5), _entry('a', 10, settings: {CardioField.speedKmh: 12}), _entry('x', 90, machine: 'air-bike')], 80);
    expect(records.first, (label: 'Longest time', value: '30 min', date: DateTime(2026, 3, 5)));
    expect(records.firstWhere((r) => r.label == 'Top speed').value, '12 km/h');
    expect(records.firstWhere((r) => r.label == 'Distance').value, '2.5 km');
    expect(longestBefore('treadmill', [_entry('a', 40), _entry('b', 20)], 'a'), 20);
    expect(longestBefore('ski-machine', [_entry('a', 40)]), isNull);
  });

  test('a session is told in one line, and every machine starts with its own settings', () {
    expect(describeEffort('treadmill', const CardioEffort(15, {CardioField.speedKmh: 5, CardioField.inclinePercent: 4.5})), '15 min · 5 km/h · 4.5 %');
    for (final m in cardioMachines) {
      expect(m.start.settings.keys, unorderedEquals(m.main), reason: m.slug);
    }
  });

  test('planned cardio sits among the exercises and is ticked by what was done', () {
    final day = PlanDate.fromJson(_day());
    expect([for (final i in day.items) i.exercise?.name ?? i.cardio!.machine], ['a', 'rowing-machine', 'b']);
    expect((day.tasks, day.tasksDone, day.kcal, day.minutes), (3, 0, 227, 22));

    // Logged on its own, it still takes the place of its machine.
    final done = day.withCardio(_entry('e', 25, machine: 'rowing-machine', day: 10, settings: {CardioField.cadence: 27}), 80);
    expect(done.cardio.single.entryId, 'e');
    expect(done.cardio.single.planCardioId, 'p');
    expect((done.tasksDone, done.kcalBurned), (1, 258));
    final extra = done.withCardio(_entry('f', 10, day: 10), 80);
    expect([for (final c in extra.cardio) c.planned], [true, false]);
    expect(extra.tasks, 3);
    expect(extra.withoutCardio('f', 80).withoutCardio('e', 80).cardio.single.effort.minutes, 20);
  });

  test('cardio logged without a connection is shown at once and sent later, once', () async {
    final server = FakeServer(), api = ApiClient(client: server.client), auth = Auth(api), store = TrainingStore(api, auth, SilentReminders());
    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));
    await auth.signIn('sam@example.com', 'x');
    await settle();
    // A server that does not know cardio yet does not stop the rest from loading.
    expect((store.error, store.board == null), (null, false));

    server.reachable = false;
    await store.saveCardio(_entry('1', 15));
    await store.saveCardio(_entry('1', 20));
    await store.saveCardio(_entry('2', 5, day: 3));
    await store.deleteCardio(_entry('2', 5, day: 3));
    expect([for (final e in store.cardio) (e.id, e.effort.minutes)], [('1', 20.0)]);
    expect(store.waiting, 2);

    server
      ..reachable = true
      ..cardio = {};
    await store.refresh();
    expect(store.waiting, 0);
    expect(server.cardio!.keys, ['1']);
    expect(server.cardio!['1']['effort'], {'minutes': 20.0, 'speedKmh': 5.0});
    expect(store.cardio.single.effort.minutes, 20);
    expect(store.bodyWeightKg, 82);
  });

  Future<TrainingStore> show(WidgetTester tester, Widget child) async {
    I18n.instance.set('en');
    final api = ApiClient(client: FakeServer().client), store = TrainingStore(api, Auth(api), SilentReminders());
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(ChangeNotifierProvider.value(value: store, child: MaterialApp(theme: buildTheme(Brightness.light), home: Scaffold(body: ListView(children: [child])))));
    return store;
  }

  testWidgets('a swipe to the left takes an entry off, with a way back; to the right it opens it', (tester) async {
    final store = await show(tester, Builder(builder: (context) => CardioRows(entries: context.watch<TrainingStore>().cardio)));
    await store.saveCardio(_entry('1', 15));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Treadmill'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Treadmill'), findsNothing);
    expect(store.cardio, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Treadmill'), findsOneWidget);

    await tester.drag(find.text('Treadmill'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('What you did'), findsOneWidget);
    await tester.tap(find.text('30 min'));
    await tester.pump();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.cardio.single.effort.minutes, 30);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a row is moved by its grip', (tester) async {
    final names = ['one', 'two', 'three'];
    await show(tester, StatefulBuilder(
      builder: (context, setState) => SortableList(
        count: 3, onMove: (from, to) => setState(() => names.insert(to, names.removeAt(from))),
        itemBuilder: (_, i) => SizedBox(key: ValueKey(names[i]), height: 80, child: Row(children: [Expanded(child: Text(names[i])), Grip(index: i, label: names[i])])),
      ),
    ));
    final hold = await tester.startGesture(tester.getCenter(find.byType(Grip).first));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 10; i++) {
      await hold.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await hold.up();
    await tester.pumpAndSettle();
    expect(names, ['two', 'one', 'three']);
  });
}
