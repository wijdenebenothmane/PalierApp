import 'dart:typed_data';
import 'dart:ui' as ui;

/// A photo made small enough for a list, as a PNG. Nothing else of the original stays, such as the place it was taken.
/// Throws when the file is no picture this device can read.
Future<Uint8List> smallPhoto(Uint8List file, {int longest = 640}) async {
  final codec = await ui.instantiateImageCodec(file);
  final photo = (await codec.getNextFrame()).image;
  codec.dispose();
  final widest = photo.width > photo.height ? photo.width : photo.height;
  final scale = widest > longest ? longest / widest : 1.0;
  final width = (photo.width * scale).round().clamp(1, longest), height = (photo.height * scale).round().clamp(1, longest);

  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
    photo,
    ui.Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final drawing = recorder.endRecording();
  final small = await drawing.toImage(width, height);
  final data = await small.toByteData(format: ui.ImageByteFormat.png);
  for (final x in [photo, small]) {
    x.dispose();
  }
  drawing.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}
