"""The anime figure, step 3: the hair of Azren, our own fighter: a crest of thick locks swept back over shaved sides, with grooves that
run to the tips.

In the millimetres of anime_head.py: to the side (the figure's left), up, to the front."""
import numpy as np

# Points from the root to the tip, half the width at the widest place, how thick for its width.
def crest():
    """Rows of thick locks from the forehead to the crown. They rise, lean back and end above the shaved back of the head."""
    rows = [  # root, two points on the way and tip (up, front), half the width, and how far the row fans out
        ([(82, 8), (122, 38), (155, -8), (148, -78)], 16, 1.10),
        ([(82, 4), (134, 14), (160, -44), (143, -112)], 17, 1.16),
        ([(86, -14), (132, -28), (148, -82), (122, -138)], 17, 1.20),
        ([(80, -40), (116, -70), (123, -114), (94, -156)], 16, 1.14),
        ([(64, -62), (92, -100), (88, -134), (62, -158)], 14, 1.00),
    ]
    out = []
    for r, (way, wide, fan) in enumerate(rows):
        places = (7, 23, 40) if r % 2 == 0 else (14, 31, 46)
        for c, x in enumerate(places):
            low = (abs(x) / 46) ** 2  # the outer locks lie lower and end sooner
            odd = ((r * 5 + c * 3) % 7 - 3) / 3  # no two alike
            points = [(x * (1 + (fan - 1) * k) + 5 * odd * k, up - low * (10 + 16 * k) + 5 * odd * k, front + low * 14 * k - 6 * odd * k) for k, (up, front) in zip((0, 0.4, 0.75, 1), way)]
            out.append((points, wide * (1 + 0.10 * odd), 0.62))
    return out


SPIKES = crest()
HEART = np.array([0, 40, -45])  # the middle of the skull
SHAPE = np.array([(0, 0.80), (0.12, 0.95), (0.28, 1.0), (0.45, 0.90), (0.62, 0.68), (0.78, 0.42), (0.9, 0.20), (1, 0.015)])  # half the width, from root to tip


def path(points, t):
    """A smooth curve through the points, and the way it goes."""
    p = np.array(points, float)
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    s /= s[-1]
    q = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]])
    i = np.clip(np.searchsorted(s, t, side="right") - 1, 0, len(p) - 2)
    f = ((t - s[i]) / (s[i + 1] - s[i]))[:, None]
    a, b, c, d = q[i], q[i + 1], q[i + 2], q[i + 3]
    at = 0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f ** 2 + (3 * b - a - 3 * c + d) * f ** 3)
    way = np.gradient(at, axis=0)
    return at, way / np.linalg.norm(way, axis=1, keepdims=True)


def groove(turn, t, kind):
    """How deep the grooves are at an angle (0 to 1 around) and a place along the spike; 1 on a ridge, 0 at the bottom."""
    many = (9, 11, 8)[kind % 3]
    bend = 0.05 * np.sin(2 * np.pi * (t * 0.9 + 0.31 * kind)) + 0.03 * np.sin(2 * np.pi * (turn + 0.2 * kind)) * (1 - t)
    x = (turn + bend) * many
    k = np.floor(x)
    f = np.abs(x - k - 0.5) * 2  # 0 in the middle of a strand, 1 between two
    own = np.sin(k * 12.9898 + kind * 4.1) * 43758.5453
    own = own - np.floor(own)  # each strand a little higher or lower
    return (1 - f ** 3) * (0.72 + 0.28 * own)


def spike(points, wide, thick, turns, t, kind=0, relief=0.0):
    """The surface, for angles [turns] and places [t]: an array of points along, around."""
    at, way = path(points, t)
    out = at - HEART
    out = out - way * (out * way).sum(1, keepdims=True)
    # The first point may lie straight above the heart of the skull: smooth the direction along the spike.
    for k in range(1, len(out)):
        if np.linalg.norm(out[k]) < 20 or np.dot(out[k], out[k - 1]) < 0:
            out[k] = out[k - 1] - way[k] * np.dot(out[k - 1], way[k])
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)
    side = np.cross(way, out)
    w = np.interp(t, SHAPE[:, 0], SHAPE[:, 1]) * wide
    a = 2 * np.pi * turns
    # A blade: wide, with a soft ridge outside and flatter underneath.
    c, s = np.cos(a), np.sin(a)
    x, y = np.sign(c) * np.abs(c) ** 0.90, np.where(s > 0, np.abs(s) ** 0.95, -0.72 * np.abs(s) ** 0.9)
    r = 1 - relief * (1 - groove(turns[None], t[:, None], kind)) * np.clip((1 - t[:, None]) * 6, 0, 1)
    return at[:, None] + (side[:, None] * (x[None] * r)[..., None] + out[:, None] * (y[None] * r * thick)[..., None]) * w[:, None, None]


def tube(along, around):
    """Quads of a tube, closed around itself."""
    i, j = np.meshgrid(np.arange(along - 1), np.arange(around), indexing="ij")
    k = (j + 1) % around
    return np.stack([i * around + j, i * around + k, (i + 1) * around + k, (i + 1) * around + j], -1).reshape(-1, 4)


ALONG, AROUND = 11, 10  # what the app moves


if __name__ == "__main__":
    from anime_head import FRONT, SIZE, UP
    from skin import WORK
    turns, t = np.arange(AROUND) / AROUND, np.linspace(0, 1, ALONG) ** 0.85
    P, Q, V = [], [], []
    i, j = np.meshgrid(np.arange(ALONG - 1), np.arange(AROUND), indexing="ij")
    corner = np.stack([np.stack([j + a, i + b], -1) for a, b in ((0, 0), (1, 0), (1, 1), (0, 1))], 2).reshape(-1, 4, 2)
    for k, (points, wide, thick) in enumerate(SPIKES):
        Q.append(tube(ALONG, AROUND) + k * ALONG * AROUND)
        P.append(spike(points, wide, thick, turns, t, k, 0.06).reshape(-1, 3))
        # Locks with the same grooves share one piece of the picture: around it, and along it.
        V.append(np.stack([corner[..., 0] / AROUND * 0.4 + 14 + k % 3, t[corner[..., 1]]], -1))
    p = np.concatenate(P)
    np.savez(WORK / "anime_hair.npz", p=np.stack([p[:, 0] * SIZE, UP + p[:, 1] * SIZE, FRONT + p[:, 2] * SIZE], 1), quads=np.concatenate(Q), uv=np.concatenate(V))
    print("hair:", len(SPIKES), "locks,", len(p), "points on each side")
