"""Step 4. Packs the skin on one square, raises the muscles, and paints relief, grooves and fibres.

Writes work/figure.npz (the mesh with its place on the square) and work/maps.npz (what each point of the square holds).
With "anime" behind it: work/anime_figure.npz and work/anime_maps.npz, painted from the fine sculpture of anime_body.py."""
import sys

import numpy as np
from scipy import ndimage
from scipy.signal import fftconvolve
from scipy.spatial import cKDTree

from muscles import REGIONS, lay
from skin import WORK, turn

SKIN, SHORTS, SHOE, SOLE, SOCK, HEAD, HAIR = range(7)
ANIME = "anime" in sys.argv[1:]
SIZE = next((int(a) for a in sys.argv[1:] if a.isdigit()), 1536 if ANIME else 1024)
GRID = 256

d = np.load(WORK / ("anime.npz" if ANIME else "body.npz"))
co, weights, middle, columns = d["co"].astype(float), d["weights"], d["middle"], list(d["columns"])
kind, sculpt = d["kind"], d["sculpt"].astype(float)
start = np.concatenate([[0], np.cumsum(d["total"])[:-1]])
faces = [d["corner"][s:s + t] for s, t in zip(start, d["total"])]
uvs = [d["uv"][s:s + t].astype(float) for s, t in zip(start, d["total"])]


def smooth_normals(points, faces, flat=True):
    out = np.zeros_like(points)
    for f in faces:
        q = points[f]
        out[f] += np.cross(q - q[0], np.roll(q, -1, 0) - q[0]).sum(0)
    if flat:
        out[middle, 0] = 0
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def area3(q):
    return np.linalg.norm(np.cross(q - q[0], np.roll(q, -1, 0) - q[0]).sum(0)) / 2


def area2(u):
    return abs((u[:, 0] * np.roll(u[:, 1], -1) - np.roll(u[:, 0], -1) * u[:, 1]).sum()) / 2


# ── Islands: faces that touch both on the body and on the original texture ──
parent = list(range(len(faces)))


def root(i):
    while parent[i] != i:
        parent[i] = parent[parent[i]]
        i = parent[i]
    return i


seen = {}
origin = d["sculpt"]
for i, (f, u) in enumerate(zip(faces, uvs)):
    group = 1 if kind[i] in (SHOE, SOLE) else 2 if kind[i] == SHORTS else 0  # clothes never share a piece with the skin below
    for q in u:
        key = (group, round(q[0], 4), round(q[1], 4))
        if key in seen:
            parent[root(i)] = root(seen[key])
        else:
            seen[key] = i
islands = {}
for i in range(len(faces)):
    islands.setdefault(root(i), []).append(i)

# The shoe is unrolled: around, and up from the sole.
rings = max(u[:, 1].max() for u, k in zip(uvs, kind) if k in (SHOE, SOLE))
climb = np.zeros(int(rings) + 1)
for f, u, k in zip(faces, uvs, kind):
    if k in (SHOE, SOLE) and u.min() >= 0:
        lo, hi = u[:, 1] == u[:, 1].min(), u[:, 1] == u[:, 1].max()
        climb[int(u[:, 1].max())] += np.linalg.norm(co[f][hi].mean(0) - co[f][lo].mean(0)) / 36
climb = np.cumsum(climb)
shoe_uv = {}
for i, (u, k) in enumerate(zip(uvs, kind)):
    if k in (SHOE, SOLE) and u.min() >= 0:
        shoe_uv[i] = u.copy()
        uvs[i] = np.stack([u[:, 0] * 0.60, climb[u[:, 1].astype(int)]], 1)

shares = []
for members in islands.values():
    tile = (int(uvs[members[0]][:, 0].mean()), int(uvs[members[0]][:, 1].mean()))
    k = kind[members[0]]
    under = k == SOLE and uvs[members[0]].min() < 0
    care = 0.45 if under else 0.92 if k in (SHOE, SOLE) else {(0, 2): 0.72, (1, 2): 0.25, (2, 2): 0.92, (3, 2): 1.05, (5, 2): 0.96, (6, 2): 0.96, (12, 0): 1.7, (14, 0): 1.3, (15, 0): 1.3, (16, 0): 1.3}.get(tile, 1.0)
    surface, flat = sum(area3(co[faces[i]]) for i in members), sum(area2(uvs[i]) for i in members)
    if under:
        for i in members:  # nothing to see there: one plain patch
            uvs[i] = np.array([[0, 0], [1, 0], [1, 1], [0, 1]], float)[:len(uvs[i])]
        shares.append((members, 0.02, True))
    else:
        shares.append((members, care * np.sqrt(surface / max(flat, 1e-9)), False))


def drawn(members, scale, quarter):
    """The island as cells of the coarse grid, with a margin; and how its corners map there."""
    c, s = [(1, 0), (0, 1), (-1, 0), (0, -1)][quarter]
    pts = [uvs[i] @ np.array([[c, s], [-s, c]]) * scale for i in members]
    low = np.concatenate(pts).min(0)
    pts = [q - low for q in pts]
    shape = np.ceil(np.concatenate(pts).max(0) * GRID).astype(int) + 3
    cells = np.zeros(shape, bool)
    for q in pts:
        a, b = np.floor(q.min(0) * GRID).astype(int), np.ceil(q.max(0) * GRID).astype(int)
        cells[a[0]:b[0] + 2, a[1]:b[1] + 2] = True
    return cells, pts


def pack(density):
    taken = np.zeros((GRID, GRID), bool)
    out = {}
    for members, scale, _ in sorted(shares, key=lambda e: -e[1] ** 2 * sum(area2(uvs[i]) for i in e[0])):
        best = None
        for quarter in range(4):
            cells, pts = drawn(members, scale * density, quarter)
            if cells.shape[0] > GRID or cells.shape[1] > GRID:
                continue
            clash = fftconvolve(taken.astype(float), cells[::-1, ::-1].astype(float), mode="valid")
            free = np.argwhere(clash < 0.5)
            if len(free):
                at = free[np.argmin(free.sum(1) + 0.3 * np.abs(free[:, 0] - free[:, 1]))]
                cost = max(at[0] + cells.shape[0], at[1] + cells.shape[1])
                if best is None or cost < best[0]:
                    best = (cost, at, cells, pts)
        if best is None:
            return None
        _, at, cells, pts = best
        taken[at[0]:at[0] + cells.shape[0], at[1]:at[1] + cells.shape[1]] |= cells
        for i, q in zip(members, pts):
            out[i] = q + (at + 1) / GRID
    return out, taken.mean()


# Packing takes a while and only depends on the pieces: kept from one run to the next.
stamp = hash(tuple(round(float(v), 3) for members, scale, _ in shares for v in (len(members), scale, *uvs[members[0]].ravel()))) & 0xffffffff
kept = WORK / f"packed-{stamp:08x}.npz"
if kept.exists():
    z = np.load(kept)
    low, filled = float(z["density"]), float(z["filled"])
    cut = np.cumsum([len(u) for u in uvs])[:-1]
    place = dict(enumerate(np.split(z["place"], cut)))
else:
    low, high, packed = 0.4, 2.0, None
    for _ in range(9):
        mid = (low + high) / 2
        got = pack(mid)
        if got:
            low, packed = mid, got
        else:
            high = mid
    place, filled = packed
    np.savez(kept, density=low, filled=filled, place=np.concatenate([place[i] for i in range(len(faces))]))
print(f"{len(islands)} pieces, {filled:.0%} of the square, {1000 / (low * SIZE):.2f} mm per point of the texture")
place = [place[i] for i in range(len(faces))]

# ── The muscles, as a field over the skin ──
if ANIME:
    from anime_muscles import MUSCLES
    from anime_paint import dress
    layout = [(m[0], REGIONS.index(m[1]), m[2], 0.0, []) for m in MUSCLES]  # already laid, and modelled, by anime_body.py
else:
    layout = lay()
trees = []
for name, region, width, high_, lines in ([] if ANIME else layout):
    pts, tangent, along_, fibre = [], [], [], []
    for k, line in enumerate(lines):
        seg = np.linalg.norm(np.diff(line, axis=0), axis=1)
        s = np.concatenate([[0], np.cumsum(seg)])
        t = np.arange(0, s[-1], 0.002)
        q = np.stack([np.interp(t, s, line[:, a]) for a in range(3)], 1)
        q = ndimage.gaussian_filter1d(q, 3, axis=0, mode="nearest")
        pts.append(q), tangent.append(np.gradient(q, axis=0)), along_.append(t), fibre.append(np.full(len(q), k))
    tangent = np.concatenate(tangent)
    trees.append((cKDTree(np.concatenate(pts)), tangent / np.linalg.norm(tangent, axis=1, keepdims=True), np.concatenate(along_), np.concatenate(fibre)))


CLOTHED = {"glutes", "quads", "hamstrings", "adductors"}
own_cloth = np.array([REGIONS[e[1]] in CLOTHED for e in layout])


def field(p, clothed, even=None):
    """For each point: the muscle, how far inside it (metres), the nearest fibre and where on it.
    [even] smooths a value over the skin, which rounds the borders."""
    best, second = np.full(len(p), 1.0), np.full(len(p), 1.0)
    who, near = np.full(len(p), -1), np.zeros(len(p), int)
    for m, ((tree, *_), (_, _, width, _, _)) in enumerate(zip(trees, layout)):
        close = np.flatnonzero(((p > tree.mins - 0.05) & (p < tree.maxes + 0.05)).all(1))
        dist, k = np.full(len(p), 0.05), np.zeros(len(p), int)
        found, at = tree.query(p[close], distance_upper_bound=0.05, workers=-1)
        dist[close], k[close] = np.minimum(found, 0.05), np.where(np.isfinite(found), at, 0)
        score = dist - width
        if not own_cloth[m]:
            score = np.where(clothed, 1.0, score)
        if even is not None and (score < 0.05).any():
            score = even(score)
        closer = score < best
        second = np.where(closer, best, np.minimum(second, score))
        best = np.where(closer, score, best)
        near = np.where(closer, k, near)
        who = np.where(closer, m, who)
    inside = np.minimum((second - best) / 2, (0.012 - best) / 1.4)
    # The neck fades into the head, higher at the back.
    inside = inside * np.clip((1.560 - 0.25 * np.clip(p[:, 2], 0, 0.2) - p[:, 1]) / 0.055, 0, 1)
    return np.where(inside > 0, who, -1), np.maximum(inside, 0), near


def belly(inside, soft=0.0120):
    x = np.clip(inside / soft, 0, 1)
    return 1 - (1 - x) ** 2


stands = np.array([e[3] for e in layout] + [0.0])
region_of = np.array([e[1] for e in layout] + [0])
on_body = np.zeros(len(co), bool)
for f, k in zip(faces, kind):
    if k in (SKIN, SHORTS, SOCK):
        on_body[f] = True
cloth = np.zeros(len(co), bool)
for f, k in zip(faces, kind):
    if k == SHORTS:
        cloth[f] = True
who, inside = (d["who"], d["own"]) if ANIME else field(co, cloth)[:2]
raised = np.where(on_body & (who >= 0), stands[who] * belly(inside, 0.016), 0)
raised = np.where(cloth, raised * 0.35, raised)
fit_normals = smooth_normals(co, faces)
moved = co + fit_normals * (raised - 0.0006)[:, None] * on_body[:, None]
moved[middle, 0] = 0
normals = smooth_normals(moved, faces)

# Shared edges of clothes and skin must not split: same places, same normals.
key = {}
for i, q in enumerate(np.round(moved / 2e-5).astype(int)):
    key.setdefault(tuple(q), []).append(i)

# ── Draw every face on the square ──
face_of = np.full((SIZE, SIZE), -1)
bary = np.zeros((SIZE, SIZE, 3))
corner_of = np.zeros((SIZE, SIZE, 3), int)
priority = np.array([1, 2, 1, 1, 1, 1, 1])
rank = np.zeros((SIZE, SIZE), int)
for i in sorted(range(len(faces)), key=lambda i: priority[kind[i]]):
    f, u = faces[i], place[i] * SIZE - 0.5
    for t in range(1, len(f) - 1):
        a, b, c = u[0], u[t], u[t + 1]
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        lo, hi = np.maximum(np.floor(np.minimum(np.minimum(a, b), c) - 1), 0).astype(int), np.minimum(np.ceil(np.maximum(np.maximum(a, b), c) + 1), SIZE - 1).astype(int)
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1), indexing="ij")
        v = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / det
        w = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / det
        edge = 0.02
        ok = (v >= -edge) & (w >= -edge) & (v + w <= 1 + edge)
        x, y, v, w = x[ok], y[ok], v[ok], w[ok]
        face_of[y, x] = i
        bary[y, x] = np.stack([1 - v - w, v, w], 1)
        corner_of[y, x] = [f[0], f[t], f[t + 1]]
full = face_of >= 0
island_id = np.full(len(faces), 0)
for k, members in enumerate(islands.values()):
    island_id[members] = k
which = np.where(full, island_id[face_of], -1)


def spread(values):
    return (values[corner_of[full]] * bary[full][:, :, None]).sum(1)


P, N, K = spread(co), spread(normals), kind[face_of[full]]
N /= np.linalg.norm(N, axis=1, keepdims=True)
base = spread(raised[:, None])[:, 0]

def even(values, sigma=2.6 * SIZE / 1024):
    """Blurs along the skin: pieces that lie side by side on the square do not mix."""
    a, m = np.zeros((SIZE, SIZE)), np.zeros((SIZE, SIZE))
    a[full], m[full] = values, 1
    return ndimage.gaussian_filter(a, sigma)[full] / np.maximum(ndimage.gaussian_filter(m, sigma)[full], 1e-3)


# Which corners of its face each point lies between, and where that is on the original texture.
index = face_of[full]
f0 = np.array([list(f[:4]) + [f[-1]] * (4 - len(f[:4])) for f in faces])
hit = np.stack([(f0[index] == corner_of[full][:, j:j + 1]).argmax(1) for j in range(3)], 1)
own = np.full((len(faces), 4, 2), -9.0)
for i, q in enumerate(d["uv"][s0:s0 + t0] for s0, t0 in zip(start, d["total"])):
    own[i, :min(4, len(q))] = q[:4]
texel_uv = np.zeros((len(P), 2))
plain = d["total"][index] <= 4  # faces with extra corners are left out
texel_uv[plain] = (own[index[plain][:, None], hit[plain]] * bary[full][plain][:, :, None]).sum(1)

if ANIME:
    sculpture = np.load(WORK / "anime_body.npz")
    fine_tree = cKDTree(sculpture["fine_uv"])
    body_like = np.isin(K, (SKIN, SHORTS, SOCK))
    at, lost = np.flatnonzero(body_like & plain), np.flatnonzero(body_like & ~plain)
    texel_uv[lost] = texel_uv[at[cKDTree(P[at]).query(P[lost], workers=-1)[1]]]  # as the nearest place that has one
    plain[lost] = True
    at = np.flatnonzero(body_like)
    _, k = fine_tree.query(texel_uv[at], workers=-1)
    who, inside, cut, vein = np.full(len(P), -1), np.zeros(len(P)), np.zeros(len(P)), np.zeros(len(P))
    who[at], inside[at], cut[at], vein[at] = sculpture["fine_who"][k], sculpture["fine_own"][k], sculpture["fine_cut"][k], sculpture["fine_vein"][k]
    who[who == len(layout)] = -1
    near = None
else:
    who, inside, near = field(P, K == SHORTS, even)
bodylike = (K == SKIN) | (K == SHORTS) | (K == SOCK)
who = np.where(bodylike, who, -1)
inside = np.where(who >= 0, inside, 0)

# ── Fibres: fine lines along each muscle, thicker bundles between them ──
rng = np.random.default_rng(7)
grain = ndimage.gaussian_filter(rng.standard_normal((512, 512)), (0.75, 0.75), mode="wrap")
grain /= grain.std()


def noise(a, b):
    return ndimage.map_coordinates(grain, [a % 512, b % 512], order=1, mode="wrap")


across_, length_ = np.zeros(len(P)), np.zeros(len(P))
for m, (tree, tangent, along_, fibre) in enumerate(trees):
    at = np.flatnonzero(who == m)
    if len(at) == 0:
        continue
    q = near[at]
    side = np.cross(tangent[q], N[at])
    side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
    across_[at] = ((P[at] - tree.data[q]) * side).sum(1) + fibre[q] * 0.031 + m * 0.17
    length_[at] = along_[q] + m * 0.31
fine = noise(across_ / 0.0011, length_ / 0.016)
bundle = noise(across_ / 0.0042 + 200, length_ / 0.045)
strong = belly(inside, 0.0095)
fibres = np.where(who >= 0, (0.5 * fine + 0.75 * bundle) * strong, 0)

height = np.where(who >= 0, stands[who] * belly(inside), 0) * np.where(K == SHORTS, 0.35, 1) - base
groove = np.where(who >= 0, np.exp(-(inside / 0.0030) ** 1.5), 0)
height -= groove * 0.00045 * (K != SHORTS)
height += fibres * 0.00010 * (K != SHORTS)

# ── Cloth, socks and shoes ──
weave = np.zeros(len(P))
shade = np.ones(len(P))
accent = np.zeros(len(P))
yy, xx = np.nonzero(full)
s = K == SHORTS
waist = s & (P[:, 1] > 1.035 - 0.030)
weave[s] = 0.5 * np.sin(xx[s] * 2.1) * np.sin(yy[s] * 2.1)
weave[waist] = np.sin(np.arctan2(P[waist, 0], P[waist, 2]) * 150)
shade[s & (np.abs(P[:, 1] - 1.0045) < 0.0011)] = 0.45
thigh_down = P[:, 1]
s = K == SOCK
weave[s] = np.sin(np.arctan2(P[s, 0] - 0.158, P[s, 2] + 0.03) * 34)

shoe = np.isin(K, (SHOE, SOLE))
ring_uv = np.full((len(P), 2), -1.0)
turns = np.zeros((len(faces), 4, 2)) - 1
for i, u in shoe_uv.items():
    turns[i, :len(u)] = u
ring_uv = (turns[index[:, None], hit] * bary[full][:, :, None]).sum(1)
u, r = ring_uv[:, 0], ring_uv[:, 1]
up = (r - 6) / 13  # 0 at the sole, 1 at the collar
toe = np.abs(u - 0.5)
S = (K == SHOE) & (r >= 6)
knit = S & (up < 1) & ~((toe < 0.075) & (up > 0.30))
weave[knit] = 0.6 * np.sin(u[knit] * 420) * np.sin(up[knit] * 120)
tongue = S & (toe < 0.085 + 0.02 * up) & (up > 0.32) & (up < 0.98)
height[tongue] -= 0.0012 * np.clip((0.085 - toe[tongue]) / 0.006, 0, 1)
shade[tongue] = 0.80
lace = tongue & (toe < 0.080) & (up > 0.40) & (up < 0.93) & (np.abs(((up - 0.40) / 0.106) % 1 - 0.5) < 0.27)
height[lace] += 0.0022
shade[lace] = 1.12
accent[lace] = 2
cap = S & (up < 0.26 - 0.9 * np.clip(toe - 0.05, 0, 1)) & (toe < 0.2)
height[cap] += 0.0008
heel = S & ((u < 0.075) | (u > 0.925)) & (up > 0.02) & (up < 0.96)
height[heel] += 0.0008
accent[heel] = 1
wing = S & (np.abs(toe - 0.27 + 0.10 * up) < 0.022 + 0.02 * up) & (up > 0.03) & (up < 0.78)
height[wing] += 0.0007
accent[wing] = 1
line = (K == SOLE) & (r > 3.9) & (r < 4.45)
accent[line] = 1
tread = (K == SOLE) & (r < 1.6) & (r > 0)
shade[tread] = 0.55
collar = S & (up > 1.0)
shade[collar] = 0.6
height += weave * np.where(K == SHORTS, 0.00006, np.where(K == SOCK, 0.00022, 0.00010))

if ANIME:
    colour, more = dress(P, N, K, texel_uv, accent, cut, vein)
    height += more

# ── From heights to slopes ──
H = np.zeros((SIZE, SIZE))
H[full] = height
Q = np.zeros((SIZE, SIZE, 3))
Q[full] = P


def slope(values, axis):
    a, b = np.roll(values, -1, axis), np.roll(values, 1, axis)
    ia, ib = np.roll(which, -1, axis) == which, np.roll(which, 1, axis) == which
    if values.ndim == 3:
        ia, ib = ia[..., None], ib[..., None]
    return (np.where(ia, a, values) - np.where(ib, b, values)) / np.maximum(ia.astype(float) + ib, 1)


Hu, Hv = slope(H, 1)[full], -slope(H, 0)[full]  # u to the right, v up
Pu, Pv = slope(Q, 1)[full], -slope(Q, 0)[full]
Tu = Pu - N * (Pu * N).sum(1, keepdims=True)
lu = np.maximum(np.linalg.norm(Tu, axis=1, keepdims=True), 1e-9)
T = Tu / lu
Bv = Pv - N * (Pv * N).sum(1, keepdims=True)
hand = np.sign((np.cross(N, T) * Bv).sum(1, keepdims=True))
B = np.cross(N, T) * hand
gx = Hu / lu[:, 0]
gy = (Hv - gx * (Bv * T).sum(1)) / np.maximum((Bv * B).sum(1), 1e-9)
steep = 1.6
nx, ny = -gx * steep, -gy * steep

# What the sculptor carved, finer than the mesh.
carving = WORK / "carved.npz"
if not carving.exists():
    z = np.load(WORK / "fine.npz")
    fc, quad = turn(z["co"]).astype(float), z["corner"].reshape(-1, 4)
    left = fc[quad].mean(1)[:, 0] > 0
    quad, quv = quad[left], z["uv"].reshape(-1, 4, 2)[left]
    cross = np.cross(fc[quad[:, 2]] - fc[quad[:, 0]], fc[quad[:, 3]] - fc[quad[:, 1]])
    fn = np.stack([np.bincount(quad.ravel(), np.repeat(cross[:, a], 4), len(fc)) for a in range(3)], 1)
    around = fn[quad].mean(1)
    np.savez(carving, uv=quv.mean(1), normal=around / np.maximum(np.linalg.norm(around, axis=1, keepdims=True), 1e-12))
if ANIME:
    top = np.load(WORK / "anime_head.npz")
    carving = {"uv": np.concatenate([sculpture["fine_uv"], top["fine_uv"] + [12, 0]]), "normal": np.concatenate([sculpture["fine_normal"], top["fine_normal"]])}
    sculpt, bare = moved, np.isin(K, (SKIN, HEAD)) & plain
else:
    carving = np.load(carving)
    bare = (K == SKIN) & plain
tree = cKDTree(carving["uv"])
low_n = smooth_normals(sculpt, faces, flat=ANIME)
LN = spread(low_n)
LN /= np.maximum(np.linalg.norm(LN, axis=1, keepdims=True), 1e-9)
SP = np.zeros((SIZE, SIZE, 3))
SP[full] = spread(sculpt)
Su = slope(SP, 1)[full]
Su -= LN * (Su * LN).sum(1, keepdims=True)
Su /= np.maximum(np.linalg.norm(Su, axis=1, keepdims=True), 1e-9)
Sb = np.cross(LN, Su) * hand
_, k = tree.query(texel_uv[bare], k=3, workers=-1)
carved = carving["normal"][k].mean(1)
carved /= np.linalg.norm(carved, axis=1, keepdims=True)
nx[bare] += np.clip((carved * Su[bare]).sum(1), -0.8, 0.8)
ny[bare] += np.clip((carved * Sb[bare]).sum(1), -0.8, 0.8)
size = np.sqrt(1 + nx ** 2 + ny ** 2)
nx, ny = nx / size, ny / size

# ── Light and dark ──
hollow = np.zeros((SIZE, SIZE))
blur = SIZE / 1024
weight = ndimage.gaussian_filter(full.astype(float), 5 * blur)
hollow = H - ndimage.gaussian_filter(H, 5 * blur) / np.maximum(weight, 1e-3)
hollow = np.clip(hollow[full] / 0.0011, -1, 1)
muscle = (who >= 0) & (K != SHORTS)
shade *= np.where(bodylike, 1 + 0.16 * hollow, 1 + 0.10 * hollow)
shade *= np.where(muscle, 1 - 0.30 * groove + 0.060 * np.clip(fibres, -2.2, 2.2), 1)
shade += np.where(bodylike | S, 0.012 * rng.standard_normal(len(P)), 0)
eyes = (K == SKIN) & (P[:, 1] > 1.53)

maps = {}


def fill(values, blank=0.0):
    """Carries each piece a little past its border, so that no seam shows."""
    out = np.full((SIZE, SIZE), blank, float)
    out[full] = values
    far, (i, j) = ndimage.distance_transform_edt(~full, return_indices=True)
    return np.where(far < 12 * blur, out[i, j], blank)


region = np.where(who >= 0, region_of[who], 0)
glow = np.where(region > 0, strong * (1 - 0.55 * groove), 0) * np.where(K == SHORTS, 0.55 if ANIME else 0.8, 1)
maps["nx"], maps["ny"] = fill(nx), fill(ny)
maps["shade"], maps["glow"] = fill(shade, 1), fill(glow)
maps["fibre"] = fill(np.where(who >= 0, fibres, 0))
maps["region"], maps["kind"], maps["accent"] = fill(region), fill(K), fill(accent)
if ANIME:
    lit = np.clip(colour * np.clip(shade, 0.4, 1.15)[:, None], 0, 1)
    maps["colour"] = np.stack([fill(lit[:, a]) for a in range(3)], -1)
np.savez(WORK / ("anime_maps.npz" if ANIME else "maps.npz"), **{k: v.astype("f4") for k, v in maps.items()})

# ── The mesh, with one point per corner that differs on the square ──
# A muscle that swells takes over from the bone it moves with, and from no other: the skin goes where it went.
swell = {"pec": ("chest", "chest"), "delt": ("upper.L", "frontDelt", "sideDelt", "rearDelt"), "biceps": ("upper.L", "biceps"), "triceps": ("upper.L", "triceps"),
         "lat": ("chest", "lats"), "glute": ("pelvis", "glutes"), "quad": ("thigh.L", "quads"), "ham": ("thigh.L", "hamstrings"), "calf": ("shin.L", "calves")}

who, inside = (d["who"], d["own"]) if ANIME else field(co, cloth)[:2]
who = np.where(on_body, who, -1)
for joint, (bone, *names) in swell.items():
    share = np.where(np.isin(region_of[who], [REGIONS.index(n) for n in names]) & (who >= 0), belly(inside, 0.018), 0) * 0.85
    share[middle] = 0
    taken = weights[:, columns.index(bone)] * share
    weights[:, columns.index(bone)] -= taken
    weights[:, columns.index(f"{joint}.L")] += taken

# The inside of the hems is plain cloth: one quiet spot of the picture.
plain_cloth = np.zeros((SIZE, SIZE), bool)
plain_cloth[full] = (K == SHORTS) & (region == 0) & (accent == 0)
spot = np.argwhere(ndimage.binary_erosion(plain_cloth, iterations=int(10 * blur)))
quiet = np.abs(maps["nx"]) + np.abs(maps["ny"])
row, col = spot[np.argmin(ndimage.uniform_filter(quiet, 9)[spot[:, 0], spot[:, 1]])]
for i, (u, k) in enumerate(zip(uvs, kind)):
    if k == SHORTS and len(u) == 4 and (u[1] == u[2]).all() and (u[0] == u[3]).all():
        place[i] = np.tile([(col + 0.5) / SIZE, (row + 0.5) / SIZE], (4, 1))

number, V, UV, tri, mat = {}, [], [], [], []
for f, u, k in zip(faces, place, kind):
    ids = []
    for v, q in zip(f, u):
        key = (int(v), round(float(q[0]) * 8192), round(float(q[1]) * 8192))
        if key not in number:
            number[key] = len(V)
            V.append(int(v)), UV.append(q)
        ids.append(number[key])
    for t in range(1, len(f) - 1):
        # The shorter diagonal keeps the surface smooth.
        if len(f) == 4 and t == 1 and np.linalg.norm(moved[f[1]] - moved[f[3]]) < np.linalg.norm(moved[f[0]] - moved[f[2]]):
            tri += [[ids[0], ids[1], ids[3]], [ids[1], ids[2], ids[3]]]
            mat += [k, k]
            break
        tri.append([ids[0], ids[t], ids[t + 1]]), mat.append(k)
V, UV, tri, mat = np.array(V), np.array(UV), np.array(tri), np.array(mat)

# Tangents, for the relief.
t3 = np.zeros((len(V), 3))
e1, e2 = moved[V[tri[:, 1]]] - moved[V[tri[:, 0]]], moved[V[tri[:, 2]]] - moved[V[tri[:, 0]]]
d1, d2 = (UV[tri[:, 1]] - UV[tri[:, 0]]) * [1, -1], (UV[tri[:, 2]] - UV[tri[:, 0]]) * [1, -1]
det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
flat = np.abs(det) < 1e-12
inv = np.where(flat, 0, 1 / np.where(flat, 1, det))
tu = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * inv[:, None]
tu /= np.maximum(np.linalg.norm(tu, axis=1, keepdims=True), 1e-9)
for j in range(3):
    np.add.at(t3, tri[:, j], tu)
nn = normals[V]
t3 -= nn * (t3 * nn).sum(1, keepdims=True)
lost = np.linalg.norm(t3, axis=1) < 1e-6
t3[lost] = np.cross(nn[lost], [0.3, 0.5, 0.8])
t3 /= np.linalg.norm(t3, axis=1, keepdims=True)
handed = np.zeros(len(V))
for j in range(3):
    np.add.at(handed, tri[:, j], np.sign(det))
np.savez(WORK / ("anime_figure.npz" if ANIME else "figure.npz"), co=moved[V], normal=nn, tangent=t3, handed=np.where(handed >= 0, 1, -1), uv=UV, weights=weights[V], middle=middle[V],
         tri=tri, kind=mat, columns=np.array(columns), fingers=d["fingers"], closed=d["closed"], opened=d["opened"])
print(len(V), "points,", len(tri), "triangles in the half body")
