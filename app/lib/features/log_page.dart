import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../ui/load_visual.dart';
import '../ui/cardio_widgets.dart';
import '../ui/move_picture.dart';
import '../ui/swipe.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'exercise_picker.dart';

/// One exercise being logged, before it is saved.
class _Draft {
  _Draft({required this.said, required this.id, required this.name, required this.equipment, required this.step, required this.sets, this.isNew = false, this.similar = const [], this.assumptions = const [], this.warnings = const [], this.suggestedReps});

  factory _Draft.from(LoggedExercise e) => _Draft(
        said: e.said, id: e.isNew ? null : e.exercise.id, name: e.exercise.name, equipment: e.exercise.equipment, step: e.exercise.stepKg,
        sets: e.sets, isNew: e.isNew, similar: e.similar, assumptions: e.assumptions, warnings: e.warnings, suggestedReps: e.suggestedReps);

  final String said;
  String? id;
  String name;
  Equipment equipment;
  double step;
  bool isNew;
  List<({String id, String name})> similar;
  List<SetEntry> sets;
  List<String> assumptions, warnings;
  int? suggestedReps;

  Json toItem() => {
        'name': said.isEmpty ? name : said,
        'exerciseId': ?id,
        'sets': [for (final s in sets) {...s.toJson(), 'count': 1}],
      };
}

class LogPage extends StatefulWidget {
  const LogPage({super.key, this.startWith, this.on});

  /// Exercise id to begin with, from "Log it".
  final String? startWith;

  /// The day to begin with, from the journal.
  final DateTime? on;

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _speech = SpeechToText();
  final _drafts = <_Draft>[];
  late DateTime _date = switch (widget.on) { final d? when !d.isAfter(today()) => d, _ => today() };
  bool _reading = false, _saving = false, _listening = false;
  String? _error;
  List<LoggedExercise>? _result;

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Opened from a link, the board may still be loading.
    final store = context.watch<TrainingStore>();
    if (_started || store.board == null) return;
    _started = true;
    if (store.progressionOf(widget.startWith ?? '') case final p?) _addPlanned(p);
  }

  @override
  void dispose() {
    _speech.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _addPlanned(Progression p) => _drafts.add(_Draft(
        said: '', id: p.exerciseId, name: p.name, equipment: p.equipment, step: p.stepKg,
        sets: [for (var i = 0; i < p.sets; i++) SetEntry(weightKg: p.nextWeightKg, reps: p.action == Advice.addReps ? p.targetRepsMin : p.expectedReps)],
      ));

  Future<void> _listen() async {
    if (_listening) return _speech.stop();
    final ready = await _speech.initialize(
      onStatus: (s) {
        if (!mounted || s == SpeechToText.listeningStatus) return;
        final wasListening = _listening;
        setState(() => _listening = false);
        if (wasListening && s == SpeechToText.doneStatus && _text.text.trim().isNotEmpty) _read();
      },
      onError: (_) => mounted ? setState(() => _listening = false) : null,
    );
    if (!mounted) return;
    if (!ready) {
      setState(() => _error = t('The microphone is not available here. Type instead, or dictate to Claude.', "Le micro n'est pas disponible ici. Écrivez, ou dictez à Claude."));
      return;
    }
    setState(() {
      _listening = true;
      _error = null;
    });
    await _speech.listen(
      onResult: (r) => setState(() => _text.text = r.recognizedWords),
      listenOptions: SpeechListenOptions(localeId: I18n.instance.lang == 'fr' ? 'fr_FR' : 'en_US', listenFor: const Duration(seconds: 60), pauseFor: const Duration(seconds: 4)),
    );
  }

  Future<void> _read() async {
    final text = _text.text.trim();
    if (text.isEmpty || _reading) return;
    setState(() {
      _reading = true;
      _error = null;
    });
    try {
      final read = await context.read<TrainingStore>().preview(text, _date);
      if (!mounted) return;
      setState(() {
        for (final e in read) {
          final draft = _Draft.from(e);
          // Saying an exercise again replaces it: easier than hunting for the right field.
          final same = _drafts.indexWhere((d) => d.id != null && d.id == draft.id);
          same >= 0 ? _drafts[same] = draft : _drafts.add(draft);
        }
        _text.clear();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  Future<void> _save() async {
    if (_text.text.trim().isNotEmpty) {
      await _read();
      if (!mounted || _error != null) return;
    }
    if (_drafts.isEmpty) return;
    setState(() => _saving = true);
    try {
      final result = await context.read<TrainingStore>().log([for (final d in _drafts) d.toItem()], _date);
      if (!mounted) return;
      if (result == null) {
        toast(context, t('No connection. Your workout is kept here and will be sent later.', 'Pas de connexion. Votre séance est gardée ici et sera envoyée plus tard.'));
        context.go('/');
      } else {
        setState(() => _result = result);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _drop(_Draft draft) {
    final at = _drafts.indexOf(draft);
    setState(() => _drafts.removeAt(at));
    toast(context, t('${draft.name} removed', '${draft.name} : retiré'), action: SnackBarAction(label: t('Undo', 'Annuler'), onPressed: () {
      if (mounted) setState(() => _drafts.insert(at.clamp(0, _drafts.length), draft));
    }));
  }

  Future<void> _change(_Draft draft) async {
    final picked = await pickExercise(context, title: t('Which exercise is "${draft.said.isEmpty ? draft.name : draft.said}"?', 'Quel exercice est « ${draft.said.isEmpty ? draft.name : draft.said} » ?'), suggested: [for (final s in draft.similar) s.id]);
    if (picked == null || !mounted) return;
    setState(() {
      draft
        ..id = picked.id
        ..name = picked.name
        ..equipment = picked.equipment
        ..step = picked.stepKg
        ..isNew = false
        ..warnings = []
        ..assumptions = [];
    });
  }

  Future<void> _pickDate() async {
    final now = today();
    final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(now.year - 5), lastDate: now);
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    if (_result case final result?) return _ResultView(result: result);
    final c = context.c;
    final board = context.watch<TrainingStore>().board;
    final planned = [
      for (final p in [...?board?.due, ...?board?.building])
        if (_drafts.every((d) => d.id != p.exerciseId)) p,
    ];
    final empty = _drafts.isEmpty;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.close), tooltip: t('Close', 'Fermer'), onPressed: _close),
        titleSpacing: 4,
        title: FittedBox(fit: BoxFit.scaleDown, child: Text(t('Log a workout', 'Noter une séance'))),
        actions: [
          TextButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today, size: 16),
            label: Text(_date == today() ? t('Today', "Aujourd'hui") : shortDay(_date)),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(children: [
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), children: [
                  if (empty)
                    EmptyNote(
                      title: t('Say it like you would to a friend', 'Dites-le comme à un ami'),
                      text: t('"Lat pulldown 60 kg, 3 sets of 10. Face pull 10 kg." Shorthand works too: "bench 60 10 10 8".',
                          '« Tirage vertical 60 kg, 3 séries de 10. Face pull 10 kg. » Les raccourcis marchent aussi : « bench 60 10 10 8 ».'),
                    ),
                  for (final d in _drafts) _DraftCard(key: ObjectKey(d), draft: d, onChanged: () => setState(() {}), onRemove: () => _drop(d), onPick: () => _change(d)),
                  Section(title: 'Cardio', hint: t('Saved at once, with its own settings and calories.', 'Enregistré tout de suite, avec ses réglages et ses calories.'), child: CardioDay(date: _date)),
                  if (planned.isNotEmpty)
                    Section(
                      title: t('Planned for you', 'Prévu pour vous'),
                      hint: t('Tap to add with your next target.', 'Touchez pour ajouter avec votre prochain objectif.'),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final p in planned.take(10))
                          ActionChip(
                            onPressed: () => setState(() => _addPlanned(p)),
                            backgroundColor: p.needsAttention ? c.heavierWash : c.panel,
                            side: BorderSide.none,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            labelStyle: Type.smallStrong.copyWith(color: p.needsAttention ? c.heavierInk : c.ink),
                            label: Text(p.nextWeightKg == 0 ? p.name : '${p.name}  ${kg(p.nextWeightKg)} kg'),
                          ),
                      ]),
                    ),
                ]),
              ),
              _composer(c),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _composer(Palette c) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Remark.warning(_error!, context: context)),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: TextField(
                controller: _text, focusNode: _focus, minLines: 1, maxLines: 5, autofocus: _drafts.isEmpty,
                textInputAction: TextInputAction.send, keyboardType: TextInputType.text,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  _read();
                  _focus.requestFocus();
                },
                decoration: InputDecoration(hintText: _listening ? t('Listening...', "J'écoute...") : _drafts.isEmpty ? t('Lat pulldown 60kg 3x10', 'Tirage vertical 60kg 3x10') : t('Next exercise', 'Exercice suivant')),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: _listening ? t('Stop', 'Arrêter') : t('Dictate', 'Dicter'),
              style: IconButton.styleFrom(
                backgroundColor: _listening ? c.red : c.inset, foregroundColor: _listening ? c.panel : c.ink,
                minimumSize: const Size(50, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              onPressed: _listen,
              icon: Icon(_listening ? Icons.stop : Icons.mic_none),
            ),
          ]),
          const SizedBox(height: 10),
          if (_text.text.trim().isNotEmpty)
            FilledButton.icon(
              onPressed: _reading ? null : _read,
              icon: _reading ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add),
              label: Text(t('Add', 'Ajouter')),
            )
          else
            FilledButton(
              onPressed: _drafts.isEmpty || _saving ? null : _save,
              child: Text(_saving
                  ? t('Saving...', 'Enregistrement...')
                  : _drafts.length < 2 ? t('Save workout', 'Enregistrer la séance') : t('Save ${_drafts.length} exercises', 'Enregistrer ${_drafts.length} exercices')),
            ),
        ]),
      );

  Future<void> _close() async {
    if (_drafts.isNotEmpty &&
        !await confirm(context, title: t('Leave without saving?', 'Quitter sans enregistrer ?'), text: t('The exercises you added here will be lost.', 'Les exercices ajoutés ici seront perdus.'), action: t('Leave', 'Quitter'))) {
      return;
    }
    if (mounted) context.canPop() ? context.pop() : context.go('/');
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({super.key, required this.draft, required this.onChanged, required this.onRemove, required this.onPick});

  final _Draft draft;
  final VoidCallback onChanged, onRemove, onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SwipeRow(
        key: ObjectKey(draft), radius: 14,
        left: SwipeAction.remove(context, onRemove),
        child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ExerciseThumb(exerciseId: draft.id, name: draft.name, equipment: draft.equipment, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onPick,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(draft.name, style: Type.strong),
                    Text(
                      draft.isNew
                          ? t('New exercise. Tap if it is one you already do.', "Nouvel exercice. Touchez s'il existe déjà.")
                          : draft.said.isNotEmpty && draft.said.toLowerCase() != draft.name.toLowerCase()
                              ? t('You said "${draft.said}"', 'Vous avez dit « ${draft.said} »')
                              : t('Tap to change', 'Toucher pour changer'),
                      style: Type.tiny.copyWith(color: draft.isNew ? c.heavierInk : c.ink3),
                    ),
                  ]),
                ),
              ),
            ),
            IconButton(tooltip: t('Remove', 'Retirer'), onPressed: onRemove, icon: Icon(Icons.close, color: c.ink3)),
          ]),
          const SizedBox(height: 8),
          SetsEditor(
            sets: draft.sets, step: draft.step,
            onChanged: (sets) {
              draft
                ..sets = sets
                ..warnings = []
                ..suggestedReps = null
                ..assumptions = sets.any((s) => s.isAssumed) ? draft.assumptions : [];
              onChanged();
            },
          ),
          for (final a in draft.assumptions) Remark.assumed(a, context: context),
          for (final w in draft.warnings) Remark.warning(w, context: context),
          if (draft.suggestedReps case final reps?)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 26, top: 6),
                child: OutlinedButton(
                  onPressed: () {
                    draft
                      ..sets = [for (final s in draft.sets) s.isWarmup ? s : s.edited(reps: reps)]
                      ..warnings = []
                      ..suggestedReps = null;
                    onChanged();
                  },
                  child: Text(t('Make it $reps reps', 'Mettre $reps reps')),
                ),
              ),
            ),
        ])),
      ),
    );
  }
}

/// Edits sets one by one. Changing a weight also changes the sets after it that had the same one.
class SetsEditor extends StatelessWidget {
  const SetsEditor({super.key, required this.sets, required this.step, required this.onChanged});

  final List<SetEntry> sets;
  final double step;
  final ValueChanged<List<SetEntry>> onChanged;

  void _weight(int index, double value) {
    final old = sets[index].weightKg;
    onChanged([for (final (i, s) in sets.indexed) i == index || i > index && s.weightKg == old && s.isWarmup == sets[index].isWarmup ? s.edited(weightKg: value) : s]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, s) in sets.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Tooltip(
              message: s.isWarmup ? t('Warm-up set. Tap to count it.', "Série d'échauffement. Touchez pour la compter.") : t('Tap to mark as warm-up', 'Touchez pour marquer comme échauffement'),
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => onChanged([...sets]..[i] = s.edited(isWarmup: !s.isWarmup)),
                child: SizedBox(
                  width: 34, height: 44,
                  child: Center(child: Text(s.isWarmup ? t('W', 'É') : '${sets.take(i + 1).where((x) => !x.isWarmup).length}', style: Type.smallStrong.copyWith(color: s.isAssumed ? c.heavierInk : s.isWarmup ? c.ink3 : c.ink2))),
                ),
              ),
            ),
            Flexible(flex: 6, child: FittedBox(fit: BoxFit.scaleDown, child: Stepper2(value: s.weightKg, step: step, unit: 'kg', label: t('Weight, set ${i + 1}', 'Poids, série ${i + 1}'), onChanged: (v) => _weight(i, v)))),
            const SizedBox(width: 8),
            Flexible(flex: 6, child: FittedBox(fit: BoxFit.scaleDown, child: Stepper2(value: s.reps.toDouble(), step: 1, min: 1, max: 200, unit: 'reps', label: t('Reps, set ${i + 1}', 'Reps, série ${i + 1}'), onChanged: (v) => onChanged([...sets]..[i] = s.edited(reps: v.round()))))),
            if (sets.length > 1)
              IconButton(
                visualDensity: VisualDensity.compact, tooltip: t('Remove set ${i + 1}', 'Retirer la série ${i + 1}'),
                onPressed: () => onChanged([...sets]..removeAt(i)), icon: Icon(Icons.remove_circle_outline, size: 18, color: c.ink3),
              ),
          ]),
        ),
      Row(children: [
        TextButton.icon(
          onPressed: sets.length >= 30 ? null : () => onChanged([...sets, SetEntry(weightKg: sets.last.weightKg, reps: sets.last.reps)]),
          icon: const Icon(Icons.add, size: 18), label: Text(t('Add a set', 'Ajouter une série')),
        ),
        if (sets.any((s) => s.isAssumed))
          TextButton(
            onPressed: () => onChanged([for (final s in sets) s.edited()]),
            child: Text(t('These are right', "C'est bien ça")),
          ),
      ]),
    ]);
  }
}

/// After saving: what was beaten, and what to do next time.
class _ResultView extends StatelessWidget {
  const _ResultView({required this.result});

  final List<LoggedExercise> result;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final records = [for (final e in result) ...e.records];
    final star = result.where((e) => e.records.isNotEmpty).firstOrNull ?? result.first;
    return Scaffold(
      body: PageBody(
        title: records.isEmpty ? t('Workout saved', 'Séance enregistrée') : records.length == 1 ? t('A new record', 'Un nouveau record') : t('${records.length} new records', '${records.length} nouveaux records'),
        children: [
          if (records.isNotEmpty && star.next != null)
            RubberTile(
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(star.exercise.name, style: Type.heading),
                    const SizedBox(height: 10),
                    Text(kg(star.next!.currentWeightKg), style: Type.load(60)),
                    Text('kg', style: Type.strong.copyWith(color: Palette.onRubber2)),
                    const SizedBox(height: 12),
                    for (final r in star.records) Text(r.text, style: Type.strong.copyWith(color: const Color(0xFF4CC98A))),
                  ]),
                ),
                LoadVisual(progression: star.next!, size: const Size(120, 180)),
              ]),
            ),
          Section(
            title: t('Next time', 'La prochaine fois'),
            child: Panel(children: [
              for (final e in result)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ExerciseThumb(exerciseId: e.exercise.id, name: e.exercise.name, equipment: e.exercise.equipment, heavier: e.next?.readyForMore ?? false),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.exercise.name, style: Type.strong),
                        Text(describeSets(e.sets), style: Type.small.copyWith(color: c.ink2)),
                        if (e.next case final n?) ...[
                          const SizedBox(height: 8),
                          Text(n.headline, style: Type.smallStrong.copyWith(color: n.needsAttention ? c.heavierInk : c.ink)),
                          Text(n.reason, style: Type.small.copyWith(color: c.ink2)),
                        ],
                        for (final r in e.records) Remark.record(r.text, context: context),
                        for (final w in e.warnings) Remark.warning(w, context: context),
                      ]),
                    ),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: () => context.go('/'), child: Text(t('Done', 'Terminé'))),
        ],
      ),
    );
  }
}
