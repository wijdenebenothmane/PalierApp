import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_scene/gpu.dart' show IndexType;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'actor.dart';
import 'body.dart';
import 'figure.dart';
import 'figure_mesh.dart';
import 'lens.dart';
import 'move.dart';
import 'pose.dart';
import 'props.dart';
import 'space.dart';
import 'stage.dart' show Shot;
import 'studio_props.dart';
import 'theatre.dart';

/// Fails where the graphics chip cannot be used; the caller then keeps the drawn mannequin of stage.dart.
Future<Theatre> openStudio(Actor actor) async {
  _shared.removeWhere((other, _) => other is OwnFigure && other != actor);
  try {
    return Studio._(await (_shared[actor] ??= _Shared.load(actor)..ignore()));
  } catch (_) {
    if (actor != Actor.usual) _shared.remove(actor)?.ignore(); // perhaps the connection failed: the next time it may work
    rethrow;
  }
}

final _shared = <Actor, Future<_Shared>>{};
Future<PropMaker>? _props;

/// Lets the build leave everything else out of the shaders, which compile much sooner for it.
final _lighting = SceneFeatures.define(const {SceneFeature.shadows});

/// What every guide with the same figure has in common: loaded once, kept for the life of the app.
class _Shared {
  _Shared(this.actor, this.mesh, this.paint, this.body, this.relief, this.finish, this.props);

  final Actor actor;

  final FigureMesh mesh;
  final SkinPaint paint;
  final SkinnedGeometry body;
  final Texture2D relief, finish;
  final PropMaker props;

  /// How much room each movement takes, once it was looked up.
  final rooms = <String, double>{};

  /// The last movements seen: colours on the skin, and light of the muscles.
  final _looks = <String, (Texture2D, Texture2D)>{};

  static Future<_Shared> load(Actor actor) async {
    if (actor is OwnFigure) await actor.open();
    final (data, paint, _) = await (actor.file('figure.bin'), SkinPaint.load(actor), Scene.initializeStaticResources()).wait;
    final mesh = FigureMesh.parse(ByteData.sublistView(data), build: actor.build);
    if (actor is OwnFigure) actor.close();
    final body = SkinnedGeometry()
      ..uploadVertexData(mesh.vertices, mesh.points, mesh.triangles, indexType: IndexType.int16)
      // The skin moves with the joints: wherever they go in the gym, it is there.
      ..setLocalBounds(vm.Aabb3.minMax(vm.Vector3(-3, -1, -3), vm.Vector3(3, 4, 3)), vm.Sphere.centerRadius(vm.Vector3(0, 1, 0), 5));
    final n = paint.size;
    return _Shared(actor, mesh, paint, body, await _texture(paint.relief, n, TextureContent.normal), await _texture(paint.finish, n, TextureContent.data), await (_props ??= PropMaker.make()));
  }

  static Future<Texture2D> _texture(Uint8List pixels, int size, TextureContent content) async {
    // Let the page draw between two of these.
    await Future<void>.delayed(Duration.zero);
    return Texture2D.fromPixels(pixels, size, size, content: content);
  }

  Future<(Texture2D, Texture2D)> look(Map<Region, (int, double)> glow) async {
    final key = [for (final e in glow.entries) '${e.key.index}:${e.value}'].join(' ');
    if (_looks[key] case final known?) return known;
    final skin = await _texture(paint.colours(glow), paint.size, TextureContent.color);
    final light = await _texture(paint.light(glow), paint.size ~/ 2, TextureContent.color);
    if (_looks.length > 5) _looks.remove(_looks.keys.first);
    return _looks[key] = (skin, light);
  }
}

class Studio implements Theatre {
  Studio._(this._own) {
    final skin = Skin();
    for (var i = 0; i < FigureMesh.joints; i++) {
      final joint = Node()..isJoint = true;
      _joints.add(joint);
      skin.joints.add(joint);
      _scene.add(joint);
    }
    _own.mesh.rest((i, at, scale) => skin.inverseBindMatrices.add(_matrix(Frame(at.r.turned, at.r.turned(at.o * -1.0)))));
    _skin
      ..normalTexture = _own.relief
      ..metallicRoughnessTexture = _own.finish
      ..metallicFactor = 0
      ..roughnessFactor = 1
      ..normalScale = 0.9;
    _scene
      ..features = _lighting
      ..add(Node(mesh: Mesh(_own.body, _skin))
        ..skin = skin
        ..frustumCulled = false)
      ..add(_floor)
      ..directionalLight = _lamp
      ..environmentIntensity = _own.actor.soft ? 1.05 : 0.55
      ..exposure = 1;
    // Slow phones get fewer pixels rather than fewer pictures.
    _scene.renderQuality
      ..adaptive = true
      ..targetFrameRate = 50
      ..minRenderScale = 0.55;
    _floor.mesh = Mesh(_own.props.floor, _own.props.floorLook);
  }

  final _Shared _own;
  final _scene = Scene();
  final _joints = <Node>[], _things = <_Thing>[];
  final _skin = PhysicallyBasedMaterial(), _floor = Node();
  late final _lamp = DirectionalLight(
    intensity: _own.actor.soft ? 2.1 : 3.3,
    castsShadow: true,
    shadowCascadeCount: 1,
    shadowMapResolution: 1536,
    shadowSoftness: 0.035,
    shadowNormalBias: 0.02,
    shadowDepthBias: 0.018,
  );
  bool _closed = false;

  static vm.Matrix4 _matrix(Frame f, [V3 s = const V3(1, 1, 1)]) {
    final (x, y, z, o) = (f.r.x, f.r.y, f.r.z, f.o);
    return vm.Matrix4(x.x * s.x, x.y * s.x, x.z * s.x, 0, y.x * s.y, y.y * s.y, y.z * s.y, 0, z.x * s.z, z.y * s.z, z.z * s.z, 0, o.x, o.y, o.z, 1);
  }

  static vm.Vector3 _v(V3 v) => vm.Vector3(v.x, v.y, v.z);

  @override
  Future<void> prepare(Shot shot, Figure figure, Lens lens, Map<Region, (int, double)> glow) async {
    final (colours, light) = await _own.look(glow);
    if (_closed) return;
    _skin
      ..baseColorTexture = colours
      ..emissiveTexture = light;
    final camera = _arrange(lens, shot, figure, 1);
    await _scene.warmUp([RenderView(camera: camera)], sliceBudget: const Duration(milliseconds: 30));
  }

  /// Puts everybody and everything in place.
  PerspectiveCamera _arrange(Lens lens, Shot shot, Figure figure, double effort) {
    _again.deaf = true;
    _own.mesh.place(figure, (i, at, scale) => _joints[i].localTransform = _matrix(at, scale));
    _skin
      ..emissiveFactor = vm.Vector4(1, 1, 1, 1)
      ..emissiveStrength = 0.10 + 0.42 * effort;

    final items = shot.gear.items;
    while (_things.length < items.length) {
      final thing = _Thing(_own.props);
      _things.add(thing);
      _scene.add(thing.node);
    }
    for (final (i, thing) in _things.indexed) {
      if (i < items.length) {
        thing.show(items[i], lens.opacity(items[i], shot.pose));
        thing.node.localTransform = _matrix(items[i].at, items[i].scale);
      }
      thing.node.visible = i < items.length;
    }

    final c = lens.camera.centre, reach = lens.camera.reach, radius = max(1.0, reach * 1.25);
    _floor.localTransform = vm.Matrix4.diagonal3Values(radius, 1, radius)..setTranslationRaw(c.x, 0, c.z);
    // The platform turns, the lamp stays with the viewer: up, to the left and in front, so that muscles read from every side.
    final flat = V3(lens.f.x, 0, lens.f.z).unit;
    _lamp
      ..direction = _v((lens.r * -0.52 + flat * 0.50 + V3.up * 0.95) * -1.0)
      ..shadowMaxDistance = lens.far + reach * 2.2;
    final wide = lens.size.height / 2 / lens.scale;
    _again.deaf = false;
    return PerspectiveCamera(
      position: _v(c + lens.f * lens.far),
      target: _v(c),
      fovRadiansY: 2 * atan(wide / lens.far),
      fovNear: lens.far * 0.45,
      fovFar: lens.far * 3,
    );
  }

  @override
  void paint(ui.Canvas canvas, Lens lens, double ratio, Shot shot, Figure figure, {double effort = 1}) {
    if (_closed || lens.size.isEmpty) return;
    _scene.render(_arrange(lens, shot, figure, effort), canvas, viewport: ui.Offset.zero & lens.size, pixelRatio: ratio);
  }

  @override
  double room(Move move) => _own.actor.room ?? (_own.rooms[move.slug] ??= _own.mesh.room(move));

  @override
  Build get build => _own.actor.build;

  @override
  Listenable get again => _again;
  late final _again = _Again(_scene.repaintRequested.listenable);

  @override
  void dispose() {
    _closed = true;
    _scene.dispose();
  }
}

/// One piece of equipment on stage. The same pieces come back from picture to picture; only their place changes.
class _Thing {
  _Thing(this._maker);

  final PropMaker _maker;
  final node = Node();
  Solid? _solid;
  int _colour = -1;
  double _kg = -1;
  PhysicallyBasedMaterial? _faded;
  bool _clear = false;

  void show(Prop p, double opacity) {
    final clear = opacity < 0.995;
    if (!identical(p.solid, _solid) || p.colour != _colour || p.kg != _kg || clear != _clear) {
      _solid = p.solid;
      _colour = p.colour;
      _kg = p.kg;
      _clear = clear;
      final look = _maker.look(p);
      _faded = clear ? PropMaker.copy(look) : null;
      node.mesh = Mesh(_maker.geometry(p), _faded ?? look);
    }
    if (_faded case final f?) f.baseColorFactor = f.baseColorFactor.clone()..w = opacity;
  }
}

/// Passes on that the scene wants to be painted again. It may say so while being painted, when Flutter would note it but
/// not draw another frame, and then ignore every later request: that waits until the frame is over.
class _Again extends ChangeNotifier {
  _Again(this._source);

  final Listenable _source;
  bool _waiting = false;

  /// While the scene is being arranged for a picture, every move of a joint is a change. The picture follows at once.
  bool deaf = false;

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) _source.addListener(_pass);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) _source.removeListener(_pass);
  }

  void _pass() {
    if (deaf) return;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.idle) return notifyListeners();
    if (_waiting) return;
    _waiting = true;
    scheduler.addPostFrameCallback((_) {
      _waiting = false;
      notifyListeners();
    });
  }
}
