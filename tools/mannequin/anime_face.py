"""The face of the anime figure, drawn from the front: colours, and what stands out or is cut in. In millimetres of anime_head.py."""
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from scipy import ndimage

SIDE, LOW, HIGH = 70, -100, 80  # what the drawing covers
DOT = 6  # points per millimetre
FINE = 2  # drawn larger, then shrunk
W, H = 2 * SIDE * DOT, (HIGH - LOW) * DOT

INK, WHITE, IRIS, IRIS_DARK, BROW, BROW_DARK, LINE = (26, 14, 12), (236, 238, 236), (232, 156, 44), (104, 52, 10), (38, 31, 50), (14, 10, 20), (92, 44, 30)


def curve(points, steps=16):
    """A smooth line through the points; the third number, if any, is half its width."""
    p = np.array(points, float)
    q = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]])
    out = []
    for i in range(len(p) - 1):
        a, b, c, d = q[i:i + 4]
        for t in np.linspace(0, 1, steps, endpoint=i == len(p) - 2):
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out)


def spot(shape, soft=0.0, mirror=True):
    """A mask from 0 to 1 of a closed shape, or of a line with a width."""
    im = Image.new("L", (W * FINE, H * FINE))
    draw = ImageDraw.Draw(im)
    k = DOT * FINE
    to = lambda q: [((x + SIDE) * k, (HIGH - y) * k) for x, y in q]
    p = np.array(shape)
    if p.shape[1] == 3:
        way = np.gradient(p[:, :2], axis=0)
        way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)
        side = np.stack([-way[:, 1], way[:, 0]], 1) * p[:, 2:]
        p = np.concatenate([p[:, :2] + side, (p[:, :2] - side)[::-1]])
    draw.polygon(to(p), fill=255)
    if mirror:
        im = ImageChops.lighter(im, im.transpose(Image.FLIP_LEFT_RIGHT))
    im = im.resize((W, H), Image.LANCZOS)
    if soft:
        im = im.filter(ImageFilter.GaussianBlur(soft * DOT))
    return np.asarray(im, "f4") / 255


def disc(x, y, r, ry=None):
    a = np.linspace(0, 2 * np.pi, 60, endpoint=False)
    return np.stack([x + r * np.cos(a), y + (ry or r) * np.sin(a)], 1)


UPPER = [(10.5, 6.0), (15, 10.6), (24, 15.4), (35, 18.6), (45, 19.4), (52, 17.0)]  # the upper lid, from the nose outwards
LOWER = [(52, 17.0), (49.5, 11.6), (44, 7.6), (36, 4.6), (26, 3.0), (17, 2.8), (10.5, 6.0)]


def face():
    """Colour (with how much it covers) and height in millimetres."""
    colour, cover, height = np.zeros((H, W, 3)), np.zeros((H, W)), np.zeros((H, W))

    def lay(mask, rgb, amount=1.0):
        nonlocal colour, cover
        a = (mask * amount)[..., None]
        total = a[..., 0] + cover * (1 - a[..., 0])
        colour = np.where(total[..., None] > 1e-4, (np.array(rgb, float) * a + colour * cover[..., None] * (1 - a)) / np.maximum(total[..., None], 1e-4), colour)
        cover = total

    # Shadow of the brows, and lines of the frown
    lay(spot(curve([(7, 9, 3), (20, 19, 5), (36, 27, 5), (52, 31, 3)]), 1.6), (96, 48, 34), 0.75)
    lay(spot(curve([(14, -1.5, 0.4), (24, -5.5, 1.0), (35, -7.0, 0.2)]), 0.5), LINE, 0.55)
    for line in ([(2.6, 14, 0.2), (3.4, 20, 0.8), (2.8, 27, 0.2)], [(6.5, 28, 0.1), (5.4, 32, 0.6), (6.4, 36, 0.1)]):
        m = spot(curve(line), 0.25)
        lay(m, LINE, 0.8)
        height -= 0.9 * m
    # Eyes
    eye = spot(np.concatenate([curve(UPPER)[:-1], curve(LOWER)[:-1]]))
    lay(eye, WHITE)
    yy, xx = np.mgrid[0:H, 0:W]
    x, y = np.abs(xx / DOT - SIDE), HIGH - yy / DOT
    lid = np.interp(x, [p[0] for p in UPPER], [p[1] for p in UPPER])
    lay(eye * np.clip((y - lid + 6.5) / 6.5, 0, 1), (120, 132, 150), 0.75)
    cx, cy, r = 28.5, 10.0, 7.4
    far = np.hypot(x - cx, (y - cy) / 1.06)
    ring = np.clip((r - far) * DOT / 2, 0, 1) * eye
    lay(ring, IRIS_DARK)
    lay(np.clip((r - 1.3 - far) * DOT / 3, 0, 1) * eye, IRIS)
    lay(np.clip((r - 1.3 - far) * DOT / 3, 0, 1) * eye * np.clip((y - cy + 3) / 8, 0, 1), IRIS_DARK, 0.85)
    lay(np.clip((3.0 - far) * DOT / 2, 0, 1) * eye, (8, 12, 14))
    lay(np.clip((1.9 - np.hypot(x - cx + 2.6, y - cy - 1.6)) * DOT / 2, 0, 1) * eye, (255, 255, 255))
    # Lids
    top = spot(curve([(8.6, 3.6, 0.5), (11, 6.6, 1.4), (16, 11.4, 1.8), (25, 16.4, 1.9), (36, 19.9, 2.0), (46, 20.4, 2.0), (56, 17.6, 0.3)]))
    lay(top, INK)
    low = spot(curve([(53, 17.2, 0.7), (49.9, 11.3, 0.8), (44.3, 7.2, 0.7), (36, 4.2, 0.5), (26, 2.6, 0.45), (17, 2.4, 0.4), (11, 4.6, 0.4)]))
    lay(low, INK, 0.9)
    height += 1.1 * ndimage.gaussian_filter(top, DOT * 0.5) - 0.5 * eye
    # Brows
    parts = [[(5, 17.5, 2.6), (14, 22.0, 4.2), (28, 28.0, 4.4), (43, 32.2, 3.6)], [(48.5, 33.2, 3.0), (57, 33.0, 1.6), (63, 31.0, 0.1)]]  # with a cut in it
    edge = np.maximum(*[spot(curve([(a, b, w + 0.8) for a, b, w in line])) for line in parts])
    brow = np.maximum(*[spot(curve(line)) for line in parts])
    lay(edge, BROW_DARK)
    lay(brow, BROW)
    height += 2.0 * ndimage.gaussian_filter(brow, DOT * 0.7)
    # Three rising bars on the cheek, like steps
    for x0, tall in ((38, 5), (43.5, 8.5), (49, 12)):
        lay(spot(curve([(x0, -17, 1.5), (x0, -17 + tall, 1.5)])), (132, 88, 238))
    # Nose and mouth
    lay(spot(curve([(3.0, -21.6, 0.4), (5.4, -22.4, 1.2), (8.0, -21.8, 0.3)]), 0.2), LINE, 0.9)
    lay(spot(curve([(6.2, -4, 0.1), (7.4, -12, 0.5), (9.6, -18, 0.2)]), 0.5), LINE, 0.45)
    mouth = spot(curve([(-15.5, -46.4, 0.1), (-10, -44.7, 0.75), (0, -44.0, 0.9), (10, -44.7, 0.75), (15.5, -46.4, 0.1)]), 0.1, mirror=False)
    lay(mouth, (58, 24, 20))
    height -= 1.0 * mouth
    lay(spot(curve([(-8, -52.4, 0.2), (0, -53.2, 1.5), (8, -52.4, 0.2)]), 0.8, mirror=False), LINE, 0.6)
    lay(spot(curve([(16.2, -44.5, 0.1), (17.6, -46.8, 0.6), (17.0, -49.5, 0.1)]), 0.3), LINE, 0.6)
    return colour / 255, cover, height


def sample(image, x, y):
    """The drawing at places given in millimetres."""
    at = [(HIGH - y) * DOT, (x + SIDE) * DOT]
    if image.ndim == 2:
        return ndimage.map_coordinates(image, at, order=1, mode="constant")
    return np.stack([ndimage.map_coordinates(image[..., k], at, order=1, mode="constant") for k in range(image.shape[2])], -1)


if __name__ == "__main__":
    c, a, h = face()
    skin = np.array([222, 170, 132]) / 255
    Image.fromarray((255 * (c * a[..., None] + skin * (1 - a[..., None]))).astype("u1")).save("work/face.png")
