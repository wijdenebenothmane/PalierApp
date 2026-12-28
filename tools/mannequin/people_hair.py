"""The hair of the man and the woman, for people_body.py: short dark curls on top and close at the sides; a high ponytail with loose strands around
the face. A smooth cap follows the outline of the drawings, and locks grow on it. Everything here is in millimetres of the model: to the left, up, to the front."""
import numpy as np
from scipy.spatial import cKDTree

from mesh import even, finer, finer_uv, neighbours, normals
from people_draw import Drawing
from people_head import PEOPLE, across, up
from skin import WORK, turn, unit

HAIR, LOCK, MARK = 9, 10, 11


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Scalp:
    """The skin of the head, and how far above it the hair ends."""

    def __init__(self, who, body):
        self.name, self.who = who, PEOPLE[who]
        m = body.m
        p, uv, corner = turn(m["fine"]) * 1000, m["fine_uv"], m["fine_corner"].reshape(-1, 4)
        n = normals(p, corner)
        ear = np.zeros(len(p), bool)
        ear[corner.ravel()] = (uv[:, 0] >= 1) & (uv[:, 0] < 2) & (uv[:, 1] >= 2) & (uv[:, 1] < 3)
        self.inside = self.line(p)
        keep = (p[:, 1] > self.who["eye"][1] - 110) & ~ear
        # The model has a mouth and a throat inside: only what looks away from the middle of the head counts.
        middle = np.array([0, self.who["eye"][1] + 25, 35])
        keep &= ((p - middle) * n).sum(1) > 0
        self.p, self.n = p[keep], n[keep]
        self.tree = cKDTree(self.p)
        self.all = p

    def picture(self, p):
        """Where a place on the head is in the drawing: across the front view from its middle, across the side view, and down."""
        w = self.who
        return np.abs(p[:, 0]) / w["scale"], w["nose"][0] + (-p[:, 2] - w["nose"][1]) / w["scale"], w["eye"][0] - (p[:, 1] - w["eye"][1]) / w["scale"]

    def line(self, p):
        """How far inside the hair, in points of the drawing."""
        f, s, d = self.picture(p)
        if self.name == "man":
            front = np.interp(f, [0, 20, 40, 50, 57, 63], [721, 722, 721, 732, 750, 768])
            side = np.interp(s, [405, 425, 432, 440, 450, 458, 464, 468, 477, 482, 492, 508, 521, 526, 528, 533, 545, 560], [727, 735, 745, 752, 758, 768, 785, 800, 800, 786, 779, 770, 772, 795, 830, 850, 856, 856])
            k = ease(436, 420, s)
            return front * k + side * (1 - k) - d
        front = np.interp(f, [0, 14, 26, 36, 46, 54, 58], [713, 716, 726, 740, 758, 772, 780])
        side = np.interp(s, [420, 432, 445, 455, 470, 480, 488, 494, 501, 512, 528, 533, 536, 533, 545], [712, 724, 745, 758, 772, 788, 802, 800, 786, 777, 777, 792, 815, 848, 850])
        k = ease(444, 428, s)
        return front * k + side * (1 - k) - d

    def on(self, q, k=12):
        """The place on the skin under a point, and the way out."""
        far, i = self.tree.query(q, k=k)
        w = 1 / (far ** 2 + 4)
        w /= w.sum(-1, keepdims=True)
        n = unit((self.n[i] * w[..., None]).sum(-2))
        p = (self.p[i] * w[..., None]).sum(-2)
        return q - ((q - p) * n).sum(-1, keepdims=True) * n, n

    def thick(self, p):
        f, s, d = self.picture(p)
        inside = np.clip(self.line(p), 0, None)
        if self.name == "man":
            t = np.interp(d, [668, 700, 720, 740, 765, 800, 850], [23, 23, 21, 15, 9, 5, 3])
            t = np.where(s > 540, np.minimum(t, np.interp(d, [668, 700, 730, 780, 850], [22, 17, 13, 9, 3])), t)
            t = t + 6 * ease(450, 410, s) * ease(745, 715, d)
            return t * ease(-2, 9, inside)
        t = np.interp(d, [676, 700, 740, 790, 850], [22, 17, 12, 9, 4]) * np.interp(s, [410, 432, 470], [0.35, 0.75, 1])
        return t * ease(-2, 14, inside)


def tube(path, out, wide, high, around=5):
    """A lock along a path: [out] is the way up from the head at each point. Points, faces, and places: around the lock and along it."""
    path = np.asarray(path, float)
    along = unit(np.gradient(path, axis=0))
    side = unit(np.cross(along, out))
    over = np.cross(side, along)
    a = np.arange(around) / around * 2 * np.pi + np.pi / around
    ring = np.cos(a)[None, :, None] * side[:, None] * wide[:, None, None] + np.sin(a)[None, :, None] * over[:, None] * high[:, None, None]
    p = (path[:, None] + ring).reshape(-1, 3)
    n = len(path)
    q = np.array([[r * around + i, r * around + (i + 1) % around, (r + 1) * around + (i + 1) % around, (r + 1) * around + i] for r in range(n - 1) for i in range(around)])
    uv = np.array([[[i / around, r / (n - 1)], [(i + 1) / around, r / (n - 1)], [(i + 1) / around, (r + 1) / (n - 1)], [i / around, (r + 1) / (n - 1)]] for r in range(n - 1) for i in range(around)])
    return p, q, uv


def bundle(tubes, rng, tones=None):
    """Many locks as one. Each gets one of eight strips of the picture of strands."""
    P, Q, U, base = [], [], [], 0
    for k, (p, q, uv) in enumerate(tubes):
        strip = rng.integers(8) if tones is None else tones[k]
        P.append(p), Q.append(q + base), U.append(np.stack([(strip + 0.06 + 0.88 * uv[..., 0]) / 8, uv[..., 1]], -1))
        base += len(p)
    return np.concatenate(P), np.concatenate(Q), np.concatenate(U)


def apart(tubes, wide, around=5):
    """Many locks as one, each with a place of its own on the picture."""
    P, Q, U, base, down = [], [], [], 0, 0
    for p, q, uv in tubes:
        long = np.linalg.norm(np.diff(p[::around], axis=0), axis=1).sum() / 1000
        P.append(p), Q.append(q + base), U.append(uv * [wide, long] + [0, down])
        base, down = base + len(p), down + long + 0.05
    return np.concatenate(P), np.concatenate(Q), np.concatenate(U)


def spread(points, rng, distance):
    """A choice of points at least so far from each other, in random order."""
    order, kept = rng.permutation(len(points)), []
    tree, free = cKDTree(points), np.ones(len(points), bool)
    for i in order:
        if free[i]:
            kept.append(i)
            free[tree.query_ball_point(points[i], distance[i])] = False
    return np.array(kept)


def curls(scalp, rng):
    """Short curls that stand out of the cap: each lies on the head for a while, lifts, and rolls in at its end."""
    p, n = scalp.p, scalp.n
    f, s, d = scalp.picture(p)
    thick, inside = scalp.thick(p), scalp.line(p)
    roots = np.flatnonzero((inside > 6) & (thick > 11))
    roots = roots[spread(p[roots], rng, np.where(thick[roots] > 17, 17.0, 14.0))]
    out = []
    for i in roots:
        q, high = p[i], thick[i]
        x, h, z = q
        # From the crown forwards and to the sides; at the back downwards.
        crown = np.array([4.0, 1672, -12])
        way = q - crown + np.array([10.0 if x > -15 else -6, 0, 22.0 if z > 0 else 0]) + rng.normal(0, 12, 3)
        way = unit(way - n[i] * (way @ n[i]))
        steps = 13
        long = np.interp(high, [11, 22], [34, 62]) * rng.uniform(0.85, 1.2)
        turn_ = rng.choice([-1, 1]) * rng.uniform(1.6, 4.2)
        path, outs, at, u = [], [], q.copy(), np.linspace(0, 1, steps)
        lift = 0.70 + 0.30 * np.sin(np.pi * np.clip(u * 1.1, 0, 1)) - 0.16 * u ** 3
        for k in range(steps):
            g, o = scalp.on(at)
            if scalp.line(g[None])[0] < 5:  # never out over the skin
                break
            path.append(g + o * (scalp.thick(g[None])[0] * lift[k] - 1.5)), outs.append(o)
            a = turn_ * (0.3 + 1.9 * u[k] ** 1.6) / (steps - 1)
            way = unit(way - o * (way @ o))
            way = way * np.cos(a) + np.cross(o, way) * np.sin(a)
            at = g + way * long / (steps - 1)
        if len(path) < 6:
            continue
        u = np.linspace(0, 1, len(path))
        wide = np.interp(high, [11, 22], [6.0, 8.6]) * rng.uniform(0.85, 1.2)
        shape = np.interp(u, [0, 0.12, 0.4, 0.7, 0.9, 1], [0.1, 0.65, 1, 0.8, 0.4, 0.05])
        out.append(tube(path, np.array(outs), wide * shape + 0.15, wide * 0.52 * shape + 0.1, 6))
    return out


def ponytail(scalp, rng, back):
    """Combed back to the tie, the tail, and the loose strands. The tail knows how far along it each point is."""
    w = scalp.who
    side = lambda s, d, x=0.0: np.array([x, up(w, d), -across(w, s)])
    tie = side(545, 694)
    # The tail: a fall of locks around one line, wider in the middle, with waves.
    # It falls over the hood. In the metres of the app: up, to the front.
    line = np.array([(1.742, -0.010), (1.762, -0.028), (1.757, -0.052), (1.725, -0.068), (1.675, -0.076), (1.615, -0.082), (1.555, -0.098), (1.495, -0.126), (1.435, -0.152), (1.378, -0.162), (1.335, -0.160)])
    drawn = np.array([(545, 694), (560, 676), (580, 674), (596, 694), (602, 732), (599, 780), (594, 830), (591, 880), (592, 920), (590, 960), (588, 985)], float)
    drawn = np.stack([0 * drawn[:, 0], up(w, drawn[:, 1]), -across(w, drawn[:, 0])], 1)
    line = back(np.stack([np.zeros(len(line)), *line.T], 1))
    s_of = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    from scipy.interpolate import CubicSpline
    curve = CubicSpline(s_of / s_of[-1], line, axis=0)
    as_drawn, pictured = CubicSpline(s_of / s_of[-1], drawn, axis=0), []
    tubes, tones, where = [], [], []
    count, steps = 40, 22
    for k in range(count):
        a, r = k * 2.399963, np.sqrt((k + 0.5) / count)
        end = rng.uniform(0.80, 1.0) if r > 0.5 else rng.uniform(0.92, 1.0)
        u = np.linspace(0, end, steps)
        c, d = curve(u), unit(curve(u, 1))
        sx = np.tile([1.0, 0, 0], (steps, 1))
        sz = np.cross(d, sx)
        width = np.interp(u, [0, 0.05, 0.18, 0.40, 0.65, 0.85, 1.0], [10, 26, 50, 64, 68, 60, 40])
        # Locks next to each other wave alike.
        wave = 7.5 * np.sin(u * 13 + 1.3 * np.cos(a) + rng.normal(0, 0.5)) * ease(0.12, 0.5, u) + 3 * np.sin(u * rng.uniform(16, 24) + rng.uniform(0, 6.3)) * ease(0.3, 0.8, u)
        other = 5.0 * np.sin(u * 11 + 1.3 * np.sin(a) + 2 + rng.normal(0, 0.5)) * ease(0.12, 0.5, u)
        path = c + sx * (np.cos(a) * r * width * 0.92 + wave)[:, None] + sz * (np.sin(a) * r * width * 0.80 + other)[:, None]
        outs = unit(sx * np.cos(a) + sz * np.sin(a) + 1e-6)
        thick_ = rng.uniform(9, 15) * np.interp(u / end, [0, 0.08, 0.3, 0.75, 1], [0.30, 0.55, 1, 0.85, 0.08])
        tubes.append(tube(path, outs, thick_, thick_ * 0.42, 5)), tones.append(int(np.clip(2 + 5 * r + rng.normal(0, 1.2), 0, 7)))
        where.append(np.repeat(u, 5))
        pictured.append(tubes[-1][0] + np.repeat(as_drawn(u) - c, 5, 0))
    tail = apart(tubes, 0.030)

    # Strands around the face, by height: across the front view, across the side view, down.
    tubes, tones = [], []
    for sign in (1, -1):
        for marks, wide in (
                (((7, 416, 702), (26, 419, 709), (39, 425, 728), (46, 434, 750), (50.5, 445, 775), (55, 458, 800), (60, 469, 822), (62, 471, 840), (59, 465, 856)), 3.4),
                (((5, 415, 703), (22, 417, 712), (35, 422, 733), (42.5, 430, 757), (47, 440, 781), (51, 452, 806), (56, 463, 829), (57.5, 466, 843)), 2.6),
                (((12, 420, 700), (34, 428, 712), (47, 440, 735), (54, 452, 760), (58.5, 464, 785), (63, 476, 806), (66, 484, 826)), 2.8)):
            m = np.array(marks, float)
            m[:, 0] += rng.normal(0, 0.5, len(m)) * np.linspace(0, 1, len(m))
            t = CubicSpline(np.linspace(0, 1, len(m)), m, axis=0)(np.linspace(0, 1, 16))
            path = np.stack([sign * t[:, 0] * w["scale"], up(w, t[:, 2]), -across(w, t[:, 1])], 1)
            g, o = scalp.on(path)
            off = ((path - g) * o).sum(1)
            path = path + o * np.clip(2.4 - off, 0, 8)[:, None]
            u = np.linspace(0, 1, 16)
            tubes.append(tube(path, o, wide * np.interp(u, [0, 0.12, 0.6, 1], [0.6, 1, 0.8, 0.12]), wide * 0.42 * np.interp(u, [0, 0.12, 0.6, 1], [0.6, 1, 0.8, 0.15]), 4)), tones.append(rng.integers(2, 6))
    loose = bundle(tubes, rng, tones)
    return tail, np.concatenate(where), np.concatenate(pictured), loose, tie


def torus(centre, axis, radius, thick, n=16, k=6):
    axis = unit(axis)
    x = unit(np.cross(axis, [0.3, 1, 0.2]))
    y = np.cross(axis, x)
    a, b = np.arange(n) / n * 2 * np.pi, np.arange(k) / k * 2 * np.pi
    way = np.cos(a)[:, None] * x + np.sin(a)[:, None] * y
    p = centre + (way[:, None] * (radius + thick * np.cos(b))[None, :, None] + axis * (thick * np.sin(b))[None, :, None]).reshape(-1, 3)
    q = np.array([[i * k + j, (i + 1) % n * k + j, (i + 1) % n * k + (j + 1) % k, i * k + (j + 1) % k] for i in range(n) for j in range(k)])
    return p, q


def outwards(p, q):
    """Faces turned so that they look away from the middle of the piece."""
    n = np.cross(p[q[:, 2]] - p[q[:, 0]], p[q[:, 3]] - p[q[:, 1]])
    return q if ((p[q].mean(1) - p.mean(0)) * n).sum() > 0 else q[:, ::-1]


def whole(g):
    """Both halves of a piece, joined in the middle; each has its own place on the picture."""
    n, mid = len(g["p"]), g["middle"]
    g["p"][mid, 0] = 0
    other = np.arange(n) + n
    other[mid] = np.flatnonzero(mid)
    far = g["uv"][..., 0].max() + 0.02
    q, uv = np.concatenate([g["quads"], other[g["quads"]][:, ::-1]]), np.concatenate([g["uv"], (g["uv"] * [-1, 1] + [2 * far, 0])[:, ::-1]])
    p = np.concatenate([g["p"], g["p"] * [-1, 1, 1]])
    used = np.unique(q)
    number = np.full(2 * n, -1)
    number[used] = np.arange(len(used))
    return dict(g, p=p[used], quads=number[q], uv=uv, weights=np.concatenate([g["weights"]] * 2)[used], middle=np.zeros(len(used), bool), whole=True)


def grow(who, body):
    from people_body import columns, cut, piece
    rng = np.random.default_rng(11)
    names = [str(n) for n in np.load(WORK / "model.npz")["names"]]
    move = body.d["bone_moves"][names.index("head")]
    place = lambda q: q / 1000 @ move[:3, :3].T + move[:3, 3]
    scalp = Scalp(who, body)

    def weights(p, column="head"):
        w = np.zeros((len(p), len(columns)))
        w[:, columns.index(column)] = 1
        return w

    # The cap: the skin inside the hairline, let out. Both halves, for no head of hair is the same on both sides.
    m1 = body.model1 * 1000
    head = np.array([tuple(t) == (0, 2) for t in body.tile])[body.owner]
    g = piece(HAIR, m1, body.quads, body.uv1, body.w1, None, body.mid1, 1.0, model=body.model1)
    g = cut(g, head & (scalp.line(m1)[body.quads] > -1.5).any(1) & (m1[body.quads][..., 1].mean(1) > scalp.who["eye"][1] - 90))
    q, up_, middle = finer(list(g["quads"]), len(g["p"]), g["middle"])
    # Where the cap ends, rounding can go astray: there it stays flat.
    straight = finer(list(g["quads"]), len(g["p"]), g["middle"], smooth=False)[1] @ g["p"]
    fine = up_ @ g["p"]
    fine = np.where((np.linalg.norm(fine - straight, axis=1) > 2.5)[:, None], straight, fine)
    g = whole(piece(HAIR, fine, q, finer_uv(list(g["quads"]), list(g["uv"])), up_ @ g["weights"], None, middle, 1.5))
    n = normals(g["p"], g["quads"])
    t = scalp.thick(g["p"])
    cap = g["p"] + n * (t * (0.93 if who == "man" else 1.0))[:, None]
    # Light in the drawing is what stands out.
    seen = Drawing(who).seen(cap, normals(cap, g["quads"]), hair=True).mean(1)
    near = neighbours(g["quads"], len(cap))
    fine, broad = seen.copy(), seen.copy()
    for _ in range(3):
        fine = near @ fine
    for _ in range(30):
        broad = near @ broad
    relief = np.clip((fine - broad) / 0.035, -1.2, 1.2) * (2.6 if who == "man" else 1.2) * ease(6, 14, t)
    cap = cap + n * (even(np.interp(scalp.line(g["p"]), [-6, 0, 4], [-3.5, -0.6, 0.6])[:, None], near, 3)[:, 0] + relief)[:, None]
    g["p"], g["model"], g["weights"] = place(cap), cap / 1000, weights(cap)
    out = [g]

    def locks(found, atlas, **more):
        p, q, uv = found
        # A tube's faces look outwards or inwards all alike.
        first = q[:4]
        n = np.cross(p[first[:, 2]] - p[first[:, 0]], p[first[:, 3]] - p[first[:, 1]])
        q, uv = (q, uv) if ((p[first].mean(1) - p[np.unique(first)].mean(0)) * n).sum() > 0 else (q[:, ::-1], uv[:, ::-1])
        more = {"model": p / 1000} | ({"atlas": atlas} if atlas else {"size": 1.3}) | more
        out.append(piece(LOCK, place(p), q, uv, weights(p), whole=True, **more))

    if who == "man":
        locks(apart(curls(scalp, rng), 0.022, 6), None)
    else:
        tail, along, pictured, loose, tie = ponytail(scalp, rng, lambda q: (q - move[:3, 3]) @ np.linalg.inv(move[:3, :3]).T * 1000)
        locks(tail, None, along=along, model=pictured / 1000, size=1.15), locks(loose, (256, 160))
        p, q = torus(tie + [0, -4, -4], np.array([0, 0.55, -1]), 10, 4)
        out.append(piece(MARK, place(p), outwards(p, q), np.zeros((len(q), 4, 2)), weights(p), whole=True, colour=(0.12, 0.10, 0.11)))
        for sign in (1, -1):
            w = scalp.who
            centre = np.array([sign * 66.5 * w["scale"], up(w, 834), -across(w, 501.5)])
            p, q = torus(centre, np.array([1.0, 0, 0.55 * sign]), 6.4, 1.1, 18, 6)
            out.append(piece(MARK, place(p), outwards(p, q), np.zeros((len(q), 4, 2)), weights(p), whole=True, colour=(0.80, 0.80, 0.82)))
    return out
