import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'body.dart';
import 'pose.dart';
import 'props.dart';
import 'space.dart';

/// Everything visible at one instant.
class Shot {
  Shot(this.pose, this.gear);

  final Pose pose;
  final Gear gear;
}

/// Where the viewer stands. [yaw] 0 faces the mannequin; positive walks towards its left side.
class Camera {
  const Camera({required this.yaw, this.pitch = 10, required this.centre, required this.reach});

  final double yaw, pitch;
  final V3 centre;

  /// Half the height of what must fit in the picture, in metres.
  final double reach;
}

/// Draws the scene: moves the points, lights them, sorts the triangles from far to near and hands them to the canvas.
/// One instance per picture on screen: its buffers are reused from frame to frame.
class Stage {
  Stage(this.body);

  final BodyMesh body;

  var _xy = Float32List(0), _shadow = Float32List(0);
  var _depth = Float32List(0), _lit = Float32List(0);
  var _colours = Int32List(0);
  var _tri = Uint16List(0), _order = Uint16List(0), _shadowTri = Uint16List(0);
  var _key = Float32List(0);
  int _n = 0, _t = 0;
  double _bias = 0;

  /// Opacity of what is being placed, ready to go in front of a colour.
  int _alpha = 0xFF000000;
  final _count = Int32List(_buckets + 1);
  static const _buckets = 4096;

  // The camera, unpacked for speed.
  late double _rx, _ry, _rz, _ux, _uy, _uz, _fx, _fy, _fz, _cx, _cy, _cz, _scale, _midX, _midY, _far;

  static const _muscleCount = 19;
  final _glow = Float32List(_muscleCount), _glowColour = Int32List(_muscleCount);

  /// The key light, falling on the floor.
  static const _sunX = 0.30, _sunZ = -0.22;

  void _aim(Camera c, Size size) {
    final yaw = rad(c.yaw), pitch = rad(c.pitch);
    // From the target towards the viewer.
    final f = V3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch));
    final r = V3.up.cross(f).unit, u = f.cross(r);
    _rx = r.x;
    _ry = r.y;
    _rz = r.z;
    _ux = u.x;
    _uy = u.y;
    _uz = u.z;
    _fx = f.x;
    _fy = f.y;
    _fz = f.z;
    _cx = c.centre.x;
    _cy = c.centre.y;
    _cz = c.centre.z;
    _far = c.reach * 6.5;
    _scale = min(size.width, size.height) / 2 / c.reach;
    _midX = size.width / 2;
    _midY = size.height / 2;
  }

  Offset project(V3 p) {
    final x = p.x - _cx, y = p.y - _cy, z = p.z - _cz;
    final k = _scale * _far / (_far - (x * _fx + y * _fy + z * _fz));
    return Offset(_midX + (x * _rx + y * _ry + z * _rz) * k, _midY - (x * _ux + y * _uy + z * _uz) * k);
  }

  void _reserve(int points, int triangles) {
    if (_depth.length < points) {
      _xy = Float32List(points * 2);
      _shadow = Float32List(points * 2);
      _depth = Float32List(points);
      _lit = Float32List(points);
      _colours = Int32List(points);
    }
    if (_key.length < triangles) {
      _key = Float32List(triangles);
      _tri = Uint16List(triangles * 3);
      _order = Uint16List(triangles * 3);
      _shadowTri = Uint16List(triangles * 3);
    }
  }

  /// Places one point: position, light, colour and shadow.
  void _point(double x, double y, double z, double nx, double ny, double nz, double shade, double r, double g, double b) {
    final i = _n++;
    // Shadow on the floor.
    final h = y > 0 ? y : 0.0, sx = x + h * _sunX - _cx, sz = z + h * _sunZ - _cz, sy = -_cy;
    final sk = _scale * _far / (_far - (sx * _fx + sy * _fy + sz * _fz));
    _shadow[i * 2] = _midX + (sx * _rx + sy * _ry + sz * _rz) * sk;
    _shadow[i * 2 + 1] = _midY - (sx * _ux + sy * _uy + sz * _uz) * sk;

    final dx = x - _cx, dy = y - _cy, dz = z - _cz;
    final toward = dx * _fx + dy * _fy + dz * _fz;
    final k = _scale * _far / (_far - toward);
    _xy[i * 2] = _midX + (dx * _rx + dy * _ry + dz * _rz) * k;
    _xy[i * 2 + 1] = _midY - (dx * _ux + dy * _uy + dz * _uz) * k;
    _depth[i] = toward + _bias;

    // The lamp follows the viewer, up and to the left, so that muscles read from every angle.
    final a = nx * _rx + ny * _ry + nz * _rz, c = nx * _ux + ny * _uy + nz * _uz, d = nx * _fx + ny * _fy + nz * _fz;
    final key = -0.46 * a + 0.66 * c + 0.59 * d;
    final fill = 0.80 * a - 0.10 * c + 0.59 * d;
    final edge = d < 0 ? 1.0 : 1 - d;
    var light = 0.25 + 0.10 * ny + (key > 0 ? 0.80 * key : 0) + (fill > 0 ? 0.13 * fill : 0);
    light *= 0.45 + 0.55 * shade;
    final rim = 46 * edge * edge * edge * (c > 0 ? 0.45 + 0.55 * c : 0.45);
    _lit[i] = light;
    final red = r * light + rim, green = g * light + rim, blue = b * light * 1.03 + rim * 1.12;
    _colours[i] = _alpha | (red > 255 ? 255 : red.toInt()) << 16 | (green > 255 ? 255 : green.toInt()) << 8 | (blue > 255 ? 255 : blue.toInt());
  }

  void _triangles(Uint16List from, int base, {bool flip = false}) {
    final n = from.length;
    for (var i = 0; i < n; i += 3) {
      final a = base + from[i], b = base + from[i + (flip ? 2 : 1)], c = base + from[i + (flip ? 1 : 2)];
      final o = _t * 3;
      _tri[o] = a;
      _tri[o + 1] = b;
      _tri[o + 2] = c;
      _t++;
    }
  }

  void _solid(Prop p) {
    final base = _n, m = p.at.r, o = p.at.o, s = p.scale, points = p.solid.points, normals = p.solid.normals;
    final r = (p.colour >> 16 & 255).toDouble(), g = (p.colour >> 8 & 255).toDouble(), b = (p.colour & 255).toDouble();
    for (var i = 0; i < points.length; i += 3) {
      final x = points[i] * s.x, y = points[i + 1] * s.y, z = points[i + 2] * s.z, a = normals[i], c = normals[i + 1], d = normals[i + 2];
      _point(m.x.x * x + m.y.x * y + m.z.x * z + o.x, m.x.y * x + m.y.y * y + m.z.y * z + o.y, m.x.z * x + m.y.z * y + m.z.z * z + o.z,
          m.x.x * a + m.y.x * c + m.z.x * d, m.x.y * a + m.y.y * c + m.z.y * d, m.x.z * a + m.y.z * c + m.z.z * d, 1, r, g, b);
    }
    _triangles(p.solid.triangles, base);
  }

  /// Large equipment standing between the viewer and the mannequin fades, or a machine seen from the front would hide everything.
  /// Handles, dumbbells and other small things always stay solid.
  int _opacity(Prop p, Pose pose) {
    if (p.solid.size * p.scale.x < 0.105) return 255;
    if (p.solid.plate) return (255 * (1 - 0.86 * _hidden(p, pose))).round();
    final o = p.at(V3(0, p.scale.y == 1 ? 0 : p.scale.y / 2, 0)), h = mix(pose.hip, pose.chest.o, 0.5);
    final dx = o.x - h.x, dz = o.z - h.z, across = (dx * _rx + dz * _rz).abs();
    final flat = sqrt(_fx * _fx + _fz * _fz);
    if (flat < 0.1) return 255;
    final ahead = (dx * _fx + dz * _fz) / flat;
    final near = ((ahead - 0.34) / 0.20).clamp(0.0, 1.0), over = ((0.43 - across) / 0.22).clamp(0.0, 1.0);
    return (255 * (1 - 0.86 * near * over)).round();
  }

  /// How much of the trunk or the head a plate stands in front of, from 0 to 1.
  double _hidden(Prop p, Pose pose) {
    final view = V3(_fx, _fy, _fz), axis = p.at.r.y, slant = view.dot(axis);
    if (slant.abs() < 0.05) return 0;
    var most = 0.0;
    for (final q in [pose.hip, pose.abdomen.o, pose.chest.o, pose.shoulder(1), pose.shoulder(-1), pose.head(const V3(0, 0.10, 0))]) {
      // Where the line from this point to the viewer goes through the plate.
      final d = q - p.at.o, away = -d.dot(axis) / slant;
      if (away < 0.05) continue;
      most = max(most, ((p.solid.size + 0.09 - (d + view * away).length) / 0.12).clamp(0.0, 1.0));
    }
    return most;
  }

  static const _materials = [Paints.skin, Paints.shorts, Paints.shoe, Paints.sole];

  void _part(BodyPart part, List<Frame> frames, {bool mirror = false}) {
    final base = _n, points = part.points, normals = part.normals, side = mirror ? -1.0 : 1.0, bends = frames.length > 1;
    for (var i = 0, k = 0; i < part.length; i++, k += 3) {
      final x = points[k] * side, y = points[k + 1], z = points[k + 2], a = normals[k] * side, c = normals[k + 1], d = normals[k + 2];
      final f = frames[bends ? part.first[i] : 0], m = f.r, o = f.o;
      // The torso is sculpted in one piece: bring the point to the bone it follows.
      final local = bends ? y - _restHeight[part.first[i]] : y;
      var px = m.x.x * x + m.y.x * local + m.z.x * z + o.x, py = m.x.y * x + m.y.y * local + m.z.y * z + o.y, pz = m.x.z * x + m.y.z * local + m.z.z * z + o.z;
      var nx = m.x.x * a + m.y.x * c + m.z.x * d, ny = m.x.y * a + m.y.y * c + m.z.y * d, nz = m.x.z * a + m.y.z * c + m.z.z * d;
      final w = part.blend[i];
      if (w > 0) {
        final f2 = frames[part.first[i] + 1], q = f2.r, l = y - _restHeight[part.first[i] + 1], v = 1 - w;
        px = px * v + w * (q.x.x * x + q.y.x * l + q.z.x * z + f2.o.x);
        py = py * v + w * (q.x.y * x + q.y.y * l + q.z.y * z + f2.o.y);
        pz = pz * v + w * (q.x.z * x + q.y.z * l + q.z.z * z + f2.o.z);
        nx = nx * v + w * (q.x.x * a + q.y.x * c + q.z.x * d);
        ny = ny * v + w * (q.x.y * a + q.y.y * c + q.z.y * d);
        nz = nz * v + w * (q.x.z * a + q.y.z * c + q.z.z * d);
      }
      final base = _materials[part.material[i]], region = part.region[i];
      var r = (base >> 16 & 255).toDouble(), g = (base >> 8 & 255).toDouble(), b = (base & 255).toDouble();
      final glow = _glow[region] * part.strength[i];
      if (glow > 0) {
        final to = _glowColour[region];
        r += ((to >> 16 & 255) - r) * glow;
        g += ((to >> 8 & 255) - g) * glow;
        b += ((to & 255) - b) * glow;
      }
      _point(px, py, pz, nx, ny, nz, part.shade[i], r, g, b);
    }
    _triangles(part.triangles, base, flip: mirror);
  }

  /// Where two parts meet in a joint, one must always win, or the seam looks chewed. Metres towards the viewer.
  static const _front = {Bone.head: -0.022, Bone.upperArm: 0.018, Bone.forearm: 0.004, Bone.fist: 0.0, Bone.palm: 0.0, Bone.thigh: 0.002, Bone.shin: -0.016, Bone.foot: 0.004};

  static const _restHeight = [0.0, 0.10, 0.25];

  /// [glow] says which muscles light up: colour and strength from 0 to 1.
  void paint(Canvas canvas, Size size, Shot shot, Camera camera, {Map<Region, (int, double)> glow = const {}, bool floor = true}) {
    _aim(camera, size);
    _glow.fillRange(0, _muscleCount, 0);
    glow.forEach((region, look) {
      _glow[region.index] = look.$2;
      _glowColour[region.index] = look.$1;
    });

    var points = 0, triangles = 0;
    for (final p in shot.gear.items) {
      points += p.solid.points.length ~/ 3;
      triangles += p.solid.triangles.length ~/ 3;
    }
    for (final p in body.parts) {
      points += p.length * 2;
      triangles += p.triangles.length ~/ 3 * 2;
    }
    _reserve(points, triangles);
    _n = _t = 0;

    _bias = 0;
    final pose = shot.pose;
    for (final item in shot.gear.items) {
      _alpha = _opacity(item, pose) << 24;
      _solid(item);
    }
    _alpha = 0xFF000000;
    for (final part in body.parts) {
      _bias = _front[part.bone] ?? 0;
      switch (part.bone) {
        case Bone.pelvis || Bone.abdomen || Bone.chest:
          _part(part, [pose.pelvis, pose.abdomen, pose.chest]);
        case Bone.head:
          _part(part, [pose.head]);
        case final bone:
          for (final (i, mirror) in const [(0, false), (1, true)]) {
            final arm = pose.limbs[i], leg = pose.legFrames[i];
            final frame = switch (bone) {
              Bone.upperArm => arm.upper,
              Bone.forearm => arm.fore,
              Bone.fist => arm.open ? null : arm.hand,
              Bone.palm => arm.open ? arm.hand : null,
              Bone.thigh => leg.thigh,
              Bone.shin => leg.shin,
              _ => leg.foot,
            };
            if (frame != null) _part(part, [frame], mirror: mirror);
          }
      }
    }

    if (floor) _paintFloor(canvas);
    _paintShadow(canvas, size);
    _paintTriangles(canvas);
  }

  void _paintFloor(Canvas canvas) {
    Path ring(double radius) {
      final path = Path();
      for (var i = 0; i < 48; i++) {
        final a = 2 * pi * i / 48, p = project(V3(_cx + radius * cos(a), 0, _cz + radius * sin(a)));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      return path..close();
    }

    final radius = _far / 6.5 * 1.02;
    canvas.drawPath(ring(radius), Paint()..color = const Color(0xFF283036));
    canvas.drawPath(ring(radius), Paint()..color = const Color(0xFF39444C)..style = PaintingStyle.stroke..strokeWidth = 1.2);
  }

  void _paintShadow(Canvas canvas, Size size) {
    var used = 0;
    for (var i = 0; i < _t; i++) {
      final a = _tri[i * 3], b = _tri[i * 3 + 1], c = _tri[i * 3 + 2];
      final ax = _shadow[a * 2], ay = _shadow[a * 2 + 1];
      // Half of the triangles are enough: the shadow of the far side is the same.
      if ((_shadow[b * 2] - ax) * (_shadow[c * 2 + 1] - ay) - (_shadow[b * 2 + 1] - ay) * (_shadow[c * 2] - ax) <= 0) continue;
      _shadowTri[used++] = a;
      _shadowTri[used++] = b;
      _shadowTri[used++] = c;
    }
    if (used == 0) return;
    canvas.saveLayer(Offset.zero & size, Paint()..color = const Color(0x73000000));
    final vertices = Vertices.raw(VertexMode.triangles, Float32List.sublistView(_shadow, 0, _n * 2), indices: Uint16List.sublistView(_shadowTri, 0, used));
    canvas.drawVertices(vertices, BlendMode.src, Paint()..color = const Color(0xFF0B0E10));
    canvas.restore();
    vertices.dispose();
  }

  void _paintTriangles(Canvas canvas) {
    var kept = 0;
    var near = -1e9, far = 1e9;
    for (var i = 0; i < _t; i++) {
      final a = _tri[i * 3], b = _tri[i * 3 + 1], c = _tri[i * 3 + 2];
      final ax = _xy[a * 2], ay = _xy[a * 2 + 1];
      final area = (_xy[b * 2] - ax) * (_xy[c * 2 + 1] - ay) - (_xy[b * 2 + 1] - ay) * (_xy[c * 2] - ax);
      if (area >= 0) continue;
      final d = _depth[a] + _depth[b] + _depth[c];
      if (d > near) near = d;
      if (d < far) far = d;
      _key[kept] = d;
      final o = kept * 3;
      _tri[o] = a;
      _tri[o + 1] = b;
      _tri[o + 2] = c;
      kept++;
    }
    if (kept == 0) return;
    // Far to near, by counting sort: thousands of triangles, sixty times a second.
    final k = (_buckets - 1) / max(1e-6, near - far);
    _count.fillRange(0, _buckets + 1, 0);
    for (var i = 0; i < kept; i++) {
      _count[((_key[i] - far) * k).toInt() + 1]++;
    }
    for (var i = 0; i < _buckets; i++) {
      _count[i + 1] += _count[i];
    }
    for (var i = 0; i < kept; i++) {
      final at = _count[((_key[i] - far) * k).toInt()]++ * 3, o = i * 3;
      _order[at] = _tri[o];
      _order[at + 1] = _tri[o + 1];
      _order[at + 2] = _tri[o + 2];
    }
    final vertices = Vertices.raw(VertexMode.triangles, Float32List.sublistView(_xy, 0, _n * 2),
        colors: Int32List.sublistView(_colours, 0, _n), indices: Uint16List.sublistView(_order, 0, kept * 3));
    canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
  }
}
