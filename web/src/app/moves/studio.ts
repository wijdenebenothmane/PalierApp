import {
  Bone, BufferGeometry, DirectionalLight, EquirectangularReflectionMapping, InterleavedBuffer, InterleavedBufferAttribute, LinearFilter, Matrix4, Mesh, MeshStandardMaterial, NeutralToneMapping,
  PCFShadowMap, PerspectiveCamera, Scene, Skeleton, SkinnedMesh, Texture, WebGLRenderer, BufferAttribute,
} from 'three';
import { Actor, OwnFigure, anatomy } from './actor';
import type { Figure } from './figure';
import { FigureMesh, SkinPaint, breathe } from './figure-mesh';
import type { Lens } from './lens';
import type { Glow, Move, Shot } from './move';
import type { Prop, Solid } from './props';
import { Frame, V3, atan2, max, pi } from './space';
import { PropMaker, texture } from './studio-props';

/**
 * The gym with its lamp, drawn by the graphics chip. There is one for the whole app: a browser allows few of them, and what it
 * has compiled and loaded once serves every guide. Its canvas moves to whichever guide is being drawn.
 */
class Gym {
  readonly renderer = new WebGLRenderer({ antialias: true, alpha: true, powerPreference: 'high-performance' });
  readonly canvas = this.renderer.domElement;
  readonly scene = new Scene();
  readonly camera = new PerspectiveCamera();
  private readonly lamp = new DirectionalLight(0xffffff, 1);
  private readonly floor: Mesh;
  private readonly things: Thing[] = [];
  onStage: Member | null = null;

  /** Slow phones get fewer pixels rather than fewer pictures. */
  private quality = 1;
  private pace = 0.016;
  private last = 0;
  private drawn = 0;

  constructor(private readonly props: PropMaker) {
    const { renderer, scene, lamp } = this;
    renderer.toneMapping = NeutralToneMapping;
    renderer.toneMappingExposure = 1;
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = PCFShadowMap;
    this.canvas.className = 'studio';
    this.canvas.ariaHidden = 'true';
    scene.environment = surroundings();
    lamp.castShadow = true;
    lamp.shadow.mapSize.set(1536, 1536);
    lamp.shadow.radius = 5;
    lamp.shadow.normalBias = 0.02;
    lamp.shadow.bias = -0.0008;
    this.floor = new Mesh(props.floor, props.floorLook);
    this.floor.receiveShadow = true;
    scene.add(lamp, lamp.target, this.floor);
  }

  add(member: Member) {
    member.body.visible = false;
    this.scene.add(member.body);
  }

  /** Puts everybody and everything in place. */
  arrange(member: Member, lens: Lens, shot: Shot, figure: Figure, effort: number) {
    const { scene, camera, lamp, floor, things } = this;
    if (this.onStage !== member) {
      if (this.onStage) this.onStage.body.visible = false;
      member.body.visible = true;
      this.onStage = member;
      scene.environmentIntensity = member.actor.soft ? 1.05 : 0.55;
      lamp.intensity = member.actor.soft ? 2.1 : 3.3;
    }
    member.pose(figure, effort);

    const { items } = shot.gear;
    while (things.length < items.length) {
      const thing = new Thing(this.props);
      things.push(thing);
      scene.add(thing.mesh);
    }
    things.forEach((thing, i) => {
      thing.mesh.visible = i < items.length;
      if (i < items.length) thing.show(items[i], lens.opacity(items[i], shot.pose));
    });

    const { centre: c, reach } = lens.camera, radius = max(1, reach * 1.25);
    floor.scale.set(radius, 1, radius);
    floor.position.set(c.x, 0, c.z);
    // The platform turns, the lamp stays with the viewer: up, to the left and in front, so that muscles read from every side.
    const flat = new V3(lens.f.x, 0, lens.f.z).unit, from = lens.r.mul(-0.52).add(flat.mul(0.5)).add(V3.up.mul(0.95)).unit, wide = reach * 1.5 + 0.4;
    lamp.target.position.set(c.x, c.y, c.z);
    lamp.position.set(c.x + from.x * wide * 2, c.y + from.y * wide * 2, c.z + from.z * wide * 2);
    const eye = lamp.shadow.camera;
    eye.left = eye.bottom = -wide;
    eye.right = eye.top = wide;
    eye.near = 0.1;
    eye.far = wide * 4;
    eye.updateProjectionMatrix();

    const at = c.add(lens.f.mul(lens.far));
    camera.fov = (2 * atan2(lens.height / 2 / lens.scale, lens.far) * 180) / pi;
    camera.aspect = lens.width / lens.height;
    camera.near = lens.far * 0.45;
    camera.far = lens.far * 3;
    camera.updateProjectionMatrix();
    camera.position.set(at.x, at.y, at.z);
    camera.up.set(lens.u.x, lens.u.y, lens.u.z);
    camera.lookAt(c.x, c.y, c.z);
  }

  /** A new guide opens: what slowed the one before down is over. */
  fresh() {
    this.quality = 1;
    this.pace = 0.016;
    this.drawn = 0;
  }

  draw(host: HTMLElement, lens: Lens, ratio: number) {
    const now = performance.now(), dt = (now - this.last) / 1000;
    this.last = now;
    if (dt < 0.25) {
      this.pace += (dt - this.pace) * 0.06;
      if (++this.drawn > 60 && this.pace > 1 / 50 + 0.001 && this.quality > 0.55) {
        this.quality = max(0.55, this.quality * 0.85);
        this.drawn = 0;
      }
    }
    if (this.canvas.parentElement !== host) host.prepend(this.canvas);
    const { renderer } = this, pixels = ratio * this.quality;
    if (renderer.getPixelRatio() !== pixels) renderer.setPixelRatio(pixels);
    if (this.canvas.width !== Math.floor(lens.width * pixels) || this.canvas.height !== Math.floor(lens.height * pixels)) renderer.setSize(lens.width, lens.height, false);
    renderer.render(this.scene, this.camera);
  }
}

/** One piece of equipment on stage. The same pieces come back from picture to picture; only their place changes. */
class Thing {
  readonly mesh = new Mesh<BufferGeometry, MeshStandardMaterial>();
  private solid: Solid | null = null;
  private colour = -1;
  private kg = -1;
  private faded: MeshStandardMaterial | null = null;

  constructor(private readonly maker: PropMaker) {
    this.mesh.matrixAutoUpdate = false;
    this.mesh.castShadow = this.mesh.receiveShadow = true;
  }

  show(p: Prop, opacity: number) {
    const clear = opacity < 0.995, { mesh } = this;
    if (p.solid !== this.solid || p.colour !== this.colour || p.kg !== this.kg || clear !== (this.faded !== null)) {
      this.solid = p.solid;
      this.colour = p.colour;
      this.kg = p.kg;
      const look = this.maker.look(p);
      this.faded?.dispose();
      this.faded = clear ? look.clone() : null;
      if (this.faded) this.faded.transparent = true;
      mesh.geometry = this.maker.geometry(p);
      mesh.material = this.faded ?? look;
      mesh.castShadow = !clear;
    }
    if (this.faded) this.faded.opacity = opacity;
    matrix(mesh.matrix, p.at, p.scale);
  }
}

function matrix(m: Matrix4, { r: { x, y, z }, o }: Frame, s = V3.one) {
  return m.set(x.x * s.x, y.x * s.y, z.x * s.z, o.x, x.y * s.x, y.y * s.y, z.y * s.z, o.y, x.z * s.x, y.z * s.y, z.z * s.z, o.z, 0, 0, 0, 1);
}

type Look = [colours: Texture, light: Texture];

/** Somebody ready to go on stage: loaded once, kept for the life of the app. */
class Member {
  readonly body: SkinnedMesh<BufferGeometry, MeshStandardMaterial>;

  /** How much room each movement takes, once it was looked up. */
  readonly rooms = new Map<string, number>();

  /** The last movements seen: colours on the skin, and light of the muscles. */
  private readonly looks = new Map<string, Look>();
  private readonly bones: Bone[];

  private constructor(readonly actor: Actor, readonly mesh: FigureMesh, private readonly paint: SkinPaint) {
    const shape = new BufferGeometry(), all = new InterleavedBuffer(mesh.vertices, FigureMesh.stride);
    for (const [name, size, from] of [['position', 3, 0], ['normal', 3, 3], ['uv', 2, 6], ['tangent', 4, 14], ['skinIndex', 4, 18], ['skinWeight', 4, 22]] as const) shape.setAttribute(name, new InterleavedBufferAttribute(all, size, from));
    shape.setIndex(new BufferAttribute(mesh.triangles, 1));

    const finish = texture(paint.finish, paint.size, paint.size, false);
    const skin = new MeshStandardMaterial({ normalMap: texture(paint.relief, paint.size, paint.size, false), roughnessMap: finish, metalness: 0, roughness: 1, emissive: 0xffffff });
    skin.normalScale.set(0.9, 0.9);
    this.body = new SkinnedMesh(shape, skin);
    this.body.castShadow = this.body.receiveShadow = true;
    this.body.frustumCulled = false; // the skin moves with the joints: wherever they go in the gym, it is there
    // The joints stay out of the scene: their places are already those of the gym.
    this.bones = mesh.back.map(() => new Bone());
    this.body.bind(new Skeleton(this.bones, mesh.back.map((at) => matrix(new Matrix4(), at))), new Matrix4());
  }

  static async load(actor: Actor) {
    const [data, paint] = await Promise.all([actor.file('figure.bin'), SkinPaint.load(actor)]);
    if (actor instanceof OwnFigure) actor.close();
    return new Member(actor, FigureMesh.parse(data, actor.build), paint);
  }

  /** The colours for one movement, to `wear`. */
  async look(glow: Glow): Promise<Look> {
    const key = [...glow].join(' '), { size } = this.paint;
    let look = this.looks.get(key);
    if (!look) {
      await breathe();
      const colours = texture(this.paint.colours(glow), size, size, true);
      await breathe();
      look = [colours, texture(this.paint.light(glow), size >> 1, size >> 1, true)];
      if (this.looks.size > 5) {
        const [oldest, pair] = this.looks.entries().next().value!;
        this.looks.delete(oldest);
        for (const t of pair) t.dispose(); // a guide still open sends them to the graphics chip again
      }
      this.looks.set(key, look);
    }
    return look;
  }

  wear([colours, light]: Look) {
    const { material } = this.body;
    if (material.map === colours) return;
    if (!material.map) material.needsUpdate = true;
    material.map = colours;
    material.emissiveMap = light;
  }

  pose(figure: Figure, effort: number) {
    this.mesh.place(figure, (i, at, scale) => matrix(this.bones[i].matrixWorld, at, scale));
    this.body.material.emissiveIntensity = 0.1 + 0.42 * effort;
  }

  /** Off for good. */
  leave() {
    const { body } = this, { material } = body;
    body.removeFromParent();
    body.geometry.dispose();
    body.skeleton.dispose();
    for (const t of [material.normalMap, material.roughnessMap, ...[...this.looks.values()].flat()]) t?.dispose();
    material.dispose();
  }
}

/** The light of a photo studio from all around, the one Flutter's engine starts with. */
function surroundings() {
  const width = 256, height = 128, out = new Uint8Array(width * height * 4);
  const ease = (x: number) => x * x * (3 - 2 * x), key = new V3(0.45, 0.55, 0.7).unit, fill = new V3(-0.7, 0.22, -0.35).unit;
  const byte = (x: number) => {
    const c = Math.min(1, max(0, x));
    return Math.round(255 * (c <= 0.0031308 ? c * 12.92 : 1.055 * c ** (1 / 2.4) - 0.055));
  };
  for (let row = 0, o = 0; row < height; row++) {
    // Rows run upwards here.
    const latitude = ((row + 0.5) / height - 0.5) * pi;
    for (let column = 0; column < width; column++, o += 4) {
      const longitude = ((column + 0.5) / width - 0.5) * 2 * pi;
      const d = new V3(Math.cos(latitude) * Math.cos(longitude), Math.sin(latitude), Math.cos(latitude) * Math.sin(longitude));
      const t = ease(Math.abs(d.y)), end = d.y >= 0 ? [0.76, 0.78, 0.82] : [0.2, 0.19, 0.17];
      const top = max(d.y, 0) ** 2, shine = max(d.dot(key), 0) ** 26, glow = max(d.dot(fill), 0) ** 16;
      [0.5, 0.51, 0.52].forEach((base, i) => (out[o + i] = byte(base + (end[i] - base) * t + [0.85, 0.86, 0.88][i] * top + [1.1, 1.06, 1][i] * shine + [0.46, 0.5, 0.56][i] * glow)));
      out[o + 3] = 255;
    }
  }
  const t = texture(out, width, height, true);
  t.mapping = EquirectangularReflectionMapping;
  t.generateMipmaps = false;
  t.minFilter = LinearFilter;
  return t;
}

let gym: Promise<Gym> | null = null;
const cast = new Map<Actor, Promise<Member>>();

/** Fails where the graphics chip cannot be used; the guide then keeps its small picture. */
export async function openStudio(actor: Actor): Promise<Studio> {
  for (const [other, member] of cast) {
    if (!(other instanceof OwnFigure) || other === actor) continue;
    cast.delete(other);
    member.then((m) => m.leave(), () => {});
  }
  gym ??= PropMaker.make().then((props) => new Gym(props));
  let member = cast.get(actor);
  if (!member) cast.set(actor, (member = Member.load(actor)));
  try {
    const [place, somebody] = await Promise.all([gym, member]);
    if (!somebody.body.parent) place.add(somebody);
    place.fresh();
    return new Studio(place, somebody);
  } catch (e) {
    if (actor !== anatomy) cast.delete(actor); // perhaps the connection failed: the next time it may work
    else {
      gym = null;
      cast.clear();
    }
    throw e;
  }
}

/** Draws the mannequin and its equipment for one guide. */
export class Studio {
  private look: Look | null = null;

  constructor(private readonly gym: Gym, private readonly member: Member) {}

  get canvas() {
    return this.gym.canvas;
  }

  /** That of whoever stands on it: figures for `paint` must be made for it, see `Figure`. */
  get build() {
    return this.member.actor.build;
  }

  /** How much more room than the usual figure this one needs to stay in the picture of a movement. */
  room(move: Move) {
    const { actor, rooms, mesh } = this.member;
    if (actor.room !== null) return actor.room;
    let room = rooms.get(move.slug);
    if (room === undefined) rooms.set(move.slug, (room = mesh.room(move)));
    return room;
  }

  /** Gets a movement ready: its colours on the skin, and everything compiled, so that the first picture is not late. */
  async prepare(shot: Shot, figure: Figure, lens: Lens, glow: Glow) {
    this.look = await this.member.look(glow);
    this.member.wear(this.look);
    const { gym } = this, before = gym.onStage;
    gym.arrange(this.member, lens, shot, figure, 1);
    await gym.renderer.compileAsync(gym.scene, gym.camera);
    // Somebody may still be performing until this one takes over; painting puts the right one back.
    if (before && before !== this.member) await breathe();
  }

  /** `effort` from 0 to 1 is how brightly the muscles at work shine. */
  paint(host: HTMLElement, lens: Lens, ratio: number, shot: Shot, figure: Figure, effort = 1) {
    if (lens.width < 1 || lens.height < 1) return;
    if (this.look) this.member.wear(this.look);
    this.gym.arrange(this.member, lens, shot, figure, effort);
    this.gym.draw(host, lens, ratio);
  }
}
