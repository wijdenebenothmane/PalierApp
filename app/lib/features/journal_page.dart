import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../ui/charts.dart';
import '../ui/move_picture.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'exercise_picker.dart';
import 'log_page.dart';

/// Past workouts, newest first, loaded three months at a time.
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

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final stats = context.watch<TrainingStore>().stats;
    final months = <String, List<Workout>>{};
    for (final w in _workouts) {
      (months[monthName(w.date)] ??= []).add(w);
    }
    final hasMore = stats != null && _workouts.length < stats.totalWorkouts;

    return PageBody(
      title: t('Journal', 'Journal'),
      subtitle: stats == null ? null : t('${stats.totalWorkouts} workouts, ${tonnage(stats.totalVolumeKg)} lifted', '${stats.totalWorkouts} séances, ${tonnage(stats.totalVolumeKg)} soulevés'),
      onRefresh: _reload,
      children: [
        if (stats != null && stats.days.isNotEmpty) Panel.single(child: DaysHeatmap(days: stats.days, today: stats.today)),
        if (_workouts.isEmpty && (_loading || _error != null)) LoadingOrError(error: _error, onRetry: _reload),
        if (_workouts.isEmpty && !_loading && _error == null)
          EmptyNote(title: t('No workouts yet', 'Pas encore de séance'), text: t('Each day you train appears here.', "Chaque jour d'entraînement apparaît ici."), action: FilledButton(onPressed: () => context.push('/log'), child: Text(t('Log a workout', 'Noter une séance')))),
        for (final month in months.entries)
          Section(
            title: month.key,
            child: Panel(children: [
              for (final w in month.value)
                InkWell(
                  onTap: () => context.push('/workout/${isoDate(w.date)}'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                        width: 46,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${w.date.day}', style: Type.load(22)),
                          Text(weekdayLetter(w.date), style: Type.tiny.copyWith(color: c.ink3)),
                        ]),
                      ),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(w.name, style: Type.strong),
                          const SizedBox(height: 2),
                          Text(w.exercises.map((e) => e.name).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: Type.small.copyWith(color: c.ink2)),
                          const SizedBox(height: 4),
                          Text('${t('${w.setCount} sets', '${w.setCount} séries')}, ${tonnage(w.volumeKg)}${w.fromClaude ? t(', logged with Claude', ', noté avec Claude') : ''}', style: Type.tiny.copyWith(color: c.ink3)),
                        ]),
                      ),
                      if (w.exercises.any((e) => e.hasAssumed)) Tooltip(message: t('Some numbers need confirming', 'Des chiffres sont à confirmer'), child: Icon(Icons.help_outline, size: 20, color: c.heavierInk)),
                    ]),
                  ),
                ),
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
  const WorkoutPage({super.key, required this.date});

  final DateTime date;

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  Workout? _workout;
  List<WorkoutExercise>? _editing;
  final _title = TextEditingController(), _notes = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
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
        _error = found.isEmpty ? t('No workout on this day.', 'Aucune séance ce jour-là.') : null;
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
      if (saved == null) return _leave();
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
    if (w == null) return Scaffold(body: PageBody(back: true, title: fullDay(widget.date), children: [LoadingOrError(error: _error, onRetry: _load)]));
    final steps = {for (final e in context.watch<TrainingStore>().exercises ?? const <Exercise>[]) e.id: e.stepKg};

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
                Text('${t('${w.setCount} sets', '${w.setCount} séries')}, ${tonnage(w.volumeKg)}${w.fromClaude ? t(', logged with Claude', ', noté avec Claude') : ''}', style: Type.small.copyWith(color: c.ink2)),
                if (w.notes != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(w.notes!, style: Type.body)),
                const SizedBox(height: 16),
                Panel(children: [
                  for (final e in w.exercises)
                    InkWell(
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
                            if (e.note != null) Text(e.note!, style: Type.small.copyWith(color: c.ink3)),
                            if (e.hasAssumed) Remark.assumed(t('Sets or reps were not said, so they were filled in. Edit to correct or confirm.', 'Séries ou reps non précisées, complétées automatiquement. Modifiez pour corriger ou confirmer.'), context: context),
                          ])),
                        ]),
                      ),
                    ),
                ]),
              ]
            : [
                TextField(controller: _title, maxLength: 80, decoration: InputDecoration(labelText: t('Title', 'Titre'), hintText: w.name, counterText: '')),
                const SizedBox(height: 12),
                TextField(controller: _notes, maxLength: 1000, minLines: 1, maxLines: 4, decoration: InputDecoration(labelText: t('Notes', 'Notes'), counterText: '')),
                const SizedBox(height: 16),
                for (final (i, e) in editing.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel.single(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          Expanded(child: Text(e.name, style: Type.strong)),
                          IconButton(tooltip: t('Remove', 'Retirer'), onPressed: () => setState(() => editing.removeAt(i)), icon: Icon(Icons.close, color: c.ink3)),
                        ]),
                        SetsEditor(
                          sets: e.sets, step: steps[e.exerciseId] ?? 2.5,
                          onChanged: (sets) => setState(() => editing[i] = WorkoutExercise(exerciseId: e.exerciseId, name: e.name, muscle: e.muscle, equipment: e.equipment, note: e.note, sets: sets)),
                        ),
                      ]),
                    ),
                  ),
                OutlinedButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: Text(t('Add an exercise', 'Ajouter un exercice'))),
              ],
      ),
    );
  }
}
