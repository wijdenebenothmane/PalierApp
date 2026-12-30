import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/cardio.dart';
import '../core/i18n.dart';
import '../core/plan.dart';
import '../core/store.dart';
import '../ui/load_visual.dart';
import '../ui/cardio_widgets.dart';
import '../ui/move_picture.dart';
import '../ui/plan_widgets.dart';
import '../ui/swipe.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'exercise_picker.dart';

/// The training plan: week by week with every exercise, or all of it at a glance.
class PlanPage extends StatefulWidget {
  const PlanPage({super.key});

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  /// Monday of the week on screen.
  DateTime? _monday;
  bool _whole = false, _loading = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = context.watch<TrainingStore>();
    final plan = store.plan;
    if (plan == null) return;
    _monday ??= _clamp(plan, mondayOf(plan.today));
    if (!_loading && _error == null && !store.datesKnown(_monday!, plusDays(_monday!, 6))) _load();
  }

  static DateTime _clamp(Plan plan, DateTime monday) =>
      monday.isBefore(plan.firstMonday) ? plan.firstMonday : monday.isAfter(mondayOf(plan.endsOn)) ? mondayOf(plan.endsOn) : monday;

  Future<void> _load() async {
    _loading = true;
    final monday = _monday!, store = context.read<TrainingStore>();
    try {
      await store.loadDates(monday, plusDays(monday, 6));
      if (mounted) setState(() => _error = null);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      _loading = false;
    }
    // Somebody leafing through does not wait for each week.
    if (mounted && _error == null && monday != _monday && !store.datesKnown(_monday!, plusDays(_monday!, 6))) await _load();
  }

  void _show(DateTime monday) {
    setState(() {
      _monday = monday;
      _whole = false;
      _error = null;
    });
    if (!_loading && !context.read<TrainingStore>().datesKnown(monday, plusDays(monday, 6))) _load();
  }

  Future<void> _menu(String choice) async {
    if (choice == 'redo') return context.push('/plan/new').ignore();
    final sure = await confirm(
      context,
      title: t('Delete the plan?', 'Supprimer le planning ?'),
      text: t('The workouts you have done stay in the journal.', 'Les séances déjà faites restent dans le journal.'),
      action: t('Delete', 'Supprimer'),
    );
    if (!sure || !mounted) return;
    try {
      await context.read<TrainingStore>().deletePlan();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TrainingStore>();
    final plan = store.plan;
    if (plan == null) {
      return PageBody(title: t('Plan', 'Planning'), children: [
        if (store.board == null) LoadingOrError(error: store.error, onRetry: store.refresh)
        else if (store.mine) const PlanInvitation()
        else EmptyNote(title: t('No plan yet', 'Pas encore de planning'), text: t('It will show here once there is one.', 'Il apparaîtra ici dès sa création.')),
      ]);
    }

    final left = plan.sessions.where((s) => s.status == SessionStatus.upcoming || s.status == SessionStatus.today).length;
    return PageBody(
      title: plan.routine.label,
      subtitle: plan.week == 0 ? t('Starts on ${fullDay(plan.startsOn)}', 'Commence le ${fullDay(plan.startsOn).toLowerCase()}') : plan.over ? t('Finished', 'Terminé') : t('Week ${plan.week} of ${plan.weeks}', 'Semaine ${plan.week} sur ${plan.weeks}'),
      onRefresh: store.refresh,
      actions: [
        if (store.mine) PopupMenuButton<String>(
          tooltip: t('Plan options', 'Options du planning'), color: c.panel, onSelected: _menu,
          itemBuilder: (_) => [
            PopupMenuItem(value: 'redo', child: Text(t('Make a new plan', 'Refaire mon planning'))),
            PopupMenuItem(value: 'delete', child: Text(t('Delete the plan', 'Supprimer le planning'))),
          ],
        ),
      ],
      children: [
        RubberTile(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _Figure('${plan.sessionsDone}', t('sessions done', 'séances faites')),
              _Figure('$left', t('to go', 'à faire')),
              _Figure(thousands(plan.kcalBurned), t('kcal burned', 'kcal brûlées')),
            ]),
            if (plan.nextStepOn case final next?) ...[
              const SizedBox(height: 14),
              Row(children: [
                const Icon(Icons.stairs_outlined, color: Palette.yellow, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(t('Next step up on ${shortDay(next)}', 'Prochain palier le ${shortDay(next)}'), style: Type.strong.copyWith(color: Palette.yellow))),
              ]),
            ],
          ]),
        ),
        if (plan.over && store.mine) Padding(padding: const EdgeInsets.only(top: 14), child: FilledButton(onPressed: () => context.push('/plan/new'), child: Text(t('Plan what comes next', 'Préparer la suite')))),
        const SizedBox(height: 18),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(textStyle: Type.smallStrong, side: BorderSide(color: c.line), selectedBackgroundColor: c.ink, selectedForegroundColor: c.floor, foregroundColor: c.ink2),
          segments: [
            ButtonSegment(value: false, label: Text(t('By week', 'Par semaine'))),
            ButtonSegment(value: true, label: Text(t('The whole plan', 'Tout le planning'))),
          ],
          selected: {_whole},
          onSelectionChanged: (s) => setState(() => _whole = s.first),
        ),
        const SizedBox(height: 14),
        if (_whole) ..._all(plan) else ..._week(store, plan),
      ],
    );
  }

  List<Widget> _week(TrainingStore store, Plan plan) {
    final c = context.c;
    final monday = _monday!, sunday = plusDays(monday, 6);
    final week = daysBetween(plan.firstMonday, monday) ~/ 7 + 1;
    final days = [for (var i = 0; i < 7; i++) plusDays(monday, i)];
    final shown = [for (final d in days) ?store.dates[isoDate(d)]];
    final known = store.datesKnown(monday, sunday);
    final kcal = shown.fold(0, (a, d) => a + d.kcal), burned = shown.fold(0, (a, d) => a + d.kcalBurned);
    return [
      Row(children: [
        IconButton(tooltip: t('Previous week', 'Semaine précédente'), onPressed: monday.isAfter(plan.firstMonday) ? () => _show(plusDays(monday, -7)) : null, icon: const Icon(Icons.chevron_left)),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _show(_clamp(plan, mondayOf(plan.today))),
            child: Column(children: [
              Text(t('Week $week', 'Semaine $week'), style: Type.strong),
              Text('${shortDay(monday)} – ${shortDay(sunday)}', style: Type.small.copyWith(color: c.ink2)),
            ]),
          ),
        ),
        IconButton(tooltip: t('Next week', 'Semaine suivante'), onPressed: sunday.isBefore(plan.endsOn) ? () => _show(plusDays(monday, 7)) : null, icon: const Icon(Icons.chevron_right)),
      ]),
      const SizedBox(height: 8),
      if (!known && shown.isEmpty) LoadingOrError(error: _error, onRetry: () => _show(monday))
      else ...[
        for (final d in days)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: store.dates[isoDate(d)] == null ? _Rest(date: d) : _DayCard(day: store.dates[isoDate(d)]!, isToday: d == plan.today),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(burned > 0 ? t('This week: about $burned of $kcal kcal', 'Cette semaine : environ $burned kcal sur $kcal') : t('This week: about $kcal kcal', 'Cette semaine : environ $kcal kcal'), style: Type.smallStrong.copyWith(color: c.ink2)),
        ),
      ],
    ];
  }

  List<Widget> _all(Plan plan) {
    final c = context.c;
    final periods = (plan.weeks / plan.stepWeeks).ceil();
    final byPeriod = <int, List<PlanSession>>{};
    for (final s in plan.sessions) {
      (byPeriod[daysBetween(plan.firstMonday, s.date) ~/ 7 ~/ plan.stepWeeks] ??= []).add(s);
    }
    final now = plan.week == 0 ? -1 : (plan.week - 1) ~/ plan.stepWeeks;
    final seen = <String>{};
    return [
      Wrap(spacing: 14, runSpacing: 6, children: [
        for (final s in const [SessionStatus.done, SessionStatus.partial, SessionStatus.missed, SessionStatus.upcoming])
          Row(mainAxisSize: MainAxisSize.min, children: [SessionDot(status: s, size: 12), const SizedBox(width: 5), Text(SessionDot.label(s), style: Type.tiny.copyWith(color: c.ink2))]),
      ]),
      const SizedBox(height: 12),
      Panel(children: [
        for (var p = 0; p < periods; p++)
          InkWell(
            onTap: () => _show(plusDays(plan.firstMonday, p * plan.stepWeeks * 7)),
            child: Container(
              color: p == now ? c.heavierWash : null,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(children: [
                SizedBox(
                  width: 112,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('Step ${p + 1}', 'Palier ${p + 1}'), style: Type.smallStrong),
                    Text('${shortDay(plusDays(plan.firstMonday, p * plan.stepWeeks * 7))} – ${shortDay(_earlier(plusDays(plan.firstMonday, (p + 1) * plan.stepWeeks * 7 - 1), plan.endsOn))}', style: Type.tiny.copyWith(color: c.ink3)),
                  ]),
                ),
                Expanded(child: Wrap(spacing: 4, runSpacing: 4, children: [for (final s in byPeriod[p] ?? const <PlanSession>[]) SessionDot(status: s.status, size: 11)])),
              ]),
            ),
          ),
      ]),
      Section(
        title: t('Weights, today and at the end', 'Les poids, maintenant et à la fin'),
        hint: t('If every step is earned. A period mostly missed is done again at the same weight.', 'Si chaque palier est validé. Une période surtout manquée est refaite au même poids.'),
        child: Panel(children: [
          for (final d in plan.days)
            for (final e in d.exercises)
              if (seen.add(e.exerciseId))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    ExerciseThumb(exerciseId: e.exerciseId, name: e.name, equipment: e.equipment, size: 48),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.name, style: Type.strong),
                      Text(describeWeights(e.weights, e.reps), style: Type.small.copyWith(color: c.ink2)),
                      Text('→ ${describeWeights(e.finalWeights, e.finalReps)}', style: Type.smallStrong.copyWith(color: c.green)),
                    ])),
                  ]),
                ),
        ]),
      ),
    ];
  }

  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
}

class _Figure extends StatelessWidget {
  const _Figure(this.value, this.label);

  final String value, label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: Type.load(26).copyWith(color: Palette.onRubber))),
          const SizedBox(height: 4),
          Text(label, style: Type.tiny.copyWith(color: Palette.onRubber2)),
        ]),
      );
}

class _Rest extends StatelessWidget {
  const _Rest({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          SizedBox(width: 46, child: Text('${weekdayLetter(date)} ${date.day}', style: Type.smallStrong.copyWith(color: context.c.ink3))),
          Text(t('Rest', 'Repos'), style: Type.small.copyWith(color: context.c.ink3)),
        ]),
      );
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.day, required this.isToday});

  final PlanDate day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: isToday ? BorderSide(color: c.blue, width: 2) : BorderSide.none),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/plan/${isoDate(day.date)}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 46,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${day.date.day}', style: Type.load(22)),
                Text(weekdayLetter(day.date), style: Type.tiny.copyWith(color: c.ink3)),
              ]),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(day.name, style: Type.strong),
                const SizedBox(height: 3),
                Facts(facts: factsOf(day)),
                const SizedBox(height: 8),
                for (final (exercise: e, cardio: m) in day.items)
                  if (m != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(children: [
                        Expanded(child: Text(m.name, style: Type.small.copyWith(color: m.done || m.skipped ? c.ink3 : c.ink))),
                        const SizedBox(width: 10),
                        Text(m.leftOut ? t('Skipped', 'Non fait') : durationLabel(m.effort.minutes), style: Type.small.copyWith(color: c.ink2)),
                      ]),
                    )
                  else if (e != null) Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: Text(e.name, style: Type.small.copyWith(color: e.done || e.skipped ? c.ink3 : c.ink))),
                      const SizedBox(width: 10),
                      if (e.raised) Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.arrow_upward, size: 14, color: c.heavierInk)),
                      Text(e.leftOut ?? describeWeights([for (final s in e.sets) s.weightKg], e.sets.first.reps), style: Type.small.copyWith(color: c.ink2)),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(width: 10),
            Semantics(label: SessionDot.label(day.status), child: SessionDot(status: day.status, size: 24)),
          ]),
        ),
      ),
    );
  }
}

/// No plan yet: what it is, and the way to one.
class PlanInvitation extends StatelessWidget {
  const PlanInvitation({super.key});

  @override
  Widget build(BuildContext context) => RubberTile(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('Your training, planned for the year', "Votre entraînement, planifié pour l'année"), style: Type.heading),
          const SizedBox(height: 8),
          Text(
              t('Answer a few questions. Palier fixes your week, your exercises and your weights, and moves them up step by step. All you do is tick.',
                  'Répondez à quelques questions. Palier fixe votre semaine, vos exercices et vos poids, puis les fait monter palier par palier. Vous n\'avez plus qu\'à cocher.'),
              style: Type.small.copyWith(color: Palette.onRubber2)),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Palette.yellow, foregroundColor: Palette.onYellow),
            onPressed: () => context.push('/plan/new'),
            child: Text(t('Make my plan', 'Créer mon planning')),
          ),
        ]),
      );
}

typedef _Item = ({PlanExercise? exercise, PlanCardio? cardio});

/// The exercises and the cardio of one weekday, from its next session on.
class PlanDayPage extends StatefulWidget {
  const PlanDayPage({super.key, required this.weekday});

  final int weekday;

  @override
  State<PlanDayPage> createState() => _PlanDayPageState();
}

class _PlanDayPageState extends State<PlanDayPage> {
  List<_Item>? _list;
  bool _saving = false;

  Future<PlanExercise?> _pick({PlanExercise? instead}) async {
    final store = context.read<TrainingStore>(), plan = store.plan!;
    final muscles = instead == null ? plan.on(widget.weekday)!.muscles : [instead.muscle];
    final e = await pickExercise(
      context,
      title: instead == null ? t('Add an exercise', 'Ajouter un exercice') : t('Instead of ${instead.name}', 'À la place de ${instead.name}'),
      suggested: [for (final e in store.exercises ?? const []) if (muscles.contains(e.muscle)) e.id],
    );
    if (e == null || !mounted) return null;
    if (_list!.any((x) => x.exercise?.exerciseId == e.id)) {
      toast(context, t('${e.name} is already on this day', '${e.name} est déjà dans cette journée'));
      return null;
    }
    // Weights from the other days of the plan, or from the last workout; otherwise the user sets them now.
    for (final d in plan.days) {
      for (final x in d.exercises) {
        if (x.exerciseId == e.id) return x;
      }
    }
    final last = store.progressionOf(e.id)?.currentWeightKg ?? 0;
    return editPlanExercise(
      context,
      PlanExercise(exerciseId: e.id, name: e.name, muscle: e.muscle, equipment: e.equipment, reps: plan.reps, step: e.slug?.startsWith('assisted-') == true ? -e.stepKg : e.stepKg, weights: [for (var i = 0; i < plan.sets; i++) last]),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context.read<TrainingStore>().savePlanDay(
        widget.weekday,
        [for (final i in _list!) ?i.exercise],
        [for (final (at, i) in _list!.indexed) ?i.cardio?.placed(at)],
      );
      if (mounted) context.canPop() ? context.pop() : context.go('/plan');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TrainingStore>();
    final day = store.plan?.on(widget.weekday);
    if (day == null) {
      return Scaffold(body: PageBody(back: true, title: weekdayName(widget.weekday), children: [
        if (store.board == null) LoadingOrError(error: store.error, onRetry: store.refresh)
        else EmptyNote(title: t('No session on this day', 'Pas de séance ce jour-là'), text: t('Make a new plan to change your days.', 'Refaites votre planning pour changer de jours.')),
      ]));
    }
    final list = _list ??= interleave(day.exercises, day.cardio, (c) => c.at);
    final exercises = list.where((i) => i.exercise != null).length;
    final met = {for (final e in store.exercises ?? const []) e.id: e.met};
    int kcal(_Item i) => switch (i) {
          (exercise: final e?, cardio: _) => (setKcal(met[e.exerciseId], e.reps, store.plan) * e.weights.length).round(),
          (exercise: _, cardio: final m) => cardioKcal(m!.machine, m.effort, store.plan!.bodyWeightKg),
        };

    return Scaffold(
      bottomNavigationBar: BottomActions(children: [
        Expanded(child: FilledButton(onPressed: _saving || list.isEmpty ? null : _save, child: Text(_saving ? t('One moment...', 'Un instant...') : t('Save', 'Enregistrer')))),
      ]),
      body: PageBody(
        back: true,
        subtitle: t('Every ${weekdayName(widget.weekday)}', 'Tous les ${weekdayName(widget.weekday).toLowerCase()}s'),
        title: day.name,
        children: [
          Text(t('Changes apply from the next session on. What you have done stays as it was.', "Les changements valent dès la prochaine séance. Ce qui est fait ne change pas."), style: Type.small.copyWith(color: c.ink2)),
          const SizedBox(height: 4),
          Text(t('Swipe a row left to remove it, right to edit it, and hold its dots to move it.', 'Glissez une ligne à gauche pour la retirer, à droite pour la modifier, et tenez ses points pour la déplacer.'), style: Type.small.copyWith(color: c.ink2)),
          const SizedBox(height: 14),
          SortableList(
            count: list.length,
            onMove: (from, to) => setState(() => list.insert(to, list.removeAt(from))),
            itemBuilder: (context, i) => _row(list[i], i, kcal(list[i])),
          ),
          if (list.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(t('About ${list.fold(0, (a, i) => a + kcal(i))} kcal for the session', 'Environ ${list.fold(0, (a, i) => a + kcal(i))} kcal pour la séance'), style: Type.smallStrong.copyWith(color: c.ink2))),
          OutlinedButton.icon(
            onPressed: exercises >= 20 ? null : () async {
              final e = await _pick();
              if (e != null && mounted) setState(() => list.add((exercise: e, cardio: null)));
            },
            icon: const Icon(Icons.add), label: Text(t('Add an exercise', 'Ajouter un exercice')),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: list.length - exercises >= 10 ? null : () async {
              final asked = await askCardio(context);
              if (asked != null && mounted) setState(() => list.add((exercise: null, cardio: PlanCardio(key: newId(), machine: asked.machine, effort: asked.effort, at: list.length))));
            },
            icon: const Icon(Icons.directions_run), label: Text(t('Add cardio', 'Ajouter du cardio')),
          ),
        ],
      ),
    );
  }

  Widget _row(_Item item, int i, int kcal) {
    final c = context.c, list = _list!;
    final (exercise: e, cardio: m) = item;
    final name = e?.name ?? machineOf(m!.machine).name;
    return Padding(
      key: ValueKey(e?.exerciseId ?? m!.key),
      padding: const EdgeInsets.only(bottom: 10),
      child: SwipeRow(
        key: ValueKey(e?.exerciseId ?? m!.key), radius: 14,
        right: SwipeAction.edit(context, () => _spec(i)),
        left: SwipeAction.remove(context, () => _remove(i)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 0, 12),
          child: Row(children: [
            if (e != null) ExerciseThumb(exerciseId: e.exerciseId, name: e.name, equipment: e.equipment, size: 56) else MachinePicture(slug: m!.machine, size: 56),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => _spec(i),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: Type.strong),
                  Text(e != null ? describeWeights(e.weights, e.reps, withReps: true) : describeEffort(m!.machine, m.effort), style: Type.small.copyWith(color: c.ink2)),
                  Text([?e?.stepLabel, '$kcal kcal'].join(' · '), style: Type.tiny.copyWith(color: c.ink3)),
                ]),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: t('Change $name', 'Modifier $name'), color: c.panel,
              onSelected: (v) async {
                switch (v) {
                  case 'spec': await _spec(i);
                  case 'swap': await _swap(item, i);
                  case 'up': setState(() => list.insert(i - 1, list.removeAt(i)));
                  case 'down': setState(() => list.insert(i + 1, list.removeAt(i)));
                  case 'remove': _remove(i);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'spec', child: Text(e != null ? t('Weights, sets and reps', 'Poids, séries et reps') : t('Time and settings', 'Durée et réglages'))),
                PopupMenuItem(value: 'swap', child: Text(t('Swap for another', 'Remplacer par un autre'))),
                if (i > 0) PopupMenuItem(value: 'up', child: Text(t('Move up', 'Monter'))),
                if (i < list.length - 1) PopupMenuItem(value: 'down', child: Text(t('Move down', 'Descendre'))),
                PopupMenuItem(value: 'remove', child: Text(t('Remove', 'Retirer'))),
              ],
            ),
            Grip(index: i, label: t('Move $name', 'Déplacer $name')),
          ]),
        ),
      ),
    );
  }

  void _remove(int i) {
    final item = _list![i], name = item.exercise?.name ?? machineOf(item.cardio!.machine).name;
    setState(() => _list!.removeAt(i));
    toast(context, t('$name removed', '$name : retiré'), action: SnackBarAction(label: t('Undo', 'Annuler'), onPressed: () {
      if (mounted) setState(() => _list!.insert(i.clamp(0, _list!.length), item));
    }));
  }

  Future<void> _swap(_Item item, int i) async {
    final _Item? other;
    if (item.exercise case final e?) {
      final picked = await _pick(instead: e);
      other = picked == null ? null : (exercise: picked, cardio: null);
    } else {
      final asked = await askCardio(context);
      other = asked == null ? null : (exercise: null, cardio: PlanCardio(key: newId(), machine: asked.machine, effort: asked.effort, at: i));
    }
    if (other != null && mounted) setState(() => _list![i] = other!);
  }

  Future<void> _spec(int i) async {
    final (exercise: e, cardio: m) = _list![i];
    if (m != null) {
      final asked = await askCardio(context, slug: m.machine, effort: m.effort);
      if (asked != null && mounted) setState(() => _list![i] = (exercise: null, cardio: PlanCardio(key: m.key, machine: m.machine, effort: asked.effort, at: m.at)));
    } else {
      final edited = await editPlanExercise(context, e!);
      if (edited != null && mounted) setState(() => _list![i] = (exercise: edited, cardio: null));
    }
  }
}
