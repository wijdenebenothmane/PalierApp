import 'dart:math' as math;

import 'i18n.dart';
import 'models.dart' show Json;

/// What can be set or read on a machine. The names are those of the server.
enum CardioField { speedKmh, inclinePercent, level, cadence, watts, distanceKm, floors, heartRate, kcal }

/// How long and how hard. Only the minutes are always there.
class CardioEffort {
  const CardioEffort(this.minutes, [this.settings = const {}]);

  CardioEffort.fromJson(Json j)
      : minutes = (j['minutes'] as num).toDouble(),
        settings = {for (final f in CardioField.values) if (j[f.name] case final num v) f: v.toDouble()};

  final double minutes;
  final Map<CardioField, double> settings;

  double? operator [](CardioField field) => settings[field];

  /// With one setting changed, or taken away.
  CardioEffort put(CardioField field, double? value) => CardioEffort(minutes, {
        for (final e in settings.entries) if (e.key != field) e.key: e.value,
        field: ?(value == null ? null : (value * 100).round() / 100),
      });
  CardioEffort lasting(double minutes) => CardioEffort(minutes, settings);

  Json toJson() => {'minutes': minutes, for (final e in settings.entries) e.key.name: e.value};
}

/// The settings of a machine: [main] always asked for, [more] when wanted. [start]: where to begin the first time.
class CardioMachine {
  const CardioMachine(this.slug, this.en, this.fr, this.main, this.more, this.start);

  final String slug, en, fr;
  final List<CardioField> main, more;
  final CardioEffort start;

  String get name => t(en, fr);
}

const _tread = ([CardioField.speedKmh, CardioField.inclinePercent], [CardioField.distanceKm, CardioField.heartRate, CardioField.kcal]);
const _bike = ([CardioField.level, CardioField.cadence], [CardioField.watts, CardioField.distanceKm, CardioField.heartRate, CardioField.kcal]);
const _erg = ([CardioField.level, CardioField.cadence, CardioField.distanceKm], [CardioField.watts, CardioField.heartRate, CardioField.kcal]);

/// The server has the same machines in CardioCatalog.cs, and the web app in core/cardio.ts.
final cardioMachines = <CardioMachine>[
  CardioMachine('treadmill', 'Treadmill', 'Tapis de course', _tread.$1, _tread.$2, const CardioEffort(20, {CardioField.speedKmh: 8, CardioField.inclinePercent: 1})),
  CardioMachine('incline-walk', 'Incline walk', 'Marche inclinée', _tread.$1, _tread.$2, const CardioEffort(30, {CardioField.speedKmh: 5, CardioField.inclinePercent: 10})),
  CardioMachine('upright-bike', 'Upright bike', 'Vélo droit', _bike.$1, _bike.$2, const CardioEffort(20, {CardioField.level: 5, CardioField.cadence: 70})),
  CardioMachine('spin-bike', 'Spin bike', 'Vélo de spinning', _bike.$1, _bike.$2, const CardioEffort(30, {CardioField.level: 8, CardioField.cadence: 80})),
  CardioMachine('recumbent-bike', 'Recumbent bike', 'Vélo semi-allongé', _bike.$1, _bike.$2, const CardioEffort(20, {CardioField.level: 5, CardioField.cadence: 65})),
  CardioMachine('air-bike', 'Air bike', 'Vélo à air', const [CardioField.cadence], _bike.$2, const CardioEffort(10, {CardioField.cadence: 55})),
  CardioMachine('elliptical', 'Elliptical', 'Vélo elliptique', _bike.$1, const [CardioField.inclinePercent, CardioField.distanceKm, CardioField.heartRate, CardioField.kcal],
      const CardioEffort(20, {CardioField.level: 5, CardioField.cadence: 60})),
  CardioMachine('stair-climber', 'Stair climber', "Simulateur d'escalier", const [CardioField.level], const [CardioField.cadence, CardioField.floors, CardioField.heartRate, CardioField.kcal],
      const CardioEffort(15, {CardioField.level: 5})),
  CardioMachine('rowing-machine', 'Rowing machine', 'Rameur', _erg.$1, _erg.$2, const CardioEffort(15, {CardioField.level: 5, CardioField.cadence: 24, CardioField.distanceKm: 3})),
  CardioMachine('ski-machine', 'Ski machine', 'Machine de ski', _erg.$1, _erg.$2, const CardioEffort(10, {CardioField.level: 5, CardioField.cadence: 35, CardioField.distanceKm: 2})),
];

/// One the app does not know yet still has a name and its minutes.
CardioMachine machineOf(String slug) => cardioMachines.where((m) => m.slug == slug).firstOrNull ?? CardioMachine(slug, slug, slug, const [], CardioField.values, const CardioEffort(20));

/// What a setting is called on that machine, and how it moves. [start]: when it is added.
({String label, String? unit, double step, double max, double start}) fieldOf(CardioField field, String slug) {
  final strokes = slug == 'rowing-machine' || slug == 'ski-machine', stairs = slug == 'stair-climber';
  return switch (field) {
    CardioField.speedKmh => (label: t('Speed', 'Vitesse'), unit: 'km/h', step: 0.5, max: 60, start: 6),
    CardioField.inclinePercent => (label: t('Incline', 'Inclinaison'), unit: '%', step: 0.5, max: 40, start: 5),
    CardioField.level => (label: strokes ? t('Damper', 'Volet') : stairs ? t('Level', 'Niveau') : t('Resistance', 'Résistance'), unit: null, step: 1, max: strokes ? 10 : 50, start: 5),
    CardioField.cadence when strokes => (label: t('Strokes', 'Cadence'), unit: t('/min', 'coups/min'), step: 1, max: 100, start: 24),
    CardioField.cadence when stairs => (label: t('Steps', 'Marches'), unit: '/min', step: 5, max: 200, start: 60),
    CardioField.cadence => (label: t('Cadence', 'Cadence'), unit: t('rpm', 'tr/min'), step: 5, max: 200, start: 60),
    CardioField.watts => (label: t('Power', 'Puissance'), unit: 'W', step: 10, max: 2000, start: 100),
    CardioField.distanceKm => (label: 'Distance', unit: 'km', step: 0.1, max: 300, start: 3),
    CardioField.floors => (label: t('Floors', 'Étages'), unit: null, step: 1, max: 1000, start: 30),
    CardioField.heartRate => (label: t('Heart rate', 'Fréquence cardiaque'), unit: 'bpm', step: 5, max: 250, start: 130),
    CardioField.kcal => (label: t('Calories on the machine', 'Calories de la machine'), unit: 'kcal', step: 10, max: 9999, start: 100),
  };
}

/// "15 min", "1 h 05".
String durationLabel(double minutes) => minutes < 60 ? '${kg(minutes)} min' : '${minutes ~/ 60} h ${(minutes % 60).round().toString().padLeft(2, '0')}';

/// "15 min · 5 km/h · 4.5 %".
String describeEffort(String slug, CardioEffort e) {
  final m = machineOf(slug), parts = [durationLabel(e.minutes)];
  for (final f in [...m.main, ...m.more]) {
    final value = e[f];
    if (value == null || f == CardioField.kcal || f == CardioField.inclinePercent && value == 0) continue;
    final (:label, :unit, step: _, max: _, start: _) = fieldOf(f, slug);
    parts.add(unit == null ? '${label.toLowerCase()} ${kg(value)}' : '${kg(value)} $unit');
  }
  return parts.join(' · ');
}

/// Given, or worked out from the speed.
double? distanceOf(CardioEffort e) => e[CardioField.distanceKm] ?? switch (e[CardioField.speedKmh]) { final speed? => speed * e.minutes / 60, _ => null };

/// The same as the server in CardioEnergy.cs, which explains it: to show the calories while one types, and without a connection.
double _met(String slug, CardioEffort e, double weight) {
  final level = e[CardioField.level] ?? 5, cadence = e[CardioField.cadence], distance = e[CardioField.distanceKm];
  final incline = e[CardioField.inclinePercent] ?? 0;
  var watts = e[CardioField.watts];
  double pace(double usual) => ((cadence ?? usual) / usual).clamp(0.5, 1.6);
  switch (slug) {
    case 'treadmill' || 'incline-walk':
      final speed = e[CardioField.speedKmh] ?? (distance != null && distance > 0 ? distance * 60 / e.minutes : 5), v = speed * 1000 / 60, grade = incline / 100;
      final walk = 0.1 * v + 1.8 * v * grade, run = 0.2 * v + 0.9 * v * grade;
      return (walk + (run - walk) * ((speed - 6) / 2).clamp(0, 1) + 3.5) / 3.5;
    case 'elliptical':
      return 1 + (3 + 0.3 * level + 0.1 * incline) * pace(60);
    case 'stair-climber':
      return (0.56 * (cadence ?? 20 + 8 * level) + 3.5) / 3.5;
    case 'rowing-machine' || 'ski-machine':
      if (watts == null && distance != null && distance > 0) watts = 2.8 / math.pow(e.minutes * 60 / (distance * 1000), 3);
      final usual = slug == 'rowing-machine' ? 24.0 : 35.0;
      return watts != null ? (3.4416 * watts + 3.779 * weight) / weight : math.max(3, 7 + ((cadence ?? usual) - usual) * 0.25);
    default:
      if (watts != null) return (10.8 * watts / weight + 7) / 3.5;
      if (slug == 'air-bike') return math.max(3, 8.5 + ((cadence ?? 60) - 60) * 0.15);
      return 1 + (2.5 + 0.4 * level) * pace(70) * (slug == 'recumbent-bike' ? 0.9 : 1);
  }
}

int cardioKcal(String slug, CardioEffort e, double weight) => (e[CardioField.kcal] ?? _met(slug, e, weight).clamp(1, 25) * weight * e.minutes / 60).round();

/// One go on a machine.
class CardioEntry {
  const CardioEntry({required this.id, required this.date, required this.machine, required this.effort, this.note, this.planCardioId});

  CardioEntry.fromJson(Json j)
      : id = j['id'],
        date = DateTime.parse(j['date']),
        machine = j['machine'],
        effort = CardioEffort.fromJson(j['effort']),
        note = j['note'],
        planCardioId = j['planCardioId'];

  final String id, machine;
  final DateTime date;
  final CardioEffort effort;
  final String? note;

  /// The cardio of the plan it ticks off.
  final String? planCardioId;

  String get name => machineOf(machine).name;
  Json toJson() => {'date': isoDate(date), 'machine': machine, 'effort': effort.toJson(), 'note': note, 'planCardioId': planCardioId};
}

/// Made on the device, so that sending an entry twice does not log it twice.
String newId() {
  final random = math.Random.secure(), b = [for (var i = 0; i < 16; i++) random.nextInt(256)];
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final hex = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

typedef CardioRecord = ({String label, String value, DateTime date});

/// The best of each kind on one machine, the longest time first.
List<CardioRecord> cardioRecords(String slug, Iterable<CardioEntry> entries, double weight) {
  // The first to get there keeps it.
  final own = entries.where((e) => e.machine == slug).toList()..sort((a, b) => a.date.compareTo(b.date)), m = machineOf(slug);
  final records = <CardioRecord>[];
  void best(String label, num? Function(CardioEffort) of, String Function(double) say) {
    CardioEntry? top;
    var most = 0.0;
    for (final e in own) {
      final value = (of(e.effort) ?? 0).toDouble();
      if (value > most) (top, most) = (e, value);
    }
    if (top != null) records.add((label: label, value: say(most), date: top.date));
  }

  void field(CardioField f, String label, [String? unit]) {
    if (m.main.contains(f) || m.more.contains(f)) best(label, (e) => e[f], (v) => unit == null ? kg(v) : '${kg(v)} $unit');
  }

  best(t('Longest time', 'Temps max'), (e) => e.minutes, durationLabel);
  best(t('Distance', 'Distance max'), distanceOf, (v) => '${kg((v * 100).round() / 100)} km');
  field(CardioField.speedKmh, t('Top speed', 'Vitesse max'), 'km/h');
  field(CardioField.inclinePercent, t('Steepest', 'Inclinaison max'), '%');
  field(CardioField.level, t('Highest level', 'Niveau max'));
  field(CardioField.watts, t('Power', 'Puissance max'), 'W');
  best(t('Calories', 'Calories max'), (e) => cardioKcal(slug, e, weight), (v) => '${v.round()} kcal');
  return records;
}

/// The longest time apart from [except], or null the first time.
double? longestBefore(String slug, Iterable<CardioEntry> entries, [String? except]) {
  final times = [for (final e in entries) if (e.machine == slug && e.id != except) e.effort.minutes];
  return times.isEmpty ? null : times.reduce(math.max);
}

/// Cardio of a weekday of the plan.
class PlanCardio {
  const PlanCardio({required this.key, required this.machine, required this.effort, required this.at});
  PlanCardio.fromJson(Json j) : key = j['id'], machine = j['machine'], effort = CardioEffort.fromJson(j['effort']), at = j['at'];

  final String key, machine;
  final CardioEffort effort;

  /// Its place among the exercises.
  final int at;

  PlanCardio placed(int at) => PlanCardio(key: key, machine: machine, effort: effort, at: at);
  Json toJson() => {'machine': machine, 'effort': effort.toJson(), 'at': at};
}

/// Cardio on one date: [effort] is what was done or, until then, what is [asked].
class PlannedCardio {
  const PlannedCardio({this.planCardioId, this.entryId, required this.machine, this.asked, required this.effort, required this.at, required this.kcal, this.note, this.skipped = false});

  PlannedCardio.fromJson(Json j)
      : planCardioId = j['planCardioId'],
        entryId = j['entryId'],
        machine = j['machine'],
        asked = j['asked'] == null ? null : CardioEffort.fromJson(j['asked']),
        effort = CardioEffort.fromJson(j['effort']),
        at = j['at'],
        kcal = j['kcal'],
        note = j['note'],
        skipped = j['skipped'] ?? false;

  final String? planCardioId, entryId, note;
  final String machine;
  final CardioEffort? asked;
  final CardioEffort effort;
  final int at, kcal;

  /// The day was closed without it.
  final bool skipped;

  bool get planned => planCardioId != null;
  bool get leftOut => skipped && !done;
  bool get done => entryId != null;
  String get name => machineOf(machine).name;
  CardioEntry entryOn(DateTime date) => CardioEntry(id: entryId ?? newId(), date: date, machine: machine, effort: effort, note: note, planCardioId: planCardioId);
}

/// The exercises of a day with its cardio at its places among them.
List<({E? exercise, C? cardio})> interleave<E extends Object, C extends Object>(Iterable<E> exercises, Iterable<C> cardio, int Function(C) at) {
  final all = [for (final e in exercises) (exercise: e as E?, cardio: null as C?)];
  for (final c in [...cardio]..sort((a, b) => at(a).compareTo(at(b)))) {
    all.insert(math.min(at(c), all.length), (exercise: null, cardio: c));
  }
  return all;
}
