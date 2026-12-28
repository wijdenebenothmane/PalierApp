import sys
from pathlib import Path
from PIL import Image
out, per = Path(sys.argv[1]), int(sys.argv[2])
files = sorted(out.parent.glob(out.name + ".*.png"), key=lambda p: int(p.name.split(".")[-2]))
ims = [Image.open(f).convert("RGBA") for f in files]
ims = [Image.alpha_composite(Image.new("RGBA", i.size, (58, 58, 60, 255)), i).convert("RGB") for i in ims]  # the grey of the drawings
s = ims[0].size[0]
sheet = Image.new("RGB", (s * min(per, len(ims)), s * ((len(ims) + per - 1) // per)))
for i, im in enumerate(ims):
    sheet.paste(im, (i % per * s, i // per * s))
sheet.save(out)
for f in files:
    f.unlink()
