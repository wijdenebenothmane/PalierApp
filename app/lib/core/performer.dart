import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../moves/actor.dart';

/// Who shows the movements: the usual figure or, in anime mode, Azren, a fighter of our own, or a figure the user brought.
/// Kept on this device.
class Performer extends ChangeNotifier {
  Performer._();
  static final instance = Performer._();
  static const _key = 'anime', _ownKey = 'ownFigure';

  bool _anime = false;
  bool get anime => _anime;

  OwnFigure? _own;
  OwnFigure? get own => _own;

  /// Who is on stage now.
  Actor get actor => _anime ? _own ?? Actor.azren : Actor.usual;

  Future<void> load() async {
    final kept = await SharedPreferences.getInstance();
    _anime = kept.getBool(_key) ?? false;
    _own = OwnFigure.known(kept.getString(_ownKey));
  }

  Future<void> set({required bool anime}) async {
    if (anime == _anime) return;
    _anime = anime;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_key, anime);
  }

  /// Puts a figure from a file on stage. Throws a [FormatException] if the file is something else, and then changes nothing.
  Future<void> bring(Uint8List file) async {
    final figure = await OwnFigure.keep(file);
    await (await SharedPreferences.getInstance()).setString(_ownKey, figure.about);
    _own = figure;
    if (!_anime) return set(anime: true);
    notifyListeners();
  }

  /// Takes the user's figure off this device; Azren is back.
  Future<void> dismiss() async {
    _own = null;
    notifyListeners();
    await (await SharedPreferences.getInstance()).remove(_ownKey);
    await OwnFigure.forget();
  }
}
