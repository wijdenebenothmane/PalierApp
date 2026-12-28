"""blender -b --factory-startup -P render.py -- scene.npz <out prefix> [size] [samples]"""
import math
import sys

import bpy
import numpy as np
from mathutils import Euler, Vector

args = sys.argv[sys.argv.index("--") + 1:]
d = np.load(args[0])
size, samples = int(args[2]) if len(args) > 2 else 480, int(args[3]) if len(args) > 3 else 32
scene = bpy.context.scene
for o in list(scene.objects):
    bpy.data.objects.remove(o)
scene.render.engine = "BLENDER_EEVEE"
scene.eevee.taa_render_samples = samples
scene.eevee.use_shadows = True
scene.eevee.use_raytracing = True
scene.render.resolution_x = scene.render.resolution_y = size
scene.view_settings.view_transform = "Standard"
scene.world = bpy.data.worlds.new("w")
scene.world.use_nodes = True
sky = scene.world.node_tree.nodes["Background"]
sky.inputs[0].default_value, sky.inputs[1].default_value = (0.010, 0.013, 0.016, 1), 1.0
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
cam.data.type = "ORTHO"
scene.camera = cam


def app(p):
    p = np.asarray(p)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], -1)


def light(name, energy, size_, colour, place):
    o = bpy.data.objects.new(name, bpy.data.lights.new(name, "AREA"))
    o.data.energy, o.data.size, o.data.color = energy, size_, colour
    scene.collection.objects.link(o)
    o["place"] = place
    return o


lights = [light("key", 74, 1.6, (1, 0.97, 0.93), (-1.6, -2.4, 2.6)), light("fill", 20, 3.0, (0.80, 0.90, 1), (2.6, -2.0, 0.6)),
          light("rim", 120, 1.2, (0.72, 0.84, 1), (1.7, 2.3, 2.0)), light("rim2", 60, 1.2, (0.9, 0.95, 1), (-2.2, 1.9, 1.2)), light("top", 22, 2.0, (1, 1, 1), (0, 0, 3.4))]


# "soft" as the last word: the even light of the drawings of the man and the woman.
if args[-1] == "soft":
    for o in lights:
        bpy.data.objects.remove(o)
    sky.inputs[0].default_value, sky.inputs[1].default_value = (0.95, 0.97, 1.0, 1), 0.62
    lights = [light("key", 62, 3.0, (1, 0.98, 0.95), (-0.7, -3.0, 2.4)), light("fill", 16, 3.0, (0.95, 0.97, 1), (2.6, -2.0, 0.8)), light("rim", 26, 1.6, (0.9, 0.95, 1), (1.7, 2.3, 2.2)), light("rim2", 20, 1.6, (0.9, 0.95, 1), (-2.2, 1.9, 1.6))]
    scene.render.film_transparent = True


def picture(name, rgb, data):
    s = rgb.shape[0]
    im = bpy.data.images.new(name, s, s, float_buffer=True, is_data=True)
    px = np.ones((s, s, 4), "f4")
    px[..., :3] = rgb
    im.pixels.foreach_set(px[::-1].ravel())
    im.update()
    return im


def material(colour, relief, rough):
    m = bpy.data.materials.new("figure")
    m.use_nodes = True
    t, b = m.node_tree, m.node_tree.nodes["Principled BSDF"]
    for im, target in ((colour, "Base Color"), (rough, "Roughness")):
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = im
        t.links.new(n.outputs[0], b.inputs[target])
    n, nm = t.nodes.new("ShaderNodeTexImage"), t.nodes.new("ShaderNodeNormalMap")
    n.image = relief
    nm.uv_map = "uv"
    t.links.new(n.outputs[0], nm.inputs["Color"]), t.links.new(nm.outputs[0], b.inputs["Normal"])
    b.inputs["Specular IOR Level"].default_value = 0.45
    return m


nx, ny = d["nx"], d["ny"]
relief = picture("relief", np.stack([nx, ny, np.sqrt(np.maximum(0, 1 - nx ** 2 - ny ** 2))], -1) * 0.5 + 0.5, True)
rough = picture("rough", np.repeat(np.array([0.52, 0.82, 0.70, 0.60, 0.9, 1.0, 0.3])[d["kind"].astype(int)][..., None], 3, -1), True)
steel = {}


def metal(c):
    if c not in steel:
        m = bpy.data.materials.new(f"gear{c}")
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        rgb = [((c >> s & 255) / 255) for s in (16, 8, 0)]
        b.inputs["Base Color"].default_value = (*[v / 12.92 if v < 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in rgb], 1)
        shiny = c in (0xB9C4CB, 0x9AA6AE)
        b.inputs["Metallic"].default_value = 1.0 if shiny else 0.0
        b.inputs["Roughness"].default_value = 0.28 if shiny else 0.5
        steel[c] = m
    return steel[c]


floor = bpy.data.meshes.new("floor")
floor.from_pydata([(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [], [(0, 1, 2, 3)])
floor = bpy.data.objects.new("floor", floor)
fm = bpy.data.materials.new("floor")
fm.use_nodes = True
fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.011, 0.0145, 0.0185, 1)
fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6
floor.data.materials.append(fm)
scene.collection.objects.link(floor)

for i in range(int(d["n"])):
    made = []
    me = bpy.data.meshes.new("figure")
    me.from_pydata(app(d[f"{i}_p"]).tolist(), [], d["tri"].tolist())
    uv = me.uv_layers.new(name="uv")
    q = d["uv"][d["tri"].ravel()] * [1, -1] + [0, 1]
    uv.data.foreach_set("uv", q.astype("f4").ravel())
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.normals_split_custom_set_from_vertices(app(d[f"{i}_n"]).tolist())
    me.materials.append(material(picture("colour", d[f"{i}_colour"], False), relief, rough))
    o = bpy.data.objects.new("figure", me)
    scene.collection.objects.link(o)
    made.append(o)
    gc, gt, gp = d[f"{i}_gc"], d[f"{i}_gt"], d[f"{i}_gp"]
    for c in np.unique(gc):
        t = gt[gc == c]
        g = bpy.data.meshes.new("gear")
        g.from_pydata(app(gp).tolist(), [], t.tolist())
        g.polygons.foreach_set("use_smooth", [True] * len(t))
        g.materials.append(metal(int(c)))
        go = bpy.data.objects.new("gear", g)
        scene.collection.objects.link(go)
        go.modifiers.new("e", "EDGE_SPLIT").split_angle = math.radians(40)
        made.append(go)
    yaw, pitch, cx, cy, cz, reach = d[f"{i}_cam"]
    e = Euler((math.radians(90 - pitch), 0, math.radians(yaw)))
    centre = Vector((cx, -cz, cy))
    cam.rotation_euler, cam.location, cam.data.ortho_scale = e, centre + e.to_matrix() @ Vector((0, 0, 6)), reach * 2
    turn = Euler((0, 0, math.radians(yaw)))
    for l in lights:
        k = max(0.8, float(d[f"{i}_cam"][5]) if len(args) < 5 or args[4] == "soft" else 1.0)
        l.location = centre + turn.to_matrix() @ (Vector(l["place"]) * k)
        l.rotation_euler = (centre - l.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = f"{args[1]}.{i}.png"
    bpy.ops.render.render(write_still=True)
    for o in made:
        bpy.data.objects.remove(o)
