import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/performer.dart';
import 'theme.dart';

/// Who shows the exercises: one face for each. Without [labels], only the faces, on the dark ground of the 3D view.
class CastPicker extends StatelessWidget {
  const CastPicker({super.key, this.labels = true, this.busy = false});

  final bool labels;

  /// The one just chosen is still on the way.
  final bool busy;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Performer.instance,
        builder: (context, _) => Row(
          mainAxisSize: labels ? MainAxisSize.max : MainAxisSize.min,
          children: [
            for (final cast in Performer.instance.casts)
              if (labels) Expanded(child: _face(context, cast)) else _face(context, cast),
          ],
        ),
      );

  Widget _face(BuildContext context, Cast cast) {
    final c = context.c, on = Performer.instance.cast == cast, size = labels ? 64.0 : 38.0, name = t(cast.label.$1, cast.label.$2);
    void choose() => Performer.instance.set(cast);
    return Semantics(
      button: true, selected: on, label: name, excludeSemantics: true, onTap: choose,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: choose,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 3, vertical: labels ? 6 : 3),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: context.still ? Duration.zero : const Duration(milliseconds: 180),
              width: size, height: size,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Palette.rubber,
                border: Border.all(width: 2.5, color: on ? (labels ? c.blue : const Color(0xFF8AB0FF)) : const Color(0x00000000)),
              ),
              child: Stack(fit: StackFit.expand, children: [
                if (cast == Cast.own)
                  const Icon(Icons.person, color: Colors.white)
                else
                  ClipOval(child: Image.asset('assets/figure/${cast.folder}face.webp', fit: BoxFit.cover, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => const Icon(Icons.person, color: Colors.white))),
                if (on && busy) const CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
              ]),
            ),
            if (labels) ...[
              const SizedBox(height: 6),
              Text(name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: Type.smallStrong.copyWith(color: on ? c.ink : c.ink2)),
            ],
          ]),
        ),
      ),
    );
  }
}
