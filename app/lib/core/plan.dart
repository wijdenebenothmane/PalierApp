import 'package:intl/intl.dart';

import 'cardio.dart';
import 'i18n.dart';
import 'models.dart';

double _d(dynamic v) => (v as num).toDouble();
DateTime _date(dynamic v) => DateTime.parse(v as String);
T _enum<T extends Enum>(List<T> values, dynamic name) => values.firstWhere((e) => e.name == name, orElse: () => values.last);

/// The server names weekdays; Dart counts them from Monday = 1.
const _weekdays = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
int weekdayFrom(dynamic name) => _weekdays.indexOf(name as String) + 1;
String weekdayKey(int weekday) => _weekdays[weekday - 1];

/// "Lundi". 1 January 2024 was a Monday.
String weekdayName(int weekday) {
  final s = DateFormat('EEEE', I18n.instance.lang).format(DateTime(2024, 1, weekday));
  return s[0].toUpperCase() + s.substring(1);
}

DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));
DateTime plusDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

enum PlanFocus {
  push, pull, legs, upper, lower, fullBody, chest, back, shoulders, arms, legsAbs, custom;

  String get label => switch (this) {
        push => 'Push',
        pull => 'Pull',
        legs => t('Legs', 'Jambes'),
        upper => t('Upper body', 'Haut du corps'),
        lower => t('Lower body', 'Bas du corps'),
        fullBody => t('Full body', 'Corps entier'),
        chest => t('Chest', 'Pectoraux'),
        back => t('Back', 'Dos'),
        shoulders => t('Shoulders', 'Épaules'),
        arms => t('Biceps and triceps', 'Biceps et triceps'),
        legsAbs => t('Legs and abs', 'Jambes et abdos'),
        custom => t('Workout', 'Séance'),
      };

  List<Muscle> get muscles => switch (this) {
        push => const [Muscle.chest, Muscle.shoulders, Muscle.triceps],
        pull => const [Muscle.back, Muscle.biceps, Muscle.forearms],
        legs || lower => const [Muscle.quads, Muscle.hamstrings, Muscle.glutes, Muscle.calves],
        upper => const [Muscle.chest, Muscle.back, Muscle.shoulders, Muscle.biceps, Muscle.triceps],
        fullBody => const [Muscle.quads, Muscle.chest, Muscle.back, Muscle.hamstrings, Muscle.shoulders, Muscle.abs],
        chest => const [Muscle.chest],
        back => const [Muscle.back],
        shoulders => const [Muscle.shoulders],
        arms => const [Muscle.biceps, Muscle.triceps],
        legsAbs => const [Muscle.quads, Muscle.hamstrings, Muscle.glutes, Muscle.calves, Muscle.abs],
        custom => const [],
      };
}

String musclesLabel(List<Muscle> muscles) {
  final s = [for (final (i, m) in muscles.indexed) i == 0 ? m.label : m.label.toLowerCase()].join(', ');
  return s.isEmpty ? t('No muscle yet', 'Aucun muscle') : s;
}

String focusName(PlanFocus focus, List<Muscle> muscles) => focus == PlanFocus.custom && muscles.isNotEmpty ? musclesLabel(muscles) : focus.label;

enum Routine {
  pushPullLegs, oneMusclePerDay, upperLower, fullBody, pushPullLegsUpperLower, custom;

  String get label => switch (this) {
        pushPullLegs => 'Push Pull Legs',
        oneMusclePerDay => t('One muscle a day', 'Un muscle par jour'),
        upperLower => t('Upper / Lower', 'Upper / Lower'),
        fullBody => 'Full body',
        pushPullLegsUpperLower => 'Push Pull Legs + Upper Lower',
        custom => t('My own split', 'Ma propre répartition'),
      };

  String get hint => switch (this) {
        pushPullLegs => t('Pushing, pulling, legs. 3 or 6 days.', 'Pousser, tirer, jambes. 3 ou 6 jours.'),
        oneMusclePerDay => t('Chest, back, shoulders, biceps and triceps, legs and abs.', 'Pecs, dos, épaules, biceps et triceps, jambes et abdos.'),
        upperLower => t('Top half, bottom half. 2 or 4 days.', 'Haut du corps, bas du corps. 2 ou 4 jours.'),
        fullBody => t('Everything, every time. 2 or 3 days.', 'Tout, à chaque séance. 2 ou 3 jours.'),
        pushPullLegsUpperLower => t('Each muscle twice in 5 days.', 'Chaque muscle deux fois en 5 jours.'),
        custom => t('You choose the muscles of each day.', 'Vous choisissez les muscles de chaque jour.'),
      };

  List<PlanFocus> get split => switch (this) {
        pushPullLegs => const [PlanFocus.push, PlanFocus.pull, PlanFocus.legs],
        oneMusclePerDay => const [PlanFocus.chest, PlanFocus.back, PlanFocus.shoulders, PlanFocus.arms, PlanFocus.legsAbs],
        upperLower => const [PlanFocus.upper, PlanFocus.lower],
        fullBody => const [PlanFocus.fullBody],
        pushPullLegsUpperLower => const [PlanFocus.push, PlanFocus.pull, PlanFocus.legs, PlanFocus.upper, PlanFocus.lower],
        custom => const [PlanFocus.custom],
      };

  List<int> get usualDays => switch (this) {
        pushPullLegs || fullBody || custom => const [1, 3, 5],
        oneMusclePerDay => const [1, 2, 3, 4, 5],
        upperLower => const [1, 2, 4, 5],
        pushPullLegsUpperLower => const [1, 2, 3, 5, 6],
      };
}

enum TrainingLevel {
  beginner, intermediate, advanced;

  String get label => switch (this) {
        beginner => t('Beginner', 'Débutant'),
        intermediate => t('Intermediate', 'Intermédiaire'),
        advanced => t('Advanced', 'Avancé'),
      };
}

/// "8 · 10 · 12 kg", "3 × 60 kg", or "3 × 15 reps" at bodyweight.
String describeWeights(List<double> weights, int reps, {bool withReps = false}) {
  final n = weights.length;
  if (weights.every((w) => w == 0)) return '$n × $reps reps';
  final loads = weights.toSet().length == 1 ? '$n × ${kg(weights.first)} kg' : '${weights.map(kg).join(' · ')} kg';
  return withReps ? '$loads, $reps reps' : loads;
}

/// Calories of one set, rest included: as Effort.cs on the server, with usual values for somebody without a plan.
double setKcal(double? met, int reps, Plan? plan) =>
    (met ?? 3.5) * (plan?.bodyWeightKg ?? 70) * (reps * (3 + (plan?.repPauseSeconds ?? 1)) + (plan?.restSeconds ?? 90)) / 3600;

/// One exercise of a weekday: its sets, and what each step adds.
class PlanExercise {
  const PlanExercise({required this.exerciseId, required this.name, required this.muscle, required this.equipment, required this.weights, required this.reps, required this.step, this.finalWeights = const [], this.finalReps = 0, this.kcal = 0});

  PlanExercise.fromJson(Json j)
      : exerciseId = j['exerciseId'],
        name = j['name'],
        muscle = _enum(Muscle.values, j['muscle']),
        equipment = _enum(Equipment.values, j['equipment']),
        weights = [for (final w in j['weightsKg'] as List) _d(w)],
        reps = j['reps'],
        step = _d(j['stepKg']),
        finalWeights = [for (final w in j['finalWeightsKg'] as List) _d(w)],
        finalReps = j['finalReps'],
        kcal = _d(j['kcal']);

  final String exerciseId, name;
  final Muscle muscle;
  final Equipment equipment;
  final List<double> weights, finalWeights;
  final int reps, finalReps;

  /// Below zero where less is harder, as on the assisted pull-up machine.
  final double step, kcal;

  bool get bodyweight => weights.every((w) => w == 0);
  String get stepLabel => bodyweight ? t('+1 rep per step', '+1 rep par palier') : '${step < 0 ? '−' : '+'}${kg(step.abs())} kg ${t('per step', 'par palier')}';

  PlanExercise edited({List<double>? weights, int? reps, double? step}) => PlanExercise(
      exerciseId: exerciseId, name: name, muscle: muscle, equipment: equipment, kcal: kcal,
      weights: weights ?? this.weights, reps: reps ?? this.reps, step: step ?? this.step);

  /// Every set heavier or lighter by the same amount.
  PlanExercise shifted(double by) => edited(weights: [for (final w in weights) (w + by).clamp(0, 999).toDouble()]);

  Json toJson() => {'exerciseId': exerciseId, 'weightsKg': weights, 'reps': reps, 'stepKg': step};
}

class PlanWeekday {
  PlanWeekday.fromJson(Json j)
      : weekday = weekdayFrom(j['weekday']),
        focus = _enum(PlanFocus.values, j['focus']),
        muscles = [for (final m in j['muscles'] as List) _enum(Muscle.values, m)],
        minutes = j['minutes'],
        kcal = j['kcal'],
        exercises = [for (final e in j['exercises'] as List) PlanExercise.fromJson(e)],
        cardio = [for (final c in j['cardio'] as List? ?? const []) PlanCardio.fromJson(c)];

  final int weekday, minutes, kcal;
  final PlanFocus focus;
  final List<Muscle> muscles;
  final List<PlanExercise> exercises;
  final List<PlanCardio> cardio;

  String get name => focusName(focus, muscles);
}

/// What the server proposes at the end of the questions.
class PlanDraft {
  PlanDraft.fromJson(Json j)
      : days = [for (final d in j['days'] as List) PlanWeekday.fromJson(d)],
        sessions = j['sessions'],
        startsOn = _date(j['startsOn']),
        endsOn = _date(j['endsOn']);

  final List<PlanWeekday> days;
  final int sessions;
  final DateTime startsOn, endsOn;

  int get kcalPerWeek => days.fold(0, (a, d) => a + d.kcal);
}

enum SessionStatus { upcoming, today, done, partial, missed }

/// [planDay] is the day of the fixed week it belongs to: another one than its date when it was moved. [own]: made for this date only.
typedef PlanSession = ({DateTime date, PlanFocus focus, SessionStatus status, int planDay, bool own});

int _planDay(Json j) => j['planDay'] == null ? _date(j['date']).weekday : weekdayFrom(j['planDay']);

class Plan {
  Plan.fromJson(Json j)
      : routine = _enum(Routine.values, j['routine']),
        startsOn = _date(j['startsOn']),
        endsOn = _date(j['endsOn']),
        weeks = j['weeks'],
        stepWeeks = j['stepWeeks'],
        sets = j['sets'],
        reps = j['reps'],
        restSeconds = j['restSeconds'],
        repPauseSeconds = j['repPauseSeconds'],
        ramp = j['ramp'],
        level = _enum(TrainingLevel.values, j['level']),
        bodyWeightKg = _d(j['bodyWeightKg']),
        today = _date(j['today']),
        week = j['week'],
        sessionsDone = j['sessionsDone'],
        kcalBurned = j['kcalBurned'],
        nextStepOn = j['nextStepOn'] == null ? null : _date(j['nextStepOn']),
        days = [for (final d in j['days'] as List) PlanWeekday.fromJson(d)],
        sessions = [for (final s in j['sessions'] as List) (date: _date(s['date']), focus: _enum(PlanFocus.values, s['focus']), status: _enum(SessionStatus.values, s['status']), planDay: _planDay(s), own: s['own'] == true)];

  final Routine routine;
  final DateTime startsOn, endsOn, today;
  final int weeks, stepWeeks, sets, reps, restSeconds, repPauseSeconds, week, sessionsDone, kcalBurned;
  final bool ramp;
  final TrainingLevel level;
  final double bodyWeightKg;
  final DateTime? nextStepOn;
  final List<PlanWeekday> days;
  final List<PlanSession> sessions;

  DateTime get firstMonday => mondayOf(startsOn);
  bool get over => today.isAfter(endsOn);
  PlanSession? get nextSession => sessions.where((s) => s.date.isAfter(today)).firstOrNull;
  PlanWeekday? on(int weekday) => days.where((d) => d.weekday == weekday).firstOrNull;
}

class PlannedSet {
  const PlannedSet(this.weightKg, this.reps, this.done);
  PlannedSet.fromJson(Json j) : weightKg = _d(j['weightKg']), reps = j['reps'], done = j['done'];

  final double weightKg;
  final int reps;
  final bool done;

  PlannedSet edited({double? weightKg, int? reps, bool? done}) => PlannedSet(weightKg ?? this.weightKg, reps ?? this.reps, done ?? this.done);
  Json toJson() => {'weightKg': weightKg, 'reps': reps, 'done': done};
}

class PlannedExercise {
  PlannedExercise._(this.exerciseId, this.name, this.muscle, this.equipment, this.planned, this.sets, this.raised, this.step, this.kcalPerSet, this.secondsPerSet, this.note, this.skipped);

  PlannedExercise.fromJson(Json j)
      : exerciseId = j['exerciseId'],
        name = j['name'],
        muscle = _enum(Muscle.values, j['muscle']),
        equipment = _enum(Equipment.values, j['equipment']),
        planned = j['planned'],
        sets = [for (final s in j['sets'] as List) PlannedSet.fromJson(s)],
        raised = j['raised'],
        step = _d(j['stepKg']),
        kcalPerSet = _d(j['kcalPerSet']),
        secondsPerSet = j['secondsPerSet'],
        note = j['note'],
        skipped = j['skipped'] ?? false;

  final String exerciseId, name;
  final Muscle muscle;
  final Equipment equipment;

  /// False for something done that day which the plan did not ask for.
  final bool planned;
  final List<PlannedSet> sets;

  /// Heavier than in the period before.
  final bool raised;
  final double step, kcalPerSet;
  final int secondsPerSet;
  final String? note;

  /// The day was closed without the sets that are not done.
  final bool skipped;

  int get setsDone => sets.where((s) => s.done).length;
  bool get done => setsDone == sets.length;

  /// Sets the day still counts on: without those that were left out.
  int get asked => skipped ? setsDone : sets.length;

  /// Null unless something of it was left out.
  String? get leftOut => !skipped || done ? null : setsDone > 0 ? t('Stopped early', 'Arrêté avant la fin') : t('Skipped', 'Non fait');

  PlannedExercise withSets(List<PlannedSet> sets) => PlannedExercise._(exerciseId, name, muscle, equipment, planned, sets, raised, step, kcalPerSet, secondsPerSet, note, skipped);
}

/// One date: what the plan asks for, and what was done.
class PlanDate {
  PlanDate._(this.date, this.planDay, this.focus, this.muscles, this.week, this._status, this.exercises, this.cardio);

  PlanDate.fromJson(Json j)
      : date = _date(j['date']),
        planDay = _planDay(j),
        focus = j['focus'] == null ? null : _enum(PlanFocus.values, j['focus']),
        muscles = [for (final m in j['muscles'] as List) _enum(Muscle.values, m)],
        week = j['week'],
        _status = _enum(SessionStatus.values, j['status']),
        exercises = [for (final e in j['exercises'] as List) PlannedExercise.fromJson(e)],
        cardio = [for (final c in j['cardio'] as List? ?? const []) PlannedCardio.fromJson(c)];

  final DateTime date;

  /// The day of the fixed week this session belongs to.
  final int planDay;

  /// Null on a rest day somebody trained on anyway.
  final PlanFocus? focus;
  final List<Muscle> muscles;
  final int week;
  final SessionStatus _status;
  final List<PlannedExercise> exercises;
  final List<PlannedCardio> cardio;

  /// Everything of the day in its order.
  List<({PlannedExercise? exercise, PlannedCardio? cardio})> get items => interleave(exercises, cardio, (c) => c.at);

  String get name => focus == null ? t('Off-plan workout', 'Séance hors planning') : focusName(focus!, muscles);
  Iterable<PlannedExercise> get _planned => exercises.where((e) => e.planned);
  int get sets => _planned.fold(0, (a, e) => a + e.asked);
  int get setsDone => _planned.fold(0, (a, e) => a + e.setsDone);

  /// What there is to tick: each set, and each cardio as one.
  int get tasks => sets + cardio.where((c) => c.planned && !c.leftOut).length;
  int get tasksDone => setsDone + cardio.where((c) => c.planned && c.done).length;

  /// What the day comes to once finished: the plan, and whatever was done on top of it.
  int get kcal => exercises.fold(0.0, (a, e) => a + e.kcalPerSet * e.asked).round() + cardio.fold(0, (a, c) => a + (c.leftOut ? 0 : c.kcal));
  int get kcalBurned => exercises.fold(0.0, (a, e) => a + e.kcalPerSet * e.setsDone).round() + cardio.fold(0, (a, c) => a + (c.done ? c.kcal : 0));
  int get minutes => (_planned.fold(0, (a, e) => a + e.secondsPerSet * e.asked) / 60 + cardio.fold(0.0, (a, c) => a + (c.planned && !c.leftOut ? c.effort.minutes : 0))).round();
  bool get canTick => _status != SessionStatus.upcoming;

  /// Follows the ticks before the server has seen them.
  SessionStatus get status => tasks == 0 || _status == SessionStatus.upcoming
      ? _status
      : tasksDone == tasks
          ? SessionStatus.done
          : _status == SessionStatus.today || _status == SessionStatus.done && isoDate(date) == isoDate(today())
              ? SessionStatus.today
              : tasksDone > 0 ? SessionStatus.partial : SessionStatus.missed;

  PlanDate withSets(String exerciseId, List<PlannedSet> sets) =>
      _with([for (final e in exercises) e.exerciseId == exerciseId ? e.withSets(sets) : e], cardio);

  PlanDate _with(List<PlannedExercise> exercises, List<PlannedCardio> cardio) => PlanDate._(date, planDay, focus, muscles, week, _status, exercises, cardio);

  /// With this entry done: in the place it ticks off, or else that of its machine, or else at the end.
  PlanDate withCardio(CardioEntry e, double weight) {
    final all = withoutCardio(e.id, weight).cardio, free = all.where((c) => c.planned && !c.done);
    final place = free.where((c) => c.planCardioId == e.planCardioId).firstOrNull ?? free.where((c) => c.machine == e.machine).firstOrNull;
    PlannedCardio done(String? planned, CardioEffort? asked, int at) =>
        PlannedCardio(planCardioId: planned, skipped: planned != null && place!.skipped, entryId: e.id, machine: e.machine, asked: asked, effort: e.effort, at: at, kcal: cardioKcal(e.machine, e.effort, weight), note: e.note);
    return _with(exercises, [
      for (final c in all) c == place ? done(c.planCardioId, c.asked, c.at) : c,
      if (place == null) done(null, null, exercises.length + all.length),
    ]);
  }

  PlanDate withoutCardio(String entryId, double weight) => _with(exercises, [
        for (final c in cardio)
          if (c.entryId != entryId) c
          else if (c.asked case final asked?) PlannedCardio(planCardioId: c.planCardioId, skipped: c.skipped, machine: c.machine, asked: asked, effort: asked, at: c.at, kcal: cardioKcal(c.machine, asked, weight)),
      ]);
}

/// What somebody answers in the onboarding, starting from what most people would say.
class PlanAnswers {
  PlanAnswers();

  /// The answers behind the plan in use, to change some of them.
  PlanAnswers.from(Plan p)
      : routine = p.routine,
        weekdays = {for (final d in p.days) d.weekday},
        ownDays = {for (final d in p.days) d.weekday: (focus: d.focus, muscles: d.muscles)},
        sets = p.sets, reps = p.reps, restSeconds = p.restSeconds, repPauseSeconds = p.repPauseSeconds, ramp = p.ramp,
        level = p.level, bodyWeightKg = p.bodyWeightKg, stepWeeks = p.stepWeeks, weeks = p.weeks,
        exerciseIds = {for (final d in p.days) for (final e in d.exercises) e.exerciseId};

  Routine? routine;
  Set<int> weekdays = {};

  /// Days whose muscles were changed by hand.
  Map<int, ({PlanFocus focus, List<Muscle> muscles})> ownDays = {};
  int sets = 3, reps = 10, restSeconds = 90, repPauseSeconds = 1;
  bool ramp = true;
  TrainingLevel level = TrainingLevel.beginner;
  double bodyWeightKg = 75;
  int stepWeeks = 4, weeks = 52;
  bool startNextMonday = false;
  Set<String> exerciseIds = {};

  void choose(Routine r) {
    if (r == routine) return;
    routine = r;
    weekdays = {...r.usualDays};
    ownDays = {};
  }

  /// The chosen weekdays in order; the split goes round over them.
  List<({int weekday, PlanFocus focus, List<Muscle> muscles})> get days {
    final split = (routine ?? Routine.custom).split;
    return [
      for (final (i, d) in (weekdays.toList()..sort()).indexed)
        if (ownDays[d] case final own?) (weekday: d, focus: own.focus, muscles: own.muscles)
        else (weekday: d, focus: split[i % split.length], muscles: split[i % split.length].muscles),
    ];
  }

  /// In the order of the week.
  List<Muscle> get muscles => {for (final d in days) ...d.muscles}.toList();

  Json toJson({required List<Exercise> all, Map<int, List<PlanExercise>> exercises = const {}}) {
    int rank(Exercise e) => favourites.contains(e.slug) ? favourites.indexOf(e.slug!) : e.custom ? -1 : favourites.length;
    final chosen = [for (final e in all) if (exerciseIds.contains(e.id)) e]..sort((a, b) => rank(a).compareTo(rank(b)));
    final now = today();
    return {
      'routine': (routine ?? Routine.custom).name,
      'days': [
        for (final d in days)
          {
            'weekday': weekdayKey(d.weekday), 'focus': d.focus.name, 'muscles': [for (final m in d.muscles) m.name],
            if (exercises[d.weekday] case final list?) 'exercises': [for (final e in list) e.toJson()],
          },
      ],
      'sets': sets, 'reps': reps, 'restSeconds': restSeconds, 'repPauseSeconds': repPauseSeconds, 'ramp': ramp,
      'level': level.name, 'bodyWeightKg': bodyWeightKg, 'stepWeeks': stepWeeks, 'weeks': weeks,
      'startsOn': ?(startNextMonday ? isoDate(plusDays(mondayOf(now), 7)) : null),
      'exerciseIds': [for (final e in chosen) e.id],
    };
  }

  /// Found in nearly every gym: ticked from the start, and first to be put in the plan.
  static const favourites = [
    'bench-press', 'incline-dumbbell-press', 'pec-deck', 'cable-fly', 'chest-press',
    'lat-pulldown', 'seated-cable-row', 'barbell-row', 'lat-pullover', 'dumbbell-row',
    'dumbbell-shoulder-press', 'lateral-raise', 'face-pull', 'rear-delt-fly',
    'barbell-curl', 'hammer-curl', 'dumbbell-curl',
    'triceps-pushdown', 'overhead-triceps-extension', 'skull-crusher',
    'wrist-curl',
    'squat', 'leg-press', 'leg-extension', 'romanian-deadlift', 'lying-leg-curl', 'hip-thrust', 'standing-calf-raise', 'seated-calf-raise',
    'cable-crunch', 'hanging-leg-raise', 'crunch',
  ];
}
