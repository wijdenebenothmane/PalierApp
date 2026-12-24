// The 3D guide alone, to measure it: flutter build web --profile -t tool/bench.dart -o <folder>
import 'package:material_ui/material_ui.dart';
import 'package:palier/features/form_guide.dart';
import 'package:palier/ui/theme.dart';

void main() => runApp(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: FormGuide(slug: Uri.base.queryParameters['slug'] ?? 'squat', name: 'Bench'))),
    ));
