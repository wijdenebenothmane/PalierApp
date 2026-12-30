import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/plan.dart';
import '../core/store.dart';
import 'cardio_widgets.dart';
import 'load_visual.dart';
import 'move_picture.dart';
import 'theme.dart';
import 'widgets.dart';

/// A stair per step of a journey, lit up to where one stands.
class Stairs extends StatelessWidget {
  const Stairs({super.key, required this.count, required this.at, this.height = 30});

  final int count, at;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
        label: t('Step ${at + 1} of $count', 'Étape ${at + 1} sur $count'),
        child: SizedBox(
          height: height,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < count; i++)
              Expanded(
                child: AnimatedContainer(
                  duration: context.still ? Duration.zero : const Duration(milliseconds: 350),
                  curve: curve,
                  height: height * (i + 1) / count,
                  margin: EdgeInsets.only(right: i == count - 1 ? 0 : 3),
                  decoration: BoxDecoration(color: i <= at ? Palette.yellow : context.c.inset, borderRadius: BorderRadius.circular(3)),
                ),
              ),
          ]),
        ),
      );
}

/// Time, sets and calories on one line.
class Facts extends StatelessWidget {
  const Facts({super.key, required this.facts, this.color});

  final List<(IconData, String)> facts;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.c.ink2;
    return Wrap(spacing: 14, runSpacing: 4, children: [
      for (final (icon, text) in facts)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: ink),
          const SizedBox(width: 5),
          Text(text, style: Type.smallStrong.copyWith(color: ink)),
        ]),
    ]);
  }
}

String minutesLabel(int minutes) => minutes < 60 ? '$minutes min' : '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
String thousands(int n) => n < 1000 ? '$n' : '${n ~/ 1000}\u00A0${(n % 1000).toString().padLeft(3, '0')}';

List<(IconData, String)> factsOf(PlanDate day) => [
      if (day.tasks > 0) (Icons.schedule, t('about ${minutesLabel(day.minutes)}', 'environ ${minutesLabel(day.minutes)}')),
      if (day.sets > 0) (Icons.check, t('${day.setsDone} of ${day.sets} sets', '${day.setsDone} séries sur ${day.sets}')),
      (Icons.local_fire_department_outlined, day.kcalBurned > 0 && day.kcalBurned != day.kcal
          ? (day.tasks > 0 ? t('${day.kcalBurned} of ${day.kcal} kcal', '${day.kcalBurned} kcal sur ${day.kcal}') : '${day.kcalBurned} kcal')
          : '${day.kcal} kcal'),
    ];

/// A session as a plate seen from the front: full when done.
class SessionDot extends StatelessWidget {
  const SessionDot({super.key, required this.status, this.size = 14});

  final SessionStatus status;
  final double size;

  static String label(SessionStatus s) => switch (s) {
        SessionStatus.done => t('done', 'faite'),
        SessionStatus.partial => t('partly done', 'faite en partie'),
        SessionStatus.missed => t('missed', 'manquée'),
        SessionStatus.today => t('today', "aujourd'hui"),
        SessionStatus.upcoming => t('to come', 'à venir'),
      };

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (fill, border) = switch (status) {
      SessionStatus.done => (c.green, c.green),
      SessionStatus.partial => (Palette.yellow, Palette.yellow),
      SessionStatus.missed => (Colors.transparent, c.red),
      SessionStatus.today => (Colors.transparent, c.blue),
      SessionStatus.upcoming => (c.ink3.withValues(alpha: 0.4), Colors.transparent),
    };
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: fill, border: Border.all(color: border, width: 2)),
      child: status == SessionStatus.done && size >= 20 ? Icon(Icons.check, size: size * 0.6, color: c.panel) : null,
    );
  }
}

/// The session of a day on a snowy tile, with the way in.
class SessionTile extends StatelessWidget {
  const SessionTile({super.key, required this.day});

  final PlanDate day;

  @override
  Widget build(BuildContext context) {
    final started = day.tasksDone > 0, done = day.status == SessionStatus.done;
    return RubberTile(
      snow: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(day.name, style: Type.title.copyWith(color: Palette.onRubber)),
        const SizedBox(height: 8),
        Facts(facts: factsOf(day), color: Palette.onRubber2),
        const SizedBox(height: 16),
        SizedBox(
          height: 64,
          child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
            for (final (exercise: e, cardio: m) in day.items)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Stack(clipBehavior: Clip.none, children: [
                  if (e != null) Opacity(opacity: e.done || e.skipped ? 0.45 : 1, child: ExerciseThumb(exerciseId: e.exerciseId, name: e.name, equipment: e.equipment, size: 64, heavier: e.raised && !e.done)),
                  if (m != null) Semantics(label: m.name, button: true, child: GestureDetector(onTap: () => context.push('/cardio/${m.machine}'), child: Opacity(opacity: m.done || m.skipped ? 0.45 : 1, child: MachinePicture(slug: m.machine, size: 64)))),
                  if (e?.done ?? m!.done) const Positioned.fill(child: IgnorePointer(child: Center(child: Icon(Icons.check_circle, color: Color(0xFF4CC98A), size: 28)))),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: day.tasks == 0 ? 0 : day.tasksDone / day.tasks, minHeight: 6, backgroundColor: const Color(0xFF3A444A), color: const Color(0xFF4CC98A), semanticsLabel: t('Done so far', 'Déjà fait')),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Palette.yellow, foregroundColor: Palette.onYellow),
          onPressed: () => context.push('/plan/${isoDate(day.date)}'),
          child: Text(done || !context.select<TrainingStore, bool>((s) => s.mine) ? t('See the session', 'Voir la séance') : started ? t('Carry on', 'Continuer la séance') : t('Start the session', 'Commencer la séance')),
        ),
      ]),
    );
  }
}

/// Weights, reps and step of one exercise. Null when closed without saving.
Future<PlanExercise?> editPlanExercise(BuildContext context, PlanExercise exercise) => showModalBottomSheet<PlanExercise>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _SpecSheet(exercise),
    );

class _SpecSheet extends StatefulWidget {
  const _SpecSheet(this.exercise);

  final PlanExercise exercise;

  @override
  State<_SpecSheet> createState() => _SpecSheetState();
}

class _SpecSheetState extends State<_SpecSheet> {
  late PlanExercise _e = widget.exercise;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final unit = _e.step == 0 ? 2.5 : _e.step.abs();
    Widget line(String label, Widget control) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [Expanded(child: Text(label, style: Type.strong)), control]),
        );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_e.name, style: Type.heading),
        const SizedBox(height: 16),
        for (final (i, w) in _e.weights.indexed)
          line(
            t('Set ${i + 1}', 'Série ${i + 1}'),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Stepper2(value: w, step: unit, unit: 'kg', label: t('Weight, set ${i + 1}', 'Poids, série ${i + 1}'), onChanged: (v) => setState(() => _e = _e.edited(weights: [..._e.weights]..[i] = v))),
              IconButton(
                tooltip: t('Remove set ${i + 1}', 'Retirer la série ${i + 1}'), visualDensity: VisualDensity.compact,
                onPressed: _e.weights.length == 1 ? null : () => setState(() => _e = _e.edited(weights: [..._e.weights]..removeAt(i))),
                icon: const Icon(Icons.remove_circle_outline, size: 18),
              ),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _e.weights.length >= 10 ? null : () => setState(() => _e = _e.edited(weights: [..._e.weights, _e.weights.last])),
            icon: const Icon(Icons.add, size: 18), label: Text(t('Add a set', 'Ajouter une série')),
          ),
        ),
        const Divider(),
        const SizedBox(height: 14),
        line(t('Reps', 'Répétitions'), Stepper2(value: _e.reps.toDouble(), step: 1, min: 1, max: 50, label: t('Reps', 'Répétitions'), onChanged: (v) => setState(() => _e = _e.edited(reps: v.round())))),
        if (!_e.bodyweight)
          line(
            _e.step < 0 ? t('Less help at each step', "Aide en moins à chaque palier") : t('Added at each step', 'Ajouté à chaque palier'),
            Stepper2(
              value: _e.step.abs(), step: 0.5, max: 50, unit: 'kg', label: t('Added at each step', 'Ajouté à chaque palier'),
              onChanged: (v) => setState(() => _e = _e.edited(step: widget.exercise.step < 0 ? -v : v)),
            ),
          ),
        if (plateMath(_e.equipment, _e.weights.last) case final plates?) Text(t('Last set. $plates', 'Dernière série. $plates'), style: Type.small.copyWith(color: c.ink2)),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => Navigator.pop(context, _e), child: Text(t('Apply', 'Appliquer'))),
      ]),
    );
  }
}

/// Buttons that stay in reach at the bottom, however long the page.
class BottomActions extends StatelessWidget {
  const BottomActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: context.c.panel,
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), child: Row(children: children)),
            ),
          ),
        ),
      );
}
