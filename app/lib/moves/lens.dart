import 'dart:math';
import 'dart:ui';

import 'pose.dart';
import 'props.dart';
import 'space.dart';

/// Where the viewer stands. [yaw] 0 faces the mannequin; positive walks towards its left side.
class Camera {
  const Camera({required this.yaw, this.pitch = 10, required this.centre, required this.reach});

  final double yaw, pitch;
  final V3 centre;

  /// Half the height of what must fit in the picture, in metres.
  final double reach;
}

/// A camera in front of a picture of a given size.
class Lens {
  Lens._(this.camera, this.size, this.f, this.r, this.u);

  factory Lens(Camera c, Size size) {
    final yaw = rad(c.yaw), pitch = rad(c.pitch);
    final f = V3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)), r = V3.up.cross(f).unit;
    return Lens._(c, size, f, r, f.cross(r));
  }

  final Camera camera;
  final Size size;

  /// From the target towards the viewer, to the right, and up.
  final V3 f, r, u;

  /// How far the viewer stands, in halves of the picture.
  static const distance = 6.5;

  double get far => camera.reach * distance;

  /// Pixels per metre at the target.
  late final double scale = min(size.width, size.height) / 2 / camera.reach;

  Offset project(V3 p) {
    final d = p - camera.centre, k = scale * far / (far - d.dot(f));
    return Offset(size.width / 2 + d.dot(r) * k, size.height / 2 - d.dot(u) * k);
  }

  /// Large equipment standing between the viewer and the mannequin fades, or a machine seen from the front would hide everything.
  /// Handles, dumbbells and other small things always stay solid.
  double opacity(Prop p, Pose pose) {
    if (p.solid.size * p.scale.x < 0.105) return 1;
    if (p.solid.plate) return 1 - 0.86 * _hidden(p, pose);
    final o = p.at(V3(0, p.scale.y == 1 ? 0 : p.scale.y / 2, 0)), h = mix(pose.hip, pose.chest.o, 0.5);
    final dx = o.x - h.x, dz = o.z - h.z, across = (dx * r.x + dz * r.z).abs();
    final flat = sqrt(f.x * f.x + f.z * f.z);
    if (flat < 0.1) return 1;
    final ahead = (dx * f.x + dz * f.z) / flat;
    final near = ((ahead - 0.34) / 0.20).clamp(0.0, 1.0), over = ((0.43 - across) / 0.22).clamp(0.0, 1.0);
    return 1 - 0.86 * near * over;
  }

  /// How much of the trunk or the head a plate stands in front of, from 0 to 1.
  double _hidden(Prop p, Pose pose) {
    final axis = p.at.r.y, slant = f.dot(axis);
    if (slant.abs() < 0.05) return 0;
    var most = 0.0;
    for (final q in [pose.hip, pose.abdomen.o, pose.chest.o, pose.shoulder(1), pose.shoulder(-1), pose.head(const V3(0, 0.10, 0))]) {
      // Where the line from this point to the viewer goes through the plate.
      final d = q - p.at.o, away = -d.dot(axis) / slant;
      if (away < 0.05) continue;
      most = max(most, ((p.solid.size + 0.09 - (d + f * away).length) / 0.12).clamp(0.0, 1.0));
    }
    return most;
  }
}
