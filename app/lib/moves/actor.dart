import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../core/device_files.dart';
import 'figure_mesh.dart';
import 'pose.dart';

/// Somebody who can show the movements.
abstract class Actor {
  const Actor({this.coloured = false, this.soft = false, this.room, this.build = usualBuild});

  static const Actor man = _Ours('assets/figure/man', coloured: true, soft: true, room: 1.04, build: (shoulders: shoulderWidth, front: 0.070)), woman = _Ours('assets/figure/woman', coloured: true, soft: true, room: 1.04, build: (shoulders: 0.155, front: 0.040));

  /// The usual figure: a grey one that shows the muscles best.
  static const Actor usual = _Ours('assets/figure', room: 1);
  static const Actor azren = _Ours('assets/figure/anime', coloured: true, room: 1.07);

  /// Whether the figure brings its own colours. The app paints the others.
  final bool coloured;

  /// Whether it is painted after drawings that have their own shadows: then the light comes from all around more than from the lamp.
  final bool soft;

  /// How much more room it needs in a picture than the usual figure, with its shoulders and its hair. If nobody knows, the studio looks.
  final double? room;

  /// tools/mannequin fits the body to it.
  final Build build;

  /// One of the files it is made of: figure.bin, skin.webp, muscles.webp, colour.webp.
  Future<Uint8List> file(String name);
}

class _Ours extends Actor {
  const _Ours(this._folder, {super.coloured, super.soft, super.room, super.build});

  final String _folder;

  @override
  Future<Uint8List> file(String name) async => Uint8List.sublistView(await rootBundle.load('$_folder/$name'));
}

/// The browser or the phone has cleared the file away.
class OwnFigureGone implements Exception {
  const OwnFigureGone();
}

/// A figure the user made from a 3D model of their own, with tools/mannequin/own_figure.py. Only they get to see it: many
/// models may be adapted for oneself but not passed on.
class OwnFigure extends Actor {
  OwnFigure._(this.name, this.author, this.licence) : super(coloured: true);

  static const _kept = 'own.palier';
  static const _files = ['figure.bin', 'colour.webp', 'skin.webp', 'muscles.webp'], _most = 5 << 20; // like FigureService.cs

  final String name;

  /// Whom the model is by, and what the author allows.
  final String author, licence;

  /// What the account calls this file, or null if it only exists here.
  String? version;

  Map<String, Uint8List>? _open;

  /// From what [about] gave.
  static OwnFigure? known(String? about) {
    if (about == null) return null;
    try {
      final known = jsonDecode(about) as Map<String, dynamic>;
      return OwnFigure._about(known)..version = known['version'] as String?;
    } catch (_) {
      return null;
    }
  }

  String get about => jsonEncode({'name': name, 'credits': {'author': author, 'license': licence}, 'version': version});

  factory OwnFigure._about(Map<String, dynamic> about) {
    // Only letters the app can write; addresses in brackets are left out.
    String clean(Object? s) {
      final text = '${s ?? ''}'.split(' (http').first.replaceAll(RegExp(r'[^\x20-\x7E\u00A0-\u024F]'), '').trim();
      return text.length > 60 ? '${text.substring(0, 60)}…' : text;
    }

    final credits = about['credits'] as Map<String, dynamic>? ?? const {};
    return OwnFigure._(clean(about['name']), clean(credits['author']), clean(credits['license']));
  }

  /// Reads what own_figure.py wrote: PLOF, the length of the text, the text, then the files it names one after the other.
  factory OwnFigure.parse(Uint8List bytes) {
    try {
      final data = ByteData.sublistView(bytes);
      if (bytes.length > _most || data.getUint32(0) != 0x504C4F46) throw const FormatException('Not a figure');
      var at = 8 + data.getUint32(4, Endian.little);
      final about = jsonDecode(utf8.decode(Uint8List.sublistView(bytes, 8, at))) as Map<String, dynamic>, open = <String, Uint8List>{};
      for (final MapEntry(key: name, value: size) in (about['files'] as Map<String, dynamic>).entries) {
        open[name] = Uint8List.sublistView(bytes, at, at += size as int);
      }
      if (at != bytes.length || !_files.every(open.containsKey)) throw const FormatException('Files are missing');
      return OwnFigure._about(about).._open = open;
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Damaged: $e');
    }
  }

  /// Reads a file and makes sure that this figure can really go on stage.
  static Future<OwnFigure> check(Uint8List bytes) async {
    final figure = OwnFigure.parse(bytes);
    try {
      FigureMesh.parse(ByteData.sublistView(await figure.file('figure.bin')));
      await SkinPaint.load(figure);
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Damaged: $e');
    }
    return figure;
  }

  /// Keeps the file it came from on this device, in the place of the one before.
  Future<void> keep(Uint8List bytes) => DeviceFiles.instance.write(_kept, bytes);

  static Future<void> forget() => DeviceFiles.instance.delete(_kept);

  /// Fetches it from where it is kept. Throws [OwnFigureGone] if it is not there any more.
  Future<void> open() async {
    if (_open != null) return;
    final bytes = await DeviceFiles.instance.read(_kept);
    if (bytes == null) throw const OwnFigureGone();
    _open = OwnFigure.parse(bytes)._open;
  }

  /// The studio has what it needs.
  void close() => _open = null;

  @override
  Future<Uint8List> file(String name) async {
    await open();
    return _open![name]!;
  }
}
