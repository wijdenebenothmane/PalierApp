import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/store.dart';

/// The photo an admin gave to an exercise. Until it is there, and if it cannot be had, [instead].
class ExercisePhoto extends StatefulWidget {
  const ExercisePhoto({super.key, required this.exerciseId, required this.version, required this.instead, this.fit = BoxFit.cover});

  final String exerciseId, version;
  final Widget instead;
  final BoxFit fit;

  @override
  State<ExercisePhoto> createState() => _ExercisePhotoState();
}

class _ExercisePhotoState extends State<ExercisePhoto> {
  late Future<Uint8List> _photo = _fetch();

  Future<Uint8List> _fetch() => context.read<TrainingStore>().photo(widget.exerciseId, widget.version);

  @override
  void didUpdateWidget(ExercisePhoto old) {
    super.didUpdateWidget(old);
    if (old.exerciseId != widget.exerciseId || old.version != widget.version) _photo = _fetch();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _photo,
        builder: (_, photo) => switch (photo.data) {
          final file? => Image.memory(file, fit: widget.fit, gaplessPlayback: true, excludeFromSemantics: true, errorBuilder: (_, _, _) => widget.instead),
          null => widget.instead,
        },
      );
}
