import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Lets animations inside [child] run only while it can be seen: scrolled away, or under a sheet or another page, they cost nothing.
class OnScreen extends StatefulWidget {
  const OnScreen({super.key, this.lazy = false, required this.child});

  /// Builds [child] only once it has come into view, so that pictures far down a list are not fetched for nothing.
  /// The place must have a size of its own.
  final bool lazy;
  final Widget child;

  @override
  State<OnScreen> createState() => _OnScreenState();
}

class _OnScreenState extends State<OnScreen> {
  ScrollPosition? _position;
  bool _visible = false, _seen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.removeListener(_check);
      _position = position?..addListener(_check);
    }
    _checkSoon();
  }

  @override
  void didUpdateWidget(OnScreen old) {
    super.didUpdateWidget(old);
    _checkSoon();
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    super.dispose();
  }

  void _checkSoon() => SchedulerBinding.instance.addPostFrameCallback((_) => _check());

  void _check() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    final visible = viewport == null || MatrixUtils.transformRect(box.getTransformTo(viewport), Offset.zero & box.size).overlaps(viewport.paintBounds.inflate(60));
    if (visible == _visible) return;
    // A scroll can report its new position in the middle of a layout.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) return _checkSoon();
    setState(() {
      _visible = visible;
      _seen |= visible;
    });
  }

  @override
  Widget build(BuildContext context) => TickerMode(enabled: _visible && (ModalRoute.isCurrentOf(context) ?? true), child: widget.lazy && !_seen ? const SizedBox.expand() : widget.child);
}
