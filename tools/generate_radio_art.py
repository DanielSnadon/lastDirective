#!/usr/bin/env python3
"""Build original fictional radio UI imagery. Requires Pillow and Inkscape.

Portrait SVG originals are authored in tools/radio_art; runtime PNGs are
checked in so neither generator nor any additional packages are needed to play.
"""
from pathlib import Path
import math
import random
import subprocess
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/ui/radio"
OUT.mkdir(parents=True, exist_ok=True)
for source in sorted((ROOT / "tools/radio_art").glob("*.svg")):
    subprocess.run(
        [
            "inkscape", str(source), "--export-width=512", "--export-height=512",
            f"--export-filename={OUT / (source.stem + '.png')}",
        ],
        check=True,
        stdout=subprocess.DEVNULL,
    )

# Original, subtle receiver casing drawn as a true alpha PNG. The heat-stained
# bronze edges and brushed slate gradient belong to the game's archive palette.
W, H = 776, 128
rng = random.Random(9714)
frame = Image.new("RGBA", (W, H), (0, 0, 0, 0))
mask = Image.new("L", (W, H), 0)
ImageDraw.Draw(mask).polygon(
    [(13, 0), (W - 13, 0), (W - 1, 12), (W - 1, H - 13),
     (W - 13, H - 1), (12, H - 1), (0, H - 13), (0, 12)], fill=255
)
pixels = frame.load()
for y in range(H):
    for x in range(W):
        if not mask.getpixel((x, y)):
            continue
        v = (0.50 - abs(y / (H - 1) - 0.42)) * 14
        v += 2.3 * math.sin(x * 0.018) + rng.uniform(-1.9, 1.9)
        v += 1.7 * math.sin(y * 2.1)
        if y < 5 or y >= H - 6:
            v += 10
        pixels[x, y] = (int(18 + v), int(36 + v), int(40 + v), 250)
d = ImageDraw.Draw(frame)
d.line([(13, 2), (W - 13, 2), (W - 3, 12)], fill=(144, 158, 133, 220), width=2)
d.line([(W - 3, H - 14), (W - 13, H - 3), (12, H - 3)], fill=(75, 110, 106, 225), width=2)
d.polygon([(18, 12), (W-20, 12), (W-11, 21), (W-11, 29),
           (18, 29)], fill=(14, 30, 34, 214))
for x in (11, W-11):
    for y in (18, H-18):
        d.ellipse((x-3, y-3, x+3, y+3), fill=(31, 48, 49, 255), outline=(110, 127, 114, 230))
        d.line((x-2, y, x+2, y), fill=(118, 125, 107, 200))
for x in range(18, W-12, 31):
    # Sparse receiver etching, reserved to the narrow bottom bezel.
    d.line((x, H-6, x+9, H-6), fill=(125, 154, 142, 94), width=1)
frame.save(OUT / "frame.png", optimize=True)
