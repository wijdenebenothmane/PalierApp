import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/performer.dart';
import '../core/store.dart';
import '../features/form_guide.dart';
import '../moves/moves.dart';
import 'exercise_photo.dart';
import 'load_visual.dart';
import 'on_screen.dart';
import 'theme.dart';

/// The exercise in motion, to recognise it at a glance. Touch it to see how it is done.
/// Exercises the catalogue does not know show the photo an admin gave them, or the drawing of their equipment.
class ExerciseThumb extends StatelessWidget {
  const ExerciseThumb({super.key, required this.exerciseId, required this.name, required this.equipment, this.heavier = false, this.size = 60, this.opens = true});

  final String? exerciseId;
  final String name;
  final Equipment equipment;

  /// Marks an exercise that is ready for more weight.
  final bool heavier;
  final double size;

  /// Whether touching it opens the guide.
  final bool opens;

  @override
  Widget build(BuildContext context) {
    final (slug, photo) = context.select<TrainingStore?, (String?, String?)>((s) {
      final e = s?.exercises?.where((e) => e.id == exerciseId).firstOrNull;
      return (e?.slug, e?.picture);
    });
    final known = moves.containsKey(slug);
    final glyph = SizedBox.square(dimension: size, child: Center(child: LoadGlyph(equipment: equipment, heavier: heavier, size: size * 0.62)));
    if (!known && photo == null) return glyph;

    final picture = Stack(clipBehavior: Clip.none, children: [
      if (known)
        MoveTile(slug: slug!, size: size)
      else
        ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox.square(dimension: size, child: ExercisePhoto(exerciseId: exerciseId!, version: photo!, instead: glyph))),
      if (heavier)
        Positioned(
          right: -4, bottom: -4,
          child: Container(
            width: 22, height: 22,
            decoration: BoxDecoration(color: Palette.yellow, shape: BoxShape.circle, border: Border.all(color: context.c.panel, width: 2)),
            child: const Icon(Icons.arrow_upward, size: 14, color: Palette.onYellow),
          ),
        ),
    ]);
    if (!opens || !known) return ExcludeSemantics(child: picture);
    return Semantics(
      button: true,
      label: t('How to do it: $name', 'Comment faire : $name'),
      excludeSemantics: true,
      onTap: () => showFormGuide(context, slug: slug!, name: name, exerciseId: exerciseId),
      child: Tooltip(
        message: t('See how to do it', 'Voir le mouvement'),
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showFormGuide(context, slug: slug!, name: name, exerciseId: exerciseId),
          child: picture,
        ),
      ),
    );
  }
}

/// One line of a list of exercises.
class ExerciseRow extends StatelessWidget {
  const ExerciseRow({super.key, required this.thumb, required this.title, required this.subtitle, this.trailing, required this.onTap, this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 9)});

  final ExerciseThumb thumb;
  final String title, subtitle;
  final Widget? trailing;
  final VoidCallback onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: Row(children: [
            thumb,
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Type.strong),
                Text(subtitle, style: Type.small.copyWith(color: context.c.ink2)),
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
          ]),
        ),
      );
}

class MoveTile extends StatelessWidget {
  const MoveTile({super.key, required this.slug, required this.size, this.radius = 12});

  final String slug;
  final double size, radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: size, height: size,
          color: Palette.rubber,
          child: OnScreen(
            lazy: true,
            child: MovePicture(slug: slug),
          ),
        ),
      );
}

/// The animated picture of a movement, as large as its place, shown by whoever the user chose.
class MovePicture extends StatelessWidget {
  const MovePicture({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Performer.instance,
        builder: (context, _) => Image.asset(
          asset(slug, anime: Performer.instance.anime),
          fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => const SizedBox(),
        ),
      );

  static String asset(String slug, {required bool anime}) => 'assets/moves/${anime ? 'anime/' : ''}$slug.webp';
}
