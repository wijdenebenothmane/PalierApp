import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'device_files.dart';

DeviceFiles deviceFiles() => _Folder();

/// The folder only this app can read.
class _Folder implements DeviceFiles {
  Future<File> _at(String name) async => File('${(await getApplicationSupportDirectory()).path}/$name');

  @override
  Future<Uint8List?> read(String name) async {
    final file = await _at(name);
    return await file.exists() ? await file.readAsBytes() : null;
  }

  @override
  Future<void> write(String name, Uint8List bytes) async {
    // First beside it, so that the file before stays whole when the space runs out.
    final file = await _at(name), fresh = File('${file.path}.new');
    try {
      await fresh.writeAsBytes(bytes, flush: true);
      await fresh.rename(file.path);
    } catch (_) {
      if (await fresh.exists()) await fresh.delete();
      rethrow;
    }
  }

  @override
  Future<void> delete(String name) async {
    final file = await _at(name);
    if (await file.exists()) await file.delete();
  }
}
