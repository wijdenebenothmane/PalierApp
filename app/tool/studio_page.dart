// The movements as the graphics chip draws them, to check them by eye.
// flutter build web --release -t tool/studio_page.dart -o <folder>, serve it, then open
//   /#guide:squat                         one guide, playing
//   /#squat:1,deadlift:0:90,dip:0.5::2    a sheet of stills: slug : how far : yaw : number of a mistake : closer : joint to look at, such as shoulder
//   /#film:squat,dip                      tiles for make_pictures.py; frame(n) in the page shows picture n of each movement
// With man: or woman: in front of any of these, that figure shows them instead of the grey one; with own:, the figure in own.palier beside the page.
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:palier/core/performer.dart';
import 'package:palier/features/form_guide.dart';
import 'package:palier/moves/actor.dart';
import 'package:palier/moves/figure.dart';
import 'package:palier/moves/lens.dart';
import 'package:palier/moves/move.dart';
import 'package:palier/moves/moves.dart';
import 'package:palier/moves/stage.dart';
import 'package:palier/moves/studio.dart';
import 'package:palier/moves/theatre.dart';
import 'package:palier/ui/theme.dart';

import 'cardio.dart';

final _asked = RegExp(r'^(?:(man|woman|own):)?(.*)$').firstMatch(Uri.decodeComponent(Uri.base.fragment))!;
final what = _asked[2]!;
Move known(String slug) => moves[slug] ?? cardioMoves.firstWhere((m) => m.slug == slug);
Actor get actor => Performer.instance.actor;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_asked[1] == 'own') await Performer.instance.bring(await http.readBytes(Uri.base.resolve('own.palier')));
  await Performer.instance.set(Cast.values.asNameMap()[_asked[1]] ?? Cast.anatomy);
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.dark),
    home: Scaffold(
      backgroundColor: const Color(0xFF1C2125),
      body: what.startsWith('guide:')
          ? SingleChildScrollView(child: FormGuide(slug: what.substring(6), name: what.substring(6)))
          : what.startsWith('film:')
          ? const _Film()
          : _Sheet([for (final s in (what == 'all' ? moves.keys.join(':1,') : what).split(',')) s.split(':')]),
    ),
  ));
}

class _Sheet extends StatelessWidget {
  _Sheet(this.shots) {
    count = shots.length;
  }

  static int count = 0;

  final List<List<String>> shots;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final across = sqrt(shots.length * box.maxWidth / box.maxHeight).ceil(), size = min(box.maxWidth / across, box.maxHeight / (shots.length / across).ceil());
        return Wrap(children: [for (final s in shots) SizedBox.square(dimension: size, child: _Still(s))]);
      });
}

class _Still extends StatefulWidget {
  const _Still(this.what);

  final List<String> what;

  @override
  State<_Still> createState() => _StillState();
}

class _StillState extends State<_Still> {
  static int _ready = 0;
  Theatre? _theatre;
  bool _shown = false;
  late final Move move = known(widget.what[0]);
  double get t => double.tryParse(widget.what.elementAtOrNull(1) ?? '') ?? 1;
  late final flaw = switch (int.tryParse(widget.what.elementAtOrNull(3) ?? '')) { final n? => move.wrong[n - 1].flaw, _ => null };
  late final Shot shot = move.shot(Take(t, flaw: flaw));
  late final Figure figure = Figure(shot.pose, effort: {for (final r in move.works) r: 1}, build: actor.build);

  Lens lens(Size size) {
    String? word(int i) => widget.what.elementAtOrNull(i);
    final c = move.camera(yaw: double.tryParse(word(2) ?? ''), aspect: size.width / size.height, room: _theatre?.room(move) ?? actor.room ?? 1), joint = Side.values.asNameMap()[word(5)], middle = Middle.values.asNameMap()[word(5)];
    final centre = joint != null ? figure.sides[0][joint.index].at.o : middle != null ? figure.middle[middle.index].at.o : c.centre;
    return Lens(Camera(yaw: c.yaw, pitch: c.pitch, centre: centre, reach: c.reach / (double.tryParse(word(4) ?? '') ?? 1)), size);
  }

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final theatre = await openStudio(actor);
    _theatre = theatre;
    await theatre.prepare(shot, figure, lens(const Size(300, 300)), move.glow);
    if (mounted) setState(() => _shown = true);
    if (++_ready == _Sheet.count) WidgetsBinding.instance.addPostFrameCallback((_) => globalContext['ready'] = true.toJS);
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: !_shown ? null : _StillPainter(this, MediaQuery.devicePixelRatioOf(context)));
}

class _StillPainter extends CustomPainter {
  _StillPainter(this.s, this.ratio) : super(repaint: s._theatre!.again);

  final _StillState s;
  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    s._theatre!.paint(canvas, s.lens(size), ratio, s.shot, s.figure);
    (TextPainter(text: TextSpan(text: s.widget.what.join(' '), style: const TextStyle(fontSize: 9, color: Color(0xFF9AA6AE))), textDirection: TextDirection.ltr)..layout()).paint(canvas, const Offset(3, 2));
  }

  @override
  bool shouldRepaint(_StillPainter old) => true;
}

/// One repetition, in pictures of a twentieth of a second. The far end comes first: a squat is easier to recognise at the bottom.
class _Film extends StatefulWidget {
  const _Film();

  @override
  State<_Film> createState() => _FilmState();
}

class _FilmState extends State<_Film> {
  static const tile = 160.0;
  final slugs = what.substring(5).split(',');
  final actors = <(Move, Theatre)>[];
  final frame = ValueNotifier(0);

  static double _at(Move m, int f) {
    const effort = 15, easy = 21;
    final first = m.lowerFirst ? easy : effort, second = m.lowerFirst ? effort : easy;
    return f <= second ? 1 - part(f / second, 0, 1) : part((f - second) / first, 0, 1);
  }

  Shot shot(Move m) => m.shot(Take(_at(m, frame.value)));
  Figure figure(Move m, Shot s) => Figure(s.pose, effort: {for (final r in m.works) r: 0.8}, build: actor.build);

  @override
  void initState() {
    super.initState();
    globalContext['frame'] = ((int n) => frame.value = n).toJS;
    _open();
  }

  Future<void> _open() async {
    for (final slug in slugs) {
      final m = known(slug), theatre = await openStudio(actor), s = shot(m);
      await theatre.prepare(s, figure(m, s), Lens(m.camera(room: theatre.room(m)), const Size.square(tile)), m.glow);
      actors.add((m, theatre));
    }
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => globalContext['ready'] = true.toJS);
  }

  @override
  Widget build(BuildContext context) => Wrap(children: [
        for (final (m, theatre) in actors) SizedBox.square(dimension: tile, child: RepaintBoundary(child: CustomPaint(painter: _FilmPainter(this, m, theatre)))),
      ]);
}

class _FilmPainter extends CustomPainter {
  _FilmPainter(this.film, this.move, this.theatre) : super(repaint: Listenable.merge([film.frame, theatre.again]));

  final _FilmState film;
  final Move move;
  final Theatre theatre;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final s = film.shot(move);
    theatre.paint(canvas, Lens(move.camera(room: theatre.room(move)), size), 4, s, film.figure(move, s), effort: 0.8);
  }

  @override
  bool shouldRepaint(_FilmPainter old) => false;
}
