import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'auth.dart';
import 'cardio.dart';
import 'i18n.dart';
import 'links.dart';
import 'models.dart';
import 'plan.dart';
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

  /// Everything done on the cardio machines, newest first.
  List<CardioEntry> cardio = [];

  /// What calories are worked out from; [weightKnown] is false when it is only a usual one.
  double bodyWeightKg = 70;
  bool weightKnown = false;
  List<CardioEntry> cardioOn(DateTime date) => [for (final e in cardio) if (isoDate(e.date) == isoDate(date)) e];

  /// Null without a training plan.
  Plan? plan;

  /// The days of the plan seen so far, by date. A date asked for and not in there is a day of rest.
  final Map<String, PlanDate> dates = {};
  final _datesLoaded = <String>{};
  String? error;
  /// Something the user must know once, e.g. an offline workout the server refused.
  String? notice;
  bool loading = false;
  List<Json> _outbox = [];
  String? _owner;

  /// The other accounts: linked, or waiting for an answer.
  List<Link> links = [];

  /// Everybody whose training can be looked at, oneself (null) first.
  List<Link?> get people => [null, for (final l in links) if (l.status == LinkStatus.linked) l];

  /// Whose training this is: null for one's own.
  Link? get viewed => api.viewed;

  /// Whether what is on screen can be changed: everybody changes only their own.
  bool get mine => viewed == null;

  /// Goes up when the data becomes somebody else's: what was asked for before is no longer wanted.
  int _turn = 0;

  /// What the server has not seen yet of the training on screen.
  List<Json> get _pending => mine ? _outbox : const [];

  /// Workouts kept until the connection is back. The ticks of one day are one workout.
  int get waiting => _pending.where((e) => !e.containsKey('tick')).length + {for (final e in _pending) ?e['tick']}.length;

  static const _cacheKey = 'palier.cache', _outboxKey = 'palier.outbox', _linksKey = 'palier.links';
  String get _cache => mine ? _cacheKey : '$_cacheKey.${viewed!.userId}';

  void _onAuth() {
    if (!auth.signedIn) {
      if (_owner != null) _forget();
      return;
    }
    final owner = auth.user?.email ?? 'offline';
    if (_owner == null) {
      _owner = owner;
      _start();
    }
  }

  Future<void> _start() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      _outbox = List<Json>.from(jsonDecode(prefs.getString(_outboxKey) ?? '[]'));
      links = [for (final l in jsonDecode(prefs.getString(_linksKey) ?? '[]') as List) Link.fromJson(l)];
    } catch (_) {
      await prefs.remove(_linksKey);
    }
    await _show();
  }

  /// The last copy, then what the server says.
  Future<void> _show() async {
    final turn = _turn;
    await _restore();
    if (turn == _turn) await refresh();
  }

  /// Shows the training of a linked account, or one's own again.
  Future<void> view(Link? who) async {
    if (who?.userId == viewed?.userId) return;
    _clear();
    api.viewed = who;
    notifyListeners();
    await _show();
  }

  void _clear() {
    _turn++;
    loading = _again = false;
    _soon?.cancel();
    board = stats = exercises = error = plan = null;
    cardio = [];
    bodyWeightKg = 70;
    weightKnown = false;
    dates.clear();
    _datesLoaded.clear();
  }

  // ── Linked accounts ──

  Future<void> _applyLinks(dynamic json) async {
    links = [for (final l in json as List) Link.fromJson(l)];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_linksKey, jsonEncode(links));
    // Nothing stays here of somebody who is not linked any more.
    for (final name in prefs.getKeys().where((k) => k.startsWith('$_cacheKey.')).toList()) {
      if (!people.any((l) => l != null && name.endsWith(l.userId))) await prefs.remove(name);
    }
    if (viewed case final who? when !people.any((l) => l?.userId == who.userId)) _ended(who);
    notifyListeners();
  }

  void _ended(Link who) {
    view(null);
    notice = t("Your account is no longer linked to ${who.name}'s.", "Votre compte n'est plus lié à celui de ${who.name}.");
    notifyListeners();
  }

  Future<void> _loadLinks() async {
    final owner = _owner, json = await api.get('/api/links');
    if (owner != null && owner == _owner) await _applyLinks(json);
  }

  /// Asks for a link, or accepts it when they had asked first.
  Future<Link> link(String email) async {
    final link = Link.fromJson(await api.post('/api/links', {'email': email}));
    await _loadLinks();
    return link;
  }

  Future<void> acceptLink(Link link) async {
    await api.post('/api/links/${link.id}/accept');
    await _loadLinks();
  }

  Future<void> removeLink(Link link) async {
    await api.delete('/api/links/${link.id}');
    await _loadLinks();
  }

  Future<void> _restore() async {
    final turn = _turn, prefs = await SharedPreferences.getInstance();
    if (turn != _turn) return;
    try {
      if (prefs.getString(_cache) case final cached?) {
        final data = jsonDecode(cached);
        _apply(data);
        _applyCardio(data['cardio']);
        _applyPlan(data);
      }
    } catch (_) {
      await prefs.remove(_cache);
    }
    notifyListeners();
  }

  void _apply(dynamic data) {
    board = Board.fromJson(data['board']);
    stats = Stats.fromJson(data['stats']);
    exercises = [for (final e in data['exercises'] as List) Exercise.fromJson(e)];
  }

  void _applyCardio(dynamic data) {
    if (data == null) return;
    bodyWeightKg = (data['bodyWeightKg'] as num).toDouble();
    weightKnown = data['weightKnown'];
    cardio = [for (final e in data['entries'] as List) CardioEntry.fromJson(e)];
    // What the server has not seen yet.
    for (final e in _pending) {
      if (e['cardio'] case final String id) _place(id, _entryIn(e));
    }
  }

  static CardioEntry? _entryIn(Json waiting) => waiting['entry'] == null ? null : CardioEntry.fromJson({...waiting['entry'], 'id': waiting['cardio']});

  /// Puts an entry among the others, or takes it off.
  void _place(String id, CardioEntry? entry) {
    final others = [for (final e in cardio) if (e.id != id) e];
    if (entry != null) {
      final at = others.indexWhere((e) => !e.date.isAfter(entry.date));
      others.insert(at < 0 ? others.length : at, entry);
    }
    cardio = others;
  }

  void _placeOnDates(String id, CardioEntry? entry) => dates.updateAll((date, day) => entry != null && isoDate(entry.date) == date
      ? day.withCardio(entry, bodyWeightKg)
      : day.cardio.any((c) => c.entryId == id) ? day.withoutCardio(id, bodyWeightKg) : day);

  /// Weeks looked at earlier stay on screen until they are loaded again.
  void _applyPlan(dynamic data) {
    plan = data['plan'] == null ? null : Plan.fromJson(data['plan']);
    if (plan == null) dates.clear();
    _datesLoaded.clear();
    if (data['dates'] case final Map loaded) _addDates(loaded['list'], DateTime.parse(loaded['from']), DateTime.parse(loaded['to']));
  }

  void _addDates(dynamic list, DateTime from, DateTime to) {
    for (var d = from; !d.isAfter(to); d = plusDays(d, 1)) {
      _datesLoaded.add(isoDate(d));
      dates.remove(isoDate(d));
    }
    for (final j in list as List) {
      final day = PlanDate.fromJson(j);
      dates[isoDate(day.date)] = day;
    }
    // Ticks the server has not seen yet.
    for (final e in _pending) {
      if (dates[e['tick']] case final day?) {
        dates[e['tick']] = day.withSets(e['exerciseId'], [for (final s in e['sets'] as List) PlannedSet.fromJson(s)]);
      }
      if (e['cardio'] case final String id) _placeOnDates(id, _entryIn(e));
    }
  }

  Future<void> _forget() async {
    _owner = null;
    _clear();
    api.viewed = null;
    links = [];
    _outbox = [];
    final prefs = await SharedPreferences.getInstance();
    for (final name in [...prefs.getKeys().where((k) => k.startsWith(_cacheKey)), _linksKey, _outboxKey]) {
      await prefs.remove(name);
    }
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
    final turn = _turn, who = viewed;
    try {
      await auth.retry();
      await _flushOutbox();
      if (turn != _turn) return;
      final ticks = _ticks, monday = mondayOf(today());
      final (from, to) = (plusDays(monday, -7), plusDays(monday, 13));
      final results = await Future.wait([
        api.get('/api/board'), api.get('/api/stats?weeks=12'), api.get('/api/exercises'),
        api.get('/api/plan'), api.get('/api/plan/dates?from=${isoDate(from)}&to=${isoDate(to)}'),
        // The app can be ahead of the server.
        for (final path in const ['/api/cardio', '/api/links']) api.get(path).then<dynamic>((r) => r, onError: (Object e) => e is ApiException && e.status == 404 ? null : throw e),
      ]);
      // Somebody signed out or went to another profile meanwhile: this is not what they look at.
      if (turn != _turn) return;
      final data = {
        'board': results[0], 'stats': results[1], 'exercises': results[2],
        'cardio': results[5],
        'plan': results[3], 'dates': {'from': isoDate(from), 'to': isoDate(to), 'list': results[4]},
      };
      _apply(data);
      // An answer from before a tick would undo it on screen.
      if (ticks == _ticks) {
        _applyCardio(data['cardio']);
        _applyPlan(data);
      } else {
        _again = true;
      }
      error = null;
      await (await SharedPreferences.getInstance()).setString(_cache, jsonEncode(data));
      if (turn != _turn) return;
      if (results[6] case final links?) await _applyLinks(links);
      // The reminders of this device are about whoever holds it.
      if (auth.user case final user? when turn == _turn && mine) await reminders.sync(board!, user);
    } on ApiException catch (e) {
      if (turn != _turn) return;
      if (who != null && e.status == 403) {
        try {
          await _loadLinks();
        } on ApiException catch (_) {}
        if (turn == _turn) _ended(who);
      } else {
        error = e.message;
      }
    } finally {
      if (turn == _turn) {
        loading = false;
        notifyListeners();
      }
    }
    if (turn == _turn && _again) {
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

  Future<void>? _flushing;

  /// One at a time, in order, whoever asks.
  Future<void> _flushOutbox() => _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<void> _flush() async {
    // Only ever one's own, and so only from there.
    while (mine && _outbox.isNotEmpty) {
      final first = _outbox.first;
      try {
        if (first['cardio'] case final String id) {
          first['entry'] == null ? await api.delete('/api/cardio/$id') : await api.put('/api/cardio/$id', first['entry']);
        } else if (first['tick'] case final String date) {
          await api.put('/api/plan/dates/$date', {'exercises': [{'exerciseId': first['exerciseId'], 'sets': first['sets']}]});
        } else {
          await api.post('/api/workouts/log', first);
        }
      } on ApiException catch (e) {
        // Refused for good: keeping it would block everything behind it, but never drop it silently.
        if (first['cardio'] != null && const [400, 404, 409].contains(e.status)) {
          notice = t('Your cardio (${first['name']}) was refused: ${e.message}', 'Votre cardio (${first['name']}) a été refusé : ${e.message}');
          await _drop(first);
          continue;
        }
        if (first['tick'] case final String date when const [400, 404, 409].contains(e.status)) {
          notice = t('A change to your session of $date was refused (${first['name']}): ${e.message}', 'Une modification de votre séance du $date a été refusée (${first['name']}) : ${e.message}');
          await _drop(first);
          continue;
        }
        if (e.status != 400 || first['tick'] != null || first['cardio'] != null) rethrow;
        final names = [for (final i in _outbox.first['items'] as List) i['name']].join(', ');
        notice = t('A workout saved offline on ${_outbox.first['date']} was refused ($names): ${e.message}',
            'Une séance gardée hors ligne le ${_outbox.first['date']} a été refusée ($names) : ${e.message}');
      }
      await _drop(first);
    }
  }

  Future<void> _drop(Json entry) {
    _outbox.remove(entry);
    return _saveOutbox();
  }

  // ── The training plan ────────────────────────────────────────────────────

  int _ticks = 0;
  Timer? _soon;

  /// Shows the sets as ticked at once, then sends them, now or when the connection is back.
  Future<void> tick(PlanDate day, String exerciseId, List<PlannedSet> sets) async {
    final date = isoDate(day.date);
    _ticks++;
    dates[date] = (dates[date] ?? day).withSets(exerciseId, sets);
    final entry = {
      'tick': date, 'exerciseId': exerciseId, 'name': day.exercises.firstWhere((e) => e.exerciseId == exerciseId).name,
      'sets': [for (final s in sets) s.toJson()],
    };
    // Only the last state counts. The first in line may be on its way already.
    final from = _flushing == null ? 0 : 1;
    _outbox = [for (final (i, e) in _outbox.indexed) if (i < from || e['tick'] != date || e['exerciseId'] != exerciseId) e, entry];
    await _sendSoon();
  }

  /// Adds or replaces what was done on a machine: on screen at once, on the server now or when the connection is back.
  Future<void> saveCardio(CardioEntry entry) => _sendCardio(entry.id, entry.name, entry);
  Future<void> deleteCardio(CardioEntry entry) => _sendCardio(entry.id, entry.name, null);

  Future<void> _sendCardio(String id, String name, CardioEntry? entry) {
    _ticks++;
    _place(id, entry);
    _placeOnDates(id, entry);
    final from = _flushing == null ? 0 : 1;
    _outbox = [for (final (i, e) in _outbox.indexed) if (i < from || e['cardio'] != id) e, {'cardio': id, 'name': name, 'entry': entry?.toJson()}];
    return _sendSoon();
  }

  Future<void> _sendSoon() async {
    notifyListeners();
    await _saveOutbox();
    try {
      await _flushOutbox();
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
    }
    // The board and the totals follow once the ticking pauses.
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), () => _owner == null ? null : refresh());
  }

  bool datesKnown(DateTime from, DateTime to) {
    for (var d = from; !d.isAfter(to); d = plusDays(d, 1)) {
      if (!_datesLoaded.contains(isoDate(d))) return false;
    }
    return true;
  }

  Future<void> loadDates(DateTime from, DateTime to) async {
    final ticks = _ticks, turn = _turn;
    final list = await api.get('/api/plan/dates?from=${isoDate(from)}&to=${isoDate(to)}');
    if (turn != _turn || ticks != _ticks && datesKnown(from, to)) return;
    _addDates(list, from, to);
    notifyListeners();
  }

  Future<PlanDraft> draftPlan(Json answers) async => PlanDraft.fromJson(await api.post('/api/plan/draft', answers));

  Future<void> createPlan(Json answers) async => _planChanged(await api.post('/api/plan', answers));

  Future<void> savePlanDay(int weekday, List<PlanExercise> exercises, List<PlanCardio> cardio) async =>
      _planChanged(await api.put('/api/plan/days/${weekdayKey(weekday)}', {'exercises': [for (final e in exercises) e.toJson()], 'cardio': [for (final c in cardio) c.toJson()]}));

  Future<void> deletePlan() async {
    await api.delete('/api/plan');
    await _planChanged(null);
  }

  Future<void> _planChanged(dynamic json) async {
    dates.clear();
    _applyPlan({'plan': json});
    notifyListeners();
    await refresh();
  }

  Future<Exercise> addExercise(String name, Muscle muscle, Equipment equipment) async {
    final added = Exercise.fromJson(await api.post('/api/exercises/own', {'name': name, 'muscle': muscle.name, 'equipment': equipment.name}));
    exercises = [added, ...?exercises?.where((e) => e.id != added.id)]; // the server gives back one it already knows
    notifyListeners();
    return added;
  }

  Future<void> _saveOutbox() async => (await SharedPreferences.getInstance()).setString(_outboxKey, jsonEncode(_outbox));

  // ── Everything else ──────────────────────────────────────────────────────

  /// What the sets of an exercise burned, about.
  int kcalOf(WorkoutExercise e) {
    final met = exercises?.where((x) => x.id == e.exerciseId).firstOrNull?.met;
    return e.sets.fold(0.0, (a, s) => a + setKcal(met, s.reps, plan)).round();
  }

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
