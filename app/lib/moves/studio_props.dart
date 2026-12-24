import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';

import 'actor.dart';
import 'figure_mesh.dart';
import 'props.dart';

/// Shapes and materials of the equipment and the floor, for studio.dart.
class PropMaker {
  PropMaker._(this._grain, this._leather, this._bar, this._barFinish, this.floorLook, this._prints);

  final Texture2D _grain, _leather, _bar, _barFinish;
  final Map<double, Texture2D> _prints;
  final PhysicallyBasedMaterial floorLook;

  static Future<PropMaker> make() async {
    final random = Random(7);
    final (bar, finish) = _barPixels();
    return PropMaker._(
      Texture2D.fromPixels(_relief(128, _noise(128, random, 3), 0.55), 128, 128, content: TextureContent.normal),
      Texture2D.fromPixels(_relief(192, _cells(192, 13, random), 2.4), 192, 192, content: TextureContent.normal),
      Texture2D.fromPixels(bar, 4, 512),
      Texture2D.fromPixels(finish, 4, 512, content: TextureContent.data),
      PhysicallyBasedMaterial()
        ..baseColorTexture = Texture2D.fromPixels(_flecks(512, random), 512, 512)
        ..normalTexture = Texture2D.fromPixels(_relief(256, _noise(256, random, 2), 0.9), 256, 256, content: TextureContent.normal)
        ..metallicFactor = 0
        ..roughnessFactor = 0.86
        ..alphaMode = AlphaMode.blend,
      await _faces(),
    );
  }

  // ── Materials ──

  final _looks = <(int, double, Shape), PhysicallyBasedMaterial>{};

  PhysicallyBasedMaterial look(Prop p) => _looks[(p.colour, p.kg, p.solid.shape)] ??= () {
        final m = PhysicallyBasedMaterial()..setBaseColor(Rgba.fromArgb32(0xFF000000 | p.colour));
        void set(double metal, double rough, [Texture2D? relief, double depth = 1]) => m
          ..metallicFactor = metal
          ..roughnessFactor = rough
          ..normalTexture = relief
          ..normalScale = depth;
        if (_prints[p.kg] case final print?) {
          set(0, 0.5, _grain, 0.35);
          return m
            ..setBaseColor(Rgba.white)
            ..baseColorTexture = print;
        }
        switch (p.colour) {
          case Paints.steel:
            set(1, 0.30);
            if (p.solid.shape == Shape.rod) {
              m
                ..setBaseColor(Rgba.white)
                ..baseColorTexture = _bar
                ..roughnessFactor = 1
                ..metallicRoughnessTexture = _barFinish;
            } else {
              m.setBaseColor(const Rgba.fromArgb32(0xFFC6CED3));
            }
          case Paints.dark:
            set(0.85, 0.42);
          case Paints.frame:
            set(0.25, 0.46, _grain, 0.5);
          case Paints.pad:
            m.setBaseColor(const Rgba.fromArgb32(0xFF2A3238));
            set(0, 0.50, _leather, 0.8);
          case Paints.rubber || Paints.iron:
            m.setBaseColor(const Rgba.fromArgb32(0xFF343D43));
            set(0.15, 0.62, _grain, 0.9);
          default:
            set(0, 0.5, _grain, 0.35);
        }
        return m;
      }();

  /// The same material, but see-through.
  static PhysicallyBasedMaterial copy(PhysicallyBasedMaterial m) => PhysicallyBasedMaterial()
    ..baseColorFactor = m.baseColorFactor.clone()
    ..baseColorTexture = m.baseColorTexture
    ..metallicFactor = m.metallicFactor
    ..roughnessFactor = m.roughnessFactor
    ..metallicRoughnessTexture = m.metallicRoughnessTexture
    ..normalTexture = m.normalTexture
    ..normalScale = m.normalScale
    ..alphaMode = AlphaMode.blend;

  // ── Shapes ──

  final _shapes = <Solid, MeshGeometry>{};
  late final _rod = _lathe([
    [(0, 0), (1, 0)],
    [(1, 0), (1, 1)],
    [(1, 1), (0, 1)],
  ], 28, tall: true);
  late final _ball = _lathe([
    [for (var i = 0; i <= 20; i++) (sin(pi * i / 20), -cos(pi * i / 20))],
  ], 36);

  MeshGeometry geometry(Prop p) => switch (p.solid.shape) {
        Shape.rod => _rod,
        Shape.ball => _ball,
        Shape.box => _shapes[p.solid] ??= _box(p.solid.measures),
        Shape.disc => _shapes[p.solid] ??= _disc(p.solid.measures[0], p.solid.measures[1]),
      };

  static List<(double, double)> _round(double r, double y, double edge, {required bool up}) => [
        for (var i = 0; i <= 5; i++)
          if (up) (r - edge + edge * sin(pi / 2 * i / 5), y - edge + edge * cos(pi / 2 * i / 5)) else (r - edge + edge * cos(pi / 2 * i / 5), y + edge - edge * sin(pi / 2 * i / 5)),
      ];

  /// A bumper plate has a raised rim and hub around a hollow web; small discs only a rounded edge.
  static MeshGeometry _disc(double r, double thickness) {
    final h = thickness / 2, edge = min(0.009, h * 0.55);
    if (r < 0.07) {
      return _lathe([
        [(0, -h), (r * 0.62, -h)],
        [(r * 0.62, -h), (r * 0.70, -h * 0.97), ..._round(r, -h, edge, up: false).reversed],
        [_round(r, -h, edge, up: false).first, _round(r, h, edge, up: true).last],
        [..._round(r, h, edge, up: true).reversed, (r * 0.70, h * 0.97), (r * 0.62, h)],
        [(r * 0.62, h), (0, h)],
      ], 48);
    }
    final web = h * 0.62, hub = r * 0.34;
    List<List<(double, double)>> face(double s) => [
          [(0, s * h * 0.96), (hub, s * h * 0.96)],
          [(hub, s * h * 0.96), (hub + r * 0.05, s * web)],
          [(hub + r * 0.05, s * web), (r * 0.76, s * web)],
          [(r * 0.76, s * web), (r * 0.81, s * h)],
          [(r * 0.81, s * h), if (s < 0) ..._round(r, -h, edge, up: false).reversed else ..._round(r, h, edge, up: true)],
        ];
    return _lathe([
      ...face(-1),
      [_round(r, -h, edge, up: false).first, _round(r, h, edge, up: true).last],
      for (final part in face(1).reversed) part.reversed.toList(),
    ], 72);
  }

  /// Turns outlines, given as (radius, height) from bottom to top, around y. Corners between two outlines stay sharp.
  /// Pictures lie flat on it, seen from above and from below; [tall] ones run along y instead.
  static MeshGeometry _lathe(List<List<(double, double)>> outlines, int around, {bool tall = false}) {
    final p = <double>[], n = <double>[], uv = <double>[], t = <int>[];
    final reach = outlines.expand((o) => o).map((q) => q.$1).reduce(max);
    for (final line in outlines) {
      final base = p.length ~/ 3;
      for (var j = 0; j < line.length; j++) {
        final (a, b) = (line[max(0, j - 1)], line[min(line.length - 1, j + 1)]);
        var (out, up) = (b.$2 - a.$2, a.$1 - b.$1);
        final l = sqrt(out * out + up * up);
        (out, up) = l < 1e-9 ? (0.0, 1.0) : (out / l, up / l);
        final (r, y) = line[j];
        for (var i = 0; i <= around; i++) {
          final c = cos(2 * pi * i / around), s = sin(2 * pi * i / around);
          p.addAll([r * c, y, r * s]);
          n.addAll([out * c, up, out * s]);
          uv.addAll(tall ? [i / around, y] : [0.5 - (up >= 0 ? 1 : -1) * r * c / reach / 2, 0.5 - r * s / reach / 2]);
        }
      }
      for (var j = 0; j < line.length - 1; j++) {
        for (var i = 0; i < around; i++) {
          final a = base + j * (around + 1) + i, b = a + 1, c = a + around + 1, d = c + 1;
          t.addAll([a, c, d, a, d, b]);
        }
      }
    }
    return _mesh(p, n, uv, t);
  }

  static MeshGeometry _box(List<double> measures) {
    final half = [for (final m in measures.take(3)) m / 2], r = min(measures[3], half.reduce(min) * 0.98);
    final p = <double>[], n = <double>[], uv = <double>[], t = <int>[];
    // Even steps around the rounding.
    final bend = [for (var i = 0; i <= 3; i++) r * tan(pi / 4 * i / 3)];
    for (var axis = 0; axis < 3; axis++) {
      final u = (axis + 1) % 3, v = (axis + 2) % 3;
      List<double> ticks(double h) => [for (final b in bend.reversed) -h + r - b, for (final b in bend) h - r + b];
      final us = ticks(half[u]), vs = ticks(half[v]);
      for (final side in [1, -1]) {
        final base = p.length ~/ 3;
        for (final a in us) {
          for (final b in vs) {
            final q = [0.0, 0.0, 0.0]..[axis] = side * half[axis]..[u] = a..[v] = b;
            final c = [for (var i = 0; i < 3; i++) q[i].clamp(-half[i] + r, half[i] - r).toDouble()], m = [for (var i = 0; i < 3; i++) q[i] - c[i]];
            final l = sqrt(m[0] * m[0] + m[1] * m[1] + m[2] * m[2]);
            for (var i = 0; i < 3; i++) {
              n.add(m[i] / l);
              p.add(c[i] + m[i] / l * r);
            }
            uv.addAll([a / 0.16, b / 0.16]);
          }
        }
        for (var i = 0; i < us.length - 1; i++) {
          for (var j = 0; j < vs.length - 1; j++) {
            final a = base + i * vs.length + j, b = a + vs.length;
            t.addAll(side > 0 ? [a, b, b + 1, a, b + 1, a + 1] : [a, b + 1, b, a, a + 1, b + 1]);
          }
        }
      }
    }
    return _mesh(p, n, uv, t);
  }

  static MeshGeometry _mesh(List<double> p, List<double> n, List<double> uv, List<int> t, [List<double>? colours]) => MeshGeometry.fromArrays(
      positions: Float32List.fromList(p),
      normals: Float32List.fromList(n),
      texCoords: Float32List.fromList(uv),
      colors: colours == null ? null : Float32List.fromList(colours),
      indices: t);

  /// The rubber floor, one unit around: solid under the mannequin, fading out towards its edge.
  late final floor = () {
    final p = <double>[], n = <double>[], uv = <double>[], c = <double>[], t = <int>[];
    const rings = [0.0, 0.35, 0.6, 0.7, 0.78, 0.85, 0.91, 0.96, 1.0], around = 64;
    for (final (j, r) in rings.indexed) {
      final clear = ((r - 0.55) / 0.45).clamp(0.0, 1.0), solid = 1 - clear * clear * (3 - 2 * clear);
      for (var i = 0; i <= around; i++) {
        final a = 2 * pi * i / around;
        p.addAll([r * cos(a), 0, r * sin(a)]);
        n.addAll([0, 1, 0]);
        uv.addAll([r * cos(a) * 1.4, r * sin(a) * 1.4]);
        c.addAll([1, 1, 1, solid]);
        if (j == 0 || i == around) continue;
        final q = j * (around + 1) + i, inner = q - around - 1;
        t.addAll([inner, inner + 1, q + 1, inner, q + 1, q]);
      }
    }
    return _mesh(p, n, uv, t, c);
  }();

  // ── Pictures ──

  /// Smooth noise that repeats, from 0 to 1; [cell] is the size of its grains in pixels.
  static Float64List _noise(int size, Random random, int cell) {
    final g = size ~/ cell, dots = [for (var i = 0; i < g * g; i++) random.nextDouble()], out = Float64List(size * size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final u = x * g / size, v = y * g / size, i = u.floor(), j = v.floor();
        double soft(double k) => k * k * (3 - 2 * k);
        final a = soft(u - i), b = soft(v - j);
        double at(int p, int q) => dots[(q % g) * g + p % g];
        out[y * size + x] = (at(i, j) * (1 - a) + at(i + 1, j) * a) * (1 - b) + (at(i, j + 1) * (1 - a) + at(i + 1, j + 1) * a) * b;
      }
    }
    return out;
  }

  /// The grain of leather: small cushions with creases between them. Repeats too.
  static Float64List _cells(int size, int across, Random random) {
    final seeds = [for (var i = 0; i < across * across; i++) (random.nextDouble(), random.nextDouble())], out = Float64List(size * size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final u = x * across / size, v = y * across / size, i = u.floor(), j = v.floor();
        var (first, second) = (9.0, 9.0);
        for (var q = j - 1; q <= j + 1; q++) {
          for (var p = i - 1; p <= i + 1; p++) {
            final s = seeds[(q % across) * across + p % across], dx = p + s.$1 - u, dy = q + s.$2 - v, d = sqrt(dx * dx + dy * dy);
            if (d < first) {
              second = first;
              first = d;
            } else if (d < second) {
              second = d;
            }
          }
        }
        out[y * size + x] = min(1, (second - first) * 2.6);
      }
    }
    return out;
  }

  static Uint8List _relief(int size, Float64List height, double depth) {
    final out = Uint8List(size * size * 4);
    for (var y = 0, o = 0; y < size; y++) {
      for (var x = 0; x < size; x++, o += 4) {
        double at(int p, int q) => height[(q % size) * size + p % size];
        final a = (at(x - 1, y) - at(x + 1, y)) * depth, b = (at(x, y + 1) - at(x, y - 1)) * depth, l = sqrt(a * a + b * b + 1);
        out[o] = (128 + 127 * a / l).round();
        out[o + 1] = (128 + 127 * b / l).round();
        out[o + 2] = (128 + 127 / l).round();
        out[o + 3] = 255;
      }
    }
    return out;
  }

  /// A barbell from end to end: rough where hands go, polished elsewhere, with the rings that tell where to hold it.
  static (Uint8List, Uint8List) _barPixels() {
    final colour = Uint8List(4 * 512 * 4), finish = Uint8List(4 * 512 * 4);
    for (var y = 0, o = 0; y < 512; y++) {
      final out = (y / 511 - 0.5).abs() * 2; // from the middle to the end
      final grip = (out > 0.10 && out < 0.60) && (out - 0.405).abs() > 0.006 || out < 0.06;
      for (var x = 0; x < 4; x++, o += 4) {
        final (r, g, b) = grip ? (150, 158, 164) : (200, 208, 213);
        colour.setAll(o, [r, g, b, 255]);
        finish.setAll(o, [0, grip ? 118 : 62, 255, 255]);
      }
    }
    return (colour, finish);
  }

  /// Black rubber tiles with flecks of grey and blue.
  static Uint8List _flecks(int size, Random random) {
    final out = Uint8List(size * size * 4);
    for (var i = 0, o = 0; i < size * size; i++, o += 4) {
      final k = random.nextInt(7);
      out.setAll(o, [40 + k, 48 + k, 54 + k, 255]);
    }
    for (var f = 0; f < 2600; f++) {
      final x = random.nextInt(size), y = random.nextInt(size), blue = random.nextInt(4) == 0, k = 24 + random.nextInt(46);
      final colour = blue ? [34 + k ~/ 3, 62 + k ~/ 2, 110 + k, 255] : [50 + k, 58 + k, 64 + k, 255];
      for (var d = 0; d < 2 + random.nextInt(5); d++) {
        out.setAll(((y + random.nextInt(3)) % size * size + (x + random.nextInt(3)) % size) * 4, colour);
      }
    }
    return out;
  }

  /// The faces of the plates, painted by tools/mannequin/plates.py.
  static Future<Map<double, Texture2D>> _faces() async {
    const kinds = [25.0, 20.0, 15.0, 10.0, 5.0];
    final all = await SkinPaint.pixels(await Actor.usual.file('plates.webp')), size = sqrt(all.length / 4 / kinds.length).round(), wide = size * kinds.length;
    return {
      for (final (i, kg) in kinds.indexed)
        kg: () {
          final face = Uint8List(size * size * 4);
          for (var y = 0; y < size; y++) {
            face.setRange(y * size * 4, (y + 1) * size * 4, all, (y * wide + i * size) * 4);
          }
          return Texture2D.fromPixels(face, size, size);
        }(),
    };
  }
}
