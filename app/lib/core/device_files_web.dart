import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'device_files.dart';

DeviceFiles deviceFiles() => _Shelf();

/// The browser's own storage for this site.
class _Shelf implements DeviceFiles {
  Future<web.Cache> get _cache => web.window.caches.open('palier-files').toDart;

  /// An address of this site that only serves as a name: nothing is ever fetched from it.
  JSString _name(String name) => '/kept-on-this-device/$name'.toJS;

  @override
  Future<Uint8List?> read(String name) async {
    final kept = await (await _cache).match(_name(name)).toDart;
    return kept == null ? null : (await kept.arrayBuffer().toDart).toDart.asUint8List();
  }

  @override
  Future<void> write(String name, Uint8List bytes) async => (await _cache).put(_name(name), web.Response(bytes.toJS)).toDart;

  @override
  Future<void> delete(String name) async => (await _cache).delete(_name(name)).toDart;
}
