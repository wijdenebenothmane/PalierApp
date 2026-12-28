import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:palier/core/i18n.dart';
import 'package:palier/core/models.dart';
import 'package:palier/core/performer.dart';
import 'package:palier/features/form_guide.dart';
import 'package:palier/moves/body.dart';
import 'package:palier/moves/moves.dart';
import 'package:palier/ui/cast_picker.dart';
import 'package:palier/ui/move_picture.dart';
import 'package:palier/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'samples.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    FormGuide.graphics = false;
    BodyMesh.loaded = BodyMesh.parse(ByteData.sublistView(File('assets/moves/body.bin').readAsBytesSync()));
  });
  tearDown(() => I18n.instance.set('en'));

  Future<void> show(WidgetTester tester, String slug, {bool still = false, double text = 1, double width = 320, Progression? progression}) async {
    tester.view
      ..physicalSize = Size(width, 1800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still, textScaler: TextScaler.linear(text)),
          child: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: FormGuide(key: ValueKey(slug), slug: slug, name: slug, progression: progression))),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
  }

  // The test font is much wider than Archivo, so what fits here fits on a phone.
  for (final (lang, text) in [('en', 1.0), ('fr', 1.0), ('fr', 1.3)]) {
    testWidgets('every guide fits a small phone: $lang, text × $text', (tester) async {
      await I18n.instance.set(lang);
      for (final slug in moves.keys) {
        await show(tester, slug, text: text);
        expect(tester.takeException(), isNull, reason: slug);
      }
    });
  }

  testWidgets('another figure changes the small pictures at once, and is kept on the device', (tester) async {
    addTearDown(() => Performer.instance.set(Cast.man));
    await tester.pumpWidget(const MaterialApp(home: SizedBox.square(dimension: 60, child: MovePicture(slug: 'squat'))));
    String shown() => ((tester.widget<Image>(find.byType(Image)).image) as AssetImage).assetName;
    expect(shown(), 'assets/moves/man/squat.webp');
    for (final (cast, picture) in [(Cast.woman, 'woman/squat'), (Cast.anatomy, 'squat'), (Cast.anime, 'anime/squat')]) {
      await Performer.instance.set(cast);
      await tester.pump();
      expect(shown(), 'assets/moves/$picture.webp');
      await Performer.instance.load();
      expect(Performer.instance.cast, cast);
    }
  });

  test('whoever had anime mode on keeps it, everybody else starts with the man', () async {
    addTearDown(() {
      SharedPreferences.setMockInitialValues({});
      return Performer.instance.load();
    });
    for (final (kept, cast) in [(<String, Object>{}, Cast.man), ({'anime': true}, Cast.anime), ({'anime': false}, Cast.man), ({'anime': true, 'performer': 'woman'}, Cast.woman)]) {
      SharedPreferences.setMockInitialValues(kept);
      await Performer.instance.load();
      expect(Performer.instance.cast, cast, reason: '$kept');
    }
  });

  testWidgets('one face for everybody, and touching it chooses them', (tester) async {
    addTearDown(() => Performer.instance.set(Cast.man));
    await Performer.instance.set(Cast.man);
    for (final (lang, name) in [('en', 'Woman'), ('fr', 'Femme')]) {
      await I18n.instance.set(lang);
      await tester.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: Scaffold(body: CastPicker(key: ValueKey(lang)))));
      expect(find.byType(Image), findsNWidgets(Cast.values.length));
      await tester.tap(find.text(name));
      await tester.pump();
      expect(Performer.instance.cast, Cast.woman);
      await Performer.instance.set(Cast.man);
    }
    for (final cast in Cast.values) {
      expect(File('assets/figure/${cast.folder}face.webp').existsSync(), isTrue, reason: cast.name);
    }
  });

  testWidgets('it plays by itself, pauses, and explains each mistake', (tester) async {
    await show(tester, 'squat', width: 400);
    double at() => tester.widget<Slider>(find.byType(Slider)).value;
    final start = at();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(at(), greaterThan(start));

    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    final paused = at();
    await tester.pump(const Duration(milliseconds: 400));
    expect(at(), paused);

    for (final (i, m) in moves['squat']!.wrong.indexed) {
      await tester.tap(find.text('Mistake ${i + 1}'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(m.title.$1), findsOneWidget);
      expect(find.text(m.fix.$1), findsOneWidget);
      expect(find.text('Getting set'), findsNothing);
    }
    await tester.tap(find.text('Good form'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Getting set'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing moves for people who asked for less motion', (tester) async {
    await show(tester, 'squat', still: true, width: 400);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    final before = tester.widget<Slider>(find.byType(Slider)).value;
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<Slider>(find.byType(Slider)).value, before);
    expect(moves['squat']!.progress(before * moves['squat']!.cycle()), 1, reason: 'it should rest at the bottom');
  });

  testWidgets('breathing out goes with the effort', (tester) async {
    double top(String s) => tester.getTopLeft(find.text(s)).dy;
    await show(tester, 'squat', width: 400);
    expect(top('Breathe out'), greaterThan(top('Breathe in')));
    await show(tester, 'lat-pulldown', width: 400);
    expect(top('Breathe out'), lessThan(top('Breathe in')));
  });

  testWidgets('the bar carries the next weight, and only a bar does', (tester) async {
    await show(tester, 'squat', width: 400, progression: Progression.fromJson(progressionJson(name: 'Squat', equipment: 'barbell', current: 80, next: 82.5)));
    expect(find.textContaining('82.5 kg'), findsOneWidget);
    await show(tester, 'lat-pulldown', width: 400, progression: Progression.fromJson(progressionJson(current: 60, next: 62.5)));
    expect(find.textContaining('62.5 kg'), findsNothing);
  });

  testWidgets('pictures far down a list wait until they are near', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(body: SingleChildScrollView(child: Column(children: [for (final slug in moves.keys) MoveTile(slug: slug, size: 60)]))),
    ));
    await tester.pump();
    final first = find.byType(Image).evaluate().length;
    expect(first, inInclusiveRange(9, 13));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -600));
    await tester.pump();
    await tester.pump();
    expect(find.byType(Image).evaluate().length, greaterThan(first));
    expect(find.byType(Image).evaluate().length, lessThan(30));
  });

  test('only a real increase is marked as ready for more weight', () {
    final up = progressionJson(attention: true, current: 60, next: 62.5);
    expect(Progression.fromJson(up).readyForMore, isTrue);
    expect(Progression.fromJson({...up, 'action': 'deload', 'nextWeightKg': 55}).readyForMore, isFalse);
    expect(Progression.fromJson(progressionJson()).readyForMore, isFalse);
  });
}
