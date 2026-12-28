"""Step 2. Fits the model to the skeleton of the app and spreads the skin over all its joints. Writes work/fit.npz.
With "man" or "woman" behind it, does the same for work/man_model.npz or work/woman_model.npz (people_head.py)."""
import sys

import numpy as np

from skin import FINGERS, WORK, across, along, deform, finger_frames, hand_shape, matrix, poses_of, turn, unit

SIZE = 1.09  # from the model to a man of 1.80 m
HAND = 1.02
WHO = next((a for a in sys.argv[1:] if a in ("man", "woman")), "")
BEFORE = WHO and WHO + "_"
HEAD, NECK = {"man": (0.97, 1.02), "woman": (0.955, 0.97)}.get(WHO, (SIZE, SIZE))  # drawn people have smaller heads

poses = poses_of(WHO)
d = dict(np.load(WORK / f"{BEFORE}model.npz"))
names = list(d["names"])
co = turn(d["co"])
heads, tails = turn(d["heads"]), turn(d["tails"])
bones = {n: (heads[i], tails[i]) for i, n in enumerate(names)}
J = {n: i for i, n in enumerate(poses.names)}
rest = poses.rest

# ── The left half, exactly symmetric about the middle ──
faces = [d["corner"][s:s + t] for s, t in zip(d["start"], d["total"])]
uvs = [d["uv"][s:s + t] for s, t in zip(d["start"], d["total"])]
keep = [i for i, f in enumerate(faces) if co[f, 0].mean() > 0]
middle = np.abs(co[:, 0]) < 3e-3
if WHO:
    middle = np.zeros((2, len(co)), bool)
    for f in faces:
        middle[int(co[f, 0].mean() > 0), f] = True
    middle = middle.all(0)
used = np.zeros(len(co), bool)
for i in keep:
    used[faces[i]] = True
number = np.cumsum(used) - 1
co[middle, 0] = 0
p = co[used]
w = d["weights"][used].astype(float)
faces = [number[faces[i]] for i in keep]
uvs = [uvs[i] for i in keep]
middle = middle[used]
print("half body:", len(p), "points", len(faces), "faces", int(middle.sum()), "in the middle")

# On the middle line both sides count the same.
flip = [names.index(n[:-1] + ("R" if n.endswith("L") else "L")) if n[-2:] in (".L", ".R") else i for i, n in enumerate(names)]
w[middle] = (w[middle] + w[middle][:, flip]) / 2
w /= w.sum(1, keepdims=True)

# ── From the model's bones to the app's ──
hip = np.array([0, 0.872, 0.0])
frames = {
    "pelvis": (matrix(np.eye(3), hip), (SIZE, 1.003, SIZE)),
    "abdomen": (matrix(np.eye(3), hip + [0, 0.100, 0]), (SIZE, 1.003, SIZE)),
    "chest": (matrix(np.eye(3), hip + [0, 0.250, 0]), (SIZE, 1.0, SIZE)),
    "neck": (matrix(np.eye(3), (0, 1.385, -0.008)), (SIZE, SIZE, SIZE)),
    "head": (matrix(np.eye(3), (0, 1.490, 0.016)), (SIZE, SIZE, SIZE)),
}
if WHO:
    # The same from her or his own joints: every length ends up as in the app.
    at = {n: bones[n][0][1] for n in ("abdomen", "chest", "neck", "head", "upper.L", "thigh.L")}
    low, mid, high = 0.100 / (at["abdomen"] - at["thigh.L"]), 0.150 / (at["chest"] - at["abdomen"]), 0.205 / (at["upper.L"] - at["chest"])
    frames = {
        "pelvis": (matrix(np.eye(3), (0, at["thigh.L"], 0)), (SIZE, low, SIZE)),
        "abdomen": (matrix(np.eye(3), (0, at["abdomen"], 0)), (SIZE, mid, SIZE)),
        "chest": (matrix(np.eye(3), (0, at["chest"], 0)), (SIZE, high, SIZE)),
        "neck": (matrix(np.eye(3), (0, at["neck"], -0.008)), (NECK, SIZE, NECK)),
        "head": (matrix(np.eye(3), (0, at["head"], 0.016)), (HEAD, HEAD, HEAD)),
    }


def model_side():
    s, e, h = (bones["upper.L"][0], bones["fore.L"][0], bones["hand.L"][0])
    k, a = bones["shin.L"][0], bones["foot.L"][0]
    t = bones["thigh.L"][0]
    pole = -(e - (s + h) / 2)
    front = k - (t + a) / 2
    palm = np.array([0.048, -0.0715, 0.047])
    thumb = np.array([0.04, 0.27, 0.96])
    y = -unit(palm)
    x = across(thumb, y)
    inner = bones["clavicle.L"][0]
    long = np.linalg.norm(rest[J["upper.L"]][:3, 3] - rest[J["clavicle.L"]][:3, 3]) / np.linalg.norm(s - inner) if WHO == "woman" else SIZE
    yield "clavicle", matrix(along(s - inner, [0, 0, 1]), inner), (SIZE, long, SIZE)
    yield "upper", matrix(along(s - e, pole), s), (SIZE * 1.03, 0.29 / np.linalg.norm(s - e), SIZE * 1.03)
    yield "fore", matrix(along(e - h, pole), e), (SIZE * 1.02, 0.26 / np.linalg.norm(e - h), SIZE * 1.02)
    yield "hand", matrix(np.stack([x, y, np.cross(x, y)], 1), h), (HAND,) * 3
    yield "thigh", matrix(along(t - k, front), t), (SIZE, 0.44 / np.linalg.norm(t - k), SIZE)
    yield "shin", matrix(along(k - a, front), k), (SIZE * 1.02, 0.43 / np.linalg.norm(k - a), SIZE * 1.02)
    yield "foot", matrix(along([0, 1, 0], [0.2, 0, 1]), a), (SIZE,) * 3


for n, f, s in model_side():
    frames[n + ".L"] = (f, s)
D = np.diag([-1.0, 1, 1, 1])
move = np.zeros((len(names), 4, 4))
to_hand = np.linalg.inv(frames["hand.L"][0])
for i, n in enumerate(names):
    key = n
    if n[:-3] in ("thumb", "index", "middle", "ring", "little"):
        key = "hand" + n[-2:]
    right = key.endswith(".R")
    source, scale = frames[key[:-1] + "L" if right else key]
    m = rest[J[key[:-1] + "L" if right else key]] @ np.diag([*scale, 1]) @ np.linalg.inv(source)
    move[i] = D @ m @ D if right else m
everything = np.tile(np.arange(len(names)), (len(p), 1))
fitted = deform(p, everything, w, move)
fitted[middle, 0] = 0

# ── Weights on the joints of the app ──
new = np.zeros((len(p), len(poses.names) + 2 * len(FINGERS)))
order = [n for n in poses.names if not n[-2:] in (".L", ".R")]
side_names = [n[:-2] for n in poses.names if n.endswith(".L")]
S = len(side_names) + len(FINGERS)
column = {n: i for i, n in enumerate(order)}
for k, s in enumerate("LR"):
    for i, n in enumerate(side_names + FINGERS):
        column[f"{n}.{s}"] = len(order) + k * S + i
for i, n in enumerate(names):
    new[:, column[n]] = w[:, i]


def smooth(values, rounds, amount=0.5):
    """Evens out weights between neighbours."""
    a, b = [], []
    for f in faces:
        for i in range(len(f)):
            a.append(f[i]), b.append(f[(i + 1) % len(f)])
    a, b = np.array(a + b), np.array(b + a)
    count = np.bincount(a, minlength=len(values))[:, None]
    for _ in range(rounds):
        total = np.zeros_like(values)
        np.add.at(total, a, values[b])
        values = values * (1 - amount) + amount * total / count
    return values


hands = [column[f"{n}.L"] for n in ["hand", *FINGERS]]
stay = np.clip((new[:, hands].sum(1) - 0.05) / 0.3, 0, 1)[:, None]
# Shoulders and hips turn the most: their skin must take up the turn over a wide area.
joint = lambda n: rest[J[n]][:3, 3]
wide = np.clip(1.5 - np.linalg.norm(fitted - joint("upper.L") + [0.02, 0.06, 0], axis=1) / 0.13, 0, 1)
wide = np.maximum(wide, np.clip(1.4 - np.linalg.norm(fitted - joint("thigh.L"), axis=1) / 0.13, 0, 1))[:, None]
soft, softer = smooth(new, 12), smooth(new, 60)
new = new * stay + (soft * (1 - wide) + softer * wide) * (1 - stay)
other_side = [column[n[:-1] + ("R" if n.endswith("L") else "L")] if n[-2:] in (".L", ".R") else column[n] for n in column]


def even():
    new[middle] = (new[middle] + new[middle][:, other_side]) / 2


even()


def fold(near, far, joint):
    """Gives the middle of a bend to a joint that turns half as much."""
    near, far = [column[n] for n in near], [column[n] for n in far]
    a, b = new[:, near].sum(1), new[:, far].sum(1)
    total = a + b
    x = np.where(total > 1e-6, b / np.maximum(total, 1e-6), 0)
    new[:, near] *= np.where(x < 1, np.maximum(0, 1 - 2 * x) / np.maximum(1 - x, 1e-6), 0)[:, None]
    new[:, far] *= np.where(x > 0, np.maximum(0, 2 * x - 1) / np.maximum(x, 1e-6), 0)[:, None]
    new[:, column[joint]] += total * (1 - np.abs(2 * x - 1))


for s in "LR":
    fold(["pelvis", "abdomen", "chest", "neck", f"clavicle.{s}"], [f"{n}.{s}" for n in ["upper", "fore", "hand", *FINGERS]], f"shoulder.{s}")
    fold(["pelvis", "abdomen", f"clavicle.{s}"], [f"{n}.{s}" for n in ["thigh", "shin", "foot"]], f"hip.{s}")
fold(["upper.L"], ["fore.L"], "elbow.L")
fold(["thigh.L"], ["shin.L"], "knee.L")

even()

# The twist of the forearm grows along it.
at = np.linalg.inv(rest[J["fore.L"]])
y = -(np.einsum("ij,nj->ni", at[:3, :3], fitted) + at[:3, 3])[:, 1] / 0.26
t = np.clip((y - 0.08) / 0.84, 0, 1)
f = new[:, column["fore.L"]].copy()
new[:, column["fore.L"]] = f * np.maximum(0, 1 - 2 * t)
new[:, column["twist.L"]] = f * (1 - np.abs(2 * t - 1))
new[:, column["wrist.L"]] = f * np.maximum(0, 2 * t - 1)

# ── Fingers ──
hand = rest[J["hand.L"]]


def in_hand(q):
    v = to_hand[:3, :3] @ q + to_hand[:3, 3]
    return v * HAND


local = finger_frames({n[:-2]: bones[n] for n in names if n[-2:] == ".L"}, in_hand)
lengths = [np.linalg.norm(in_hand(bones[n + ".L"][1]) - in_hand(bones[n + ".L"][0])) for n in FINGERS]
closed, opened = hand_shape(local, lengths, True), hand_shape(local, lengths, False)

np.savez(WORK / f"{BEFORE}fit.npz", co=fitted, sculpt=p, bone_weights=w, bone_moves=move, corner=np.concatenate(faces), total=np.array([len(f) for f in faces]), uv=np.concatenate(uvs), middle=middle,
         used=np.flatnonzero(used), weights=new / new.sum(1, keepdims=True), columns=np.array(list(column)), fingers=local, closed=closed, opened=opened)
print("height", fitted[:, 1].max().round(3), "lowest", fitted[:, 1].min().round(3), "joints", len(column), "widest hand", fitted[:, 0].max().round(3))
