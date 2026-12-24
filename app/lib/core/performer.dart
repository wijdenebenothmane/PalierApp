import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Who shows the movements: the usual figure or, in anime mode, Azren, a fighter of our own. Kept on this device.
class Performer extends ChangeNotifier {
  Performer._();
  static final instance = Performer._();
  static const _key = 'anime';

  bool _anime = false;
  bool get anime => _anime;

  /// How much more room Azren needs in a picture, with his shoulders and his hair.
  static double room({required bool anime}) => anime ? 1.07 : 1;

  Future<void> load() async => _anime = (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  Future<void> set({required bool anime}) async {
    if (anime == _anime) return;
    _anime = anime;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_key, anime);
  }
}
