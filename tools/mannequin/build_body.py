"""Sculpts the mannequin that demonstrates the exercises, and writes app/assets/moves/body.bin.

Each body part is a smooth blend of simple volumes, one per muscle, so every point of the skin knows which muscle
it belongs to. Left limbs only: the app mirrors them. Units are metres. Every part is modelled around its joint,
hanging down (-y), facing +z, with +x pointing to the mannequin's left.

Run from the root of the repo: python tools/mannequin/build_body.py
"""
import struct
from pathlib import Path

import numpy as np

# Keep in step with Region in app/lib/moves/body.dart.
REGIONS = ["none", "chest", "lats", "traps", "midBack", "lowerBack", "frontDelt", "sideDelt", "rearDelt", "biceps", "triceps",
           "forearms", "quads", "hamstrings", "adductors", "glutes", "calves", "abs", "obliques"]
R = {name: i for i, name in enumerate(REGIONS)}
SKIN, SHORTS, SHOE, SOLE = 0, 1, 2, 3


def cone(a, b, r1, r2=None):
    a, b, r2 = np.array(a, float), np.array(b, float), r1 if r2 is None else r2
    ab = b - a
    length = max(ab @ ab, 1e-9)

    def d(p):
        t = np.clip((p - a) @ ab / length, 0, 1)
        return np.linalg.norm(p - (a + t[:, None] * ab), axis=1) - (r1 + (r2 - r1) * t)
    return d


def ball(c, r):
    return cone(c, c, r)


def egg(c, radii):
    c, radii = np.array(c, float), np.array(radii, float)

    def d(p):
        q = (p - c) / radii
        k0, k1 = np.linalg.norm(q, axis=1), np.linalg.norm(q / radii, axis=1)
        return np.where(k1 > 1e-9, k0 * (k0 - 1) / np.maximum(k1, 1e-9), -radii.min())
    return d


def both(make):
    """The same volume on the left and on the right."""
    left, right = make(1), make(-1)
    return lambda p: np.minimum(left(p), right(p))


def blend(ds, k):
    out = ds[0]
    for d in ds[1:]:
        h = np.clip(0.5 + 0.5 * (out - d) / k, 0, 1)
        out = out * (1 - h) + d * h - k * h * (1 - h)
    return out


class Part:
    def __init__(self, bone, volumes, k, cell, low, high, material=None, cut=None, skin=None, lines=()):
        self.lines = lines
        self.bone, self.volumes, self.k, self.cell, self.low, self.high = bone, volumes, k, cell, np.array(low, float), np.array(high, float)
        self.material, self.cut, self.skin = material, cut, skin

    def sdf(self, p):
        d = blend([v[0](p) for v in self.volumes], self.k)
        return np.maximum(d, self.cut(p)) if self.cut else d

    def straighten(self, points):
        """Brings the points nearest to a garment line onto it, so that the line is not ragged."""
        for y in self.lines:
            close = np.abs(points[:, 1] - y) < self.cell * 0.55
            points[close, 1] = y
        return points

    def mesh(self):
        shape = np.ceil((self.high - self.low) / self.cell).astype(int) + 1
        axes = [self.low[i] + np.arange(shape[i]) * self.cell for i in range(3)]
        grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
        value = self.sdf(grid.reshape(-1, 3)).reshape(shape)
        points, triangles = surface_nets(value, self.low, self.cell)
        # Settle every point on the true surface, then read the normal there.
        for _ in range(3):
            n = self.normals(points)
            points = points - n * self.sdf(points)[:, None] * 0.9
        points = self.straighten(points)
        n = self.normals(points)
        return points, n, triangles

    def normals(self, p, e=0.002):
        g = np.stack([self.sdf(p + d) - self.sdf(p - d) for d in np.eye(3) * e], 1)
        return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)

    def shade(self, p, n):
        """Darkens the grooves between muscles."""
        dark = np.zeros(len(p))
        for h, w in ((0.012, 0.9), (0.03, 0.8), (0.06, 0.5)):
            dark += w * np.clip((h - self.sdf(p + n * h)) / h, 0, 1)
        return np.clip(1 - dark * 0.75, 0.25, 1)

    def regions(self, p):
        near = {}
        for v in self.volumes:
            d = v[0](p)
            name = v[1] if len(v) > 1 else "none"
            near[name] = np.minimum(near.get(name, 1e9), d)
        muscles = [m for m in near if m != "none"]
        if not muscles:
            return np.zeros(len(p), int), np.zeros(len(p))
        d = np.stack([near[m] for m in muscles], 1)
        best = d.argmin(1)
        region = np.array([R[m] for m in muscles])[best]
        x = np.clip((0.022 - d.min(1)) / 0.016, 0, 1)
        return region, x * x * (3 - 2 * x)


def surface_nets(v, low, cell):
    inside = v < 0
    corners = np.stack([inside[i:v.shape[0] - 1 + i, j:v.shape[1] - 1 + j, k:v.shape[2] - 1 + k]
                        for i in (0, 1) for j in (0, 1) for k in (0, 1)], -1)
    count = corners.sum(-1)
    active = (count > 0) & (count < 8)
    cells = np.argwhere(active)
    index = np.full(active.shape, -1)
    index[tuple(cells.T)] = np.arange(len(cells))

    total, hits = np.zeros((len(cells), 3)), np.zeros(len(cells))
    offsets = np.array([(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)])
    for a in range(8):
        for b in range(a + 1, 8):
            if np.abs(offsets[a] - offsets[b]).sum() != 1:
                continue
            va, vb = v[tuple((cells + offsets[a]).T)], v[tuple((cells + offsets[b]).T)]
            cross = (va < 0) != (vb < 0)
            t = np.where(cross, va / np.where(cross, va - vb, 1), 0)
            at = offsets[a] + t[:, None] * (offsets[b] - offsets[a])
            total += at * cross[:, None]
            hits += cross
    points = low + (cells + total / hits[:, None]) * cell

    triangles = []
    for axis in range(3):
        u, w = (axis + 1) % 3, (axis + 2) % 3
        step = np.zeros(3, int)
        step[axis] = 1
        a = inside[tuple(slice(1, -1) if i != axis else slice(0, -1) for i in range(3))]
        b = inside[tuple(slice(1, -1) if i != axis else slice(1, None) for i in range(3))]
        for forward in (True, False):
            at = np.argwhere(a & ~b if forward else ~a & b)
            base = at + np.array([1 if i != axis else 0 for i in range(3)])
            def cell_at(du, dw):
                q = base.copy()
                q[:, u] -= du
                q[:, w] -= dw
                return index[tuple(q.T)]
            quad = [cell_at(1, 1), cell_at(0, 1), cell_at(0, 0), cell_at(1, 0)]
            if not forward:
                quad.reverse()
            triangles += [np.stack([quad[0], quad[1], quad[2]], 1), np.stack([quad[0], quad[2], quad[3]], 1)]
    triangles = np.concatenate(triangles)
    return points, triangles[(triangles >= 0).all(1)]


# ── The torso: one skin over three bones ───────────────────────────────────
# Origin between the hips. Waist joint at y .10, chest joint at .25, shoulders at .455, neck at .51.

torso = Part(0, [
    # frame
    (egg((0, 0.040, 0.0), (0.146, 0.108, 0.098)),),
    (egg((0, 0.175, 0.004), (0.122, 0.150, 0.086)),),
    (egg((0, 0.355, -0.004), (0.158, 0.165, 0.104)),),
    (both(lambda s: cone((s * 0.03, 0.462, 0.012), (s * 0.166, 0.460, -0.008), 0.045, 0.054)),),
    (both(lambda s: ball((s * 0.093, 0.0, 0.0), 0.088)),),
    # back
    (both(lambda s: egg((s * 0.106, 0.312, -0.042), (0.062, 0.138, 0.060))), "lats"),
    (both(lambda s: egg((s * 0.050, 0.395, -0.074), (0.058, 0.085, 0.036))), "midBack"),
    (both(lambda s: cone((s * 0.105, 0.485, -0.030), (s * 0.022, 0.530, -0.022), 0.034, 0.046)), "traps"),
    (both(lambda s: cone((s * 0.034, 0.105, -0.064), (s * 0.034, 0.250, -0.066), 0.034, 0.032)), "lowerBack"),
    (both(lambda s: egg((s * 0.066, -0.012, -0.040), (0.086, 0.098, 0.066))), "glutes"),
    # front
    (both(lambda s: egg((s * 0.070, 0.398, 0.052), (0.092, 0.062, 0.046))), "chest"),
    (both(lambda s: cone((s * 0.018, 0.405, 0.070), (s * 0.125, 0.432, 0.042), 0.026, 0.030)), "chest"),
    (both(lambda s: egg((s * 0.033, 0.268, 0.068), (0.036, 0.032, 0.026))), "abs"),
    (both(lambda s: egg((s * 0.033, 0.208, 0.068), (0.036, 0.031, 0.026))), "abs"),
    (both(lambda s: egg((s * 0.032, 0.128, 0.064), (0.036, 0.052, 0.028))), "abs"),
    (both(lambda s: egg((s * 0.088, 0.170, 0.016), (0.040, 0.092, 0.062))), "obliques"),
], k=0.026, cell=0.0218, low=(-0.28, -0.16, -0.18), high=(0.28, 0.60, 0.17),
    material=lambda p: np.where(p[:, 1] < 0.0901, SHORTS, SKIN), skin=True, lines=(0.09,))

head = Part(3, [
    (cone((0, -0.03, -0.004), (0, 0.075, 0.008), 0.056, 0.051),),
    (egg((0, 0.168, 0.012), (0.076, 0.108, 0.094)),),
    (egg((0, 0.108, 0.046), (0.054, 0.056, 0.052)),),
], k=0.030, cell=0.0218, low=(-0.12, -0.11, -0.12), high=(0.12, 0.31, 0.15))

upper_arm = Part(4, [
    (cone((0, 0, 0), (0, -0.29, 0), 0.046, 0.034),),
    (ball((0, -0.29, 0), 0.037),),
    (egg((0.020, -0.030, 0.0), (0.050, 0.092, 0.050)), "sideDelt"),
    (egg((0.004, -0.026, 0.026), (0.046, 0.084, 0.042)), "frontDelt"),
    (egg((0.004, -0.026, -0.027), (0.046, 0.084, 0.042)), "rearDelt"),
    (egg((0.0, -0.182, 0.020), (0.037, 0.090, 0.036)), "biceps"),
    (egg((0.012, -0.150, -0.023), (0.034, 0.098, 0.036)), "triceps"),
    (egg((-0.014, -0.172, -0.021), (0.032, 0.090, 0.034)), "triceps"),
], k=0.014, cell=0.0172, low=(-0.09, -0.36, -0.10), high=(0.11, 0.10, 0.10))

forearm = Part(5, [
    (cone((0, 0, 0), (0, -0.26, 0), 0.0345, 0.024),),
    (egg((0.013, -0.078, 0.008), (0.032, 0.092, 0.033)), "forearms"),
    (egg((-0.013, -0.088, 0.0), (0.031, 0.094, 0.033)), "forearms"),
], k=0.014, cell=0.0172, low=(-0.07, -0.32, -0.07), high=(0.07, 0.07, 0.07))

# A closed hand around a bar that runs along x, 7.5 cm past the wrist. The thumb points to +x.
fingers = [-0.029, -0.010, 0.010, 0.029]
fist = Part(6, [
    (cone((0, 0, 0), (0, -0.045, -0.006), 0.025, 0.030),),
    (egg((0, -0.066, -0.016), (0.044, 0.042, 0.022)),),
    *[(cone((x, -0.102, -0.006), (x, -0.090, 0.022), 0.0125),) for x in fingers],
    *[(cone((x, -0.090, 0.022), (x, -0.060, 0.024), 0.0120),) for x in fingers],
    (cone((0.034, -0.040, 0.004), (0.036, -0.070, 0.034), 0.0145, 0.0125),),
    (cone((0.036, -0.070, 0.034), (0.010, -0.082, 0.038), 0.0125, 0.0115),),
], k=0.008, cell=0.0121, low=(-0.07, -0.135, -0.06), high=(0.07, 0.04, 0.07))

palm = Part(7, [
    (cone((0, 0, 0), (0, -0.030, 0), 0.025, 0.026),),
    (egg((0, -0.060, 0.0), (0.046, 0.052, 0.020)),),
    *[(cone((x, -0.090, 0.0), (x * 1.35, -0.165 + abs(x) * 0.6, 0.004), 0.0115, 0.0095),) for x in fingers],
    (cone((0.034, -0.035, 0.004), (0.070, -0.085, 0.010), 0.0140, 0.0105),),
], k=0.010, cell=0.0132, low=(-0.08, -0.20, -0.05), high=(0.10, 0.04, 0.05))

thigh = Part(8, [
    (cone((0, 0, 0), (0, -0.44, 0), 0.084, 0.050),),
    (egg((0.030, -0.205, 0.022), (0.050, 0.160, 0.052)), "quads"),
    (egg((0.000, -0.215, 0.038), (0.042, 0.165, 0.048)), "quads"),
    (egg((-0.026, -0.335, 0.026), (0.033, 0.072, 0.036)), "quads"),
    (egg((0.022, -0.235, -0.036), (0.040, 0.160, 0.044)), "hamstrings"),
    (egg((-0.018, -0.240, -0.038), (0.038, 0.160, 0.043)), "hamstrings"),
    (egg((-0.036, -0.135, 0.002), (0.044, 0.130, 0.050)), "adductors"),
    (egg((0.0, -0.440, 0.030), (0.027, 0.034, 0.028)),),
    (ball((0, -0.44, 0), 0.051),),
], k=0.018, cell=0.0224, low=(-0.13, -0.53, -0.13), high=(0.13, 0.12, 0.13),
    material=lambda p: np.where(p[:, 1] > -0.1901, SHORTS, SKIN), lines=(-0.19,))

shin = Part(9, [
    (cone((0, 0, 0), (0, -0.43, 0), 0.0475, 0.032),),
    (egg((-0.018, -0.140, -0.032), (0.035, 0.108, 0.040)), "calves"),
    (egg((0.021, -0.130, -0.029), (0.033, 0.100, 0.038)), "calves"),
    (egg((0.010, -0.165, 0.016), (0.028, 0.140, 0.027)),),
], k=0.016, cell=0.0207, low=(-0.09, -0.50, -0.11), high=(0.09, 0.09, 0.09))

foot = Part(10, [
    (cone((0, 0, 0), (0, -0.040, 0.002), 0.037, 0.040),),
    (cone((0, -0.047, -0.030), (0.002, -0.056, 0.080), 0.036, 0.036),),
    (egg((0.004, -0.056, 0.125), (0.047, 0.031, 0.070)),),
    (cone((0, -0.020, 0.020), (0.002, -0.044, 0.100), 0.034, 0.024),),
], k=0.018, cell=0.0184, low=(-0.08, -0.11, -0.10), high=(0.08, 0.07, 0.23),
    cut=lambda p: -(p[:, 1] + 0.080), material=lambda p: np.where(p[:, 1] < -0.0619, SOLE, SHOE), lines=(-0.062,))


def write(parts, path):
    out = bytearray(b"PLB1" + struct.pack("<H", len(parts)))
    total_v = total_t = 0
    for part in parts:
        p, n, tri = part.mesh()
        region, strength = part.regions(p)
        ao = part.shade(p, n)
        material = part.material(p).astype(int) if part.material else np.zeros(len(p), int)
        if part.skin:
            y = p[:, 1]
            lower = y < 0.175
            first = np.where(lower, 0, 1)
            x = np.clip(np.where(lower, (y - 0.05) / 0.10, (y - 0.19) / 0.12), 0, 1)
            weight = x * x * (3 - 2 * x)
        else:
            first, weight = np.full(len(p), part.bone), np.zeros(len(p))
        total_v, total_t = total_v + len(p), total_t + len(tri)
        out += struct.pack("<HHH", part.bone, len(p), len(tri))
        out += np.round(p * 10000).astype("<i2").tobytes()
        out += np.round(n * 127).astype("i1").tobytes()
        for column in (first, weight * 255, region, strength * 255, ao * 255, material):
            out += np.round(column).astype("u1").tobytes()
        out += tri.astype("<u2").tobytes()
        print(f"part {part.bone:2d}  {len(p):5d} points  {len(tri):5d} triangles")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(out)
    print(f"{total_v} points, {total_t} triangles, {len(out) // 1024} KB")


write([torso, head, upper_arm, forearm, fist, palm, thigh, shin, foot], Path("app/assets/moves/body.bin"))
