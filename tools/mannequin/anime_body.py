"""The anime figure, step 1: the body. The same skin, bones and charts as the regular figure, with the muscles of a superhero.
Writes work/anime_body.npz: the skin as the app moves it, and the same surface 64 times finer, to paint from."""
import numpy as np
from scipy import sparse
from scipy.spatial import cKDTree

from anime_muscles import CREASES, GROUPS, MUSCLES, VEINS
from mesh import even, finer, finer_uv, neighbours, normals, split
from muscles import REGIONS, lay
from skin import WORK, Poses

poses = Poses()
rest = {n: m for n, m in zip(poses.names, poses.rest)}
d = np.load(WORK / "surface.npz")
columns = list(np.load(WORK / "fit.npz")["columns"])
faces = split((d["corner"], d["total"]))
uvs = np.split(d["uv"], np.cumsum(d["total"])[:-1])
base, weights, middle = d["co"].astype(float), d["weights"], d["middle"]

# ── Mass: the flesh around each bone gets thicker. Sideways, along, to the front. ──
MASS = {"neck": (1.16, 1, 1.12), "clavicle": (1.06, 1, 1.12), "shoulder": (1.24, 1.05, 1.26), "upper": (1.25, 1, 1.28), "elbow": (1.18, 1, 1.18), "fore": (1.26, 1, 1.26), "twist": (1.18, 1, 1.20), "wrist": (1.08, 1, 1.10),
        "hip": (1.06, 1, 1.06), "thigh": (1.14, 1, 1.14), "knee": (1.08, 1, 1.08), "shin": (1.18, 1, 1.20)}
# The trunk, by height: a narrow waist under a wide chest. Sideways and to the front.
TRUNK = np.array([(0.90, 0.95, 1.00), (1.03, 0.84, 1.00), (1.10, 0.82, 1.03), (1.18, 0.92, 1.08), (1.27, 1.10, 1.13), (1.35, 1.15, 1.14), (1.42, 1.08, 1.12), (1.50, 1.00, 1.05)])


def fatten(points):
    total = np.zeros_like(points)
    for i, name in enumerate(columns):
        n = name.split(".")[0]
        if not weights[:, i].any():
            continue
        q = points
        if n in ("pelvis", "abdomen", "chest"):
            q = points * np.stack([np.interp(points[:, 1], TRUNK[:, 0], TRUNK[:, 1]), np.ones(len(points)), np.interp(points[:, 1], TRUNK[:, 0], TRUNK[:, 2])], 1)
        elif n in MASS:
            r, o = rest[name][:3, :3], rest[name][:3, 3]
            q = ((points - o) @ r * MASS[n]) @ r.T + o
        total += q * weights[:, i:i + 1]
    return total


heavy = fatten(base)
heavy[middle, 0] = 0

# ── The same surface, finer: [p0] as it was, where the muscles are drawn, and [p1] with the mass ──
f, u, p0, p1, mid, levels, up_all = faces, uvs, base, heavy, middle, [], sparse.identity(len(base))
for _ in range(3):
    quads, up, then = finer(f, len(p0), mid)
    u = finer_uv(f, u)
    p0, p1, mid, up_all = up @ p0, up @ p1, then, up @ up_all
    p0[mid, 0] = p1[mid, 0] = 0
    levels.append((quads, mid))
    f = quads
half, half_mid = levels[1]
N = len(half_mid)  # points of the level before; they keep their numbers
near_half = neighbours(half, N)

# ── Which muscle is where ──
layout = lay([(name, region, width, 0, lines) for name, region, width, _, _, lines in MUSCLES])
names = [m[0] for m in MUSCLES]


def dots(lines, step=0.002):
    out, along = [], []
    for line in lines:
        s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        t = np.arange(0, s[-1], step)
        out.append(np.stack([np.interp(t, s, line[:, a]) for a in range(3)], 1)), along.append(np.minimum(t, s[-1] - t))
    return np.concatenate(out), np.concatenate(along)


scores = np.full((len(names), N), 0.05, "f4")
for m, (name, region, width, _, lines) in enumerate(layout):
    tree = cKDTree(dots(lines)[0])
    close = np.flatnonzero(((p0[:N] > tree.mins - 0.05) & (p0[:N] < tree.maxes + 0.05)).all(1))
    scores[m, close] = np.minimum(tree.query(p0[close], distance_upper_bound=0.05, workers=-1)[0], 0.05) - width
nobody = np.full((1, N), 0.022, "f4")  # further than this from every muscle there is only skin
scores = even(np.concatenate([scores, nobody]).T, near_half, 8)
# On the trunk the borders are long, calm lines.
limb = np.clip(((up_all @ d["arm"])[:N] - 0.05) / 0.3, 0, 1)[:, None]
limb = np.maximum(limb, p0[:N, 1:2] < 0.9)
calm = even(scores, near_half, 30)
scores = (scores * limb + calm * (1 - limb)).astype("f4")
who_half = scores.argmin(1)


def border(label):
    """A tree of points along the lines where one area ends and the next begins; the middle line counts as an end."""
    a, b = half.ravel(), np.roll(half, -1, 1).ravel()
    la, lb = who_half[a], who_half[b]
    cut = (label[la] != label[lb]).reshape(-1, 4)
    x, y = scores[a, lb] - scores[a, la], scores[b, la] - scores[b, lb]
    t = (x / np.maximum(x + y, 1e-9))[:, None]
    at = (p0[a] * (1 - t) + p0[b] * t).reshape(-1, 4, 3)
    crossed = cut.any(1)
    at, cut = at[crossed], cut[crossed]
    centre = (at * cut[..., None]).sum(1) / cut.sum(1)[:, None]
    # From where the line enters a face to where it leaves, through the middle of it.
    line = [(centre[:, None] * (1 - k) + at * k)[cut] for k in (0.2, 0.4, 0.6, 0.8, 1.0)]
    end = half_mid & np.array([n != "side of the neck" for n in names] + [False])[who_half]
    a, b = a[(end[a] & end[b]) & (a < b)], b[(end[a] & end[b]) & (a < b)]
    return cKDTree(np.concatenate([centre, *line, *[p0[a] * (1 - k) + p0[b] * k for k in (0, 0.25, 0.5, 0.75, 1)]]))


up3 = finer(half, N, half_mid)[1]
who = (up3 @ scores).argmin(1)
grouped = [m[4] for m in MUSCLES]
order = sorted(GROUPS)
label = np.array([1000 + order.index(g) if g else i for i, g in enumerate(grouped)] + [-1])
own = border(np.arange(len(names) + 1)).query(p0, workers=-1)[0]
wide = border(label).query(p0, workers=-1)[0]
inside = who < len(names)


def balloon(x):
    return np.sqrt(1 - (1 - np.clip(x, 0, 1)) ** 2)


pair = lambda values, i: np.array([v[i] for v in values]) / 1000
mine, group = [m[3] for m in MUSCLES] + [(0, 10)], [GROUPS[g] if g else (0, 10) for g in grouped] + [(0, 10)]
high = pair(mine, 0)[who] * balloon(own / pair(mine, 1)[who]) + pair(group, 0)[who] * balloon(wide / pair(group, 1)[who])
around = neighbours(quads, len(p0))
high = even(high, around, 3)
groove = np.exp(-(own / 0.0026) ** 1.5) * inside
high -= 0.0010 * groove


def lines(kinds, sign):
    """Creases or veins, thinner towards their ends."""
    out = np.zeros(len(p0))
    for (_, _, width, depth, laid) in lay([(name, "none", w, h, l) for name, w, h, l in kinds]):
        at, end = dots(laid, 0.001)
        tree = cKDTree(at)
        close = np.flatnonzero(((p0 > tree.mins - 0.015) & (p0 < tree.maxes + 0.015)).all(1))
        far, k = tree.query(p0[close], distance_upper_bound=0.015, workers=-1)
        got = np.isfinite(far)
        taper = np.clip(end[k[got]] / 0.016, 0, 1) ** 0.7
        out[close[got]] = np.maximum(out[close[got]], np.exp(-(far[got] / width) ** 2 / np.maximum(taper, 0.05)) * depth * taper)
    return sign * out


crease, vein = lines(CREASES, 1), lines(VEINS, 1)
high += (vein - crease) * inside

way = normals(p1, quads, mid)
way = even(way, around, 30)
way[mid, 0] = 0
way /= np.linalg.norm(way, axis=1, keepdims=True)
p = p1 + way * high[:, None]
p[mid, 0] = 0
region = np.array([REGIONS.index(m[1]) for m in MUSCLES] + [0])[who]
fine_normal = normals(p, quads, mid)[quads].mean(1)
fine_normal /= np.linalg.norm(fine_normal, axis=1, keepdims=True)
cut = np.maximum(groove, crease / 0.0017)
np.savez(WORK / "anime_body.npz", fine_uv=u.mean(1).astype("f4"), fine_normal=fine_normal.astype("f4"), fine_who=who[quads[:, 0]].astype("u1"), fine_own=own[quads].mean(1).astype("f4"),
         fine_cut=cut[quads].mean(1).astype("f4"), fine_vein=vein[quads].mean(1).astype("f4"), p=p.astype("f4"), p0=p0.astype("f4"), quads=quads, half=half, mid=mid, who=who.astype("u1"), region=region.astype("u1"), own=own.astype("f4"), groove=cut.astype("f4"), vein=vein.astype("f4"))
print(len(p0), "points;", "widest at the chest", p[(np.abs(p0[:, 1] - 1.33) < 0.004) & (p0[:, 0] < 0.2)][:, 0].max().round(3), "waist", p[(np.abs(p0[:, 1] - 1.10) < 0.004) & (p0[:, 0] < 0.2)][:, 0].max().round(3))
