import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/cardio.dart';
import '../core/i18n.dart';
import '../core/plan.dart';
import '../core/store.dart';
import '../ui/cardio_widgets.dart';
import '../ui/plan_widgets.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// One cardio machine: log it, its records and everything done on it.
class MachinePage extends StatelessWidget {
  const MachinePage({super.key, required this.slug});

  final String slug;

  Future<void> _plan(BuildContext context, PlanWeekday day) async {
    final asked = await askCardio(context, slug: slug);
    if (asked == null || !context.mounted) return;
    try {
      await context.read<TrainingStore>().savePlanDay(day.weekday, day.exercises, [...day.cardio, PlanCardio(key: '', machine: slug, effort: asked.effort, at: day.exercises.length + day.cardio.length)]);
      if (context.mounted) toast(context, t('${machineOf(slug).name} is on the plan', '${machineOf(slug).name} est au planning'));
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, store = context.watch<TrainingStore>(), name = machineOf(slug).name;
    final entries = [for (final e in store.cardio) if (e.machine == slug) e], days = store.plan?.days ?? const <PlanWeekday>[];
    final records = cardioRecords(slug, entries, store.bodyWeightKg);
    final minutes = entries.fold(0.0, (a, e) => a + e.effort.minutes), kcal = entries.fold(0, (a, e) => a + cardioKcal(slug, e.effort, store.bodyWeightKg));
    return Scaffold(
      body: PageBody(
        back: true, title: name, subtitle: 'Cardio',
        actions: [
          if (days.isNotEmpty && store.mine)
            PopupMenuButton<PlanWeekday>(
              tooltip: t('Add to the plan', 'Ajouter au planning'), color: c.panel, icon: const Icon(Icons.event_available),
              onSelected: (d) => _plan(context, d),
              itemBuilder: (_) => [for (final d in days) PopupMenuItem(value: d, child: Text(t('Every ${weekdayName(d.weekday)}', 'Tous les ${weekdayName(d.weekday).toLowerCase()}s')))],
            ),
        ],
        children: [
          SizedBox(height: 260, child: MachinePicture(slug: slug, radius: 18, whole: true)),
          const SizedBox(height: 16),
          if (store.mine) FilledButton.icon(onPressed: () => addCardio(context, slug: slug), icon: const Icon(Icons.add), label: Text(t('Log a session', 'Noter une séance'))),
          if (entries.isEmpty)
            Padding(padding: const EdgeInsets.only(top: 16), child: Text(!store.mine ? t('Not done yet.', 'Pas encore fait.') : t('Log it once and your records start here.', 'Notez une première séance : vos records commencent ici.'), style: Type.body.copyWith(color: c.ink2)))
          else ...[
            Section(
              title: 'Records',
              child: LayoutBuilder(builder: (context, box) {
                const gap = 10.0;
                final across = ((box.maxWidth + gap) / (140 + gap)).floor().clamp(1, 5);
                return Wrap(spacing: gap, runSpacing: gap, children: [
                  for (final (i, r) in records.indexed)
                    SizedBox(
                      width: (box.maxWidth - gap * (across - 1)) / across,
                      child: Panel.single(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          FittedBox(fit: BoxFit.scaleDown, child: Text(r.value, style: Type.load(22).copyWith(color: i == 0 ? c.green : c.ink))),
                          const SizedBox(height: 6),
                          Text(r.label, style: Type.smallStrong),
                          Text(shortDay(r.date), style: Type.tiny.copyWith(color: c.ink3)),
                        ]),
                      ),
                    ),
                ]);
              }),
            ),
            Section(
              title: t('History', 'Historique'),
              hint: '${entries.length == 1 ? t('1 session', '1 séance') : t('${entries.length} sessions', '${entries.length} séances')}, ${durationLabel(minutes)}, ${thousands(kcal)} kcal',
              child: CardioRows(entries: entries, dated: true),
            ),
          ],
        ],
      ),
    );
  }
}
