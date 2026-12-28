"""The two signs on the clothes in the drawings, drawn as shapes: the trefoil on the hoodie, the three bars on trousers and shorts, each over its
name. Only for the private use this app is made for: the signs belong to their owner."""
import numpy as np
from PIL import Image, ImageDraw
from scipy.interpolate import CubicSpline

FINE = 800  # points per unit


class Sheet:
    """Paper from (x0, y0) to (x1, y1), y up."""

    def __init__(self, x0, y0, x1, y1):
        self.box = x0, y0, x1, y1
        self.image = Image.new("L", (int((x1 - x0) * FINE), int((y1 - y0) * FINE)))
        self.draw = ImageDraw.Draw(self.image)

    def _at(self, points):
        x0, _, _, y1 = self.box
        return [((x - x0) * FINE, (y1 - y) * FINE) for x, y in np.asarray(points, float)]

    def shape(self, points, ink=255):
        self.draw.polygon(self._at(points), fill=ink)

    def ring(self, x, y, out, wide):
        for r, ink in ((out, 255), (out - wide, 0)):
            self.draw.ellipse([v for p in self._at([(x - r, y + r), (x + r, y - r)]) for v in p], fill=ink)

    def line(self, points, wide):
        for x, y in points:
            self.draw.ellipse([v for p in self._at([(x - wide / 2, y + wide / 2), (x + wide / 2, y - wide / 2)]) for v in p], fill=255)

    def name(self, x, y, wide):
        """The word, [wide] in all, standing on [y]: circles and stems."""
        r, stem, gap = 0.5, 0.265, 0.10  # half the height of the small letters, the lines, between letters
        widths = [2 * r + 0.03, 2 * r + 0.03, stem, 2 * r + 0.03, 2 * r + 0.03, 0.74]
        k = wide / (sum(widths) + 5 * gap)
        at = x
        for letter, w in zip("adidas", widths):
            box = lambda a, b, c, d: self.shape([(at + a * k, y + b * k), (at + c * k, y + b * k), (at + c * k, y + d * k), (at + a * k, y + d * k)])
            if letter in "ad":
                self.ring(at + r * k, y + r * k, r * k, stem * k)
                box(w - stem, 0, w, 1 if letter == "a" else 1.42)
            elif letter == "i":
                box(0, 0, w, 1), box(0, 1.14, w, 1.42)
            else:
                t = np.linspace(0, 1, 160)
                s = CubicSpline(np.linspace(0, 1, 9), [(0.60, 0.74), (0.49, 0.855), (0.30, 0.865), (0.165, 0.75), (0.32, 0.545), (0.55, 0.41), (0.57, 0.215), (0.38, 0.133), (0.135, 0.245)])(t)
                self.line(s * k + [at, y], 0.245 * k)
            at += (w + gap) * k

    def done(self, points=1000):
        """Ink from 0 to 1, [points] across, and height over width."""
        x0, y0, x1, y1 = self.box
        high = int(points * (y1 - y0) / (x1 - x0))
        return np.asarray(self.image.resize((points, high), Image.LANCZOS), float) / 255


def curve(points, n=80):
    points = np.array(points, float)
    return CubicSpline(np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]), points, axis=0)(np.linspace(0, np.linalg.norm(np.diff(points, axis=0), axis=1).sum(), n))


def trefoil():
    s = Sheet(-1.06, -0.62, 1.06, 1.30)
    half = curve([(0, 1.25), (0.13, 1.08), (0.235, 0.86), (0.278, 0.62), (0.262, 0.40), (0.19, 0.18), (0, -0.05)])
    outer = curve([(1.0, 0.885), (0.965, 0.70), (0.865, 0.49), (0.70, 0.29), (0.47, 0.12), (0.22, 0.015), (0, -0.05)])
    inner = curve([(0, -0.05), (0.17, 0.16), (0.27, 0.35), (0.375, 0.53), (0.54, 0.69), (0.75, 0.81), (1.0, 0.885)])
    for m in ([1, 1], [-1, 1]):
        s.shape(np.concatenate([outer, inner]) * m)
    grown = np.concatenate([half, half[::-1] * [-1, 1]])
    s.shape((grown - [0, 0.6]) * [1.17, 1.0] + [0, 0.6], 0)  # a gap beside the leaf in the middle
    s.shape(grown)
    s.shape(np.concatenate([outer[outer[:, 1] < 0.45], (outer[outer[:, 1] < 0.45] * [-1, 1])[::-1]]))  # below they are one
    for low, high in ((0.445, 0.495), (0.295, 0.335), (0.165, 0.200)):
        s.shape([(-1.06, low), (1.06, low), (1.06, high), (-1.06, high)], 0)
    s.name(-0.95, -0.52, 1.90)
    return s.done()


def bars():
    s = Sheet(-0.12, -0.47, 1.62, 1.08)
    way, side, wide = np.array([0.5, -0.866]), np.array([0.866, 0.5]), 0.375
    for right, high in ((0.44, 0.30), (0.955, 0.63), (1.47, 1.0)):
        # Right end of the foot, then up along the bar.
        a = np.array([right, 0.0])
        top = a - way * (high / 0.866)
        left = top - side * wide
        s.shape([a, top, left, left + way * (left[1] / 0.866)])
    s.name(0.0, -0.43, 1.50)
    return s.done()


if __name__ == "__main__":
    a, b = trefoil(), bars()
    out = Image.new("RGB", (2050, max(len(a), len(b))), (190, 205, 225))
    out.paste((22, 64, 70), (0, 0), Image.fromarray((a * 255).astype("u1")))
    out.paste((20, 20, 24), (1050, 0, 2050, out.height)), out.paste((240, 240, 245), (1050, 0), Image.fromarray((b * 255).astype("u1")))
    out.resize((1025, out.height // 2)).save("work/v/logo.png")
