"""The man and the woman, step 1. Runs inside Blender: takes the two realistic bodies of Blender Studio's Human Base Meshes (CC0), which
share their points, out of the bundle, with their eyes, cut once and twice more.

blender -b human_base_meshes_bundle.blend --factory-startup --disable-autoexec -P people_model.py -- work"""
import sys

import bpy
import numpy as np

out = sys.argv[sys.argv.index("--") + 1]


def arrays(mesh):
    co, uv = np.empty(len(mesh.vertices) * 3, "f4"), np.empty(len(mesh.loops) * 2, "f4")
    corner, total = np.empty(len(mesh.loops), "i4"), np.empty(len(mesh.polygons), "i4")
    mesh.vertices.foreach_get("co", co), mesh.uv_layers[0].data.foreach_get("uv", uv)
    mesh.loops.foreach_get("vertex_index", corner), mesh.polygons.foreach_get("loop_total", total)
    return co.reshape(-1, 3), uv.reshape(-1, 2), corner, total


for who in ("male", "female"):
    body = bpy.data.objects[f"GEO-body_{who}_realistic"]
    at, found = np.array(body.location), {}
    found["corner0"], found["total0"] = arrays(body.data)[2:]
    for level in (1, 2):
        for m in body.modifiers:
            m.levels = m.render_levels = level
        bpy.context.view_layer.update()
        co, uv, corner, total = arrays(body.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh())
        found |= {f"co{level}": co, f"uv{level}": uv, f"corner{level}": corner, f"total{level}": total}
    for side in "LR":
        eye = bpy.data.objects[f"GEO-body_{who}_realistic.eye.{side}"]
        co, uv, corner, total = arrays(eye.data)
        m = np.array(body.matrix_world.inverted() @ eye.matrix_world)
        found |= {f"eye{side}": co @ m[:3, :3].T + m[:3, 3], f"eye_corner{side}": corner, f"eye_total{side}": total}
    np.savez(f"{out}/{who}.npz", **found)
    print(who, {k: v.shape for k, v in found.items()})
