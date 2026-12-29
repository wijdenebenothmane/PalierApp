import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import 'theme.dart';

/// What a swipe does, and what shows under the row meanwhile.
class SwipeAction {
  const SwipeAction(this.icon, this.label, this.color, this.run);

  SwipeAction.edit(BuildContext context, VoidCallback run) : this(Icons.edit_outlined, t('Edit', 'Modifier'), context.c.blue, run);
  SwipeAction.remove(BuildContext context, VoidCallback run) : this(Icons.delete_outline, t('Remove', 'Retirer'), context.c.red, run);
  SwipeAction.delete(BuildContext context, VoidCallback run) : this(Icons.delete_outline, t('Delete', 'Supprimer'), context.c.red, run);

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback run;
}

/// A row to push aside: to the right for one thing, to the left for another, which shows underneath.
/// Whatever a swipe does can also be done with a button: not everybody can swipe.
/// With [leaves] the row goes at once when pushed to the left, and [left] must take it off the list; otherwise it comes back to its place.
class SwipeRow extends StatelessWidget {
  const SwipeRow({required super.key, this.right, this.left, this.leaves = true, this.radius = 0, required this.child});

  final SwipeAction? right, left;
  final bool leaves;
  final double radius;
  final Widget child;

  Widget _under(BuildContext context, SwipeAction a, {bool end = false}) {
    final parts = [Icon(a.icon, color: context.c.panel), const SizedBox(width: 8), Text(a.label, style: Type.smallStrong.copyWith(color: context.c.panel))];
    return ColoredBox(
      color: a.color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(mainAxisAlignment: end ? MainAxisAlignment.end : MainAxisAlignment.start, children: end ? parts.reversed.toList() : parts),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final right = this.right, left = this.left;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Dismissible(
        key: ValueKey(key),
        direction: switch ((right, left)) {
          (null, null) => DismissDirection.none,
          (_, null) => DismissDirection.startToEnd,
          (null, _) => DismissDirection.endToStart,
          _ => DismissDirection.horizontal,
        },
        dismissThresholds: const {DismissDirection.startToEnd: 0.3, DismissDirection.endToStart: 0.3},
        movementDuration: context.still ? Duration.zero : const Duration(milliseconds: 200),
        background: right == null ? const SizedBox() : _under(context, right),
        secondaryBackground: right == null && left == null ? null : left == null ? const SizedBox() : _under(context, left, end: true),
        confirmDismiss: (direction) async {
          if (direction == DismissDirection.endToStart && leaves) return true;
          // Once the row is back in its place.
          scheduleMicrotask((direction == DismissDirection.startToEnd ? right : left)!.run);
          return false;
        },
        onDismissed: (_) => left!.run(),
        child: Material(color: context.c.panel, child: child),
      ),
    );
  }
}

/// Rows put in another order by their [Grip], inside a page that scrolls.
class SortableList extends StatelessWidget {
  const SortableList({super.key, required this.count, required this.onMove, required this.itemBuilder});

  final int count;
  final void Function(int from, int to) onMove;

  /// Each with its own key.
  final Widget Function(BuildContext context, int index) itemBuilder;

  @override
  Widget build(BuildContext context) => ReorderableListView.builder(
        shrinkWrap: true,
        primary: false,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: count,
        onReorderItem: onMove,
        proxyDecorator: (child, _, _) => Material(color: Colors.transparent, shadowColor: Colors.black54, elevation: 8, borderRadius: BorderRadius.circular(14), child: child),
        itemBuilder: itemBuilder,
      );
}

/// What to hold to move a row of a [SortableList]. Near an edge of the screen the page goes along.
class Grip extends StatefulWidget {
  const Grip({super.key, required this.index, required this.label});

  final int index;
  final String label;

  @override
  State<Grip> createState() => _GripState();
}

class _GripState extends State<Grip> {
  Timer? _timer;
  double _y = 0;

  /// The page, and not the list itself, which does not scroll.
  ScrollPosition? get _page {
    final list = Scrollable.maybeOf(context);
    return list == null ? null : (Scrollable.maybeOf(list.context) ?? list).position;
  }

  void _hold(ScrollPosition? page, double height) {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      final by = _y < 100 ? _y - 100 : _y > height - 140 ? _y - height + 140 : 0.0;
      if (page != null && by != 0) page.jumpTo((page.pixels + by / 7).clamp(page.minScrollExtent, page.maxScrollExtent));
    });
  }

  void _release() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (e) {
          _y = e.position.dy;
          _hold(_page, MediaQuery.sizeOf(context).height);
        },
        onPointerMove: (e) => _y = e.position.dy,
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        child: ReorderableDragStartListener(
          index: widget.index,
          child: Semantics(
            label: widget.label,
            child: MouseRegion(cursor: SystemMouseCursors.grab, child: SizedBox(width: 36, height: 48, child: Icon(Icons.drag_indicator, color: context.c.ink3))),
          ),
        ),
      );
}
