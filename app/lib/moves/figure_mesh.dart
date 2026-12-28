import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'actor.dart';
import 'body.dart';
import 'figure.dart';
import 'lens.dart';
import 'move.dart';
import 'pose.dart';
import 'space.dart';

/// The sculpted body, ready for the graphics chip: written by tools/mannequin/export.py for the left half, completed here, or
/// by own_figure.py and people_paint.py as a whole.
class FigureMesh {
  FigureMesh._(this.points, this.vertices, this.triangles, this._fingers, this.build);

  final int points;

  /// For each point: place 3, normal 3, picture 2 + 2, colour 4, tangent 4, joints 4, weights 4.
  final Float32List vertices;
  final Uint16List triangles;

  /// Finger joints in the space of the left hand: as sculpted, closed around a bar, open.
  final List<List<Frame>> _fingers;

  /// Of the body it was made for, see [Actor.build].
  final Build build;

  static const stride = 26;
  static final _middle = Middle.values.length, _side = Side.values.length + fingerJoints;
  static final joints = _middle + 2 * _side;

  factory FigureMesh.parse(ByteData data, {Build build = usualBuild}) {
    // Whole figures with more than 65535 triangles are PLF3: their number comes last, as four bytes.
    final kind = data.getUint32(0), many = kind == 0x504C4633;
    final halves = switch (kind) { 0x504C4631 => 2, 0x504C4632 || 0x504C4633 => 1, _ => throw const FormatException('Not a figure file') };
    final n = data.getUint16(4, Endian.little), t = many ? data.getUint32(8, Endian.little) : data.getUint16(6, Endian.little);
    final counts = many ? 6 : 8;
    if (data.getUint8(counts) != _middle || data.getUint8(counts + 1) != _side) throw const FormatException('The figure has other joints than figure.dart');
    var at = many ? 12 : 10;
    int i16() => data.getInt16((at += 2) - 2, Endian.little);
    V3 direction() {
      final x = i16() / 32767, y = i16() / 32767, z = 1 - x.abs() - y.abs();
      if (z >= 0) return V3(x, y, z).unit;
      return V3((1 - y.abs()) * (x < 0 ? -1 : 1), (1 - x.abs()) * (y < 0 ? -1 : 1), z).unit;
    }

    final v = Float32List(halves * n * stride);
    for (var i = 0, o = 0; i < n; i++, o += stride) {
      v[o] = i16() / 16000;
      v[o + 1] = i16() / 16000;
      v[o + 2] = i16() / 16000;
      v.fillRange(o + 10, o + 14, 1);
    }
    for (final slot in const [3, 14]) {
      for (var i = 0, o = slot; i < n; i++, o += stride) {
        final d = direction();
        v[o] = d.x;
        v[o + 1] = d.y;
        v[o + 2] = d.z;
      }
    }
    for (var i = 0, o = 6; i < n; i++, o += stride) {
      v[o] = v[o + 2] = data.getUint16(at, Endian.little) / 65535;
      v[o + 1] = v[o + 3] = data.getUint16(at + 2, Endian.little) / 65535;
      at += 4;
    }
    for (final (slot, unit) in const [(18, 1.0), (22, 1 / 255)]) {
      for (var i = 0, o = slot; i < n; i++, o += stride) {
        for (var k = 0; k < 4; k++) {
          v[o + k] = data.getUint8(at++) * unit;
          if (slot == 18 && v[o + k] >= joints) throw const FormatException('A point without its joint');
        }
      }
    }
    for (var i = 0, o = 17; i < n; i++, o += stride) {
      v[o] = data.getUint8(at++) == 1 ? 1 : -1;
    }

    // The other half, if it is not there: the same in a mirror, following the joints of the other side.
    final half = n * stride;
    if (halves == 2) v.setRange(half, 2 * half, v);
    for (var o = half; o < v.length; o += stride) {
      v[o] = -v[o];
      v[o + 3] = -v[o + 3];
      v[o + 14] = -v[o + 14];
      v[o + 17] = -v[o + 17];
      for (var k = o + 18; k < o + 22; k++) {
        if (v[k] >= _middle) v[k] += v[k] < _middle + _side ? _side : -_side;
      }
    }

    at += at.isOdd ? 1 : 0;
    final triangles = Uint16List(t * 3 * halves);
    for (var i = 0; i < t * 3; i++, at += 2) {
      final p = data.getUint16(at, Endian.little);
      if (p >= n) throw const FormatException('A triangle without its points');
      triangles[i] = p;
      if (halves == 2) triangles[2 * t * 3 - 1 - i] = p + n;
    }

    at += (4 - at % 4) % 4;
    V3 v3() => V3(data.getFloat32((at += 12) - 12, Endian.little), data.getFloat32(at - 8, Endian.little), data.getFloat32(at - 4, Endian.little));
    final fingers = [
      for (var s = 0; s < 3; s++) [for (var i = 0; i < fingerJoints; i++) Frame(M3(v3(), v3(), v3()), v3())],
    ];
    if (fingers.any((shape) => shape.any((f) => [f.r.x, f.r.y, f.r.z, f.o].any((d) => !d.length.isFinite)))) throw const FormatException('No fingers');
    return FigureMesh._(halves * n, v, triangles, fingers, build);
  }

  /// Where every joint is, in the order the points know them.
  void place(Figure figure, void Function(int joint, Frame at, V3 scale) put) => _place(figure, null, put);

  /// The same for the sculpted body.
  void rest(void Function(int joint, Frame at, V3 scale) put) => _place(Figure.standing(build), _fingers[0], put);

  void _place(Figure figure, List<Frame>? hand, void Function(int joint, Frame at, V3 scale) put) {
    var i = 0;
    for (final b in figure.middle) {
      put(i++, b.at, b.scale);
    }
    for (final (s, side) in figure.sides.indexed) {
      for (final b in side) {
        put(i++, b.at, b.scale);
      }
      final on = side[Side.hand.index].at;
      for (final f in hand ?? _fingers[figure.open[s] ? 2 : 1]) {
        final l = s == 0 ? f : Frame(M3(_flip(f.r.x) * -1, _flip(f.r.y), _flip(f.r.z)), _flip(f.o));
        put(i++, Frame(on.r * l.r, on(l.o)), const V3(1, 1, 1));
      }
    }
  }

  static V3 _flip(V3 v) => v.mirrored;

  /// From the space of the sculpted body into that of each joint.
  late final _back = () {
    final all = <Frame>[];
    rest((_, at, _) => all.add(Frame(at.r.turned, at.r.turned(at.o * -1.0))));
    return all;
  }();

  /// Where the skin is in a pose, all of it or only [some] points, moved the way the graphics chip does it.
  List<V3> skin(Figure figure, [Iterable<int>? some]) {
    final now = <(Frame, V3)>[], v = vertices;
    place(figure, (_, at, scale) => now.add((at, scale)));
    return [
      for (final i in some ?? Iterable<int>.generate(points))
        () {
          final o = i * stride, q = V3(v[o], v[o + 1], v[o + 2]);
          var p = V3.zero;
          for (var k = 0; k < 4; k++) {
            final w = v[o + 22 + k];
            if (w == 0) continue;
            final j = v[o + 18 + k].toInt(), l = _back[j](q);
            final (at, s) = now[j];
            p += at(V3(l.x * s.x, l.y * s.y, l.z * s.z)) * w;
          }
          return p;
        }(),
    ];
  }

  /// The points that stick out most around each joint, in every direction: enough to know how much room a pose takes.
  late final List<int> _outline = () {
    final ways = [for (var x = -1.0; x < 2; x++) for (var y = -1.0; y < 2; y++) for (var z = -1.0; z < 2; z++) if (x != 0 || y != 0 || z != 0) V3(x, y, z).unit];
    final far = <(int, int), (double, int)>{}, v = vertices;
    for (var i = 0, o = 0; i < points; i++, o += stride) {
      for (final (w, way) in ways.indexed) {
        final key = (v[o + 18].toInt(), w), d = v[o] * way.x + v[o + 1] * way.y + v[o + 2] * way.z;
        if (d > (far[key]?.$1 ?? double.negativeInfinity)) far[key] = (d, i);
      }
    }
    return {for (final (_, i) in far.values) i}.toList();
  }();

  /// How much further away the viewer must stand than for the usual figure, so that nothing of this one is cut off.
  double room(Move move) {
    final all = [
      for (final flaw in [null, for (final w in move.wrong) w.flaw])
        for (final t in const [0.0, 0.5, 1.0]) ...skin(Figure(move.shot(Take(t, flaw: flaw)).pose, build: build), _outline),
    ];
    const size = Size(390, 330); // like the guide on a phone
    for (var room = 1.0; room < 1.5; room += 0.02) {
      final lens = Lens(move.camera(aspect: size.aspectRatio, wide: true, room: room), size);
      if (all.every((p) => size.contains(lens.project(p)))) return room;
    }
    return 1.5;
  }
}

/// The pictures laid on the skin: relief of the muscles, cloth and shoes, then the colours of one movement.
class SkinPaint {
  SkinPaint._(this.size, this._shade, this._region, this._glow, this._paint, this._own, this.relief, this.finish);

  final int size;
  int get _texels => size * size;

  /// The colours of a figure that brings its own; the others are painted with [_colours].
  final Uint8List? _own;

  final Uint8List _shade, _region, _glow, _paint;

  /// Normals, and how rough each place is.
  final Uint8List relief, finish;

  static const _colours = [0xA7B0B8, 0x262E35, 0x323B43, 0xF1F3F5, 0xE6EAED, 0x2A66F0, 0xE9EDEF];
  static const _rough = [0.52, 0.86, 0.68, 0.72, 0.92, 0.60, 0.85];

  static Future<SkinPaint> load(Actor actor) async {
    final [skin, who, ...own] = await Future.wait([for (final f in ['skin', 'muscles', if (actor.coloured) 'colour']) actor.file('$f.webp').then(pixels)]);
    final texels = who.length ~/ 4, size = sqrt(texels).round();
    if (size * size != texels || skin.length != 3 * who.length || own.any((o) => o.length != who.length)) throw const FormatException('Pictures of different sizes');
    final shade = Uint8List(texels), region = Uint8List(texels), glow = Uint8List(texels), paint = Uint8List(texels);
    final relief = Uint8List(texels * 4), finish = Uint8List(texels * 4);
    for (var i = 0, o = 0; i < texels; i++, o += 4) {
      final x = skin[o] - 128, y = skin[texels * 4 + o] - 128;
      relief[o] = skin[o];
      relief[o + 1] = skin[texels * 4 + o];
      relief[o + 2] = 128 + sqrt(max(0, 127 * 127 - x * x - y * y)).round();
      relief[o + 3] = 255;
      shade[i] = skin[texels * 8 + o];
      region[i] = min((who[o] / 12).round(), Region.values.length - 1);
      glow[i] = who[o + 1];
      paint[i] = (who[o + 2] / 30).round();
      // Hollows shine less than the top of a muscle.
      finish[o + 1] = (255 * (_rough[paint[i]] + (150 - shade[i]) * 0.0012)).round().clamp(40, 255);
      finish[o + 3] = 255;
    }
    return SkinPaint._(size, shade, region, glow, paint, own.firstOrNull, relief, finish);
  }

  /// The bare colours of a picture, four bytes each.
  static Future<Uint8List> pixels(Uint8List picture) async {
    final buffer = await ImmutableBuffer.fromUint8List(picture);
    final codec = await instantiateImageCodecFromBuffer(buffer), image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ImageByteFormat.rawStraightRgba);
    image.dispose();
    codec.dispose();
    return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  static double _linear(int byte) {
    final c = byte / 255;
    return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  static List<double> _split(int colour) => [_linear(colour >> 16 & 255), _linear(colour >> 8 & 255), _linear(colour & 255)];

  /// From light to screen values, by steps of 1/4095.
  static final _screen = Uint8List.fromList([
    for (var i = 0; i < 4096; i++) (255 * (i / 4095 <= 0.0031308 ? i / 4095 * 12.92 : 1.055 * pow(i / 4095, 1 / 2.4) - 0.055)).round(),
  ]);

  /// The skin for one movement: the muscles at work in colour, each as strongly as [glow] says.
  Uint8List colours(Map<Region, (int, double)> glow) {
    final base = [for (final c in _colours) ..._split(c)];
    final deep = Float64List.fromList([for (var i = 0; i < 256; i++) pow(max(0.05, i / 150), 1.35).toDouble()]);
    final soft = Float64List.fromList([for (var i = 0; i < 256; i++) pow(max(0.2, i / 150), 1.3).toDouble()]);
    final lit = Float64List(Region.values.length * 4);
    glow.forEach((region, look) => lit
      ..setAll(region.index * 4, _split(look.$1))
      ..[region.index * 4 + 3] = look.$2 * 1.15 / 255);
    final out = Uint8List(_texels * 4), screen = _screen, own = _own;
    final light = Float64List.fromList([for (var i = 0; i < 256; i++) _linear(i) * 4095]);
    for (var i = 0, o = 0, n = _texels; i < n; i++, o += 4) {
      final s = _shade[i], p = _paint[i] * 3, r = _region[i] * 4, d = deep[s] * 4095;
      var red = base[p] * d, green = base[p + 1] * d, blue = base[p + 2] * d;
      if (own != null) {
        red = light[own[o]];
        green = light[own[o + 1]];
        blue = light[own[o + 2]];
      }
      final g = lit[r + 3] * _glow[i];
      if (g > 0) {
        final k = g > 1 ? 1.0 : g, w = soft[s] * 4095 * k, rest = 1 - k;
        red = red * rest + lit[r] * w;
        green = green * rest + lit[r + 1] * w;
        blue = blue * rest + lit[r + 2] * w;
      }
      out[o] = screen[red > 4095 ? 4095 : red.toInt()];
      out[o + 1] = screen[green > 4095 ? 4095 : green.toInt()];
      out[o + 2] = screen[blue > 4095 ? 4095 : blue.toInt()];
      out[o + 3] = 255;
    }
    return out;
  }

  /// The light the working muscles give off, half as large.
  Uint8List light(Map<Region, (int, double)> glow) {
    final half = size ~/ 2;
    final out = Uint8List(half * half * 4);
    for (var y = 0, o = 0; y < half; y++) {
      for (var x = 0; x < half; x++, o += 4) {
        final i = (y * size + x) * 2;
        if (glow[Region.values[_region[i]]] case (final colour, final strength)) {
          final k = _glow[i] / 255 * strength * min(1, _shade[i] / 150);
          out[o] = ((colour >> 16 & 255) * k).round();
          out[o + 1] = ((colour >> 8 & 255) * k).round();
          out[o + 2] = ((colour & 255) * k).round();
        }
        out[o + 3] = 255;
      }
    }
    return out;
  }
}

