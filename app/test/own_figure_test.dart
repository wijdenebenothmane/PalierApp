import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:palier/core/api.dart';
import 'package:palier/core/auth.dart';
import 'package:palier/core/device_files.dart';
import 'package:palier/core/i18n.dart';
import 'package:palier/core/performer.dart';
import 'package:palier/core/reminders/reminders.dart';
import 'package:palier/core/store.dart';
import 'package:palier/features/profile_page.dart';
import 'package:palier/moves/actor.dart';
import 'package:palier/moves/figure_mesh.dart';
import 'package:palier/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'figure_checks.dart';
import 'store_test.dart' show FakeServer, SilentReminders;

class MemoryFiles implements DeviceFiles {
  final kept = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String name) async => kept[name];

  @override
  Future<void> write(String name, Uint8List bytes) async => kept[name] = Uint8List.fromList(bytes);

  @override
  Future<void> delete(String name) async => kept.remove(name);
}

/// A private window, or a full phone.
class NoFiles implements DeviceFiles {
  @override
  Future<Uint8List?> read(String name) async => null;

  @override
  Future<void> write(String name, Uint8List bytes) => throw const FileSystemException('No room');

  @override
  Future<void> delete(String name) async {}
}

class FakeChooser extends FileSelectorPlatform {
  Uint8List? next;

  @override
  Future<XFile?> openFile({List<XTypeGroup>? acceptedTypeGroups, String? initialDirectory, String? confirmButtonText}) async =>
      next == null ? null : XFile.fromData(next!, name: 'figure.palier');
}

/// What own_figure.py writes for a whole body, from one the app completed.
Uint8List whole(FigureMesh mesh, Uint8List half) {
  final v = mesh.vertices, n = mesh.points, out = BytesBuilder();
  void i16(num x) => out.add((ByteData(2)..setInt16(0, x.round(), Endian.little)).buffer.asUint8List());
  void u16(num x) => out.add((ByteData(2)..setUint16(0, x.round(), Endian.little)).buffer.asUint8List());
  Iterable<int> all(int slot) => [for (var o = slot; o < v.length; o += FigureMesh.stride) o];
  void direction(int o) {
    final s = v[o].abs() + v[o + 1].abs() + v[o + 2].abs(), x = v[o] / s, y = v[o + 1] / s, below = v[o + 2] < 0;
    i16((below ? (1 - y.abs()) * (x < 0 ? -1 : 1) : x) * 32767);
    i16((below ? (1 - x.abs()) * (y < 0 ? -1 : 1) : y) * 32767);
  }

  out.add(ascii.encode('PLF2'));
  u16(n);
  u16(mesh.triangles.length ~/ 3);
  out.add(half.sublist(8, 10));
  for (final o in all(0)) {
    for (var k = 0; k < 3; k++) {
      i16(v[o + k] * 16000);
    }
  }
  all(3).forEach(direction);
  all(14).forEach(direction);
  for (final o in all(6)) {
    u16(v[o] * 65535);
    u16(v[o + 1] * 65535);
  }
  for (final (slot, unit) in const [(18, 1), (22, 255)]) {
    for (final o in all(slot)) {
      out.add([for (var k = 0; k < 4; k++) (v[o + k] * unit).round()]);
    }
  }
  out.add([for (final o in all(17)) v[o] > 0 ? 1 : 0]);
  if (out.length.isOdd) out.addByte(0);
  mesh.triangles.forEach(u16);
  while (out.length % 4 != 0) {
    out.addByte(0);
  }
  out.add(half.sublist(half.length - 3 * 15 * 12 * 4));
  return out.toBytes();
}

Uint8List container(Map<String, Uint8List> files, {Object? about}) {
  final text = utf8.encode(jsonEncode(about ??
      {
        'name': 'Test fighter',
        'credits': {'author': 'Somebody (https://example.com/somebody)', 'license': 'CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)'},
        'files': {for (final e in files.entries) e.key: e.value.length},
      }));
  return (BytesBuilder()
        ..add(ascii.encode('PLOF'))
        ..add((ByteData(4)..setUint32(0, text.length, Endian.little)).buffer.asUint8List())
        ..add(text)
        ..add([for (final f in files.values) ...f]))
      .toBytes();
}

/// A file in short, to compare.
String? mark(Uint8List? file) => file == null ? null : '${file.length} bytes, ${Object.hashAll(file)}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, Uint8List> files;
  late Uint8List good;
  late MemoryFiles kept;

  // Somebody's own figure: the fighter of the anime mode, as a whole body.
  setUpAll(() async {
    files = {for (final f in ['figure.bin', 'colour.webp', 'skin.webp', 'muscles.webp']) f: await Actor.azren.file(f)};
    final half = files['figure.bin']!;
    files['figure.bin'] = whole(FigureMesh.parse(ByteData.sublistView(half)), half);
    good = container(files);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    DeviceFiles.instance = kept = MemoryFiles();
    await Performer.instance.load();
  });

  test('a whole body is the same as a completed half', () async {
    final a = FigureMesh.parse(ByteData.sublistView(await Actor.azren.file('figure.bin'))), b = FigureMesh.parse(ByteData.sublistView(files['figure.bin']!));
    expect(b.points, a.points);
    expect(b.triangles, a.triangles);
    for (var i = 0; i < a.vertices.length; i++) {
      if ((a.vertices[i] - b.vertices[i]).abs() > 2e-4) fail('value ${i % FigureMesh.stride} of point ${i ~/ FigureMesh.stride}: ${a.vertices[i]} became ${b.vertices[i]}');
    }
  });

  test('a figure from a file goes on stage, stays on the device, and leaves again', () async {
    expect(Performer.instance.actor, Actor.usual);
    var told = 0;
    void count() => told++;
    Performer.instance.addListener(count);
    addTearDown(() => Performer.instance.removeListener(count));

    await Performer.instance.bring(good);
    final own = Performer.instance.own!;
    expect(told, 1);
    expect(Performer.instance.anime, isTrue);
    expect(Performer.instance.actor, own);
    expect((own.name, own.author, own.licence, own.coloured), ('Test fighter', 'Somebody', 'CC-BY-4.0', true));
    expect(mark(kept.kept.values.single), mark(good));

    // The app starts again.
    await Performer.instance.load();
    final again = Performer.instance.actor as OwnFigure;
    expect((again.name, again.author, again.licence), (own.name, own.author, own.licence));
    expect(await again.file('skin.webp'), files['skin.webp']);
    await Performer.instance.set(anime: false);
    expect(Performer.instance.actor, Actor.usual);
    await Performer.instance.set(anime: true);
    expect(Performer.instance.actor, again);

    await Performer.instance.dismiss();
    expect(Performer.instance.actor, Actor.azren);
    expect(kept.kept, isEmpty);
    await Performer.instance.load();
    expect(Performer.instance.own, isNull);
  });

  test('it comes along to every device of its owner, and leaves when they do', () async {
    final server = FakeServer();

    /// The app on a device nobody has used yet.
    Future<Auth> device({Map<String, Object> choices = const {}}) async {
      SharedPreferences.setMockInitialValues(choices);
      FlutterSecureStorage.setMockInitialValues({});
      DeviceFiles.instance = kept = MemoryFiles();
      await Performer.instance.load();
      final auth = Auth(ApiClient(client: server.client));
      Performer.instance.follow(auth);
      await auth.signIn('sam@example.com', 'secret');
      await Performer.instance.settled;
      return auth;
    }

    addTearDown(() => Performer.instance.follow(null));
    await device();
    expect(Performer.instance.actor, Actor.usual);
    await Performer.instance.bring(good);
    await Performer.instance.settled;
    expect((mark(server.figure), server.figures, mark(kept.kept.values.single)), (mark(good), 1, mark(good)));
    expect(Performer.instance.own!.version, 'v1');

    // Another device has it at once, unless anime mode was turned off there.
    final second = await device();
    expect((Performer.instance.own!.name, Performer.instance.actor), ('Test fighter', Performer.instance.own));
    expect(mark(kept.kept.values.single), mark(good));
    await second.signOut();
    await Performer.instance.settled;
    expect((Performer.instance.actor, kept.kept.length, mark(server.figure)), (Actor.azren, 0, mark(good)));
    await second.signIn('sam@example.com', 'secret');
    await Performer.instance.settled;
    expect(Performer.instance.actor, isA<OwnFigure>());

    final third = await device(choices: {'anime': false});
    expect((Performer.instance.own!.name, Performer.instance.actor), ('Test fighter', Actor.usual));
    // The same file is not fetched twice.
    final before = Performer.instance.own;
    await third.signIn('sam@example.com', 'secret');
    await Performer.instance.settled;
    expect(Performer.instance.own, same(before));

    // Replaced and then removed on another device.
    server
      ..figure = container(files, about: {'name': 'Another', 'files': {for (final e in files.entries) e.key: e.value.length}})
      ..figures = 2;
    await third.signIn('sam@example.com', 'secret');
    await Performer.instance.settled;
    expect((Performer.instance.own!.name, Performer.instance.own!.version, mark(kept.kept.values.single)), ('Another', 'v2', mark(server.figure)));
    server.figure = null;
    await third.signIn('sam@example.com', 'secret');
    await Performer.instance.settled;
    expect((Performer.instance.own, kept.kept.length), (null, 0));

    await Performer.instance.bring(good);
    await Performer.instance.dismiss();
    await Performer.instance.settled;
    expect((server.figure, Performer.instance.own, kept.kept.length), (null, null, 0));
  });

  test('without a connection nothing changes, and what is here stays', () async {
    final server = FakeServer(), auth = Auth(ApiClient(client: server.client));
    addTearDown(() => Performer.instance.follow(null));
    Performer.instance.follow(auth);
    await auth.signIn('sam@example.com', 'secret');
    server.reachable = false;
    await expectLater(Performer.instance.bring(good), throwsA(isA<ApiException>()));
    expect((Performer.instance.actor, Performer.instance.own, kept.kept.length), (Actor.usual, null, 0));

    server.reachable = true;
    await Performer.instance.bring(good);
    server.reachable = false;
    final own = Performer.instance.own;
    await expectLater(Performer.instance.dismiss(), throwsA(isA<ApiException>()));
    expect((Performer.instance.own, kept.kept.length, mark(server.figure)), (own, 1, mark(good)));

    // The app starts again, still without one.
    await Performer.instance.load();
    final later = Auth(ApiClient(client: server.client));
    Performer.instance.follow(later);
    await later.restore();
    await Performer.instance.settled;
    expect((later.offline, Performer.instance.own!.name, Performer.instance.own!.version), (true, 'Test fighter', 'v1'));
    expect(await Performer.instance.own!.file('skin.webp'), files['skin.webp']);
  });

  test('a file the browser cleared away is fetched again', () async {
    final server = FakeServer(), auth = Auth(ApiClient(client: server.client));
    addTearDown(() => Performer.instance.follow(null));
    Performer.instance.follow(auth);
    await auth.signIn('sam@example.com', 'secret');
    await Performer.instance.bring(good);

    Future<OwnFigure> cleared() async {
      kept.kept.clear();
      await Performer.instance.load();
      final gone = Performer.instance.own!;
      await expectLater(gone.open(), throwsA(isA<OwnFigureGone>()));
      return gone;
    }

    await Performer.instance.recover(await cleared());
    expect(Performer.instance.actor, isA<OwnFigure>());
    expect((mark(kept.kept.values.single), server.figures), (mark(good), 1));

    // Out of reach: Azren stands in, and the next start tries again.
    final gone = await cleared();
    server.reachable = false;
    await Performer.instance.recover(gone);
    expect(Performer.instance.actor, Actor.azren);
    server.reachable = true;
    await auth.signIn('sam@example.com', 'secret');
    await Performer.instance.settled;
    expect(Performer.instance.actor, isA<OwnFigure>());
  });

  test('a device that keeps nothing shows it all the same', () async {
    final server = FakeServer(), auth = Auth(ApiClient(client: server.client));
    addTearDown(() => Performer.instance.follow(null));
    DeviceFiles.instance = NoFiles();
    Performer.instance.follow(auth);
    await auth.signIn('sam@example.com', 'secret');
    await Performer.instance.bring(good);
    expect(await Performer.instance.own!.file('skin.webp'), files['skin.webp']);
  });

  test('what is not a figure is refused, and changes nothing', () async {
    Uint8List changed(int at, List<int> bytes) => Uint8List.fromList(files['figure.bin']!)..setAll(at, bytes);
    Uint8List having(String name, Uint8List file) => container({...files, name: file});
    final n = ByteData.sublistView(files['figure.bin']!).getUint16(4, Endian.little);
    final joints = 10 + n * 18, triangles = 10 + n * 27 + (n.isOdd ? 1 : 0);
    final bad = {
      'nothing': Uint8List(0),
      'three bytes': Uint8List(3),
      'a picture': files['colour.webp']!,
      'half of it': good.sublist(0, good.length ~/ 2),
      'one byte more': Uint8List.fromList([...good, 0]),
      'no text': (ByteData(8)..setUint32(0, 0x504C4F46)..setUint32(4, 0xFFFFFFF0, Endian.little)).buffer.asUint8List(),
      'a list for a text': container(files, about: const [1, 2]),
      'files of no size': container(files, about: {'name': 'x', 'files': {for (final f in files.keys) f: -1}}),
      'no colours': container({for (final e in files.entries) if (e.key != 'colour.webp') e.key: e.value}),
      'another mesh': having('figure.bin', changed(0, ascii.encode('PLF9'))),
      'a joint too many': having('figure.bin', changed(joints, [FigureMesh.joints])),
      'a triangle from nowhere': having('figure.bin', changed(triangles, [255, 255])),
      'a mesh cut short': having('figure.bin', files['figure.bin']!.sublist(0, 5000)),
      'a broken picture': having('skin.webp', Uint8List.fromList(List.filled(400, 7))),
      'pictures of different sizes': having('colour.webp', files['skin.webp']!),
    };
    for (final MapEntry(key: what, value: file) in bad.entries) {
      await expectLater(Performer.instance.bring(file), throwsFormatException, reason: what);
      expect((Performer.instance.actor, Performer.instance.own, kept.kept.length), (Actor.usual, null, 0), reason: what);
    }
  });

  test('names from a file are short and in letters the app has', () async {
    await Performer.instance.bring(container(files, about: {
      'name': 'Tired \u035D(\u2021)\u{1F4AA} ${'x' * 90}', 'credits': {'license': null},
      'files': {for (final e in files.entries) e.key: e.value.length},
    }));
    final own = Performer.instance.own!;
    expect(own.name, 'Tired () ${'x' * 51}…');
    expect((own.author, own.licence), ('', ''));
  });

  testWidgets('the profile takes a figure in, names its author, and removes it', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 1900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await I18n.instance.set('en');
    final server = FakeServer(), api = ApiClient(client: server.client), auth = Auth(api), reminders = SilentReminders(), store = TrainingStore(api, auth, reminders);
    final chooser = FileSelectorPlatform.instance = FakeChooser();
    Performer.instance.follow(auth);
    addTearDown(() => Performer.instance.follow(null));
    await tester.runAsync(() => auth.signIn('sam@example.com', 'secret'));
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: auth), ChangeNotifierProvider.value(value: store), Provider<Reminders>.value(value: reminders)],
      child: MaterialApp(theme: buildTheme(Brightness.light), home: const ProfilePage()),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    // Nothing chosen: nothing happens.
    await tester.tap(find.text('Your own figure'));
    await settle();
    expect((Performer.instance.own, find.byType(SnackBar).evaluate().length), (null, 0));

    chooser.next = files['colour.webp'];
    await tester.tap(find.text('Your own figure'));
    await settle();
    expect(find.textContaining('This is not a .palier figure'), findsOneWidget);
    expect(Performer.instance.own, isNull);

    chooser.next = good;
    await tester.tap(find.text('Your own figure'));
    for (var i = 0; i < 20 && Performer.instance.own == null; i++) {
      await settle();
    }
    await settle();
    expect(find.text('Your figure shows the exercises now.'), findsOneWidget);
    expect(find.text('Test fighter, by Somebody, CC-BY-4.0. Adapted for this app. Nobody else sees it.'), findsOneWidget);
    expect(find.text('Test fighter in the 3D guide, Azren in the small pictures'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch).last).value, isTrue);
    expect(mark(server.figure), mark(good));

    // No connection: it says so, and nothing is lost.
    server.reachable = false;
    await tester.tap(find.byTooltip('Remove'));
    await settle();
    await tester.tap(find.text('Remove'));
    await settle();
    expect(find.textContaining('Cannot reach the server'), findsOneWidget);
    expect((Performer.instance.own!.name, mark(server.figure)), ('Test fighter', mark(good)));
    server.reachable = true;

    await tester.tap(find.byTooltip('Remove'));
    await settle();
    await tester.tap(find.text('Remove'));
    await settle();
    expect(Performer.instance.actor, Actor.azren);
    expect((kept.kept.length, server.figure), (0, null));
    expect(find.textContaining('Test fighter'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // A figure of one's own, checked like those of the app: OWN_FIGURE=<file.palier> flutter test test/own_figure_test.dart
  // Loose cloth and long hair may go through the floor, which hides them.
  if (Platform.environment['OWN_FIGURE'] case final path?) {
    group(path, () => checkFigure(OwnFigure.parse(File(path).readAsBytesSync()), kilobytes: 1200, even: false, sinks: 0.15));
  }
}
