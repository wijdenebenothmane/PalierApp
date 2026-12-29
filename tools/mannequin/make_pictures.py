"""Makes app/assets/moves/<exercise>.webp, the small animated pictures, with the same 3D scenes as the guide in the app.

    python tools/mannequin/make_pictures.py            all exercises, by everybody
    python tools/mannequin/make_pictures.py squat dip  only these
    python tools/mannequin/make_pictures.py man woman  those these two show, in app/assets/moves/man and .../woman; also
                                                       anatomy for the grey figure, whose pictures are in app/assets/moves itself

    python tools/mannequin/make_pictures.py cardio     only the cardio machines, which are stills, in app/assets/cardio

It also makes the small round faces to choose from, app/assets/figure/<who>/face.webp.

Needs Flutter and Node on the path, Chrome or Edge, and Pillow. Run `npm install` in tools/e2e once.
"""
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

from PIL import Image

SIZE, ACROSS, DOWN, COUNT = 200, 4, 3, 36
ROOT = pathlib.Path(__file__).absolute().parents[2]  # not resolve(): Flutter needs a path without spaces, if need be a drive made by subst
LOOKS = {"man": "man", "woman": "woman", "anatomy": ""}
APP = ROOT / "app"
MOVES = {}
CARDIO = re.findall(r"\bMove\(\s*'([a-z-]+)'", (APP / "tool" / "cardio.dart").read_text(encoding="utf8"))
for file in (APP / "lib" / "moves").glob("*.dart"):
    for slug, body in re.findall(r"\bMove\(\s*'([a-z-]+)',(.*?)\bact:", file.read_text(encoding="utf8"), re.S):
        MOVES[slug] = "lowerFirst: true" in body


def assemble(folder, page, place, slug, look):
    frames = []
    for i in range(COUNT):
        sheet = Image.open(folder / f"{page}.{i:02}.png").convert("RGB")
        tile = sheet.width // ACROSS
        x, y = place % ACROSS * tile, place // ACROSS * tile
        frames.append(sheet.crop((x, y, x + tile, y + tile)).resize((SIZE, SIZE), Image.LANCZOS))
    # A rest at both ends; the second one is where the way back starts.
    pause = {0: 380, 15 if MOVES[slug] else 21: 260}
    target = APP / "assets" / "moves" / look / f"{slug}.webp"
    target.parent.mkdir(parents=True, exist_ok=True)
    frames[0].save(target, save_all=True, append_images=frames[1:], duration=[pause.get(i, 50) for i in range(COUNT)], loop=0, quality=62, method=6, minimize_size=True)
    return target.stat().st_size


def still(folder, page, place, slug, look):
    sheet = Image.open(folder / f"{page}.00.png").convert("RGB")
    tile = sheet.width // ACROSS
    x, y = place % ACROSS * tile, place // ACROSS * tile
    target = APP / "assets" / "cardio" / look / f"{slug}.webp"
    target.parent.mkdir(parents=True, exist_ok=True)
    sheet.crop((x, y, x + tile, y + tile)).save(target, quality=84, method=6)
    return target.stat().st_size


asked = [a for a in sys.argv[1:] if a not in LOOKS]
slugs = [a for a in asked if a != "cardio"] or ([] if asked else sorted(MOVES))
# What to make: how, which ones, and from how many frames.
jobs = [job for job in [(assemble, slugs, COUNT), (still, CARDIO if not asked or "cardio" in asked else [], 1)] if job[1]]
looks = [LOOKS[a] for a in sys.argv[1:] if a in LOOKS] or list(LOOKS.values())
node, here = shutil.which("node"), pathlib.Path(__file__).parent
with tempfile.TemporaryDirectory() as folder:
    folder = pathlib.Path(folder)
    page = folder / "page"
    subprocess.run([shutil.which("flutter"), "build", "web", "--release", "--no-wasm-dry-run", "--no-web-resources-cdn", "-t", "tool/studio_page.dart", "-o", str(page)], cwd=APP, check=True)
    for look, (make, slugs, frames) in [(look, job) for look in looks for job in jobs]:
        shots = folder / f"shots-{look}"
        shots.mkdir()
        subprocess.run([node, str(here / "film.mjs"), str(page), str(shots), ",".join(slugs), str(APP / "assets" / "figure" / look / "face.webp"), *([look] if look else [])], check=True, env={**os.environ, "FRAMES": str(frames)})
        with ThreadPoolExecutor(4) as pool:
            sizes = list(pool.map(lambda i: make(shots, i // (ACROSS * DOWN), i % (ACROSS * DOWN), slugs[i], look), range(len(slugs))))
        shutil.rmtree(shots)
        print(f"{look or 'anatomy'}: {len(sizes)} pictures, {sum(sizes) / 1024:.0f} KB in all, largest {max(sizes) / 1024:.0f} KB", flush=True)
