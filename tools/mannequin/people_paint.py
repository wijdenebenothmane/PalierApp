"""The man and the woman, step 4: python people_paint.py man|woman. Lays all pieces out on one square and paints it: the face and the hair from the
drawings (work/ref), cloth with its folds, stripes and seams, and which muscle is where. Writes what the app loads, app/assets/figure/<who>."""
import pickle
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.signal import fftconvolve
from scipy.spatial import cKDTree

from mesh import even, neighbours, normals
from muscles import REGIONS, lay
from people_body import ANKLE, BOTTOM, ELBOW, EYE, FACE, HAIR, HIP, HOOD, KNEE, LOCK, MARK, SHOE, SHOULDER, SKIN, SOCK, SOLE, TOP, WRIST, columns, ease, flip, limb
from people_draw import Drawing
from people_head import PEOPLE
from people_logo import bars, trefoil
from skin import FINGERS, HERE, WORK, Skin, four, poses_of, read_joint, turn, unit

SIZE, GRID = 1536, 256
who = sys.argv[1]
MAN = who == "man"
OUT = HERE.parent.parent / "app" / "assets" / "figure" / who
sheet, poses = PEOPLE[who], poses_of(who)
data = pickle.load(open(WORK / f"{who}_pieces.pickle", "rb"))
rng = np.random.default_rng(5)


def both_halves(g):
    """A piece as a whole, joined in the middle, with a place of its own on the picture for each half."""
    n, mid = len(g["p"]), g["middle"]
    other = np.arange(n) + n
    other[mid] = np.flatnonzero(mid)
    m = np.array([-1.0, 1, 1])
    w = np.where(mid[:, None], (g["weights"] + g["weights"][:, flip]) / 2, g["weights"])
    out = dict(g, p=np.concatenate([g["p"], g["p"] * m]), weights=np.concatenate([w, w[:, flip]]), middle=np.zeros(2 * n, bool), whole=True,
               quads=np.concatenate([g["quads"], other[g["quads"]][:, ::-1]]), uv=np.concatenate([g["uv"], (g["uv"] * [-1, 1])[:, ::-1]]), old_uv=np.concatenate([g["uv"], g["uv"][:, ::-1]]),
               model=None if g.get("model") is None else np.concatenate([g["model"], g["model"] * m]), base=None if g["base"] is None else np.concatenate([g["base"]] * 2))
    if "hem" in g:
        out["hem"] = np.concatenate([g["hem"]] * 2)
    return out


pieces = [both_halves(g) if g["kind"] in (FACE, HAIR, EYE, TOP, BOTTOM) and not g["whole"] else g for g in data["pieces"]]

# ── Folds: how far the cloth stands out ──
cloud = ndimage.gaussian_filter(rng.standard_normal((96, 96, 96)), 1.6, mode="wrap")
cloud = ndimage.spline_filter(cloud / cloud.std(), order=3, mode="grid-wrap")


def noise(*at):
    return ndimage.map_coordinates(cloud, [np.asarray(a) * 3.2 % 96 for a in at], order=3, mode="grid-wrap", prefilter=False)


def crease(v, sharp=0.55):
    """From soft hills to folds: a round ridge here and there, wide hollows between."""
    return np.exp(-(v / (sharp * 1.15)) ** 2)


def along(p, a, b):
    """Along the straight line from [a] to [b] (0 to 2) and around it, without a jump anywhere."""
    way = b - a
    t = (p - a) @ way / (way @ way)
    off = p - a - t[:, None] * way
    off = off / np.sqrt((off ** 2).sum(1) + 0.02 ** 2)[:, None]
    return 2 * t, off @ unit(np.cross(way, [0, 0, 1.0])), off[:, 2]


def on_sleeve(p):
    return ease(0.17, 0.23, np.abs(p[:, 0]) + 0.075 * (1.40 - np.clip(p[:, 1], 1.1, 1.40)))


def folds(kind, p):
    left = np.where(p[:, 0] < 0, 5.3, 0)  # no two sleeves fold alike
    x, y, z = p.T
    p = p * [1, 1, 1] if kind != TOP else np.abs(p) * [1, 1, 0] + p * [0, 0, 1]
    if kind == TOP:
        (t, c, s), on = along(p, SHOULDER, WRIST), on_sleeve(p)
        if MAN:
            trunk = 0.0036 * crease(noise(x * 9 + y * 5, y * 4 - x * 5, z * 9 + 3)) * ease(1.42, 1.24, y) + 0.0048 * crease(noise(x * 4 + 7, y * 15 + 6 * np.hypot(x, 0.05), 2 + z * 4)) * ease(1.16, 1.02, y)
            arm = 0.0036 * crease(noise(t * 4.2 + left + c * 0.6, s * 0.8 + 4, 8 + c * 0.5))
        else:  # the large folds are there already: she wears what people_cloth.py has let fall
            trunk = 0.0010 * crease(noise(x * 9 + y * 5, y * 6 - x * 5, z * 9 + 5), 0.7) + 0.0012 * crease(noise(x * 7, y * 16, 4 + z * 7)) * ease(1.20, 1.13, y)
            deep = np.interp(t, [0, 0.35, 0.8, 1.05, 1.3, 1.6, 1.74, 1.80], [0.3, 0.6, 1.0, 1.0, 0.8, 1.3, 1.2, 0.0])
            arm = 0.0022 * deep * crease(noise(t * 6.5 + left + 0.8 * s, c * 0.9, 9 + 0.6 * s), 0.7)
        return trunk * (1 - on) + arm * on
    if kind == BOTTOM:
        t, c, s = along(p, HIP, ANKLE)
        if MAN:
            return (0.0075 * crease(noise(c * 1.1 + y * 2, y * 2.6 + c * 0.5, 3 + s * 1.1), 0.7) * ease(1.0, 0.86, y) + 0.0030 * crease(noise(x * 10, y * 12 + 9 * np.abs(x), z * 6)) * ease(0.80, 0.90, y))
        deep = np.interp(t, [-0.1, 0.1, 0.5, 0.85, 1.05, 1.3, 1.55, 1.74, 1.79], [0.25, 0.5, 0.55, 0.95, 0.85, 0.7, 1.15, 1.0, 0.0])
        long = crease(noise(c * 1.6 + t * 0.8, t * 2.0 + 2, 6 + s * 1.6), 0.8)
        ring = crease(noise(t * 8.5 + 0.8 * s, c * 0.9, 2 + 0.9 * s), 0.65)
        k = ease(0.75, 1.2, t) * 0.8
        return 0.0024 * deep * (long * (1 - k) + ring * k)
    return np.zeros(len(p))


def bunched(kind, p):
    """The large folds of wide clothes: sleeves pile up on the cuffs and at the elbow, trousers on the ankles and at the knee."""
    left = np.where(p[:, 0] < 0, 5.3, 0)
    if kind == TOP:
        q = np.abs(p) * [1, 1, 0] + p * [0, 0, 1]
        t, _, _ = limb(q, SHOULDER, ELBOW, WRIST)
        _, c, s = along(q, SHOULDER, WRIST)
        deep = np.interp(t, [0.30, 0.55, 0.85, 1.05, 1.25, 1.45, 1.62, 1.72, 1.79], [0, 0.0025, 0.0045, 0.0045, 0.0035, 0.0070, 0.0105, 0.0095, 0.0]) * on_sleeve(p)
        return deep * (crease(noise(t * 3.1 + left + 0.55 * s + 0.35 * c, 0.55 * c + 2, 0.55 * s + 6), 0.62) - 0.45)
    side = np.abs(p) * [1, 1, 0] + p * [0, 0, 1]
    t, _, _ = limb(side, HIP, KNEE, ANKLE)
    _, c, s = along(side, HIP, ANKLE)
    deep = np.interp(t, [0.5, 0.8, 1.0, 1.2, 1.45, 1.62, 1.72, 1.79], [0, 0.0035, 0.0055, 0.0040, 0.0060, 0.0100, 0.0095, 0.0])
    return deep * (crease(noise(t * 4.2 + left + 0.5 * s + 0.4 * c, 0.5 * c + 8, 0.5 * s + 3), 0.62) - 0.45)


for g in pieces:
    if "flat" in g:
        n, calm = normals(g["p"], g["quads"], g["middle"]), ease(0.0, 0.03, g["hem"])
        big = even((bunched(g["kind"], g["flat"]) * calm)[:, None], neighbours(g["quads"], len(n)), 2)
        g["p"] = g["p"] + n * big
        continue
    if g["kind"] in (TOP, BOTTOM):
        n = normals(g["p"], g["quads"], g["middle"])
        calm = ease(0.0, 0.03, g["hem"])
        g["high"] = (folds(g["kind"], g["p"]) - 0.0035 * (not MAN)) * calm
        g["high"] = even(g["high"][:, None], neighbours(g["quads"], len(n)), 4)[:, 0]  # what is finer than the mesh goes into the picture
        g["flat"] = g["p"].copy()
        g["p"] = g["p"] + n * g["high"][:, None]
        g["p"][g["middle"], 0] = 0

# ── Everything in one list of points and faces ──
at = np.cumsum([0] + [len(g["p"]) for g in pieces])
join = lambda f: np.concatenate([f(g) for g in pieces])
P = join(lambda g: g["p"])
Q = join(lambda g: g["quads"] + at[[i for i, o in enumerate(pieces) if o is g][0]])
N = join(lambda g: normals(g["p"], g["quads"], g["middle"]))
FLAT = join(lambda g: g.get("flat", g["p"]))
HIGH = join(lambda g: g.get("high", np.zeros(len(g["p"]))))
W = join(lambda g: g["weights"])
MIDDLE = join(lambda g: g["middle"])
WHOLE = join(lambda g: np.full(len(g["p"]), g["whole"]))
ALONG = join(lambda g: g.get("along", np.full(len(g["p"]), -1.0)))
MODEL = join(lambda g: g["model"] if g.get("model") is not None else np.zeros((len(g["p"]), 3)))
MODEL_N = join(lambda g: normals(g["model"], g["quads"], g["middle"]) if g.get("model") is not None else np.zeros((len(g["p"]), 3)))
BASE = join(lambda g: g["base"] if g.get("base") is not None else np.full((len(g["p"]), 3), 9.0))
HEM = join(lambda g: g.get("hem", np.full(len(g["p"]), 9.0)))
OLD = join(lambda g: g.get("old_uv", g["uv"]))
SPOT = join(lambda g: g.get("spot", np.zeros((len(g["quads"]), 4, 2))))
KIND = join(lambda g: g.get("kinds", np.full(len(g["quads"]), g["kind"])))
LIFT = np.clip(np.sin(join(lambda g: g["uv"])[..., 0] / 0.030 * 2 * np.pi + np.pi / 5) * 0.5 + 0.5, 0, 1)[..., None]  # on top of a lock
OWN = join(lambda g: np.full(len(g["p"]), float("atlas" not in g)))
PIECE = np.repeat(np.arange(len(pieces)), [len(g["quads"]) for g in pieces])
UV = join(lambda g: g["uv"]).copy()
# Rims that turn inwards have no width on the picture.
flat_uv = np.abs((UV[:, 2] - UV[:, 0])[:, 0] * (UV[:, 3] - UV[:, 1])[:, 1] - (UV[:, 2] - UV[:, 0])[:, 1] * (UV[:, 3] - UV[:, 1])[:, 0]) < 1e-12

# ── The signs on the cloth: middle, width in metres, ink. The faces under them get much more room on the square, to stay sharp ──
CLOSER = 4.0
PALE, TEAL = np.array([0.693, 0.718, 0.785]), np.array([0.100, 0.245, 0.285])
signs = [(BOTTOM, (0.166, 0.735), 0.046, bars(), np.array([0.94, 0.94, 0.96]))] if MAN else [(TOP, (0.094, 1.360), 0.067, trefoil(), TEAL), (BOTTOM, (0.146, 0.880), 0.052, bars(), np.array([0.94, 0.94, 0.96]))]
PATCH = np.zeros(len(Q), int)
centre_, front_ = FLAT[Q].mean(1), N[Q].mean(1)[:, 2] > 0.2
for i, (what, place, wide, _, _) in enumerate(signs, 1):
    near = (np.abs(centre_[:, :2] - place) < wide * 0.62).all(1) & (KIND == what) & front_
    PATCH[near] = i
    at_ = centre_[near][np.linalg.norm(centre_[near][:, :2] - place, axis=1).argsort()[:8]]
    facing_ = unit(N[Q[near]].mean((0, 1)))
    side_ = unit(np.cross([0, 1, 0], facing_))
    signs[i - 1] += (np.array([*place, at_[:, 2].mean()]), side_, np.cross(facing_, side_))

# ── Places on the square ──
parent = np.arange(len(Q))


def root(i):
    while parent[i] != i:
        parent[i] = parent[parent[i]]
        i = parent[i]
    return i


seen = {}
for i in np.flatnonzero(~flat_uv):
    for u, v in np.round(UV[i], 4):
        key = (PIECE[i], PATCH[i], u, v)
        if key in seen:
            parent[root(i)] = root(seen[key])
        else:
            seen[key] = i
island = np.array([root(i) for i in range(len(Q))])
for i in np.flatnonzero(flat_uv):
    island[i] = root(seen[(PIECE[i], PATCH[i], *np.round(UV[i, 0], 4))]) if (PIECE[i], PATCH[i], *np.round(UV[i, 0], 4)) in seen else -1
area3 = np.linalg.norm(np.cross(P[Q[:, 2]] - P[Q[:, 0]], P[Q[:, 3]] - P[Q[:, 1]]), axis=1) / 2
area2 = np.abs((UV[:, 2] - UV[:, 0])[:, 0] * (UV[:, 3] - UV[:, 1])[:, 1] - (UV[:, 2] - UV[:, 0])[:, 1] * (UV[:, 3] - UV[:, 1])[:, 0]) / 2
UV[..., 1] *= -1  # the picture runs downwards
jobs, fixed, plain = [], {}, {}
for i, g in enumerate(pieces):
    mine = np.flatnonzero(PIECE == i)
    if g["kind"] == MARK:
        plain.setdefault(g["colour"], []).append(mine)
    elif "atlas" in g:
        fixed.setdefault(g["atlas"], []).append(mine)
    else:
        for k in np.unique(island[mine]):
            f = mine[island[mine] == k]
            jobs.append((f, g["size"] * (CLOSER if PATCH[f[0]] else 1) * np.sqrt(area3[f].sum() / max(area2[f].sum(), 1e-12)), False))
for (w, h), many in fixed.items():
    f = np.concatenate(many)
    UV[f] = (UV[f] * [1, -1]) * [w / SIZE, h / SIZE]
    jobs.append((f, 1.0, True))
PLACE = np.zeros_like(UV)


def pack(density):
    taken, out, filled = np.zeros((GRID, GRID), bool), [], 0
    for f, scale, hold in sorted(jobs, key=lambda e: -np.ptp(UV[e[0]].reshape(-1, 2), axis=0).max() * e[1] * (1 if not e[2] else 1 / density)):
        k, best = scale if hold else scale * density, None
        for c, s in ((1, 0), (0, 1)):
            q = UV[f] @ np.array([[c, s], [-s, c]]) * k
            q = q - q.reshape(-1, 2).min(0)
            shape = np.ceil(q.reshape(-1, 2).max(0) * GRID).astype(int) + 2
            if shape.max() > GRID:
                continue
            cells = np.zeros(shape + 1, bool)
            lo, hi = np.floor(q.min(1) * GRID).astype(int), np.ceil(q.max(1) * GRID).astype(int) + 1
            for a, b in zip(lo, hi):
                cells[a[0]:b[0] + 1, a[1]:b[1] + 1] = True
            cells = cells[:GRID, :GRID]
            free = np.argwhere(fftconvolve(taken.astype(float), cells[::-1, ::-1].astype(float), mode="valid") < 0.5)
            if len(free):
                spot = free[np.argmin(np.maximum(free[:, 0] + cells.shape[0], free[:, 1] + cells.shape[1]) + 0.01 * free.sum(1))]
                cost = max(spot[0] + cells.shape[0], spot[1] + cells.shape[1])
                if best is None or cost < best[0]:
                    best = (cost, spot, cells, q)
        if best is None:
            return None
        _, spot, cells, q = best
        taken[spot[0]:spot[0] + cells.shape[0], spot[1]:spot[1] + cells.shape[1]] |= cells
        out.append((f, q + (spot + 1.0) / GRID))
    return out, taken


low, high, got = 0.15, 1.6, None
for _ in range(8):
    mid = (low + high) / 2
    found = pack(mid)
    low, high, got = (mid, high, found) if found else (low, mid, got)
for f, q in got[0]:
    PLACE[f] = q
print(f"{len(jobs)} pieces of the pattern, {got[1].mean():.0%} of the square, {1000 / low / SIZE:.2f} mm per point")
# One quiet spot for each plain colour, in a corner that is still free.
free = np.argwhere(~ndimage.binary_dilation(got[1], iterations=2))
spots = {}
quiet = []
for a, b in free[np.argsort(-free.sum(1))]:
    if all(max(abs(a - c), abs(b - d)) > 3 for c, d in quiet):
        quiet.append((a, b))
for (colour, many), (a, b) in zip(plain.items(), quiet):
    spots[colour] = (np.array([a, b]) + 0.5) / GRID
    for f in many:
        PLACE[f] = spots[colour]

# ── Which face, and where on it, each point of the square shows ──
owner, bary = np.full((SIZE, SIZE), -1), np.zeros((SIZE, SIZE, 4))
order = np.flatnonzero(~flat_uv & (KIND != MARK))
for i in order:
    c = PLACE[i] * SIZE - 0.5
    for tri in ((0, 1, 2), (0, 2, 3)):
        a, b, d = c[list(tri)]
        det = (b[0] - a[0]) * (d[1] - a[1]) - (d[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        lo, hi = np.maximum(np.floor(np.minimum(np.minimum(a, b), d) - 1), 0).astype(int), np.minimum(np.ceil(np.maximum(np.maximum(a, b), d) + 1), SIZE - 1).astype(int)
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1), indexing="ij")
        v = ((x - a[0]) * (d[1] - a[1]) - (d[0] - a[0]) * (y - a[1])) / det
        w = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / det
        ok = (v >= -0.03) & (w >= -0.03) & (v + w <= 1.03)
        owner[y[ok], x[ok]] = i
        share = np.zeros((ok.sum(), 4))
        share[:, tri[0]], share[:, tri[1]], share[:, tri[2]] = 1 - v[ok] - w[ok], v[ok], w[ok]
        bary[y[ok], x[ok]] = share
full = owner >= 0
face, share = owner[full], bary[full]
which = np.where(full, island[owner] * 100 + PIECE[owner], -1)
at_points = lambda values: (values[Q[face]] * share.reshape(share.shape + (1,) * (values.ndim - 1))).sum(1)
at_corners = lambda values: (values[face] * share[..., None]).sum(1)
p, flat, n, model = at_points(P), at_points(FLAT), unit(at_points(N) + 1e-12), at_points(MODEL)
base, hem, old, spot, kind = at_points(BASE), at_points(HEM), at_corners(OLD), at_corners(SPOT), KIND[face]
rows, cols = np.nonzero(full)


def slope(values, axis):
    grid = np.zeros((SIZE, SIZE, *values.shape[1:]))
    grid[full] = values
    a, b = np.roll(grid, -1, axis), np.roll(grid, 1, axis)
    ia, ib = np.roll(which, -1, axis) == which, np.roll(which, 1, axis) == which
    if grid.ndim == 3:
        ia, ib = ia[..., None], ib[..., None]
    return ((np.where(ia, a, grid) - np.where(ib, b, grid)) / np.maximum(ia.astype(float) + ib, 1))[full]


def blurred(values, sigma):
    a, m = np.zeros((SIZE, SIZE)), ndimage.gaussian_filter(full.astype(float), sigma)
    a[full] = values
    return ndimage.gaussian_filter(a, sigma)[full] / np.maximum(m[full], 1e-3)


# ── The drawings ──
drawing = Drawing(who)
mm = model * 1000
colour, height, shade = np.zeros((len(p), 3)), np.zeros(len(p)), np.ones(len(p))
grain = ndimage.gaussian_filter(rng.standard_normal((SIZE, SIZE)), 0.7, mode="wrap")[full]
grain /= grain.std()
blotch = noise(p[:, 0] * 14, p[:, 1] * 14, p[:, 2] * 14)

# Skin like that of the arms in the drawing.
tone = np.median(drawing.all[840:960, 925:965].reshape(-1, 3) if MAN else drawing.all[882:900, 150:200].reshape(-1, 3), 0)
tone = (np.array([0.840, 0.580, 0.415]) if MAN else np.array([0.850, 0.605, 0.470])) * 0.5 + tone * 0.5
some = kind == SKIN
hand = np.clip((0.95 - p[:, 1]) / 0.15, 0, 1) * (np.abs(p[:, 0]) > 0.33)
colour[some] = tone * (1 + 0.022 * blotch[some, None] + 0.010 * grain[some, None]) * (1 - 0.10 * hand[some, None] * [0.2, 1, 0.9])

# The face: from the front where it looks to the front, from the side everywhere else.
some = np.isin(kind, (FACE, HAIR, EYE))
facing = unit(at_points(MODEL_N) + 1e-12)
front = np.where(kind[some] == EYE, 1, ease(0.22, 0.58, facing[some, 2]))
seen_ = drawing.seen(mm[some], facing[some], front=front)
# What the eye mirrors would make it pale.
ball = kind[some] == EYE
seen_[ball] = np.where(seen_[ball].mean(1, keepdims=True) < 0.45, seen_[ball] * [0.80, 0.62, 0.52], seen_[ball])
# The neck runs into the skin of the body.
into = ease(-(sheet["eye"][1] - (105 if MAN else 112)), -(sheet["eye"][1] - (128 if MAN else 138)), -mm[some, 1])
if not MAN:  # the drawn neck has locks and their shadows on it
    into = np.maximum(into, np.where(mm[some, 2] < 60, ease(842, 856, drawing.places(mm[some])[2]), ease(858, 868, drawing.places(mm[some])[2])) * (1 - front))
    into = np.maximum(into, ease(846, 858, drawing.places(mm[some])[2]) * ease(38, 46, np.abs(mm[some, 0])))
into = np.where(kind[some] == FACE, into, 0)[:, None]
colour[some] = seen_ * (1 - into) + tone * into

# Strands: eight strips, from dark to light.
dark, light = ((0.085, 0.060, 0.054), (0.235, 0.175, 0.150)) if MAN else ((0.105, 0.074, 0.064), (0.400, 0.285, 0.225))
some = kind == LOCK
u, v = old[some, 0] * 8, old[some, 1]
strip, u = np.floor(u), u % 1
hairs = 0.5 * noise(u * 9 + strip * 5, v * 1.6 + strip * 3, 0 * u) + 0.6 * noise(u * 20 + strip * 7, v * 1.1, 0 * u + 7)
k = np.clip((0.10 if MAN else 0.05 + 0.055 * strip) + 0.55 * np.sin(np.pi * np.clip(u, 0, 1)) ** 2 * (0.55 + 0.45 * np.sin(np.pi * v)) + 0.16 * hairs, 0, 1)
k = k * (0.55 + 0.45 * ease(0, 0.25, v))
colour[some] = np.array(dark) * (1 - k[:, None]) + np.array(light) * k[:, None]
height[some] = 0.00022 * hairs
some = (kind == HAIR) | ((kind == LOCK) & (at_points(OWN) > 0.5))
tail_ = at_points(ALONG)[some] > -0.5
colour[some] = drawing.seen(mm[some], facing[some], hair=True, tail=tail_)
colour[some] *= np.where(tail_, 0.72 + 0.34 * np.clip(at_corners(LIFT)[some, 0], 0, 1), 1)[:, None]
height[some] = 0.0022 * colour[some].mean(1)

# ── Cloth ──
LILAC = np.array([0.868, 0.860, 0.900])


def stripes(offset, wide, apart, count=3):
    """Where the stripes are: [offset] in metres from the middle one."""
    k = np.clip(np.round(offset / apart), -(count // 2), count // 2)
    return np.clip((wide / 2 - np.abs(offset - k * apart)) / 0.0014 + 0.5, 0, 1)


def seam(distance, wide=0.0011):
    return np.exp(-(distance / wide) ** 2)


some = np.isin(kind, (TOP, BOTTOM))
for what in (TOP, BOTTOM):
    m = kind == what
    height[m] = (folds(what, flat[m]) - 0.0035 * (not MAN)) * ease(0.0, 0.03, hem[m]) - at_points(HIGH)[m]
m = kind == TOP
sides = np.where(flat[m][:, :1] < 0, [-1.0, 1, 1], 1.0)
q, q_n = flat[m] * sides, n[m] * sides
t, out, _ = limb(q, SHOULDER, ELBOW, WRIST)
if MAN:
    colour[m] = LILAC * [1.01, 1.01, 1.0]
    neck = ease(1.40, 1.42, q[:, 1]) * (hem[m] < 0.0135)
    height[m] += 0.0010 * neck + 0.00035 * neck * np.sin(np.arctan2(q[:, 0], q[:, 2]) * 210)
    line = np.where(q[:, 1] > 1.40, 0.0145, 0.020)
    height[m] -= 0.0009 * seam(hem[m] - line)
    shade[m] -= 0.10 * seam(hem[m] - line, 0.0014)
else:
    # Along the line of the arm, from the hood over the shoulder down to the cuff; on the sleeve they start a little beside where the yoke ends.
    arm_, over = unit(ELBOW - SHOULDER), unit(np.cross([0, 0, 1.0], ELBOW - SHOULDER))
    over = over * np.sign(over[1])
    low_ = unit(np.cross([0, 0, 1.0], WRIST - ELBOW))
    low_ = low_ * np.sign(low_[1])
    away = q - SHOULDER
    armhole = (away @ arm_ + 0.31 * (away @ over) - 0.120) / 1.047
    on_arm_ = ease(0.150, 0.166, q[:, 0] + 0.05 * (1.40 - q[:, 1]))
    line = unit([0.0, 1.0, 0.0] + ease(-0.30, 0.35, t)[:, None] * (over - [0.0, 1.0, 0.0]))
    line = unit(line + ease(0.9, 1.1, t)[:, None] * (low_ - line))
    axis = np.where((t < 1)[:, None], SHOULDER + np.clip(t, 0, 1)[:, None] * (ELBOW - SHOULDER), ELBOW + (np.clip(t, 1, 2) - 1)[:, None] * (WRIST - ELBOW))
    axis[:, 0] = np.where(q[:, 0] < SHOULDER[0], q[:, 0], axis[:, 0])
    lean = np.radians(9)  # they show from the front more than from the back
    off = q - axis
    offset = off[:, 2] * np.cos(lean) - (off * line).sum(1) * np.sin(lean) + np.interp(t, [-0.5, 0, 0.5], [0.004, 0.002, 0]) + 0.0022 * (armhole > 0)
    upwards = (q_n * line).sum(1)
    s = stripes(offset, 0.0155, 0.0212) * ease(0.05, 0.20, upwards) * (t < 1.79) * np.maximum(on_sleeve(q), q[:, 1] > 1.37) * ease(0.050, 0.060, q[:, 0])
    colour[m] = PALE * (1 - s[:, None]) + TEAL * s[:, None]
    height[m] += 0.0007 * s
    # Seams: where the sleeve is set in, low on the arm; the cuff; the hem, stitched twice.
    set_in = on_arm_ * ease(1.40, 1.36, q[:, 1] - 0.10 * (q[:, 0] - 0.2))
    height[m] += (0.0014 * ease(0.0012, -0.0012, armhole) * ease(-0.012, -0.002, armhole) - 0.0010 * seam(armhole - 0.001, 0.0014)) * set_in
    shade[m] -= (0.17 * seam(armhole - 0.0012, 0.0014) + 0.05 * seam(armhole - 0.004, 0.0050)) * set_in
    cuff = (t > 1.80) & (q[:, 0] > 0.25)
    rib = np.sin(np.arctan2((q - WRIST) @ unit(np.cross(WRIST - ELBOW, [0, 0, 1.0])), (q - WRIST) @ [0, 0, 1.0]) * 44)
    height[m] += np.where(cuff, 0.0007 * rib, 0)
    shade[m] += np.where(cuff, 0.035 * rib, 0) - 0.16 * seam((t - 1.797) * 0.26, 0.0024) * (q[:, 0] > 0.25)
    height[m] -= 0.0014 * seam((t - 1.797) * 0.26, 0.0018) * (q[:, 0] > 0.25)
    bottom_ = (q[:, 1] < 1.22) & (q[:, 0] < 0.20)
    for far_, much in ((0.0215, 0.9), (0.0245, 1.0)):
        height[m] -= 0.0009 * much * seam(hem[m] - far_, 0.0009) * bottom_
        shade[m] -= 0.085 * much * seam(hem[m] - far_, 0.0011) * bottom_
    height[m] += 0.0009 * ease(0.0215, 0.0185, hem[m]) * bottom_
    # The shadow of the hood, and the inside of the hem.
    hood_ = P[np.unique(Q[KIND == HOOD])]
    shade[m] -= 0.20 * np.exp(-(cKDTree(hood_).query(p[m], workers=-1)[0] / 0.013) ** 2)
m = kind == BOTTOM
q = flat[m]
t, out, _ = limb(q, HIP, KNEE, ANKLE)
if MAN:
    navy = np.array([0.090, 0.165, 0.430])
    s = stripes(q[:, 2] - np.interp(q[:, 1], [0.65, 1.0], [0.020, 0.008]), 0.0115, 0.0185) * ease(0.35, 0.55, n[m][:, 0] * np.sign(q[:, 0])) * (np.abs(q[:, 0]) > 0.09)
    colour[m] = navy * (1 - s[:, None]) + LILAC * s[:, None]
    height[m] += 0.0005 * s - 0.0009 * seam(hem[m] - 0.022)
    shade[m] -= 0.12 * seam(hem[m] - 0.022, 0.0014)
else:
    colour[m] = np.array([0.140, 0.134, 0.146])
    side, q_n = np.where(q[:, 0] < 0, -1.0, 1.0), n[m]
    x_, turn_ = np.abs(q[:, 0]), np.arctan2(q[:, 0], q[:, 2])
    ruck = np.abs(np.sin(turn_ * 30 + 1.5 * noise(q[:, 0] * 26, q[:, 1] * 10, q[:, 2] * 26)))
    band = q[:, 1] > 1.056
    height[m] += np.where(band, 0.0017 * ruck, 0) - 0.0016 * seam(q[:, 1] - 1.055, 0.0016) - 0.0009 * seam(q[:, 1] - 1.080, 0.0010)
    height[m] += 0.0022 * ruck ** 2 * ease(0.985, 1.045, q[:, 1]) * ~band  # what the elastic gathers falls into small folds
    shade[m] += np.where(band, 0.10 * (ruck - 0.6), 0) - 0.25 * seam(q[:, 1] - 1.055, 0.0022)
    cuff = t > 1.80
    ruck = np.abs(np.sin(np.arctan2(out[:, 0] * side, out[:, 2]) * 17 + noise(q[:, 0] * 30, q[:, 1] * 12, q[:, 2] * 30)))
    height[m] += np.where(cuff, 0.0016 * ruck, 0) - 0.0014 * seam((t - 1.797) * 0.43, 0.0018)
    shade[m] += np.where(cuff, 0.10 * (ruck - 0.6), 0)
    # The pockets open along a slant at the side; seams run down the sides and the middle.
    pocket = (x_ - 0.120 - (1.055 - q[:, 1]) * 0.42) * 0.92
    here = ease(1.056, 1.050, q[:, 1]) * ease(0.905, 0.915, q[:, 1]) * (q[:, 2] > 0.0)
    height[m] += (0.0013 * ease(0.0012, -0.0012, pocket) * ease(-0.012, -0.003, pocket) - 0.0014 * seam(pocket - 0.001, 0.0015) - 0.0006 * seam(pocket + 0.006, 0.0009)) * here
    shade[m] -= 0.30 * seam(pocket - 0.001, 0.0018) * here
    seam_z = np.interp(q[:, 1], [0.13, 0.45, 0.80, 1.05], [-0.038, -0.016, -0.004, -0.004])
    beside_ = (q_n[:, 0] * side > 0.5) & ~cuff & ~band
    height[m] -= 0.0012 * seam(q[:, 2] - seam_z, 0.0014) * beside_
    shade[m] -= 0.16 * seam(q[:, 2] - seam_z, 0.0016) * beside_
    height[m] -= 0.0012 * seam(x_, 0.0014) * (q[:, 1] > 0.86) * ~band
    shade[m] -= 0.16 * seam(x_, 0.0016) * (q[:, 1] > 0.86) * ~band
# What a sign covers.
sign_ = np.zeros(len(p))
for what, _, wide, ink, tint, at_, across_, up_ in signs:
    m = np.flatnonzero((kind == what) & (np.abs(flat - at_).max(1) < wide * 0.75) & (n[:, 2] > 0.1))
    k = wide / ink.shape[1]
    row, column = ink.shape[0] / 2 - (flat[m] - at_) @ up_ / k, ink.shape[1] / 2 + (flat[m] - at_) @ across_ / k
    on = ndimage.map_coordinates(ndimage.gaussian_filter(ink, 2.0), [row, column], order=1)
    colour[m] = colour[m] * (1 - on[:, None]) + tint * on[:, None]
    height[m] += 0.0005 * on
    sign_[m] = on
m = kind == HOOD
if m.any():
    round_, down_ = spot[m][:, 0], spot[m][:, 1]
    colour[m] = PALE * np.where(down_ < 0.36, 0.80, 1)[:, None]
    waves = crease(noise(round_ * 5.5 + down_, down_ * 1.7 + round_ * 1.5, 0 * round_ + 3 + 2 * (p[m][:, 0] < 0)), 0.8)
    height[m] = 0.0040 * waves * ease(0.50, 0.62, down_) * ease(1.0, 0.88, down_) + 0.0030 * waves * ease(0.32, 0.20, down_)
    # The wide hem around its opening, stitched twice; the seam down the middle.
    for far_ in (0.515, 0.535):
        height[m] -= 0.0010 * seam((down_ - far_) * 0.12, 0.0010)
        shade[m] -= 0.09 * seam((down_ - far_) * 0.12, 0.0012)
    height[m] += 0.0010 * ease(0.515, 0.50, down_) * ease(0.36, 0.38, down_)
    height[m] -= 0.0014 * seam(p[m][:, 0], 0.0014) * (round_ > 0.6)
    shade[m] -= 0.14 * seam(p[m][:, 0], 0.0016) * (round_ > 0.6)
    shade[m] -= 0.25 * ease(0.30, 0.05, down_) + 0.22 * ease(0.93, 1.0, down_)
m = kind == SOCK
around = np.arctan2(p[m][:, 0] - np.interp(p[m][:, 1], [0.08, 0.25], [0.189, 0.170]), p[m][:, 2] + 0.035)
colour[m] = LILAC * 1.02
height[m] = 0.0005 * np.sin(around * 44) - 0.0008 * seam(p[m][:, 1] - 0.205)

# ── Trainers ──
m = np.isin(kind, (SHOE, SOLE))
u, r, upper = spot[m][:, 0], spot[m][:, 1], kind[m] == SHOE
foot = dict(zip(poses.names, poses.rest))["foot.L"]
at_foot = (p[m] - foot[:3, 3]) @ foot[:3, :3] + [0, foot[1, 3], 0]
side_, high_, ahead_ = np.abs(at_foot[:, 0] - 0.002), at_foot[:, 1] - (0 if MAN else 0.004), at_foot[:, 2]
white = np.array([0.885, 0.876, 0.912])
c, h, sh = np.tile(white, (m.sum(), 1)), np.zeros(m.sum()), np.ones(m.sum())
S, up = upper & (u >= 0) & (r <= 19.5), (r - 7) / 12


def panel(inside, where, high=0.0010, dark=0.20):
    """A piece of leather on top of the rest: [inside] says how far within its edge a point lies, in metres."""
    global h, sh, c
    on = np.clip(inside / 0.0016 + 0.5, 0, 1) * where
    h = h + high * on
    sh = sh - dark * np.exp(-((inside + 0.0006) / 0.0011) ** 2) * where + 0.05 * np.exp(-((inside - 0.0022) / 0.0015) ** 2) * where


knit = S & (ahead_ > 0.10) & (side_ < 0.05)
h = h + knit * 0.00025 * np.sin(side_ * 2400) * np.sin(ahead_ * 2400)
panel(0.0315 + 0.02 * np.clip(0.1 - ahead_, 0, 1) - side_, S & (ahead_ > 0.062) & (ahead_ < 0.128))  # around the laces
panel(0.128 - ahead_ - 6 * side_ ** 2, S & (side_ < 0.0315) & (ahead_ > 0.10))
panel(0.105 - 0.72 * np.clip(ahead_ + 0.055, 0, 1) ** 0.95 - high_, S & (ahead_ < 0.035))  # the heel
panel((np.interp(ahead_, [0.04, 0.10, 0.16, 0.215], [0.036, 0.074, 0.076, 0.072]) - high_) * 0.8, S & (ahead_ > 0.045))  # round the toes
for shift in (0.0, 0.020):
    line = np.abs((ahead_ - 0.035 - shift) - (high_ - 0.06) * 0.75)
    sh = sh - 0.13 * np.exp(-(line / 0.0011) ** 2) * S * (high_ < 0.094) * (side_ > 0.02)
panel(0.86 - up, S & (ahead_ < 0.06), 0.0004, 0.12)
wave = np.interp(ahead_, [-0.09, -0.03, 0.03, 0.09, 0.16, 0.22], [0.030, 0.024, 0.013, 0.015, 0.020, 0.034])
h = h - 0.0016 * np.exp(-((high_ - wave) / 0.0016) ** 2) * ~upper
sh = sh - 0.16 * np.exp(-((high_ - wave) / 0.0018) ** 2) * ~upper
sh[~upper & (r < 0.95) & (u >= 0)] = 0.60
sh[~upper & (r > 5.6)] -= 0.12 * ease(5.6, 7, r[~upper & (r > 5.6)])
sh[upper & (u >= 0) & (r > 19.9)] = 0.66
hole = np.clip(0.0215 - side_, 0, 0.004) / 0.004 * S * ease(0.128, 0.122, ahead_) * ease(0.058, 0.064, ahead_)
sh = sh - 0.17 * hole  # between the laces
c[(u < 0) & (r > 1.5)] = white * 1.05
colour[m], height[m], shade[m] = c, h, sh

# The shirt as drawn, front and back: the soft shadows of its folds, laid over the trunk by height and share of the width.
if MAN:
    lum = drawing.all.mean(-1)
    some = np.flatnonzero((kind == TOP) & (hem > 0.02))
    q = flat[some]
    levels = np.arange(0.96, 1.50, 0.01)
    trunk_ = FLAT[np.unique(Q[KIND == TOP])]
    trunk_ = trunk_[np.abs(trunk_[:, 0]) + 0.075 * (1.40 - np.clip(trunk_[:, 1], 1.1, 1.40)) < 0.20]
    ours = np.array([trunk_[np.abs(trunk_[:, 1] - min(l, 1.27)) < 0.02][:, 0].max() for l in levels])
    ours = ndimage.gaussian_filter1d(ours, 2)
    for middle_, way, neck_ in ((234.5, 1, 112), (819.5, -1, 96)):
        rows_ = np.interp(q[:, 1], [0.968, 1.27, 1.49], [283, 187, neck_])
        half = np.interp(rows_, [180, 200, 225, 250, 270, 283], [62, 61, 58, 57, 59, 61]) / np.interp(q[:, 1], levels, ours)
        smooth = ndimage.gaussian_filter(lum, 0.8) / ndimage.gaussian_filter(np.where(lum > 0.6, lum, 0.86), 16)
        drawn = ndimage.map_coordinates(smooth, [rows_, middle_ + way * q[:, 0] * half], order=3)
        k = ease(0.25, 0.7, way * n[some][:, 2]) * ease(1.02, 0.85, np.abs(q[:, 0]) * half / 61) * ease(1.47, 1.43, q[:, 1]) * ease(0.968, 1.0, q[:, 1])
        drawn = np.clip((drawn - 0.985) * 0.75, -0.13, 0.05) * k
        shade[some] += drawn
        height[some] = height[some] * (1 - 0.6 * k) + 0.012 * drawn

# ── From heights to directions ──
along_u, along_v = slope(p, 1), -slope(p, 0)
T = unit(along_u - n * (along_u * n).sum(1, keepdims=True) + 1e-12)
lu = np.maximum(np.linalg.norm(along_u - n * (along_u * n).sum(1, keepdims=True), axis=1), 1e-7)
bv = along_v - n * (along_v * n).sum(1, keepdims=True)
hand_ = np.where((np.cross(n, T) * bv).sum(1) >= 0, 1.0, -1.0)[:, None]
B = np.cross(n, T) * hand_
gx = slope(height, 1) / lu
gy = (-slope(height, 0) - gx * (bv * T).sum(1)) / np.maximum((bv * B).sum(1), 1e-7)
steep = np.where(np.isin(kind, (TOP, BOTTOM, HOOD)), 1.25, 1.5)
nx, ny = -np.clip(gx * steep, -1.6, 1.6), -np.clip(gy * steep, -1.6, 1.6)
# What the sculptor carved, finer than the mesh.
m0 = dict(np.load(WORK / f"{who}_model.npz"))
fine, corner = turn(m0["fine"]).astype(float), m0["fine_corner"].reshape(-1, 4)
fine_n, left = normals(fine, corner), fine[corner][..., 0].mean(1) > 0
tree, carved_n = cKDTree(m0["fine_uv"].reshape(-1, 4, 2)[left].mean(1)), unit(fine_n[corner[left]].mean(1))
bare = np.isin(kind, (SKIN, FACE))
_, k = tree.query(old[bare], k=3, workers=-1)
carved = unit(carved_n[k].mean(1))
carved[(model[bare][:, 0] < 0)] *= [-1, 1, 1]
carved[:, 0] *= np.clip(np.abs(model[bare][:, 0]) / 0.004, 0, 1)
mn, mu = facing, slope(model, 1)
mt = unit(mu - mn * (mu * mn).sum(1, keepdims=True) + 1e-12)
mb = np.cross(mn, mt) * hand_
painted = np.where(kind[bare] == FACE, 0.35, 1.0)  # the drawing has the shadows of the face already
nx[bare] += painted * np.clip((carved * mt[bare]).sum(1), -0.8, 0.8)
ny[bare] += painted * np.clip((carved * mb[bare]).sum(1), -0.8, 0.8)
size = np.sqrt(1 + nx ** 2 + ny ** 2)
nx, ny = nx / size, ny / size

# Between the muscles it is a little darker, on them lighter, as in the drawings.
around_ = neighbours(corner, len(fine))
bent = np.zeros(len(fine))
smooth = fine.copy()
for rounds, much in ((6, 0.9), (24, 1.0), (70, 0.8)):
    for _ in range(rounds):
        smooth = around_ @ smooth
    bend = ((fine - smooth) * fine_n).sum(1)
    bent += much * np.tanh(bend / (np.abs(bend[np.abs(fine[:, 1] - 1.0) < 0.5]).mean() * 2.0 + 1e-9))
_, k = cKDTree(m0["fine_uv"].reshape(-1, 4, 2)[left].mean(1)).query(old[bare], k=4, workers=-1)
hollow = bent[corner[left]].mean(1)[k].mean(1)
muscle = np.where(kind[bare] == SKIN, np.clip(1 + 0.085 * hollow, 0.76, 1.13), 1.0)

# ── Light and dark: hollows of folds ──
for i, g in enumerate(pieces):
    if g["kind"] in (TOP, BOTTOM, HOOD) and not MAN:
        near, cloth_n = neighbours(g["quads"], len(g["p"])), N[at[i]:at[i + 1]]
        # How much the cloth bends inwards, seen from near and from further away; not at its edges, where it ends on one side.
        bent, dark = ((near @ g["p"] - g["p"]) * cloth_n).sum(1), np.zeros(len(g["p"]))
        inside_ = g["hem"] > 0.012 if "hem" in g else (g["spot"][..., 1].min() < 2) * np.ones(len(bent), bool)
        bent = np.where(inside_, bent, 0)[:, None]
        for rounds, strong in ((6, 0.05), (10, 0.09), (30, 0.04)):
            bent = even(bent, near, rounds)
            usual = np.sqrt((bent[inside_] ** 2).mean()) + 1e-9
            dark -= strong * np.tanh(bent[:, 0] / usual / 1.6)
        mine = np.isin(face, np.flatnonzero(PIECE == i))
        shade[mine] += (dark[Q[face[mine]] - at[i]] * share[mine]).sum(1)
for sigma, most, strong in ((7, 0.0030, 0.15), (22, 0.0060, 0.13)):
    shade += strong * np.clip((height - blurred(height, sigma)) / most, -1, 1) * np.isin(kind, (TOP, BOTTOM, HOOD))
shade += np.where(np.isin(kind, (TOP, BOTTOM, HOOD, SOCK)), 0.010, 0.0) * grain

# ── The muscles, as in paint.py: fibres on the regular figure, found again through the points both share ──
layout = lay()
region, glow = np.zeros(len(p), int), np.zeros(len(p))
some = np.flatnonzero(np.isin(kind, (SKIN, TOP, BOTTOM)) & (base[:, 0] < 5))
b, best, second, mine = base[some], np.full(len(some), 1.0), np.full(len(some), 1.0), np.zeros(len(some), int)
for name, r_, width, _, lines in layout:
    pts = np.concatenate([np.stack([np.interp(np.arange(0, 1, 0.02), np.linspace(0, 1, len(l)), l[:, a]) for a in range(3)], 1) for l in lines])
    far, _ = cKDTree(pts).query(b, distance_upper_bound=0.05, workers=-1)
    score = np.minimum(far, 0.05) - width
    closer = score < best
    second = np.where(closer, best, np.minimum(second, score))
    best, mine = np.where(closer, score, best), np.where(closer, r_, mine)
inside = np.clip(np.minimum((second - best) / 2, (0.012 - best) / 1.4), 0, None)
region[some] = np.where(inside > 0, mine, 0)
strong = 1 - (1 - np.clip(inside / 0.0095, 0, 1)) ** 2
glow[some] = np.where(region[some] > 0, strong * (1 - 0.45 * np.exp(-(inside / 0.003) ** 1.5)), 0) * np.where(kind[some] == SKIN, 0.85, 0.62)
glow = np.clip(blurred(glow, 1.5), 0, 1)

# ── Files ──
_, (i, j) = ndimage.distance_transform_edt(~full, return_indices=True)


def spread(v):
    out = np.zeros((SIZE, SIZE, *v.shape[1:]))
    out[full] = v
    return out[i, j]


byte = lambda v: np.clip(np.round(v), 0, 255).astype("u1")
colour[bare] = colour[bare] * muscle[:, None] ** [0.8, 1.15, 1.3]  # skin in the shade is redder
picture = spread(np.clip(colour * np.clip(shade, 0.45, 1.12)[:, None], 0, 1))
rough = np.select([kind == SKIN, kind == FACE, kind == EYE, np.isin(kind, (HAIR, LOCK)), np.isin(kind, (SHOE,)), kind == SOLE], [0, 0, 5, 5, 3, 3], 1)
rough = np.where(kind == SOCK, 4, rough)
maps = dict(nx=spread(nx), ny=spread(ny), shade=spread(np.where(bare, 0.95, shade)), region=spread(region.astype(float)), glow=spread(glow), paint=spread(rough.astype(float)))
for c, s in spots.items():
    y, x = [slice(int(v * SIZE) - 5, int(v * SIZE) + 6) for v in s[::-1]]
    picture[y, x] = c
    maps["nx"][y, x] = maps["ny"][y, x] = maps["glow"][y, x] = maps["region"][y, x] = 0
    maps["shade"][y, x], maps["paint"][y, x] = 1, 3
maps = {k: v.astype("f4") for k, v in maps.items()}
OUT.mkdir(parents=True, exist_ok=True)
Image.fromarray(byte(picture * 255)).save(OUT / "colour.webp", quality=90, method=6)
Image.fromarray(np.concatenate([byte(maps["nx"] * 127 + 128), byte(maps["ny"] * 127 + 128), byte(maps["shade"] * 150)]), "L").convert("RGB").save(OUT / "skin.webp", quality=80, method=6)
Image.fromarray(np.stack([byte(maps["region"] * 12), byte(np.round(maps["glow"] * 31) * 255 / 31), byte(maps["paint"] * 30)], -1)).save(OUT / "muscles.webp", lossless=True, quality=100, method=6)

# ── The mesh: one point per corner that differs on the square ──
swell = {"pec": ("chest", "chest"), "delt": ("upper.L", "frontDelt", "sideDelt", "rearDelt"), "biceps": ("upper.L", "biceps"), "triceps": ("upper.L", "triceps"),
         "glute": ("pelvis", "glutes"), "quad": ("thigh.L", "quads"), "ham": ("thigh.L", "hamstrings"), "calf": ("shin.L", "calves")}
bones = np.flatnonzero(BASE[:, 0] < 5)
b, best, mine = BASE[bones], np.full(len(bones), 0.0), np.zeros(len(bones), int)
for name, r_, width, _, lines in layout:
    far, _ = cKDTree(np.concatenate(lines)).query(b, workers=-1)
    score = far - width - 0.006
    best, mine = np.where(score < best, score, best), np.where(score < best, r_, mine)
W = W.copy()
hung = np.where(np.isin(np.repeat([g["kind"] for g in pieces], np.diff(at))[bones], (TOP, BOTTOM) if not MAN else ()), 0.0, 0.75)  # muscles do not show through loose clothes
if True:
    for joint, (bone, *names) in swell.items():
        k = np.isin(mine, [REGIONS.index(x) for x in names]) * np.clip(-best / 0.018, 0, 1) * hung
        k[MIDDLE[bones] | (P[bones, 0] < 0)] = 0
        taken = W[bones, columns.index(bone)] * k
        W[bones, columns.index(bone)] -= taken
        W[bones, columns.index(f"{joint}.L")] += taken
        if bone.endswith(".L"):  # the right half of what is whole
            k = np.isin(mine, [REGIONS.index(x) for x in names]) * np.clip(-best / 0.018, 0, 1) * hung * (P[bones, 0] < 0)
            taken = W[bones, columns.index(bone[:-1] + "R")] * k
            W[bones, columns.index(bone[:-1] + "R")] -= taken
            W[bones, columns.index(f"{joint}.R")] += taken
corner_at = np.round(PLACE * 8192).astype(np.int64)
key = Q.astype(np.int64) << 28 | corner_at[..., 0] << 14 | corner_at[..., 1]
_, first, number = np.unique(key.ravel(), return_index=True, return_inverse=True)
number = number.reshape(Q.shape)
V, uv = Q.ravel()[first], PLACE.reshape(-1, 2)[first]
short = np.linalg.norm(P[Q[:, 1]] - P[Q[:, 3]], axis=1) < np.linalg.norm(P[Q[:, 0]] - P[Q[:, 2]], axis=1)
tri = np.where(short[:, None, None], number[:, [[0, 1, 3], [1, 2, 3]]], number[:, [[0, 1, 2], [0, 2, 3]]]).reshape(-1, 3)
tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])]
co, no = P[V], N[V]
e1, e2 = co[tri[:, 1]] - co[tri[:, 0]], co[tri[:, 2]] - co[tri[:, 0]]
d1, d2 = (uv[tri[:, 1]] - uv[tri[:, 0]]) * [1, -1], (uv[tri[:, 2]] - uv[tri[:, 0]]) * [1, -1]
det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
tu = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * np.where(np.abs(det) < 1e-13, 0, np.sign(det))[:, None]
t3, handed = np.zeros_like(co), np.zeros(len(co))
for a in range(3):
    np.add.at(t3, tri[:, a], tu), np.add.at(handed, tri[:, a], np.sign(det))
t3 -= no * (t3 * no).sum(1, keepdims=True)
lost = np.linalg.norm(t3, axis=1) < 1e-12
t3[lost] = np.cross(no[lost], [0.3, 0.5, 0.8])
t3, handed = unit(t3), np.where(handed >= 0, 1, -1)

body = Skin(poses, WORK / "body.npz")
body.fingers, body.closed, body.opened = (data["fingers"][k] for k in ("fingers", "closed", "opened"))
back_ = np.linalg.inv(body.matrices(poses.rest, None))
moves = np.stack([body.matrices(np.stack([read_joint(r) for r in f["joints"]]), [not o for o in f["open"]]) for m_ in poses.moves.values() for f in m_["frames"][::2]]) @ back_
W /= W.sum(1, keepdims=True)
# Most of hair, shoes and head hang on one joint. The rest is done in small portions, for want of memory.
joint = np.argsort(-W, 1, kind="stable")[:, :4]
weight = np.take_along_axis(W, joint, 1)
many = np.flatnonzero(weight[:, 0] < 0.9999)
for part in np.array_split(many, max(1, len(many) // 5000)):
    joint[part], weight[part] = four(P[part], W[part], (MIDDLE & ~WHOLE)[part], columns, moves)
joint, weight, whole, mid = joint[V], weight[V], WHOLE[V], MIDDLE[V]

# The right side of what is the same on both, in a mirror.
m = np.array([-1.0, 1, 1])
twin = np.flatnonzero(~whole)
number = np.full(len(co), -1)
number[twin] = len(co) + np.arange(len(twin))
mirrored = tri[~whole[tri[:, 0]]]
tri = np.concatenate([tri, number[mirrored][:, ::-1]])
join = lambda a, b: np.concatenate([a, b])
co, no, t3, uv, handed = join(co, co[twin] * m), join(no, no[twin] * m), join(t3, t3[twin] * m), join(uv, uv[twin]), join(handed, -handed[twin])
joint, weight, tail = join(joint, flip[joint[twin]]), join(weight, weight[twin]), join(ALONG[V], ALONG[V][twin])
seen = np.full(len(co), tri.size)
np.minimum.at(seen, tri.ravel(), np.arange(tri.size))
order = np.argsort(seen, kind="stable")[:(seen < tri.size).sum()]
number = np.full(len(co), -1)
number[order] = np.arange(len(order))
tri = number[tri]
co, no, t3, uv, handed, joint, weight, tail = (a[order] for a in (co, no, t3, uv, handed, joint, weight, tail))
assert len(co) < 65536, len(co)


def octa(v):
    v = v / np.maximum(np.abs(v).sum(1, keepdims=True), 1e-9)
    lower, xy = v[:, 2] < 0, v[:, :2].copy()
    xy[lower] = (1 - np.abs(v[lower][:, [1, 0]])) * np.where(v[lower][:, :2] >= 0, 1, -1)
    return np.round(xy * 32767).astype("<i2")


w = np.floor(weight * 255).astype(int)
w[:, 0] += 255 - w.sum(1)
middle = [c for c in poses.names if c[-2:] not in (".L", ".R")]
file = bytearray(b"PLF3" + struct.pack("<HBBI", len(co), len(middle), (len(columns) - len(middle)) // 2, len(tri)))
file += np.round(co * 16000).astype("<i2").tobytes() + octa(no).tobytes() + octa(t3).tobytes() + np.round(np.clip(uv, 0, 1) * 65535).astype("<u2").tobytes()
file += joint.astype("u1").tobytes() + w.astype("u1").tobytes() + (handed > 0).astype("u1").tobytes()
file += b"\0" * (len(file) % 2) + tri.astype("<u2").tobytes()
file += b"\0" * (-len(file) % 4)
for shape in (body.fingers, body.closed, body.opened):
    file += np.concatenate([np.concatenate([f[:3, 0], f[:3, 1], f[:3, 2], f[:3, 3]]) for f in shape]).astype("<f4").tobytes()
(OUT / "figure.bin").write_bytes(file)
np.savez(WORK / f"{who}_view.npz", p=co, n=no, tri=tri, joint=joint, weight=weight, uv=uv, tail=tail, colour=picture.astype("f4"), rough=maps["paint"].astype("u1"), region=maps["region"].astype("u1"), glow=maps["glow"].astype("f4"),
         nx=maps["nx"].astype("f4"), ny=maps["ny"].astype("f4"), **data["fingers"])
print(len(co), "points,", len(tri), "triangles;", {f.name: f"{f.stat().st_size // 1024} KB" for f in sorted(OUT.iterdir())})
