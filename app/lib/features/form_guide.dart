import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/performer.dart';
import '../core/store.dart';
import '../moves/actor.dart';
import '../moves/body.dart';
import '../moves/figure.dart';
import '../moves/lens.dart';
import '../moves/move.dart';
import '../moves/moves.dart';
import '../moves/props.dart';
import '../moves/space.dart';
import '../moves/stage.dart';
import '../moves/studio.dart' deferred as studio;
import '../moves/theatre.dart';
import '../ui/move_picture.dart';
import '../ui/load_visual.dart';
import '../ui/on_screen.dart';
import '../ui/theme.dart';

String _say(Say s) => t(s.$1, s.$2);

extension on Region {
  String get label => switch (this) {
        Region.none => '',
        Region.chest => t('Chest', 'Pectoraux'),
        Region.lats => t('Lats', 'Grands dorsaux'),
        Region.traps => t('Traps', 'Trapèzes'),
        Region.midBack => t('Mid back', 'Milieu du dos'),
        Region.lowerBack => t('Lower back', 'Lombaires'),
        Region.frontDelt => t('Front of the shoulders', 'Avant des épaules'),
        Region.sideDelt => t('Side of the shoulders', 'Côté des épaules'),
        Region.rearDelt => t('Back of the shoulders', 'Arrière des épaules'),
        Region.biceps => t('Biceps', 'Biceps'),
        Region.triceps => t('Triceps', 'Triceps'),
        Region.forearms => t('Forearms', 'Avant-bras'),
        Region.quads => t('Quads', 'Quadriceps'),
        Region.hamstrings => t('Hamstrings', 'Ischios'),
        Region.adductors => t('Inner thighs', 'Adducteurs'),
        Region.glutes => t('Glutes', 'Fessiers'),
        Region.calves => t('Calves', 'Mollets'),
        Region.abs => t('Abs', 'Abdominaux'),
        Region.obliques => t('Obliques', 'Obliques'),
      };
}

/// The guide in a sheet, from anywhere an exercise is listed.
Future<void> showFormGuide(BuildContext context, {required String slug, required String name, String? exerciseId}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true, // over the tabs: the movement needs the room
      builder: (sheet) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(sheet).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(header: true, child: Text(name, style: Type.heading)),
          const SizedBox(height: 12),
          FormGuide(slug: slug, name: name, progression: exerciseId == null ? null : context.read<TrainingStore>().progressionOf(exerciseId)),
          if (exerciseId != null) ...[
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () {
                Navigator.pop(sheet);
                context.push('/exercise/$exerciseId');
              },
              child: Text(t('Your progress on this exercise', 'Vos progrès sur cet exercice')),
            ),
          ],
        ]),
      ),
    );

/// What the stage is showing: the clock, the point of view and the version played.
class _Film extends ChangeNotifier {
  _Film(this.move) : yaw = move.yaw, pitch = move.pitch;

  final Move move;
  double seconds = 0, speed = 1, yaw, pitch;

  /// A slow sway shows that the scene has depth, until someone takes hold of it.
  double _sway = 0;
  double? _turnTo;
  bool swaying = true, playing = true, scrubbing = false;
  Mistake? mistake, _before;

  /// From 0 to 1 while one version turns into another.
  double _change = 1;

  /// 0 or 1: the half of the repetition being played.
  late final half = ValueNotifier(move.half(0));

  /// Position on the time line, in small steps: the slider need not be rebuilt sixty times a second.
  final mark = ValueNotifier(0.0);

  double get cycle => move.cycle(mistake?.flaw);
  double get position => (seconds % cycle) / cycle;
  double get view => yaw + (swaying ? 15 * sin(_sway * 0.45) : 0);
  bool get moving => (playing && !scrubbing) || _turnTo != null || _change < 1;

  void tick(double dt) {
    _change = min(1, _change + dt / 0.5);
    if (playing && !scrubbing) {
      seconds += dt * speed;
      if (swaying) _sway += dt;
    }
    if (_turnTo case final to?) {
      final left = to - yaw;
      yaw += left * min(1, dt * 7);
      if (left.abs() < 0.3) {
        yaw = to;
        _turnTo = null;
      }
    }
    _changed();
  }

  void _changed() {
    half.value = move.half(seconds, mistake?.flaw);
    mark.value = scrubbing ? position : (position * 90).roundToDouble() / 90;
    notifyListeners();
  }

  void seek(double position) {
    seconds = position.clamp(0, 0.9999) * cycle;
    _changed();
  }

  void _hold() {
    yaw = view;
    swaying = false;
  }

  void drag(Offset by) {
    if (swaying) _hold();
    _turnTo = null;
    yaw -= by.dx * 0.5;
    pitch = (pitch + by.dy * 0.35).clamp(0, 70);
    notifyListeners();
  }

  /// A quarter turn around the mannequin.
  void turn() {
    if (swaying) _hold();
    _turnTo = (_turnTo ?? yaw) + 90;
  }

  /// Everything to draw now: between two versions while one turns into the other.
  (Shot, Figure) now(List<double>? plates) {
    (Shot, Figure) version(Mistake? m) {
      final at = position * move.cycle(m?.flaw), flaw = m?.flaw, effort = move.effort(at, flaw);
      final shot = move.shot(Take(move.progress(at, flaw), flaw: flaw, plates: plates));
      return (shot, Figure(shot.pose, breath: move.breath(at, flaw), effort: {for (final r in move.helps) r: effort * 0.6, for (final r in move.works) r: effort}));
    }

    final to = version(mistake);
    if (_change >= 1) return to;
    final from = version(_before), k = part(_change, 0, 1);
    return (Shot(to.$1.pose, Gear.between(from.$1.gear, to.$1.gear, k)), Figure.between(from.$2, to.$2, k));
  }

  /// [still]: at once, for people who do not want things to move.
  void show(Mistake? m, {bool still = false}) {
    if (m == mistake) return;
    final at = position;
    _before = mistake;
    _change = still ? 1 : 0;
    mistake = m;
    seconds = at * cycle;
    _changed();
  }

  @override
  void dispose() {
    half.dispose();
    mark.dispose();
    super.dispose();
  }
}

/// How to do an exercise: a mannequin repeats it in 3D, in good form or making the usual mistakes, next to the instructions.
class FormGuide extends StatefulWidget {
  const FormGuide({super.key, required this.slug, required this.name, this.progression});

  final String slug, name;

  /// When known, the bar carries the user's next weight.
  final Progression? progression;

  /// Whether the graphics chip draws. Off in tests, which have none, and once it proved too slow.
  static bool graphics = true;

  @override
  State<FormGuide> createState() => _FormGuideState();
}

class _FormGuideState extends State<FormGuide> with SingleTickerProviderStateMixin {
  late Move _move = moves[widget.slug]!;
  late _Film _film = _Film(_move);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _load = 0.016, _struggle = 0;
  bool _halved = false, _skip = false;
  Theatre? _theatre;

  /// The figure before, while the new one fades in over it.
  Theatre? _leaving;
  Timer? _left;

  /// Whom [_theatre] shows, and whether somebody else is on the way.
  Actor _actor = Performer.instance.actor;
  bool _changing = false;

  /// The mannequin drawn without the graphics chip, where that one cannot be used.
  Stage? _stage;
  bool _ready = false, _prepared = false;

  @override
  void initState() {
    super.initState();
    Performer.instance.addListener(_recast);
    _open();
  }

  Future<void> _open() async {
    // On an old phone or a very slow connection, a simpler mannequin is better than none.
    final late = Timer(const Duration(seconds: 25), _draw);
    try {
      if (!FormGuide.graphics) throw UnsupportedError('switched off');
      await studio.loadLibrary();
      final theatre = await _cast();
      if (!mounted) return theatre.dispose();
      _theatre = theatre;
      await _prepare();
      if (_actor != Performer.instance.actor) unawaited(_recast());
    } catch (e) {
      debugPrint('3D without the graphics chip: $e');
      _theatre?.dispose();
      _theatre = null;
      await _draw();
    } finally {
      late.cancel();
    }
  }

  Future<Theatre> _cast() async {
    final actor = _actor = Performer.instance.actor;
    try {
      return await studio.openStudio(actor);
    } catch (e) {
      if (actor == Actor.usual) rethrow;
      debugPrint('No anime mode: $e');
      if (e is OwnFigureGone) {
        // The browser cleared it away: Azren stands in, and the profile says that there is none.
        if (Performer.instance.own == actor) await Performer.instance.dismiss();
        return _cast();
      }
      // The usual figure is better than none.
      _actor = Actor.usual;
      unawaited(Performer.instance.set(anime: false));
      return studio.openStudio(_actor);
    }
  }

  /// The other figure takes over, in the middle of the movement.
  Future<void> _recast() async {
    if (_changing || !_prepared || _theatre == null || _actor == Performer.instance.actor) return;
    setState(() => _changing = true);
    Theatre? next;
    try {
      next = await _cast();
      final move = _move;
      final (shot, figure) = _film.now(_plates);
      await next.prepare(shot, figure, _lens(const Size(400, 400), next), move.glow);
      if (!mounted || _theatre == null || move != _move) return next.dispose();
      _finishLeaving();
      setState(() {
        _leaving = _theatre;
        _theatre = next;
      });
      _left = Timer(const Duration(milliseconds: 600), _finishLeaving);
    } catch (e) {
      debugPrint('The figure stays: $e');
      next?.dispose();
    } finally {
      _changing = false;
      if (mounted) setState(() {});
    }
    if (mounted && _actor != Performer.instance.actor) unawaited(_recast()); // switched back meanwhile
  }

  void _finishLeaving() {
    _left?.cancel();
    _leaving?.dispose();
    _leaving = null;
  }

  /// Too slow for this device: remembered, so that the next guide does not try again.
  void _giveUp() {
    FormGuide.graphics = false;
    final theatre = _theatre;
    _theatre = null;
    _prepared = false;
    _struggle = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => theatre?.dispose());
    unawaited(_draw());
  }

  Future<void> _draw() async {
    try {
      final body = BodyMesh.loaded ?? await BodyMesh.load();
      if (mounted && !_prepared) setState(() => _stage = Stage(body));
    } catch (_) {} // The instructions below remain.
  }

  Future<void> _prepare() async {
    final move = _move;
    final (shot, figure) = _film.now(_plates);
    await _theatre?.prepare(shot, figure, _lens(const Size(400, 400), _theatre), move.glow);
    if (mounted && _theatre != null && move == _move) setState(() => _prepared = true);
  }

  Lens _lens(Size size, Theatre? theatre) => Lens(_move.camera(yaw: _film.view, pitch: _film.pitch, aspect: size.width / size.height, wide: true, room: theatre?.room(_move) ?? 1), size);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_ready) {
      _ready = true;
      if (context.still) {
        // Nothing moves until asked: start on the most telling position.
        _film
          ..playing = false
          ..swaying = false
          ..seek(_farEnd);
      }
      _ticker.start();
    }
  }

  @override
  void didUpdateWidget(FormGuide old) {
    super.didUpdateWidget(old);
    if (old.slug != widget.slug) {
      _film.dispose();
      _move = moves[widget.slug]!;
      _film = _Film(_move);
      _prepared = false;
      unawaited(_prepare().catchError((_) => _draw()));
    }
  }

  @override
  void dispose() {
    Performer.instance.removeListener(_recast);
    _ticker.dispose();
    _film.dispose();
    _finishLeaving();
    _theatre?.dispose();
    super.dispose();
  }

  double get _farEnd => (Move.pause * 1.4 + _move.firstHalf(null)) / _move.cycle();

  void _onTick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    if (!_film.moving) {
      _last = now;
      return;
    }
    if (_prepared) {
      // The studio lowers its own quality on slow phones. Where not even that helps, there is no real graphics chip.
      _struggle = dt > 0.12 ? _struggle + min(dt, 0.6) : max(0, _struggle - dt);
      if (_struggle > 3.5) _giveUp();
    } else {
      // A phone that cannot keep up looks better at a steady half speed than at an uneven full one.
      _load += (min(dt / (_halved ? 2 : 1), 0.1) - _load) * 0.05;
      if (!_halved && _load > 0.022) _halved = true;
      if (_halved && (_skip = !_skip)) return;
    }
    _last = now;
    _film.tick(min(dt, 0.1));
  }

  List<double>? get _plates {
    final p = widget.progression;
    if (p == null || !_move.bar || p.equipment != Equipment.barbell || p.nextWeightKg < 20 || widget.slug == 't-bar-row') return null;
    return platesPerSide(p.nextWeightKg);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, mistake = _film.mistake, plates = _plates;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: ColoredBox(
          color: Palette.rubber,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            LayoutBuilder(builder: (context, box) => SizedBox(height: min(box.maxWidth * 0.98, 430), child: Stack(fit: StackFit.expand, children: [_scene(plates), if (_theatre != null) Positioned(top: 8, right: 8, child: _animeButton())]))),
            _controls(),
            Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 12), child: _versions()),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      AnimatedSize(
        duration: context.still ? Duration.zero : const Duration(milliseconds: 220),
        curve: curve,
        alignment: Alignment.topCenter,
        child: mistake == null ? _steps() : _correction(mistake),
      ),
      const SizedBox(height: 16),
      _muscles(c),
      if (plates != null) ...[
        const SizedBox(height: 10),
        Text(
          t('The bar is loaded with your next weight, ${kg(widget.progression!.nextWeightKg)} kg.', 'La barre porte votre prochain poids, ${kg(widget.progression!.nextWeightKg)} kg.'),
          style: Type.small.copyWith(color: c.ink2),
        ),
      ],
    ]);
  }

  Widget _scene(List<double>? plates) {
    final theatre = _prepared ? _theatre : null, stage = theatre == null ? _stage : null;
    return Semantics(
      image: true,
      label: t('${widget.name} shown in 3D by a mannequin', '${widget.name} montré en 3D par un mannequin'),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) => _held = d.localPosition,
          onHorizontalDragUpdate: (d) {
            _film.drag(d.localPosition - _held);
            _held = d.localPosition;
          },
          child: AnimatedSwitcher(
            duration: context.still ? Duration.zero : const Duration(milliseconds: 350),
            child: theatre == null && stage == null
                ? _waiting()
                : RepaintBoundary(
                    key: ObjectKey(theatre ?? stage),
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _ScenePainter(_film, theatre, stage, plates, MediaQuery.devicePixelRatioOf(context), _lens),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// The small picture of the movement, already on the device, until the real thing is there.
  Widget _waiting() => Stack(fit: StackFit.expand, children: [
        if (!context.still) Center(child: AspectRatio(aspectRatio: 1, child: Opacity(opacity: 0.55, child: MovePicture(slug: widget.slug)))),
        Align(
          alignment: Alignment.bottomCenter,
          child: Semantics(
            label: t('Loading the 3D view', 'Chargement de la vue 3D'),
            child: const LinearProgressIndicator(minHeight: 2, color: Color(0xFF8AB0FF), backgroundColor: Color(0x00000000)),
          ),
        ),
      ]);

  Widget _animeButton() => ListenableBuilder(
        listenable: Performer.instance,
        builder: (context, _) {
          final on = Performer.instance.anime;
          return Semantics(
            button: true, toggled: on,
            label: t('Anime mode', 'Mode anime'),
            excludeSemantics: true,
            onTap: () => Performer.instance.set(anime: !on),
            child: Material(
              color: on ? const Color(0xFF7C4DF0) : const Color(0xCC2B343A),
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => Performer.instance.set(anime: !on),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_changing) const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) else const Icon(Icons.bolt, size: 18, color: Colors.white),
                    const SizedBox(width: 6),
                    Text('Anime', style: Type.smallStrong.copyWith(color: Colors.white)),
                  ]),
                ),
              ),
            ),
          );
        },
      );

  Offset _held = Offset.zero;

  Widget _controls() {
    const colour = Palette.onRubber;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(children: [
        IconButton(
          tooltip: _film.playing ? t('Pause', 'Pause') : t('Play', 'Lecture'), color: colour,
          onPressed: () => setState(() => _film.playing = !_film.playing),
          icon: Icon(_film.playing ? Icons.pause : Icons.play_arrow),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 3, activeTrackColor: const Color(0xFF8AB0FF), inactiveTrackColor: const Color(0xFF3F4B53), thumbColor: colour, overlayColor: const Color(0x228AB0FF),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7), overlayShape: const RoundSliderOverlayShape(overlayRadius: 18)),
            // The only control that keeps changing.
            child: RepaintBoundary(
              child: ValueListenableBuilder(
                valueListenable: _film.mark,
                builder: (context, at, _) => Slider(
                value: at,
                semanticFormatterCallback: (_) => _say(_film.half.value == 0 ? _move.firstName : _move.secondName),
                onChangeStart: (_) => _film.scrubbing = true,
                onChangeEnd: (_) => _film.scrubbing = false,
                onChanged: _film.seek,
                ),
              ),
            ),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: _film.speed == 1 ? Palette.onRubber2 : const Color(0xFF8AB0FF), padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(48, 48)),
          onPressed: () => setState(() => _film.speed = _film.speed == 1 ? 0.4 : 1),
          child: Semantics(toggled: _film.speed != 1, child: Text(t('Slow', 'Ralenti'), style: Type.smallStrong)),
        ),
        IconButton(tooltip: t('Turn around', 'Tourner autour'), color: colour, onPressed: _film.turn, icon: const Icon(Icons.threesixty)),
      ]),
    );
  }

  /// Good form, then each mistake.
  Widget _versions() => LayoutBuilder(builder: (context, box) {
    // Four buttons on a narrow phone have no room for icons.
    final icons = box.maxWidth / (_move.wrong.length + 1) > 100;
    Widget option(String label, IconData icon, Mistake? m, Color colour) {
      final on = _film.mistake == m;
      return Expanded(
        child: Semantics(
          button: true, selected: on,
          child: Material(
            color: on ? colour : const Color(0xFF2B343A),
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _film.show(m, still: context.still)),
              child: Container(
                constraints: const BoxConstraints(minHeight: 46),
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                alignment: Alignment.center,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icons) ...[Icon(icon, size: 17, color: on ? Palette.onYellow : colour), const SizedBox(width: 5)],
                  Flexible(child: Text(label, textAlign: TextAlign.center, style: Type.smallStrong.copyWith(color: on ? Palette.onYellow : icons ? Palette.onRubber : colour))),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Row(children: [
      option(t('Good form', 'Bon geste'), Icons.check, null, const Color(0xFF4CC98A)),
      for (final (i, m) in _move.wrong.indexed) ...[
        SizedBox(width: icons ? 8 : 6),
        option(t('Mistake ${i + 1}', 'Erreur ${i + 1}'), Icons.close, m, const Color(0xFFFF7C78)),
      ],
    ]);
  });

  Widget _steps() => ValueListenableBuilder(
        valueListenable: _film.half,
        builder: (context, half, _) {
          final c = context.c, effort = _move.lowerFirst ? 1 : 0;
          Widget step(String title, String text, {int? of}) {
            final now = of == half && !context.still;
            return AnimatedContainer(
              duration: context.still ? Duration.zero : const Duration(milliseconds: 180),
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
              decoration: BoxDecoration(color: now ? c.inset : c.inset.withValues(alpha: 0), borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(title, style: Type.strong)),
                  if (of != null) ...[
                    Icon(Icons.air, size: 16, color: c.ink3),
                    const SizedBox(width: 4),
                    Text(of == effort ? t('Breathe out', 'Soufflez') : t('Breathe in', 'Inspirez'), style: Type.small.copyWith(color: c.ink2)),
                  ],
                ]),
                const SizedBox(height: 2),
                Text(text, style: Type.body.copyWith(color: c.ink2)),
              ]),
            );
          }

          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            step(t('Getting set', 'La mise en place'), _say(_move.setup)),
            step(_say(_move.firstName), _say(_move.go), of: 0),
            step(_say(_move.secondName), _say(_move.back), of: 1),
          ]);
        },
      );

  Widget _correction(Mistake m) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.error_outline, color: c.red),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_say(m.title), style: Type.strong),
            const SizedBox(height: 2),
            Text(_say(m.fix), style: Type.body.copyWith(color: c.ink2)),
          ]),
        ),
      ]),
    );
  }

  Widget _muscles(Palette c) {
    Widget line(Color dot, String title, List<Region> regions) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 3, 12, 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(margin: const EdgeInsets.only(top: 4, right: 10), width: 12, height: 12, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: title, style: Type.smallStrong),
                TextSpan(text: [for (final (i, r) in regions.indexed) i == 0 ? r.label : r.label.toLowerCase()].join(', '), style: Type.small.copyWith(color: c.ink2)),
              ])),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      line(const Color(0xFF2A66F0), t('Works  ', 'Travaille  '), _move.works),
      if (_move.helps.isNotEmpty) line(const Color(0xFF8FB4FA), t('Helps  ', 'Aide  '), _move.helps),
    ]);
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.film, this.theatre, this.stage, this.plates, this.ratio, this.aim) : super(repaint: theatre == null ? film : Listenable.merge([film, theatre.again]));

  final _Film film;

  /// One of the two draws.
  final Theatre? theatre;
  final Stage? stage;
  final List<double>? plates;
  final double ratio;
  final Lens Function(Size, Theatre?) aim;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = ui.Gradient.radial(Offset(size.width / 2, size.height * 0.45), size.longestSide * 0.62, const [Color(0xFF2C363D), Palette.rubber]),
    );

    final move = film.move, flaw = film.mistake?.flaw;
    final (shot, figure) = film.now(plates);
    final lens = aim(size, theatre), camera = lens.camera;
    if (theatre case final theatre?) {
      theatre.paint(canvas, lens, ratio.clamp(1.6, 2.5), shot, figure, effort: move.effort(film.seconds, flaw));
    } else if (stage case final stage?) {
      _draw(canvas, size, stage, shot, camera);
    }

    if (move.path) {
      final dot = Paint()..color = const Color(0x80F1F4F5);
      for (final path in _paths()) {
        for (final p in path) {
          canvas.drawCircle(lens.project(p), 1.6, dot);
        }
      }
    }
    if (film.mistake case final m?) {
      final radius = size.shortestSide * 0.066;
      for (final p in move.look(m.spot, shot.pose)) {
        final at = lens.project(p);
        canvas.drawCircle(at, radius, Paint()..color = const Color(0x33F0484D));
        canvas.drawCircle(at, radius, Paint()..color = wrongColour..style = PaintingStyle.stroke..strokeWidth = 3);
      }
    }
  }

  void _draw(Canvas canvas, Size size, Stage stage, Shot shot, Camera camera) {
    if (ratio >= 2) return stage.paint(canvas, size, shot, camera, glow: film.move.glow);
    // Triangles have hard edges: on ordinary screens, draw twice as large and shrink.
    final recorder = ui.PictureRecorder();
    stage.paint(Canvas(recorder)..scale(2), size, shot, camera, glow: film.move.glow);
    final picture = recorder.endRecording();
    final image = picture.toImageSync((size.width * 2).ceil(), (size.height * 2).ceil());
    canvas.drawImageRect(image, Rect.fromLTWH(0, 0, size.width * 2, size.height * 2), Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
    image.dispose();
    picture.dispose();
  }

  static final _known = <(String, Flaw?), List<List<V3>>>{};

  List<List<V3>> _paths() => _known[(film.move.slug, film.mistake?.flaw)] ??= film.move.trace(film.mistake?.flaw);

  @override
  bool shouldRepaint(_ScenePainter old) => old.film != film || old.theatre != theatre || old.stage != stage || old.ratio != ratio || old.plates != plates;
}

/// The guide as a section of a page. It stops moving when scrolled away.
class FormSection extends StatelessWidget {
  const FormSection({super.key, required this.slug, required this.name, this.progression});

  final String slug, name;
  final Progression? progression;

  @override
  Widget build(BuildContext context) => OnScreen(child: FormGuide(slug: slug, name: name, progression: progression));
}
