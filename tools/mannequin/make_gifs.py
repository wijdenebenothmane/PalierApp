"""Makes app/assets/moves/<exercise>.gif for every movement, from the same 3D scenes as the guide in the app.

    python tools/mannequin/make_gifs.py            all of them
    python tools/mannequin/make_gifs.py squat dip  only these

Needs Flutter on the path, Pillow and numpy.
"""
import os
import pathlib
import shutil
import struct
import subprocess
import sys
import tempfile

import numpy as np
from PIL import GifImagePlugin, Image

SIZE, SCALE = 160, 2
COLOURS, VIVID = 47, 15
ROOT = pathlib.Path(__file__).resolve().parents[2]
APP, OUT = ROOT / "app", ROOT / "app" / "assets" / "moves"
WORKERS = 2


def frames(folder, only):
    flutter = shutil.which("flutter")
    jobs = []
    for share in range(WORKERS):
        env = dict(os.environ, SIZE=str(SIZE * SCALE), OUT=folder, SHARE=str(share), OF=str(WORKERS))
        if only:
            env["ONLY"] = ",".join(only)
        jobs.append(subprocess.Popen([flutter, "test", "--no-pub", "tool/gif_frames.dart"], cwd=APP, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True))
    for job in jobs:
        text = job.communicate()[0]
        if job.returncode:
            sys.exit(text)


def palette(sheet):
    """Mostly greys, with room kept for the few pixels that matter: the working muscles and the plates."""
    rgb = np.asarray(sheet).reshape(-1, 3).astype(int)
    vivid = rgb.max(1) - rgb.min(1) > 42
    chosen = []
    for pixels, count in ((rgb[~vivid], COLOURS - VIVID), (rgb[vivid], VIVID)):
        if len(pixels):
            strip = Image.fromarray(pixels.astype("uint8").reshape(1, -1, 3)[:, :60000 * 8:8])
            chosen += strip.quantize(count, method=Image.MEDIANCUT).getpalette()[: count * 3]
    chosen += [0] * (COLOURS * 3 - len(chosen))
    return chosen


def nearest(rgb, colours):
    """Index of the closest colour for each pixel. Pillow's own matching is approximate, which leaves grain."""
    packed = rgb[..., 0].astype(np.uint32) << 16 | rgb[..., 1].astype(np.uint32) << 8 | rgb[..., 2]
    unique, where = np.unique(packed, return_inverse=True)
    points = np.stack([unique >> 16, unique >> 8 & 255, unique & 255], 1).astype(np.int32)
    best = np.concatenate([((part[:, None] - colours[None]) ** 2 * (3, 4, 2)).sum(2).argmin(1) for part in np.array_split(points, 1 + len(points) // 20000)])
    return best[where].reshape(packed.shape)


def assemble(strip):
    slug, second, _ = strip.name.split(".")
    sheet = Image.open(strip).convert("RGB")
    count = sheet.width // sheet.height
    sheet = sheet.resize((SIZE * count, SIZE), Image.LANCZOS)
    # One palette for the whole film, so that nothing flickers.
    colours = palette(sheet)
    pixels = nearest(np.asarray(sheet), np.array(colours).reshape(-1, 3))
    pause = {0: 520, int(second): 380}
    clear = COLOURS  # one more index, for "same as before"
    bits = 6
    out = [b"GIF89a", struct.pack("<HHBBB", SIZE, SIZE, 0xF0 | (bits - 1), 0, 0), bytes(colours) + bytes(3 * (2**bits - COLOURS)),
           b"\x21\xff\x0bNETSCAPE2.0\x03\x01\x00\x00\x00"]
    before = None
    for i in range(count):
        now = pixels[:, SIZE * i : SIZE * (i + 1)]
        x = y = 0
        part = now
        if before is not None:
            rows, columns = np.where(now != before)
            if len(rows):
                y, y2, x, x2 = rows.min(), rows.max() + 1, columns.min(), columns.max() + 1
            else:
                y2 = x2 = 1
            part = np.where(now == before, clear, now)[y:y2, x:x2]
        frame = Image.fromarray(part.astype("uint8"), "P")
        frame.putpalette(colours + [0, 0, 0])
        out += GifImagePlugin.getdata(frame, (int(x), int(y)), duration=pause.get(i, 80), disposal=1, transparency=clear)
        before = now
    out.append(b";")
    target = OUT / f"{slug}.gif"
    target.write_bytes(b"".join(out))
    return target.stat().st_size


with tempfile.TemporaryDirectory() as folder:
    frames(folder, sys.argv[1:])
    sizes = [assemble(p) for p in sorted(pathlib.Path(folder).glob("*.png"))]
    print(f"{len(sizes)} GIFs, {sum(sizes) / 1024:.0f} KB in all, largest {max(sizes) / 1024:.0f} KB")
