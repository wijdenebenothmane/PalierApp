"""Lets the cloth of a garment fall over the body, so that its folds are real ones. Runs inside Blender, called by garment() in people_body.py:
blender -b --factory-startup -P people_cloth.py -- cloth.npz fallen.npy

[p]: where the cloth starts, [rest]: its pattern, which may be longer or wider: what is too much falls into folds; [pin]: how firmly each point
stays (1: sewn on); [body], [body_quads]: what it falls on."""
import sys

import bpy
import numpy as np

source, out = sys.argv[sys.argv.index("--") + 1:]
d = np.load(source)
scene = bpy.context.scene
for o in list(scene.objects):
    bpy.data.objects.remove(o)
to_blender = lambda p: np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1)


def made(name, p, quads):
    m = bpy.data.meshes.new(name)
    m.from_pydata(to_blender(p).tolist(), [], quads.tolist())
    o = bpy.data.objects.new(name, m)
    scene.collection.objects.link(o)
    return o


body = made("body", d["body"], d["body_quads"])
body.modifiers.new("c", "COLLISION")
body.collision.thickness_outer, body.collision.thickness_inner, body.collision.cloth_friction = 0.003, 0.02, 12
cloth = made("cloth", d["p"], d["quads"])
cloth.shape_key_add(name="start")
key = cloth.shape_key_add(name="pattern")
key.data.foreach_set("co", to_blender(d["rest"]).astype("f4").ravel())
key.value = 0
group = cloth.vertex_groups.new(name="pin")
for i, w in enumerate(d["pin"].tolist()):
    group.add([i], w, "REPLACE")
c = cloth.modifiers.new("cloth", "CLOTH")
s = c.settings
s.quality, s.mass, s.air_damping = 7, 0.25, 2
s.tension_stiffness = s.compression_stiffness = float(d["stiff"])
s.shear_stiffness, s.bending_stiffness = float(d["stiff"]) * 0.4, float(d["bend"])
s.tension_damping = s.compression_damping = 12
s.shear_damping, s.bending_damping = 8, 2
s.vertex_group_mass, s.pin_stiffness = "pin", float(d["hold"])
s.rest_shape_key = key
hit = c.collision_settings
hit.collision_quality, hit.distance_min, hit.use_self_collision, hit.self_distance_min = 3, 0.003, True, 0.003
frames = int(d["frames"])
c.point_cache.frame_start, c.point_cache.frame_end, scene.frame_end = 1, frames, frames
for f in range(1, frames + 1):
    scene.frame_set(f)
fallen = cloth.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
p = np.empty(len(fallen.vertices) * 3, "f4")
fallen.vertices.foreach_get("co", p)
p = p.reshape(-1, 3)
np.save(out, np.stack([p[:, 0], p[:, 2], -p[:, 1]], 1))
