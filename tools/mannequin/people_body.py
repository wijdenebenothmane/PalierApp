"""The man and the woman, step 3: python people_body.py man|woman. Dresses the fitted body as in the drawing: he wears a white T-shirt, navy shorts,
socks and white trainers; she wears a cropped oversized hoodie, loose joggers and white trainers. Hair comes from people_hair.py.
Writes work/<who>_pieces.pickle: every piece with its points, faces, places on its own flat pattern and weights on the joints of the app."""
import hashlib
import os
import pickle
import subprocess
import sys

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

from mesh import even, finer, finer_uv, neighbours, normals, split
from skin import HERE, WORK, poses_of, turn, unit

BLENDER = os.environ.get("BLENDER", "blender")

# What a piece is made of. people_paint.py colours it.
SKIN, FACE, EYE, SOCK, TOP, BOTTOM, HOOD, SHOE, SOLE, HAIR, LOCK, MARK, METAL = range(13)

WHO = next((a for a in sys.argv[1:] if a in ("man", "woman")), "")
poses = poses_of(WHO)
rest = dict(zip(poses.names, poses.rest))
columns = [str(c) for c in np.load(WORK / "fit.npz")["columns"]]
flip = np.array([columns.index(c[:-1] + ("R" if c[-1] == "L" else "L")) if c[-2:] in (".L", ".R") else i for i, c in enumerate(columns)])
SHOULDER, ELBOW, WRIST, HIP, KNEE, ANKLE = (rest[n][:3, 3] for n in ("upper.L", "fore.L", "hand.L", "thigh.L", "shin.L", "foot.L"))


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def piece(kind, p, quads, uv, weights, base=None, middle=None, size=1.0, whole=False, **more):
    """[uv]: per corner. [base]: where the point lies on the bare body, to know the muscle under it. [size]: how much room it gets on the picture.
    [whole]: not mirrored by people_paint.py, for it is both halves already."""
    return dict(kind=kind, p=np.asarray(p, float), quads=np.asarray(quads), uv=np.asarray(uv, float), weights=np.asarray(weights, float), base=base,
                middle=np.zeros(len(p), bool) if middle is None else middle, size=size, whole=whole, **more)


def cut(piece_, faces):
    """Only these faces, and the points they use."""
    q = piece_["quads"][faces]
    ids = np.unique(q)
    number = np.full(len(piece_["p"]), -1)
    number[ids] = np.arange(len(ids))
    out = {k: v[ids] if isinstance(v, np.ndarray) and len(v) == len(number) and k not in ("quads", "uv") else v for k, v in piece_.items()}
    out["quads"], out["uv"] = number[q], piece_["uv"][faces]
    return out


class Body:
    """The left half, as sculpted ([p0], for head and hands) and cut once more ([p1])."""

    def __init__(self, who):
        d, m = dict(np.load(WORK / f"{who}_fit.npz")), dict(np.load(WORK / f"{who}_model.npz"))
        old, male = dict(np.load(WORK / "fit.npz")), dict(np.load(WORK / "male.npz"))
        self.d, self.m = d, m
        self.faces, self.uvs = split((d["corner"], d["total"])), np.split(d["uv"], np.cumsum(d["total"])[:-1])
        self.p0, self.w0, self.mid0, self.model0 = d["co"].astype(float), d["weights"], d["middle"], d["sculpt"].astype(float)
        n = len(self.p0)
        self.quads, up, self.mid1 = finer(self.faces, n, d["middle"])
        self.up = up
        self.uv1 = finer_uv(self.faces, self.uvs)
        self.owner = np.repeat(np.arange(len(self.faces)), [len(f) for f in self.faces])
        self.w1 = up @ self.w0
        self.model1, self.p1 = self._once(d, m["once"], m["once_corner"], up)
        # The regular figure has the same points: that is where the muscles are drawn.
        _, self.base1 = self._once(old, np.load(WORK / "once.npy"), male["corner1"], up)
        self.base0 = old["co"].astype(float)
        self.tile = np.array([(int(u[:, 0].mean()), int(u[:, 1].mean())) for u in self.uvs])

    def _once(self, d, once, corner1, up):
        """The points of the finer sculpture, in the order of [finer]: first the old ones, then those of the edges, then of the faces."""
        n, used = len(d["co"]), d["used"]
        q = corner1.reshape(-1, 4)
        old = (q < 10582).argmax(1)
        r = np.arange(len(q))
        centre, sides = q[r, (old + 2) % 4], np.stack([q[r, (old + 1) % 4], q[r, (old + 3) % 4]], 1)
        # Each new point on an edge has two old neighbours.
        e = np.concatenate([np.stack([sides[:, k], q[r, old]], 1) for k in (0, 1)])
        e = e[np.lexsort((e[:, 1], e[:, 0]))]
        lo, hi = np.full(q.max() + 1, 1 << 30), np.zeros(q.max() + 1, int)
        np.minimum.at(lo, e[:, 0], e[:, 1]), np.maximum.at(hi, e[:, 0], e[:, 1])
        edge = {(a, b): i for i, (a, b) in enumerate(zip(lo, hi)) if a < b}
        middle_of = {}
        for c, v in zip(centre, q[r, old]):
            middle_of.setdefault(c, []).append(v)
        middle_of = {tuple(sorted(v)): c for c, v in middle_of.items()}
        a = np.concatenate(self.faces)
        first = np.concatenate([[0], np.cumsum([len(f) for f in self.faces])[:-1]])
        following = np.arange(len(a)) + 1
        following[first + np.array([len(f) for f in self.faces]) - 1] = first
        b = a[following]
        key = np.unique(np.minimum(a, b).astype(np.int64) * n + np.maximum(a, b))
        ids = [edge[tuple(sorted((used[k // n], used[k % n])))] for k in key] + [middle_of[tuple(sorted(used[f]))] for f in self.faces]
        model = np.concatenate([d["sculpt"], turn(once)[ids]]).astype(float)
        bones = up @ d["bone_weights"]
        bones /= bones.sum(1, keepdims=True)
        moves = np.einsum("nb,bij->nij", bones, d["bone_moves"])
        p = np.einsum("nij,nj->ni", moves[:, :3, :3], model) + moves[:, :3, 3]
        p[self.mid1, 0] = 0
        return model, p


def limb(p, a, b, c):
    """Along a bent line of two bones: how far (0 at the first joint, 1 at the second, 2 at the third), the way out from it, and how far out."""
    best = None
    for k, (s, e) in enumerate(((a, b), (b, c))):
        t = (p - s) @ (e - s) / ((e - s) @ (e - s))
        held = np.clip(t, 0 if k else -1, 1 if k == 0 else 2)
        off = p - (s + held[:, None] * (e - s))
        far = np.linalg.norm(off, axis=1)
        if best is None:
            best = [k + held, off, far]
        else:
            closer = far < best[2]
            best = [np.where(closer, k + held, best[0]), np.where(closer[:, None], off, best[1]), np.where(closer, far, best[2])]
    return best[0], best[1] / np.maximum(best[2], 1e-9)[:, None], best[2]


def arm_share(w):
    return w[:, [i for i, c in enumerate(columns) if c.endswith(".L") and c.split(".")[0] in ("upper", "elbow", "fore", "twist", "wrist", "hand") or c[:-3] in ("thumb", "index", "middle", "ring", "little")]].sum(1) + 0.5 * w[:, columns.index("shoulder.L")]


def fatten(p, w, limbs, trunk):
    """More or less flesh around each bone; the trunk by height (height, sideways, to the front, and how far all of it moves to the front)."""
    out = np.zeros_like(p)
    for i, name in enumerate(columns):
        n = name.split(".")[0]
        if not w[:, i].any():
            continue
        q = p
        if n in ("pelvis", "abdomen", "chest"):
            q = p * np.stack([np.interp(p[:, 1], *trunk[:, :2].T), np.ones(len(p)), np.interp(p[:, 1], trunk[:, 0], trunk[:, 2])], 1)
            q[:, 2] += np.interp(p[:, 1], trunk[:, 0], trunk[:, 3]) if trunk.shape[1] > 3 else 0
        elif n in limbs:
            r, o = rest[name][:3, :3], rest[name][:3, 3]
            q = ((p - o) @ r * limbs[n]) @ r.T + o
        out += q * w[:, i:i + 1]
    return out


# ── Clothes: the skin under them, pulled smooth, let out, and cut off straight ──

class Plane:
    """A straight edge of the cloth. The cloth is where [way] points. [only]: the points of the body it means; a sleeve does not cut the trunk."""

    def __init__(self, at, way, only=None):
        self.at, self.away, self.only = np.asarray(at, float), unit(way), only

    def __call__(self, p):
        return (p - self.at) @ self.away

    def way(self, p):
        return np.tile(self.away, (len(p), 1))


class Neckline(Plane):
    """The round edge at the neck: an oval seen from above, [wide] to each side and [deep] to the front and the back; lower in front."""

    def __init__(self, high, slope, wide, deep, only=None, back=0.0):
        self.high, self.slope, self.wide, self.deep, self.only, self.back = high, slope, wide, deep, only, back

    def _flat(self, p):
        return np.stack([p[:, 0] / self.wide, np.zeros(len(p)), p[:, 2] / self.deep], 1)

    def __call__(self, p):
        return 0.6 * (np.linalg.norm(self._flat(p), axis=1) - 1) * self.wide + 0.8 * (self.high - self.slope * p[:, 2] + self.back * np.maximum(-0.01 - p[:, 2], 0) - p[:, 1])

    def way(self, p):
        return unit(0.6 * unit(self._flat(p) + 1e-9) - [0, 0.8, 0.8 * self.slope])


def garment(kind, body, p, planes, allowed, loosen, rounds=(30, 0.5), depth=0.012, clear=0.004, size=1.0, reach=0.05, lid=None, fall=None, calm=None, **more):
    """[loosen] gets the smooth cloth and its normals and returns it as it hangs. [fall] then lets it drop on the body: given the cloth, it says what
    [fallen] needs. The two sides then fold differently, and the piece is a whole one."""
    centre, big = p[body.quads].mean(1), len(p)
    whose = [np.ones(big, bool) if h.only is None else h.only for h in planes]
    inside = np.min([np.where(m[body.quads].mean(1) >= 0.5, h(centre), 9.0) for h, m in zip(planes, whose)], 0) > 0
    g = cut(piece(kind, p, body.quads, body.uv1, body.w1, body.base1, body.mid1, size, ids=np.arange(big), **more), inside & allowed[body.quads].all(1))
    whose = [m[g["ids"]] for m in whose]
    q, cp, mid = g["quads"], g["p"].copy(), g["middle"]
    around = neighbours(q, len(cp))
    e = np.concatenate([np.stack([q[:, k], q[:, (k + 1) % 4]], 1) for k in range(4)])
    there = set(map(tuple, e.tolist()))
    rim = np.array([(a, b) for a, b in there if (b, a) not in there and not (mid[a] and mid[b])])
    border = np.zeros(len(cp), bool)
    border[rim.ravel()] = True

    def straight(cp):
        f = np.stack([np.where(m, h(cp), 9.0) for h, m in zip(planes, whose)])
        which = np.abs(f).argmin(0)
        for k, h in enumerate(planes):
            on = border & (which == k) & (np.abs(f[k]) < reach)
            cp[on] -= f[k][on, None] * h.way(cp[on])
            near = ~border & (f[k] < 0.004)
            cp[near] += np.minimum(0.004 - f[k][near], 0.012)[:, None] * h.way(cp[near])
        cp[mid, 0] = 0
        return cp

    def relaxed(cp, times, amount):
        hold = np.where(border, 0.25, 1.0)[:, None] * amount
        for _ in range(times):
            new = around @ cp
            new[mid, 0] = 0
            cp = cp + (new - cp) * hold
        return cp

    # Drawn tight like a skin of rubber: it spans what is hollow and lies on what is round, never inside the body.
    skin, out = g["p"], normals(g["p"], q, mid)

    def clear_of(cp):
        return cp + out * np.maximum(clear - ((cp - skin) * out).sum(1), 0)[:, None]

    cp = straight(cp)
    for _ in range(rounds[0]):
        cp = clear_of(relaxed(cp, 1, rounds[1]))
    cp = straight(cp)
    cp = loosen(cp, normals(cp, q, mid), g)
    if calm:  # where trunk and sleeves meet
        k = calm(cp)[:, None] * 0.5
        for _ in range(60):
            new = around @ cp
            new[mid, 0] = 0
            cp = clear_of(cp + (new - cp) * k * ~border[:, None])
    for _ in range(4):
        cp = straight(clear_of(relaxed(cp, 1, 0.4)))
    side = np.ones((len(cp), 1))
    if fall:
        q, cp, mid, side = whole(g, cp)
        g["flat"], whose = cp.copy(), [np.concatenate([m, m]) for m in whose]
        around = neighbours(q, len(cp))
        rim = np.concatenate([rim, np.where(g["twin"][rim] >= 0, g["twin"][rim], rim)[:, ::-1]])
        cp = fallen(cp, q, body, p, **fall(cp * np.where(side < 0, [-1.0, 1, 1], 1), side))
        if calm:
            k = calm(g["flat"] * np.where(side < 0, [-1.0, 1, 1], 1))[:, None] * 0.5
            k[np.unique(rim)] = 0
            for _ in range(25):
                cp = cp + (around @ cp - cp) * k
    flat = g.get("flat", cp)
    beside = np.where(side < 0, [-1.0, 1, 1], 1)
    distance, outwards = lambda h, i: h(flat[i] * beside[i]), lambda h, i: h.way(flat[i] * beside[i]) * beside[i]
    cn = normals(cp, q, mid)
    # The edge turns inwards, so that the cloth looks thick.
    ids = np.unique(rim)
    f = np.stack([np.where(m[ids], np.abs(distance(h, ids)), 9.0) for h, m in zip(planes, whose)])
    way = np.stack([outwards(h, ids) for h in planes])[f.argmin(0), np.arange(len(ids))]
    into = unit(cn[ids] - way * (cn[ids] * way).sum(1, keepdims=True) + 1e-9)
    n = len(cp)
    turned, again = np.full(n, -1), np.full(n, -1)
    turned[ids], again[ids] = n + np.arange(len(ids)), n + len(ids) + np.arange(len(ids))  # the inside has points of its own, for a sharp edge
    inner = cp[ids] - into * depth + way * 0.004
    inner[mid[ids], 0] = 0
    a, b = rim.T
    # The place of an edge on the pattern is that of the face it belongs to: in the middle, left and right have their own.
    owner = {(i, j): (f, k) for k in range(4) for f, (i, j) in enumerate(zip(q[:, k].tolist(), q[:, (k + 1) % 4].tolist()))}
    f_, k_ = np.array([owner[e] for e in map(tuple, rim.tolist())]).T
    from_, to_ = g["uv"][f_, k_], g["uv"][f_, (k_ + 1) % 4]
    g["quads"] = np.concatenate([q, np.stack([again[b], again[a], turned[a], turned[b]], 1)])
    g["uv"] = np.concatenate([g["uv"], np.stack([to_, from_, from_, to_], 1)])
    w = even(g["weights"], around, 6)
    if kind == BOTTOM:  # between the legs the cloth belongs to both
        k = 0.5 * (ease(0.030, 0.0, np.abs(flat[:, 0])) * ease(*((0.825, 0.850) if fall else (0.785, 0.805)), flat[:, 1]))[:, None]
        w = w * (1 - k) + w[:, flip] * k
    for k, v in dict(p=np.concatenate([cp, inner, cp[ids]]), weights=np.concatenate([w, w[ids], w[ids]]), base=np.concatenate([g["base"], g["base"][ids], g["base"][ids]]), middle=np.concatenate([mid, mid[ids], mid[ids]])).items():
        g[k] = v
    if fall:
        g["flat"] = np.concatenate([flat, flat[ids], flat[ids]])
    every = np.arange(n)
    g["hem"] = np.concatenate([np.min([np.where(m, np.abs(distance(h, every)), 9.0) for h, m in zip(planes, whose)], 0), np.zeros(2 * len(ids))])
    if lid:  # an opening through which one would see that the cloth has no inside: closed further in, up to the skin
        plane, lift, start, along = lid
        deep = np.flatnonzero(f.argmin(0) == plane)
        q0 = inner[deep] + way[deep] * lift
        axis = start + ((q0 - start) @ along)[:, None] * along
        q0 = axis + (q0 - axis) * 0.7
        q0[mid[ids[deep]], 0] = 0
        last = np.full(n, -1)
        last[ids[deep]] = len(g["p"]) + np.arange(len(deep))
        e = (last[a] >= 0) & (last[b] >= 0)
        g["quads"] = np.concatenate([g["quads"], np.stack([turned[b], turned[a], last[a], last[b]], 1)[e]])
        g["uv"] = np.concatenate([g["uv"], np.stack([to_, from_, from_, to_], 1)[e]])
        for k, v in dict(p=q0, weights=w[ids[deep]], base=g["base"][ids[deep]], middle=mid[ids[deep]], hem=np.zeros(len(deep)), flat=flat[ids[deep]]).items():
            if k in g:
                g[k] = np.concatenate([g[k], v])
    for k in ("ids", "twin"):
        g.pop(k, None)
    return g


def whole(g, cp):
    """Joins a half piece with its mirror image. Returns its faces, its points, which of them are in the middle (none any more) and which side each is on."""
    n, mid, m = len(cp), g["middle"], np.array([-1.0, 1, 1])
    other = np.arange(n) + n
    other[mid] = np.flatnonzero(mid)
    q, uv = g["quads"], g["uv"]
    g.update(quads=np.concatenate([q, other[q][:, ::-1]]), uv=np.concatenate([uv, (uv * [-1, 1])[:, ::-1]]), weights=np.concatenate([g["weights"], g["weights"][:, flip]]),
             base=np.concatenate([g["base"]] * 2), middle=np.zeros(2 * n, bool), whole=True, twin=np.concatenate([other, np.full(n, -1)]))
    return g["quads"], np.concatenate([cp, cp * m]), g["middle"], np.repeat([1.0, -1.0], n)[:, None]


def fallen(cp, quads, body, skin, rest, pin, stiff=12, bend=0.6, hold=1.0, frames=45):
    """The cloth after it has dropped onto the skin, see people_cloth.py. Kept until something changes."""
    n = len(skin)
    other = np.arange(n) + n
    other[body.mid1] = np.flatnonzero(body.mid1)
    job = dict(p=cp, quads=quads, rest=rest, pin=pin, body=np.concatenate([skin, skin * [-1, 1, 1]]), body_quads=np.concatenate([body.quads, other[body.quads][:, ::-1]]), stiff=stiff, bend=bend, hold=hold, frames=frames)
    name = hashlib.md5(b"".join(np.ascontiguousarray(np.asarray(v, float)).tobytes() for v in job.values()) + (HERE / "people_cloth.py").read_bytes()).hexdigest()[:12]
    out = WORK / f"fallen-{name}.npy"
    if not out.exists():
        np.savez(WORK / f"cloth-{name}.npz", **job)
        done = subprocess.run([BLENDER, "-b", "-t", "4", "--factory-startup", "-P", str(HERE / "people_cloth.py"), "--", str(WORK / f"cloth-{name}.npz"), str(out)], capture_output=True, text=True, errors="replace")
        (WORK / f"cloth-{name}.npz").unlink()
        if not out.exists():
            raise SystemExit(done.stdout[-1500:] + done.stderr[-1500:])
    return np.load(out).astype(float)


def trunk_shape(p, w, room, slope, top=1.31, bottom=0.80, angles=72, below=0.0):
    """How far out the cloth of a top hangs, by height and angle: over the body with [room], and from what sticks out above straight down,
    coming back in by [slope]."""
    some = arm_share(w) < 0.35
    q = np.concatenate([p[some], p[some] * [-1, 1, 1]])
    heights = np.arange(bottom, top + 0.12, 0.01)
    angle, r = np.arctan2(q[:, 0], q[:, 2] + 0.005), np.hypot(q[:, 0], q[:, 2] + 0.005)
    table = np.full((len(heights), angles), np.nan)
    i, j = np.round((q[:, 1] - bottom) / 0.01).astype(int), np.round((angle / (2 * np.pi) % 1) * angles).astype(int) % angles
    ok = (i >= 0) & (i < len(heights))
    flat = np.full(table.size, -1.0)
    np.maximum.at(flat, i[ok] * angles + j[ok], r[ok])
    table = np.where(flat < 0, np.nan, flat).reshape(table.shape)
    lost = np.isnan(table)
    _, (a, b) = ndimage.distance_transform_edt(np.tile(lost, 3), return_indices=True)
    table = np.tile(table, 3)[a, b][:, angles:2 * angles] + room + below * ease(1.04, 0.99, heights)[:, None]  # over the waist of what is under it
    table = ndimage.gaussian_filter(table, (1, 1.5), mode=("nearest", "wrap"))
    start = int((top - bottom) / 0.01)
    for k in range(start, -1, -1):
        table[k] = np.maximum(table[k], table[k + 1] - slope * 0.01)
    table = ndimage.gaussian_filter(table, (1.5, 2), mode=("nearest", "wrap"))

    def radius(q):
        a = np.arctan2(q[:, 0], q[:, 2] + 0.005) / (2 * np.pi) % 1 * angles
        return ndimage.map_coordinates(np.concatenate([table, table[:, :1]], 1), [(q[:, 1] - bottom) / 0.01, a], order=1, mode="nearest")
    return radius


def under(low, high, hem):
    """What is worn under the edge of [high] ends inside it."""
    q = high["p"][(high["p"][:, 1] < hem + 0.012) & (high["p"][:, 0] < 0.24)]
    angle, r = np.arctan2(q[:, 0], q[:, 2] + 0.005), np.hypot(q[:, 0], q[:, 2] + 0.005)
    bins = np.linspace(0, np.pi, 37)
    out = np.array([np.min(r[np.abs(angle - a) < 0.12]) for a in bins]) - 0.0075
    p = low["p"].copy()
    far = np.hypot(p[:, 0], p[:, 2] + 0.005)
    most = np.interp(np.arctan2(p[:, 0], p[:, 2] + 0.005), bins, ndimage.gaussian_filter1d(out, 1, mode="nearest")) + 0.045 * ease(hem - 0.006, hem - 0.075, p[:, 1])
    k = np.where(p[:, 1] > hem - 0.075, np.minimum(1, most / np.maximum(far, 1e-6)), 1)
    p[:, 0], p[:, 2] = p[:, 0] * k, (p[:, 2] + 0.005) * k - 0.005
    return dict(low, p=p)


def plain_front(p):
    """The body as the cloth of trousers sees it: nothing bulges in front between the legs, which part a little higher."""
    out = p.copy()
    out[:, 1] += 0.046 * ease(0.050, 0.0, p[:, 0]) * ease(0.79, 0.826, p[:, 1]) * ease(0.96, 0.86, p[:, 1])
    k = ease(0.095, 0.055, p[:, 0]) * (p[:, 2] > 0) * ease(0.74, 0.78, p[:, 1]) * ease(0.965, 0.945, p[:, 1])
    out[:, 2] += np.minimum(np.interp(p[:, 1], [0.76, 0.80, 0.86, 0.95], [0.050, 0.078, 0.108, 0.135]) - p[:, 2], 0) * k
    return out


class Loft:
    """A tube of cloth as measured in the drawing, cut level: by height, its middle (sideways, to the front) and how far it reaches to the outer side,
    the inner side, the front and the back. [square]: 2 is an oval, more is boxier."""

    def __init__(self, rows, square=2.3):
        self.rows, self.square = np.array(sorted(rows), float), square

    def __call__(self, p):
        h, *v = self.rows.T
        cx, cz, outer, inner, front, back = (np.interp(p[:, 1], h, c) for c in v)
        off = p[:, [0, 2]] - np.stack([cx, cz], 1)
        way = off / np.maximum(np.linalg.norm(off, axis=1), 1e-6)[:, None]
        wide, deep = np.where(way[:, 0] > 0, outer, inner), np.where(way[:, 1] > 0, front, back)
        r = ((np.abs(way[:, 0]) / wide) ** self.square + (np.abs(way[:, 1]) / deep) ** self.square) ** (-1 / self.square)
        out = p.copy()
        out[:, 0], out[:, 2] = cx + way[:, 0] * r, cz + way[:, 1] * r
        return out


def hang(cp, radius, k):
    """Moves points of the trunk out to [radius], as far as [k] says."""
    r = np.hypot(cp[:, 0], cp[:, 2] + 0.005)
    s = 1 + (radius(cp) / np.maximum(r, 1e-6) - 1) * k
    out = cp.copy()
    out[:, 0], out[:, 2] = cp[:, 0] * s, (cp[:, 2] + 0.005) * s - 0.005
    return out


# ── Trainers: rings from the sole up to the collar, in the space of the foot ──

def trainers(wide=1.0, sole=1.0):
    AROUND, UP = 44, 12
    ground = -rest["foot.L"][1, 3]
    a = 2 * np.pi * np.arange(AROUND) / AROUND  # from the heel, over the outer side, to the toes and back
    z = 0.0655 - 0.1520 * np.cos(a)
    s = np.clip((z + 0.0865) / 0.304, 0, 1)
    outer = 0.040 + 0.021 * np.sin(np.pi * np.clip(s * 1.05 - 0.10, 0, 1) ** 1.25)
    inner = 0.038 + 0.016 * np.sin(np.pi * np.clip(s * 1.02, 0, 1) ** 2.1) - 0.004 * np.exp(-((s - 0.42) / 0.14) ** 2)
    x = np.sign(np.sin(a)) * np.where(np.sin(a) >= 0, outer, inner) * wide * np.abs(np.sin(a)) ** 0.62
    ahead, behind = np.clip(-np.cos(a), 0, 1), np.clip(np.cos(a), 0, 1)
    middle = np.array([0.003, 0.0655])
    under = 0.024 * np.clip((s - 0.70) / 0.30, 0, 1) ** 1.7 + 0.008 * np.clip((0.13 - s) / 0.13, 0, 1) ** 1.6
    rim = np.interp(s, [0, 0.12, 0.35, 0.55, 0.78, 0.92, 1], [0.058, 0.054, 0.043, 0.036, 0.035, 0.041, 0.050]) * sole
    rings, kinds = [], []

    def ring(inset, high, kind):
        rings.append(np.stack([(x - middle[0]) * (1 - inset / 0.05) + middle[0], ground + high, (z - middle[1]) * (1 - inset / 0.15) + middle[1]], 1)), kinds.append(kind)

    for inset, share in ((0.0070, 0), (0.0020, 0.05), (-0.0008, 0.22), (-0.0022, 0.45), (-0.0016, 0.72), (-0.0008, 0.93), (0.0012, 1.0)):
        ring(inset, under + (rim - under) * share, SOLE)
    ring(0.0052, rim + 0.0004, SHOE)
    base = rings[-1]
    lift = (sole - 1) * 0.045
    collar = np.stack([0.0495 * np.sin(a) * wide ** 0.5, ground + lift + 0.117 + 0.030 * behind ** 2.2 + 0.034 * ahead ** 1.5, -0.016 - 0.0650 * np.cos(a)], 1)
    one = base * [1.02, 1, 1] + np.stack([0 * a, 0.026 + 0.016 * ahead, -0.004 * behind], 1)
    two = np.stack([collar[:, 0] * 1.10, collar[:, 1] - 0.032 - 0.018 * ahead, collar[:, 2] + 0.076 * ahead ** 2 + 0.004 * behind], 1)
    surface = lambda v: base * (1 - v) ** 3 + one * 3 * (1 - v) ** 2 * v + two * 3 * (1 - v) * v * v + collar * v ** 3
    for v in np.linspace(0, 1, UP + 1)[1:]:
        # The collar is padded.
        r = surface(v)
        r[:, [0, 2]] = (r[:, [0, 2]] - [0, -0.016]) * (1 + 0.045 * np.exp(-((v - 0.90) / 0.07) ** 2) * (1 - 0.7 * ahead))[:, None] + [0, -0.016]
        rings.append(r), kinds.append(SHOE)
    for inset, down in ((0.93, -0.003), (0.86, 0.003), (0.84, 0.030)):
        rings.append((collar - [0, 0, -0.016]) * [inset, 1, inset] + [0, -down, -0.016]), kinds.append(SHOE)
    p = np.concatenate(rings)
    climb = np.cumsum([0] + [np.linalg.norm(b - a, axis=1).mean() for a, b in zip(rings, rings[1:])])
    quads, uv, kind, spot = [], [], [], []
    for r in range(len(rings) - 1):
        for i in range(AROUND):
            k = (i + 1) % AROUND
            quads.append([(r + 1) * AROUND + i, (r + 1) * AROUND + k, r * AROUND + k, r * AROUND + i])
            uv.append([[i / AROUND * 0.66, climb[r + 1]], [(i + 1) / AROUND * 0.66, climb[r + 1]], [(i + 1) / AROUND * 0.66, climb[r]], [i / AROUND * 0.66, climb[r]]])
            spot.append([[i / AROUND, r + 1], [(i + 1) / AROUND, r + 1], [(i + 1) / AROUND, r], [i / AROUND, r]])
            kind.append(SOLE if kinds[r + 1] == SOLE else SHOE)
    for i in range(AROUND // 2):  # under the sole
        quads.append([i, i + 1, (AROUND - i - 1) % AROUND, (AROUND - i) % AROUND])
        uv.append([[0, 0], [0.66 / AROUND, 0], [0.66 / AROUND, climb[1]], [0, climb[1]]]), spot.append([[0, 0]] * 4), kind.append(SOLE)

    def add(points, faces, places, plain):
        nonlocal p
        quads.extend((np.asarray(faces) + len(p)).tolist()), uv.extend(places), spot.extend([[[-1, plain]] * 4] * len(faces)), kind.extend([SHOE] * len(faces))
        p = np.concatenate([p, points])

    # The tongue: a soft plate that leans on the shin.
    path = np.array([(0.128, 0.076, 0.022, 0.004), (0.142, 0.062, 0.025, 0.0055), (0.156, 0.053, 0.0265, 0.0060), (0.168, 0.049, 0.0255, 0.0062), (0.176, 0.0475, 0.0215, 0.0052), (0.1805, 0.047, 0.013, 0.003), (0.1812, 0.047, 0.006, 0.0014)])
    round_, K = np.arange(12) / 12 * 2 * np.pi, 12
    plate = np.concatenate([np.stack([np.cos(round_) * w + 0.002, np.full(K, ground + lift + h) - 0.006 * np.cos(round_) ** 2 * (h > 0.16), d + np.sin(round_) * t - 5.0 * (np.cos(round_) * w) ** 2], 1) for h, d, w, t in path])
    faces = np.array([[r * K + i, (r + 1) * K + i, (r + 1) * K + (i + 1) % K, r * K + (i + 1) % K] for r in range(len(path) - 1) for i in range(K)])
    add(plate, faces, [[[i / K * 0.11, 0.30 + r * 0.01], [i / K * 0.11, 0.31 + r * 0.01], [(i + 1) / K * 0.11, 0.31 + r * 0.01], [(i + 1) / K * 0.11, 0.30 + r * 0.01]] for r in range(len(path) - 1) for i in range(K)], 1)

    # Laces: cords over the instep, a little askew.
    for n, v in enumerate(np.linspace(0.50, 0.93, 6)):
        steps = np.linspace(-1, 1, 9)
        half, row = 0.0225 + 0.003 * n / 5, []
        for t in steps:
            r = surface(v + 0.022 * t * (-1) ** n)
            front = np.arange(AROUND // 2 - 9, AROUND // 2 + 10)
            order = front[np.argsort(r[front, 0])]
            row.append([np.interp(t * half + 0.002, r[order, 0], r[order, k]) for k in range(3)])
        row = np.array(row) + np.array([0, 0.75, 0.66]) * (0.0034 * (1 - 0.9 * np.abs(steps) ** 6) + 0.0004)[:, None]
        along = unit(np.gradient(row, axis=0))
        up_ = unit(np.array([0, 0.75, 0.66]) - along * (along @ [0, 0.75, 0.66])[:, None])
        side = np.cross(along, up_)
        turn_ = np.arange(6) / 6 * 2 * np.pi
        cord = (row[:, None] + np.cos(turn_)[None, :, None] * side[:, None] * 0.0036 + np.sin(turn_)[None, :, None] * up_[:, None] * 0.0021).reshape(-1, 3)
        faces = [[r * 6 + i, r * 6 + (i + 1) % 6, (r + 1) * 6 + (i + 1) % 6, (r + 1) * 6 + i] for r in range(8) for i in range(6)]
        first = np.cross(cord[faces[1][2]] - cord[faces[1][0]], cord[faces[1][3]] - cord[faces[1][1]])
        if first @ up_[0] < 0:
            faces = [f[::-1] for f in faces]
        add(cord, faces, [[[0.14 + n * 0.03 + i * 0.003, 0.30 + r * 0.006], [0.14 + n * 0.03 + i * 0.003 + 0.003, 0.30 + r * 0.006], [0.143 + n * 0.03 + i * 0.003, 0.306 + r * 0.006], [0.14 + n * 0.03 + i * 0.003, 0.306 + r * 0.006]] for r in range(8) for i in range(6)], 2)
    bend = ease(0.085, 0.140, p[:, 2])
    w = np.zeros((len(p), len(columns)))
    w[:, columns.index("foot.L")], w[:, columns.index("toes.L")] = 1 - bend, bend
    foot = rest["foot.L"]
    return piece(SHOE, p @ foot[:3, :3].T + foot[:3, 3], quads, uv, w, size=0.95, kinds=np.array(kind), spot=np.array(spot, float))


def in_shoe(sock):
    """The heel of the sock stays inside the shoe."""
    foot = rest["foot.L"]
    q = (sock["p"] - foot[:3, 3]) @ foot[:3, :3]
    k = 1 - 0.16 * ease(0.022, 0.0, q[:, 1])
    q[:, 0], q[:, 2] = q[:, 0] * k, (q[:, 2] + 0.01) * k - 0.01
    return dict(sock, p=q @ foot[:3, :3].T + foot[:3, 3])


def bare(body, p0, p1, hidden, sock=None):
    """The skin nobody hides: trunk and limbs from the finer points, head and hands from the sculpted ones."""
    coarse = np.array([tuple(t) in {(0, 2), (1, 2), (2, 2)} for t in body.tile])
    n = len(p0)
    p1, w1 = p1.copy(), body.w1.copy()
    # Where the two meet, the finer points lie on the straight edges of the others.
    edge_of_fine = np.unique(body.quads[~coarse[body.owner]])
    corners = np.zeros(len(p1), bool)
    corners[np.unique(body.quads[coarse[body.owner]])] = True
    seam = edge_of_fine[corners[edge_of_fine]]
    seam = seam[seam >= n]
    a = body.quads
    for s in seam:
        ends = np.unique(np.concatenate([row[row < n] for row in a[(a == s).any(1)]]))
        p1[s], w1[s] = p1[ends].mean(0), body.w0[ends].mean(0)
    out = []
    fine = ~coarse[body.owner] & ~hidden[body.quads].all(1)
    out.append(cut(piece(SKIN, p1, body.quads, body.uv1, w1, body.base1, body.mid1, 1.0, model=body.model1), fine))
    for tiles, kind, size in (({(0, 2), (1, 2)}, FACE, 1.65), ({(2, 2)}, SKIN, 1.05)):
        Q, U = [], []
        for f, u, t in zip(body.faces, body.uvs, body.tile):
            # The inside of mouth and nose is never seen.
            if tuple(t) in tiles and not hidden[f].all():
                Q.append([*f, *f[-1:] * (4 - len(f))][:4] if len(f) < 4 else f[:4]), U.append(np.concatenate([u, u[-1:]])[:4])
        out.append(cut(piece(kind, p0, np.array(Q), np.array(U), body.w0, body.base0, body.mid0, size, model=body.model0), np.arange(len(Q))))
    return out


def eye(body):
    m, d = body.m, body.d
    names = [str(n) for n in np.load(WORK / "model.npz")["names"]]
    move = d["bone_moves"][names.index("head")]
    model = turn(m["eye"]).astype(float)
    q = m["eye_corner"].reshape(-1, 4)
    p = model @ move[:3, :3].T + move[:3, 3]
    w = np.zeros((len(p), len(columns)))
    w[:, columns.index("head")] = 1
    front = model[q][..., 2].mean(1) > model[:, 2].mean() + 0.001
    return cut(piece(EYE, p, q, model[q][..., :2], w, size=2.6, model=model), front)


def make(who):
    body = Body(who)
    L = lambda *v: np.array(v, float)
    if who == "man":
        limbs = {"neck": (1.02, 1, 1.0), "shoulder": (1.10, 1, 1.10), "upper": (1.13, 1, 1.13), "elbow": (1.08, 1, 1.08), "fore": (1.12, 1, 1.12), "twist": (1.08, 1, 1.08), "thigh": (1.01, 1, 1.04), "shin": (1.08, 1, 1.10)}
        trunk = L((0.90, 0.97, 1.0), (1.03, 0.92, 0.98), (1.12, 0.93, 1.0), (1.22, 1.0, 1.05), (1.33, 1.04, 1.07), (1.42, 1.03, 1.04), (1.50, 1, 1))
    else:
        limbs = {"neck": (0.80, 1, 0.86), "thigh": (0.90, 1, 0.94), "knee": (0.92, 1, 0.94), "shin": (0.92, 1, 0.92), "hip": (0.93, 1, 0.95), "upper": (0.94, 1, 0.94), "shoulder": (0.95, 1, 0.95)}
        trunk = L((0.88, 0.92, 0.95, 0), (1.00, 0.93, 0.95, -0.020), (1.08, 0.93, 0.95, -0.033), (1.16, 0.95, 0.95, -0.035), (1.25, 0.97, 0.90, -0.022), (1.32, 0.98, 0.92, -0.016), (1.42, 1, 1, -0.016), (1.50, 1, 1, -0.006), (1.56, 1, 1, 0))
    p0, p1 = fatten(body.p0, body.w0, limbs, trunk), fatten(body.p1, body.w1, limbs, trunk)
    if who == "woman":
        for p in (p0, p1):  # her shoulders slope down from the neck
            p[:, 1] -= 0.50 * np.maximum(p[:, 1] - 1.395, 0) * ease(0.050, 0.125, p[:, 0]) * ease(1.54, 1.49, p[:, 1])
    p0[body.mid0, 0] = p1[body.mid1, 0] = 0
    w, arm = body.w1, arm_share(body.w1)
    on_arm = lambda p: limb(p, SHOULDER, ELBOW, WRIST)
    on_leg = lambda p: limb(p, HIP, KNEE, ANKLE)
    U, F, T, S = unit(ELBOW - SHOULDER), unit(WRIST - ELBOW), unit(KNEE - HIP), unit(ANKLE - KNEE)
    no_chin = (p1[:, 1] < 1.535) & ~((p1[:, 1] > 1.452) & (p1[:, 2] > 0.098))
    pieces, hidden = [], np.zeros(len(p1), bool)
    is_arm = lambda p: (p[:, 0] > 0.17) & (p[:, 1] < 1.44)

    if who == "man":
        # ── T-shirt: close on the chest and the arms, straight down from there ──
        near_arm = arm > 0.6  # not the armpit, which the arm lifts through the cloth
        shape = trunk_shape(p1, w, 0.009, 0.24, below=0.016)
        sleeve = Plane(SHOULDER + U * 0.150, -U, arm > 0.5)
        collar = Neckline(1.496, 0.26, 0.066, 0.080, p1[:, 1] > 1.36, 0.45)
        hem = Plane((0, 0.968, 0), (0, 1, 0), arm < 0.5)

        def loosen(cp, cn, g):
            a = ease(0.25, 0.75, even(arm_share(g["weights"])[:, None], neighbours(g["quads"], len(cp)), 6)[:, 0])
            t, out, _ = on_arm(cp)
            body_ = hang(cp + cn * 0.004, shape, ease(1.38, 1.27, cp[:, 1]) * (1 - a))
            return body_ * (1 - a[:, None]) + (cp + cn * 0.004 + out * (0.003 + 0.007 * ease(0.1, 0.55, t))[:, None]) * a[:, None]
        top = garment(TOP, body, p1, [sleeve, collar, hem], no_chin, loosen, rounds=(26, 0.5))
        pieces.append(top)
        t = on_arm(p1)[0]
        hidden |= (collar(p1) > 0.018) & (p1[:, 1] > 0.93) & (p1[:, 1] < 1.52) & ~((sleeve(p1) < 0.040) & near_arm)

        # ── Shorts: loose, down to just above the knee ──
        end = Plane(HIP + T * 0.318, -T, p1[:, 1] < 0.85)
        waist = Plane((0, 0.990, 0), (0, -1, 0))

        def loosen(cp, cn, g):
            t, out, _ = on_leg(cp)
            k = ease(0.02, 0.60, t) * (cp[:, 1] < 0.94)
            flat = out * [1, 1, 0.75]
            cp = cp + cn * 0.005 + flat * (0.009 * k)[:, None]
            cp[:, 0] = np.maximum(cp[:, 0], np.where(g["middle"], 0, 0.004))
            return cp
        bottom = under(garment(BOTTOM, body, plain_front(p1), [end, waist], arm < 0.3, loosen, rounds=(160, 0.6), depth=0.016, reach=0.085, lid=(0, 0.05, HIP, T)), top, 0.968)
        pieces.append(bottom)
        hidden |= (arm < 0.3) & (p1[:, 1] < 0.99) & (end(p1) > 0.085) & (on_leg(p1)[0] < 0.8)

        # ── Socks: the skin of the ankle, a little thicker ──
        shin = on_leg(p1)[0]
        lies = (p1[:, 1] < 0.40) & (shin > 1)
        top_of_sock = Plane((0, 0.235, 0), (0, -1, 0))
        sock = in_shoe(garment(SOCK, body, p1, [top_of_sock, Plane((0, 0.075, 0), (0, 1, 0))], lies, lambda cp, cn, g: cp + cn * 0.0032, rounds=(6, 0.4), depth=0.004, clear=0.002, size=0.8))
        pieces.append(sock)
        hidden |= lies & (p1[:, 1] < 0.215)
        pieces.append(trainers())
    else:
        # ── Hoodie: wide and short. It falls from the chest like a box, open below; the sleeves are wide and bunch above the cuffs ──
        box = Loft([(1.09, 0, 0, 0.150, 0.150, 0.182, 0.124), (1.15, 0, 0, 0.150, 0.150, 0.178, 0.124), (1.21, 0, 0, 0.149, 0.149, 0.167, 0.124), (1.29, 0, 0, 0.150, 0.150, 0.153, 0.123),
                    (1.33, 0, 0, 0.156, 0.156, 0.138, 0.119), (1.37, 0, 0, 0.165, 0.165, 0.110, 0.111), (1.42, 0, 0, 0.170, 0.170, 0.073, 0.095)], 3.4)
        cuff = Plane(ELBOW + F * 0.262, -F, arm > 0.5)
        collar = Neckline(1.472, 0.60, 0.064, 0.068, p1[:, 1] > 1.34, -0.33)
        hem = Plane((0, 1.125, 0), (0, 1, -0.15), arm < 0.5)

        def loosen(cp, cn, g):
            near = neighbours(g["quads"], len(cp))
            a = ease(0.25, 0.75, even(arm_share(g["weights"])[:, None], near, 24)[:, 0])
            t, out, far = on_arm(cp)
            wide = np.interp(t, [-0.2, 0, 0.2, 0.4, 0.8, 1.0, 1.4, 1.68, 1.755, 1.80, 1.84, 2.0], [0.036, 0.043, 0.051, 0.061, 0.068, 0.070, 0.067, 0.071, 0.064, 0.036, 0.0335, 0.033])
            low = unit(np.cross([0, 0, 1.0], ELBOW - WRIST))
            low = low * -np.sign(low[1])
            sag = 0.10 * ease(0.4, 1.0, t) * ease(1.84, 1.74, t)  # a sleeve hangs from the arm
            sleeve = cp + out * (np.maximum(wide * (1 + sag * (out @ low)), far + 0.003) - far)[:, None]
            k = ease(1.42, 1.30, cp[:, 1])
            trunk_ = cp + cn * 0.006
            trunk_ = trunk_ + (box(cp) - trunk_) * k[:, None]
            return trunk_ * (1 - a[:, None]) + sleeve * a[:, None]
        def fall(q, side):
            """The sleeves are longer than the arms and wider than the cuffs. Neck and cuffs hold."""
            t, out, far = on_arm(q)
            on = ease(0.17, 0.23, q[:, 0] + 0.075 * (1.40 - np.clip(q[:, 1], 1.1, 1.40)))
            more = np.interp(t, [0.35, 0.8, 1.0, 1.45, 1.76], [0, 0.05, 0.13, 0.24, 0.52]) * 0.27
            rest_ = q + on[:, None] * (more[:, None] * np.where((t < 1)[:, None], U, F) + out * (far * 0.07 * ease(0.2, 0.6, t) * ease(1.80, 1.74, t))[:, None])
            rest_ = rest_ + (1 - on)[:, None] * ease(1.36, 1.26, q[:, 1])[:, None] * q * [0.04, 0, 0.03]
            pin = np.maximum.reduce([ease(1.425, 1.45, q[:, 1]), ease(1.775, 1.80, t) * on, 0.40 * (1 - on) + np.interp(t, [0.3, 0.7, 1.0, 1.4], [0.26, 0.17, 0.11, 0.07]) * on])
            return dict(rest=rest_ * np.where(side < 0, [-1.0, 1, 1], 1), pin=pin, stiff=15, bend=0.7)
        # Thick cloth keeps its shape: it hangs straight over the front, whatever is under it.
        filled = box(p1) - unit(p1 * [1, 0, 1] + 1e-9) * 0.007
        k = ease(1.09, 1.13, p1[:, 1]) * ease(1.40, 1.33, p1[:, 1]) * ease(0.02, 0.06, p1[:, 2]) * ease(0.150, 0.130, p1[:, 0]) * (arm < 0.5)
        straight_ = p1 + (filled - p1) * k[:, None]
        top = garment(TOP, body, straight_, [cuff, collar, hem], no_chin, loosen, rounds=(40, 0.5), depth=0.009, lid=(2, 0.05, L(0, 0, 0.02), L(0, 1, 0)), fall=fall,
                      calm=lambda q: ease(1.24, 1.30, q[:, 1]) * ease(1.45, 1.41, q[:, 1]) * ease(0.075, 0.105, q[:, 0]) * ease(0.215, 0.180, q[:, 0]))
        # The front stays flat, and the sign on it whole, when the arms go up: it follows the chest, less the shoulders.
        beside, w_ = np.abs(top["flat"][:, 0]), top["weights"]
        k = 0.65 * ease(0.150, 0.095, beside) * ease(1.44, 1.38, top["flat"][:, 1]) * (top["flat"][:, 2] > 0.02)
        for c in ("clavicle.L", "clavicle.R", "shoulder.L", "shoulder.R", "upper.L", "upper.R"):
            taken = w_[:, columns.index(c)] * k
            w_[:, columns.index(c)] -= taken
            w_[:, columns.index("chest")] += taken
        pieces.append(top)
        t = on_arm(p1)[0]
        hidden |= np.where(arm > 0.5, cuff(p1) > 0.03, (collar(p1) > 0.02) & (hem(p1) > 0.055) & (p1[:, 1] < 1.52))

        # ── Joggers: straight wide legs, gathered at the waist and at the ankles ──
        end = Plane(KNEE + S * 0.383, -S, p1[:, 1] < 0.45)
        waist = Plane((0, 1.110, 0), (0, -1, 0))
        hips = Loft([(0.76, 0, 0, 0.200, 0.200, 0.106, 0.106), (0.855, 0, 0, 0.198, 0.198, 0.110, 0.116), (0.90, 0, 0, 0.192, 0.192, 0.116, 0.121), (0.952, 0, 0, 0.183, 0.183, 0.124, 0.115), (0.98, 0, 0, 0.176, 0.176, 0.125, 0.107),
                     (1.022, 0, 0, 0.160, 0.160, 0.126, 0.102), (1.050, 0, 0, 0.146, 0.146, 0.122, 0.093), (1.062, 0, 0, 0.134, 0.134, 0.117, 0.083), (1.11, 0, 0, 0.127, 0.127, 0.115, 0.080)], 2.2)
        legs = Loft([(h, x, z, wide, wide, deep, deep) for h, x, z, wide, deep in (
            (0.10, 0.187, -0.040, 0.046, 0.050), (0.142, 0.183, -0.036, 0.047, 0.051), (0.152, 0.182, -0.036, 0.058, 0.064), (0.17, 0.179, -0.036, 0.074, 0.080), (0.198, 0.176, -0.035, 0.078, 0.086), (0.254, 0.169, -0.032, 0.0735, 0.083),
            (0.338, 0.159, -0.024, 0.072, 0.092), (0.45, 0.146, -0.012, 0.0755, 0.097), (0.561, 0.134, -0.004, 0.079, 0.098), (0.673, 0.123, 0.0, 0.088, 0.102), (0.785, 0.110, 0.002, 0.096, 0.106), (0.82, 0.106, 0.002, 0.098, 0.109), (0.85, 0.104, 0.001, 0.101, 0.111), (0.90, 0.10, 0, 0.100, 0.112))], 2.3)

        def loosen(cp, cn, g):
            leg_ = ease(0.868, 0.835, cp[:, 1])[:, None]
            k = (ease(0.80, 0.90, cp[:, 1]) * ease(-0.2, 0.3, (cn * unit(cp * [1, 0, 1] + 1e-9)).sum(1)))[:, None]
            loose = cp + cn * 0.007
            cp = legs(cp) * leg_ + (loose + (hips(cp) - loose) * k) * (1 - leg_)
            cp[:, 0] = np.maximum(cp[:, 0], np.where(g["middle"], 0, 0.004))
            return cp
        def fall(q, side):
            """The legs are longer than hers and end on the elastic; below the waistband there is more cloth than the elastic lets out."""
            t, out, _ = on_leg(q)
            leg_ = q[:, 1] < 0.80
            more = np.interp(t, [0.6, 1.0, 1.35, 1.76], [0, 0.03, 0.08, 0.26]) * 0.43
            rest_ = q + np.where(leg_, more, 0)[:, None] * S + (out * [1, 0, 1]) * (0.006 * leg_ * ease(1.80, 1.70, t))[:, None]
            rest_ = rest_ * (1 + [0.10, 0, 0.10] * (ease(1.056, 1.045, q[:, 1]) * ease(0.90, 1.0, q[:, 1]))[:, None])
            pin = np.maximum.reduce([ease(1.050, 1.056, q[:, 1]), ease(1.785, 1.805, t) * leg_, np.where(leg_, np.interp(t, [0.4, 0.9, 1.3, 1.6], [0.30, 0.18, 0.13, 0.11]), 0.30), 0.9 * ease(0.05, 0.02, np.abs(q[:, 0])) * ease(0.79, 0.83, q[:, 1]) * ease(0.93, 0.89, q[:, 1])])
            return dict(rest=rest_ * np.where(side < 0, [-1.0, 1, 1], 1), pin=pin, stiff=15, bend=0.8)
        bottom = garment(BOTTOM, body, plain_front(p1), [end, waist], arm < 0.3, loosen, rounds=(160, 0.6), depth=0.009, reach=0.085, size=0.72, fall=fall)
        pieces.append(bottom)
        hidden |= (arm < 0.3) & (p1[:, 1] < 1.085)
        pieces.append(trainers(wide=0.94, sole=1.05))
        pieces.append(hood(top))

    # Under the clothes the skin sits a little deeper, so that it never shows through.
    n1 = normals(p1, body.quads, body.mid1)
    margin = np.zeros(len(p1))
    margin[np.unique(body.quads[hidden[body.quads].any(1)])] = 0.004
    skin1, skin0 = p1 - n1 * margin[:, None], p0 - normals_of(body, p0) * margin[:len(p0), None]
    pieces += bare(body, skin0, skin1, hidden)
    pieces.append(eye(body))
    from people_hair import grow
    pieces += grow(who, body)
    # The left palm and its fingers, for the app.
    fingers = {k: body.d[k] for k in ("fingers", "closed", "opened")}
    pickle.dump(dict(pieces=pieces, fingers=fingers, columns=columns, body=piece(SKIN, p1, body.quads, body.uv1, w, middle=body.mid1)), open(WORK / f"{who}_pieces.pickle", "wb"))
    for g in pieces:
        print(g["kind"], len(g["p"]), "points", len(g["quads"]), "faces", g["p"].min(0).round(3), g["p"].max(0).round(3))
    return body, pieces


def normals_of(body, p0):
    tri = np.concatenate([np.array([[f[0], f[k], f[k + 1]] for k in range(1, len(f) - 1)]) for f in body.faces])
    n = np.cross(p0[tri[:, 1]] - p0[tri[:, 0]], p0[tri[:, 2]] - p0[tri[:, 0]])
    out = np.stack([np.bincount(tri.ravel(), np.repeat(n[:, k], 3), len(p0)) for k in range(3)], 1)
    out[body.mid0, 0] = 0
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def hood(top):
    """The hood lies open on the back. Rows go from the throat, where the two sides cross, round to the middle of the back; columns from the neck up
    the inside, over the rim, down the outside to the fold, and under it to the seam. Left half, whole at the back; the right one passes under it in front."""
    from scipy.interpolate import CubicSpline
    marks = np.array([  # neck, inside, rim, outside, fold, seam
        [(-0.012, 1.405, 0.058), (-0.012, 1.414, 0.064), (-0.012, 1.423, 0.078), (-0.012, 1.419, 0.0890), (-0.012, 1.414, 0.0910), (-0.012, 1.408, 0.085)],
        [(0.000, 1.412, 0.056), (0.000, 1.428, 0.062), (0.000, 1.441, 0.080), (0.002, 1.436, 0.0910), (0.004, 1.427, 0.0940), (0.004, 1.420, 0.086)],
        [(0.030, 1.428, 0.047), (0.031, 1.450, 0.051), (0.034, 1.466, 0.063), (0.041, 1.457, 0.078), (0.048, 1.437, 0.084), (0.048, 1.429, 0.074)],
        [(0.050, 1.440, 0.022), (0.060, 1.466, 0.024), (0.069, 1.491, 0.027), (0.082, 1.479, 0.042), (0.091, 1.452, 0.049), (0.089, 1.443, 0.039)],
        [(0.058, 1.446, -0.012), (0.074, 1.476, -0.012), (0.090, 1.506, -0.012), (0.106, 1.488, 0.002), (0.120, 1.458, 0.010), (0.113, 1.448, 0.004)],
        [(0.054, 1.450, -0.040), (0.078, 1.476, -0.046), (0.100, 1.509, -0.052), (0.119, 1.489, -0.050), (0.135, 1.453, -0.046), (0.126, 1.440, -0.040)],
        [(0.040, 1.450, -0.060), (0.062, 1.468, -0.072), (0.083, 1.502, -0.090), (0.108, 1.468, -0.108), (0.126, 1.404, -0.126), (0.112, 1.392, -0.108)],
        [(0.020, 1.450, -0.070), (0.036, 1.462, -0.086), (0.050, 1.492, -0.110), (0.066, 1.440, -0.134), (0.075, 1.346, -0.150), (0.064, 1.338, -0.124)],
        [(0.000, 1.450, -0.073), (0.000, 1.460, -0.090), (0.000, 1.487, -0.114), (0.000, 1.424, -0.139), (0.000, 1.313, -0.150), (0.000, 1.312, -0.124)]])
    R, C = 40, 30
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(marks[:, 2:5].mean(1), axis=0), axis=1))])
    rows = CubicSpline(s / s[-1], marks, axis=0)(np.linspace(0, 1, R))
    c_at = np.array([0, 0.18, 0.40, 0.66, 0.90, 1.0])
    grid = np.stack([CubicSpline(c_at, r, axis=0)(np.linspace(0, 1, C)) for r in rows])
    v, u = np.tile(np.linspace(0, 1, C), R), np.repeat(np.linspace(0, 1, R), C)
    p = grid.reshape(-1, 3)
    q = np.array([[r * C + c, r * C + c + 1, (r + 1) * C + c + 1, (r + 1) * C + c] for r in range(R - 1) for c in range(C - 1)])
    if normals(p, q)[C * (R // 2) + int(C * 0.66)] @ [1, 0.2, 0] < 0:
        q = q[:, ::-1]
    # Its outside rests on the hoodie, its seam goes into it.
    n = normals(top["p"], top["quads"], top["middle"])
    whole_p, whole_n = np.concatenate([top["p"], top["p"] * [-1, 1, 1]]), np.concatenate([n, n * [-1, 1, 1]])
    away, k = cKDTree(whole_p).query(p, k=5)
    share = 1 / (away ** 2 + 1e-6)
    share /= share.sum(1, keepdims=True)
    ground, up = np.einsum("nk,nkj->nj", share, whole_p[k]), unit(np.einsum("nk,nkj->nj", share, whole_n[k]))
    high = ((p - ground) * up).sum(1)
    want, end = np.interp(v, [0.45, 0.66, 0.90, 1.0], [0.006, 0.016, 0.010, -0.003]), ease(0.045, 0.0, u)
    # The two ends go into the seam at the throat.
    p = p + up * (np.where(v > 0.97, want - high, np.maximum(want - high, 0)) * ease(0.40, 0.60, v) * (1 - end) + np.minimum(-0.004 - high, 0) * end)[:, None]
    middle = np.zeros(len(p), bool)
    middle[-C:] = True
    p[middle, 0] = 0
    around, edge = neighbours(q, len(p)), (v < 0.01) | (v > 0.99) | (u < 0.01)
    for _ in range(4):
        new = around @ p
        new[middle, 0] = 0
        p = np.where(edge[:, None], p, p + (new - p) * 0.4)
    place = np.stack([u * s[-1], v * 0.17], 1)
    w = np.einsum("nk,nkj->nj", share, np.concatenate([top["weights"], top["weights"][:, flip]])[k])
    # It is sewn to the collar: it follows the chest more than the arms and the head.
    calm = np.zeros(len(columns))
    calm[[columns.index("chest"), columns.index("neck")]] = 0.9, 0.1
    w = w * 0.35 + calm * 0.65
    seam_ = p[v > 0.97]
    k = 0.80 * ease(0.080, 0.015, cKDTree(np.concatenate([seam_, seam_ * [-1, 1, 1]])).query(top["p"])[0])[:, None]  # and so does the cloth it is sewn to
    top["weights"] = top["weights"] * (1 - k) + calm * k
    left = dict(p=p, quads=q, uv=place[q], weights=w, spot=np.stack([u, v], 1)[q])
    # The right side lies under the left one where they cross.
    r = p * [-1, 1, 1] - np.stack([0 * u, 0 * u, 0.0055 * ease(0.16, 0.06, u)], 1)
    other = np.arange(len(p)) + len(p)
    other[middle] = np.flatnonzero(middle)
    used = np.unique(np.concatenate([q, other[q]]))
    number = np.full(2 * len(p), -1)
    number[used] = np.arange(len(used))
    join = lambda a, b: np.concatenate([a, b])
    w[middle] = (w[middle] + w[middle][:, flip]) / 2
    far = place[:, 0].max()
    return piece(HOOD, join(p, r)[used], number[join(q, other[q][:, ::-1])], join(place[q], (place[q] * [-1, 1] + [2 * far, 0])[:, ::-1]), join(w, w[:, flip])[used], whole=True, size=1.0,
                 spot=join(left["spot"], left["spot"][:, ::-1] * [1, 1]), old_uv=join(place[q], place[q][:, ::-1]))


if __name__ == "__main__":
    make(sys.argv[1])
