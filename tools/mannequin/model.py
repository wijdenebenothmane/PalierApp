"""Step 1. Takes the realistic male out of Blender Studio's Human Base Meshes (CC0), puts a skeleton in it and
lets Blender work out how the skin follows the bones.

blender -b human_base_meshes_bundle.blend --factory-startup --disable-autoexec -P tools/mannequin/model.py -- <work folder>

Get the bundle from https://download.blender.org/demo/asset-bundles/human-base-meshes/ (version 1.4.1).
"""
import sys

import bpy
import numpy as np
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1]
body = bpy.data.objects["GEO-body_male_realistic"]
body.location = (0, 0, 0)

# Joints of the model, left side, in its own metres: x to its left, y to its back, z up.
WRIST = (0.372, -0.062, 0.872)
BONES = {
    "pelvis": ((0, 0.010, 0.860), (0, 0.010, 0.972), None),
    "abdomen": ((0, 0.010, 0.972), (0, 0.010, 1.122), "pelvis"),
    "chest": ((0, 0.010, 1.122), (0, 0.010, 1.385), "abdomen"),
    "neck": ((0, 0.010, 1.385), (0, -0.015, 1.490), "chest"),
    "head": ((0, -0.015, 1.490), (0, -0.030, 1.670), "neck"),
    "clavicle.L": ((0.022, -0.030, 1.372), (0.178, 0.005, 1.327), "chest"),
    "upper.L": ((0.178, 0.005, 1.327), (0.285, 0.010, 1.088), "clavicle.L"),
    "fore.L": ((0.285, 0.010, 1.088), WRIST, "upper.L"),
    "hand.L": (WRIST, (0.416, -0.100, 0.808), "fore.L"),
    "thigh.L": ((0.087, 0.000, 0.872), (0.130, 0.012, 0.468), "pelvis"),
    "shin.L": ((0.130, 0.012, 0.468), (0.174, 0.040, 0.075), "thigh.L"),
    "foot.L": ((0.174, 0.040, 0.075), (0.196, -0.100, 0.020), "shin.L"),
}
# Knuckle, two joints, tip.
FINGERS = {
    "thumb": ((0.374, -0.098, 0.860), (0.370, -0.1357, 0.838), (0.3687, -0.162, 0.819), (0.3701, -0.1735, 0.8035)),
    "index": ((0.411, -0.125, 0.812), (0.4183, -0.151, 0.779), (0.4192, -0.162, 0.758), (0.4155, -0.1665, 0.741)),
    "middle": ((0.420, -0.109, 0.8005), (0.431, -0.1275, 0.760), (0.431, -0.138, 0.735), (0.4287, -0.1435, 0.7178)),
    "ring": ((0.4225, -0.0875, 0.794), (0.4296, -0.101, 0.754), (0.4275, -0.107, 0.729), (0.4225, -0.1135, 0.7137)),
    "little": ((0.4085, -0.069, 0.796), (0.4195, -0.0634, 0.758), (0.4238, -0.0625, 0.736), (0.422, -0.063, 0.7217)),
}
for name, points in FINGERS.items():
    for i in range(3):
        BONES[f"{name}{i}.L"] = (points[i], points[i + 1], "hand.L" if i == 0 else f"{name}{i - 1}.L")
for name in [n for n in BONES if n.endswith(".L")]:
    a, b, parent = BONES[name]
    flip = lambda p: (-p[0], p[1], p[2])
    BONES[name[:-1] + "R"] = (flip(a), flip(b), parent[:-1] + "R" if parent.endswith(".L") else parent)

scene = bpy.context.scene
view = bpy.context.view_layer


def arrays(mesh):
    co = np.empty(len(mesh.vertices) * 3, "f4")
    mesh.vertices.foreach_get("co", co)
    uv = np.empty(len(mesh.loops) * 2, "f4")
    mesh.uv_layers[0].data.foreach_get("uv", uv)
    corner = np.empty(len(mesh.loops), "i4")
    mesh.loops.foreach_get("vertex_index", corner)
    start = np.empty(len(mesh.polygons), "i4")
    mesh.polygons.foreach_get("loop_start", start)
    total = np.empty(len(mesh.polygons), "i4")
    mesh.polygons.foreach_get("loop_total", total)
    return dict(co=co.reshape(-1, 3), uv=uv.reshape(-1, 2), corner=corner, start=start, total=total)


# The sculpt cut once more, then with all its detail.
for m in body.modifiers:
    m.levels = m.render_levels = 1
once = body.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
points = np.empty(len(once.vertices) * 3, "f4")
once.vertices.foreach_get("co", points)
np.save(out + "/once.npy", points.reshape(-1, 3))
for m in body.modifiers:
    m.levels = m.render_levels = 3
fine = body.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
np.savez(out + "/fine.npz", **arrays(fine))
print("fine", len(fine.vertices))
count = len(body.data.vertices)
settled = np.empty(len(fine.vertices) * 3, "f4")
fine.vertices.foreach_get("co", settled)
settled = settled.reshape(-1, 3)[:count]

# A plain copy without its sculpt modifier, settled on the sculpted surface.
mesh = bpy.data.meshes.new("skin")
mesh.from_pydata([tuple(map(float, p)) for p in settled], [], [tuple(p.vertices) for p in body.data.polygons])
skin = bpy.data.objects.new("skin", mesh)
scene.collection.objects.link(skin)

rig = bpy.data.objects.new("rig", bpy.data.armatures.new("rig"))
scene.collection.objects.link(rig)
view.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for name, (a, b, parent) in BONES.items():
    bone = rig.data.edit_bones.new(name)
    bone.head, bone.tail = Vector(a), Vector(b)
    if parent:
        bone.parent = rig.data.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")

bpy.ops.object.select_all(action="DESELECT")
skin.select_set(True)
rig.select_set(True)
view.objects.active = rig
bpy.ops.object.parent_set(type="ARMATURE_AUTO")

names = [g.name for g in skin.vertex_groups]
weights = np.zeros((count, len(names)), "f4")
for v in mesh.vertices:
    for g in v.groups:
        weights[v.index, g.group] = g.weight
print("points without a bone", int((weights.sum(1) < 0.5).sum()))
coarse = arrays(body.data)
coarse["co"] = settled
np.savez(out + "/model.npz", weights=weights, names=np.array(names),
         heads=np.array([BONES[n][0] for n in names]), tails=np.array([BONES[n][1] for n in names]), **coarse)
