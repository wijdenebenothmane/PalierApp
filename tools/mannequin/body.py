"""Step 3. Builds the figure: finer trunk and limbs, shorts, shoes, and no skin where clothes hide it. Writes work/body.npz.

The figure is made of its left half; the app mirrors it. Every point keeps its weights on the joints of the app.
With "anime" behind it, it dresses the figure of the anime mode (anime_body.py, anime_head.py, anime_hair.py) and writes work/anime.npz."""
import sys

import numpy as np
from scipy.spatial import cKDTree

from skin import WORK, Poses, deform, turn

SKIN, SHORTS, SHOE, SOLE, SOCK, HEAD, HAIR = range(7)
ANIME = "anime" in sys.argv[1:]

poses = Poses()
J = {n: i for i, n in enumerate(poses.names)}
d = dict(np.load(WORK / "fit.npz"))
columns = list(d["columns"])
start = np.concatenate([[0], np.cumsum(d["total"])[:-1]])
faces = [d["corner"][s:s + t].tolist() for s, t in zip(start, d["total"])]
uvs = [d["uv"][s:s + t].tolist() for s, t in zip(start, d["total"])]
sculpt, bones, moves, weights, middle = d["sculpt"], d["bone_weights"], d["bone_moves"], d["weights"], d["middle"]

# ── Trunk and limbs get four faces for one; head, hands and feet have enough ──
tile = [(int(np.mean([q[0] for q in u])), int(np.mean([q[1] for q in u]))) for u in uvs]
FINE = {(3, 2), (5, 2), (6, 2), (7, 2), (8, 2), (0, 3), (1, 3), (2, 3)}
fine = [t in FINE for t in tile]
once = cKDTree(turn(np.load(WORK / "once.npy")))
extra_p, extra_w, extra_b, extra_m = [], [], [], []
edges = {}
n = len(sculpt)


def add(ids, on_middle):
    guess = sculpt[ids].mean(0)
    away, k = once.query(guess)
    q = once.data[k] if away < 0.012 else guess
    if on_middle:
        q = np.array([0, q[1], q[2]])
    extra_p.append(q), extra_b.append(bones[ids].mean(0)), extra_w.append(weights[ids].mean(0)), extra_m.append(on_middle)
    return n + len(extra_p) - 1


count = {}
for f in faces:
    for i in range(len(f)):
        e = tuple(sorted((f[i], f[(i + 1) % len(f)])))
        count[e] = count.get(e, 0) + 1
for f, yes in zip(faces, fine):
    if yes:
        for i in range(len(f)):
            e = tuple(sorted((f[i], f[(i + 1) % len(f)])))
            if e not in edges:
                edges[e] = add(list(e), count[e] == 1)
F, U, T = [], [], []
for f, u, yes, where in zip(faces, uvs, fine, tile):
    k = len(f)
    half = [edges.get(tuple(sorted((f[i], f[(i + 1) % k])))) for i in range(k)]
    um = [[(u[i][0] + u[(i + 1) % k][0]) / 2, (u[i][1] + u[(i + 1) % k][1]) / 2] for i in range(k)]
    if yes:
        c, uc = add(f, False), np.mean(u, 0).tolist()
        for i in range(k):
            F.append([f[i], half[i], c, half[i - 1]]), U.append([u[i], um[i], uc, um[i - 1]]), T.append(where)
    elif any(h is not None for h in half):
        # Next to finer faces: the extra points on the shared edge belong to this face too.
        g, v = [], []
        for i in range(k):
            g.append(f[i]), v.append(u[i])
            if half[i] is not None:
                g.append(half[i]), v.append(um[i])
        F.append(g), U.append(v), T.append(where)
    else:
        F.append(f), U.append(u), T.append(where)
sculpt = np.concatenate([sculpt, extra_p])
bones, weights, middle = np.concatenate([bones, extra_b]), np.concatenate([weights, extra_w]), np.concatenate([middle, extra_m])
p = deform(sculpt, np.tile(np.arange(bones.shape[1]), (len(sculpt), 1)), bones / bones.sum(1, keepdims=True), moves)
p[middle, 0] = 0
F = [np.array(f) for f in F]


def neighbours(faces, count):
    a = np.concatenate([np.r_[f, np.roll(f, -1)] for f in faces])
    b = np.concatenate([np.r_[np.roll(f, -1), f] for f in faces])
    return a, b, np.maximum(np.bincount(a, minlength=count), 1)


def normals(points, faces, mid):
    out = np.zeros_like(points)
    for f in faces:
        q = points[f]
        c = np.cross(q - q[0], np.roll(q, -1, 0) - q[0]).sum(0)
        out[f] += c
    out[mid, 0] = 0
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


# The whole surface, to lay the muscles on (muscles.py), and what the anime figure is made from (anime_body.py); it is never drawn.
np.savez(WORK / "surface.npz", co=p, corner=np.concatenate(F), total=np.array([len(f) for f in F]),
         weights=weights, middle=middle, uv=np.concatenate([np.array(u, float) for u in U]), tile=np.array(T), sculpt=sculpt, bone_weights=bones,
         arm=weights[:, [columns.index(c) for c in columns if c.endswith(".L") and c.split(".")[0] in ("shoulder", "upper", "elbow", "fore", "twist", "wrist", "hand")]].sum(1))

if ANIME:
    z = np.load(WORK / "anime_body.npz")
    muscle, muscle_own = np.where(z["region"][:len(p)] > 0, z["who"][:len(p)].astype(int), -1), z["own"][:len(p)]
    p = z["p"][:len(p)].astype(float)
    # The top of the neck goes into the new head.
    into_jaw, far = np.clip((p[:, 1] - 1.505) / 0.035, 0, 1) * (np.abs(p[:, 0]) < 0.13), np.hypot(p[:, 0], p[:, 2] - 0.035)
    slim = 1 - into_jaw + into_jaw * np.minimum(0.054 / np.maximum(far, 1e-6), 1)
    p[:, 0], p[:, 2] = p[:, 0] * slim, (p[:, 2] - 0.035) * slim + 0.035

# ── Shorts ──
thigh = np.linalg.inv(poses.rest[J["thigh.L"]])
down = -(p @ thigh[:3, :3].T + thigh[:3, 3])[:, 1] / 0.44  # 0 at the hip, 1 at the knee
WAIST, HEM = 1.035, 0.47
leg = weights[:, [columns.index(c) for c in ("hip.L", "thigh.L", "knee.L")]].sum(1)
arm = weights[:, [columns.index(c) for c in columns if c.split(".")[0] in ("upper", "elbow", "fore", "twist", "wrist", "hand") or c[0:3] in ("thu", "ind", "mid", "rin", "lit")]].sum(1)
inside = (p[:, 1] < WAIST + 0.012) & (arm < 0.3) & ((p[:, 1] > 0.86) | (down < HEM + 0.02)) & (p[:, 1] > 0.60)
covered = np.array([inside[f].all() for f in F])
cloth = [f for f, c in zip(F, covered) if c]
cloth_uv = [u for u, c in zip(U, covered) if c]
ids = np.unique(np.concatenate(cloth))
number = np.full(len(p), -1)
number[ids] = np.arange(len(ids))
cloth = [number[f] for f in cloth]
cp, cm, cw = p[ids].copy(), middle[ids], weights[ids]
edge = {}
for f in cloth:
    for i in range(len(f)):
        e = (int(f[i]), int(f[(i + 1) % len(f)]))
        edge[e] = edge.get(e, 0) + 1
rim = [e for e in edge if (e[1], e[0]) not in edge and not (cm[e[0]] and cm[e[1]])]
border = np.zeros(len(cp), bool)
border[np.unique(rim)] = True
a, b, many = neighbours(cloth, len(cp))


def relax(points, rounds, strength, hold):
    for _ in range(rounds):
        total = np.zeros_like(points)
        np.add.at(total, a, points[b])
        points = points + (total / many[:, None] - points) * strength[:, None] * hold[:, None]
        points[cm, 0] = 0
    return points


# The cloth is pulled flat across the front and between the legs, and follows the body everywhere else.
front = np.clip((cp[:, 2] - 0.00) / 0.05, 0, 1) * np.clip(1.25 - np.abs(cp[:, 0]) / 0.085, 0, 1) * np.clip((1.02 - cp[:, 1]) / 0.05, 0, 1) * np.clip((cp[:, 1] - 0.74) / 0.05, 0, 1)
under = np.clip((0.955 - cp[:, 1]) / 0.06, 0, 1) * np.clip(1.3 - np.abs(cp[:, 0]) / 0.07, 0, 1)
strength = np.clip(0.12 + front + 0.8 * under, 0, 1) * 0.6
free = np.where(border, 0.0, 1.0)
cp = relax(cp, 60, strength, free)
# Nothing sticks out in front: the cloth hangs in one smooth line from the belly to the thighs.
belly = 0.098
line = belly - 0.030 * np.clip((0.98 - cp[:, 1]) / 0.16, 0, 1)
limit = line - 0.9 * np.clip(np.abs(cp[:, 0]) - 0.055, 0, 1) ** 1.5
near = (cp[:, 1] > 0.78) & (cp[:, 1] < 1.0) & (np.abs(cp[:, 0]) < 0.09)
cp[near, 2] = np.minimum(cp[near, 2], np.maximum(limit[near], 0.03))
cp = relax(cp, 14, np.clip(0.25 + front + under, 0, 1) * 0.5, free)
# Straight waist and hems.
for v in np.flatnonzero(border):
    if cp[v, 1] > 0.9:
        cp[v, 1] = WAIST
local = cp @ thigh[:3, :3].T + thigh[:3, 3]
hem = border & (cp[:, 1] < 0.9)
local[hem, 1] = -HEM * 0.44
inner_row = ~border & (cp[:, 1] < 0.9) & (local[:, 1] < 0)
local[inner_row, 1] = np.maximum(local[inner_row, 1], -HEM * 0.44 + 0.012)
low_part = hem | (inner_row & (local[:, 1] < -HEM * 0.44 + 0.013))
cp[low_part] = (local[low_part] - thigh[:3, 3]) @ thigh[:3, :3]
high = ~border & (cp[:, 1] > 0.9)
cp[high, 1] = np.minimum(cp[high, 1], WAIST - 0.012)
cn = normals(cp, cloth, cm)
fold = 0.0055 + 0.0015 * border
cp = cp + cn * fold[:, None]
cp[cm, 0] = 0
# The hem turns inwards, so that the cloth looks thick.
turned = {int(v): len(cp) + i for i, v in enumerate(np.flatnonzero(border))}
into = cn[list(turned)].copy()
upper = cp[list(turned), 1] > 0.9
axis = np.where(upper[:, None], [0.0, 1, 0], -thigh[:3, :3].T[:, 1])  # out of the shorts: up at the waist, down the leg at the hems
into -= axis * (into * axis).sum(1, keepdims=True)
into /= np.linalg.norm(into, axis=1, keepdims=True)
inner = cp[list(turned)] - into * 0.013 - axis * 0.005
rim_faces, rim_uv = [], []
where = {}
for f, u in zip(cloth, cloth_uv):
    for v, q in zip(f, u):
        where.setdefault(int(v), q)
for x, y in rim:
    rim_faces.append(np.array([y, x, turned[x], turned[y]]))
    rim_uv.append([where[y], where[x], where[x], where[y]])
cp = np.concatenate([cp, inner])
cw = np.concatenate([cw, cw[list(turned)]])
cm = np.concatenate([cm, cm[list(turned)]])

# ── Shoes: rings from the sole up to the collar, in the space of the foot ──
AROUND, UP = 36, 13
FOOT = poses.rest[J["foot.L"]]


def outline(t):
    """The sole seen from above; t from the heel, over the outside, to the toes, and back over the inside."""
    a = 2 * np.pi * t
    z = 0.0625 - 0.1425 * np.cos(a)
    s = np.clip((z + 0.080) / 0.285, 0, 1)
    outer = 0.036 + 0.021 * np.sin(np.pi * np.clip(s * 1.05 - 0.10, 0, 1) ** 1.25)
    inner = 0.034 + 0.016 * np.sin(np.pi * np.clip(s * 1.02, 0, 1) ** 2.1) - 0.005 * np.exp(-((s - 0.42) / 0.14) ** 2)
    width = np.where(np.sin(a) >= 0, outer, inner)
    return np.sign(np.sin(a)) * width * np.abs(np.sin(a)) ** 0.62, z


t = np.arange(AROUND) / AROUND
x, z = outline(t)
s = (z + 0.080) / 0.285
spring = 0.014 * np.clip((s - 0.68) / 0.32, 0, 1) ** 2  # the tip lifts off the floor
rings, kinds = [], []
centre = np.array([0.003, 0.0625])


def ring(inset, y, kind):
    r = np.stack([(x - centre[0]) * (1 - inset / 0.05) + centre[0], np.full(AROUND, y) + spring, (z - centre[1]) * (1 - inset / 0.14) + centre[1]], 1)
    rings.append(r), kinds.append(kind)


ring(0.0045, -0.0800, SOLE), ring(0.0008, -0.0775, SOLE), ring(0.0, -0.0700, SOLE), ring(0.0016, -0.0660, SOLE), ring(0.0, -0.0620, SOLE), ring(0.0010, -0.0490, SOLE), ring(0.0042, -0.0470, SHOE)
angle = 2 * np.pi * t
collar = np.stack([0.0405 * np.sin(angle), 0.030 + 0.012 * np.cos(angle) ** 2 * (np.cos(angle) > 0) + 0.018 * np.clip(-np.cos(angle), 0, 1) - 0.010 * np.abs(np.sin(angle)) ** 2, -0.006 - 0.0540 * np.cos(angle)], 1)
base = rings[-1]
ahead = np.clip(-np.cos(angle), 0, 1)
bulge = base * [1.03, 1, 1] + np.stack([0 * t, 0.030 + 0.020 * (1 - ahead), -0.010 * ahead], 1)
shoulder = np.stack([collar[:, 0] * 1.18, collar[:, 1] - 0.030 + 0.004 * ahead, collar[:, 2] * 1.0 + 0.052 * ahead ** 2 - 0.006 * (1 - ahead)], 1)
for v in np.linspace(0, 1, UP + 1)[1:]:
    u = 1 - v
    rings.append(base * u ** 3 + bulge * 3 * u * u * v + shoulder * 3 * u * v * v + collar * v ** 3), kinds.append(SHOE)
rings.append(collar * [0.90, 1, 0.92] + [0, 0.003, 0]), kinds.append(SHOE)
rings.append(collar * [0.80, 1, 0.84] + [0, -0.012, 0]), kinds.append(SHOE)
sp = np.concatenate(rings)
shoe_faces, shoe_uv, shoe_kind = [], [], []
for r in range(len(rings) - 1):
    for i in range(AROUND):
        k = (i + 1) % AROUND
        shoe_faces.append(np.array([r * AROUND + i, r * AROUND + k, (r + 1) * AROUND + k, (r + 1) * AROUND + i])[::-1])
        shoe_uv.append([[i / AROUND, r], [(i + 1) / AROUND, r], [(i + 1) / AROUND, r + 1], [i / AROUND, r + 1]][::-1])
        shoe_kind.append(SOLE if kinds[r + 1] == SOLE else SHOE)
for i in range(AROUND // 2):  # under the sole
    quad = [i, i + 1, (AROUND - i - 1) % AROUND, (AROUND - i) % AROUND]
    quad = list(dict.fromkeys(quad))
    shoe_faces.append(np.array(quad))
    shoe_uv.append([[-1.0, -1.0]] * len(quad))
    shoe_kind.append(SOLE)
bendy = np.clip((sp[:, 2] - 0.085) / 0.055, 0, 1)
bendy = bendy * bendy * (3 - 2 * bendy)
sw = np.zeros((len(sp), len(columns)))
sw[:, columns.index("foot.L")], sw[:, columns.index("toes.L")] = 1 - bendy, bendy
shoe = sp @ FOOT[:3, :3].T + FOOT[:3, 3]

# ── What is left of the skin ──
rows = np.linalg.inv(poses.rest[J["shin.L"]])
low = -(p @ rows[:3, :3].T + rows[:3, 3])[:, 1]
hidden = np.zeros(len(p), bool)
hidden[ids] = True
# It goes on for a few centimetres under the waist and the hems, which move a little away from it.
hidden[ids] = ~border[: len(ids)] & np.where(p[ids, 1] > 0.9, p[ids, 1] < WAIST - 0.022, down[ids] < HEM - 0.045)
deep = (low > 0.418) & (p[:, 1] < 0.2)
# Under the clothes the skin sits a little deeper, so that it never shows through.
pn = normals(p, F, middle)
p[ids] -= pn[ids] * 0.004
# And where the cloth was pulled flat, the skin gives way.
for _ in range(3):
    out = ((p[ids] - cp[: len(ids)]) * cn[: len(ids)]).sum(1)
    p[ids] -= cn[: len(ids)] * np.maximum(out + 0.006, 0)[:, None]
    p[ids[cm[: len(ids)]], 0] = 0
ankle = np.clip((low - 0.372) / 0.03, 0, 1) * (p[:, 1] < 0.2)
q = p @ rows[:3, :3].T + rows[:3, 3]
q[:, 0] *= 1 - 0.18 * ankle
q[:, 2] = (q[:, 2] - 0.004) * (1 - 0.18 * ankle) + 0.004
p = np.where((p[:, 1] < 0.2)[:, None], (q - rows[:3, 3]) @ rows[:3, :3], p)
old_head = np.array([ANIME and (c := p[f].mean(0))[1] > 1.625 and abs(c[0]) < 0.13 for f in F])
left = [i for i, f in enumerate(F) if not hidden[f].all() and not deep[f].all() and not old_head[i]]
SF, SU, ST = [F[i] for i in left], [U[i] for i in left], [T[i] for i in left]

# ── Everything together ──
P, W, M = [p, cp, shoe], [weights, cw, sw], [middle, cm, np.zeros(len(shoe), bool)]
offsets = [0, len(p), len(p) + len(cp)]
G = SF + [f + offsets[1] for f in cloth + rim_faces] + [f + offsets[2] for f in shoe_faces]
V = SU + cloth_uv + rim_uv + shoe_uv
sock = [SOCK if (low[f].mean() > 0.330 and p[f, 1].max() < 0.3) else SKIN for f in SF]
K = sock + [SHORTS] * (len(cloth) + len(rim_faces)) + shoe_kind
L = ST + [(5, 9)] * (len(cloth) + len(rim_faces)) + [(9, 9)] * len(shoe_faces)
if ANIME:
    for file, k in (("anime_head", HEAD), ("anime_hair", HAIR)):
        z = np.load(WORK / f"{file}.npz")
        q, w = z["p"], np.zeros((len(z["p"]), len(columns)))
        w[:, columns.index("head")] = 1
        G += [f + sum(map(len, P)) for f in z["quads"]]
        V += [u + [12, 0] if k == HEAD else u for u in z["uv"]]
        K += [k] * len(z["quads"])
        L += [(12, k)] * len(z["quads"])
        P.append(q), W.append(w), M.append(z["middle"] if k == HEAD else np.zeros(len(q), bool))
    below = np.concatenate([ids, ids[list(turned)]])
    rest_of = sum(map(len, P)) - len(p) - len(below)
    muscle, muscle_own = np.concatenate([muscle, muscle[below], np.full(rest_of, -1)]), np.concatenate([muscle_own, muscle_own[below], np.zeros(rest_of)])
P, W, M = np.concatenate(P), np.concatenate(W), np.concatenate(M)
used = np.zeros(len(P), bool)
used[np.concatenate(G)] = True
number = np.cumsum(used) - 1
G = [number[f] for f in G]
full = np.concatenate([np.arange(len(p)), np.full(len(P) - len(p), -1)])
np.savez(WORK / ("anime.npz" if ANIME else "body.npz"), co=P[used], sculpt=sculpt[np.maximum(full[used], 0)], weights=W[used], middle=M[used], corner=np.concatenate(G), total=np.array([len(f) for f in G]),
         uv=np.concatenate([np.array(u, float) for u in V]), kind=np.array(K), part=np.array(L), columns=np.array(columns),
         fingers=d["fingers"], closed=d["closed"], opened=d["opened"], **({"who": muscle[used], "own": muscle_own[used]} if ANIME else {}))
print("half:", int(used.sum()), "points", len(G), "faces, of which shorts", len(cloth), "shoe", len(shoe_faces))
