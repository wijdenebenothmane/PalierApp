import 'dart:typed_data';

import 'device_files_io.dart' if (dart.library.js_interop) 'device_files_web.dart' as platform;

/// Files that are kept on this device, where only the app reads them.
abstract interface class DeviceFiles {
  static DeviceFiles instance = platform.deviceFiles();

  Future<Uint8List?> read(String name);
  Future<void> write(String name, Uint8List bytes);
  Future<void> delete(String name);
}
