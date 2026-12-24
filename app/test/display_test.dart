import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:palier/core/models.dart';
import 'package:palier/features/log_page.dart';
import 'package:palier/features/today_page.dart';
import 'package:palier/ui/load_visual.dart';
import 'package:palier/ui/theme.dart';

import 'samples.dart';

void main() {
  test('plates for a bar', () {
    expect(platesPerSide(100), [25, 15]);
    expect(platesPerSide(62.5), [20, 1.25]);
    expect(platesPerSide(20), isEmpty);
    expect(platesPerSide(15), isEmpty);
    expect(plateMath(Equipment.barbell, 100), 'Each side: 25 + 15');
    expect(plateMath(Equipment.barbell, 61), 'Each side: about 20');
    expect(plateMath(Equipment.barbell, 20), 'Empty bar');
    expect(plateMath(Equipment.cable, 60), isNull);
  });

  test('sets read the way people say them', () {
    SetEntry s(double kg, int reps, {bool warmup = false}) => SetEntry(weightKg: kg, reps: reps, isWarmup: warmup);
    expect(describeSets([s(60, 10), s(60, 10), s(60, 10)]), '3 × 10 at 60 kg');
    expect(describeSets([s(40, 10, warmup: true), s(60, 10), s(60, 8)]), '10, 8 at 60 kg');
    expect(describeSets([s(0, 12), s(0, 12)]), '2 × 12 reps');
  });

  Widget host(Widget child) => MaterialApp(
        theme: buildTheme(Brightness.light),
        home: MediaQuery(data: const MediaQueryData(size: Size(360, 780), disableAnimations: true), child: Scaffold(body: SingleChildScrollView(child: child))),
      );

  for (final equipment in Equipment.values) {
    testWidgets('the advice fits a small phone with large text: ${equipment.name}', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 700)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final p = Progression.fromJson(progressionJson(name: 'Close-grip incline bench press', equipment: equipment.name, attention: true, current: 117.5, next: 122.5));
      await tester.pumpWidget(MediaQuery.withClampedTextScaling(minScaleFactor: 1.4, maxScaleFactor: 1.4, child: host(RubberTile(child: LoadStatement(progression: p)))));
      expect(find.text('122.5'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('changing a weight carries to the later sets that had the same one', (tester) async {
    var sets = const [SetEntry(weightKg: 60, reps: 10), SetEntry(weightKg: 60, reps: 10), SetEntry(weightKg: 50, reps: 12)];
    await tester.pumpWidget(StatefulBuilder(builder: (context, setState) => host(SetsEditor(sets: sets, step: 2.5, onChanged: (v) => setState(() => sets = v)))));
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pump();
    expect([for (final s in sets) s.weightKg], [62.5, 62.5, 50]);
  });
}
