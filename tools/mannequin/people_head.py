"""The man and the woman, step 2: their heads. Moves the marks of the two sculpted faces (eyes, nose, lips, jaw, ears) to where the two
drawings have them, from the front and from the side, and everything between along with them. Writes work/man_model.npz and work/woman_model.npz.

The drawings are work/ref/man.jpg and work/ref/woman.jpg: character sheets with a front view, a side view and a back view of each head."""
import numpy as np
from scipy.interpolate import RBFInterpolator

from skin import WORK

# Marks of a face. In the model, millimetres of Blender's space: to its left, to the back, up. In the drawing, points: across the front
# view (from the middle), across the side view, and down (in the front view; the side view has its own where they differ).
MAN = dict(
    source="male", middle=168.0, scale=1.065, eye=(781, 1573.7), nose=(372, -164),
    marks={  # name: (model x, y, z), (front x, side x, front y)
        "pupil": ((32.9, -134.5, 1573.7), (30.5, 411, 781)), "inner": ((18.7, -128, 1570), (15.2, 413, 785)), "outer": ((49, -117.5, 1573.4), (47.6, 428.5, 783)),
        "lid": ((33.7, -134, 1577.6), (30.5, 410.5, 776)), "under": ((33.7, -131.5, 1568.2), (30.5, 411, 788)),
        "brow in": ((14, -142, 1588), (12, 391, 768)), "brow": ((34, -138, 1591), (32, 398, 763)), "brow out": ((52, -122, 1588), (52, 424, 769)),
        "wing": ((19.5, -143, 1534.4), (18, 402, 815)), "nostril": ((10, -152, 1530), (9.5, 392, 821)),
        "mouth": ((29.5, -137.5, 1501.6), (26.3, 409, 848)), "lip up": ((13, -152, 1508.5), (12, 389, 839)), "lip low": ((15, -149, 1494.5), (14, 392.5, 855)),
        "cheek": ((50, -118, 1545), (50, 433, 808)), "cheek low": ((45, -122, 1515), (44, 425, 836)),
        "jaw 1": ((67.5, -75, 1520), (64.5, 470, 830)), "jaw 2": ((62, -72, 1500), (62.5, 474, 850)), "jaw 3": ((53.7, -82, 1480), (52.5, 464, 868)), "jaw 4": ((41, -100, 1468), (39, 440, 881)), "jaw 5": ((25, -120, 1459.5), (24, 419, 892.5)),
        "temple": ((66, -88, 1590), (64, 457, 765)), "ear top": ((85, -38, 1580), (76, 508, 783, 772)), "ear low": ((75, -52, 1525.5), (72, 494, 838, 829)), "ear back": ((90, -21.5, 1558), (84, 523, 800, 790)), "ear front": ((72, -52, 1552), (67, 481, 803, 800)),
    },
    line={  # on the middle line: model (y, z), drawing (side x, y of the side view)
        "forehead": ((-137, 1620), (399, 740)), "forehead up": ((-120, 1650), (414, 712)), "ridge": ((-144, 1592), (390, 768)), "root": ((-140, 1577), (394, 781)), "bridge": ((-152, 1559), (384, 797)), "tip": ((-164, 1540.5), (372, 812)),
        "under nose": ((-150, 1528), (387, 825)), "lip top": ((-154.5, 1510), (386, 838)), "lip front": ((-155, 1506), (386.5, 843)), "seam": ((-150, 1503), (392, 846.5)), "lower lip": ((-153, 1496.5), (388, 852)), "lip end": ((-149, 1491.5), (391, 858)),
        "hollow": ((-145, 1484), (396, 866)), "chin": ((-145.5, 1476), (389, 880)), "chin low": ((-133, 1460), (404, 896)), "throat": ((-94, 1455), (441, 890)),
        "neck front": ((-80, 1425), (449, 912)), "crown": ((-38, 1684.4), (490, 684)), "back": ((52, 1600), (565, 752)), "nape": ((20, 1500), (549, 850)), "neck back": ((26, 1450), (556, 900)),
    })
WOMAN = dict(
    source="female", middle=173.7, scale=1.16, eye=(782, 1534.4), nose=(382.5, -171),
    marks={
        "pupil": ((32.9, -134.5, 1534.4), (28.3, 418, 782)), "inner": ((17.5, -129, 1532), (13.2, 420, 786.5)), "outer": ((48, -119, 1534), (44, 434, 782)),
        "lid": ((33.7, -134, 1540.5), (28.3, 417, 775.5)), "under": ((33.7, -131.5, 1528.8), (28.3, 418, 790)),
        "brow in": ((13, -140, 1556), (12.5, 401, 768)), "brow": ((34, -136, 1559), (33, 410, 759)), "brow out": ((52, -121, 1552), (47, 434, 765)),
        "wing": ((17.5, -147, 1496), (15.2, 410, 815)), "nostril": ((9, -155, 1492.5), (8, 398, 820)),
        "mouth": ((24.5, -140.5, 1465), (24.2, 417, 841)), "lip up": ((11, -154, 1475.5), (10, 394, 834)), "lip low": ((13, -152, 1458), (13, 397.5, 851)),
        "cheek": ((50, -118, 1508), (49, 440, 805)), "cheek low": ((42, -122, 1475), (42, 435, 832)),
        "jaw 1": ((66, -78, 1486), (57.5, 482, 825)), "jaw 2": ((58, -77, 1464), (53, 480, 842)), "jaw 3": ((49, -85, 1446), (42.5, 466, 859)), "jaw 4": ((36, -103, 1433), (30.7, 446, 867.5)), "jaw 5": ((20, -124, 1424), (17, 424, 877)),
        "temple": ((65, -90, 1553), (60, 462, 765)), "ear top": ((80, -42, 1534), (74, 517, 781, 777)), "ear low": ((72, -58, 1481), (66, 502, 832, 828)), "ear back": ((87, -24.2, 1515), (80, 532, 800, 795)), "ear front": ((71, -58, 1505), (63, 497, 806, 803)),
    },
    line={
        "forehead": ((-139, 1585), (404, 728)), "forehead up": ((-121, 1615), (420, 706)), "ridge": ((-142.5, 1560), (398.5, 757)), "root": ((-141.7, 1544), (402, 771)), "bridge": ((-154, 1523), (392, 794)), "tip": ((-167.5, 1504.4), (382.5, 812)),
        "under nose": ((-154.5, 1490), (395, 824)), "lip top": ((-155.5, 1477), (393, 832)), "lip front": ((-157, 1472), (394, 837)), "seam": ((-152, 1467.4), (399, 841.5)), "lower lip": ((-155, 1461), (395, 847)), "lip end": ((-151, 1455), (398.5, 852.5)),
        "hollow": ((-144.7, 1447), (401.5, 856)), "chin": ((-144.7, 1439), (400.5, 864)), "chin low": ((-132.5, 1422.6), (416, 878)), "throat": ((-95, 1420), (447, 875)),
        "neck front": ((-78, 1385), (463, 912)), "crown": ((-38, 1641.4), (490, 690)), "back": ((42, 1560), (556, 752)), "nape": ((10, 1465), (530, 850)), "neck back": ((20, 1415), (540, 905)),
    })
PEOPLE = {"man": MAN, "woman": WOMAN}


def across(who, side_x):
    return who["nose"][1] + (np.asarray(side_x, float) - who["nose"][0]) * who["scale"]


def up(who, y):
    return who["eye"][1] - (np.asarray(y, float) - who["eye"][0]) * who["scale"]


def marks(who):
    """Where the marks are in the model, and where they go."""
    a, b = [], []
    for (x, y, z), (front, side, down, *own) in who["marks"].values():
        goal = (front * who["scale"], across(who, side), up(who, np.mean([down, *own])))
        for s in (1, -1):
            a.append((x * s, y, z)), b.append((goal[0] * s, goal[1], goal[2]))
    for (y, z), (side, down) in who["line"].values():
        a.append((0, y, z)), b.append((0, across(who, side), up(who, down)))
    return np.array(a, float), np.array(b, float)


def surface(points, normals, wanted):
    """The points of the skin nearest to marks read from a picture: only their height and side were certain."""
    from scipy.spatial import cKDTree
    return points[cKDTree(points).query(wanted)[1]]


def moved(who, level2):
    a, b = marks(who)
    # Marks read by eye lie a little off the skin.
    near = surface(level2, None, a)
    near[np.abs(a[:, 0]) < 1e-6, 0] = 0
    off = np.linalg.norm(near - a, axis=1)
    names = [n + s for n in who["marks"] for s in "LR"] + list(who["line"])
    print("marks off the skin, mm:", {n: round(o, 1) for n, o in zip(names, off) if o > 5})
    warp = RBFInterpolator(near, b - near, kernel="linear", smoothing=0.5)
    low = who["eye"][1] - 1573.7

    def move(p):
        """All in millimetres. The chest stays where it is, the neck goes along more and more."""
        k = np.clip((p[:, 2] - (1385 + low)) / 65, 0, 1) * (np.abs(p[:, 0]) < 130)
        k = k * k * (3 - 2 * k)
        out = p.copy()
        some = k > 0
        out[some] += warp(p[some]) * k[some, None]
        return out
    return move


if __name__ == "__main__":
    base = dict(np.load(WORK / "model.npz"))
    male, female = (dict(np.load(WORK / f"{n}.npz")) for n in ("male", "female"))
    n = len(base["co"])
    for name, who in PEOPLE.items():
        d = male if name == "man" else female
        heads, tails = base["heads"].astype(float), base["tails"].astype(float)
        if name == "woman":
            # Her joints lie where the skin around them went, from his body to hers.
            far = female["co2"][:n] - male["co2"][:n]
            for joints in (heads, tails):
                away = np.linalg.norm(joints[:, None] - male["co2"][None, :n], axis=2)
                w = np.exp(-(away / np.maximum(away.min(1, keepdims=True) * 1.25, 0.012)) ** 2 * 2)
                joints += (w[..., None] * far[None]).sum(1) / w.sum(1)[:, None]
        move = moved(who, d["co2"].astype(float) * 1000)
        out = {k: v for k, v in base.items() if k not in ("co", "corner", "uv")}
        # Places on the old picture, corner by corner: every face was cut into one smaller face per corner.
        face = np.repeat(np.arange(len(d["total0"])), d["total0"])
        quads, places = d["corner1"].reshape(-1, 4), d["uv1"].reshape(-1, 4, 2)
        assert ((quads < n).sum(1) == 1).all()
        k = (quads < n).argmax(1)
        have, want = np.lexsort((quads[np.arange(len(quads)), k], face)), np.lexsort((d["corner0"], face))
        out["corner"], out["uv"] = d["corner0"], np.empty((len(face), 2))
        out["uv"][want] = places[np.arange(len(quads)), k][have]
        fine = move(d["co2"].astype(float) * 1000) / 1000
        out |= {"co": fine[:n], "heads": heads, "tails": tails, "fine": fine, "fine_corner": d["corner2"], "fine_uv": d["uv2"], "once": move(d["co1"].astype(float) * 1000) / 1000, "once_corner": d["corner1"], "once_uv": d["uv1"],
                "eye": move(d["eyeL"].astype(float) * 1000) / 1000, "eye_corner": d["eye_cornerL"], "eye_total": d["eye_totalL"]}
        np.savez(WORK / f"{name}_model.npz", **out)
        print(name, {b: heads[list(base["names"]).index(b)].round(3).tolist() for b in ("thigh.L", "abdomen", "chest", "neck", "head", "upper.L", "fore.L", "hand.L", "shin.L", "foot.L")})
