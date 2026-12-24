"""Makes a model somebody brings into a figure for the app, for their own use: python own_figure.py model.glb

The model stands upright with its arms spread and its palms down; it needs no skeleton. The result, model.palier, is chosen in the app, in the
profile, and kept in the account of whoever chose it, for them alone: licences of such models rarely allow publishing a changed copy, so
nothing here puts it into the app or on the website. Needs work/surface.npz and work/anime_body.npz (see the README), and Blender (BLENDER=<path>)."""
import io
import json
import os
import re
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage, sparse
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation

from mesh import even, normals
from muscles import REGIONS
from own_model import read, upright
from skin import FINGERS, HERE, WORK, Poses, Skin, along, finger_frames, four, hand_shape, read_joint, unit

SIZE, CROTCH = 1536, 0.80


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def weld(p, step=2e-4):
    _, first, back = np.unique(np.round(p / step).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    return p[first], back.ravel()


def sheets(tri):
    """New numbers for the corners: surfaces that touch in one point only, like two trouser legs, no longer share it. And the old number of each."""
    a, b = np.arange(tri.size), np.arange(tri.size).reshape(-1, 3)[:, [1, 2, 0]].ravel()
    p, q = tri.ravel()[a], tri.ravel()[b]
    a, b = np.where(p < q, a, b), np.where(p < q, b, a)
    order = np.lexsort((np.maximum(p, q), np.minimum(p, q)))
    a, b = a[order], b[order]
    same = np.flatnonzero((tri.ravel()[a][1:] == tri.ravel()[a][:-1]) & (tri.ravel()[b][1:] == tri.ravel()[b][:-1]))
    one, two = np.r_[a[same], b[same]], np.r_[a[same + 1], b[same + 1]]
    _, new = sparse.csgraph.connected_components(sparse.csr_matrix((np.ones(len(one)), (one, two)), shape=(tri.size,) * 2), directed=False)
    old = np.empty(new.max() + 1, int)
    old[new] = tri.ravel()
    return new.reshape(-1, 3), old


def links(tri, n):
    """Which points are neighbours."""
    a, b = tri.ravel(), np.roll(tri, -1, 1).ravel()
    return (sparse.csr_matrix((np.ones(2 * len(a)), (np.r_[a, b], np.r_[b, a])), shape=(n, n)) > 0).astype(float)


def groups(near):
    """The numbers of the points that hang together, group by group."""
    count, which = sparse.csgraph.connected_components(near, directed=False)
    return np.split(np.argsort(which, kind="stable"), np.cumsum(np.bincount(which, minlength=count))[:-1])


def section(p, tri, axis, at, keep):
    """Where a flat cut goes through the surface; only edges with both ends where [keep] says yes."""
    e = p[tri[:, [[0, 1], [1, 2], [2, 0]]]].reshape(-1, 2, 3)
    e = e[keep(e).all(1)]
    a, b = e[:, 0], e[:, 1]
    m = ((a[:, axis] - at) * (b[:, axis] - at) <= 0) & (a[:, axis] != b[:, axis])
    a, b = a[m], b[m]
    return a + (b - a) * ((at - a[:, axis]) / (b[:, axis] - a[:, axis]))[:, None]


def centre(q):
    return (q.max(0) + q.min(0)) / 2


def corner_normals(p, tri, crease=55):
    """A direction for every corner of every triangle: round where the surface is, with an edge where it folds. And one per point, or none on a fold."""
    e = p[tri]
    flat = np.cross(e[:, 1] - e[:, 0], e[:, 2] - e[:, 0])
    flat /= np.maximum(np.linalg.norm(flat, axis=1, keepdims=True), 1e-12)
    a, b = unit(np.roll(e, -1, 1) - e + 1e-12), unit(np.roll(e, 1, 1) - e + 1e-12)
    wide = np.arccos(np.clip((a * b).sum(-1), -1, 1))
    out, whole, limit = np.empty((len(tri), 3, 3)), np.zeros((len(p), 3)), np.cos(np.radians(crease))
    order = np.argsort(tri.ravel(), kind="stable")
    for group in np.split(order, np.flatnonzero(np.diff(tri.ravel()[order])) + 1):
        f, k = group // 3, group % 3
        near = (flat[f] @ flat[f].T > limit) * wide[f, k][None]
        out[f, k] = unit(near @ flat[f] + flat[f] * 1e-6)
        mean = unit((wide[f, k][:, None] * flat[f]).sum(0) + 1e-12)
        if (flat[f] @ flat[f].T).min() > 0.3:
            whole[tri[f[0], k[0]]] = mean
    return out, whole


def divide(p, tri, extra, origin, longest):
    """Halves every edge longer than [longest] says, until none is left. [extra] goes along, corner by corner."""
    while True:
        a, b = tri, np.roll(tri, -1, 1)
        long = np.linalg.norm(p[a] - p[b], axis=2) > longest((p[a] + p[b]) / 2)
        if not long.any():
            return p, tri, extra, origin
        key = np.minimum(a, b).astype(np.int64) * len(p) + np.maximum(a, b)
        found, back = np.unique(key[long], return_inverse=True)
        half = np.full(tri.shape, -1)
        half[long] = len(p) + back.ravel()
        p = np.concatenate([p, (p[found // len(p)] + p[found % len(p)]) / 2])
        six, more = np.concatenate([tri, half], 1), np.concatenate([extra, (extra + np.roll(extra, -1, 1)) / 2], 1)
        T, E, O = [], [], []

        def add(rows, corners):
            T.append(six[rows][:, corners]), E.append(more[rows][:, corners]), O.append(origin[rows])

        many = long.sum(1)
        add(many == 0, [0, 1, 2])
        for c in ([0, 3, 5], [3, 1, 4], [5, 4, 2], [3, 4, 5]):
            add(many == 3, c)
        for k in range(3):
            one, two = (many == 1) & long[:, k], (many == 2) & ~long[:, k]
            l, m = (k + 1) % 3, (k + 2) % 3
            add(one, [k, 3 + k, m]), add(one, [3 + k, l, m])
            add(two, [m, 3 + m, 3 + l]), add(two, [k, l, 3 + l]), add(two, [k, 3 + l, 3 + m])
        tri, extra, origin = np.concatenate(T), np.concatenate(E), np.concatenate(O)


def unwrap(p, tri):
    """Every triangle's own place on one square, found by Blender; the last answer is kept, for it takes a while."""
    asked, answer = WORK / "own_flat.npz", WORK / "own_flat.npy"
    if asked.exists() and answer.exists():
        last = np.load(asked)
        if np.array_equal(last["tri"], tri) and np.array_equal(last["p"], p):
            return np.load(answer)
    answer.unlink(missing_ok=True)
    np.savez(asked, p=p, tri=tri)
    blender = [os.environ.get("BLENDER", "blender"), "-b", "--factory-startup", "--disable-autoexec"]
    subprocess.run([*blender, "-P", str(HERE / "own_unwrap.py"), "--", str(asked), str(answer)], check=True, stdout=subprocess.DEVNULL)
    return np.load(answer)


class Arm:
    """The left arm and hand of the model, found by measuring, and the way from there to the resting arm of the app."""

    def __init__(self, p, tri, rest):
        arm = lambda e: (e[..., 1] > 1.2) & (e[..., 0] > 0.1)
        tip = p[p[:, 1] > 1.2][:, 0].max()
        at = lambda x: np.array([x, *centre(section(p, tri, 0, x, arm))[1:]])
        first = 0.205
        self.shoulder = np.array([first, *at(0.30)[1:]])
        self.elbow, self.wrist = at(first + 0.39 * (tip - first)), at(first + 0.745 * (tip - first))
        W, reach = self.wrist, tip - self.wrist[0]
        row = section(p, tri, 0, W[0] + 0.75 * reach, arm)[:, 2]
        back, front, knuckles = row.min(), row.max(), W[0] + 0.5 * reach
        fingers = lambda e: arm(e) & (e[..., 2] < front + 0.002)
        K = np.array([knuckles, centre(section(p, tri, 0, knuckles, fingers))[1], (back + front) / 2])
        # The hand: from wrist to knuckles, the palm down, the thumb in front.
        line = unit(K - W)
        palm = unit(-np.array([0, 1.0, 0]) + line * line[1])
        self.axes = np.stack([np.cross(-line, palm), -line, palm], 1)
        self.bones, self.lines = {}, []
        width = (front - back) / 4
        for f, name in enumerate(("index", "middle", "ring", "little")):
            high, low = front - f * width, front - (f + 1) * width
            mine = lambda e: arm(e) & (e[..., 2] < high + 0.002) & (e[..., 2] > low - 0.002) & (e[..., 0] > knuckles - 0.02)
            self._finger(p, tri, name, mine, knuckles, (0, 0.55, 0.78))
        self._finger(p, tri, "thumb", lambda e: arm(e) & (e[..., 2] > front + 0.002) & (e[..., 0] > W[0] + 0.012), W[0] + 0.19 * reach, (0, 0.45, 0.75))
        self.lines = [self.lines[-1], *self.lines[:-1]]
        self.front, self.knuckles = front, knuckles
        self.frames = finger_frames(self.bones, lambda q: self.axes.T @ (q - W))
        lengths = [np.linalg.norm(self.bones[n][1] - self.bones[n][0]) for n in FINGERS]
        self.closed, self.opened = hand_shape(self.frames, lengths, True), hand_shape(self.frames, lengths, False)

        # The way to the resting arm: a line through the joints, and how the flesh around it turns.
        S, E = self.shoulder, self.elbow
        s_, e_, w_ = (rest[n][:3, 3] for n in ("upper.L", "fore.L", "hand.L"))
        way = lambda a, b, c, d: along(c - d, [0, 0, 1.0]) @ along(a - b, [0, 0, 1.0]).T
        upper, fore, hand = way(S, E, s_, e_), way(E, W, e_, w_), rest["hand.L"][:3, :3] @ self.axes.T
        a, b = hand @ unit(W - E), unit(w_ - e_)
        turn = np.cross(a, b)
        wrist = Rotation.from_rotvec(unit(turn) * np.arctan2(np.linalg.norm(turn), a @ b)).as_matrix() @ hand  # along the forearm, rolled like the hand
        print("forearm rolls by", np.degrees(np.linalg.norm(Rotation.from_matrix(wrist @ fore.T).as_rotvec())).round(), "degrees")
        self.x = np.arange(0, tip + 0.05, 0.0005)
        between = lambda one, two, k: Rotation.from_rotvec(Rotation.from_matrix(two @ one.T).as_rotvec() * k[:, None]).as_matrix() @ one
        r = between(np.eye(3), upper, smooth(S[0] - 0.06, S[0] + 0.08, self.x))
        for start, end, one, two in ((E[0] - 0.035, E[0] + 0.035, upper, fore), (E[0] + 0.035, W[0] - 0.025, fore, wrist), (W[0] - 0.025, W[0] + 0.015, wrist, hand)):
            m = self.x > start
            r[m] = between(one, two, smooth(start, end, self.x[m]))
        self.turn = r
        inside = S - [0.06, 0, 0]
        self.line = np.stack([np.interp(self.x, [0, S[0], E[0], W[0]], [S[k], S[k], E[k], W[k]]) for k in range(3)], 1)
        self.line[:, 0] = self.x
        goal = np.stack([np.interp(self.x, [inside[0], S[0], E[0], W[0]], [inside[k], s_[k], e_[k], w_[k]]) for k in range(3)], 1)
        m = self.x < inside[0]
        goal[m] = self.line[m]
        soft = ndimage.gaussian_filter1d(goal, 36, axis=0, mode="nearest")
        k = (smooth(S[0] - 0.05, S[0] - 0.02, self.x) * (1 - smooth(S[0] + 0.05, S[0] + 0.09, self.x)))[:, None]
        goal = goal * (1 - k) + soft * k
        m = self.x > W[0]
        goal[m] = w_ + (self.line[m] - W) @ hand.T
        self.goal = goal

    def _finger(self, p, tri, name, mine, start, parts):
        q = p[np.unique(tri)]
        q = q[mine(q) & (q[:, 0] > start)]
        end = q[:, 0].max()
        joints = [np.array([x, *centre(section(p, tri, 0, x, mine))[1:]]) for x in (start + t * (end - start) for t in parts)] + [centre(q[q[:, 0] > end - 0.012])]
        self.lines.append(np.array(joints))
        for i in range(3):
            self.bones[f"{name}{i}"] = (joints[i], joints[i + 1])

    def rest(self, p, n, still):
        """Points and directions of the left side, brought to the resting pose, but not those that keep [still]."""
        i = np.clip(np.round(p[:, 0] / 0.0005).astype(int), 0, len(self.x) - 1)
        q = self.goal[i] + np.einsum("nij,nj->ni", self.turn[i], p - self.line[i])
        m = np.einsum("nij,nj->ni", self.turn[i], n)
        # What hangs below the armpit belongs to the trunk.
        low = np.interp(p[:, 0], [0.20, 0.30], [1.285, 1.20])
        k = (smooth(low, low + 0.05, p[:, 1]) * (1 - still))[:, None]
        return p + (q - p) * k, unit(n + (m - n) * k)

    def fingers(self, p, near, weights, columns):
        """The hand moves with its joint, and each finger with its own three. [near]: which points are neighbours."""
        k = smooth(self.wrist[0] - 0.022, self.wrist[0] + 0.012, p[:, 0]) * (p[:, 1] > 1.2)
        weights *= (1 - k)[:, None]
        hand = k.copy()
        # From the tips inward: what hangs together belongs to one finger, until two of them meet. The rest goes to the nearest one along the skin.
        mine = np.flatnonzero(k > 0.99)
        q, near = p[mine], near[mine][:, mine]
        which = np.full(len(q), -1)
        to_line = lambda at: min(range(5), key=lambda f: np.linalg.norm(self.lines[f] - at, axis=1).min())
        for cut in np.arange(q[:, 0].max() - 0.004, self.lines[0][0, 0], -0.002):
            on = np.flatnonzero(q[:, 0] > cut)
            for c in groups(near[on][:, on]):
                found = np.unique(which[on[c]])
                found = found[found >= 0]
                if len(found) < 2:
                    which[on[c]] = found[0] if len(found) else to_line(q[on[c][q[on[c], 0].argmax()]])
        a, b = near.nonzero()
        roads = sparse.csr_matrix((np.linalg.norm(q[a] - q[b], axis=1) + 1e-6, (a, b)), shape=near.shape)
        _, _, first = sparse.csgraph.dijkstra(roads, indices=np.flatnonzero(which >= 0), min_only=True, return_predecessors=True)
        whose = np.full(len(p), -1)
        whose[mine] = np.where(first >= 0, which[np.maximum(first, 0)], -1)
        for f, l in enumerate(self.lines):
            m = whose == f
            on = [smooth(-soft, soft, (p[m] - l[i]) @ unit(l[i + 1] - l[i])) for i, soft in enumerate((0.010, 0.007, 0.006))]
            if f == 0:  # the ball of the thumb stays with the palm
                way = unit(l[1] - l[0])
                off = p[m] - l[0]
                on[0] *= 1 - smooth(0.026, 0.038, np.linalg.norm(off - (off @ way)[:, None] * way, axis=1))
            on = [on[0], on[0] * on[1], on[0] * on[1] * on[2], 0]
            for i in range(3):
                weights[m, columns.index(f"{FINGERS[f * 3 + i]}.L")] = on[i] - on[i + 1]
            hand[m] = 1 - on[0]
        weights[:, columns.index("hand.L")] += hand


def specks(tri, p, of, muscle, least=0.003):
    """Which places belong to a patch of a muscle too small to mean anything, in square metres. [of]: the triangle of each place."""
    votes = np.bincount(of * 32 + muscle, minlength=len(tri) * 32).reshape(-1, 32)
    votes[:, 0] //= 4
    mine, small = votes.argmax(1), np.zeros(len(tri), bool)
    size = np.linalg.norm(np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]]), axis=1) / 2
    for m in range(1, 32):
        some = np.flatnonzero(mine == m)
        if len(some):
            _, patch = sparse.csgraph.connected_components(links(tri[some], len(p)), directed=False)
            patch = patch[tri[some][:, 0]]
            small[some] = np.bincount(patch, size[some])[patch] < least
    return (small[of] & (muscle == mine[of])) | ((mine[of] == 0) & (muscle > 0))


def around_arm(p, n, joints):
    """Which points are on the arm, and all of them as if the arm were a thin pipe: there, a place is only how far along and on which side of the
    bone it is, so that thick and thin arms compare."""
    s, e, w = joints
    foot, near = None, np.full(len(p), 9.0)
    for a, b in ((s, e), (e, w)):
        t = np.clip((p - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
        at = a + t[:, None] * (b - a)
        far = np.linalg.norm(p - at, axis=1)
        foot = at if foot is None else np.where((far < near)[:, None], at, foot)
        near = np.minimum(far, near)
    way = unit(p - foot + 1e-9)
    return (near < 0.125) & ((way * n).sum(1) > 0.15) & (p[:, 0] > 0.13), foot + way * 0.05


def octa(v):
    v = v / np.abs(v).sum(1, keepdims=True)
    lower = v[:, 2] < 0
    xy = v[:, :2].copy()
    xy[lower] = (1 - np.abs(v[lower][:, [1, 0]])) * np.where(v[lower][:, :2] >= 0, 1, -1)
    return np.round(xy * 32767).astype("<i2")


def make(path):
    credits, P, U, T, part, pictures, _ = read(path)
    P = upright(P)
    p, ids = weld(P)
    tri = ids[T]
    good = (tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 2] != tri[:, 0])
    T, part = T[good], part[good]
    tri, old = sheets(tri[good])
    p = p[old]
    # Below the crotch every surface belongs to one leg, even where trouser legs are joined.
    across = p[tri][..., 0].mean(1)
    legs = np.where(p[tri][..., 1] < CROTCH, across[:, None] < 0, False)
    found, tri = np.unique(tri * 2 + legs, return_inverse=True)
    tri, p = tri.reshape(-1, 3), p[found // 2]
    # Feet longer than our shoes would stand in the floor when the heel lifts.
    ankle, feet = -0.043, p[p[:, 1] < 0.03][:, 2]
    for way, most in ((1, 0.128), (-1, 0.120)):
        off = np.maximum((p[:, 2] - ankle) * way, 0)
        shorter = 1 - min(1, (most + ankle * -way) / ((feet - ankle) * way).max())
        p[:, 2] -= way * off * shorter * (1 - smooth(0.10, 0.22, p[:, 1]))
    corner, whole = corner_normals(p, tri)

    # ── Flat on one square ──
    same = np.unique(np.stack([np.repeat(part, 3), tri.ravel()], 1), axis=0, return_inverse=True)
    apart = same[1].reshape(-1, 3)
    _, group = sparse.csgraph.connected_components(links(apart, len(same[0])), directed=False)
    # Pieces get room on the square by how fine their own pictures are: a face needs more of it than a trouser leg.
    size = np.array([[k.shape[1], k.shape[0]] for k in pictures])[part]
    area = lambda a, b: np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]) / 2
    dots = area((U[T[:, 1]] - U[T[:, 0]]) * size, (U[T[:, 2]] - U[T[:, 0]]) * size)
    metres = np.linalg.norm(np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]]), axis=1) / 2
    fine = np.sqrt(np.bincount(group[apart[:, 0]], dots) / np.maximum(np.bincount(group[apart[:, 0]], metres), 1e-9))
    room = np.clip(fine / np.median(fine[group[apart[:, 0]]]), 0.6, 3)[group]
    flat = unwrap(p[same[0][:, 1]] * room[:, None], apart)

    # ── Finer, so that it bends, and rounder ──
    poses = Poses()
    rest = dict(zip(poses.names, poses.rest))
    arm = Arm(p, tri, rest)
    extra = np.concatenate([U[T], flat, corner, np.tile(np.eye(3), (len(tri), 1, 1))], 2)
    hands = lambda q: np.where((np.abs(q[..., 0]) > arm.wrist[0] - 0.03) & (q[..., 1] > 1.2), 0.013, 0.034)
    first = tri
    p1, tri, extra, origin = divide(p, tri, extra, np.arange(len(tri)), hands)
    share, v = extra[..., 7:10], p1[tri]
    corners, ways = p[first[origin]], whole[first[origin]]
    pulled = v - np.einsum("tcv,tvk->tck", share * np.einsum("tcvk,tvk->tcv", v[:, :, None] - corners[:, None], ways), ways)
    round_ = np.stack([np.bincount(tri.ravel(), (0.4 * v + 0.6 * pulled)[..., k].ravel(), len(p1)) for k in range(3)], 1) / np.bincount(tri.ravel(), minlength=len(p1))[:, None]
    round_[:, 1] = np.maximum(round_[:, 1], 0)
    n = extra[..., 4:7]

    # ── What moves with the head: pieces that lie wholly above the shoulders, and the neck more and more ──
    key = tri.ravel()
    lowest, widest = np.full(group.max() + 1, 9.0), np.zeros(group.max() + 1)
    np.minimum.at(lowest, group, p[same[0][:, 1], 1])
    np.maximum.at(widest, group, np.abs(p[same[0][:, 1], 0]))
    above = ((lowest > 1.45) & (widest < 0.45))[group[apart[origin]]].ravel()
    head = np.zeros(len(p1))
    np.maximum.at(head, key, above.astype(float))
    head = np.maximum(head, smooth(1.465, 1.535, round_[:, 1]) * (1 - smooth(0.075, 0.12, np.abs(round_[:, 0]))))

    # ── To the resting pose of the app: arms down, the head a little higher ──
    # A point on the middle line, or on a leg, belongs to the side of its surface.
    surface = np.bincount(key, np.repeat(across[origin], 3), len(p1))
    mirrored = np.where(np.where((np.abs(round_[:, 0]) < 1e-3) | (round_[:, 1] < CROTCH), surface, round_[:, 0])[:, None] < 0, [-1.0, 1, 1], [1.0, 1, 1])
    point_n = unit(np.stack([np.bincount(key, n[..., k].ravel(), len(p1)) for k in range(3)], 1) + 1e-9)
    left, _ = arm.rest(round_ * mirrored, point_n * mirrored, head)
    where = left * mirrored
    _, turned = arm.rest((round_ * mirrored)[key], n.reshape(-1, 3) * mirrored[key], head[key])
    turned = turned * mirrored[key]
    where[:, 1] += 0.035 * head

    # ── The joints of the nearest skin of our own body ──
    body, surface = np.load(WORK / "anime_body.npz"), np.load(WORK / "surface.npz")
    columns = [str(c) for c in np.load(WORK / "fit.npz")["columns"]]
    flip = [columns.index(c[:-1] + ("R" if c[-1] == "L" else "L")) if c[-2:] in (".L", ".R") else i for i, c in enumerate(columns)]
    skin_n = normals(body["p"].astype(float), body["quads"], body["mid"])
    few, some = len(surface["co"]), int(body["half"].max()) + 1
    now_n = unit(np.stack([np.bincount(key, turned[:, k], len(p1)) for k in range(3)], 1) + 1e-9)
    six = lambda q, m: np.concatenate([q, m * 0.05], 1)
    far, near = cKDTree(six(body["p"][:few], skin_n[:few])).query(six(where * mirrored, now_n * mirrored), k=6, workers=-1)
    share = 1 / (far ** 2 + 1e-6)
    weights = np.einsum("nk,nkj->nj", share / share.sum(1, keepdims=True), surface["weights"][near])
    beside = links(tri, len(p1))
    around = sparse.diags(1 / np.maximum(np.asarray(beside.sum(1)).ravel(), 1)) @ beside
    right = mirrored[:, 0] < 0
    weights[right] = weights[right][:, flip]
    # Loose cloth hanging in the middle goes with both legs alike.
    for c in groups(beside):
        low, high = where[c, 0].min(), where[c, 0].max()
        if -0.16 < low < 0.02 and -0.02 < high < 0.16 and where[c, 1].max() < 1.25:
            weights[c] = (weights[c] + weights[c][:, flip]) / 2
    weights = even(weights, around, 4)
    weights *= (1 - head)[:, None]
    weights[:, columns.index("head")] += head
    weights[right] = weights[right][:, flip]
    arm.fingers(round_ * mirrored, beside, weights, columns)
    # Muscles that swell take over from the bone they move with, as in paint.py.
    region, own = body["region"][:few][near[:, 0]], body["own"][:few][near[:, 0]]
    swell = {"pec": ("chest", "chest"), "delt": ("upper.L", "frontDelt", "sideDelt", "rearDelt"), "biceps": ("upper.L", "biceps"), "triceps": ("upper.L", "triceps"),
             "lat": ("chest", "lats"), "glute": ("pelvis", "glutes"), "quad": ("thigh.L", "quads"), "ham": ("thigh.L", "hamstrings"), "calf": ("shin.L", "calves")}
    for joint, (bone, *names) in swell.items():
        k = np.isin(region, [REGIONS.index(r) for r in names]) * (1 - (1 - np.clip(own / 0.018, 0, 1)) ** 2) * 0.7 * (far[:, 0] < 0.06)
        k = even(k.astype(float), around, 3)
        taken = weights[:, columns.index(bone)] * k
        weights[:, columns.index(bone)] -= taken
        weights[:, columns.index(f"{joint}.L")] += taken
    weights[right] = weights[right][:, flip]
    weights /= weights.sum(1, keepdims=True)
    fitted = Skin(poses)
    fitted.fingers, fitted.closed, fitted.opened = arm.frames, arm.closed, arm.opened
    back = np.linalg.inv(fitted.matrices(poses.rest, None))
    moves = np.stack([fitted.matrices(np.stack([read_joint(r) for r in f["joints"]]), [not o for o in f["open"]]) for m in poses.moves.values() for f in m["frames"]]) @ back
    joint, weight = four(where, weights, np.zeros(len(where), bool), columns, moves)

    # ── Its colours, and which muscle is where, on the new square ──
    place = extra[..., 2:4]
    owner, bary = np.full((SIZE, SIZE), -1), np.zeros((SIZE, SIZE, 3))
    for i, c in enumerate(np.stack([place[..., 0], 1 - place[..., 1]], -1) * SIZE - 0.5):
        a, b, d = c
        det = (b[0] - a[0]) * (d[1] - a[1]) - (d[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        lo, hi = np.maximum(np.floor(c.min(0) - 1), 0).astype(int), np.minimum(np.ceil(c.max(0) + 1), SIZE - 1).astype(int)
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1), indexing="ij")
        f = ((x - a[0]) * (d[1] - a[1]) - (d[0] - a[0]) * (y - a[1])) / det
        g = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / det
        ok = (f > -0.02) & (g > -0.02) & (f + g < 1.02)
        owner[y[ok], x[ok]], bary[y[ok], x[ok]] = i, np.stack([1 - f[ok] - g[ok], f[ok], g[ok]], 1)
    full = owner >= 0
    of, share = owner[full], bary[full][..., None]
    old = (extra[of][..., 0:2] * share).sum(1)
    colour, which = np.zeros((len(of), 3)), part[origin[of]]
    for i, picture in enumerate(pictures):
        m = which == i
        h, w = picture.shape[:2]
        at = [np.clip(old[m, 1] % 1 * h - 0.5, 0, h - 1), np.clip(old[m, 0] % 1 * w - 0.5, 0, w - 1)]
        colour[m] = np.stack([ndimage.map_coordinates(picture[..., k], at, order=1, mode="nearest") for k in range(3)], 1)
    spot, spot_n = (where[tri[of]] * share).sum(1), unit((turned.reshape(-1, 3, 3)[of] * share).sum(1))
    other = np.where(spot[:, :1] < 0, [-1.0, 1, 1], [1.0, 1, 1])
    here, there, here_n, there_n = spot * other, body["p"][:some].astype(float), spot_n * other, skin_n[:some]
    bones = [rest[n][:3, 3] for n in ("upper.L", "fore.L", "hand.L")]
    ours, ring = around_arm(here, here_n, bones)
    theirs, their_ring = around_arm(there, there_n, bones)
    far, k = np.empty(len(here)), np.empty(len(here), int)
    for mine, other_, a, b in ((ours, theirs, ring, their_ring), (~ours, ~theirs, here, there)):
        far[mine], found = cKDTree(six(b[other_], there_n[other_])).query(six(a[mine], here_n[mine]), workers=-1)
        k[mine] = np.flatnonzero(other_)[found]
    bare = (far < 0.07) & ((head[tri[of]] * share[..., 0]).sum(1) < 0.3)
    muscle = np.where(bare, body["region"][:some][k], 0)
    inside = 1 - (1 - np.clip(body["own"][:some][k] / 0.0095, 0, 1)) ** 2
    glow = np.where(muscle > 0, inside * (1 - 0.55 * np.clip(body["groove"][:some][k], 0, 1)) * 0.85, 0)
    glow *= ~specks(tri, where, of, muscle * (glow > 0.1))
    _, (i, j) = ndimage.distance_transform_edt(~full, return_indices=True)

    def spread(v, dtype="u1"):
        out = np.zeros((SIZE, SIZE, *v.shape[1:]))
        out[full] = v
        return np.clip(np.round(out[i, j]), 0, 255).astype(dtype)

    def packed(array, **how):
        file = io.BytesIO()
        Image.fromarray(array).save(file, "WEBP", method=6, **how)
        return file.getvalue()

    quiet = np.concatenate([np.full((2 * SIZE, SIZE), 128, "u1"), np.full((SIZE, SIZE), 150, "u1")])
    blobs = {"colour.webp": packed(spread(colour * 255), quality=92), "skin.webp": packed(np.repeat(quiet[..., None], 3, 2), quality=90),
             "muscles.webp": packed(np.stack([spread(muscle * 12.0), spread(np.round(glow * 31) * 255 / 31), np.full((SIZE, SIZE), 90, "u1")], -1), lossless=True, quality=100)}

    # ── The mesh, one point per place on the square and direction ──
    row = np.concatenate([key[:, None], np.round(place.reshape(-1, 2) * 8192), np.round(turned * 60)], 1).astype(int)
    _, pick, number = np.unique(row, axis=0, return_index=True, return_inverse=True)
    t = number.ravel().reshape(-1, 3)
    seen = np.full(len(pick), t.size)
    np.minimum.at(seen, t.ravel(), np.arange(t.size))
    order = np.argsort(seen, kind="stable")
    t, pick = np.argsort(order, kind="stable")[t], pick[order]
    assert len(pick) < 65536, "The model has too many points"
    ids, m, u = key[pick], turned[pick], place.reshape(-1, 2)[pick] * [1, -1] + [0, 1]
    tangent = np.cross(m, np.where(np.abs(m[:, 1:2]) < 0.9, [0, 1.0, 0], [1.0, 0, 0]))
    w = np.floor(weight[ids] * 255).astype(int)
    w[:, 0] += 255 - w.sum(1)
    middle = [c for c in poses.names if c[-2:] not in (".L", ".R")]
    out = bytearray(b"PLF2" + struct.pack("<HHBB", len(pick), len(t), len(middle), (len(columns) - len(middle)) // 2))
    out += np.round(where[ids] * 16000).astype("<i2").tobytes() + octa(m).tobytes() + octa(unit(tangent)).tobytes() + np.round(np.clip(u, 0, 1) * 65535).astype("<u2").tobytes()
    out += joint[ids].astype("u1").tobytes() + w.astype("u1").tobytes() + np.ones(len(pick), "u1").tobytes()
    out += b"\0" * (len(out) % 2) + t.astype("<u2").tobytes()
    out += b"\0" * (-len(out) % 4)
    for shape in (arm.frames, arm.closed, arm.opened):
        out += np.concatenate([np.concatenate([f[:3, 0], f[:3, 1], f[:3, 2], f[:3, 3]]) for f in shape]).astype("<f4").tobytes()
    blobs = {"figure.bin": bytes(out), **blobs}

    title = re.match(r"[\w .'-]*", credits.get("title") or path.stem)[0]
    about = {"name": title.replace("_", " ").strip() or path.stem, "credits": {k: str(v)[:300] for k, v in credits.items() if k in ("title", "author", "license", "source")},
             "files": {k: len(v) for k, v in blobs.items()}}
    text = json.dumps(about).encode()
    target, file = path.with_suffix(".palier"), b"PLOF" + struct.pack("<I", len(text)) + text + b"".join(blobs.values())
    assert len(file) <= 5 << 20, f"The app takes files of up to 5 MB, this one has {len(file) / (1 << 20):.1f}"
    target.write_bytes(file)
    np.savez(WORK / "own_view.npz", p=where[ids], n=m, tri=t, joint=joint[ids], weight=weight[ids], uv=u, colour=spread(colour * 255), frames=arm.frames, closed=arm.closed, opened=arm.opened)
    print(f"{target.name}: {len(pick)} points, {len(t)} triangles, {target.stat().st_size // 1024} KB;", {k: v // 1024 for k, v in about["files"].items()})


if __name__ == "__main__":
    make(Path(sys.argv[1]).resolve())
