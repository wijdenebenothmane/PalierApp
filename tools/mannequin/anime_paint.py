"""The colours of Azren, the fighter of the anime mode, and what they add to the relief: ink-black hair with violet tips, amber eyes, a short
beard, dark shorts with an ivory belt, wraps on forearms and ankles, and three rising bars, the steps of the app, as his sign."""
import numpy as np

from anime_face import face, sample
from anime_hair import groove
from anime_head import FRONT, SIZE, UP, beard, ear_free, scalp
from skin import Poses

SKIN, SHORTS, SHOE, SOLE, SOCK, HEAD, HAIR = range(7)
BRONZE, WASH, INK, VIOLET, IVORY, SEAM, PLUM, COAL, STUBBLE = (np.array(c) / 255 for c in (
    (202, 143, 103), (112, 50, 34), (31, 26, 43), (136, 94, 242), (233, 224, 202), (150, 134, 110), (50, 41, 66), (56, 49, 72), (58, 42, 42)))


def mix(a, b, k):
    return a * (1 - k[:, None]) + b * k[:, None]


def bone(name, points):
    poses = Poses()
    m = np.linalg.inv(poses.rest[poses.names.index(name)])
    return points @ m[:3, :3].T + m[:3, 3]


def wraps(along, angle, width):
    """Bandage around a limb: how high it lies, and where its edges are."""
    turn = along / width + angle / (2 * np.pi) + 0.06 * np.sin(3 * angle + along * 90)
    f = turn - np.floor(turn)
    return 0.0012 * (1 - f) + 0.0003 * np.sin(f * 40), np.exp(-(np.minimum(f, 1 - f) / 0.07) ** 2)


def dress(P, N, K, uv, accent, cut, vein):
    """For each point of the picture: its colour, and how much higher it lies (metres). [cut]: how deep in a groove between muscles."""
    c, h = np.tile(BRONZE, (len(P), 1)), np.zeros(len(P))
    s = np.isin(K, (SKIN, SOCK))
    c[s] = mix(c[s], WASH, np.clip(cut[s], 0, 1) * 0.72)
    c[s] = mix(c[s], WASH, np.clip((P[s, 1] - 1.525) / 0.05, 0, 1) * (np.abs(P[s, 0]) < 0.13) * 0.35)  # under the jaw

    fore = bone("fore.L", P)
    on = (K == SKIN) & (-fore[:, 1] > 0.128) & (-fore[:, 1] < 0.240) & (np.hypot(fore[:, 0], fore[:, 2]) < 0.09) & (P[:, 0] > 0.22)
    lift, edge = wraps(-fore[on, 1], np.arctan2(fore[on, 0], fore[on, 2]), 0.021)
    c[on], h[on] = mix(np.tile(IVORY, (on.sum(), 1)), SEAM, edge * 0.8), 0.0012 + lift
    shin = bone("shin.L", P)
    on = K == SOCK
    lift, edge = wraps(-shin[on, 1], np.arctan2(shin[on, 0], shin[on, 2]), 0.019)
    c[on], h[on] = mix(np.tile(IVORY, (on.sum(), 1)), SEAM, edge * 0.8), lift

    s = K == SHORTS
    c[s] = PLUM
    thigh = bone("thigh.L", P)
    down, z = -thigh[:, 1], thigh[:, 2]
    outer = s & (N[:, 0] > 0.55)
    for at, tall in ((-0.034, 0.035), (0.0, 0.062), (0.034, 0.089)):  # the steps, rising to the front
        bar = outer & (np.abs(z - at) < 0.011) & (down < 0.182) & (down > 0.182 - tall)
        c[bar], h[bar] = VIOLET, 0.0006
    belt = s & (P[:, 1] > 1.003)
    c[belt] = IVORY
    h[belt] = 0.0012 + 0.0004 * np.sin(P[belt, 1] * 1500)
    c[belt & (np.abs(P[:, 1] - 1.019) < 0.0028)] = VIOLET
    c[s & (np.abs(P[:, 1] - 1.0015) < 0.0016)] = PLUM * 0.5

    c[K == SHOE], c[K == SOLE] = COAL, IVORY
    shoe = np.isin(K, (SHOE, SOLE))
    c[shoe & (accent == 1)], c[shoe & (accent == 2)] = VIOLET, IVORY

    s = np.flatnonzero(K == HEAD)
    x, up, front = P[s, 0] / SIZE, (P[s, 1] - UP) / SIZE, (P[s, 2] - FRONT) / SIZE
    short = np.maximum(np.clip(scalp(x, up, front) / 5, 0, 1) * 0.90, np.clip(beard(x, up, front) / 4, 0, 1) * 0.88) * ear_free(up, front)
    c[s] = mix(c[s], STUBBLE, short)
    colour, cover, _ = face()
    ahead = np.clip((N[s, 2] - 0.05) / 0.15, 0, 1) * (front > -9)
    c[s] = mix(c[s], np.clip(sample(colour, x, up), 0, 1), np.clip(sample(cover, x, up), 0, 1) * ahead)

    s = np.flatnonzero(K == HAIR)
    kind, t = np.floor(uv[s, 0]).astype(int) - 14, uv[s, 1]
    ridge = np.zeros(len(s))
    for k in range(3):
        m = kind == k
        ridge[m] = groove((uv[s[m], 0] - 14 - k) / 0.4, t[m], k)
    tip = np.clip((t - 0.5) / 0.45, 0, 1)
    c[s] = mix(np.tile(INK, (len(s), 1)), VIOLET, tip * tip * (3 - 2 * tip)) * (0.50 + 0.50 * ridge)[:, None]
    h[s] = 0.0018 * ridge * np.clip((1 - t) * 5, 0, 1)
    return np.clip(c, 0, 1), h
