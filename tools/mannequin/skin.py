"""The skeleton of the mannequin on the Python side: fits the model to it, and moves the skin the way the app does."""
import itertools
import json
from pathlib import Path

import numpy as np

HERE = Path(__file__).parent
WORK = HERE / "work"

FINGERS = [f"{f}{i}" for f in ("thumb", "index", "middle", "ring", "little") for i in range(3)]


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def across(v, axis):
    return unit(np.asarray(v, float) - axis * np.dot(v, axis))


def along(y, z):
    """Columns x, y, z: y along [y], z as close as possible to [z]. Same as M3.along in the app."""
    up = unit(y)
    front = across(z, up)
    return np.stack([np.cross(up, front), up, front], 1)


def turn(blender):
    """From Blender's axes (z up, y to the back) to the app's (y up, z to the front)."""
    p = np.asarray(blender, float)
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], -1)


def matrix(r, o, s=(1, 1, 1)):
    m = np.eye(4)
    m[:3, :3] = r * np.asarray(s, float)
    m[:3, 3] = o
    return m


def read_joint(row):
    row = np.array(row)
    return matrix(row[:9].reshape(3, 3).T, row[9:12], row[12:15])


class Poses:
    """What app/tool/poses.dart wrote."""

    def __init__(self, path=WORK / "poses.json"):
        d = json.loads(Path(path).read_text())
        self.names, self.moves, self.palm = d["joints"], d["moves"], np.array(d["palm"])
        self.rest = np.stack([read_joint(r) for r in d["rest"]])
        self.ease = np.stack([read_joint(r) for r in d["ease"]]) if "ease" in d else None
        self.solids = [(np.array(s["points"]).reshape(-1, 3), np.array(s["triangles"]).reshape(-1, 3)) for s in d["solids"]]


def poses_of(who=""):
    """The man and the woman are not built like the others, see Actor.build in the app."""
    return Poses(WORK / (f"poses_{who}.json" if who in ("man", "woman") else "poses.json"))


def mirror(m):
    d = np.diag([-1.0, 1, 1, 1])
    return d @ m @ d


def skin_matrices(joints, rest):
    return joints @ np.linalg.inv(rest)


def deform(points, index, weight, matrices, normals=None):
    m = (matrices[index] * weight[..., None, None]).sum(1)
    p = np.einsum("nij,nj->ni", m[:, :3, :3], points) + m[:, :3, 3]
    if normals is None:
        return p
    n = np.einsum("nij,nj->ni", m[:, :3, :3], normals)
    return p, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


# ── Fingers: where each one points when the hand is open, and closed around a bar ──

def finger_frames(bones, palm_to_model):
    """Frames of the 15 finger joints as sculpted, in the space of the hand."""
    out = []
    for name in FINGERS:
        a, b = bones[name]
        a, b = palm_to_model(a), palm_to_model(b)
        side = np.array([1.0, 0, 0]) if not name.startswith("thumb") else unit([0.25, 0.35, -0.9])
        out.append(matrix(along(a - b, np.cross(across(side, unit(a - b)), unit(a - b))), a))
    return np.stack(out)


# Angle of each phalanx from the line of the hand, towards the palm, in degrees; and how far it leans to the thumb.
FIST = {"index": (62, 158, 208), "middle": (66, 164, 214), "ring": (70, 168, 218), "little": (74, 168, 216)}
OPEN = {"index": (4, 10, 14), "middle": (3, 9, 13), "ring": (4, 10, 14), "little": (6, 13, 18)}
LEAN = {"index": 5, "middle": 1, "ring": -4, "little": -10}
THUMB_FIST = ((0.62, -0.62, 0.55), (0.10, -0.62, 0.78), (-0.62, -0.42, 0.66))
THUMB_OPEN = ((0.72, -0.62, 0.30), (0.62, -0.74, 0.22), (0.52, -0.84, 0.12))


def hand_shape(frames, lengths, closed):
    """The same joints, posed. [lengths] of the phalanges."""
    out = []
    for f, finger in enumerate(("thumb", "index", "middle", "ring", "little")):
        at = frames[f * 3][:3, 3]
        for i in range(3):
            if finger == "thumb":
                way = unit((THUMB_FIST if closed else THUMB_OPEN)[i])
                side = unit([0.25, 0.35, -0.9]) if not closed else unit([0.2, 0.75, 0.62])
                r = along(-way, np.cross(across(side, -way), -way))
            else:
                a = np.radians((FIST if closed else OPEN)[finger][i])
                lean = np.radians(LEAN[finger] * (0.25 if closed else 1))
                way = np.array([np.sin(lean), -np.cos(a) * np.cos(lean), np.sin(a) * np.cos(lean)])
                r = along(-way, np.cross(across([1.0, 0, 0], -way), -way))
            out.append(matrix(r, at))
            at = at + way * lengths[f * 3 + i]
    return np.stack(out)


class Skin:
    """The fitted body, ready to pose."""

    def __init__(self, poses, path=WORK / "body.npz"):
        d = np.load(path)
        self.poses, self.half, self.columns = poses, d["co"], list(d["columns"])
        self.fingers, self.closed, self.opened = d["fingers"], d["closed"], d["opened"]
        self.weights = d["weights"]
        total, corner = d["total"], d["corner"]
        start = np.concatenate([[0], np.cumsum(total)[:-1]])
        self.faces = [corner[s:s + t] for s, t in zip(start, total)]
        self.middle = d["middle"]
        self.kind = d["kind"]
        self.rest = self.matrices(poses.rest, None)

    def matrices(self, joints, closed):
        """All joints: the app's, and the fingers, which follow the hand. [closed]: per side, None for the sculpted hand."""
        names, n = self.poses.names, len(self.poses.names)
        at = {k: joints[i] for i, k in enumerate(names)}
        out = []
        for c in self.columns:
            base, side = (c[:-2], c[-1]) if c[-2:] in (".L", ".R") else (c, "")
            if base in FINGERS:
                local = (self.fingers if closed is None else self.closed if closed["LR".index(side)] else self.opened)[FINGERS.index(base)]
                out.append(at[f"hand.{side}"] @ (local if side == "L" else mirror(local)))
            else:
                out.append(at[c])
        return np.stack(out)

    def whole(self):
        """Both halves: points, weights, faces."""
        flip = [self.columns.index(c[:-1] + ("R" if c[-1] == "L" else "L")) if c[-2:] in (".L", ".R") else i for i, c in enumerate(self.columns)]
        n = len(self.half)
        other = np.arange(n) + n
        other[self.middle] = np.flatnonzero(self.middle)
        p = np.concatenate([self.half, self.half * [-1, 1, 1]])
        w = np.concatenate([self.weights, self.weights[:, flip]])
        faces = self.faces + [other[f][::-1] for f in self.faces]
        return p, w, faces

    def posed(self, frame):
        joints = np.stack([read_joint(r) for r in frame["joints"]])
        m = self.matrices(joints, [not o for o in frame["open"]]) @ np.linalg.inv(self.rest)
        p, w, faces = self.whole()
        return deform(p, np.tile(np.arange(w.shape[1]), (len(p), 1)), w, m), faces


# ── A graphics chip moves each point with four joints at most ──

def _fit(points, weights, moves, cost, most=9, loyal=1e-5):
    """Per point, the joints within the cost of 4 that move it most nearly the way [weights] do, and how much each one counts."""
    n, near = len(points), np.argsort(-weights, 1)[:, :most]
    w = np.take_along_axis(weights, near, 1)
    seen = np.einsum("fjab,nb->njfa", moves[:, :, :3, :3], points, optimize=True) + moves[None, :, :, :3, 3].transpose(0, 2, 1, 3)
    seen = np.take_along_axis(seen, near[:, :, None, None], 1).reshape(n, most, -1)
    off = seen - np.einsum("nj,njk->nk", w, seen)[:, None]
    g = np.einsum("nik,njk->nij", off, off) / len(moves) + loyal * np.eye(most)
    best, out = np.full(n, np.inf), np.zeros((n, most))
    for size in (1, 2, 3, 4):
        for some in itertools.combinations(range(most), size):
            some = list(some)
            fits = (cost[near[:, some]].sum(1) <= 4) & (w[:, some] > 0).all(1)
            if not fits.any():
                continue
            i = np.flatnonzero(fits)
            a, pull = g[i][:, some][:, :, some], loyal * w[i][:, some]
            one, two = np.linalg.solve(a, np.ones((len(i), size, 1)))[..., 0], np.linalg.solve(a, pull[..., None])[..., 0]
            x = two + one * ((1 - two.sum(1)) / one.sum(1))[:, None]
            error = np.einsum("ni,nij,nj->n", x, a, x) - 2 * (x * pull).sum(1)
            better = (x >= 0).all(1) & (error < best[i])
            best[i[better]] = error[better]
            out[i[better]] = 0
            out[np.ix_(i[better], some)] = x[better]
    all_ = np.zeros_like(weights)
    np.put_along_axis(all_, near, out, 1)
    return all_


def _both(points, weights, names, flip, moves):
    """[_fit] for points that both halves share."""
    left, right = np.flatnonzero(flip > np.arange(len(names))), flip[flip > np.arange(len(names))]
    both, joined, cost = weights.copy(), moves.copy(), np.ones(len(names))
    both[:, left] += both[:, right]
    both[:, right] = 0
    joined[:, left] = (moves[:, left] + moves[:, right]) / 2
    cost[left] = 2
    both = _fit(points, both, joined, cost)
    both[:, left] /= 2
    both[:, right] = both[:, left]
    return both


def four(points, weights, middle, columns, moves):
    """The four joints of each point, and their weights. [moves]: matrices of all joints in many poses, to choose the best four by."""
    names = [str(c) for c in columns]
    flip = np.array([names.index(c[:-1] + ("R" if c[-1] == "L" else "L")) if c[-2:] in (".L", ".R") else i for i, c in enumerate(names)])
    out = np.zeros_like(weights)
    for part in np.array_split(np.flatnonzero(~middle), 12):
        out[part] = _fit(points[part], weights[part], moves, np.ones(len(names)))
    # On the middle line left and right count the same, or the two halves would part.
    if middle.any():
        out[middle] = _both(points[middle], weights[middle], names, flip, moves)
    order = np.argsort(-out, 1, kind="stable")[:, :4]
    top = np.take_along_axis(out, order, 1)
    return order, top / top.sum(1, keepdims=True)
