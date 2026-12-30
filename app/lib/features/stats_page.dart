import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/cardio.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../ui/cardio_widgets.dart';
import '../ui/charts.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<TrainingStore>();
    final s = store.stats;
    final c = context.c;
    if (s == null) return PageBody(title: t('Progress', 'Progrès'), children: [LoadingOrError(error: store.error, onRetry: store.refresh)]);
    if (s.totalWorkouts == 0 && store.cardio.isEmpty) {
      return PageBody(title: t('Progress', 'Progrès'), children: [
        EmptyNote(
          title: t('Progress will show here', 'Les progrès apparaîtront ici'),
          text: t('Weight increases, volume and sets per muscle start with your first workout.', 'Hausses de poids, volume et séries par muscle commencent avec votre première séance.'),
          action: !store.mine ? null : FilledButton(onPressed: () => context.push('/log'), child: Text(t('Log a workout', 'Noter une séance'))),
        ),
      ]);
    }

    return PageBody(
      title: switch (s.climbsLast30Days) {
        0 => t('No weight added in 30 days', 'Aucun poids ajouté en 30 jours'),
        1 => t('One step up in 30 days', 'Un palier franchi en 30 jours'),
        final n => t('$n steps up in 30 days', '$n paliers franchis en 30 jours'),
      },
      subtitle: t('Progress', 'Progrès'),
      onRefresh: store.refresh,
      children: [
        Section(
          title: t('Weight lifted per week', 'Poids soulevé par semaine'),
          child: Panel.single(child: WeeklyVolumeChart(weeks: s.weeks)),
        ),
        Section(
          title: t('Sets per muscle this week', 'Séries par muscle cette semaine'),
          hint: t('Helper muscles count for half a set.', 'Les muscles secondaires comptent pour une demi-série.'),
          child: Panel.single(child: MuscleChart(muscles: s.muscles)),
        ),
        Section(
          title: t('Steps climbed', 'Paliers franchis'),
          child: s.climbs.isEmpty
              ? Panel.single(child: Text(t('The first time you go heavier on an exercise, it shows here.', 'La première fois que vous monterez en charge, ce sera ici.'), style: Type.body.copyWith(color: c.ink2)))
              : Panel(children: [
                  for (final climb in s.climbs.take(12))
                    ListTile(
                      title: Text(climb.name, style: Type.strong),
                      subtitle: Text(shortDay(climb.date), style: Type.small.copyWith(color: c.ink2)),
                      trailing: Text.rich(TextSpan(children: [
                        TextSpan(text: '${kg(climb.fromKg)} → ', style: Type.small.copyWith(color: c.ink2)),
                        TextSpan(text: '${kg(climb.toKg)} kg', style: Type.strong.copyWith(color: c.green)),
                      ])),
                      onTap: () => context.push('/exercise/${climb.exerciseId}'),
                    ),
                ]),
        ),
        if (store.cardio.isNotEmpty)
          Section(
            title: t('Cardio records', 'Records de cardio'),
            hint: t('The longest time on each machine.', 'Le temps le plus long sur chaque machine.'),
            child: Panel(children: [
              for (final m in cardioMachines)
                if (cardioRecords(m.slug, store.cardio, store.bodyWeightKg) case [final longest, ...final others])
                  ListTile(
                    leading: MachinePicture(slug: m.slug, size: 48),
                    title: Text(m.name, style: Type.strong),
                    subtitle: Text(others.take(2).map((r) => r.value).join(' · '), style: Type.small.copyWith(color: c.ink2)),
                    trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(longest.value, style: Type.strong.copyWith(color: c.green)),
                      Text(shortDay(longest.date), style: Type.tiny.copyWith(color: c.ink3)),
                    ]),
                    onTap: () => context.push('/cardio/${m.slug}'),
                  ),
            ]),
          ),
        if (s.records.isNotEmpty)
          Section(
            title: t('Latest records', 'Derniers records'),
            child: Panel(children: [
              for (final PersonalRecord r in s.records.take(8))
                ListTile(
                  leading: Icon(Icons.military_tech_outlined, color: c.green), minLeadingWidth: 0,
                  title: Text(r.exerciseName, style: Type.strong),
                  subtitle: Text(r.text, style: Type.small.copyWith(color: c.ink2)),
                  trailing: Text(shortDay(r.date), style: Type.small.copyWith(color: c.ink2)),
                  onTap: () => context.push('/exercise/${r.exerciseId}'),
                ),
            ]),
          ),
      ],
    );
  }
}
