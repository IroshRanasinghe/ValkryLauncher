"""Cuts the front and rear Aqua views out of the multi-view renders.

Usage: python3 art/turn_views.py   (macOS: grey uses art/cutout.swift)
Writes assets/cars/aqua_photo/<paint>_<front|rear>.webp on the same
1200 x 474 canvas and ground line as the side photos.
"""
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/cars/aqua_photo"
W, H = 1200, 474
CAR_H, TOP = 466, 1

BLACK = "Black Toyota Aqua Multi-View Render.png"
GREY = "Toyota Aqua 2011 Gray Metallic Color Guide.png"

# (paint, view): (render, crop box, already transparent)
VIEWS = {
    ("black", "front"): (BLACK, (1008, 25, 1534, 455), True),
    ("black", "rear"): (BLACK, (20, 500, 540, 950), True),
    ("grey", "front"): (GREY, (1005, 12, 1515, 445), False),
    ("grey", "rear"): (GREY, (60, 438, 535, 850), False),
}


def cut_out(image: Image.Image) -> Image.Image:
    """Removes the background with Apple's Vision framework."""
    with tempfile.TemporaryDirectory() as tmp:
        src, dst = Path(tmp) / "in.png", Path(tmp) / "out.png"
        image.convert("RGB").save(src)
        subprocess.run(["swift", ROOT / "art/cutout.swift", src, dst], check=True)
        return Image.open(dst).convert("RGBA")


for (paint, view), (render, box, transparent) in VIEWS.items():
    car = Image.open(ROOT / render).crop(box)
    car = car.convert("RGBA") if transparent else cut_out(car)
    # Faint leftovers (shadow, halo) would show as a smudge on the floor.
    alpha = car.getchannel("A").point(lambda a: 0 if a < 40 else a)
    car.putalpha(alpha)
    car = car.crop(alpha.point(lambda a: 255 if a > 128 else 0).getbbox())
    car = car.resize((round(car.width * CAR_H / car.height), CAR_H), Image.LANCZOS)
    canvas = Image.new("RGBA", (W, H))
    canvas.alpha_composite(car, ((W - car.width) // 2, TOP))
    out = OUT / f"{paint}_{view}.webp"
    canvas.save(out, quality=88)
    print(out.name, car.size, out.stat().st_size)
