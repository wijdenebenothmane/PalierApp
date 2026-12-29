import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'rig.dart';
import 'space.dart';

/// The frame of a Smith machine around a bar that slides at [bar]. The posts stand at [post], along z.
void smith(Gear g, V3 bar, {double post = -0.46}) {
  for (final s in [1, -1]) {
    g
      ..rod(V3(s * 0.54, 0.03, bar.z), V3(s * 0.54, 1.98, bar.z), 0.018, Paints.steel)
      ..box(V3(s * 0.54, bar.y, bar.z), 0.06, 0.1, 0.07, Paints.dark)
      ..box(V3(s * 0.54, 0.025, post + 0.36), 0.1, 0.05, 0.9, Paints.frame)
      ..box(V3(s * 0.54, 1, post), 0.08, 2, 0.08, Paints.frame)
      ..rod(V3(s * 0.54, 1.98, bar.z), V3(s * 0.54, 1.98, post), 0.024, Paints.frame);
  }
  g.rod(V3(-0.54, 1.98, post), V3(0.54, 1.98, post), 0.024, Paints.frame);
}

/// A cable from [hand] to a pulley at the side, on its own post.
void tower(Gear g, V3 hand, V3 pulley) {
  final x = pulley.x + (pulley.x > 0 ? 0.08 : -0.08);
  g
    ..cable(hand, pulley)
    ..disc(pulley, V3.forward, 0.045, 0.03, Paints.dark)
    ..box(V3(x, 1.03, pulley.z), 0.09, 2.06, 0.09, Paints.frame)
    ..box(V3(x, 0.025, pulley.z), 0.16, 0.05, 0.5, Paints.frame);
}

/// A cable from [hand] to a pulley in front (or behind, when [z] is negative) at height [y], with its post and weights.
void pulley(Gear g, Take k, V3 hand, {double y = 0.16, double z = 0.6}) {
  final way = z > 0 ? 1 : -1;
  g
    ..cable(hand, V3(0, y, z))
    ..disc(V3(0, y, z), V3.left, 0.045, 0.03, Paints.dark)
    ..box(V3(0, 1, z + 0.1 * way), 0.09, 2, 0.09, Paints.frame)
    ..box(V3(0, 0.025, z + 0.12 * way), 0.5, 0.05, 0.36, Paints.frame)
    ..stack(V3(0, 0, z + 0.3 * way), k.t * 0.34);
}

/// A rope held by both hands, hooked at [link].
void rope(Gear g, Pose p, V3 link) {
  for (final s in [1, -1]) {
    g
      ..rod(p.grip(s) - (p.handle(s) * (s * 0.055)), p.grip(s) + p.handle(s) * (s * 0.055), 0.016, Paints.dark)
      ..rod(p.grip(s), link, 0.012, Paints.pad);
  }
}

/// A straight bar through both hands, [half] metres to each side.
V3 handlebar(Gear g, Pose p, double half) {
  final mid = (p.grip(1) + p.grip(-1)) * 0.5;
  g.rod(mid - V3(half, 0, 0), mid + V3(half, 0, 0), 0.015, Paints.steel);
  return mid;
}

/// The seat, pads and post of a lat pulldown, its cable down to [link].
void pulldown(Gear g, Take k, Pose p, V3 link) {
  g
    ..stool(p.hip)
    ..roller(V3(0, 0.665, 0.27), half: 0.22)
    ..rod(V3(0, 0.665, 0.27), V3(0, 0.665, 0.66), 0.02, Paints.frame)
    ..cable(link, V3(0, 2.02, 0.12))
    ..rod(V3(0, 2.05, 0.1), V3(0, 2.05, 0.68), 0.03, Paints.frame)
    ..disc(V3(0, 2.03, 0.12), V3.left, 0.05, 0.03, Paints.dark)
    ..box(V3(0, 1.04, 0.7), 0.09, 2.08, 0.09, Paints.frame)
    ..stack(V3(0, 0, 0.84), k.t * 0.4);
  g.outline.add(V3(0, 1.95, 0.1));
}

/// The bench, foot plate and post of a seated cable row, its cable to [link].
void rowing(Gear g, Take k, V3 link) {
  g
    ..pad(V3(0, 0.35, -0.3), V3(0, 0.35, 0.32), V3.up, width: 0.34)
    ..legs(V3(0, 0.28, -0.2))
    ..box(V3(0, 0.36, 0.9), 0.52, 0.34, 0.04, Paints.dark, r: M3.pitch(rad(8)))
    ..cable(link, V3(0, 0.62, 1.12))
    ..disc(V3(0, 0.6, 1.14), V3.left, 0.05, 0.03, Paints.dark)
    ..box(V3(0, 0.8, 1.22), 0.09, 1.6, 0.09, Paints.frame)
    ..stack(V3(0, 0, 1.38), k.t * 0.36);
}
