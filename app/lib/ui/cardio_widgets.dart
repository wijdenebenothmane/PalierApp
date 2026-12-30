import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/cardio.dart';
import '../core/i18n.dart';
import '../core/performer.dart';
import '../core/plan.dart';
import '../core/store.dart';
import 'swipe.dart';
import 'theme.dart';
import 'widgets.dart';

/// A machine, used by whoever the user chose. Without a [size] it fills its place.
class MachinePicture extends StatelessWidget {
  const MachinePicture({super.key, required this.slug, this.size, this.radius = 12, this.whole = false});

  final String slug;
  final double? size;
  final double radius;

  /// All of it, whatever the shape of its place.
  final bool whole;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: size, height: size, color: Palette.rubber,
          child: ListenableBuilder(
            listenable: Performer.instance,
            builder: (_, _) => Image.asset('assets/cardio/${Performer.instance.cast.folder}$slug.webp', fit: whole ? BoxFit.contain : BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true, errorBuilder: (_, _, _) => const SizedBox()),
          ),
        ),
      );
}

/// The machines side by side, as many as fit.
class MachineGrid extends StatelessWidget {
  const MachineGrid({super.key, required this.machines, required this.onTap, this.below, this.color});

  final List<CardioMachine> machines;
  final ValueChanged<CardioMachine> onTap;
  final String Function(CardioMachine)? below;
  final Color? color;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const gap = 12.0;
        final across = ((box.maxWidth + gap) / (150 + gap)).floor().clamp(1, 6), width = (box.maxWidth - gap * (across - 1)) / across;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final m in machines)
            SizedBox(
              width: width,
              child: Material(
                color: color ?? context.c.panel, borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onTap(m),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    AspectRatio(aspectRatio: 1, child: MachinePicture(slug: m.slug, radius: 0)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.name, style: Type.strong),
                        if (below != null) Text(below!(m), style: Type.small.copyWith(color: context.c.ink2)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
        ]);
      });
}

/// The slug of a machine, the ones used most lately first.
Future<String?> pickMachine(BuildContext context) {
  final used = [for (final e in context.read<TrainingStore>().cardio) e.machine];
  int rank(CardioMachine m) => used.contains(m.slug) ? used.indexOf(m.slug) : used.length + cardioMachines.indexOf(m);
  final machines = [...cardioMachines]..sort((a, b) => rank(a).compareTo(rank(b)));
  return showModalBottomSheet<String>(
    context: context, isScrollControlled: true, useSafeArea: true,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('Which machine?', 'Quelle machine ?'), style: Type.heading),
        const SizedBox(height: 12),
        MachineGrid(machines: machines, color: context.c.floor, onTap: (m) => Navigator.pop(context, m.slug)),
      ]),
    ),
  );
}

typedef _Done = ({CardioEffort effort, DateTime date, String? note});

/// How long, at which settings, and what it burns.
class _EffortSheet extends StatefulWidget {
  const _EffortSheet({required this.slug, required this.start, this.date, this.note, this.entryId, this.planned = false});

  final String slug;
  final CardioEffort start;
  final DateTime? date;
  final String? note;

  /// Being changed: not a record to beat.
  final String? entryId;
  final bool planned;

  @override
  State<_EffortSheet> createState() => _EffortSheetState();
}

class _EffortSheetState extends State<_EffortSheet> {
  late CardioEffort _effort = widget.start;
  late DateTime _date = widget.date ?? today();
  late final _note = TextEditingController(text: widget.note);
  late final _machine = machineOf(widget.slug);
  bool _paced = true;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// Where the distance is always given, it goes with the time until it is typed.
  void _time(double minutes) => setState(() {
        _effort = _effort.lasting(minutes);
        final distance = widget.start[CardioField.distanceKm];
        if (_paced && distance != null && _machine.main.contains(CardioField.distanceKm)) _effort = _effort.put(CardioField.distanceKm, (distance * minutes * 10 / widget.start.minutes).round() / 10);
      });

  void _put(CardioField field, double? value) => setState(() {
        if (field == CardioField.distanceKm) _paced = false;
        _effort = _effort.put(field, value);
      });

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.watch<TrainingStore>();
    final fields = [for (final f in [..._machine.main, ..._machine.more]) if (!widget.planned || f != CardioField.kcal && f != CardioField.heartRate) f];
    final kcal = cardioKcal(widget.slug, _effort, store.bodyWeightKg), distance = _effort[CardioField.distanceKm] == null ? distanceOf(_effort) : null;
    final best = widget.planned ? null : longestBefore(widget.slug, store.cardio, widget.entryId);
    Widget line(String label, Widget control) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [Expanded(child: Text(label, style: Type.strong)), control]));
    Widget chip(String label, VoidCallback onTap, {bool on = false}) => ActionChip(
          onPressed: onTap, side: BorderSide.none, backgroundColor: on ? c.blue : c.inset,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          labelStyle: Type.smallStrong.copyWith(color: on ? c.onBlue : c.ink), label: Text(label),
        );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          MachinePicture(slug: widget.slug, size: 72),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_machine.name, style: Type.heading),
              Text(widget.planned ? t('What the plan asks for', 'Ce que demande le planning') : t('What you did', 'Ce que vous avez fait'), style: Type.small.copyWith(color: c.ink2)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        line(t('Time', 'Durée'), Stepper2(value: _effort.minutes, step: 1, min: 1, max: 600, unit: 'min', label: t('Time', 'Durée'), onChanged: _time)),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final m in const [10, 15, 20, 30, 45, 60]) chip('$m min', () => _time(m.toDouble()), on: _effort.minutes == m)]),
        const SizedBox(height: 16),
        for (final f in fields)
          if (_effort[f] case final value?)
            if (fieldOf(f, widget.slug) case (:final label, :final unit, :final step, :final max, start: _))
              line(
                label,
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Stepper2(value: value, step: step, max: max, unit: unit, label: label, onChanged: (v) => _put(f, v)),
                  if (!_machine.main.contains(f))
                    IconButton(tooltip: t('Remove: $label', 'Retirer : $label'), visualDensity: VisualDensity.compact, onPressed: () => _put(f, null), icon: const Icon(Icons.remove_circle_outline, size: 18)),
                ]),
              ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final f in fields)
            if (_effort[f] == null) chip('+ ${fieldOf(f, widget.slug).label}', () => _put(f, f == CardioField.kcal ? kcal.toDouble() : fieldOf(f, widget.slug).start)),
        ]),
        if (!widget.planned) ...[
          const SizedBox(height: 12),
          line(
            'Date',
            TextButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(today().year - 5), lastDate: today());
                if (picked != null && mounted) setState(() => _date = picked);
              },
              icon: const Icon(Icons.calendar_today, size: 16), label: Text(_date == today() ? t('Today', "Aujourd'hui") : shortDay(_date)),
            ),
          ),
          TextField(controller: _note, maxLength: 300, decoration: const InputDecoration(labelText: 'Note', counterText: '')),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: c.heavierWash, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Icon(Icons.local_fire_department_outlined, size: 28, color: c.heavierInk),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '$kcal', style: Type.load(26)),
                TextSpan(text: ' kcal', style: Type.body),
                if (distance != null) TextSpan(text: ', ${kg((distance * 100).round() / 100)} km', style: Type.body.copyWith(color: c.ink2)),
              ])),
            ),
          ]),
        ),
        if (!store.weightKnown && _effort[CardioField.kcal] == null)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('Worked out for 70 kg: your plan is where to give your weight.', 'Calculé pour 70 kg : indiquez votre poids en créant votre planning.'), style: Type.tiny.copyWith(color: c.ink2))),
        if (best != null && _effort.minutes > best) Remark.record(t('New longest time (it was ${durationLabel(best)})', "Nouveau record de temps (c'était ${durationLabel(best)})"), context: context),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop<_Done>(context, (effort: _effort, date: _date, note: _note.text.trim().isEmpty ? null : _note.text.trim())),
          child: Text(widget.planned ? t('Apply', 'Appliquer') : t('Save', 'Enregistrer')),
        ),
      ]),
    );
  }
}

Future<_Done?> _open(BuildContext context, _EffortSheet sheet) => showModalBottomSheet<_Done>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => sheet);

/// The settings of last time on that machine, without what was only measured.
CardioEffort _usual(TrainingStore store, String slug) {
  final machine = machineOf(slug), last = store.cardio.where((e) => e.machine == slug).firstOrNull?.effort;
  if (last == null) return machine.start;
  return CardioEffort(last.minutes, {
    for (final e in last.settings.entries)
      if (!const [CardioField.kcal, CardioField.heartRate, CardioField.floors, CardioField.distanceKm].contains(e.key) || e.key == CardioField.distanceKm && machine.main.contains(e.key)) e.key: e.value,
  });
}

void _save(BuildContext context, CardioEntry entry) {
  final store = context.read<TrainingStore>(), best = longestBefore(entry.machine, store.cardio, entry.id);
  final said = '${durationLabel(entry.effort.minutes)}, ${cardioKcal(entry.machine, entry.effort, store.bodyWeightKg)} kcal';
  store.saveCardio(entry);
  HapticFeedback.mediumImpact();
  toast(context, best != null && entry.effort.minutes > best ? t('New record on ${entry.name}: $said', 'Nouveau record, ${entry.name} : $said') : t('${entry.name}: $said', '${entry.name} : $said'));
}

/// Asks for the machine, unless it is known, then for what was done on it.
Future<void> addCardio(BuildContext context, {DateTime? date, String? slug}) async {
  if (!context.read<TrainingStore>().mine) return;
  final machine = slug ?? await pickMachine(context);
  if (machine == null || !context.mounted) return;
  final done = await _open(context, _EffortSheet(slug: machine, start: _usual(context.read<TrainingStore>(), machine), date: date));
  if (done != null && context.mounted) _save(context, CardioEntry(id: newId(), machine: machine, date: done.date, effort: done.effort, note: done.note));
}

Future<void> editCardio(BuildContext context, CardioEntry entry) async {
  if (!context.read<TrainingStore>().mine) return;
  final done = await _open(context, _EffortSheet(slug: entry.machine, start: entry.effort, date: entry.date, note: entry.note, entryId: entry.id));
  if (done == null || !context.mounted) return;
  // On another day it is no longer that of the plan.
  _save(context, CardioEntry(id: entry.id, machine: entry.machine, date: done.date, effort: done.effort, note: done.note, planCardioId: isoDate(done.date) == isoDate(entry.date) ? entry.planCardioId : null));
}

void removeCardio(BuildContext context, CardioEntry entry) {
  final store = context.read<TrainingStore>();
  if (!store.mine) return;
  store.deleteCardio(entry);
  toast(context, t('${entry.name} removed', '${entry.name} : retiré'), action: SnackBarAction(label: t('Undo', 'Annuler'), onPressed: () => store.saveCardio(entry)));
}

/// Done as asked, or not done after all.
void tickCardio(BuildContext context, PlanDate day, PlannedCardio c, bool done) {
  if (done == c.done || !context.read<TrainingStore>().mine) return;
  final entry = c.entryOn(day.date);
  done ? _save(context, entry) : removeCardio(context, entry);
}

/// What the plan should ask for: null when closed without a choice.
Future<({String machine, CardioEffort effort})?> askCardio(BuildContext context, {String? slug, CardioEffort? effort}) async {
  final machine = slug ?? await pickMachine(context);
  if (machine == null || !context.mounted) return null;
  final done = await _open(context, _EffortSheet(slug: machine, start: effort ?? _usual(context.read<TrainingStore>(), machine), planned: true));
  return done == null ? null : (machine: machine, effort: done.effort);
}

/// Some entries, one under the other: swipe to change or delete, touch to change. [dated]: all of one machine, the day tells them apart.
class CardioRows extends StatelessWidget {
  const CardioRows({super.key, required this.entries, this.dated = false});

  final List<CardioEntry> entries;
  final bool dated;

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.watch<TrainingStore>(), weight = store.bodyWeightKg, mine = store.mine;
    return Panel(children: [
      for (final e in entries)
        SwipeRow(
          key: ValueKey(e.id),
          right: !mine ? null : SwipeAction.edit(context, () => editCardio(context, e)),
          left: !mine ? null : SwipeAction.delete(context, () => removeCardio(context, e)),
          child: InkWell(
            onTap: !mine ? null : () => editCardio(context, e),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              child: Row(children: [
                if (!dated)
                  Padding(padding: const EdgeInsets.only(right: 12), child: Tooltip(message: e.name, child: InkWell(onTap: () => context.push('/cardio/${e.machine}'), child: MachinePicture(slug: e.machine, size: 56)))),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(dated ? fullDay(e.date) : e.name, style: Type.strong),
                    Text(describeEffort(e.machine, e.effort), style: Type.small.copyWith(color: c.ink2)),
                    Text(['${cardioKcal(e.machine, e.effort, weight)} kcal', ?e.note].join(' · '), style: Type.tiny.copyWith(color: c.ink3)),
                  ]),
                ),
                if (mine) IconButton(tooltip: t('Delete ${e.name}', 'Supprimer ${e.name}'), onPressed: () => removeCardio(context, e), icon: Icon(Icons.delete_outline, size: 20, color: c.ink2)),
              ]),
            ),
          ),
        ),
    ]);
  }
}

/// What was done on the machines that day, with the way to add more.
class CardioDay extends StatelessWidget {
  const CardioDay({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<TrainingStore>(), entries = store.cardioOn(date);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (entries.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: CardioRows(entries: entries)),
      if (store.mine) OutlinedButton.icon(onPressed: () => addCardio(context, date: date), icon: const Icon(Icons.directions_run), label: Text(t('Add cardio', 'Ajouter du cardio'))),
    ]);
  }
}
