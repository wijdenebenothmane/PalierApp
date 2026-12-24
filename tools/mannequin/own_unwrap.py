"""Runs inside Blender, for own_figure.py: lays the surface of a model out flat on one square. blender ... -P own_unwrap.py -- mesh.npz out.npy"""
import math
import sys

import bpy
import numpy as np

source, out = sys.argv[sys.argv.index("--") + 1:]
d = np.load(source)
m = bpy.data.meshes.new("model")
m.from_pydata(d["p"].tolist(), [], d["tri"].tolist())
o = bpy.data.objects.new("model", m)
bpy.context.scene.collection.objects.link(o)
bpy.context.view_layer.objects.active = o
o.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.004, area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=0.0025)
bpy.ops.object.mode_set(mode="OBJECT")
uv = np.empty(len(m.loops) * 2)
m.uv_layers.active.data.foreach_get("uv", uv)
assert len(m.loops) == len(d["tri"]) * 3
np.save(out, uv.reshape(-1, 3, 2))
