"""The muscles of the left half, each drawn as a few fibres from origin to insertion.

Places are given on simple charts, then laid on the skin:
  F, B  seen from the front or the back: (to the side, height), in the metres of Blender's model
  S     seen from the side: (towards the back, height)
  W     around the trunk: (degrees from the front, height)
  U, A  around the upper arm and forearm: (0 at the top joint to 1 at the next, degrees: 0 biceps side, 90 outside, 180 back)
  T, L  around the thigh and the lower leg: the same, 0 in front
"""
from pathlib import Path

import numpy as np

from skin import WORK, Poses

# Keep in step with Region in app/lib/moves/body.dart.
REGIONS = ["none", "chest", "lats", "traps", "midBack", "lowerBack", "frontDelt", "sideDelt", "rearDelt", "biceps", "triceps",
           "forearms", "quads", "hamstrings", "adductors", "glutes", "calves", "abs", "obliques"]

# (name, region, width of a fibre bundle in mm, how far the muscle stands out in mm, fibres)
MUSCLES = [
    ("upper chest", "chest", 19, 3.4, [
        ("F", (.030, 1.365), (.085, 1.345), (.140, 1.315), (.188, 1.283)), ("F", (.070, 1.372), (.115, 1.350), (.155, 1.322), (.190, 1.292)),
        ("F", (.012, 1.345), (.070, 1.325), (.135, 1.295), (.184, 1.274))]),
    ("lower chest", "chest", 19, 4.2, [
        ("F", (.008, 1.312), (.070, 1.294), (.135, 1.274), (.180, 1.266)), ("F", (.008, 1.278), (.070, 1.262), (.135, 1.254), (.177, 1.259)),
        ("F", (.009, 1.244), (.060, 1.230), (.120, 1.229), (.171, 1.252)), ("F", (.018, 1.215), (.060, 1.203), (.115, 1.203), (.163, 1.240))]),
    ("front shoulder", "frontDelt", 17, 3.4, [
        ("F", (.118, 1.386), (.165, 1.345), (.212, 1.290), (.252, 1.222)), ("F", (.142, 1.390), (.192, 1.350), (.235, 1.290), (.260, 1.222))]),
    ("side shoulder", "sideDelt", 17, 3.6, [
        ("S", (-.022, 1.390), (-.024, 1.340), (-.018, 1.275), (-.002, 1.212)), ("S", (.006, 1.390), (.010, 1.340), (.010, 1.275), (.006, 1.212))]),
    ("rear shoulder", "rearDelt", 17, 3.4, [
        ("B", (.150, 1.378), (.202, 1.342), (.240, 1.282), (.262, 1.218)), ("B", (.112, 1.356), (.165, 1.327), (.220, 1.272), (.256, 1.214))]),
    ("abs 1", "abs", 20, 3.2, [("F", (.019, 1.178), (.021, 1.152)), ("F", (.042, 1.166), (.045, 1.148))]),
    ("abs 2", "abs", 20, 3.2, [("F", (.019, 1.124), (.019, 1.096)), ("F", (.044, 1.121), (.046, 1.092))]),
    ("abs 3", "abs", 20, 3.0, [("F", (.019, 1.066), (.019, 1.036)), ("F", (.044, 1.060), (.044, 1.030))]),
    ("abs 4", "abs", 21, 2.4, [("F", (.017, 1.002), (.016, .930), (.012, .850)), ("F", (.044, 1.002), (.040, .930), (.028, .850))]),
    ("side of the belly", "obliques", 19, 2.8, [
        ("W", (40, 1.138), (33, 1.085), (30, 1.040)), ("W", (60, 1.132), (46, 1.060), (34, .995)), ("W", (80, 1.118), (64, 1.040), (46, .965)),
        ("W", (98, 1.085), (84, 1.010), (68, .940)), ("W", (112, 1.040), (102, .985), (92, .935))]),
    ("ribs 1", "obliques", 10, 2.4, [("W", (99, 1.236), (74, 1.206))]),
    ("ribs 2", "obliques", 10, 2.4, [("W", (100, 1.202), (69, 1.173))]),
    ("ribs 3", "obliques", 10, 2.4, [("W", (101, 1.166), (66, 1.142))]),
    ("lats", "lats", 21, 4.0, [
        ("W", (146, 1.178), (138, 1.206), (125, 1.240), (113, 1.268)), ("W", (141, 1.128), (135, 1.170), (122, 1.216), (110, 1.256)),
        ("W", (136, 1.076), (131, 1.128), (118, 1.188), (106, 1.240)), ("W", (129, 1.028), (124, 1.082), (112, 1.152), (102, 1.222)),
        ("W", (120, .990), (115, 1.040), (105, 1.108), (98, 1.192))]),
    ("upper traps", "traps", 17, 3.2, [
        ("B", (.012, 1.462), (.032, 1.426), (.080, 1.398), (.142, 1.388)), ("B", (.008, 1.425), (.038, 1.402), (.090, 1.380), (.136, 1.372)),
        ("F", (.052, 1.432), (.088, 1.404), (.132, 1.392))]),
    ("middle back", "midBack", 17, 2.8, [
        ("B", (.006, 1.388), (.050, 1.368), (.098, 1.354)), ("B", (.006, 1.352), (.050, 1.343), (.092, 1.337)), ("B", (.006, 1.312), (.045, 1.318), (.083, 1.326)),
        ("B", (.006, 1.262), (.034, 1.287), (.068, 1.312)), ("B", (.006, 1.205), (.024, 1.242), (.052, 1.290)), ("B", (.005, 1.158), (.015, 1.195), (.036, 1.255))]),
    ("shoulder blade", "midBack", 15, 3.2, [
        ("B", (.088, 1.304), (.128, 1.310), (.172, 1.324)), ("B", (.084, 1.276), (.130, 1.286), (.176, 1.304))]),
    ("under the shoulder blade", "midBack", 13, 3.2, [("B", (.090, 1.246), (.138, 1.258), (.178, 1.276))]),
    ("lower back", "lowerBack", 18, 3.8, [
        ("B", (.020, 1.150), (.022, 1.080), (.023, 1.010), (.020, .930)), ("B", (.040, 1.120), (.047, 1.055), (.049, .995), (.046, .940))]),
    ("side of the neck", "none", 11, 2.6, [("F", (.012, 1.388), (.034, 1.432), (.056, 1.478))]),
    ("seat", "glutes", 27, 1.5, [
        ("B", (.020, .930), (.072, .888), (.138, .848)), ("B", (.014, .884), (.060, .846), (.122, .802)), ("B", (.016, .834), (.052, .800), (.104, .774))]),
    ("side of the seat", "glutes", 21, 1.2, [("S", (.040, .960), (.016, .895)), ("S", (-.012, .960), (-.002, .895))]),
    ("biceps, outer head", "biceps", 14, 3.8, [("U", (.33, 34), (.52, 32), (.74, 22), (.93, 8))]),
    ("biceps, inner head", "biceps", 14, 3.8, [("U", (.32, -22), (.52, -26), (.74, -20), (.93, -4))]),
    ("beside the biceps", "biceps", 9, 2.2, [("U", (.56, 66), (.74, 62), (.92, 50))]),
    ("triceps, long head", "triceps", 17, 3.6, [("U", (.24, -146), (.44, -148), (.66, -158)), ("U", (.30, -172), (.48, -170), (.62, -170))]),
    ("triceps, outer head", "triceps", 16, 3.8, [("U", (.30, 118), (.46, 122), (.64, 136)), ("U", (.28, 146), (.46, 146), (.62, 152))]),
    ("triceps, inner head", "triceps", 11, 2.2, [("U", (.60, -112), (.76, -118), (.90, -132))]),
    ("triceps, low", "triceps", 10, 2.0, [("U", (.70, 112), (.84, 122), (.94, 136))]),
    ("top of the forearm", "forearms", 14, 3.2, [("A", (-.08, 62), (.12, 46), (.34, 28), (.60, 14), (.84, 6))]),
    ("back of the forearm 1", "forearms", 12, 2.6, [("A", (.04, 88), (.24, 76), (.50, 60), (.82, 44))]),
    ("back of the forearm 2", "forearms", 12, 2.8, [("A", (.06, 116), (.28, 106), (.54, 94), (.84, 82))]),
    ("back of the forearm 3", "forearms", 11, 2.4, [("A", (.10, 146), (.32, 140), (.56, 130), (.84, 122))]),
    ("inside of the forearm 1", "forearms", 13, 2.8, [("A", (.02, -52), (.24, -28), (.50, -16), (.82, -12))]),
    ("inside of the forearm 2", "forearms", 13, 2.8, [("A", (.03, -88), (.24, -64), (.50, -48), (.82, -40))]),
    ("inside of the forearm 3", "forearms", 13, 2.6, [("A", (.06, -128), (.28, -106), (.54, -90), (.84, -80))]),
    ("front of the thigh", "quads", 19, 4.0, [("T", (.10, 20), (.36, 18), (.62, 10), (.84, 3)), ("T", (.10, 2), (.36, -4), (.62, -6), (.84, -3))]),
    ("outside of the thigh", "quads", 21, 4.2, [("T", (.16, 56), (.42, 52), (.68, 42), (.88, 30)), ("T", (.16, 82), (.44, 78), (.70, 66), (.90, 46))]),
    ("above the knee", "quads", 18, 4.4, [("T", (.50, -36), (.70, -38), (.90, -30)), ("T", (.62, -58), (.78, -60), (.94, -46))]),
    ("tailor's muscle", "none", 9, 1.8, [("T", (.08, 34), (.24, -22), (.44, -56), (.70, -84), (.98, -98))]),
    ("inside of the thigh", "adductors", 19, 3.0, [("T", (.10, -54), (.28, -66), (.46, -80)), ("T", (.10, -88), (.32, -94), (.56, -100)), ("T", (.10, -118), (.30, -118), (.50, -114))]),
    ("back of the thigh, outer", "hamstrings", 20, 4.0, [("T", (.14, 166), (.42, 160), (.70, 146), (.98, 124)), ("T", (.20, 140), (.46, 136), (.72, 128), (.94, 114))]),
    ("back of the thigh, inner", "hamstrings", 18, 4.0, [("T", (.14, -166), (.42, -166), (.70, -156), (.99, -128))]),
    ("back of the thigh, deep", "hamstrings", 14, 3.0, [("T", (.36, -138), (.62, -134), (.90, -120))]),
    ("band of the thigh", "none", 10, 1.0, [("T", (.10, 110), (.50, 106), (.92, 82))]),
    ("calf, inner head", "calves", 18, 4.6, [("L", (.02, -164), (.20, -160), (.42, -164)), ("L", (.08, -128), (.26, -124), (.42, -136))]),
    ("calf, outer head", "calves", 17, 4.4, [("L", (.02, 164), (.18, 158), (.37, 162)), ("L", (.08, 128), (.24, 122), (.36, 132))]),
    ("low calf, outer", "calves", 11, 2.4, [("L", (.30, 100), (.52, 108), (.72, 134))]),
    ("low calf, inner", "calves", 11, 2.4, [("L", (.36, -102), (.56, -112), (.74, -140))]),
    ("front of the shin", "none", 13, 2.8, [("L", (.06, 40), (.32, 36), (.58, 24), (.86, 4))]),
    ("outside of the shin", "none", 11, 2.0, [("L", (.08, 74), (.36, 72), (.70, 88))]),
]


def _hits(origin, way, tri):
    """Distances along a ray to every triangle it meets."""
    # Only the triangles near the line of the ray.
    away = tri[:, 0] - origin
    away = away - (away @ way)[:, None] * way
    tri = tri[(away * away).sum(1) < 0.0025]
    a, e1, e2 = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    h = np.cross(way, e2)
    det = (e1 * h).sum(1)
    ok = np.abs(det) > 1e-12
    f = np.where(ok, 1 / np.where(ok, det, 1), 0)
    s = origin - a
    u = f * (s * h).sum(1)
    q = np.cross(s, e1)
    v = f * (q @ way)
    t = f * (e2 * q).sum(1)
    return np.sort(t[ok & (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6) & (t > 1e-5)])


def lay(muscles=None):
    """What [_lay] finds, kept from one run to the next: only muscles that changed are laid again."""
    import hashlib
    import pickle
    muscles = muscles or MUSCLES
    ground = hashlib.md5(Path(__file__).read_bytes() + (WORK / "surface.npz").read_bytes()).hexdigest()
    places = [WORK / f"laid-{hashlib.md5((ground + repr(m)).encode()).hexdigest()[:12]}.pickle" for m in muscles]
    missing = [i for i, kept in enumerate(places) if not kept.exists()]
    for i, found in zip(missing, _lay([muscles[i] for i in missing]) if missing else []):
        places[i].write_bytes(pickle.dumps(found))
    return [pickle.loads(kept.read_bytes()) for kept in places]


def _lay(muscles):
    """Every muscle as (region, width, height, [fibres]): fibres are fine lines of points on the skin, in the app's metres."""
    d = np.load(WORK / "surface.npz")
    start = np.concatenate([[0], np.cumsum(d["total"])[:-1]])
    tri, arm = [], []
    for s, t in zip(start, d["total"]):
        f = d["corner"][s:s + t]
        for i in range(1, t - 1):
            tri.append(d["co"][f[[0, i, i + 1]]]), arm.append(d["arm"][f].mean())
    tri, arm = np.array(tri), np.array(arm)
    mirrored = tri[arm < 0.5] * [-1, 1, 1]
    poses = Poses()
    rest = {n: poses.rest[i] for i, n in enumerate(poses.names)}
    limbs = {"U": ("upper.L", 0.29), "A": ("fore.L", 0.26), "T": ("thigh.L", 0.44), "L": ("shin.L", 0.43)}
    height = lambda z: 0.95 + (z - 0.872) * 1.003

    def place(chart, a, b):
        if chart in "FBS":
            side = {"F": (0, 0, 1), "B": (0, 0, -1), "S": (1, 0, 0)}[chart]
            o = np.array([a * 1.09, height(b), 0.0]) if chart != "S" else np.array([0.0, height(b), -a * 1.09])
            way = -np.array(side, float)
            o = o - way * 2
            use = tri if height(b) > 1.24 else tri[arm < 0.5]
            t = _hits(o, way, use)
            return o + way * t[0] if len(t) else None
        if chart == "W":
            r = np.radians(a)
            o, way = np.array([0.0, height(b), -0.005]), np.array([np.sin(r), 0, np.cos(r)])
            t = _hits(o, way, np.concatenate([tri[arm < 0.97], mirrored]))
            t = t[t < 0.205]
            return o + way * t[-1] if len(t) else None
        name, length = limbs[chart]
        m, r = rest[name], np.radians(b)
        o = m[:3, :3] @ [0, -a * length, 0] + m[:3, 3]
        way = m[:3, :3] @ [np.sin(r), 0, np.cos(r)]
        t = _hits(o, way, tri[arm > 0.3] if chart in "UA" else tri)
        return o + way * t[0] if len(t) else None

    out = []
    for name, region, width, high, fibres in muscles:
        lines = []
        for chart, *marks in fibres:
            marks = np.array(marks, float)
            # A smooth line through the marks, laid on the skin point by point.
            k = np.linspace(0, len(marks) - 1, 6 * (len(marks) - 1) + 1)
            i = np.minimum(k.astype(int), len(marks) - 2)
            f = (k - i)[:, None]
            m0 = np.array([(marks[min(j + 1, len(marks) - 1)] - marks[max(j - 1, 0)]) / 2 for j in range(len(marks))])
            q = (2 * f ** 3 - 3 * f ** 2 + 1) * marks[i] + (f ** 3 - 2 * f ** 2 + f) * m0[i] + (3 * f ** 2 - 2 * f ** 3) * marks[i + 1] + (f ** 3 - f ** 2) * m0[i + 1]
            points = [place(chart, *v) for v in q]
            points = [v for v in points if v is not None]
            if len(points) < 2:
                print("lost fibre in", name)
                continue
            points = np.array(points)
            jump = np.linalg.norm(np.diff(points, axis=0), axis=1).max()
            if jump > 0.05:
                print(f"jump of {jump * 100:.0f} cm in", name, chart, marks[0])
            lines.append(points)
        out.append((name, REGIONS.index(region), width / 1000, high / 1000, lines))
    return out


if __name__ == "__main__":
    for name, region, width, high, lines in lay():
        print(f"{name:28s} {REGIONS[region]:10s} {[round(float(np.linalg.norm(np.diff(l, axis=0), axis=1).sum()) * 100) for l in lines]} cm")
