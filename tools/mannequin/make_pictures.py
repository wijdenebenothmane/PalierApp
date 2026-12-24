"""Makes app/assets/moves/<exercise>.webp, the small animated pictures, with the same 3D scenes as the guide in the app.

    python tools/mannequin/make_pictures.py            all of them
    python tools/mannequin/make_pictures.py squat dip  only these
    python tools/mannequin/make_pictures.py anime      those of the anime mode, in app/assets/moves/anime

Needs Flutter and Node on the path, Chrome or Edge, and Pillow. Run `npm install` in tools/e2e once.
"""
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

from PIL import Image

SIZE, ACROSS, DOWN, COUNT = 200, 4, 3, 22
ROOT = pathlib.Path(__file__).resolve().parents[2]
ANIME = "anime" in sys.argv[1:]
APP, OUT = ROOT / "app", ROOT / "app" / "assets" / "moves" / ("anime" if ANIME else "")
OUT.mkdir(parents=True, exist_ok=True)
MOVES = {}
for file in (APP / "lib" / "moves").glob("*.dart"):
    for slug, body in re.findall(r"\bMove\(\s*'([a-z-]+)',(.*?)\bact:", file.read_text(encoding="utf8"), re.S):
        MOVES[slug] = "lowerFirst: true" in body


def assemble(folder, page, place, slug):
    frames = []
    for i in range(COUNT):
        sheet = Image.open(folder / f"{page}.{i:02}.png").convert("RGB")
        tile = sheet.width // ACROSS
        x, y = place % ACROSS * tile, place // ACROSS * tile
        frames.append(sheet.crop((x, y, x + tile, y + tile)).resize((SIZE, SIZE), Image.LANCZOS))
    # A rest at both ends; the second one is where the way back starts.
    pause = {0: 420, 9 if MOVES[slug] else 13: 300}
    target = OUT / f"{slug}.webp"
    frames[0].save(target, save_all=True, append_images=frames[1:], duration=[pause.get(i, 80) for i in range(COUNT)], loop=0, quality=62, method=6, minimize_size=True)
    return target.stat().st_size


slugs = [a for a in sys.argv[1:] if a != "anime"] or sorted(MOVES)
with tempfile.TemporaryDirectory() as folder:
    folder = pathlib.Path(folder)
    page, shots = folder / "page", folder / "shots"
    shots.mkdir()
    subprocess.run([shutil.which("flutter"), "build", "web", "--release", "--no-wasm-dry-run", "--no-web-resources-cdn", "-t", "tool/studio_page.dart", "-o", str(page)], cwd=APP, check=True)
    subprocess.run([shutil.which("node"), str(pathlib.Path(__file__).with_name("film.mjs")), str(page), str(shots), ",".join(slugs), *(["anime"] if ANIME else [])], check=True)
    sizes = [assemble(shots, i // (ACROSS * DOWN), i % (ACROSS * DOWN), slug) for i, slug in enumerate(slugs)]
    print(f"{len(sizes)} pictures, {sum(sizes) / 1024:.0f} KB in all, largest {max(sizes) / 1024:.0f} KB")
