import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/cardio.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/performer.dart';
import '../core/store.dart';
import '../ui/move_picture.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'exercise_picker.dart';

class ExercisesPage extends StatefulWidget {
  const ExercisesPage({super.key});

  @override
  State<ExercisesPage> createState() => _ExercisesPageState();
}

class _ExercisesPageState extends State<ExercisesPage> {
  String _query = '';
  Muscle? _muscle;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<TrainingStore>();
    final c = context.c;
    final all = store.exercises;
    final found = all == null ? const <Exercise>[] : filterExercises(all, _query, muscle: _muscle);
    // What someone added is theirs before they have tried it.
    bool isMine(Exercise e) => e.timesDone > 0 || e.custom;
    final mine = [for (final e in found) if (isMine(e)) e], others = [for (final e in found) if (!isMine(e)) e];

    // Pictures only: nothing is logged for these.
    final machines = [for (final m in cardio) if ((_muscle == null || _muscle == Muscle.cardio) && matches('${m.en} ${m.fr} cardio', _query)) m];

    Widget row(Exercise e) {
      final p = store.progressionOf(e.id);
      return ExerciseRow(
        thumb: ExerciseThumb(exerciseId: e.id, name: e.name, equipment: e.equipment, heavier: p?.readyForMore ?? false),
        title: e.name,
        subtitle: e.lastDate == null ? '${e.muscle.label}, ${e.equipment.label.toLowerCase()}' : '${e.muscle.label}, ${ago(e.lastDate!, store.board?.today ?? today())}',
        trailing: p == null ? null : Text(p.currentWeightKg == 0 ? '${p.currentReps.first} reps' : '${kg(p.currentWeightKg)} kg', style: Type.load(16).copyWith(color: p.readyForMore ? c.heavierInk : c.ink)),
        onTap: () => context.push('/exercise/${e.id}'),
      );
    }

    return PageBody(
      title: t('Exercises', 'Exercices'),
      onRefresh: store.refresh,
      children: [
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(hintText: t('Search by name or muscle', 'Rechercher par nom ou muscle'), prefixIcon: const Icon(Icons.search)),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final m in [null, Muscle.cardio, ...Muscle.values.where((m) => m != Muscle.cardio)])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  selected: _muscle == m, showCheckmark: false, side: BorderSide.none,
                  backgroundColor: c.panel, selectedColor: c.ink,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  labelStyle: Type.smallStrong.copyWith(color: _muscle == m ? c.floor : c.ink2),
                  label: Text(m?.label ?? t('All', 'Tous')),
                  onSelected: (_) => setState(() => _muscle = m),
                ),
              ),
          ]),
        ),
        if (all == null) LoadingOrError(error: store.error, onRetry: store.refresh),
        if (mine.isNotEmpty) Section(title: t('Yours', 'Les vôtres'), child: Panel(children: [for (final e in mine) row(e)])),
        if (others.isNotEmpty) Section(title: mine.isEmpty ? t('Catalogue', 'Catalogue') : t('Not tried yet', 'Pas encore essayés'), child: Panel(children: [for (final e in others) row(e)])),
        if (machines.isNotEmpty)
          Section(
            title: 'Cardio',
            child: LayoutBuilder(builder: (context, box) {
              const gap = 12.0;
              final across = ((box.maxWidth + gap) / (150 + gap)).floor().clamp(1, 6), width = (box.maxWidth - gap * (across - 1)) / across;
              return Wrap(spacing: gap, runSpacing: gap, children: [for (final m in machines) SizedBox(width: width, child: _CardioCard(slug: m.slug, name: t(m.en, m.fr)))]);
            }),
          ),
        if (all != null && found.isEmpty && machines.isEmpty)
          EmptyNote(
            title: t('No exercise matches', 'Aucun exercice trouvé'),
            text: store.auth.user?.isAdmin ?? false
                ? t('Ask Claude to add it for everybody, or log it under any name and only you will have it.', "Demandez à Claude de l'ajouter pour tout le monde, ou notez-le sous le nom de votre choix : vous seul l'aurez.")
                : t('Log it under any name and it will be added, for you only.', 'Notez-le sous le nom de votre choix : il sera ajouté, pour vous seul.'),
          ),
      ],
    );
  }
}

/// A cardio machine, shown by whoever the user chose.
class _CardioCard extends StatelessWidget {
  const _CardioCard({required this.slug, required this.name});

  final String slug, name;

  @override
  Widget build(BuildContext context) => Panel(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 1,
            child: ColoredBox(
              color: Palette.rubber,
              child: ListenableBuilder(
                listenable: Performer.instance,
                builder: (_, _) => Image.asset('assets/cardio/${Performer.instance.cast.folder}$slug.webp', fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true, errorBuilder: (_, _, _) => const SizedBox()),
              ),
            ),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 12), child: Text(name, style: Type.strong)),
        ]),
      ]);
}
