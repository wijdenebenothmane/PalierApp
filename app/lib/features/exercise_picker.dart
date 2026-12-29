import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../ui/move_picture.dart';
import '../ui/theme.dart';

String _fold(String s) {
  const from = 'àâäéèêëîïôöùûüç', to = 'aaaeeeeiioouuuc';
  final lower = s.toLowerCase();
  return [for (final ch in lower.split('')) from.contains(ch) ? to[from.indexOf(ch)] : ch].join();
}

/// Exercises whose name, personal words or muscle contain every word typed.
List<Exercise> filterExercises(List<Exercise> all, String query, {Muscle? muscle}) {
  return [
    for (final e in all)
      if ((muscle == null || e.muscle == muscle) && matches('${e.name} ${e.aliases.join(' ')} ${e.muscle.label}', query)) e,
  ];
}

/// Whether [text] contains every word typed.
bool matches(String text, String query) => _fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).every(_fold(text).contains);

Future<Exercise?> pickExercise(BuildContext context, {required String title, List<String> suggested = const []}) => showModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _Picker(title: title, suggested: suggested),
    );

class _Picker extends StatefulWidget {
  const _Picker({required this.title, required this.suggested});

  final String title;
  final List<String> suggested;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final all = context.watch<TrainingStore>().exercises ?? const <Exercise>[];
    final found = filterExercises(all, _query);
    if (_query.isEmpty) {
      int rank(Exercise e) => widget.suggested.contains(e.id) ? widget.suggested.indexOf(e.id) : 1000;
      found.sort((a, b) => rank(a).compareTo(rank(b)));
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(widget.title, style: Type.heading),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(hintText: t('Search', 'Rechercher'), prefixIcon: const Icon(Icons.search), fillColor: context.c.floor),
              ),
            ]),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: found.length,
              itemBuilder: (context, i) => ExerciseRow(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
                thumb: ExerciseThumb(exerciseId: found[i].id, name: found[i].name, equipment: found[i].equipment, size: 56, opens: false),
                title: found[i].name,
                subtitle: '${found[i].muscle.label}, ${found[i].equipment.label.toLowerCase()}',
                onTap: () => Navigator.pop(context, found[i]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
