"""Poses the finished figure and paints it for one movement; Blender then draws it (render.py).

python scene.py <out.npz> slug:t[:yaw[:pitch[:zoom[:x:y:z]]]] ..."""
import sys

import numpy as np

from skin import FINGERS, WORK, Poses, deform, mirror, read_joint

WORKING, HELPING = 0x2A66F0, 0x8FB4FA
COLOURS = {"skin": 0xBCC4CB, "shorts": 0x262E35, "shoe": 0x323B43, "sole": 0xF1F3F5, "sock": 0xE6EAED, "accent": 0x2A66F0, "lace": 0xE9EDEF}


def linear(hexed):
    c = np.array([hexed >> 16 & 255, hexed >> 8 & 255, hexed & 255]) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


class Actor:
    def __init__(self, poses):
        d, four = np.load(WORK / "figure.npz"), np.load(WORK / "four.npz")
        self.d, self.poses, self.columns = d, poses, list(d["columns"])
        self.maps = np.load(WORK / "maps.npz")
        n = len(d["co"])
        flip = np.array([self.columns.index(c[:-1] + ("R" if c[-1] == "L" else "L")) if c[-2:] in (".L", ".R") else i for i, c in enumerate(self.columns)])
        self.co = np.concatenate([d["co"], d["co"] * [-1, 1, 1]])
        self.normal = np.concatenate([d["normal"], d["normal"] * [-1, 1, 1]])
        self.joint = np.concatenate([four["joint"], flip[four["joint"]]])
        self.weight = np.concatenate([four["weight"]] * 2)
        self.uv = np.concatenate([d["uv"]] * 2)
        self.tri = np.concatenate([d["tri"], d["tri"][:, ::-1] + n])
        self.rest = self.matrices(poses.rest, None)

    def matrices(self, joints, closed):
        at = {k: joints[i] for i, k in enumerate(self.poses.names)}
        out = []
        for c in self.columns:
            base, side = (c[:-2], c[-1]) if c[-2:] in (".L", ".R") else (c, "")
            if base in FINGERS:
                local = (self.d["fingers"] if closed is None else self.d["closed"] if closed["LR".index(side)] else self.d["opened"])[FINGERS.index(base)]
                out.append(at[f"hand.{side}"] @ (local if side == "L" else mirror(local)))
            else:
                out.append(at[c])
        return np.stack(out)

    def pose(self, frame):
        joints = np.stack([read_joint(r) for r in frame["joints"]])
        m = self.matrices(joints, [not o for o in frame["open"]]) @ np.linalg.inv(self.rest)
        return deform(self.co, self.joint, self.weight, m, self.normal)

    def paint(self, works, helps):
        """Colours of the square, linear, with the muscles at work lit up."""
        m = self.maps
        kind, region = m["kind"].astype(int), m["region"].astype(int)
        table = np.array([linear(COLOURS[k]) for k in ("skin", "shorts", "shoe", "sole", "sock")])
        colour = table[kind]
        colour = np.where((m["accent"] == 1)[..., None], linear(COLOURS["accent"]), colour)
        colour = np.where((m["accent"] == 2)[..., None], linear(COLOURS["lace"]), colour)
        colour = colour * (np.clip(m["shade"], 0.05, 1.5) ** 1.7)[..., None]
        level = np.zeros(20)
        level[helps], level[works] = 1, 2
        lit = level[region]
        glow = np.where(lit[..., None] == 2, linear(WORKING), linear(HELPING)) * (np.clip(m["shade"], 0.2, 1.5) ** 1.3)[..., None]
        k = np.where(lit > 0, np.clip(m["glow"] * 1.15, 0, 1), 0)[..., None]
        return colour * (1 - k) + glow * k, k[..., 0]


def gear(poses, items):
    points, tris, colours, base = [], [], [], 0
    for g in items:
        sp, st = poses.solids[g[0]]
        r, o, s = np.array(g[1:10]).reshape(3, 3).T, np.array(g[10:13]), np.array(g[13:16])
        points.append((sp * s) @ r.T + o), tris.append(st + base), colours.append(np.full(len(st), g[16]))
        base += len(sp)
    if not points:
        return np.zeros((0, 3)), np.zeros((0, 3), int), np.zeros(0, int)
    return np.concatenate(points), np.concatenate(tris), np.concatenate(colours)


if __name__ == "__main__":
    poses = Poses()
    actor = Actor(poses)
    out = {"uv": actor.uv, "tri": actor.tri, "nx": actor.maps["nx"], "ny": actor.maps["ny"], "kind": actor.maps["kind"]}
    for i, a in enumerate(sys.argv[2:]):
        slug, t, *rest = a.split(":")
        rest = [float(v) for v in rest]
        if slug == "rest":
            p, n = actor.co, actor.normal
            m, items = {"yaw": 30, "pitch": 5, "centre": [0, 0.9, 0], "reach": 1.0, "works": [], "helps": []}, []
        else:
            m = poses.moves[slug]
            frame = m["frames"][{"0": 0, "0.5": 1, "1": 2}[t]]
            (p, n), items = actor.pose(frame), frame["gear"]
        yaw, pitch = (rest + [m["yaw"], m["pitch"]][len(rest):])[:2]
        reach = m["reach"] * (rest[2] if len(rest) > 2 else 1)
        centre = rest[3:6] if len(rest) > 5 else m["centre"]
        colour, lit = actor.paint(m["works"], m["helps"])
        gp, gt, gc = gear(poses, items)
        out |= {f"{i}_p": p, f"{i}_n": n, f"{i}_colour": colour.astype("f4"), f"{i}_lit": lit.astype("f4"), f"{i}_gp": gp, f"{i}_gt": gt, f"{i}_gc": gc,
                f"{i}_cam": np.array([yaw, pitch, *centre, reach])}
    np.savez(sys.argv[1], n=len(sys.argv) - 2, **out)
