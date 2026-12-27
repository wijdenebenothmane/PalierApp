import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'auth.dart';
import 'i18n.dart';
import 'models.dart';
import 'reminders/reminders.dart';

/// Training data for the screens: shown from the last copy at once, then refreshed.
/// A workout logged without a connection waits here and is sent when it comes back.
class TrainingStore extends ChangeNotifier {
  TrainingStore(this.api, this.auth, this.reminders) {
    auth.addListener(_onAuth);
  }

  final ApiClient api;
  final Auth auth;
  final Reminders reminders;

  Board? board;
  Stats? stats;
  List<Exercise>? exercises;
  String? error;
  /// Something the user must know once, e.g. an offline workout the server refused.
  String? notice;
  bool loading = false;
  List<Json> _outbox = [];
  String? _owner;

  int get waiting => _outbox.length;

  static const _cacheKey = 'palier.cache', _outboxKey = 'palier.outbox';

  void _onAuth() {
    if (!auth.signedIn) {
      if (_owner != null) _forget();
      return;
    }
    final owner = auth.user?.email ?? 'offline';
    if (_owner == null) {
      _owner = owner;
      _restore().then((_) => refresh());
    }
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      _outbox = List<Json>.from(jsonDecode(prefs.getString(_outboxKey) ?? '[]'));
      if (prefs.getString(_cacheKey) case final cached?) _apply(jsonDecode(cached));
    } catch (_) {
      await prefs.remove(_cacheKey);
    }
    notifyListeners();
  }

  void _apply(dynamic data) {
    board = Board.fromJson(data['board']);
    stats = Stats.fromJson(data['stats']);
    exercises = [for (final e in data['exercises'] as List) Exercise.fromJson(e)];
  }

  Future<void> _forget() async {
    _owner = null;
    board = stats = exercises = error = null;
    _outbox = [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cacheKey);
    await prefs.remove(_outboxKey);
    await reminders.clear();
    notifyListeners();
  }

  void dismissNotice() {
    notice = null;
    notifyListeners();
  }

  bool _again = false;

  Future<void> refresh() async {
    // What is being loaded may predate the change that asked for this: go round once more.
    if (loading) {
      _again = true;
      return;
    }
    loading = true;
    notifyListeners();
    try {
      await auth.retry();
      await _flushOutbox();
      final results = await Future.wait([api.get('/api/board'), api.get('/api/stats?weeks=12'), api.get('/api/exercises')]);
      final data = {'board': results[0], 'stats': results[1], 'exercises': results[2]};
      _apply(data);
      error = null;
      await (await SharedPreferences.getInstance()).setString(_cacheKey, jsonEncode(data));
      if (auth.user case final user?) await reminders.sync(board!, user);
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      loading = false;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      await refresh();
    }
  }

  // ── Logging ──────────────────────────────────────────────────────────────

  Future<List<LoggedExercise>> preview(String text, DateTime date) async {
    final r = await api.post('/api/workouts/preview', {'text': text, 'date': isoDate(date)});
    return [for (final e in r['exercises'] as List) LoggedExercise.fromJson(e)];
  }

  /// Null when there is no connection: the workout is kept and sent later.
  Future<List<LoggedExercise>?> log(List<Json> items, DateTime date) async {
    final body = {'date': isoDate(date), 'items': items};
    try {
      final r = await api.post('/api/workouts/log', body);
      refresh();
      return [for (final e in r['exercises'] as List) LoggedExercise.fromJson(e)];
    } on ApiException catch (e) {
      if (!e.isOffline) rethrow;
      _outbox.add(body);
      await _saveOutbox();
      notifyListeners();
      return null;
    }
  }

  Future<void> _flushOutbox() async {
    while (_outbox.isNotEmpty) {
      try {
        await api.post('/api/workouts/log', _outbox.first);
      } on ApiException catch (e) {
        // Refused for good: keeping it would block everything behind it, but never drop it silently.
        if (e.status != 400) rethrow;
        final names = [for (final i in _outbox.first['items'] as List) i['name']].join(', ');
        notice = t('A workout saved offline on ${_outbox.first['date']} was refused ($names): ${e.message}',
            'Une séance gardée hors ligne le ${_outbox.first['date']} a été refusée ($names) : ${e.message}');
      }
      _outbox.removeAt(0);
      await _saveOutbox();
    }
  }

  Future<void> _saveOutbox() async => (await SharedPreferences.getInstance()).setString(_outboxKey, jsonEncode(_outbox));

  // ── Everything else ──────────────────────────────────────────────────────

  Future<List<Workout>> workouts(DateTime from, DateTime to) async =>
      [for (final w in await api.get('/api/workouts?from=${isoDate(from)}&to=${isoDate(to)}') as List) Workout.fromJson(w)];

  Future<Workout?> saveWorkout(DateTime date, {String? title, String? notes, required List<WorkoutExercise> exercises}) async {
    final r = await api.put('/api/workouts/${isoDate(date)}', {
      'title': title,
      'notes': notes,
      'exercises': [for (final e in exercises) {'exerciseId': e.exerciseId, 'note': e.note, 'sets': [for (final s in e.sets) s.toJson()]}],
    });
    refresh();
    return r == null ? null : Workout.fromJson(r);
  }

  Future<ExerciseDetail> exercise(String id) async => ExerciseDetail.fromJson(await api.get('/api/exercises/$id'));

  Future<void> updateExercise(String id, Json changes) async {
    await api.put('/api/exercises/$id', changes);
    await refresh();
  }

  Future<void> snooze(String id, int days) async {
    await api.post('/api/exercises/$id/snooze', {'days': days});
    await refresh();
  }

  Future<void> merge(String id, String intoId) async {
    await api.post('/api/exercises/$id/merge', {'intoId': intoId});
    await refresh();
  }

  /// Takes back an added exercise. The server refuses once somebody has logged it.
  Future<void> removeExercise(String id) async {
    await api.delete('/api/exercises/$id');
    await refresh();
  }

  /// The small PNG of [smallPhoto], or null for none.
  Future<void> setPhoto(String id, Uint8List? png) async {
    png == null ? await api.delete('/api/exercises/$id/picture') : await api.put('/api/exercises/$id/picture', png);
    await refresh();
  }

  final _photos = <String, Future<Uint8List>>{};

  /// The photo of an exercise, fetched once. [version] is [Exercise.picture].
  Future<Uint8List> photo(String id, String version) => _photos['$id $version'] ??= _fetchPhoto(id, version);

  Future<Uint8List> _fetchPhoto(String id, String version) async {
    try {
      return await api.get('/api/exercises/$id/picture?v=$version') as Uint8List;
    } catch (_) {
      _photos.remove('$id $version'); // the next look tries again
      rethrow;
    }
  }

  Progression? progressionOf(String exerciseId) => board?.exercises.where((p) => p.exerciseId == exerciseId).firstOrNull;
}
