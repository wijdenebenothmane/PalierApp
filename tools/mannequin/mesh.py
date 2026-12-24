"""Finer meshes, normals and light in hollows: what the parts of the anime figure have in common."""
import numpy as np
from scipy import sparse


def split(faces):
    """Faces as a list, from one long row of corners and how many each has."""
    corner, total = faces
    return np.split(corner, np.cumsum(total)[:-1])


def finer(faces, count, middle=None, smooth=True):
    """One round of Catmull-Clark: every face becomes as many quads as it has corners. Points keep their numbers; those of the
    edges and the faces come after them. Returns the quads, the matrix that turns the old points into all the new ones, and which of
    those are on the middle line. [middle]: the old points there, where the other half of the body goes on in a mirror; set their x to
    nothing afterwards. Not [smooth]: straight edges and flat faces."""
    a = np.concatenate(faces)
    size = np.array([len(f) for f in faces])
    first = np.concatenate([[0], np.cumsum(size)[:-1]])
    owner = np.repeat(np.arange(len(faces)), size)
    following = np.arange(len(a)) + 1
    following[first + size - 1] = first
    before = np.empty_like(following)
    before[following] = np.arange(len(a))
    b = a[following]
    key = np.minimum(a, b).astype(np.int64) * count + np.maximum(a, b)
    _, at, edge = np.unique(key, return_index=True, return_inverse=True)
    edge = edge.ravel()
    E, F = len(at), len(faces)
    ends = np.stack([a[at], b[at]], 1)
    sides = np.bincount(edge, minlength=E)
    quads = np.stack([a, count + edge, count + E + owner, count + edge[before]], 1)

    row = lambda r, c, v, shape: sparse.csr_matrix((v, (r, c)), shape=shape)
    centre = row(owner, a, 1 / size[owner], (F, count))
    half = row(np.repeat(np.arange(E), 2), ends.ravel(), np.full(2 * E, 0.5), (E, count))
    middle = np.zeros(count, bool) if middle is None else middle
    inner = middle[ends].all(1) & (sides == 1)  # an edge on the middle line has a second face in the mirror
    then = np.concatenate([middle, inner, np.zeros(F, bool)])
    if not smooth:
        return quads, sparse.vstack([sparse.identity(count), half, centre]).tocsr(), then
    open_ = (sides == 1) & ~inner
    # Edges lean towards the faces beside them.
    beside = row(edge, owner, np.where(inner[edge], 2.0, 1.0) / 2, (E, F)) @ centre
    keep = sparse.diags(np.where(open_, 1.0, 0.5))
    edges = keep @ half + sparse.diags(np.where(open_, 0.0, 0.5)) @ beside
    # Points go towards the faces and edges around them.
    twice = np.where(middle, 2.0, 1.0)
    n = np.bincount(a, minlength=count) * twice
    around = row(a, owner, twice[a], (count, F)) @ centre
    weight = np.where(inner[np.repeat(np.arange(E), 2)], 1.0, twice[ends.ravel()])
    spokes = row(ends.ravel(), np.repeat(np.arange(E), 2), weight, (count, E))
    many = np.maximum(np.asarray(spokes.sum(1)).ravel(), 1)
    safe = np.maximum(n, 1)
    corners = sparse.diags(1 / safe ** 2) @ around + sparse.diags(2 / safe / many) @ spokes @ half + sparse.diags((safe - 3) / safe)
    # Points on an open border only follow the border.
    rim = np.zeros(count, bool)
    rim[ends[open_].ravel()] = True
    along = row(ends[open_].ravel(), ends[open_][:, ::-1].ravel(), np.full(2 * open_.sum(), 0.125), (count, count)) + sparse.diags(np.full(count, 0.75))
    corners = sparse.diags((~rim).astype(float)) @ corners + sparse.diags(rim.astype(float)) @ along
    return quads, sparse.vstack([corners, edges, centre]).tocsr(), then


def finer_uv(faces, uvs):
    """The places on the picture for the quads of [finer], corner by corner."""
    out = []
    for size in np.unique([len(f) for f in faces]):
        which = [i for i, f in enumerate(faces) if len(f) == size]
        u = np.stack([uvs[i] for i in which])
        mid, c = (u + np.roll(u, -1, 1)) / 2, np.repeat(u.mean(1, keepdims=True), size, 1)
        out.append((which, np.stack([u, mid, c, np.roll(mid, 1, 1)], 2)))
    first = np.concatenate([[0], np.cumsum([len(f) for f in faces])])
    all_ = np.empty((first[-1], 4, 2))
    for which, q in out:
        for i, v in zip(which, q):
            all_[first[i]:first[i + 1]] = v
    return all_


def normals(points, quads, middle=None):
    p = points[quads]
    n = np.cross(p[:, 2] - p[:, 0], p[:, 3 % p.shape[1]] - p[:, 1])
    out = np.stack([np.bincount(quads.ravel(), np.repeat(n[:, k], quads.shape[1]), len(points)) for k in range(3)], 1)
    if middle is not None:
        out[middle, 0] = 0
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def neighbours(quads, count):
    """Averages of a value over the points next to each point, as a matrix."""
    a = np.concatenate([quads.ravel(), np.roll(quads, -1, 1).ravel()])
    b = np.concatenate([np.roll(quads, -1, 1).ravel(), quads.ravel()])
    m = sparse.csr_matrix((np.ones(len(a)), (a, b)), shape=(count, count))
    m.data[:] = 1
    return sparse.diags(1 / np.maximum(np.asarray(m.sum(1)).ravel(), 1)) @ m


def even(values, around, rounds, amount=0.5):
    for _ in range(rounds):
        values = values * (1 - amount) + amount * (around @ values)
    return values
