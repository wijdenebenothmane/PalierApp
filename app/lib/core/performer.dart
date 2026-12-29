import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../moves/actor.dart';
import 'auth.dart';

/// Who can show the movements.
enum Cast {
  man('man/', ('Man', 'Homme')),
  woman('woman/', ('Woman', 'Femme')),

  /// The grey figure, on which the muscles show best.
  anatomy('', ('Anatomy', 'Anatomie')),

  /// A figure the user brought. It has no small pictures: the grey figure is on them.
  own('', ('Mine', 'Le mien'));

  const Cast(this.folder, this.label);

  /// Where the small pictures are, in assets/moves, and the face, in assets/figure.
  final String folder;
  final (String, String) label;
}

/// Who shows the movements: a man, a woman, the grey figure or a figure the user brought.
/// The choice is kept on this device. The user's figure is kept in their account: it comes along to every device where they
/// sign in, and nobody else gets it.
class Performer extends ChangeNotifier {
  Performer._();
  static final instance = Performer._();
  static const _key = 'performer', _ownKey = 'ownFigure';

  Cast _cast = Cast.man;

  /// Whoever chose a figure of their own sees the man for as long as it is not there.
  Cast get cast => _cast == Cast.own && _own == null ? Cast.man : _cast;

  /// Everybody there is to choose from.
  List<Cast> get casts => [for (final cast in Cast.values) if (cast != Cast.own || _own != null) cast];

  OwnFigure? _own;
  OwnFigure? get own => _own;

  /// Who is on stage now.
  Actor get actor => switch (cast) { Cast.man => Actor.man, Cast.woman => Actor.woman, Cast.anatomy => Actor.usual, Cast.own => _own! };

  Auth? _auth;

  /// Bringing, fetching and removing a figure touch the same file, so they wait for each other.
  Future<void> _last = Future.value();

  @visibleForTesting
  Future<void> get settled => _last;

  Future<void> load() async {
    final kept = await SharedPreferences.getInstance();
    final chosen = kept.getString(_key);
    // There used to be an anime fighter, whose place a figure of one's own took, and before that nobody else to choose.
    _cast = chosen == 'anime' || chosen == null && kept.getBool('anime') == true ? Cast.own : Cast.values.asNameMap()[chosen] ?? Cast.man;
    _own = OwnFigure.known(kept.getString(_ownKey));
    _last = Future.value();
  }

  Future<void> set(Cast cast) async {
    if (cast != _cast) {
      _cast = cast;
      notifyListeners();
    }
    await (await SharedPreferences.getInstance()).setString(_key, cast.name);
  }

  /// Whoever was chosen cannot come, perhaps for want of a connection: the grey figure stands in until the next start.
  void standIn() {
    _cast = Cast.anatomy;
    notifyListeners();
  }

  /// From now on, this device has the figure of whoever is signed in.
  void follow(Auth? auth) {
    _auth?.removeListener(_catchUp);
    _auth = auth?..addListener(_catchUp);
  }

  /// Puts a figure from a file into the account and on stage. Throws a [FormatException] if the file is something else and an
  /// ApiException if the server cannot take it, and then changes nothing.
  Future<void> bring(Uint8List file) => _inTurn(() async {
        final figure = await OwnFigure.check(file);
        await _take(figure, file, await _auth?.keepFigure(file));
        if (_cast != Cast.own) return set(Cast.own);
        notifyListeners();
      });

  /// Removes the user's figure from the account, and so from all their devices; the man is back. Throws an ApiException if the
  /// server cannot be reached, and then changes nothing.
  Future<void> dismiss() => _inTurn(() async {
        await _auth?.dropFigure();
        await _forget();
      });

  /// The browser cleared the file of [gone] away. The account still has it; if that is out of reach, the man stands in for now.
  Future<void> recover(OwnFigure gone) => _inTurn(() async {
        if (_own != gone) return;
        await _forget();
        if (_auth != null) await _fetch();
      });

  void _catchUp() => unawaited(_inTurn(_fetch));

  /// Brings this device in line with the account.
  Future<void> _fetch() async {
    final auth = _auth!, version = auth.user?.figure;
    // Signed in, but without a connection: what is here stays.
    if (auth.user == null && auth.signedIn || version == _own?.version) return;
    if (version == null) return _forget();
    try {
      final file = await auth.figure();
      await _take(await OwnFigure.check(file), file, version);
      // Where nobody has chosen yet, it goes on stage at once.
      final kept = await SharedPreferences.getInstance(), chosen = kept.containsKey(_key) || kept.containsKey('anime');
      if (_cast != Cast.own && !chosen) {
        await set(Cast.own);
      } else {
        notifyListeners();
      }
    } catch (e) {
      debugPrint('The figure did not come along: $e'); // the next start tries again
    }
  }

  Future<void> _take(OwnFigure figure, Uint8List file, String? version) async {
    figure.version = version;
    try {
      await figure.keep(file);
      await (await SharedPreferences.getInstance()).setString(_ownKey, figure.about);
    } catch (e) {
      if (version == null) rethrow;
      // No room, or a private window: it is in memory now, and the next start fetches it again.
      debugPrint('Not kept on this device: $e');
    }
    _own = figure;
  }

  Future<void> _forget() async {
    _own = null;
    notifyListeners();
    await (await SharedPreferences.getInstance()).remove(_ownKey);
    await OwnFigure.forget();
  }

  Future<void> _inTurn(Future<void> Function() work) {
    final mine = _last.then((_) => work());
    _last = mine.catchError((_) {});
    return mine;
  }
}
