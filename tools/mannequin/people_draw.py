"""What the drawings of the man and the woman (work/ref) show of a head: colours for places on the model, seen from the front, the side, the back and above."""
import numpy as np
from PIL import Image
from scipy import ndimage

from people_head import PEOPLE
from skin import WORK

# Where each view of the head is (left, top, right, bottom); [back]: its middle; [top]: the middle of the head seen from above, and millimetres per point.
VIEWS = {"man": dict(front=(26, 652, 326, 912), side=(372, 656, 603, 912), back=(620, 658, 900, 905), middle=767, top=(1367, 212, 2.15)),
         "woman": dict(front=(48, 648, 300, 905), side=(381, 658, 660, 1000), back=(640, 660, 925, 1000), middle=782, top=(1377, 198, 1.9))}


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Drawing:
    def __init__(self, who):
        self.man, self.who, self.views = who == "man", PEOPLE[who], VIEWS[who]
        self.all = np.asarray(Image.open(WORK / "ref" / f"{who}.jpg").convert("RGB"), float) / 255
        self.skin = {k: self._view(*self.views[k], 6 if k == "side" else 3) for k in ("front", "side", "back")}
        self.hair = {k: (self._only_hair(v), at) for k, (v, at) in self.skin.items()}
        if self.views["top"]:
            x, y, _ = self.views["top"]
            box = (int(x) - 60, int(y) - 60, int(x) + 60, int(y) + 60)
            self.hair["top"] = self._only_hair(self.all[box[1]:box[3], box[0]:box[2]]), box[:2]

    def _view(self, x0, y0, x1, y1, inside):
        """One view, without its background: hair and skin go on past their outline."""
        v = self.all[y0:y1, x0:x1]
        ground = np.median(np.concatenate([v[:12, :12].reshape(-1, 3), v[:12, -12:].reshape(-1, 3)]), 0)
        like = np.abs(ndimage.gaussian_filter(v, (0.6, 0.6, 0)) - ground).max(-1) < 0.055
        parts, _ = ndimage.label(like)
        sizes = np.bincount(parts.ravel())
        out = np.isin(parts, np.flatnonzero(sizes > 400)[1:]) if sizes.size > 1 else np.zeros_like(like)
        out = ndimage.binary_dilation(out, iterations=inside)
        _, (i, j) = ndimage.distance_transform_edt(out, return_indices=True)
        return v[i, j], (x0, y0)

    def _only_hair(self, v):
        """Skin, cloth and background give way to the hair next to them."""
        soft = ndimage.gaussian_filter(v, (0.8, 0.8, 0))
        warm = soft[..., 0] - soft[..., 2]
        hair = (soft[..., 0] < (0.36 if self.man else 0.42)) & (warm > 0.012)
        hair = ndimage.binary_erosion(ndimage.binary_opening(hair, iterations=1), iterations=2)
        parts, _ = ndimage.label(hair)
        sizes = np.bincount(parts.ravel())
        hair = parts == sizes[1:].argmax() + 1  # neither brows nor beard
        _, (i, j) = ndimage.distance_transform_edt(~hair, return_indices=True)
        return v[i, j]

    @staticmethod
    def look(picture, x, y):
        v, (x0, y0) = picture
        return np.stack([ndimage.map_coordinates(v[..., k], [np.clip(y - y0, 0, v.shape[0] - 1), np.clip(x - x0, 0, v.shape[1] - 1)], order=3, mode="nearest") for k in range(3)], 1)

    def places(self, mm):
        w = self.who
        return mm[:, 0] / w["scale"], w["nose"][0] + (-mm[:, 2] - w["nose"][1]) / w["scale"], w["eye"][0] - (mm[:, 1] - w["eye"][1]) / w["scale"]

    def seen(self, mm, facing, hair=False, front=None, tail=None):
        """The colour at places of the model (millimetres: left, up, front) which look into the direction [facing]."""
        across, side, down = self.places(mm)
        views = self.hair if hair else self.skin
        front = ease(0.22, 0.58, facing[:, 2]) if front is None else front
        nape = ease(-0.35, -0.75, facing[:, 2]) * (self.man or hair)
        if tail is not None:  # what hangs behind the head is drawn from the back, whichever way it looks
            front = np.where(tail, 0, front)
            nape = np.where(tail, ease(0.30, 0.62, np.abs(facing[:, 2])), nape)
        one, two = self.look(views["front"], self.who["middle"] + across, down), self.look(views["side"], side, down)
        back = self.look(views["back"], self.views["middle"] - across, down)
        out = one * front[:, None] + (two * (1 - nape[:, None]) + back * nape[:, None]) * (1 - front[:, None])
        if hair and self.views["top"]:
            x, y, scale = self.views["top"]
            above = self.look(views["top"], x + mm[:, 0] / scale, y + (mm[:, 2] - 20) / scale)
            k = (ease(0.62, 0.88, facing[:, 1]) * (1 if tail is None else ~tail))[:, None]
            out = out * (1 - k) + above * k
        return np.clip(out, 0, 1)
