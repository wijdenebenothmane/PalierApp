import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:palier/core/api.dart';
import 'package:palier/core/auth.dart';
import 'package:palier/core/models.dart';
import 'package:palier/core/reminders/reminders.dart';
import 'package:palier/core/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'samples.dart';

/// A server that can go away, and refuse what it is sent.
class FakeServer {
  bool reachable = true, refusesLogs = false;
  final logged = <dynamic>[];
  int boards = 0;

  /// The 3D figure of the account, and how often another one came.
  Uint8List? figure;
  int figures = 0;
  Map<String, dynamic> get _user => {...userJson, if (figure != null) 'figure': 'v$figures'};
  String lastRefreshToken = '';

  /// The training plan, one of its days, and the ticks that came for it.
  Map<String, dynamic>? plan, planDate;
  final ticked = <dynamic>[];

  /// What was done on the machines, by id. Null: a server from before there was any.
  Map<String, dynamic>? cardio;

  late final client = MockClient((request) async {
    if (!reachable) throw http.ClientException('no network');
    http.Response json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
    switch (request.url.path) {
      case '/api/auth/login':
        return json({'accessToken': 'a', 'refreshToken': 'r1', 'user': _user});
      case '/api/auth/refresh':
        lastRefreshToken = jsonDecode(request.body)['refreshToken'];
        return json({'accessToken': 'b', 'refreshToken': 'r2', 'user': _user});
      case '/api/me':
        return json(_user);
      case '/api/me/figure' when request.method == 'PUT':
        figure = request.bodyBytes;
        figures++;
        return json(_user);
      case '/api/me/figure' when request.method == 'DELETE':
        figure = null;
        return json(_user);
      case '/api/me/figure' when figure != null:
        return http.Response.bytes(figure!, 200, headers: {'content-type': 'application/octet-stream'});
      case '/api/board':
        boards++;
        return json(boardJson([progressionJson()]));
      case '/api/stats':
        return json(statsJson);
      case '/api/exercises':
        return json([]);
      case '/api/plan':
        return plan == null ? http.Response('', 204) : json(plan!);
      case '/api/plan/dates':
        return json([?planDate]);
      case final path when path.startsWith('/api/plan/dates/'):
        ticked.add(jsonDecode(request.body));
        return json(planDate!);
      case '/api/cardio' when cardio != null:
        return json({'entries': [for (final e in cardio!.entries) {...e.value, 'id': e.key, 'kcal': 1}], 'bodyWeightKg': 82, 'weightKnown': true});
      case final path when path.startsWith('/api/cardio/') && cardio != null:
        final id = path.split('/').last;
        request.method == 'DELETE' ? cardio!.remove(id) : cardio![id] = jsonDecode(request.body);
        return http.Response('', 204);
      case '/api/workouts/log':
        if (refusesLogs) return json({'title': 'Too heavy.'}, 400);
        logged.add(jsonDecode(request.body));
        return json({'exercises': []});
    }
    return json({}, 404);
  });
}

class SilentReminders implements Reminders {
  int syncs = 0;
  @override
  void Function(String path)? onOpen;
  @override
  Future<void> clear() async {}
  @override
  Future<void> disable() async {}
  @override
  Future<ReminderState> enable() async => ReminderState.on;
  @override
  Future<ReminderState> state() async => ReminderState.on;
  @override
  Future<void> sync(Board board, User user) async => syncs++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  late SilentReminders reminders;

  setUp(() {
    server = FakeServer();
    reminders = SilentReminders();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  (Auth, TrainingStore) app() {
    final api = ApiClient(client: server.client);
    final auth = Auth(api);
    return (auth, TrainingStore(api, auth, reminders));
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));
  final squat = [{'name': 'squat', 'sets': [{'weightKg': 80, 'reps': 5}]}];

  test('signing in loads the board and schedules reminders', () async {
    final (auth, store) = app();
    await auth.signIn('sam@example.com', 'x');
    await settle();
    expect(store.board!.exercises.single.name, 'Lat pulldown');
    expect(reminders.syncs, 1);
  });

  test('a workout logged without a connection is sent once it is back, even after a restart', () async {
    final (auth, store) = app();
    await auth.signIn('sam@example.com', 'x');
    await settle();

    server.reachable = false;
    expect(await store.log(squat, DateTime(2026, 3, 10)), isNull);
    expect(store.waiting, 1);

    // The app is closed, then opened again, still offline: the last board shows.
    final (auth2, store2) = app();
    await auth2.restore();
    await settle();
    expect(auth2.signedIn, isTrue);
    expect(store2.board, isNotNull);
    expect(store2.waiting, 1);

    server.reachable = true;
    await store2.refresh();
    expect(store2.waiting, 0);
    expect(server.logged.single['date'], '2026-03-10');
    expect(server.logged.single['items'][0]['name'], 'squat');
  });

  test('an offline workout the server refuses is reported, never lost in silence', () async {
    final (auth, store) = app();
    await auth.signIn('sam@example.com', 'x');
    await settle();
    server.reachable = false;
    await store.log(squat, DateTime(2026, 3, 10));

    server
      ..reachable = true
      ..refusesLogs = true;
    await store.refresh();
    expect(store.waiting, 0);
    expect(store.notice, allOf(contains('squat'), contains('Too heavy.')));
  });

  test('a change made while loading triggers another load', () async {
    final (auth, store) = app();
    await auth.signIn('sam@example.com', 'x');
    await settle();
    final before = server.boards;
    await Future.wait([store.refresh(), store.refresh()]);
    expect(server.boards, before + 2);
  });

  test('renewing the session uses the token another tab saved last', () async {
    final (auth, _) = app();
    await auth.signIn('sam@example.com', 'x');
    await settle();
    FlutterSecureStorage.setMockInitialValues({'palier.refresh': 'from-other-tab'});
    await auth.restore();
    final api = ApiClient(client: server.client);
    await Auth(api).restore();
    expect(server.lastRefreshToken, 'from-other-tab');
  });

  test('signing out forgets everything', () async {
    final (auth, store) = app();
    await auth.signIn('sam@example.com', 'x');
    await settle();
    await auth.signOut();
    await settle();
    expect(store.board, isNull);
    expect((await SharedPreferences.getInstance()).getKeys().where((k) => k.contains('cache') || k.contains('outbox')), isEmpty);
  });
}
