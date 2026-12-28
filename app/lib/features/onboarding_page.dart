import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/plan.dart';
import '../core/store.dart';
import '../moves/moves.dart';
import '../ui/cast_picker.dart';
import '../ui/load_visual.dart';
import '../ui/move_picture.dart';
import '../ui/on_screen.dart';
import '../ui/plan_widgets.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// The questions that lead to a training plan. Right after signing up, or later to make another one.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, this.welcome = false});

  /// The account was created a moment ago.
  final bool welcome;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

enum _Step { routine, days, effort, gym, you, pace, weights, ready }

class _OnboardingPageState extends State<OnboardingPage> {
  PlanAnswers? _answers;
  _Step _step = _Step.routine;
  bool _busy = false, _ticked = false;
  PlanDraft? _draft;
  Map<int, List<PlanExercise>> _exercises = {};

  /// Weights set by hand, kept when an earlier answer changes.
  final _own = <String, PlanExercise>{};

  PlanAnswers get _a => _answers!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = context.watch<TrainingStore>();
    if (store.board == null) return;
    if (_answers == null) {
      final plan = store.plan;
      _answers = plan == null ? PlanAnswers() : PlanAnswers.from(plan);
      _ticked = plan != null;
    }
    if (!_ticked && store.exercises != null) {
      _ticked = true;
      _a.exerciseIds = {for (final e in store.exercises!) if (e.custom || e.timesDone > 0 || PlanAnswers.favourites.contains(e.slug)) e.id};
    }
  }

  /// Why one cannot go on yet, or null.
  String? get _missing => switch (_step) {
        _Step.routine => _a.routine == null ? t('Choose one', 'Choisissez-en une') : null,
        _Step.days => _a.weekdays.isEmpty
            ? t('Choose at least one day', 'Choisissez au moins un jour')
            : _a.days.any((d) => d.muscles.isEmpty) ? t('Choose the muscles of each day', 'Choisissez les muscles de chaque jour') : null,
        _Step.gym => switch (_emptyDay) {
            final day? => t('Nothing chosen for ${weekdayName(day)}', 'Rien de choisi pour ${weekdayName(day).toLowerCase()}'),
            _ => null,
          },
        _ => null,
      };

  int? get _emptyDay {
    final all = context.read<TrainingStore>().exercises ?? const <Exercise>[];
    final covered = {for (final e in all) if (_a.exerciseIds.contains(e.id)) e.muscle};
    return _a.days.where((d) => !d.muscles.any(covered.contains)).firstOrNull?.weekday;
  }

  Future<void> _next() async {
    final store = context.read<TrainingStore>();
    if (_step == _Step.ready) return _create(store);
    if (_step == _Step.pace) {
      setState(() => _busy = true);
      try {
        final draft = await store.draftPlan(_a.toJson(all: store.exercises ?? const []));
        if (!mounted) return;
        _draft = draft;
        _exercises = {
          for (final d in draft.days)
            d.weekday: [for (final e in d.exercises) switch (_own[e.exerciseId]) { final own? when own.weights.length == e.weights.length && own.reps == e.reps => own, _ => e }],
        };
      } on ApiException catch (e) {
        if (mounted) toast(context, e.message);
        return;
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    setState(() => _step = _Step.values[_step.index + 1]);
  }

  Future<void> _create(TrainingStore store) async {
    setState(() => _busy = true);
    try {
      await store.createPlan(_a.toJson(all: store.exercises ?? const [], exercises: _exercises));
      if (mounted) context.go('/plan');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _back() {
    if (_step == _Step.routine) return _leave();
    setState(() => _step = _Step.values[_step.index - 1]);
  }

  void _leave() => context.canPop() ? context.pop() : context.go('/');

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TrainingStore>();
    if (_answers == null) return Scaffold(body: PageBody(back: true, title: t('Your plan', 'Votre planning'), children: [LoadingOrError(error: store.error, onRetry: store.refresh)]));

    final missing = _missing;
    final (title, text) = switch (_step) {
      _Step.routine => (t('What does your week look like?', "À quoi ressemble votre semaine ?"), t('Choose how you share out your muscles.', 'Choisissez comment vous répartissez vos muscles.')),
      _Step.days => (t('Which days do you train?', "Quels jours vous entraînez-vous ?"), t('The sessions follow one another in order. Tap a session to change its muscles.', "Les séances s'enchaînent dans l'ordre. Touchez une séance pour changer ses muscles.")),
      _Step.effort => (t('Sets, reps and rest', 'Séries, reps et repos'), t('The same for every exercise to begin with. You can change each one later.', 'Les mêmes pour tous les exercices au départ. Chacun se modifie ensuite.')),
      _Step.gym => (t('What does your gym have?', 'Que trouve-t-on dans votre salle ?'), t('Tick the machines and exercises you have and like. Palier shares them out over your sessions, about six in each.', 'Cochez les machines et exercices disponibles qui vous plaisent. Palier les répartit sur vos séances, environ six par séance.')),
      _Step.you => (t('About you', 'Parlons de vous'), t('To estimate your calories and suggest weights to start with.', 'Pour estimer vos calories et proposer des poids de départ.')),
      _Step.pace => (t('How fast do you go up?', 'À quel rythme montez-vous ?'), t('At the end of each period, every set gets heavier.', 'À la fin de chaque période, chaque série devient plus lourde.')),
      _Step.weights => (t('Your starting weights', 'Vos poids de départ'), t('Set what you lift today. If in doubt, start light.', "Réglez ce que vous soulevez aujourd'hui. Dans le doute, partez léger.")),
      _Step.ready => (t('Your plan is ready', 'Votre planning est prêt'), t('Everything can still be changed once it has started.', 'Tout reste modifiable une fois lancé.')),
    };

    return PopScope(
      canPop: _step == _Step.routine,
      onPopInvokedWithResult: (popped, _) => popped ? null : _back(),
      child: Scaffold(
        bottomNavigationBar: BottomActions(children: [
          if (_step != _Step.routine) ...[
            OutlinedButton(onPressed: _busy ? null : _back, child: Text(t('Back', 'Retour'))),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: FilledButton(
              onPressed: _busy || missing != null ? null : _next,
              child: Text(_busy ? t('One moment...', 'Un instant...') : missing ?? (_step == _Step.ready ? t('Start my plan', 'Lancer mon planning') : t('Continue', 'Continuer'))),
            ),
          ),
        ]),
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(child: Stairs(count: _Step.values.length, at: _step.index)),
                    const SizedBox(width: 8),
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: c.ink2),
                      onPressed: _busy ? null : _leave,
                      child: Text(widget.welcome ? t('Later', 'Plus tard') : t('Close', 'Fermer')),
                    ),
                  ]),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                // Each question starts at the top.
                key: ValueKey(_step),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Semantics(header: true, child: Text(title, style: Type.title)),
                      const SizedBox(height: 6),
                      Text(text, style: Type.body.copyWith(color: c.ink2)),
                      const SizedBox(height: 20),
                      ...switch (_step) {
                        _Step.routine => _routine(),
                        _Step.days => _days(),
                        _Step.effort => _effort(),
                        _Step.gym => _gym(store),
                        _Step.you => _you(),
                        _Step.pace => _pace(),
                        _Step.weights => _weights(),
                        _Step.ready => _ready(),
                      },
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // ── The week ─────────────────────────────────────────────────────────────

  List<Widget> _routine() => [
        for (final r in Routine.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Choice(
              on: _a.routine == r,
              onTap: () => setState(() => _a.choose(r)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.label, style: Type.heading),
                const SizedBox(height: 2),
                Text(r.hint, style: Type.small.copyWith(color: context.c.ink2)),
              ]),
            ),
          ),
      ];

  List<Widget> _days() {
    final c = context.c;
    return [
      Row(children: [
        for (var d = 1; d <= 7; d++)
          Expanded(
            child: Semantics(
              button: true, selected: _a.weekdays.contains(d), label: weekdayName(d), excludeSemantics: true,
              onTap: () => _toggleDay(d),
              child: InkResponse(
                onTap: () => _toggleDay(d), radius: 30,
                child: Center(
                  child: AnimatedContainer(
                    duration: context.still ? Duration.zero : const Duration(milliseconds: 180),
                    width: 42, height: 42, alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: _a.weekdays.contains(d) ? c.blue : c.panel),
                    child: Text(weekdayName(d)[0], style: Type.strong.copyWith(color: _a.weekdays.contains(d) ? c.onBlue : c.ink2)),
                  ),
                ),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 18),
      if (_a.days.isNotEmpty)
        Panel(children: [
          for (final d in _a.days)
            InkWell(
              onTap: () => _muscles(d.weekday, d.muscles),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(children: [
                  SizedBox(width: 88, child: Text(weekdayName(d.weekday), style: Type.small.copyWith(color: c.ink2))),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.focus.label, style: Type.strong),
                    Text(d.muscles.isEmpty ? t('Tap to choose the muscles', 'Touchez pour choisir les muscles') : musclesLabel(d.muscles), style: Type.small.copyWith(color: d.muscles.isEmpty ? c.heavierInk : c.ink2)),
                  ])),
                  Icon(Icons.edit_outlined, size: 20, color: c.ink3),
                ]),
              ),
            ),
        ]),
      const SizedBox(height: 12),
      Text(t('${_a.weekdays.length} sessions a week', '${_a.weekdays.length} séances par semaine'), style: Type.smallStrong.copyWith(color: c.ink2)),
    ];
  }

  void _toggleDay(int d) => setState(() => _a.weekdays.contains(d) ? _a.weekdays.remove(d) : _a.weekdays.add(d));

  Future<void> _muscles(int weekday, List<Muscle> now) async {
    final picked = [...now];
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(t('Muscles on ${weekdayName(weekday)}', 'Muscles du ${weekdayName(weekday).toLowerCase()}'), style: Type.heading),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in Muscle.values)
                  if (m != Muscle.cardio)
                    _Chip(label: m.label, on: picked.contains(m), onTap: () => set(() => picked.contains(m) ? picked.remove(m) : picked.add(m))),
              ]),
              const SizedBox(height: 18),
              FilledButton(onPressed: picked.isEmpty ? null : () => Navigator.pop(context, true), child: Text(t('Apply', 'Appliquer'))),
            ]),
          ),
        ),
      ),
    );
    if (ok == true && mounted) setState(() => _a.ownDays[weekday] = (focus: PlanFocus.custom, muscles: picked));
  }

  // ── Sets, reps, rest ─────────────────────────────────────────────────────

  List<Widget> _effort() {
    final c = context.c;
    Widget line(String title, String? hint, Widget control) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Type.strong),
              if (hint != null) Text(hint, style: Type.small.copyWith(color: c.ink2)),
            ])),
            const SizedBox(width: 10),
            control,
          ]),
        );
    return [
      Panel(children: [
        line(t('Sets', 'Séries'), t('per exercise', 'par exercice'), Stepper2(value: _a.sets.toDouble(), step: 1, min: 1, max: 10, label: t('Sets', 'Séries'), onChanged: (v) => setState(() => _a.sets = v.round()))),
        line(t('Reps', 'Répétitions'), t('per set', 'par série'), Stepper2(value: _a.reps.toDouble(), step: 1, min: 1, max: 50, label: t('Reps', 'Répétitions'), onChanged: (v) => setState(() => _a.reps = v.round()))),
        line(t('Rest between sets', 'Repos entre les séries'), null, Stepper2(value: _a.restSeconds.toDouble(), step: 15, max: 600, unit: 's', label: t('Rest between sets', 'Repos entre les séries'), onChanged: (v) => setState(() => _a.restSeconds = v.round()))),
        line(t('Rest between reps', 'Repos entre les répétitions'), t('0 to do them in a row', '0 pour les enchaîner'), Stepper2(value: _a.repPauseSeconds.toDouble(), step: 1, max: 30, unit: 's', label: t('Rest between reps', 'Repos entre les répétitions'), onChanged: (v) => setState(() => _a.repPauseSeconds = v.round()))),
      ]),
      const SizedBox(height: 22),
      Text(t('Weight from one set to the next', "Le poids d'une série à l'autre"), style: Type.heading),
      const SizedBox(height: 10),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final ramp in const [true, false]) ...[
          if (!ramp) const SizedBox(width: 10),
          Expanded(
            child: _Choice(
              on: _a.ramp == ramp, onTap: () => setState(() => _a.ramp = ramp),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _SetBars(sets: _a.sets, ramp: ramp),
                const SizedBox(height: 10),
                Text(ramp ? t('Heavier each set', 'De plus en plus lourd') : t('Same weight', 'Même poids'), style: Type.strong),
                Text(ramp ? '8 · 10 · 12 kg' : '12 · 12 · 12 kg', style: Type.small.copyWith(color: c.ink2)),
              ]),
            ),
          ),
        ],
      ]),
    ];
  }

  // ── The gym ──────────────────────────────────────────────────────────────

  List<Widget> _gym(TrainingStore store) {
    final c = context.c;
    final all = store.exercises ?? const <Exercise>[];
    int rank(Exercise e) => e.custom ? -1 : PlanAnswers.favourites.contains(e.slug) ? PlanAnswers.favourites.indexOf(e.slug!) : 1000;
    return [
      for (final m in _a.muscles)
        Builder(builder: (context) {
          final list = [for (final e in all) if (e.muscle == m) e]..sort((a, b) => rank(a) != rank(b) ? rank(a).compareTo(rank(b)) : a.name.compareTo(b.name));
          final chosen = list.where((e) => _a.exerciseIds.contains(e.id)).length;
          return Padding(
            padding: const EdgeInsets.only(bottom: 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(m.label, style: Type.heading)),
                Text(chosen == 0 ? t('none', 'aucun') : t('$chosen chosen', '$chosen choisi${chosen > 1 ? 's' : ''}'), style: Type.smallStrong.copyWith(color: chosen == 0 ? c.heavierInk : c.ink2)),
              ]),
              const SizedBox(height: 10),
              LayoutBuilder(builder: (context, box) {
                final columns = (box.maxWidth / 125).floor().clamp(2, 6);
                final width = (box.maxWidth - (columns - 1) * 8) / columns;
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in list)
                    SizedBox(width: width, child: _GymCard(exercise: e, on: _a.exerciseIds.contains(e.id), onTap: () => setState(() => _a.exerciseIds.contains(e.id) ? _a.exerciseIds.remove(e.id) : _a.exerciseIds.add(e.id)))),
                ]);
              }),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: () => _addMachine(m), icon: const Icon(Icons.add, size: 18), label: Text(t('Add a machine: ${m.label.toLowerCase()}', 'Ajouter une machine : ${m.label.toLowerCase()}'))),
              ),
            ]),
          );
        }),
    ];
  }

  Future<void> _addMachine(Muscle muscle) async {
    final name = TextEditingController();
    var equipment = Equipment.machine;
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: Text(t('Add a machine or an exercise', 'Ajouter une machine ou un exercice')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: name, autofocus: true, maxLength: 80, decoration: InputDecoration(labelText: t('Name', 'Nom'), counterText: '')),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final e in Equipment.values) _Chip(label: e.label, on: equipment == e, onTap: () => set(() => equipment = e))]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Cancel', 'Annuler'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('Add', 'Ajouter'))),
          ],
        ),
      ),
    );
    if (go != true || name.text.trim().isEmpty || !mounted) return;
    try {
      final added = await context.read<TrainingStore>().addExercise(name.text.trim(), muscle, equipment);
      if (mounted) setState(() => _a.exerciseIds.add(added.id));
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  // ── The person, the pace ─────────────────────────────────────────────────

  List<Widget> _you() => [
        Panel.single(
          child: Row(children: [
            Expanded(child: Text(t('Body weight', 'Poids du corps'), style: Type.strong)),
            Stepper2(value: _a.bodyWeightKg, step: 1, min: 30, max: 300, unit: 'kg', label: t('Body weight', 'Poids du corps'), onChanged: (v) => setState(() => _a.bodyWeightKg = v)),
          ]),
        ),
        const SizedBox(height: 22),
        Text(t('Who shows you the exercises?', 'Qui vous montre les exercices ?'), style: Type.heading),
        const SizedBox(height: 6),
        const CastPicker(),
        const SizedBox(height: 22),
        Text(t('Your level', 'Votre niveau'), style: Type.heading),
        const SizedBox(height: 10),
        for (final l in TrainingLevel.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Choice(
              on: _a.level == l, onTap: () => setState(() => _a.level = l),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.label, style: Type.strong),
                Text(switch (l) {
                  TrainingLevel.beginner => t('Less than a year of training', "Moins d'un an d'entraînement"),
                  TrainingLevel.intermediate => t('One to three years', 'Un à trois ans'),
                  TrainingLevel.advanced => t('More than three years', 'Plus de trois ans'),
                }, style: Type.small.copyWith(color: context.c.ink2)),
              ]),
            ),
          ),
      ];

  List<Widget> _pace() {
    final steps = (_a.weeks / _a.stepWeeks).ceil();
    return [
      RubberTile(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(height: 120, child: CustomPaint(painter: _ClimbPainter(steps: steps))),
          const SizedBox(height: 14),
          Text(t('$steps steps in ${_length(_a.weeks)}', '$steps paliers en ${_length(_a.weeks)}'), style: Type.heading),
          Text(t('For example 8 · 10 · 12 kg, then 10 · 12 · 14 kg after ${_a.stepWeeks} weeks.', 'Par exemple 8 · 10 · 12 kg, puis 10 · 12 · 14 kg après ${_a.stepWeeks} semaines.'), style: Type.small.copyWith(color: Palette.onRubber2)),
        ]),
      ),
      const SizedBox(height: 22),
      Text(t('More weight every', 'Plus lourd toutes les'), style: Type.heading),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final w in {2, 3, 4, 6, _a.stepWeeks}.toList()..sort()) _Chip(label: w == 4 ? t('4 weeks (advised)', '4 semaines (conseillé)') : t('$w weeks', '$w semaines'), on: _a.stepWeeks == w, onTap: () => setState(() => _a.stepWeeks = w)),
      ]),
      const SizedBox(height: 22),
      Text(t('Length of the plan', 'Durée du planning'), style: Type.heading),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final w in {12, 26, 52, _a.weeks}.toList()..sort()) _Chip(label: _length(w), on: _a.weeks == w, onTap: () => setState(() => _a.weeks = w)),
      ]),
      const SizedBox(height: 18),
      Text(
        t('A step is earned by completing the exercise at least every other time during the period. Otherwise the weight stays, and you try again. Weights never go past twice where they began.',
            "Un palier se gagne en validant l'exercice au moins une fois sur deux pendant la période. Sinon le poids reste, et on recommence. Les poids ne dépassent jamais le double du départ."),
        style: Type.small.copyWith(color: context.c.ink2),
      ),
    ];
  }

  static String _length(int weeks) => switch (weeks) {
        12 => t('3 months', '3 mois'),
        26 => t('6 months', '6 mois'),
        52 => t('1 year', '1 an'),
        _ => t('$weeks weeks', '$weeks semaines'),
      };

  // ── The weights, and off we go ───────────────────────────────────────────

  void _change(PlanExercise e) => setState(() {
        _own[e.exerciseId] = e;
        // One exercise has the same weights on all its days.
        _exercises = {for (final d in _exercises.entries) d.key: [for (final x in d.value) x.exerciseId == e.exerciseId ? e : x]};
      });

  List<Widget> _weights() {
    final c = context.c;
    final seen = <String>{};
    return [
      for (final d in _draft!.days) ...[
        if (_exercises[d.weekday]!.any((e) => !seen.contains(e.exerciseId))) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('${weekdayName(d.weekday)}, ${d.name}', style: Type.heading)),
        for (final e in _exercises[d.weekday]!)
          if (seen.add(e.exerciseId))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel.single(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    ExerciseThumb(exerciseId: e.exerciseId, name: e.name, equipment: e.equipment, size: 56),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.name, style: Type.strong),
                      Text(describeWeights(e.weights, e.reps), style: Type.smallStrong.copyWith(color: c.blue)),
                      Text(e.stepLabel, style: Type.tiny.copyWith(color: c.ink3)),
                    ])),
                    IconButton(
                      tooltip: t('Set by set: ${e.name}', 'Série par série : ${e.name}'), icon: const Icon(Icons.tune), color: c.ink2,
                      onPressed: () async {
                        final edited = await editPlanExercise(context, e);
                        if (edited != null && mounted) _change(edited);
                      },
                    ),
                  ]),
                  if (!e.bodyweight)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        Expanded(child: Text(t('Last set', 'Dernière série'), style: Type.small.copyWith(color: c.ink2))),
                        Stepper2(
                          value: e.weights.last, step: e.step == 0 ? 2.5 : e.step.abs(), unit: 'kg', label: t('Last set of ${e.name}', 'Dernière série : ${e.name}'),
                          onChanged: (v) => _change(e.shifted(v - e.weights.last)),
                        ),
                      ]),
                    ),
                ]),
              ),
            ),
        const SizedBox(height: 12),
      ],
    ];
  }

  List<Widget> _ready() {
    final c = context.c;
    final draft = _draft!;
    return [
      RubberTile(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text('${draft.sessions}', style: Type.load(64).copyWith(color: Palette.yellow)),
              const SizedBox(width: 8),
              Text(t('sessions', 'séances'), style: Type.load(20).copyWith(color: Palette.onRubber2)),
            ]),
          ),
          const SizedBox(height: 8),
          Text(t('over ${_length(_a.weeks)}, ${_a.weekdays.length} a week', 'sur ${_length(_a.weeks)}, ${_a.weekdays.length} par semaine'), style: Type.strong),
          Text(t('About ${thousands(draft.kcalPerWeek)} kcal burned each week', 'Environ ${thousands(draft.kcalPerWeek)} kcal brûlées chaque semaine'), style: Type.small.copyWith(color: Palette.onRubber2)),
        ]),
      ),
      const SizedBox(height: 18),
      Text(t('Start', 'Début'), style: Type.heading),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        _Chip(label: t('Today', "Aujourd'hui"), on: !_a.startNextMonday, onTap: () => setState(() => _a.startNextMonday = false)),
        _Chip(label: t('Next Monday', 'Lundi prochain'), on: _a.startNextMonday, onTap: () => setState(() => _a.startNextMonday = true)),
      ]),
      const SizedBox(height: 18),
      for (final d in draft.days)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel.single(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${weekdayName(d.weekday)}, ${d.name}', style: Type.strong),
              const SizedBox(height: 3),
              Facts(facts: [(Icons.schedule, t('about ${minutesLabel(d.minutes)}', 'environ ${minutesLabel(d.minutes)}')), (Icons.local_fire_department_outlined, '${d.kcal} kcal')]),
              const SizedBox(height: 8),
              for (final e in _exercises[d.weekday]!)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Text(e.name, style: Type.small)),
                    const SizedBox(width: 10),
                    Text(describeWeights(e.weights, e.reps), style: Type.small.copyWith(color: c.ink2)),
                  ]),
                ),
            ]),
          ),
        ),
      if (context.read<TrainingStore>().plan != null)
        Remark.assumed(t('This plan takes the place of the one you have. Workouts already done stay in the journal.', 'Ce planning remplace celui que vous avez. Les séances déjà faites restent dans le journal.'), context: context),
    ];
  }
}

/// One answer out of several, as a card.
class _Choice extends StatelessWidget {
  const _Choice({required this.on, required this.onTap, required this.child});

  final bool on;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      selected: on, button: true,
      child: Material(
        color: c.panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: on ? c.blue : Colors.transparent, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(16), child: child)),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ChoiceChip(
      selected: on, showCheckmark: false, onSelected: (_) => onTap(), label: Text(label),
      backgroundColor: c.inset, selectedColor: c.blue, side: BorderSide.none, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: Type.smallStrong.copyWith(color: on ? c.onBlue : c.ink),
    );
  }
}

/// A machine or an exercise the gym may have.
class _GymCard extends StatelessWidget {
  const _GymCard({required this.exercise, required this.on, required this.onTap});

  final Exercise exercise;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = exercise, c = context.c;
    return Semantics(
      button: true, checked: on, label: e.name, excludeSemantics: true, onTap: onTap,
      child: Material(
        color: c.panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: on ? c.blue : Colors.transparent, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Stack(children: [
              AspectRatio(
                aspectRatio: 1.15,
                child: ColoredBox(
                  color: Palette.rubber,
                  child: moves.containsKey(e.slug)
                      ? Opacity(opacity: on ? 1 : 0.55, child: OnScreen(lazy: true, child: MovePicture(slug: e.slug!)))
                      : Center(child: LoadGlyph(equipment: e.equipment, size: 44)),
                ),
              ),
              if (on)
                Positioned(
                  right: 6, top: 6,
                  child: Container(width: 24, height: 24, decoration: BoxDecoration(shape: BoxShape.circle, color: c.blue), child: Icon(Icons.check, size: 16, color: c.onBlue)),
                ),
            ]),
            SizedBox(
              height: 50,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Align(alignment: Alignment.centerLeft, child: Text(e.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: Type.tiny.copyWith(fontSize: 13, height: 1.2))),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The sets as plates of growing or equal height.
class _SetBars extends StatelessWidget {
  const _SetBars({required this.sets, required this.ramp});

  final int sets;
  final bool ramp;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < sets; i++)
            Flexible(
              child: AnimatedContainer(
                duration: context.still ? Duration.zero : const Duration(milliseconds: 250),
                constraints: const BoxConstraints(maxWidth: 18),
                height: ramp ? 44 * (0.45 + 0.55 * (i + 1) / sets) : 40,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(color: context.c.blue, borderRadius: BorderRadius.circular(3)),
              ),
            ),
        ]),
      );
}

/// The whole plan as a staircase.
class _ClimbPainter extends CustomPainter {
  _ClimbPainter({required this.steps});

  final int steps;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width / steps, gap = steps > 20 ? 2.0 : 3.0;
    for (var i = 0; i < steps; i++) {
      final height = size.height * (0.14 + 0.86 * (i + 1) / steps);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(i * width, size.height - height, width - gap, height), const Radius.circular(3)),
        Paint()..color = Color.lerp(const Color(0xFF55626A), Palette.yellow, steps == 1 ? 1 : i / (steps - 1))!,
      );
    }
  }

  @override
  bool shouldRepaint(_ClimbPainter old) => old.steps != steps;
}
