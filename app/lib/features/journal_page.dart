import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/cardio.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/plan.dart';
import '../core/store.dart';
import '../ui/cardio_widgets.dart';
import '../ui/charts.dart';
import '../ui/move_picture.dart';
import '../ui/swipe.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'exercise_picker.dart';
import 'log_page.dart';

/// What was done on one date.
typedef _Day = ({DateTime date, Workout? workout, List<CardioEntry> cardio});

/// "12 sets, 3 400 kg".
String _summary(Workout w) => '${t('${w.setCount} sets', '${w.setCount} séries')}, ${tonnage(w.volumeKg)}${w.fromClaude ? t(', logged with Claude', ', noté avec Claude') : ''}';

/// Past workouts and cardio, newest first, loaded three months at a time.
class JournalPage extends StatefulWidget {
  const JournalPage({super.key});

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  static const _chunkDays = 90;
  final _workouts = <Workout>[];
  late DateTime _from = today().add(const Duration(days: 1));
  bool _loading = false;
  String? _error;
  Board? _seen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Anything new on the board means the journal is out of date.
    final board = context.watch<TrainingStore>().board;
    if (board != _seen) {
      _seen = board;
      _reload();
    }
  }

  Future<void> _reload() async {
    _from = today().add(const Duration(days: 1));
    await _more(replace: true);
  }

  Future<void> _more({bool replace = false}) async {
    if (_loading) return;
    _loading = true;
    final to = DateTime(_from.year, _from.month, _from.day - 1), from = DateTime(to.year, to.month, to.day - _chunkDays + 1);
    try {
      final chunk = await context.read<TrainingStore>().workouts(from, to);
      if (!mounted) return;
      setState(() {
        if (replace) _workouts.clear();
        _workouts.addAll(chunk);
        _from = from;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      _loading = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _delete(_Day day) async {
    final store = context.read<TrainingStore>();
    if (!await confirm(context,
        title: t('Delete this day?', 'Supprimer cette journée ?'),
        text: t('Everything noted on ${fullDay(day.date)} goes, and no longer counts in your progress. This cannot be undone.', "Tout ce qui est noté le ${fullDay(day.date).toLowerCase()} disparaît et ne compte plus dans votre progression. C'est définitif."),
        action: t('Delete', 'Supprimer'))) {
      return;
    }
    try {
      if (day.workout != null) {
        await store.saveWorkout(day.date, exercises: []);
        if (mounted) setState(() => _workouts.remove(day.workout));
      }
      for (final e in day.cardio) {
        store.deleteCardio(e);
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.watch<TrainingStore>(), stats = store.stats;
    final hasMore = stats != null && _workouts.length < stats.totalWorkouts;
    final byDate = <String, _Day>{for (final w in _workouts) isoDate(w.date): (date: w.date, workout: w, cardio: [])};
    // The cardio is all here: only that of the time on screen is shown, or all of it once every workout is.
    for (final e in store.cardio) {
      if (byDate.containsKey(isoDate(e.date)) || !hasMore || !e.date.isBefore(_from)) (byDate[isoDate(e.date)] ??= (date: e.date, workout: null, cardio: [])).cardio.add(e);
    }
    final days = byDate.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    final months = <String, List<_Day>>{};
    for (final d in days) {
      (months[monthName(d.date)] ??= []).add(d);
    }

    return PageBody(
      title: t('Journal', 'Journal'),
      subtitle: stats == null ? null : t('${stats.totalWorkouts} workouts, ${tonnage(stats.totalVolumeKg)} lifted', '${stats.totalWorkouts} séances, ${tonnage(stats.totalVolumeKg)} soulevés'),
      onRefresh: _reload,
      children: [
        if (stats != null && stats.days.isNotEmpty) Panel.single(child: DaysHeatmap(days: stats.days, today: stats.today)),
        if (days.isEmpty && (_loading || _error != null)) LoadingOrError(error: _error, onRetry: _reload),
        if (days.isEmpty && !_loading && _error == null)
          EmptyNote(title: t('No workouts yet', 'Pas encore de séance'), text: t('Each day you train appears here.', "Chaque jour d'entraînement apparaît ici."), action: FilledButton(onPressed: () => context.push('/log'), child: Text(t('Log a workout', 'Noter une séance')))),
        for (final month in months.entries)
          Section(
            title: month.key,
            child: Panel(children: [
              for (final (:date, workout: w, :cardio) in month.value)
                SwipeRow(
                  key: ValueKey(isoDate(date)), leaves: false,
                  right: SwipeAction.edit(context, () => context.push('/workout/${isoDate(date)}?change')),
                  left: SwipeAction.delete(context, () => _delete((date: date, workout: w, cardio: cardio))),
                  child: InkWell(
                  onTap: () => context.push('/workout/${isoDate(date)}'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                        width: 46,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${date.day}', style: Type.load(22)),
                          Text(weekdayLetter(date), style: Type.tiny.copyWith(color: c.ink3)),
                        ]),
                      ),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(w?.name ?? 'Cardio', style: Type.strong),
                          const SizedBox(height: 2),
                          Text({...?w?.exercises.map((e) => e.name), ...cardio.map((e) => e.name)}.join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: Type.small.copyWith(color: c.ink2)),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (w != null) _summary(w),
                              if (cardio.isNotEmpty)
                                switch ((durationLabel(cardio.fold(0.0, (a, e) => a + e.effort.minutes)), cardio.fold(0, (a, e) => a + cardioKcal(e.machine, e.effort, store.bodyWeightKg)))) {
                                  (final time, final kcal) => t('$time of cardio, $kcal kcal', '$time de cardio, $kcal kcal'),
                                },
                            ].join(' · '),
                            style: Type.tiny.copyWith(color: c.ink3),
                          ),
                        ]),
                      ),
                      if (w != null && w.exercises.any((e) => e.hasAssumed)) Tooltip(message: t('Some numbers need confirming', 'Des chiffres sont à confirmer'), child: Icon(Icons.help_outline, size: 20, color: c.heavierInk)),
                    ]),
                  ),
                )),
            ]),
          ),
        if (hasMore && _workouts.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 16), child: OutlinedButton(onPressed: _loading ? null : _more, child: Text(t('Show older workouts', 'Afficher les séances plus anciennes')))),
      ],
    );
  }
}

/// One day: read it, fix it, or delete it.
class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key, required this.date, this.change = false});

  final DateTime date;

  /// From the journal, to change it straight away.
  final bool change;

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  Workout? _workout;
  List<WorkoutExercise>? _editing;
  final _title = TextEditingController(), _notes = TextEditingController();
  String? _error;
  bool _saving = false;

  /// No lifting that day, as far as the server knows.
  bool _none = false;

  @override
  void initState() {
    super.initState();
    _load().then((_) => mounted && widget.change && _workout != null ? _edit() : null);
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final found = await context.read<TrainingStore>().workouts(widget.date, widget.date);
      if (!mounted) return;
      setState(() {
        _workout = found.firstOrNull;
        _none = found.isEmpty;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _edit() => setState(() {
        _editing = [..._workout!.exercises];
        _title.text = _workout!.title ?? '';
        _notes.text = _workout!.notes ?? '';
      });

  Future<void> _save(List<WorkoutExercise> exercises) async {
    setState(() => _saving = true);
    try {
      final saved = await context.read<TrainingStore>().saveWorkout(widget.date, title: _title.text.trim(), notes: _notes.text.trim(), exercises: exercises);
      if (!mounted) return;
      if (saved == null) {
        setState(() {
          _workout = null;
          _editing = null;
          _none = true;
        });
        if (context.read<TrainingStore>().cardioOn(widget.date).isEmpty) _leave();
        return;
      }
      setState(() {
_workout = saved;
_editing = null;
});
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Out of the list being changed: nothing is lost before it is saved.
  void _take(int i) {
    final e = _editing![i];
    setState(() => _editing!.removeAt(i));
    _undo(e.name, () => setState(() => _editing?.insert(i.clamp(0, _editing!.length), e)));
  }

  /// Out of the saved workout, with a way back.
  Future<void> _drop(WorkoutExercise e) async {
    final w = _workout!, store = context.read<TrainingStore>(), rest = [for (final x in w.exercises) if (x != e) x];
    if (rest.isEmpty) return _delete();
    Future<bool> put(List<WorkoutExercise> list) async {
      try {
        final saved = await store.saveWorkout(widget.date, title: w.title, notes: w.notes, exercises: list);
        if (mounted) setState(() => _workout = saved);
        return mounted;
      } on ApiException catch (e) {
        if (mounted) toast(context, e.message);
        return false;
      }
    }

    if (await put(rest)) _undo(e.name, () => put(w.exercises));
  }

  void _undo(String name, VoidCallback back) => toast(context, t('$name removed', '$name : retiré'), action: SnackBarAction(label: t('Undo', 'Annuler'), onPressed: () => mounted ? back() : null));

  void _leave() => context.canPop() ? context.pop() : context.go('/journal');

  Future<void> _delete() async {
    if (await confirm(context, title: t('Delete this workout?', 'Supprimer cette séance ?'), text: t('Its ${_workout!.setCount} sets will no longer count in your progress. This cannot be undone.', 'Ses ${_workout!.setCount} séries ne compteront plus dans votre progression. C\'est définitif.'), action: t('Delete', 'Supprimer'))) {
      await _save([]);
    }
  }

  Future<void> _add() async {
    final store = context.read<TrainingStore>();
    final e = await pickExercise(context, title: t('Add an exercise', 'Ajouter un exercice'));
    if (e == null) return;
    final weight = store.progressionOf(e.id)?.currentWeightKg ?? 0;
    setState(() => _editing!.add(WorkoutExercise(exerciseId: e.id, name: e.name, muscle: e.muscle, equipment: e.equipment, sets: [for (var i = 0; i < 3; i++) SetEntry(weightKg: weight, reps: e.repMin)])));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final w = _workout, editing = _editing;
    final store = context.watch<TrainingStore>(), cardio = store.cardioOn(widget.date);
    if (w == null) {
      return Scaffold(
        body: PageBody(back: true, title: fullDay(widget.date), children: [
          if (!_none) LoadingOrError(error: _error, onRetry: _load)
          else ...[
            if (cardio.isEmpty) EmptyNote(title: t('No workout on this day', 'Aucune séance ce jour-là'), text: t('You can still add the cardio you did.', 'Vous pouvez quand même ajouter le cardio que vous avez fait.')),
            CardioDay(date: widget.date),
          ],
        ]),
      );
    }
    final known = {for (final e in store.exercises ?? const <Exercise>[]) e.id: e};
    int kcal(WorkoutExercise e) => e.sets.fold(0.0, (a, s) => a + setKcal(known[e.exerciseId]?.met, s.reps, store.plan)).round();
    final total = w.exercises.fold(0, (a, e) => a + kcal(e)) + cardio.fold(0, (a, e) => a + cardioKcal(e.machine, e.effort, store.bodyWeightKg));

    return Scaffold(
      // Always in reach, however long the workout.
      bottomNavigationBar: editing == null
          ? null
          : Material(
              color: c.panel,
              child: SafeArea(
                top: false,
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Row(children: [
                        Expanded(child: OutlinedButton(onPressed: () => setState(() => _editing = null), child: Text(t('Cancel', 'Annuler')))),
                        const SizedBox(width: 12),
                        Expanded(child: FilledButton(onPressed: _saving || editing.isEmpty ? null : () => _save(editing), child: Text(t('Save', 'Enregistrer')))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
      body: PageBody(
        back: true,
        subtitle: fullDay(w.date),
        title: w.name,
        actions: [
          if (editing == null) IconButton(tooltip: t('Edit', 'Modifier'), onPressed: _edit, icon: const Icon(Icons.edit_outlined)),
          IconButton(tooltip: t('Delete', 'Supprimer'), onPressed: _saving ? null : _delete, icon: const Icon(Icons.delete_outline)),
        ],
        children: editing == null
            ? [
                Text('${_summary(w)}, ${t('about', 'environ')} $total kcal', style: Type.small.copyWith(color: c.ink2)),
                if (w.notes != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(w.notes!, style: Type.body)),
                const SizedBox(height: 16),
                Panel(children: [
                  for (final e in w.exercises)
                    SwipeRow(
                      key: ValueKey(e.exerciseId), leaves: false,
                      right: SwipeAction.edit(context, _edit),
                      left: SwipeAction.remove(context, () => _drop(e)),
                      child: InkWell(
                      onTap: () => context.push('/exercise/${e.exerciseId}'),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          ExerciseThumb(exerciseId: e.exerciseId, name: e.name, equipment: e.equipment),
                          const SizedBox(width: 14),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e.name, style: Type.strong),
                            Text(describeSets(e.sets), style: Type.body.copyWith(color: c.ink2)),
                            if (e.sets.any((s) => s.isWarmup)) Text(t('plus ${e.sets.where((s) => s.isWarmup).length} warm-up', "plus ${e.sets.where((s) => s.isWarmup).length} d'échauffement"), style: Type.small.copyWith(color: c.ink3)),
                            Text('${kcal(e)} kcal', style: Type.tiny.copyWith(color: c.ink3)),
                            if (e.note != null) Text(e.note!, style: Type.small.copyWith(color: c.ink3)),
                            if (e.hasAssumed) Remark.assumed(t('Sets or reps were not said, so they were filled in. Edit to correct or confirm.', 'Séries ou reps non précisées, complétées automatiquement. Modifiez pour corriger ou confirmer.'), context: context),
                          ])),
                        ]),
                      ),
                    )),
                ]),
                const SizedBox(height: 16),
                CardioDay(date: widget.date),
              ]
            : [
                TextField(controller: _title, maxLength: 80, decoration: InputDecoration(labelText: t('Title', 'Titre'), hintText: w.name, counterText: '')),
                const SizedBox(height: 12),
                TextField(controller: _notes, maxLength: 1000, minLines: 1, maxLines: 4, decoration: InputDecoration(labelText: t('Notes', 'Notes'), counterText: '')),
                const SizedBox(height: 16),
                SortableList(
                  count: editing.length,
                  onMove: (from, to) => setState(() => editing.insert(to, editing.removeAt(from))),
                  itemBuilder: (context, i) {
                    final e = editing[i];
                    return Padding(
                    key: ValueKey(e.exerciseId),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SwipeRow(
                      key: ValueKey(e.exerciseId), radius: 14,
                      left: SwipeAction.remove(context, () => _take(i)),
                      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Expanded(child: Text(e.name, style: Type.strong)),
                          IconButton(tooltip: t('Remove ${e.name}', 'Retirer ${e.name}'), onPressed: () => _take(i), icon: Icon(Icons.close, color: c.ink3)),
                          if (editing.length > 1) Grip(index: i, label: t('Move ${e.name}', 'Déplacer ${e.name}')),
                        ]),
                        SetsEditor(
                          sets: e.sets, step: known[e.exerciseId]?.stepKg ?? 2.5,
                          onChanged: (sets) => setState(() => editing[i] = WorkoutExercise(exerciseId: e.exerciseId, name: e.name, muscle: e.muscle, equipment: e.equipment, note: e.note, sets: sets)),
                        ),
                      ])),
                    ),
                  );
                  },
                ),
                OutlinedButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: Text(t('Add an exercise', 'Ajouter un exercice'))),
              ],
      ),
    );
  }
}
