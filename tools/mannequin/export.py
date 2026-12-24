"""Step 5. Writes what the app loads: app/assets/figure/figure.bin (the mesh), skin.webp (relief and shading) and muscles.webp (who is where).
With "anime" behind it, the same for the anime mode, in app/assets/figure/anime, and colour.webp: its own colours."""
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from skin import FINGERS, HERE, WORK, Poses, Skin, four, read_joint

ANIME = "anime" in sys.argv[1:]
BEFORE = "anime_" if ANIME else ""
OUT = HERE.parent.parent / "app" / "assets" / "figure" / ("anime" if ANIME else "")
OUT.mkdir(parents=True, exist_ok=True)
poses = Poses()
d, m = np.load(WORK / f"{BEFORE}figure.npz"), np.load(WORK / f"{BEFORE}maps.npz")

middle = [n for n in poses.names if n[-2:] not in (".L", ".R")]
side = [n[:-2] for n in poses.names if n.endswith(".L")] + FINGERS
assert list(d["columns"]) == middle + [f"{n}.{s}" for s in "LR" for n in side], "the app would mix the joints up"

body = Skin(poses)
frames = [f for m_ in poses.moves.values() for f in m_["frames"]]
moves = np.stack([body.matrices(np.stack([read_joint(r) for r in f["joints"]]), [not o for o in f["open"]]) for f in frames]) @ np.linalg.inv(body.rest)
same, first_of, back = np.unique(np.concatenate([d["co"], d["weights"]], 1), axis=0, return_index=True, return_inverse=True)
joint, weights = (v[back.ravel()] for v in four(d["co"][first_of], d["weights"][first_of], d["middle"][first_of], d["columns"], moves))

np.savez(WORK / f"{BEFORE}four.npz", joint=joint, weight=weights)  # for look.sh

# Points nearest to each other in the list draw faster: number them as the triangles meet them.
tri = d["tri"]
first = np.full(len(d["co"]), len(tri) * 3)
np.minimum.at(first, tri.ravel(), np.arange(tri.size))
order = np.argsort(first, kind="stable")
where = np.empty_like(order)
where[order] = np.arange(len(order))
tri = where[tri]


def octa(v):
    v = v / np.abs(v).sum(1, keepdims=True)
    lower = v[:, 2] < 0
    xy = v[:, :2].copy()
    xy[lower] = (1 - np.abs(v[lower][:, [1, 0]])) * np.where(v[lower][:, :2] >= 0, 1, -1)
    return np.round(xy * 32767).astype("<i2")


weight = np.floor(weights[order] * 255).astype(int)
weight[:, 0] += 255 - weight.sum(1)
out = bytearray(b"PLF1" + struct.pack("<HHBB", len(order), len(tri), len(middle), len(side)))
out += np.round(d["co"][order] * 16000).astype("<i2").tobytes()
out += octa(d["normal"][order]).tobytes()
out += octa(d["tangent"][order]).tobytes()
out += np.round(d["uv"][order] * 65535).astype("<u2").tobytes()
out += joint[order].astype("u1").tobytes() + weight.astype("u1").tobytes() + (d["handed"][order] > 0).astype("u1").tobytes()
while len(out) % 2:
    out += b"\0"
out += tri.astype("<u2").tobytes()
while len(out) % 4:
    out += b"\0"
for shape in (d["fingers"], d["closed"], d["opened"]):  # as sculpted, closed around a bar, open: x, y, z and place
    out += np.concatenate([np.concatenate([f[:3, 0], f[:3, 1], f[:3, 2], f[:3, 3]]) for f in shape]).astype("<f4").tobytes()
(OUT / "figure.bin").write_bytes(out)

# Between the pieces of the picture, repeat the nearest one: seen from afar, neighbours mix, and the shorts would get a light seam.
N = m["kind"].shape[0]
used = Image.new("1", (N, N))
draw = ImageDraw.Draw(used)
for corners in d["uv"][d["tri"]] * N:
    draw.polygon([tuple(c) for c in corners - 0.5], fill=1, outline=1)
used = np.asarray(used)
near = np.where(used.ravel(), np.arange(N * N), -1).reshape(N, N)
for step in [1] * 6 + [2, 4, 8, 16, 32, 64, 128]:
    for axis, way in ((0, 1), (0, -1), (1, 1), (1, -1)):
        near = np.where(near < 0, np.roll(near, step * way, axis), near)
colour = m["colour"].reshape(-1, 3)[np.maximum(near, 0)] if ANIME else None
m = {k: m[k].ravel()[np.maximum(near, 0)] for k in ("nx", "ny", "shade", "glow", "region", "kind", "accent")}

byte = lambda v: np.clip(np.round(v), 0, 255).astype("u1")
planes = np.concatenate([byte(m["nx"] * 127 + 128), byte(m["ny"] * 127 + 128), byte(m["shade"] * 150)])
Image.fromarray(planes, "L").convert("RGB").save(OUT / "skin.webp", quality=82, method=6)
paint = np.where(m["accent"] == 1, 5, np.where(m["accent"] == 2, 6, m["kind"]))
if ANIME:  # its colours are in a picture of their own; here only how rough each place is: a face like skin, hair like the trim of the shoes
    paint = np.array([0, 1, 2, 3, 4, 0, 5])[m["kind"].astype(int)]
    Image.fromarray(byte(colour * 255)).save(OUT / "colour.webp", quality=88, method=6)
soft = np.round(m["glow"] * 31) * 255 / 31  # 32 steps are enough, and pack four times better
Image.fromarray(np.stack([byte(m["region"] * 12), byte(soft), byte(paint * 30)], -1)).save(OUT / "muscles.webp", lossless=True, quality=100, method=6)
(OUT / "muscles.png").unlink(missing_ok=True)
for f in sorted(f for f in OUT.iterdir() if f.is_file()):
    print(f.name, f.stat().st_size // 1024, "KB")
