#!/usr/bin/env python3
"""Painterly 2027 visual polish: feathered terrain, tufts, shadows, richer wildlife."""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "SiegeWarsOnline" / "Resources" / "MedievalArt"


def save(img: Image.Image, name: str) -> None:
    img.save(OUT / f"{name}.png", optimize=True)


def feather_diamond(img: Image.Image, feather: float = 7.5) -> Image.Image:
    arr = np.asarray(img.convert("RGBA")).astype(np.float32)
    h, w = arr.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    nx = np.abs((xx + 0.5) / w * 2 - 1)
    ny = np.abs((yy + 0.5) / h * 2 - 1)
    diamond = nx + ny
    edge = np.clip((1.02 - diamond) * (min(w, h) / feather), 0, 1)
    arr[..., 3] *= edge
    # Soft inner mottling so neighboring tiles blend instead of reading as a grid.
    mottling = 0.92 + 0.08 * np.sin(xx * 0.17) * np.cos(yy * 0.21)
    arr[..., :3] *= mottling[..., None]
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


def tuft(seed: int, flower: bool = False) -> Image.Image:
    rng = np.random.default_rng(seed)
    img = Image.new("RGBA", (48, 40), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    draw.ellipse((8, 28, 40, 38), fill=(40, 70, 36, 70))
    for _ in range(7):
        x = int(rng.integers(10, 36))
        h = int(rng.integers(12, 26))
        color = (86 + int(rng.integers(0, 40)), 160 + int(rng.integers(0, 40)), 58, 230)
        draw.polygon([(x, 32), (x - 3, 32 - h), (x + 2, 32 - h + 4)], fill=color)
    if flower:
        cx, cy = 24, 16
        petal = (246, 214, 72, 240) if seed % 2 == 0 else (232, 112, 168, 240)
        for ang in range(0, 360, 72):
            rad = math.radians(ang)
            px = cx + int(math.cos(rad) * 6)
            py = cy + int(math.sin(rad) * 5)
            draw.ellipse((px - 3, py - 3, px + 3, py + 3), fill=petal)
        draw.ellipse((cx - 2, cy - 2, cx + 2, cy + 2), fill=(255, 236, 140, 255))
    return img.filter(ImageFilter.SMOOTH)


def shadow() -> Image.Image:
    img = Image.new("RGBA", (96, 40), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    draw.ellipse((6, 8, 90, 34), fill=(28, 36, 22, 110))
    return img.filter(ImageFilter.GaussianBlur(radius=2.4))


def wildlife(kind: str, frame: int) -> Image.Image:
    img = Image.new("RGBA", (120, 100), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    hop = [0, -7, -2, -9][frame % 4] if kind == "rabbit" else [0, -2, 0, -3][frame % 4]
    outline = (72, 42, 24, 255)
    if kind == "deer":
        body = (176, 118, 64, 255)
        belly = (214, 168, 112, 255)
        draw.ellipse((22, 38 + hop, 86, 72 + hop), fill=body, outline=outline, width=2)
        draw.ellipse((34, 50 + hop, 74, 70 + hop), fill=belly)
        draw.ellipse((70, 24 + hop, 102, 54 + hop), fill=body, outline=outline, width=2)
        draw.polygon([(84, 26 + hop), (78, 6 + hop), (90, 24 + hop)], fill=(110, 70, 34, 255), outline=outline)
        draw.polygon([(94, 26 + hop), (108, 6 + hop), (98, 26 + hop)], fill=(110, 70, 34, 255), outline=outline)
        draw.rectangle((34, 66 + hop, 42, 86 + hop), fill=(120, 74, 36, 255))
        draw.rectangle((66, 66 + hop, 74, 86 + hop), fill=(120, 74, 36, 255))
        draw.ellipse((90, 34 + hop, 96, 40 + hop), fill=(28, 22, 18, 255))
        draw.ellipse((78, 30 + hop, 86, 36 + hop), fill=(232, 196, 160, 255))
    else:
        body = (222, 206, 180, 255)
        draw.ellipse((30, 46 + hop, 82, 78 + hop), fill=body, outline=outline, width=2)
        draw.ellipse((64, 30 + hop, 96, 58 + hop), fill=body, outline=outline, width=2)
        draw.ellipse((72, 10 + hop, 82, 36 + hop), fill=(236, 188, 188, 255), outline=outline)
        draw.ellipse((84, 10 + hop, 94, 36 + hop), fill=(236, 188, 188, 255), outline=outline)
        draw.ellipse((84, 40 + hop, 90, 46 + hop), fill=(28, 22, 18, 255))
        draw.ellipse((74, 68 + hop, 90, 80 + hop), fill=(244, 244, 238, 255))
    return img.filter(ImageFilter.SMOOTH)


def deposit_prop(kind: str) -> Image.Image:
    img = Image.new("RGBA", (180, 156), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    outline = (72, 42, 24, 255)
    palettes = {
        "stone": [(226, 222, 210), (198, 194, 182), (240, 236, 226), (176, 172, 162)],
        "coal": [(36, 38, 44), (22, 22, 26), (58, 60, 68), (16, 16, 18)],
        "iron": [(176, 92, 52), (120, 124, 130), (204, 118, 68), (88, 90, 96)],
        "gold": [(232, 188, 52), (168, 162, 150), (255, 220, 90), (120, 116, 108)],
        "mountain": [(214, 210, 198), (176, 172, 162), (236, 232, 220), (150, 146, 138)],
    }
    colors = palettes[kind]
    rocks = [(28, 78, 96, 136), (70, 46, 140, 128), (48, 28, 112, 98), (96, 64, 158, 132)]
    for i, box in enumerate(rocks):
        color = colors[i % len(colors)]
        draw.ellipse(box, fill=color + (255,), outline=outline, width=2)
        hi = tuple(min(255, c + 36) for c in color)
        draw.ellipse((box[0] + 12, box[1] + 10, box[0] + 34, box[1] + 26), fill=hi + (170,))
    if kind == "gold":
        for x, y in ((86, 58), (112, 78), (68, 90)):
            draw.polygon([(x, y - 7), (x + 5, y), (x, y + 7), (x - 5, y)], fill=(255, 240, 150, 240))
    if kind == "iron":
        draw.polygon([(78, 70), (104, 62), (110, 86), (82, 92)], fill=(168, 78, 46, 230))
    return img.filter(ImageFilter.SMOOTH)


def main() -> None:
    for name in [f"grass_{i}" for i in range(8)] + [f"path_{i}" for i in range(4)] + ["forest_0", "forest_1", "forest_2", "forest_3"]:
        path = OUT / f"{name}.png"
        if path.exists():
            save(feather_diamond(Image.open(path)), name)
    for i in range(3):
        path = OUT / f"trail_{i}.png"
        if path.exists():
            save(feather_diamond(Image.open(path), feather=6.5), f"trail_{i}")
        for ore in ("stone", "coal", "iron", "gold"):
            ore_path = OUT / f"{ore}_{i}.png"
            if ore_path.exists():
                save(feather_diamond(Image.open(ore_path), feather=6.0), f"{ore}_{i}")

    for i in range(6):
        save(tuft(100 + i, flower=False), f"tuft_{i}")
        save(tuft(200 + i, flower=True), f"flower_{i}")
    save(shadow(), "drop_shadow")
    for frame in range(4):
        save(wildlife("deer", frame), f"wildlife_deer_{frame}")
        save(wildlife("rabbit", frame), f"wildlife_rabbit_{frame}")
    print("visual polish assets ready")


if __name__ == "__main__":
    main()
