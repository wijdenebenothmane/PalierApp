import 'package:palier/core/models.dart';

Json progressionJson({
  String id = 'lat', String name = 'Lat pulldown', String equipment = 'cable', String status = 'building', bool attention = false,
  String dueOn = '2026-03-14', String? snoozedUntil, bool muted = false, num current = 60, num next = 60,
}) =>
    {
      'exerciseId': id, 'name': name, 'muscle': 'back', 'equipment': equipment, 'status': status, 'action': attention ? 'addWeight' : 'addReps',
      'headline': attention ? 'Go to 62.5 kg' : 'Stay at 60 kg, aim for 11 reps', 'reason': 'Because.', 'currentWeightKg': current, 'currentReps': [10, 10, 10],
      'nextWeightKg': next, 'stepKg': 2.5, 'targetRepsMin': 8, 'targetRepsMax': 12, 'expectedReps': 8, 'sets': 3, 'daysAtWeight': 9, 'reviewDays': 14,
      'dueOn': dueOn, 'lastDate': '2026-03-09', 'note': null, 'muted': muted, 'snoozedUntil': snoozedUntil,
      'headlineWhenDue': '62.5 kg', 'weightWhenDueKg': 62.5, 'needsAttention': attention,
    };

Progression progression({String id = 'lat', String name = 'Lat pulldown', String status = 'building', bool attention = false, String dueOn = '2026-03-14', String? snoozedUntil, bool muted = false}) =>
    Progression.fromJson(progressionJson(id: id, name: name, status: status, attention: attention, dueOn: dueOn, snoozedUntil: snoozedUntil, muted: muted));

Json boardJson(List<Json> exercises) => {'today': '2026-03-10', 'exercises': exercises, 'lastWorkout': null, 'sessionsThisWeek': 1};

Board board(List<Progression> list) => _Board(list);

class _Board extends Board {
  _Board(this._list) : super.fromJson(boardJson([]));

  final List<Progression> _list;

  @override
  List<Progression> get exercises => _list;
}

final Json statsJson = {
  'today': '2026-03-10', 'weeks': [], 'muscles': [], 'days': [], 'climbs': [], 'climbsLast30Days': 0, 'records': [],
  'streakWeeks': 0, 'weeklySessionsGoal': 3, 'totalWorkouts': 1, 'totalSets': 3, 'totalVolumeKg': 1800,
};

final Json userJson = {
  'id': 'u', 'email': 'sam@example.com', 'displayName': 'Sam', 'language': 'en', 'reviewDays': 14, 'weeklySessionsGoal': 3,
  'notificationsEnabled': true, 'notifyHour': 9, 'timeZone': 'Europe/Paris', 'createdAt': '2026-01-01T00:00:00Z',
};
