"""The anime figure, step 2: the head. The simple head of Blender Studio's bundle ("Head - Generic Topology", CC0) with every point of the
face moved by hand: low angry brows, large slanted eyes, a small sharp nose, a tapering jaw. Writes work/anime_head.npz.

Get work/head_cage.npz first: blender -b human_base_meshes_bundle.blend --factory-startup --disable-autoexec -P anime_cage.py -- work"""
import numpy as np

from mesh import finer, finer_uv, normals
from skin import WORK

d = np.load(WORK / "head_cage.npz")
cage = d["co"] * [1000, -1000, 1000]  # millimetres: to the side, to the front, up
quads, uv = d["corner"].reshape(-1, 4), d["uv"].reshape(-1, 4, 2)

# Where the points of the left half of the face go.
FACE = {
    # The middle, from the forehead to the throat
    289: (0, 56, 68), 281: (0, 60, 32), 274: (0, 55.5, 17), 283: (0, 63.5, 2), 288: (0, 76.5, -14), 277: (0, 78.5, -19.5), 287: (0, 66, -24), 278: (0, 62, -27.5), 279: (0, 63, -39.5),
    286: (0, 60.8, -44.5), 276: (0, 62, -48.5), 275: (0, 57, -59), 280: (0, 62, -79), 284: (0, 54.5, -91.5), 285: (0, 36, -88), 298: (0, 18, -79),
    # Nose
    19: (5, 54, 16), 14: (4.0, 61, 1), 42: (4.0, 73, -14), 15: (5.0, 73.5, -19.5), 43: (9, 62, -23.5), 44: (9.5, 61.5, -17), 13: (11.5, 55, -9), 16: (11.5, 58, -27.5),
    # Mouth
    18: (9, 62, -39.5), 40: (8.5, 60, -44.2), 11: (9, 60.8, -48.5), 25: (18.5, 57.5, -40.5), 128: (15, 57.2, -44.4), 10: (22, 55, -44.5), 9: (18.5, 57, -48), 12: (10.5, 55.5, -59.5),
    # Cheek, jaw and chin
    26: (26, 52, -27), 27: (31, 51, -9), 8: (47, 38, -23), 125: (36.5, 43.5, -43), 31: (24, 49.5, -57), 32: (24.5, 46, -72.5), 7: (13, 58.5, -78.5), 36: (12.5, 52.5, -90), 41: (13.5, 35, -87.5), 37: (25, 37, -81),
    35: (26, 20, -79), 121: (41, 31.5, -57.5), 120: (41, 18, -67.5), 123: (41, 2, -68.5), 53: (54, 18, -39), 52: (55.5, 4, -52), 54: (55.5, -14, -56), 45: (61.5, 9, -21), 47: (62, -10.8, -31), 17: (58, 30.5, -9),
    48: (62.5, 24, 6), 81: (50.5, 43.5, -2),
    # Brow
    4: (12, 61.5, 24), 6: (31, 58.5, 36), 28: (51.5, 45.5, 43), 1: (59.5, 33, 35), 73: (16, 56.5, 17.5), 74: (31, 53.5, 28), 75: (45.5, 44, 34), 68: (53, 36.5, 27), 69: (9.5, 53, 11),
    # The eye: a smooth surface to paint on
    38: (18, 52.6, 13), 39: (28, 50.6, 19.5), 55: (38.5, 46.2, 23.5), 56: (45.5, 41.6, 22), 60: (14.5, 53, 8.5), 59: (16.5, 52.8, 5.5), 61: (24, 51.4, 4), 58: (34, 48.6, 6.5), 57: (42, 44.2, 10.5), 62: (48.5, 39.4, 17.5),
    64: (20, 52.2, 10), 66: (27, 50.8, 12), 65: (35, 48.2, 14.5), 63: (42, 44, 17), 70: (11.5, 54, 0), 71: (20, 52, -3), 72: (34, 50, -1), 76: (53.5, 37.5, 10), 67: (54.5, 34.5, 19), 0: (60.5, 23.5, 21),
}
half = np.flatnonzero(cage[:, 0] > -0.1)
mirror = np.array([np.argmin(np.linalg.norm(cage - p * [-1, 1, 1], axis=1)) for p in cage])
new = cage.copy()
for i, p in FACE.items():
    new[i] = p
ear = [i for i in half if cage[i, 0] > 66.5 and -52 < cage[i, 2] < 42 and -60 < cage[i, 1] < -24]
new[ear] = (new[ear] - [66, -34, 6]) * [1.15, 1.18, 1.22] + [66, -36, 6]
for i in half:
    if mirror[i] != i:
        new[mirror[i]] = new[i] * [-1, 1, 1]
SIZE, UP, FRONT = 1.04e-3, 1.6306, 0.099
points = np.stack([new[:, 0] * SIZE, UP + new[:, 2] * SIZE, FRONT + new[:, 1] * SIZE], 1)
quads = quads if normals(points, quads)[277, 2] > 0 else quads[:, ::-1]
levels = [(points, quads, uv)]
for _ in range(4):
    points, quads, uv = levels[-1]
    q, up, _ = finer(list(quads), len(points))
    levels.append((up @ points, q, finer_uv(list(quads), list(uv))))


def scalp(x, up, front):
    """How far inside the hair a place on the head is, in millimetres; below 0 it is skin."""
    line = np.interp(front, [-110, -72, -62, -44, -24, -12, 10, 34, 60], [-44, -40, 8, 50, 46, 14, 50, 70, 78])
    return up - line - 6 * np.clip(np.abs(x) / 60, 0, 1) ** 2 * (front > 0) + 7 * np.exp(-(x / 13) ** 2) * (front > 20)


def ear_free(up, front):
    """Nothing grows on the ear and right around it."""
    return np.clip((((front + 38) / 23) ** 2 + ((up - 8) / 38) ** 2 - 1) * 6, 0, 1)


def beard(x, up, front):
    """The same for the short beard: from the temples along the jaw to the chin."""
    top = np.interp(front, [-22, -12, 0, 16, 32, 46, 56, 62], [16, 14, -20, -40, -52, -58, -57, -57])
    return np.minimum(top - up, np.minimum(front + 22, up + 96))


if __name__ == "__main__":
    from anime_face import face, sample
    # What the app moves: the left half of level 2. What it is painted from: level 4, with brows, lids and stubble standing out.
    p, q, u = levels[2]
    mine = p[q].mean(1)[:, 0] > 0
    ids = np.unique(q[mine])
    number = np.full(len(p), -1)
    number[ids] = np.arange(len(ids))
    fine, fq, fu = levels[4]
    x, up, front = fine[:, 0] / SIZE, (fine[:, 1] - UP) / SIZE, (fine[:, 2] - FRONT) / SIZE
    n = normals(fine, fq)
    _, _, height = face()
    height = sample(height, x, up) * np.clip((n[:, 2] - 0.05) / 0.15, 0, 1) * (front > -9)
    height += np.clip(scalp(x, up, front) / 5, 0, 1) * ear_free(up, front) + 1.6 * np.clip(beard(x, up, front) / 4, 0, 1) * ear_free(up, front)
    fine = fine + n * height[:, None] * 1e-3
    n = normals(fine, fq)[fq].mean(1)
    left = fine[fq].mean(1)[:, 0] > 0
    np.savez(WORK / "anime_head.npz", p=p[ids], quads=number[q[mine]], uv=u[mine], middle=np.abs(p[ids, 0]) < 1e-7, fine_uv=fu[left].mean(1), fine_normal=n[left] / np.linalg.norm(n[left], axis=1, keepdims=True))
    print("head:", len(ids), "points,", int((np.abs(p[ids, 0]) < 1e-7).sum()), "on the middle line; places", u[mine].min((0, 1)).round(3), u[mine].max((0, 1)).round(3))
