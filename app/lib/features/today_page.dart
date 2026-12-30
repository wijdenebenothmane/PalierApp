import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/auth.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/plan.dart';
import '../core/store.dart';
import '../ui/load_visual.dart';
import '../ui/move_picture.dart';
import '../ui/plan_widgets.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'plan_page.dart';

class TodayPage extends StatelessWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<TrainingStore>();
    final board = store.board;
    final wide = MediaQuery.sizeOf(context).width >= 1100;

    return PageBody(
      maxWidth: wide ? 1080 : 720,
      subtitle: fullDay(board?.today ?? today()),
      title: board == null ? 'Palier' : _planHeadline(store) ?? _headline(board, store.mine),
      onRefresh: store.refresh,
      children: [
        if (store.notice case final notice?)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Panel.single(child: Row(children: [
              Expanded(child: Text(notice, style: Type.small)),
              IconButton(tooltip: t('Dismiss', 'Masquer'), icon: const Icon(Icons.close), onPressed: store.dismissNotice),
            ])),
          ),
        if (store.waiting > 0) _Banner(t('${store.waiting} workout waiting for a connection', '${store.waiting} séance en attente de connexion'))
        else if (store.error != null && board != null) _Banner(t('Offline: showing your last data', 'Hors ligne : dernières données affichées')),
        if (board == null)
          LoadingOrError(error: store.error, onRetry: store.refresh)
        else if (board.exercises.isEmpty && store.plan == null && !store.mine)
          EmptyNote(title: t('Nothing noted yet', "Rien de noté pour l'instant"), text: t('Their sessions and their plan will show here.', 'Ses séances et son planning apparaîtront ici.'))
        else if (board.exercises.isEmpty && store.plan == null)
          const _FirstSteps()
        else if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _main(context, store, board))),
            const SizedBox(width: 36),
            Expanded(flex: 2, child: Transform.translate(offset: const Offset(0, -28), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _side(context, store, board)))),
          ])
        else ...[..._main(context, store, board), ..._side(context, store, board)],
      ],
    );
  }

  String _headline(Board board, bool mine) {
    final heavier = board.due.where((p) => p.readyForMore).length;
    if (heavier == 1) return t('One exercise is ready for more weight', 'Un exercice est prêt pour plus lourd');
    if (heavier > 1) return t('$heavier exercises are ready for more weight', '$heavier exercices sont prêts pour plus lourd');
    if (board.due.isNotEmpty) return t('Time to change something', 'Il est temps de changer quelque chose');
    if (!mine && (board.exercises.isEmpty || board.building.isEmpty)) return t('Today', "Aujourd'hui");
    if (board.exercises.isEmpty) return t('Log your first workout', 'Notez votre première séance');
    if (board.building.isEmpty) return t('Ready when you are', 'Prêt quand vous le serez');
    final next = board.building.map((p) => p.dueOn).reduce((a, b) => a.isBefore(b) ? a : b);
    final days = daysBetween(board.today, next);
    return days == 1 ? t('Next step tomorrow', 'Prochain palier demain') : t('Next step in $days days', 'Prochain palier dans $days jours');
  }

  /// With a plan, today's session is what the day is about.
  String? _planHeadline(TrainingStore store) {
    final plan = store.plan;
    if (plan == null || plan.over) return null;
    if (plan.week == 0 && !store.mine) return t('The plan starts soon', 'Le planning commence bientôt');
    if (plan.week == 0) return t('Your plan starts soon', 'Votre planning commence bientôt');
    final day = store.dates[isoDate(plan.today)];
    if (day?.focus == null) return t('Rest day', 'Jour de repos');
    if (!store.mine) return day!.status == SessionStatus.done ? t('Session done', 'Séance terminée') : day.tasksDone > 0 ? t('Session under way', 'Séance en cours') : t("Today's session", 'Séance du jour');
    return switch (day!.status) {
      SessionStatus.done => t('Session done, well played', 'Séance terminée, bien joué'),
      _ => day.tasksDone > 0 ? t('Your session is under way', 'Votre séance est en cours') : t('Your session today', 'Votre séance du jour'),
    };
  }

  List<Widget> _planned(BuildContext context, TrainingStore store) {
    final plan = store.plan;
    if (plan == null || plan.over) return [if (store.mine) const Padding(padding: EdgeInsets.only(bottom: 20), child: PlanInvitation())];
    final day = store.dates[isoDate(plan.today)], next = plan.nextSession;
    return [
      if (day != null && day.focus != null) SessionTile(day: day),
      if (next != null && (day?.focus == null || day!.status == SessionStatus.done))
        Padding(
          padding: EdgeInsets.only(top: day?.focus == null ? 0 : 12),
          child: Panel(children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: Icon(Icons.event_available_outlined, color: context.c.blue),
              title: Text(t('Next: ${_nameOn(plan, next)}', 'Prochaine : ${_nameOn(plan, next)}'), style: Type.strong),
              subtitle: Text(fullDay(next.date), style: Type.small.copyWith(color: context.c.ink2)),
              trailing: Icon(Icons.chevron_right, color: context.c.ink3),
              onTap: () => context.push('/plan/${isoDate(next.date)}'),
            ),
          ]),
        ),
      const SizedBox(height: 20),
    ];
  }

  static String _nameOn(Plan plan, PlanSession s) => (s.own ? null : plan.on(s.planDay)?.name) ?? s.focus.label;

  List<Widget> _main(BuildContext context, TrainingStore store, Board board) => [
        ..._planned(context, store),
        // The weights of the plan are in its sessions.
        if (board.due.where((p) => !p.planned).toList() case final due when due.isNotEmpty) _DueDeck(due: due),
        if (board.building.isNotEmpty || board.due.any((p) => p.planned))
          Section(
            title: t('On the way', 'En cours'),
            hint: t('Each notch is a day at the same weight.', 'Chaque cran est un jour au même poids.'),
            child: _rows(context, board, [...board.due.where((p) => p.planned), ...board.building]),
          ),
        if (board.resting.isNotEmpty) Section(title: t('Not trained lately', 'Pas travaillés récemment'), child: _rows(context, board, board.resting)),
      ];

  Widget _rows(BuildContext context, Board board, List<Progression> list) => Panel(children: [
        for (final p in list) ProgressionRow(progression: p, today: board.today, onTap: () => context.push('/exercise/${p.exerciseId}')),
      ]);

  List<Widget> _side(BuildContext context, TrainingStore store, Board board) {
    final c = context.c;
    return [
      if (store.stats case final stats?) Section(title: t('This week', 'Cette semaine'), child: _WeekStrip(stats: stats, sessions: board.sessionsThisWeek)),
      if (store.stats case final stats? when stats.climbs.isNotEmpty)
        Section(
          title: t('Steps climbed', 'Paliers franchis'),
          hint: t('${stats.climbsLast30Days} in the last 30 days', '${stats.climbsLast30Days} sur les 30 derniers jours'),
          child: Panel(children: [
            for (final climb in stats.climbs.take(4))
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                title: Text(climb.name, style: Type.strong),
                subtitle: Text(ago(climb.date, board.today), style: Type.small.copyWith(color: c.ink2)),
                trailing: Text.rich(TextSpan(children: [
                  TextSpan(text: '${kg(climb.fromKg)} → ', style: Type.small.copyWith(color: c.ink2)),
                  TextSpan(text: '${kg(climb.toKg)} kg', style: Type.strong.copyWith(color: c.green)),
                ])),
                onTap: () => context.push('/exercise/${climb.exerciseId}'),
              ),
          ]),
        ),
      if (board.lastWorkout case final last?)
        Section(
          title: t('Last workout', 'Dernière séance'),
          child: Panel(children: [
            InkWell(
              onTap: () => context.push('/workout/${isoDate(last.date)}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(last.name, style: Type.strong),
                  Text('${ago(last.date, board.today)}, ${t('${last.setCount} sets', '${last.setCount} séries')}, ${tonnage(last.volumeKg)}', style: Type.small.copyWith(color: c.ink2)),
                  const SizedBox(height: 10),
                  for (final e in last.exercises)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Text(e.name, style: Type.small)),
                        const SizedBox(width: 12),
                        Expanded(child: Text(describeSets(e.sets), textAlign: TextAlign.right, style: Type.small.copyWith(color: c.ink2))),
                      ]),
                    ),
                ]),
              ),
            ),
          ]),
        ),
    ];
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(children: [
          Icon(Icons.cloud_off, size: 18, color: context.c.ink2),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: Type.small.copyWith(color: context.c.ink2))),
        ]),
      );
}

/// The exercises to move up, one rubber tile each.
class _DueDeck extends StatefulWidget {
  const _DueDeck({required this.due});

  final List<Progression> due;

  @override
  State<_DueDeck> createState() => _DueDeckState();
}

class _DueDeckState extends State<_DueDeck> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final due = widget.due;
    final index = _index.clamp(0, due.length - 1);
    final p = due[index];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GestureDetector(
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() < 200) return;
          setState(() => _index = (index + (v < 0 ? 1 : -1)).clamp(0, due.length - 1));
        },
        child: _DueTile(key: ValueKey(p.exerciseId), progression: p),
      ),
      if (due.length > 1) ...[
        const SizedBox(height: 10),
        _chips([
          for (final (i, other) in due.indexed)
            ChoiceChip(
              selected: i == index, showCheckmark: false,
              onSelected: (_) => setState(() => _index = i),
              backgroundColor: context.c.panel, selectedColor: context.c.ink, side: BorderSide.none,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              labelStyle: Type.smallStrong.copyWith(color: i == index ? context.c.floor : context.c.ink),
              label: Text(other.name),
            ),
        ]),
      ],
    ]);
  }
}

/// One scrolling row on a phone, so what follows stays in sight; wrapped where there is room.
Widget _chips(List<Widget> chips) => LayoutBuilder(
      builder: (context, box) => box.maxWidth > 520
          ? Wrap(spacing: 8, runSpacing: 8, children: chips)
          : SingleChildScrollView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, child: Row(spacing: 8, children: chips)),
    );

class _DueTile extends StatelessWidget {
  const _DueTile({super.key, required this.progression});

  final Progression progression;

  @override
  Widget build(BuildContext context) {
    final p = progression;
    final store = context.read<TrainingStore>();
    return RubberTile(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LoadStatement(progression: p),
        const SizedBox(height: 18),
        Row(children: [
          if (store.mine) Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Palette.yellow, foregroundColor: Palette.onYellow),
              onPressed: () => context.push('/log?exercise=${p.exerciseId}'),
              child: Text(t('Log it', 'Noter')),
            ),
          ),
          if (store.mine) const SizedBox(width: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Palette.onRubber, side: const BorderSide(color: Color(0xFF55626A), width: 1.5)),
            onPressed: () => context.push('/exercise/${p.exerciseId}'),
            child: Text(t('History', 'Historique')),
          ),
          if (store.mine) IconButton(
            tooltip: t('Remind me in a week', 'Me le rappeler dans une semaine'), color: Palette.onRubber2,
            icon: const Icon(Icons.snooze),
            onPressed: () async {
              try {
                await store.snooze(p.exerciseId, 7);
                if (context.mounted) {
                  toast(context, t('${p.name} will come back in a week', '${p.name} reviendra dans une semaine'),
                      action: SnackBarAction(label: t('Undo', 'Annuler'), textColor: Palette.yellow, onPressed: () => store.snooze(p.exerciseId, 0).ignore()));
                }
              } on ApiException catch (e) {
                if (context.mounted) toast(context, e.message);
              }
            },
          ),
        ]),
      ]),
    );
  }
}

/// The advice at full size: name, the next load, the picture, and why. Shared by Today and the exercise page.
class LoadStatement extends StatelessWidget {
  const LoadStatement({super.key, required this.progression, this.showName = true});

  final Progression progression;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final p = progression;
    final moves = p.nextWeightKg != p.currentWeightKg;
    final difference = p.nextWeightKg - p.currentWeightKg;
    final quiet = Type.small.copyWith(color: Palette.onRubber2);
    final plates = plateMath(p.equipment, p.nextWeightKg);
    final repsOnly = p.nextWeightKg == 0;

    return LayoutBuilder(builder: (context, box) {
      final visual = box.maxWidth < 330 ? const Size(118, 196) : box.maxWidth > 480 ? const Size(190, 236) : const Size(146, 216);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (showName) ...[
          Row(children: [
            ExerciseThumb(exerciseId: p.exerciseId, name: p.name, equipment: p.equipment, size: 64),
            const SizedBox(width: 12),
            Expanded(child: Text(p.name, style: Type.heading)),
          ]),
          const SizedBox(height: 12),
        ],
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(moves ? t('From ${kg(p.currentWeightKg)} kg to', 'De ${kg(p.currentWeightKg)} kg à') : repsOnly ? t('Aim for', 'Visez') : t('Stay at', 'Restez à'), style: quiet),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text(repsOnly ? '${p.targetRepsMin}' : kg(p.nextWeightKg), style: Type.load(68).copyWith(color: Palette.onRubber)),
                  const SizedBox(width: 6),
                  Text(repsOnly ? 'reps' : 'kg', style: Type.load(20).copyWith(color: Palette.onRubber2)),
                ]),
              ),
              if (moves) ...[
                const SizedBox(height: 6),
                Text('${difference > 0 ? '+' : '−'}${kg(difference.abs())} kg', style: Type.load(17).copyWith(color: difference > 0 ? Palette.yellow : const Color(0xFFFF8A85))),
              ],
              const SizedBox(height: 12),
              if (!repsOnly) Text(t('${p.sets} sets of ${p.targetReps}', '${p.sets} séries de ${p.targetReps}'), style: Type.strong),
              if (plates != null) Text(plates, style: quiet),
              if (p.note != null) Text(p.note!, style: quiet),
            ]),
          ),
          const SizedBox(width: 12),
          LoadVisual(progression: p, size: visual),
        ]),
        const SizedBox(height: 14),
        Text(p.reason, style: Type.small.copyWith(color: Palette.onRubber)),
      ]);
    });
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.stats, required this.sessions});

  final Stats stats;
  final int sessions;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final now = stats.today;
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final goal = stats.weeklySessionsGoal;
    return Panel.single(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(child: Builder(builder: (context) {
              final day = DateTime(monday.year, monday.month, monday.day + i);
              final trained = stats.days.containsKey(day), isToday = day == now;
              return Semantics(
                label: '${fullDay(day)}${trained ? t(', trained', ', entraîné') : ''}',
                excludeSemantics: true,
                child: Column(children: [
                  Text(weekdayLetter(day), style: Type.tiny.copyWith(color: isToday ? c.ink : c.ink3)),
                  const SizedBox(height: 6),
                  // A plate seen from the front.
                  Container(
                    width: 30, height: 30,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: trained ? c.blue : c.inset, border: isToday && !trained ? Border.all(color: c.ink3, width: 2) : null),
                    child: trained ? Center(child: Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, color: c.panel))) : null,
                  ),
                ]),
              );
            })),
        ]),
        const SizedBox(height: 14),
        Text(
          sessions >= goal ? t('Goal reached: $sessions of $goal sessions', 'Objectif atteint : $sessions séances sur $goal') : t('$sessions of $goal sessions', '$sessions séances sur $goal'),
          style: Type.smallStrong,
        ),
        if (stats.streakWeeks > 1) Text(t('${stats.streakWeeks} weeks in a row at your goal', '${stats.streakWeeks} semaines de suite à votre objectif'), style: Type.small.copyWith(color: c.ink2)),
      ]),
    );
  }
}

/// Nothing logged yet: say what will happen, and offer the two ways in.
class _FirstSteps extends StatelessWidget {
  const _FirstSteps();

  @override
  Widget build(BuildContext context) {
    final days = context.watch<Auth>().user?.reviewDays ?? 14;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const PlanInvitation(),
      const SizedBox(height: 14),
      RubberTile(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('Type or say what you lifted', 'Écrivez ou dites ce que vous avez soulevé'), style: Type.heading),
          const SizedBox(height: 10),
          Text(t('"Lat pulldown 60kg, 10 reps, 3 sets. Face pull 10kg."', '« Tirage vertical 60kg, 10 reps, 3 séries. Face pull 10kg. »'), style: Type.body.copyWith(color: Palette.yellow)),
          const SizedBox(height: 10),
          Text(
              t('Palier keeps the weight, sets and reps of every exercise. After $days days at the same weight, or as soon as your reps have earned it, it tells you what to load next.',
                  'Palier retient le poids, les séries et les reps de chaque exercice. Après $days jours au même poids, ou dès que vos reps le méritent, il vous dit quoi charger ensuite.'),
              style: Type.small.copyWith(color: Palette.onRubber2)),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Palette.yellow, foregroundColor: Palette.onYellow),
            onPressed: () => context.push('/log'),
            child: Text(t('Log a workout', 'Noter une séance')),
          ),
        ]),
      ),
      Section(
        title: t('Or just tell Claude', 'Ou dites-le à Claude'),
        child: Panel.single(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('Connect Claude once, then dictate your workout to it on your phone. It lands here by itself.', 'Connectez Claude une fois, puis dictez-lui votre séance sur votre téléphone. Elle arrive ici toute seule.'), style: Type.body.copyWith(color: context.c.ink2)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () => context.push('/profile/claude'), child: Text(t('Connect Claude', 'Connecter Claude'))),
          ]),
        ),
      ),
    ]);
  }
}
