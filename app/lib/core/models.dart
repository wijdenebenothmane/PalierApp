import 'i18n.dart';

typedef Json = Map<String, dynamic>;

double _d(dynamic v) => (v as num).toDouble();
DateTime _date(dynamic v) => DateTime.parse(v as String);
DateTime? _dateOrNull(dynamic v) => v == null ? null : DateTime.parse(v as String);
List<T> _list<T>(dynamic v, T Function(Json) f) => [for (final e in (v as List? ?? const [])) f(e as Json)];
T _enum<T extends Enum>(List<T> values, dynamic name) => values.firstWhere((e) => e.name == name, orElse: () => values.last);

enum Muscle {
  chest, back, shoulders, biceps, triceps, forearms, quads, hamstrings, glutes, calves, abs, cardio;

  String get label => switch (this) {
        chest => t('Chest', 'Pectoraux'),
        back => t('Back', 'Dos'),
        shoulders => t('Shoulders', 'Épaules'),
        biceps => 'Biceps',
        triceps => 'Triceps',
        forearms => t('Forearms', 'Avant-bras'),
        quads => t('Quads', 'Quadriceps'),
        hamstrings => t('Hamstrings', 'Ischios'),
        glutes => t('Glutes', 'Fessiers'),
        calves => t('Calves', 'Mollets'),
        abs => t('Abs', 'Abdos'),
        cardio => 'Cardio',
      };
}

enum Equipment {
  cable, barbell, dumbbell, kettlebell, bodyweight, machine;

  String get label => switch (this) {
        cable => t('Cable', 'Poulie'),
        machine => 'Machine',
        barbell => t('Barbell', 'Barre'),
        dumbbell => t('Dumbbells', 'Haltères'),
        kettlebell => 'Kettlebell',
        bodyweight => t('Bodyweight', 'Poids du corps'),
      };
}

enum Status { ready, due, stalled, comeback, building }

enum Advice { addWeight, deload, resume, addReps }

class User {
  User.fromJson(Json j)
      : email = j['email'],
        displayName = j['displayName'],
        language = j['language'],
        reviewDays = j['reviewDays'],
        weeklySessionsGoal = j['weeklySessionsGoal'],
        notificationsEnabled = j['notificationsEnabled'],
        notifyHour = j['notifyHour'],
        timeZone = j['timeZone'],
        figure = j['figure'],
        isAdmin = j['isAdmin'] ?? false;

  final String email, displayName, language, timeZone;

  /// Changes with the 3D figure they brought. Null without one.
  final String? figure;
  final int reviewDays, weeklySessionsGoal, notifyHour;
  final bool notificationsEnabled;

  /// May add exercises for everybody.
  final bool isAdmin;
}

class ApiKey {
  ApiKey.fromJson(Json j)
      : id = j['id'],
        name = j['name'],
        prefix = j['prefix'],
        createdAt = _date(j['createdAt']),
        lastUsedAt = _dateOrNull(j['lastUsedAt']);

  final String id, name, prefix;
  final DateTime createdAt;
  final DateTime? lastUsedAt;
}

class SetEntry {
  const SetEntry({required this.weightKg, required this.reps, this.rpe, this.isWarmup = false, this.isAssumed = false});

  SetEntry.fromJson(Json j)
      : weightKg = _d(j['weightKg']),
        reps = j['reps'],
        rpe = j['rpe'] == null ? null : _d(j['rpe']),
        isWarmup = j['isWarmup'] ?? false,
        isAssumed = j['isAssumed'] ?? false;

  final double weightKg;
  final int reps;
  final double? rpe;
  final bool isWarmup, isAssumed;

  /// Touching a set confirms it.
  SetEntry edited({double? weightKg, int? reps, bool? isWarmup}) =>
      SetEntry(weightKg: weightKg ?? this.weightKg, reps: reps ?? this.reps, rpe: rpe, isWarmup: isWarmup ?? this.isWarmup);

  Json toJson() => {
        'weightKg': weightKg,
        'reps': reps,
        if (rpe != null) 'rpe': rpe,
        'isWarmup': isWarmup,
        'isAssumed': isAssumed,
      };
}

/// "3 × 10 at 60 kg", or "60 × 10, 10, 8" when sets differ.
String describeSets(List<SetEntry> sets) {
  final work = sets.where((s) => !s.isWarmup).toList();
  if (work.isEmpty) return t('Warm-up only', 'Échauffement seul');
  final groups = <double, List<int>>{};
  for (final s in work) {
    (groups[s.weightKg] ??= []).add(s.reps);
  }
  return groups.entries.map((g) {
    final same = g.value.toSet().length == 1;
    final reps = same ? '${g.value.length} × ${g.value.first}' : g.value.join(', ');
    return g.key == 0 ? '$reps reps' : t('$reps at ${kg(g.key)} kg', '$reps à ${kg(g.key)} kg');
  }).join('  ·  ');
}

class WorkoutExercise {
  WorkoutExercise({required this.exerciseId, required this.name, required this.muscle, required this.equipment, this.note, required this.sets});

  WorkoutExercise.fromJson(Json j)
      : exerciseId = j['exerciseId'],
        name = j['name'],
        muscle = _enum(Muscle.values, j['muscle']),
        equipment = _enum(Equipment.values, j['equipment']),
        note = j['note'],
        sets = _list(j['sets'], SetEntry.fromJson);

  final String exerciseId, name;
  final Muscle muscle;
  final Equipment equipment;
  final String? note;
  final List<SetEntry> sets;

  bool get hasAssumed => sets.any((s) => s.isAssumed);
}

class Workout {
  Workout.fromJson(Json j)
      : date = _date(j['date']),
        title = j['title'],
        notes = j['notes'],
        fromClaude = j['source'] == 'claude',
        exercises = _list(j['exercises'], WorkoutExercise.fromJson),
        setCount = j['setCount'],
        volumeKg = _d(j['volumeKg']);

  final DateTime date;
  final String? title, notes;
  final bool fromClaude;
  final List<WorkoutExercise> exercises;
  final int setCount;
  final double volumeKg;

  /// The given title, or the muscles trained the most.
  String get name {
    if (title case final s? when s.isNotEmpty) return s;
    final count = <Muscle, int>{};
    for (final e in exercises) {
      count[e.muscle] = (count[e.muscle] ?? 0) + e.sets.length;
    }
    final top = (count.keys.toList()..sort((a, b) => count[b]!.compareTo(count[a]!))).take(2).map((m) => m.label).toList();
    if (top.isEmpty) return t('Workout', 'Séance');
    return top.length == 1 ? top.first : t('${top[0]} and ${top[1].toLowerCase()}', '${top[0]} et ${top[1].toLowerCase()}');
  }
}

class Exercise {
  Exercise.fromJson(Json j)
      : id = j['id'],
        name = j['name'],
        slug = j['slug'],
        muscle = _enum(Muscle.values, j['muscle']),
        equipment = _enum(Equipment.values, j['equipment']),
        repMin = j['repMin'],
        repMax = j['repMax'],
        stepKg = _d(j['stepKg']),
        reviewDays = j['reviewDays'],
        aliases = List<String>.from(j['aliases'] ?? const []),
        note = j['note'],
        muted = j['muted'],
        custom = j['custom'],
        shared = j['shared'] ?? false,
        picture = j['picture'],
        timesDone = j['timesDone'],
        met = j['met'] == null ? null : _d(j['met']),
        lastDate = _dateOrNull(j['lastDate']);

  final String id, name;

  /// How much it costs, see [setKcal].
  final double? met;

  /// Known name in the catalogue; it finds the picture and the guide.
  final String? slug;
  final Muscle muscle;
  final Equipment equipment;
  final int repMin, repMax, reviewDays, timesDone;
  final double stepKg;
  final List<String> aliases;
  final String? note;
  final bool muted;

  /// Custom: only this person has it. Shared: an admin added it for everybody.
  final bool custom, shared;

  /// Changes with the photo an admin gave it. Null without one.
  final String? picture;
  final DateTime? lastDate;
}

class Progression {
  Progression.fromJson(Json j)
      : exerciseId = j['exerciseId'],
        name = j['name'],
        muscle = _enum(Muscle.values, j['muscle']),
        equipment = _enum(Equipment.values, j['equipment']),
        status = _enum(Status.values, j['status']),
        action = _enum(Advice.values, j['action']),
        headline = j['headline'],
        reason = j['reason'],
        currentWeightKg = _d(j['currentWeightKg']),
        currentReps = List<int>.from(j['currentReps']),
        nextWeightKg = _d(j['nextWeightKg']),
        stepKg = _d(j['stepKg']),
        targetRepsMin = j['targetRepsMin'],
        targetRepsMax = j['targetRepsMax'],
        expectedReps = j['expectedReps'],
        sets = j['sets'],
        daysAtWeight = j['daysAtWeight'],
        reviewDays = j['reviewDays'],
        dueOn = _date(j['dueOn']),
        lastDate = _date(j['lastDate']),
        note = j['note'],
        muted = j['muted'],
        snoozedUntil = _dateOrNull(j['snoozedUntil']),
        headlineWhenDue = j['headlineWhenDue'],
        weightWhenDueKg = _d(j['weightWhenDueKg']),
        needsAttention = j['needsAttention'],
        planned = j['planned'] ?? false;

  final String exerciseId, name, headline, reason, headlineWhenDue;
  final Muscle muscle;
  final Equipment equipment;
  final Status status;
  final Advice action;
  final double currentWeightKg, nextWeightKg, stepKg, weightWhenDueKg;
  final List<int> currentReps;
  final int targetRepsMin, targetRepsMax, expectedReps, sets, daysAtWeight, reviewDays;
  final DateTime dueOn, lastDate;
  final String? note;
  final bool muted, needsAttention;

  /// The training plan decides about it.
  final bool planned;
  final DateTime? snoozedUntil;

  /// Due, and upwards: a due exercise can also be one to rebuild with less weight.
  bool get readyForMore => needsAttention && action == Advice.addWeight;

  String get currentLabel => currentWeightKg == 0 ? '${currentReps.join(', ')} reps' : '${kg(currentWeightKg)} kg × ${currentReps.join(', ')}';
  String get targetReps => targetRepsMin == targetRepsMax ? '$targetRepsMin' : t('$targetRepsMin to $targetRepsMax', '$targetRepsMin à $targetRepsMax');
}

class Board {
  Board.fromJson(Json j)
      : today = _date(j['today']),
        exercises = _list(j['exercises'], Progression.fromJson),
        lastWorkout = j['lastWorkout'] == null ? null : Workout.fromJson(j['lastWorkout']),
        sessionsThisWeek = j['sessionsThisWeek'];

  final DateTime today;
  final List<Progression> exercises;
  final Workout? lastWorkout;
  final int sessionsThisWeek;

  List<Progression> get due => [for (final p in exercises) if (p.needsAttention) p];
  List<Progression> get building => [for (final p in exercises) if (!p.needsAttention && p.status != Status.comeback) p];
  List<Progression> get resting => [for (final p in exercises) if (!p.needsAttention && p.status == Status.comeback) p];
}

class PersonalRecord {
  PersonalRecord.fromJson(Json j)
      : exerciseId = j['exerciseId'],
        exerciseName = j['exerciseName'],
        date = _date(j['date']),
        text = j['text'];

  final String exerciseId, exerciseName, text;
  final DateTime date;
}

class LoggedExercise {
  LoggedExercise.fromJson(Json j)
      : said = j['said'],
        exercise = Exercise.fromJson(j['exercise']),
        isNew = j['isNew'],
        similar = [for (final s in j['similar'] as List) (id: s['id'] as String, name: s['name'] as String)],
        sets = _list(j['sets'], SetEntry.fromJson),
        previous = j['previous'] == null ? null : _list(j['previous']['sets'], SetEntry.fromJson),
        previousDate = j['previous'] == null ? null : _date(j['previous']['date']),
        assumptions = List<String>.from(j['assumptions']),
        warnings = List<String>.from(j['warnings']),
        records = _list(j['records'], PersonalRecord.fromJson),
        suggestedReps = j['suggestedReps'],
        next = j['next'] == null ? null : Progression.fromJson(j['next']);

  final String said;
  final Exercise exercise;
  final bool isNew;
  final List<({String id, String name})> similar;
  final List<SetEntry> sets;
  final List<SetEntry>? previous;
  final DateTime? previousDate;
  final List<String> assumptions, warnings;
  final List<PersonalRecord> records;
  /// What was probably meant, when the reps look like a slip.
  final int? suggestedReps;
  final Progression? next;
}

class SessionPoint {
  SessionPoint.fromJson(Json j)
      : date = _date(j['date']),
        topWeightKg = _d(j['topWeightKg']),
        sets = _list(j['sets'], SetEntry.fromJson),
        e1RmKg = _d(j['e1RmKg']);

  final DateTime date;
  final double topWeightKg, e1RmKg;
  final List<SetEntry> sets;
}

class WeightStep {
  WeightStep.fromJson(Json j)
      : from = _date(j['from']),
        to = _date(j['to']),
        weightKg = _d(j['weightKg']),
        sessions = j['sessions'];

  final DateTime from, to;
  final double weightKg;
  final int sessions;
}

class ExerciseDetail {
  ExerciseDetail.fromJson(Json j)
      : exercise = Exercise.fromJson(j['exercise']),
        progression = j['progression'] == null ? null : Progression.fromJson(j['progression']),
        sessions = _list(j['sessions'], SessionPoint.fromJson),
        steps = _list(j['steps'], WeightStep.fromJson),
        records = _list(j['records'], PersonalRecord.fromJson),
        howTo = List<String>.from(j['howTo'] ?? const []),
        animationUrl = j['animationUrl'],
        pictureCredit = j['pictureCredit'],
        picturePage = j['picturePage'];

  final Exercise exercise;
  final Progression? progression;
  final List<SessionPoint> sessions;
  final List<WeightStep> steps;
  final List<PersonalRecord> records;

  /// Instructions of an added exercise. The catalogue's have the 3D guide.
  final List<String> howTo;
  final String? animationUrl;

  /// Who made the photo, and the page it is from. Null when an admin took it.
  final String? pictureCredit, picturePage;
}

typedef Week = ({DateTime start, int sessions, int sets, double volumeKg});
typedef MuscleLoad = ({Muscle muscle, double setsThisWeek, double weeklyAverage});
typedef Climb = ({DateTime date, String exerciseId, String name, double fromKg, double toKg});

class Stats {
  Stats.fromJson(Json j)
      : today = _date(j['today']),
        weeks = _list(j['weeks'], (w) => (start: _date(w['start']), sessions: w['sessions'] as int, sets: w['sets'] as int, volumeKg: _d(w['volumeKg']))),
        muscles = _list(j['muscles'], (m) => (muscle: _enum(Muscle.values, m['muscle']), setsThisWeek: _d(m['setsThisWeek']), weeklyAverage: _d(m['weeklyAverage']))),
        days = {for (final d in j['days'] as List) _date(d['date']): d['sets'] as int},
        streakWeeks = j['streakWeeks'],
        weeklySessionsGoal = j['weeklySessionsGoal'],
        totalWorkouts = j['totalWorkouts'],
        totalVolumeKg = _d(j['totalVolumeKg']),
        climbs = _list(j['climbs'], (c) => (date: _date(c['date']), exerciseId: c['exerciseId'] as String, name: c['name'] as String, fromKg: _d(c['fromKg']), toKg: _d(c['toKg']))),
        climbsLast30Days = j['climbsLast30Days'],
        records = _list(j['records'], PersonalRecord.fromJson);

  final DateTime today;
  final List<Week> weeks;
  final List<MuscleLoad> muscles;
  final Map<DateTime, int> days;
  final int streakWeeks, weeklySessionsGoal, totalWorkouts, climbsLast30Days;
  final double totalVolumeKg;
  final List<Climb> climbs;
  final List<PersonalRecord> records;
}
