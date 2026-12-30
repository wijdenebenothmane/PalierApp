import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/cardio.dart';
import '../core/i18n.dart';
import '../core/plan.dart';
import '../core/store.dart';
import '../ui/cardio_widgets.dart';
import '../ui/load_visual.dart';
import '../ui/move_picture.dart';
import '../ui/plan_widgets.dart';
import '../ui/swipe.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// One session of the plan: every set to tick off, with the rest counted down in between.
class SessionPage extends StatefulWidget {
  const SessionPage({super.key, required this.date});

  final DateTime date;

  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  String? _error;
  DateTime? _restEnds;
  bool _loading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = context.watch<TrainingStore>();
    if (!_loading && _error == null && !store.datesKnown(widget.date, widget.date)) _load(store);
  }

  Future<void> _load(TrainingStore store) async {
    _loading = true;
    try {
      await store.loadDates(widget.date, widget.date);
      if (mounted) setState(() => _error = null);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      _loading = false;
    }
  }

  void _set(PlanDate day, PlannedExercise e, int index, PlannedSet set) {
    context.read<TrainingStore>().tick(day, e.exerciseId, [...e.sets]..[index] = set);
    final rest = context.read<TrainingStore>().plan?.restSeconds ?? 0;
    final last = day.tasksDone + 1 >= day.tasks;
    if (set.done && !e.sets[index].done) {
      HapticFeedback.mediumImpact();
      if (rest > 0 && !last && isoDate(day.date) == isoDate(today())) setState(() => _restEnds = DateTime.now().add(Duration(seconds: rest)));
      if (last) setState(() => _restEnds = null);
    }
  }

  void _all(PlanDate day, Iterable<PlannedExercise> exercises, bool done) {
    final store = context.read<TrainingStore>();
    for (final e in exercises) {
      store.tick(day, e.exerciseId, [for (final s in e.sets) s.edited(done: done)]);
    }
    setState(() => _restEnds = null);
  }

  Future<void> _edit(PlanDate day, PlannedExercise e, int index) async {
    final set = await showModalBottomSheet<PlannedSet>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _SetSheet(exercise: e, index: index),
    );
    if (set != null && mounted) _set(day, e, index, set);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TrainingStore>();
    final plan = store.plan, day = store.dates[isoDate(widget.date)];
    if (day == null) {
      final known = store.datesKnown(widget.date, widget.date);
      return Scaffold(
        body: PageBody(back: true, title: fullDay(widget.date), children: [
          if (known) ...[
            EmptyNote(title: t('Rest day', 'Jour de repos'), text: t('Nothing planned. Muscles grow while you rest.', 'Rien de prévu. Le muscle se construit au repos.')),
            if (!widget.date.isAfter(today())) CardioDay(date: widget.date),
          ]
          else LoadingOrError(error: _error, onRetry: () {
            setState(() => _error = null);
            _load(store);
          }),
        ]),
      );
    }

    final can = store.mine && day.canTick;
    final open = day.exercises.where((e) => e.planned && !e.done && !e.skipped), openCardio = day.cardio.where((m) => m.planned && !m.done && !m.skipped);
    return Scaffold(
      bottomNavigationBar: _restEnds == null ? null : _RestBar(key: ValueKey(_restEnds), ends: _restEnds!, total: plan?.restSeconds ?? 90, onEnd: () => setState(() => _restEnds = null), onMore: () => setState(() => _restEnds = _restEnds!.add(const Duration(seconds: 15)))),
      body: PageBody(
        back: true,
        subtitle: [fullDay(day.date), if (day.focus != null && plan != null) t('week ${day.week} of ${plan.weeks}', 'semaine ${day.week} sur ${plan.weeks}')].join(', '),
        title: day.name,
        actions: [
          if (day.focus != null && store.mine)
            IconButton(tooltip: t('Change the exercises', 'Modifier les exercices'), onPressed: () => context.push('/plan/day/${day.planDay}'), icon: const Icon(Icons.edit_outlined)),
        ],
        children: [
          Facts(facts: factsOf(day)),
          if (!day.canTick)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(t('Still to come: you can tick it off on the day. These weights assume you complete the sessions before it.', 'À venir : vous pourrez la valider le jour même. Ces poids supposent que les séances d\'ici là sont faites.'), style: Type.small.copyWith(color: c.ink2)),
            ),
          if (day.status == SessionStatus.done && day.focus != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: RubberTile(
                child: Row(children: [
                  const Icon(Icons.check_circle, color: Color(0xFF4CC98A), size: 40),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('Session done', 'Séance terminée'), style: Type.heading),
                    Text(t('About ${day.kcalBurned} kcal burned', 'Environ ${day.kcalBurned} kcal brûlées'), style: Type.small.copyWith(color: Palette.onRubber2)),
                  ])),
                ]),
              ),
            ),
          const SizedBox(height: 16),
          for (final (exercise: e, cardio: m) in day.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: e != null
                  ? SwipeRow(
                      key: ValueKey(e.exerciseId), radius: 14, leaves: false,
                      // To the right: all of it done. To the left: none of it.
                      right: can && e.planned && !e.done ? SwipeAction(Icons.done_all, t('All done', 'Tout valider'), c.green, () => _all(day, [e], true)) : null,
                      left: can && e.planned && e.setsDone > 0 ? SwipeAction(Icons.close, t('Untick', 'Décocher'), c.red, () => _all(day, [e], false)) : null,
                      child: _ExerciseCard(
                        exercise: e, canTick: can,
                        onSet: (i, s) => _set(day, e, i, s),
                        onEdit: (i) => _edit(day, e, i),
                        onAll: (done) => _all(day, [e], done),
                      ),
                    )
                  : _CardioCard(day: day, cardio: m!, can: can),
            ),
          if (can)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton.icon(onPressed: () => addCardio(context, date: day.date), icon: const Icon(Icons.directions_run), label: Text(t('Add cardio', 'Ajouter du cardio'))),
            ),
          if (can && (open.isNotEmpty || openCardio.isNotEmpty))
            OutlinedButton.icon(onPressed: () {
              final cardio = openCardio.toList();
              _all(day, open, true);
              for (final m in cardio) {
                tickCardio(context, day, m, true);
              }
            }, icon: const Icon(Icons.done_all), label: Text(t('Tick the whole session', 'Valider toute la séance'))),
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              [
                if (plan != null) t('Rest ${plan.restSeconds} s between sets, ${plan.repPauseSeconds} s between reps.', 'Repos : ${plan.restSeconds} s entre les séries, ${plan.repPauseSeconds} s entre les répétitions.'),
                t('Calories are an estimate, from your weight and the time under effort.', "Les calories sont une estimation, d'après votre poids et la durée de l'effort."),
              ].join(' '),
              style: Type.small.copyWith(color: c.ink3),
            ),
          ),
        ],
      ),
    );
  }
}

/// One go on a machine: ticked as asked, or touched to say what was really done.
class _CardioCard extends StatelessWidget {
  const _CardioCard({required this.day, required this.cardio, required this.can});

  final PlanDate day;
  final PlannedCardio cardio;
  final bool can;

  @override
  Widget build(BuildContext context) {
    final m = cardio, c = context.c;
    void adjust() => editCardio(context, m.entryOn(day.date));
    return SwipeRow(
      key: ValueKey(m.planCardioId ?? m.entryId), radius: 14, leaves: !m.planned,
      right: !can ? null : m.done ? SwipeAction.edit(context, adjust) : SwipeAction(Icons.check, t('Done', 'Fait'), c.green, () => tickCardio(context, day, m, true)),
      left: !m.done || !can ? null : m.planned ? SwipeAction(Icons.close, t('Untick', 'Décocher'), c.red, () => tickCardio(context, day, m, false)) : SwipeAction.delete(context, () => tickCardio(context, day, m, false)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
        child: Row(children: [
          Tooltip(message: m.name, child: InkWell(onTap: () => context.push('/cardio/${m.machine}'), child: MachinePicture(slug: m.machine, size: 60))),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: can ? adjust : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.name, style: Type.strong),
                Text(describeEffort(m.machine, m.effort), style: Type.small.copyWith(color: c.ink2)),
                Text(['${m.kcal} kcal', if (!m.planned) t('not in the plan', 'hors planning'), if (m.leftOut) t('skipped', 'non fait'), ?m.note].join(' · '), style: Type.tiny.copyWith(color: c.ink3)),
              ]),
            ),
          ),
          if (m.planned) _Tick(done: m.done, label: m.name, onTap: can ? () => tickCardio(context, day, m, !m.done) : null)
          else if (can) IconButton(tooltip: t('Delete ${m.name}', 'Supprimer ${m.name}'), onPressed: () => tickCardio(context, day, m, false), icon: Icon(Icons.delete_outline, size: 20, color: c.ink2)),
        ]),
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.exercise, required this.canTick, required this.onSet, required this.onEdit, required this.onAll});

  final PlannedExercise exercise;
  final bool canTick;
  final void Function(int index, PlannedSet set) onSet;
  final void Function(int index) onEdit;
  final ValueChanged<bool> onAll;

  @override
  Widget build(BuildContext context) {
    final e = exercise, c = context.c;
    final kcal = e.setsDone > 0 && !e.done ? '${(e.kcalPerSet * e.setsDone).round()} / ${(e.kcalPerSet * e.sets.length).round()} kcal' : '${(e.kcalPerSet * e.sets.length).round()} kcal';
    return Panel.single(
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          ExerciseThumb(exerciseId: e.exerciseId, name: e.name, equipment: e.equipment, size: 60, heavier: e.raised && !e.done),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => context.push('/exercise/${e.exerciseId}'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.name, style: Type.strong),
                Text('${e.muscle.label}, $kcal', style: Type.small.copyWith(color: c.ink2)),
                if (!e.planned) Text(t('Not in the plan', 'Hors planning'), style: Type.tiny.copyWith(color: c.ink3)),
                if (e.leftOut case final why?) Text(why, style: Type.tiny.copyWith(color: c.ink3)),
                if (e.raised) Text(t('New step: heavier than last period', 'Nouveau palier : plus dur que la période précédente'), style: Type.tiny.copyWith(color: c.heavierInk)),
              ]),
            ),
          ),
          if (canTick && e.planned)
            IconButton(
              tooltip: e.done ? t('Untick ${e.name}', 'Décocher ${e.name}') : t('Tick every set of ${e.name}', 'Valider toutes les séries : ${e.name}'),
              onPressed: () => onAll(!e.done),
              icon: Icon(e.done ? Icons.check_circle : Icons.done_all, color: e.done ? c.green : c.ink3),
            ),
        ]),
        if (e.note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(e.note!, style: Type.small.copyWith(color: c.ink2))),
        const SizedBox(height: 8),
        for (final (i, s) in e.sets.indexed)
          Row(children: [
            SizedBox(width: 30, child: Text('${i + 1}', textAlign: TextAlign.center, style: Type.smallStrong.copyWith(color: c.ink3))),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: canTick ? () => onEdit(i) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                  child: Text.rich(TextSpan(children: [
                    if (s.weightKg > 0) TextSpan(text: kg(s.weightKg), style: Type.load(19)),
                    if (s.weightKg > 0) TextSpan(text: ' kg  ×  ', style: Type.small.copyWith(color: c.ink2)),
                    TextSpan(text: '${s.reps}', style: Type.load(19)),
                    TextSpan(text: ' reps', style: Type.small.copyWith(color: c.ink2)),
                  ])),
                ),
              ),
            ),
            _Tick(done: s.done, label: t('${e.name}, set ${i + 1}', '${e.name}, série ${i + 1}'), onTap: canTick ? () => onSet(i, s.edited(done: !s.done)) : null),
          ]),
      ]),
    );
  }
}

/// Large enough for a tired thumb.
class _Tick extends StatelessWidget {
  const _Tick({required this.done, required this.label, required this.onTap});

  final bool done;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      checked: done, button: true, enabled: onTap != null, label: label, excludeSemantics: true, onTap: onTap,
      child: InkResponse(
        onTap: onTap, radius: 30,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: AnimatedContainer(
            duration: context.still ? Duration.zero : const Duration(milliseconds: 180), curve: curve,
            width: 38, height: 38,
            decoration: BoxDecoration(
              color: done ? c.green : Colors.transparent, borderRadius: BorderRadius.circular(11),
              border: Border.all(color: done ? c.green : onTap == null ? c.line : c.ink3, width: 2),
            ),
            child: done ? Icon(Icons.check, color: c.panel, size: 24) : null,
          ),
        ),
      ),
    );
  }
}

/// What was really lifted, when it is not what the plan says.
class _SetSheet extends StatefulWidget {
  const _SetSheet({required this.exercise, required this.index});

  final PlannedExercise exercise;
  final int index;

  @override
  State<_SetSheet> createState() => _SetSheetState();
}

class _SetSheetState extends State<_SetSheet> {
  late PlannedSet _set = widget.exercise.sets[widget.index];

  @override
  Widget build(BuildContext context) {
    final e = widget.exercise;
    final unit = e.step == 0 ? 2.5 : e.step.abs();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('${e.name}, set ${widget.index + 1}', '${e.name}, série ${widget.index + 1}'), style: Type.heading),
          Text(t('Enter what you really did.', 'Indiquez ce que vous avez vraiment fait.'), style: Type.small.copyWith(color: context.c.ink2)),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, children: [
            Stepper2(value: _set.weightKg, step: unit, unit: 'kg', label: t('Weight', 'Poids'), onChanged: (v) => setState(() => _set = _set.edited(weightKg: v))),
            Stepper2(value: _set.reps.toDouble(), step: 1, min: 1, max: 200, unit: 'reps', label: 'Reps', onChanged: (v) => setState(() => _set = _set.edited(reps: v.round()))),
          ]),
          if (plateMath(e.equipment, _set.weightKg) case final plates?) Padding(padding: const EdgeInsets.only(top: 10), child: Text(plates, style: Type.small.copyWith(color: context.c.ink2))),
          const SizedBox(height: 18),
          FilledButton(onPressed: () => Navigator.pop(context, _set.edited(done: true)), child: Text(t('Tick this set', 'Valider cette série'))),
          if (_set.done) TextButton(onPressed: () => Navigator.pop(context, widget.exercise.sets[widget.index].edited(done: false)), child: Text(t('Untick', 'Décocher'))),
        ]),
      ),
    );
  }
}

class _RestBar extends StatefulWidget {
  const _RestBar({super.key, required this.ends, required this.total, required this.onEnd, required this.onMore});

  final DateTime ends;
  final int total;
  final VoidCallback onEnd, onMore;

  @override
  State<_RestBar> createState() => _RestBarState();
}

class _RestBarState extends State<_RestBar> {
  late final Timer _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _beat());

  @override
  void initState() {
    super.initState();
    _timer;
  }

  void _beat() {
    if (DateTime.now().isBefore(widget.ends)) return setState(() {});
    _timer.cancel();
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
    widget.onEnd();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = (widget.ends.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, 9999);
    return Material(
      color: Palette.rubber,
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          LinearProgressIndicator(value: (left / widget.total).clamp(0, 1), minHeight: 4, backgroundColor: const Color(0xFF3A444A), color: Palette.yellow),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
            child: Row(children: [
              Text(t('Rest', 'Repos'), style: Type.strong.copyWith(color: Palette.onRubber2)),
              const SizedBox(width: 12),
              Expanded(child: Text('${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}', style: Type.load(26).copyWith(color: Palette.onRubber))),
              TextButton(style: TextButton.styleFrom(foregroundColor: Palette.onRubber), onPressed: widget.onMore, child: const Text('+15 s')),
              TextButton(style: TextButton.styleFrom(foregroundColor: Palette.yellow), onPressed: widget.onEnd, child: Text(t('Skip', 'Passer'))),
            ]),
          ),
        ]),
      ),
    );
  }
}
