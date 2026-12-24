"""Draws the faces of the weight plates, side by side, into app/assets/figure/plates.webp. The colours are those of props.dart."""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

APP = Path(__file__).resolve().parents[2] / "app"
PLATES = {25: 0xD8393E, 20: 0x2F66DD, 15: 0xE9B21C, 10: 0x23A062, 5: 0xE9EDEF}
N, UP = 384, 3


def font(size, weight):
    f = ImageFont.truetype(str(APP / "assets" / "fonts" / "Archivo.ttf"), size)
    axes = f.get_variation_axes()
    f.set_variation_by_axes([weight if b"eight" in a["name"] or a["maximum"] >= 700 else a["default"] for a in axes])
    return f


sheet = Image.new("RGB", (N * len(PLATES), N))
for i, (kg, colour) in enumerate(PLATES.items()):
    size = N * UP
    rgb = tuple(colour >> s & 255 for s in (16, 8, 0))
    ink = (43, 52, 58) if kg in (5, 15) else (246, 248, 249)
    face = Image.new("RGB", (size, size), rgb)
    draw = ImageDraw.Draw(face)
    for r, wide in ((0.447, 0.006), (0.405, 0.0025)):
        draw.ellipse([size * (0.5 - r)] * 2 + [size * (0.5 + r)] * 2, outline=ink, width=round(size * wide))
    for turn, text, f, away in ((0, f"{kg} KG", font(round(size * 0.13), 850), 0.285), (180, f"{kg} KG", font(round(size * 0.13), 850), 0.285), (90, "PALIER", font(round(size * 0.055), 750), 0.29), (270, "PALIER", font(round(size * 0.055), 750), 0.29)):
        layer = Image.new("L", (size, size))
        ImageDraw.Draw(layer).text((size / 2, size * (0.5 - away)), text, 255, f, anchor="mm")
        face.paste(ink, mask=layer.rotate(turn))
    sheet.paste(face.resize((N, N), Image.LANCZOS), (i * N, 0))
out = APP / "assets" / "figure" / "plates.webp"
sheet.save(out, quality=88, method=6)
sheet.save("work/plates.png")
print(out.name, out.stat().st_size // 1024, "KB")
