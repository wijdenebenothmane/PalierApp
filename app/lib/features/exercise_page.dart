import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../moves/moves.dart';
import '../ui/charts.dart';
import '../ui/load_visual.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'exercise_picker.dart';
import 'form_guide.dart';
import 'today_page.dart';

class ExercisePage extends StatefulWidget {
  const ExercisePage({super.key, required this.id});

  final String id;

  @override
  State<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends State<ExercisePage> {
  ExerciseDetail? _detail;
  String? _error;
  bool _estimatedMax = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final detail = await context.read<TrainingStore>().exercise(widget.id);
      if (mounted) {
        setState(() {
_detail = detail;
_error = null;
});
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _settings() async {
    final changed = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _SettingsSheet(exercise: _detail!.exercise));
    if (changed ?? false) _load();
  }

  Future<void> _merge() async {
    final store = context.read<TrainingStore>();
    final from = _detail!.exercise;
    final into = await pickExercise(context, title: t('Merge "${from.name}" into', 'Fusionner « ${from.name} » dans'));
    if (into == null || into.id == from.id || !mounted) return;
    final sure = await confirm(context,
        title: t('Merge into ${into.name}?', 'Fusionner dans ${into.name} ?'),
        text: t('All its sets move to ${into.name}, and "${from.name}" is removed. This cannot be undone.', 'Toutes ses séries passent dans ${into.name}, et « ${from.name} » est supprimé. C\'est définitif.'),
        action: t('Merge', 'Fusionner'));
    if (!sure) return;
    try {
      await store.merge(from.id, into.id);
      if (mounted) context.pushReplacement('/exercise/${into.id}');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = _detail;
    if (d == null) return Scaffold(body: PageBody(back: true, title: '', children: [LoadingOrError(error: _error, onRetry: _load)]));
    final e = d.exercise, p = d.progression;
    final guide = [if (moves.containsKey(e.slug)) Section(title: t('How to do it', 'Le bon mouvement'), child: FormSection(slug: e.slug!, name: e.name, progression: p))];

    return Scaffold(
      body: PageBody(
        back: true,
        title: e.name,
        subtitle: '${e.muscle.label}, ${e.equipment.label.toLowerCase()}',
        onRefresh: _load,
        actions: [
          IconButton(tooltip: t('Settings for this exercise', 'Réglages de cet exercice'), onPressed: _settings, icon: const Icon(Icons.tune)),
          if (e.custom)
            PopupMenuButton<void>(
              tooltip: t('More', 'Plus'),
              itemBuilder: (_) => [PopupMenuItem(onTap: _merge, child: Text(t('Merge into another exercise', 'Fusionner dans un autre exercice')))],
            ),
        ],
        children: [
          if (p == null) ...[
            ...guide,
            EmptyNote(
              title: t('Not done yet', 'Pas encore fait'),
              text: t('Range of ${e.repMin} to ${e.repMax} reps, up ${kg(e.stepKg)} kg at a time.', 'Fourchette de ${e.repMin} à ${e.repMax} reps, par paliers de ${kg(e.stepKg)} kg.'),
              action: FilledButton(onPressed: () => context.push('/log'), child: Text(t('Log a workout', 'Noter une séance'))),
            ),
          ] else ...[
            RubberTile(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LoadStatement(progression: p, showName: false),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: p.needsAttention ? Palette.yellow : const Color(0xFF39444B), foregroundColor: p.needsAttention ? Palette.onYellow : Palette.onRubber),
                onPressed: () => context.push('/log?exercise=${e.id}'),
                child: Text(t('Log it', 'Noter')),
              ),
            ])),
            ...guide,
            Section(
              title: _estimatedMax ? t('Estimated max', 'Max estimé') : t('Your staircase', 'Votre escalier'),
              trailing: e.equipment == Equipment.bodyweight ? null : SegmentedButton<bool>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact, textStyle: Type.smallStrong, side: BorderSide(color: c.line),
                  selectedBackgroundColor: c.ink, selectedForegroundColor: c.floor, foregroundColor: c.ink2),
                segments: [ButtonSegment(value: false, label: Text(t('Weight', 'Poids'))), const ButtonSegment(value: true, label: Text('Max'))],
                selected: {_estimatedMax},
                onSelectionChanged: (s) => setState(() => _estimatedMax = s.first),
              ),
              child: Panel.single(child: StaircaseChart(detail: d, estimatedMax: _estimatedMax)),
            ),
            if (d.records.isNotEmpty)
              Section(
                title: t('Records', 'Records'),
                child: Panel(children: [
                  for (final r in d.records.take(4))
                    ListTile(
                      leading: Icon(Icons.military_tech_outlined, color: c.green), minLeadingWidth: 0,
                      title: Text(r.text, style: Type.strong), trailing: Text(shortDay(r.date), style: Type.small.copyWith(color: c.ink2)),
                    ),
                ]),
              ),
            Section(
              title: t('Sessions', 'Séances'),
              child: Panel(children: [
                for (final s in d.sessions.reversed.take(30))
                  InkWell(
                    onTap: () => context.push('/workout/${isoDate(s.date)}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(children: [
                        SizedBox(width: 64, child: Text(shortDay(s.date), style: Type.small.copyWith(color: c.ink2))),
                        Expanded(child: Text(describeSets(s.sets), style: Type.strong)),
                        if (s.sets.any((x) => x.isAssumed)) Tooltip(message: t('Some numbers were assumed', 'Certains chiffres ont été supposés'), child: Icon(Icons.help_outline, size: 18, color: c.heavierInk)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet({required this.exercise});

  final Exercise exercise;

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late final e = widget.exercise;
  late double _min = e.repMin.toDouble(), _max = e.repMax.toDouble(), _step = e.stepKg, _days = e.reviewDays.toDouble();
  late bool _muted = e.muted;
  late Muscle _muscle = e.muscle;
  late Equipment _equipment = e.equipment;
  late final _name = TextEditingController(text: e.name);
  late final _note = TextEditingController(text: e.note);
  late final _aliases = TextEditingController(text: e.aliases.join(', '));
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final x in [_name, _note, _aliases]) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context.read<TrainingStore>().updateExercise(e.id, {
        'repMin': _min.round(), 'repMax': _max.round(), 'stepKg': _step, 'reviewDays': _days.round(), 'muted': _muted, 'note': _note.text.trim(),
        'aliases': [for (final a in _aliases.text.split(',')) if (a.trim().isNotEmpty) a.trim()],
        if (e.custom) ...{'name': _name.text.trim(), 'muscle': _muscle.name, 'equipment': _equipment.name},
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (x) {
      if (mounted) {
        setState(() {
_error = x.message;
_saving = false;
});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget line(String title, String? hint, Widget control) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Type.strong),
              if (hint != null) Text(hint, style: Type.small.copyWith(color: c.ink2)),
            ])),
            const SizedBox(width: 12),
            control,
          ]),
        );
    Widget pick<T extends Enum>(T value, List<T> all, String Function(T) label, ValueChanged<T> change) =>
        DropdownButton<T>(value: value, underline: const SizedBox(), items: [for (final v in all) DropdownMenuItem(value: v, child: Text(label(v)))], onChanged: (v) => setState(() => change(v as T)));

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(e.name, style: Type.heading),
        const SizedBox(height: 8),
        if (e.custom) ...[
          const SizedBox(height: 8),
          TextField(controller: _name, decoration: InputDecoration(labelText: t('Name', 'Nom'), fillColor: c.floor)),
          line(t('Muscle', 'Muscle'), null, pick(_muscle, Muscle.values, (m) => m.label, (m) => _muscle = m)),
          line(t('Equipment', 'Matériel'), null, pick(_equipment, Equipment.values, (m) => m.label, (m) => _equipment = m)),
        ],
        line(t('Lowest reps', 'Reps minimum'), t('Below this, the weight stays', 'En dessous, le poids ne bouge pas'), Stepper2(value: _min, step: 1, min: 1, max: 50, label: t('Lowest reps', 'Reps minimum'), onChanged: (v) => setState(() { _min = v; if (_max < v) _max = v; }))),
        line(t('Highest reps', 'Reps maximum'), t('Reach it on every set to go heavier early', 'Atteintes à chaque série, vous montez plus tôt'), Stepper2(value: _max, step: 1, min: 1, max: 100, label: t('Highest reps', 'Reps maximum'), onChanged: (v) => setState(() { _max = v; if (_min > v) _min = v; }))),
        line(t('Step', 'Palier'), t('Smallest jump on this equipment', 'Plus petit saut sur ce matériel'), Stepper2(value: _step, step: 0.25, min: 0.25, max: 50, unit: 'kg', label: t('Step', 'Palier'), onChanged: (v) => setState(() => _step = v))),
        line(t('Review after', 'Bilan après'), t('Time at one weight before the reminder', 'Temps au même poids avant le rappel'), Stepper2(value: _days, step: 1, min: 3, max: 90, unit: t('days', 'jours'), label: t('Review after', 'Bilan après'), onChanged: (v) => setState(() => _days = v))),
        line(t('Reminders', 'Rappels'), null, Switch(value: !_muted, onChanged: (v) => setState(() => _muted = !v))),
        const SizedBox(height: 8),
        TextField(controller: _note, maxLength: 300, decoration: InputDecoration(labelText: t('Machine settings', 'Réglages de la machine'), hintText: t('Seat 4, wide grip', 'Siège 4, prise large'), fillColor: c.floor, counterText: '')),
        const SizedBox(height: 12),
        TextField(controller: _aliases, decoration: InputDecoration(labelText: t('What you call it', "Comment vous l'appelez"), hintText: 'long pull, tirage', helperText: t('Separated by commas. Used to understand what you say.', 'Séparé par des virgules. Sert à comprendre ce que vous dites.'), fillColor: c.floor)),
        if (_error != null) Remark.warning(_error!, context: context),
        const SizedBox(height: 20),
        FilledButton(onPressed: _saving ? null : _save, child: Text(t('Save', 'Enregistrer'))),
      ]),
    );
  }
}
