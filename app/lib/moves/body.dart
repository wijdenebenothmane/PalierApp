import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Muscles that can light up, in the order used by tools/mannequin/build_body.py.
enum Region { none, chest, lats, traps, midBack, lowerBack, frontDelt, sideDelt, rearDelt, biceps, triceps, forearms, quads, hamstrings, adductors, glutes, calves, abs, obliques }

enum Bone { pelvis, abdomen, chest, head, upperArm, forearm, fist, palm, thigh, shin, foot }

/// One sculpted part: points around their joint, with the muscle each belongs to.
class BodyPart {
  BodyPart._(this.bone, this.points, this.normals, this.first, this.blend, this.region, this.strength, this.shade, this.material, this.triangles);

  final Bone bone;
  final Float32List points, normals;

  /// The torso bends: each point follows bone [first] and the next one, in proportion [blend].
  final Uint8List first;
  final Float32List blend, strength, shade;
  final Uint8List region, material;
  final Uint16List triangles;

  int get length => first.length;
}

class BodyMesh {
  BodyMesh._(this.parts);

  final List<BodyPart> parts;

  static Future<BodyMesh>? _loading;
  static BodyMesh? loaded;

  /// Read once, kept for the life of the app.
  static Future<BodyMesh> load() => _loading ??= rootBundle.load('assets/moves/body.bin').then((data) => loaded = BodyMesh.parse(data));

  factory BodyMesh.parse(ByteData data) {
    if (data.getUint32(0) != 0x504C4231) throw const FormatException('Not a mannequin file');
    var at = 6;
    int u16() => data.getUint16((at += 2) - 2, Endian.little);
    Float32List floats(int n, double scale, {bool wide = false}) {
      final out = Float32List(n);
      for (var i = 0; i < n; i++) {
        out[i] = (wide ? data.getInt16(at + i * 2, Endian.little) : data.getInt8(at + i)) * scale;
      }
      at += wide ? n * 2 : n;
      return out;
    }

    Uint8List bytes(int n) {
      final out = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes + at, n));
      at += n;
      return out;
    }

    Float32List shares(int n) => Float32List.fromList([for (final b in bytes(n)) b / 255]);

    final parts = <BodyPart>[];
    for (var i = data.getUint16(4, Endian.little); i > 0; i--) {
      final bone = Bone.values[u16()], n = u16(), t = u16();
      final points = floats(n * 3, 0.0001, wide: true), normals = floats(n * 3, 1 / 127);
      final first = bytes(n), blend = shares(n), region = bytes(n), strength = shares(n), shade = shares(n), material = bytes(n);
      final triangles = Uint16List(t * 3);
      for (var k = 0; k < triangles.length; k++) {
        triangles[k] = u16();
      }
      parts.add(BodyPart._(bone, points, normals, first, blend, region, strength, shade, material, triangles));
    }
    return BodyMesh._(parts);
  }
}
