"""Draws every icon of the app from one shape: three plates climbing like stairs, the pin in the top one.

Run from the root of the repo: python tools/icons/make_icons.py
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw

APP = Path("app")
RUBBER, CHALK, YELLOW = (28, 33, 37, 255), (238, 242, 244, 255), (255, 194, 26, 255)
SCALE = 4  # drawn larger, then reduced, for clean edges


def mark(size, ground, fill, low=CHALK, top=YELLOW, radius=0.0):
    """`fill` is how much of the square the drawing takes, `radius` rounds the ground."""
    big = size * SCALE
    image = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    if ground:
        draw.rounded_rectangle((0, 0, big - 1, big - 1), radius * big, fill=ground)
    unit = big * fill / 48
    # The drawing spans 3..47 by 9..42 on a 48 grid: centre it.
    left, up = big / 2 - 25 * unit, big / 2 - 25.5 * unit
    for x, y, w, h, colour in ((3, 33, 38, 9, low), (14, 21, 27, 9, low), (25, 9, 16, 9, top), (40, 11.5, 7, 4, top)):
        draw.rounded_rectangle((left + x * unit, up + y * unit, left + (x + w) * unit, up + (y + h) * unit), min(2, h / 3) * unit, fill=colour)
    return image.resize((size, size), Image.LANCZOS)


def save(image, path, opaque=False):
    path.parent.mkdir(parents=True, exist_ok=True)
    (image.convert("RGB") if opaque else image).save(path, optimize=True)


web = APP / "web"
save(mark(64, RUBBER, 0.8, radius=0.2), web / "favicon.png")
for s in (192, 512):
    save(mark(s, RUBBER, 0.72, radius=0.2), web / f"icons/Icon-{s}.png")
    save(mark(s, RUBBER, 0.56), web / f"icons/Icon-maskable-{s}.png", opaque=True)
save(mark(180, RUBBER, 0.68), web / "icons/apple-touch-icon.png", opaque=True)
WHITE = (255, 255, 255, 255)
save(mark(96, None, 0.95, WHITE, WHITE), web / "icons/badge-96.png")

res = APP / "android/app/src/main/res"
for name, ratio in (("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)):
    save(mark(int(48 * ratio), RUBBER, 0.72, radius=0.22), res / f"mipmap-{name}/ic_launcher.png")
    # Adaptive icon: 108dp of which the launcher may crop all but the central 66.
    save(mark(int(108 * ratio), None, 0.44), res / f"mipmap-{name}/ic_launcher_foreground.png")
    save(mark(int(24 * ratio), None, 0.95, WHITE, WHITE), res / f"drawable-{name}/ic_notification.png")

icons = APP / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
for entry in json.loads((icons / "Contents.json").read_text())["images"]:
    size = round(float(entry["size"].split("x")[0]) * int(entry["scale"][0]))
    save(mark(size, RUBBER, 0.68), icons / entry["filename"], opaque=True)  # the App Store refuses transparency
launch = APP / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
for suffix, ratio in (("", 1), ("@2x", 2), ("@3x", 3)):
    save(mark(96 * ratio, RUBBER, 0.72, radius=0.2), launch / f"LaunchImage{suffix}.png")
print("done")
