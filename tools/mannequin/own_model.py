"""Reads a model somebody brings, for own_figure.py: a .glb of a figure that stands upright with its arms spread. Nothing in it is run, only read."""
import io
import json
import struct

import numpy as np
from PIL import Image

KINDS = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def turned(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def read(path):
    """The credits, and the whole model as triangles: points, places on its pictures, which part each triangle belongs to, and a picture per part."""
    b = path.read_bytes()
    magic, version, _ = struct.unpack_from("<4sII", b)
    assert magic == b"glTF" and version == 2, "This is not a .glb file"
    at, chunks = 12, {}
    while at + 8 <= len(b):
        size, kind = struct.unpack_from("<I4s", b, at)
        chunks[kind], at = b[at + 8:at + 8 + size], at + 8 + size
    d, data = json.loads(chunks[b"JSON"]), chunks[b"BIN\0"]
    assert not d.get("extensionsRequired"), f"The file needs {d.get('extensionsRequired')}: export it without compression"

    def numbers(i):
        a = d["accessors"][i]
        v, kind, n = d["bufferViews"][a["bufferView"]], np.dtype(KINDS[a["componentType"]]), WIDTH[a["type"]]
        start, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride") or kind.itemsize * n
        rows = np.lib.stride_tricks.as_strided(np.frombuffer(data, "u1", step * (a["count"] - 1) + kind.itemsize * n, start), (a["count"], kind.itemsize * n), (step, 1))
        out = np.ascontiguousarray(rows).view(kind).reshape(a["count"], n)
        return out if kind.kind == "f" or not a.get("normalized") else out / np.iinfo(kind).max

    def picture(material):
        m = d["materials"][material].get("pbrMetallicRoughness", {}) if material is not None else {}
        tint = np.array(m.get("baseColorFactor", [1, 1, 1, 1])[:3])
        if "baseColorTexture" not in m:
            return np.tile(tint, (1, 1, 1))
        v = d["bufferViews"][d["images"][d["textures"][m["baseColorTexture"]["index"]]["source"]]["bufferView"]]
        raw = data[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        return np.asarray(Image.open(io.BytesIO(raw), formats=["PNG", "JPEG"]).convert("RGB"), float) / 255 * tint

    P, U, T, part, pictures, names = [], [], [], [], [], []

    def walk(i, above):
        n = d["nodes"][i]
        m = np.array(n["matrix"], float).reshape(4, 4).T if "matrix" in n else np.eye(4)
        if "matrix" not in n:
            m[:3, :3] = turned(n.get("rotation", [0, 0, 0, 1])) * np.array(n.get("scale", [1, 1, 1]))
            m[:3, 3] = n.get("translation", [0, 0, 0])
        m = above @ m
        for p in d["meshes"][n["mesh"]]["primitives"] if "mesh" in n else []:
            if p.get("mode", 4) != 4:
                continue
            v = numbers(p["attributes"]["POSITION"]).astype(float)
            t = numbers(p["indices"]).astype(int).reshape(-1, 3) if "indices" in p else np.arange(len(v)).reshape(-1, 3)
            T.append(t + sum(map(len, P))), part.append(np.full(len(t), len(pictures)))
            P.append(v @ m[:3, :3].T + m[:3, 3]), U.append(numbers(p["attributes"]["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in p["attributes"] else np.zeros((len(v), 2)))
            pictures.append(picture(p.get("material"))), names.append(d["meshes"][n["mesh"]].get("name", ""))
        for c in n.get("children", []):
            walk(c, m)

    for i in d["scenes"][d.get("scene", 0)]["nodes"]:
        walk(i, np.eye(4))
    return d.get("asset", {}).get("extras", {}), np.concatenate(P), np.concatenate(U), np.concatenate(T), np.concatenate(part), pictures, names


def upright(p):
    """Turns the figure to the axes of the app: x to its left, y up, z to the front, with the soles at 0 and the arms at the height of ours."""
    size = np.ptp(p, axis=0)
    deep = int(size.argmin())
    best = None
    for side in [a for a in range(3) if a != deep]:
        up = 3 - deep - side
        q = p[:, [side, up, deep]] - (p.max(0) + p.min(0))[[side, up, deep]] / 2
        # Arms spread: the ends of the widest axis lie close together in height.
        ends = q[np.abs(q[:, 0]) > 0.45 * np.ptp(q[:, 0])]
        spread = np.ptp(ends[:, 1]) / np.ptp(q[:, 1])
        if best is None or spread < best[0]:
            best = (spread, q, ends[:, 1].mean())
    _, q, arms = best
    q = q * [1, np.sign(arms), 1]
    q[:, 1] -= q[:, 1].min()
    high = np.ptp(q[:, 1])
    # The toes point forwards: the feet reach further that way than the legs above them.
    middle = lambda v: (v.max() + v.min()) / 2
    feet, legs = q[q[:, 1] < 0.03 * high][:, 2], q[(q[:, 1] > 0.05 * high) & (q[:, 1] < 0.35 * high)][:, 2]
    q[:, 2] *= 1 if middle(feet) > middle(legs) else -1
    if np.linalg.det(np.linalg.lstsq(p - p.mean(0), q - q.mean(0), rcond=None)[0]) < 0:
        q[:, 0] *= -1
    q[:, 0] -= (q[:, 0].max() + q[:, 0].min()) / 2
    arm = q[(np.abs(q[:, 0]) > 0.45 * q[:, 0].max()) & (np.abs(q[:, 0]) < 0.62 * q[:, 0].max())]
    return q * 1.405 / ((arm[:, 1].max() + arm[:, 1].min()) / 2)
