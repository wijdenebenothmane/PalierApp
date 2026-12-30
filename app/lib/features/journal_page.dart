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

/// "12 sets, 3 400 kg".
String _summary(Workout w) => '${t('${w.setCount} sets', '${w.setCount} séries')}, ${tonnage(w.volumeKg)}${w.fromClaude ? t(', logged with Claude', ', noté avec Claude') : ''}';

/// One day at a time, chosen in its week or in a calendar: what was done, and the way to change it.
class JournalPage extends StatefulWidget {
  const JournalPage({super.key});

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  DateTime _date = today();

  /// The workouts of the weeks looked at, by their Monday.
  final _weeks = <String, List<Workout>>{};
  String? _error;
  Board? _seen;
  int _asked = 0;

  /// How far the week is being pushed aside.
  double _pushed = 0;

  DateTime get _monday => mondayOf(_date);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Anything new on the board means the weeks are out of date; the one on screen stays until it is loaded again.
    final board = context.watch<TrainingStore>().board;
    if (board != _seen || _asked == 0) {
      _seen = board;
      _weeks.removeWhere((k, _) => k != isoDate(_monday));
      _load();
    }
  }

  Future<void> _load() async {
    final monday = _monday, key = isoDate(monday), turn = ++_asked;
    _error = null;
    try {
      final found = await context.read<TrainingStore>().workouts(monday, plusDays(monday, 6));
      // Asked again since: that answer is the right one.
      if (mounted && (turn == _asked || !_weeks.containsKey(key))) setState(() => _weeks[key] = found);
    } on ApiException catch (e) {
      if (mounted && turn == _asked) setState(() => _error = e.message);
    }
  }

  void _show(DateTime date) {
    setState(() => _date = date.isAfter(today()) ? today() : date);
    if (!_weeks.containsKey(isoDate(_monday))) _load();
  }

  bool get _last => plusDays(_monday, 7).isAfter(today());

  /// The same day of another week, or today when that is still to come.
  void _week(int by) => by > 0 && _last ? null : _show(plusDays(_date, 7 * by));

  Future<void> _pick() async {
    final now = today(), first = DateTime(now.year - 5);
    final picked = await showDatePicker(context: context, initialDate: _date.isBefore(first) ? first : _date, firstDate: first, lastDate: now);
    if (picked != null && mounted) _show(picked);
  }

  Future<bool> _save(Workout w, List<WorkoutExercise> exercises) async {
    try {
      final saved = await context.read<TrainingStore>().saveWorkout(w.date, title: w.title, notes: w.notes, exercises: exercises);
      if (!mounted) return false;
      final key = isoDate(mondayOf(w.date));
      setState(() => _weeks[key] = [for (final x in _weeks[key] ?? const <Workout>[]) if (isoDate(x.date) != isoDate(w.date)) x, ?saved]);
      return true;
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
      return false;
    }
  }

  /// Out of the workout, with a way back.
  Future<void> _drop(Workout w, WorkoutExercise e) async {
    if (!await _save(w, [for (final x in w.exercises) if (x != e) x]) || !mounted) return;
    toast(context, t('${e.name} removed', '${e.name} : retiré'), action: SnackBarAction(label: t('Undo', 'Annuler'), onPressed: () => mounted ? _save(w, w.exercises) : null));
  }

  Future<void> _delete(Workout? workout, List<CardioEntry> cardio) async {
    final store = context.read<TrainingStore>(), date = _date;
    if (!await confirm(context,
        title: t('Delete this day?', 'Supprimer cette journée ?'),
        text: t('Everything noted on ${fullDay(date)} goes, and no longer counts in your progress. This cannot be undone.', "Tout ce qui est noté le ${fullDay(date).toLowerCase()} disparaît et ne compte plus dans votre progression. C'est définitif."),
        action: t('Delete', 'Supprimer'))) {
      return;
    }
    if (workout != null && !await _save(workout, [])) return;
    for (final e in cardio) {
      store.deleteCardio(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.watch<TrainingStore>(), stats = store.stats, now = today(), day = isoDate(_date);
    final week = _weeks[isoDate(_monday)], cardio = store.cardioOn(_date);
    final w = week?.where((w) => isoDate(w.date) == day).firstOrNull;
    final done = {for (final w in week ?? const <Workout>[]) isoDate(w.date), for (final e in store.cardio) isoDate(e.date)};
    final some = w != null || cardio.isNotEmpty, isToday = day == isoDate(now);
    int kcal(CardioEntry e) => cardioKcal(e.machine, e.effort, store.bodyWeightKg);
    final total = (w?.exercises ?? const <WorkoutExercise>[]).fold(0, (a, e) => a + store.kcalOf(e)) + cardio.fold(0, (a, e) => a + kcal(e));
    void add() => context.push('/log?on=$day');

    return PageBody(
      title: t('Journal', 'Journal'),
      subtitle: stats == null ? null : t('${stats.totalWorkouts} workouts, ${tonnage(stats.totalVolumeKg)} lifted', '${stats.totalWorkouts} séances, ${tonnage(stats.totalVolumeKg)} soulevés'),
      onRefresh: _load,
      actions: [if (store.mine) TextButton.icon(onPressed: add, icon: const Icon(Icons.add, size: 18), label: Text(t('Add', 'Ajouter')))],
      children: [
        Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                offset: const Offset(-12, 0),
                child: TextButton.icon(
                  onPressed: _pick,
                  style: TextButton.styleFrom(foregroundColor: c.ink),
                  icon: const Icon(Icons.calendar_month_outlined, size: 20),
                  label: Text(monthName(_date), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ),
          if (!isToday) IconButton(tooltip: t('Back to today', "Revenir à aujourd'hui"), onPressed: () => _show(now), color: c.blue, icon: const Icon(Icons.today_outlined)),
          IconButton(tooltip: t('Previous week', 'Semaine précédente'), onPressed: () => _week(-1), icon: const Icon(Icons.chevron_left)),
          IconButton(tooltip: t('Next week', 'Semaine suivante'), onPressed: _last ? null : () => _week(1), icon: const Icon(Icons.chevron_right)),
        ]),
        const SizedBox(height: 8),
        GestureDetector(
          behavior: HitTestBehavior.opaque, // also from between two days
          onHorizontalDragStart: (_) => _pushed = 0,
          onHorizontalDragUpdate: (d) => _pushed += d.delta.dx,
          onHorizontalDragEnd: (_) => _pushed.abs() < 40 ? null : _week(_pushed > 0 ? -1 : 1),
          child: Row(children: [
            for (var i = 0; i < 7; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: switch (plusDays(_monday, i)) { final d => _DayTile(date: d, on: isoDate(d) == day, now: isoDate(d) == isoDate(now), done: done.contains(isoDate(d)), onTap: d.isAfter(now) ? null : () => _show(d)) }),
            ],
          ]),
        ),
        Section(
          title: w?.name ?? (cardio.isNotEmpty ? 'Cardio' : t('Exercises', 'Exercices')),
          trailing: some
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton(onPressed: () => context.push('/workout/$day'), child: Text(t('See all', 'Voir tout'))),
                  if (store.mine) IconButton(tooltip: t('Delete this day', 'Supprimer cette journée'), onPressed: () => _delete(w, cardio), icon: Icon(Icons.delete_outline, size: 20, color: c.ink2)),
                ])
              : null,
          child: Panel(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                DecoratedBox(
                  decoration: ShapeDecoration(shape: StadiumBorder(side: BorderSide(color: c.line))),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.calendar_today, size: 16), const SizedBox(width: 8), Flexible(child: Text(fullDay(_date), style: Type.smallStrong))]),
                  ),
                ),
                if (some)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      [
                        if (w != null) _summary(w),
                        if (cardio.isNotEmpty) switch (durationLabel(cardio.fold(0.0, (a, e) => a + e.effort.minutes))) { final time => t('$time of cardio', '$time de cardio') },
                        t('about $total kcal', 'environ $total kcal'),
                      ].join(' · '),
                      style: Type.small.copyWith(color: c.ink2),
                    ),
                  ),
              ]),
            ),
            if (week == null && cardio.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: LoadingOrError(error: _error, onRetry: () => setState(_load)))
            else if (!some)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(isToday ? t('Nothing noted yet today.', "Rien de noté pour l'instant aujourd'hui.") : t('Nothing noted on this day.', 'Rien de noté ce jour-là.'), style: Type.body.copyWith(color: c.ink2)),
                  if (store.mine) const SizedBox(height: 14),
                  if (store.mine) FilledButton.icon(onPressed: add, icon: const Icon(Icons.add, size: 18), label: Text(t('Log a workout', 'Noter une séance'))),
                ]),
              ),
            for (final e in w?.exercises ?? const <WorkoutExercise>[])
              _DoneRow(
                key: ValueKey('$day ${e.exerciseId}'),
                picture: ExerciseThumb(exerciseId: e.exerciseId, name: e.name, equipment: e.equipment, size: 56),
                name: e.name, kcal: store.kcalOf(e), detail: describeSets(e.sets), unsure: e.hasAssumed,
                onTap: () => context.push('/exercise/${e.exerciseId}'),
                onEdit: !store.mine ? null : () => context.push('/workout/$day?change=${e.exerciseId}'),
                remove: SwipeAction.remove(context, () => _drop(w!, e)),
              ),
            for (final e in cardio)
              _DoneRow(
                key: ValueKey(e.id),
                picture: MachinePicture(slug: e.machine, size: 56),
                name: e.name, kcal: kcal(e), detail: describeEffort(e.machine, e.effort), leaves: true,
                onTap: () => context.push('/cardio/${e.machine}'),
                onEdit: !store.mine ? null : () => editCardio(context, e),
                remove: SwipeAction.delete(context, () => removeCardio(context, e)),
              ),
          ]),
        ),
        if (stats != null && stats.days.isNotEmpty) Section(title: t('Last months', 'Les derniers mois'), child: Panel.single(child: DaysHeatmap(days: stats.days, today: stats.today))),
      ],
    );
  }
}

/// A day of the week to choose, with a dot when something was done.
class _DayTile extends StatelessWidget {
  const _DayTile({required this.date, required this.on, required this.now, required this.done, required this.onTap});

  final DateTime date;
  final bool on, now, done;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true, selected: on, enabled: onTap != null, excludeSemantics: true, onTap: onTap,
      label: '${fullDay(date)}${done ? t(', trained', ', entraînement noté') : ''}',
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Material(
          color: on ? c.blue : c.panel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: on || now ? c.blue : c.line, width: now ? 1.5 : 1)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Column(children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text('${date.day}', style: Type.load(18).copyWith(color: on ? c.onBlue : c.ink))),
                const SizedBox(height: 6),
                FittedBox(fit: BoxFit.scaleDown, child: Text(shortWeekday(date), style: Type.tiny.copyWith(color: on ? c.onBlue : c.ink2))),
                const SizedBox(height: 6),
                SizedBox.square(dimension: 5, child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: !done ? Colors.transparent : on ? c.onBlue : c.green))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Something done that day: what, what it burned, how much, and the way to change it.
class _DoneRow extends StatelessWidget {
  const _DoneRow({required super.key, required this.picture, required this.name, required this.kcal, required this.detail, this.unsure = false, this.leaves = false, required this.onTap, required this.onEdit, required this.remove});

  final Widget picture;
  final String name, detail;
  final int kcal;
  final bool unsure, leaves;
  final VoidCallback onTap;

  /// Null when it is not theirs to change.
  final VoidCallback? onEdit;
  final SwipeAction remove;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SwipeRow(
      key: ValueKey(key), leaves: leaves,
      right: onEdit == null ? null : SwipeAction.edit(context, onEdit!),
      left: onEdit == null ? null : remove,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
          child: Row(children: [
            picture,
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: Type.strong),
                Text('$kcal kcal', style: Type.smallStrong.copyWith(color: c.green)),
                Text(detail, style: Type.small.copyWith(color: c.ink2)),
                if (unsure) Remark.assumed(t('To confirm', 'À confirmer'), context: context),
              ]),
            ),
            if (onEdit != null) TextButton(onPressed: onEdit, child: Text(t('Edit', 'Modifier'), semanticsLabel: t('Edit $name', 'Modifier $name'))),
          ]),
        ),
      ),
    );
  }
}

/// One day: read it, fix it, or delete it.
class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key, required this.date, this.change});

  final DateTime date;

  /// From the journal, to change it straight away: the exercise to begin with.
  final String? change;

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  Workout? _workout;
  List<WorkoutExercise>? _editing;
  final _title = TextEditingController(), _notes = TextEditingController();
  String? _error;
  bool _saving = false;
  late String? _first = widget.change;

  /// No lifting that day, as far as the server knows.
  bool _none = false;

  @override
  void initState() {
    super.initState();
    _load().then((_) => mounted && widget.change != null && _workout != null && context.read<TrainingStore>().mine ? _edit() : null);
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
        if (widget.change != null || context.read<TrainingStore>().cardioOn(widget.date).isEmpty) _leave();
        return;
      }
      setState(() => _workout = saved);
      _done();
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

  /// Back to the workout, or to the journal when it was opened from there to be changed.
  void _done() => widget.change != null ? _leave() : setState(() => _editing = null);

  /// Brings the exercise to begin with on screen, once.
  void _show(BuildContext item, String id) {
    if (id != _first) return;
    _first = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => item.mounted ? Scrollable.ensureVisible(item, alignment: 0.3) : null);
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
    final store = context.watch<TrainingStore>(), cardio = store.cardioOn(widget.date);
    if (w == null) {
      return Scaffold(
        body: PageBody(back: true, title: fullDay(widget.date), children: [
          if (!_none) LoadingOrError(error: _error, onRetry: _load)
          else ...[
            if (cardio.isEmpty) EmptyNote(title: t('No workout on this day', 'Aucune séance ce jour-là'), text: !store.mine ? '' : t('You can still add the cardio you did.', 'Vous pouvez quand même ajouter le cardio que vous avez fait.')),
            CardioDay(date: widget.date),
          ],
        ]),
      );
    }
    final known = {for (final e in store.exercises ?? const <Exercise>[]) e.id: e};
    final total = w.exercises.fold(0, (a, e) => a + store.kcalOf(e)) + cardio.fold(0, (a, e) => a + cardioKcal(e.machine, e.effort, store.bodyWeightKg));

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
                        Expanded(child: OutlinedButton(onPressed: _done, child: Text(t('Cancel', 'Annuler')))),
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
          if (editing == null && store.mine) IconButton(tooltip: t('Edit', 'Modifier'), onPressed: _edit, icon: const Icon(Icons.edit_outlined)),
          if (store.mine) IconButton(tooltip: t('Delete', 'Supprimer'), onPressed: _saving ? null : _delete, icon: const Icon(Icons.delete_outline)),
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
                      right: !store.mine ? null : SwipeAction.edit(context, _edit),
                      left: !store.mine ? null : SwipeAction.remove(context, () => _drop(e)),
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
                            Text('${store.kcalOf(e)} kcal', style: Type.tiny.copyWith(color: c.ink3)),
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
                          Expanded(child: Builder(builder: (item) {
                            _show(item, e.exerciseId);
                            return Text(e.name, style: Type.strong);
                          })),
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
