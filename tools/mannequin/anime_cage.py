"""Runs inside Blender: takes the simple head out of the bundle, for anime_head.py."""
import bpy, sys, numpy as np
o = bpy.data.objects["Head - Generic Topology"]; m = o.data
np.savez(sys.argv[sys.argv.index("--") + 1] + "/head_cage.npz", co=np.array([v.co for v in m.vertices]), corner=np.concatenate([np.array(p.vertices) for p in m.polygons]), total=np.array([len(p.vertices) for p in m.polygons]),
         uv=np.array([l.uv for l in m.uv_layers[0].data]))
print("CAGE", [ (x.type, x.levels) for x in o.modifiers], o.scale[:])
