#!/usr/bin/env python3
"""Deterministic dark-medieval sprite atlas for SiegeWars Online.

Generates Retina 3x PNG assets used by the iOS SpriteKit renderer.
Run from the repository root:

    python3 tools/generate_medieval_art.py
"""

from __future__ import annotations

import math
import os
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "SiegeWarsOnline" / "Resources" / "MedievalArt"
PREVIEW = Path("/opt/cursor/artifacts")
TILE = 72  # 24 pt @3x
SCALE = 3

# --- palette -----------------------------------------------------------------
P = {
    "void": (10, 9, 8),
    "grass0": (28, 34, 22),
    "grass1": (36, 42, 26),
    "grass2": (22, 28, 18),
    "moss": (32, 42, 26),
    "olive": (42, 46, 28),
    "mud": (48, 38, 26),
    "mud2": (36, 28, 20),
    "dirt": (58, 44, 30),
    "pebble": (68, 64, 58),
    "forest": (18, 24, 16),
    "water0": (12, 24, 34),
    "water1": (16, 32, 44),
    "water2": (8, 18, 28),
    "foam": (72, 90, 98),
    "shore": (58, 46, 32),
    "rock": (62, 60, 58),
    "rock_hi": (98, 96, 92),
    "rock_lo": (32, 30, 30),
    "granite": (54, 54, 56),
    "coal": (18, 18, 20),
    "coal_hi": (70, 72, 78),
    "iron": (92, 52, 40),
    "iron_hi": (140, 92, 70),
    "gold": (122, 98, 48),
    "gold_hi": (168, 138, 72),
    "stone": (86, 82, 76),
    "stone_hi": (118, 112, 104),
    "stone_lo": (48, 46, 44),
    "mortar": (42, 40, 38),
    "timber": (78, 54, 34),
    "timber_hi": (108, 78, 48),
    "timber_lo": (42, 30, 20),
    "thatch": (92, 74, 42),
    "thatch_lo": (62, 48, 28),
    "slate": (42, 50, 60),
    "slate_hi": (68, 78, 90),
    "slate_lo": (24, 28, 34),
    "crimson": (110, 28, 32),
    "crimson_hi": (148, 42, 44),
    "iron_metal": (92, 96, 102),
    "fire": (214, 122, 42),
    "fire_hi": (242, 186, 78),
    "ember": (168, 62, 28),
    "wheat": (132, 112, 52),
    "wheat_hi": (168, 146, 70),
    "plow": (54, 40, 28),
    "parchment": (176, 156, 112),
    "gold_ui": (176, 142, 72),
    "shadow": (8, 7, 6, 110),
}


def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def clamp_rgb(arr: np.ndarray) -> np.ndarray:
    return np.clip(arr, 0, 255).astype(np.uint8)


def value_noise(h: int, w: int, seed: int, scale: float = 8.0, octaves: int = 4) -> np.ndarray:
    g = rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 1.0
    total = 0.0
    for o in range(octaves):
        gh = max(2, int(h / scale) + 2)
        gw = max(2, int(w / scale) + 2)
        grid = g.random((gh, gw), dtype=np.float32)
        ys = np.linspace(0, gh - 1.001, h)
        xs = np.linspace(0, gw - 1.001, w)
        y0 = np.floor(ys).astype(int)
        x0 = np.floor(xs).astype(int)
        fy = (ys - y0)[:, None]
        fx = (xs - x0)[None, :]
        fy = fy * fy * (3 - 2 * fy)
        fx = fx * fx * (3 - 2 * fx)
        n00 = grid[y0[:, None], x0[None, :]]
        n10 = grid[y0[:, None] + 1, x0[None, :]]
        n01 = grid[y0[:, None], x0[None, :] + 1]
        n11 = grid[y0[:, None] + 1, x0[None, :] + 1]
        n0 = n00 * (1 - fx) + n01 * fx
        n1 = n10 * (1 - fx) + n11 * fx
        acc += (n0 * (1 - fy) + n1 * fy) * amp
        total += amp
        amp *= 0.5
        scale *= 0.5
    return acc / total


def mix(a, b, t):
    t = np.clip(t, 0, 1)
    if np.isscalar(t):
        return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))
    t = t[..., None]
    aa = np.array(a, dtype=np.float32)
    bb = np.array(b, dtype=np.float32)
    return aa * (1 - t) + bb * t


def save(img: Image.Image, name: str) -> None:
    path = OUT / f"{name}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "PNG", optimize=True)


def new_rgba(w: int, h: int, color=(0, 0, 0, 0)) -> Image.Image:
    return Image.new("RGBA", (w, h), color)


def paint_noise_tile(base, accent, seed: int, blades=True, pebbles=True, mud_patches=False) -> Image.Image:
    n = value_noise(TILE, TILE, seed, scale=10, octaves=5)
    n2 = value_noise(TILE, TILE, seed + 17, scale=4.5, octaves=3)
    rgb = mix(base, accent, n * 0.75 + n2 * 0.25)
    # keep a shared base so neighboring variants meet without a visible grid
    mean = np.array(P["grass0"], dtype=np.float32)
    rgb = rgb * 0.82 + mean * 0.18
    img = Image.fromarray(clamp_rgb(rgb), "RGB").convert("RGBA")
    draw = ImageDraw.Draw(img, "RGBA")
    g = rng(seed + 99)
    if mud_patches:
        for _ in range(5):
            x, y = int(g.integers(6, TILE - 10)), int(g.integers(6, TILE - 10))
            r = int(g.integers(4, 11))
            draw.ellipse((x, y, x + r, y + r // 2 + 2), fill=(*P["mud"], 70))
    if pebbles:
        for _ in range(10):
            x, y = int(g.integers(3, TILE - 4)), int(g.integers(3, TILE - 4))
            c = P["pebble"] if g.random() > 0.4 else P["rock_lo"]
            draw.ellipse((x, y, x + 2, y + 1), fill=(*c, 160))
    if blades:
        for _ in range(28):
            x, y = int(g.integers(2, TILE - 3)), int(g.integers(4, TILE - 2))
            h = int(g.integers(3, 7))
            col = P["moss"] if g.random() > 0.5 else P["olive"]
            draw.line((x, y, x + int(g.integers(-1, 2)), y - h), fill=(*col, 150), width=1)
    return img


def grass_variants() -> None:
    bases = [
        (P["grass0"], P["grass1"]),
        (P["grass2"], P["moss"]),
        (P["grass0"], P["olive"]),
        (P["grass1"], P["mud2"]),
        ((26, 32, 20), (34, 40, 24)),
        ((30, 34, 22), (24, 30, 18)),
        ((28, 36, 22), (38, 42, 26)),
        ((32, 36, 24), (44, 40, 26)),
    ]
    for i, (a, b) in enumerate(bases):
        save(paint_noise_tile(a, b, 1000 + i * 13, mud_patches=(i % 3 == 0)), f"grass_{i}")
    for i in range(4):
        save(paint_noise_tile(P["mud2"], P["dirt"], 1400 + i * 9, blades=False, mud_patches=True), f"mud_{i}")
    for i in range(4):
        save(paint_noise_tile(P["forest"], P["grass2"], 1600 + i * 11, blades=True, pebbles=True), f"forest_{i}")
    for i in range(4):
        img = paint_noise_tile(P["dirt"], P["mud"], 1800 + i * 7, blades=False, pebbles=True)
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(1900 + i)
        # worn cobbles
        for _ in range(14):
            x, y = int(g.integers(4, TILE - 10)), int(g.integers(4, TILE - 10))
            w, h = int(g.integers(6, 12)), int(g.integers(5, 9))
            col = P["stone"] if g.random() > 0.5 else P["stone_lo"]
            d.rounded_rectangle((x, y, x + w, y + h), radius=2, fill=(*col, 200), outline=(*P["mortar"], 180))
        save(img, f"path_{i}")


def water_and_shores() -> None:
    for frame in range(4):
        n = value_noise(TILE, TILE, 2000 + frame * 3, scale=9, octaves=4)
        n2 = value_noise(TILE, TILE, 2100 + frame * 5, scale=3.5, octaves=3)
        rgb = mix(P["water2"], P["water1"], n)
        rgb = mix(rgb, P["water0"], n2 * 0.45)
        # shimmer bands
        yy, xx = np.mgrid[0:TILE, 0:TILE]
        shimmer = 0.5 + 0.5 * np.sin((xx * 0.35 + yy * 0.18 + frame * 1.3))
        rgb = rgb + shimmer[..., None] * 10
        img = Image.fromarray(clamp_rgb(rgb), "RGB").convert("RGBA")
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(2200 + frame)
        for _ in range(6):
            x, y = int(g.integers(4, TILE - 8)), int(g.integers(4, TILE - 6))
            d.arc((x, y, x + 10, y + 4), 200, 340, fill=(*P["foam"], 70), width=1)
        save(img, f"water_{frame}")

    # fish ripple overlay
    fish = new_rgba(TILE, TILE)
    d = ImageDraw.Draw(fish, "RGBA")
    d.ellipse((22, 30, 50, 42), outline=(*P["foam"], 90), width=1)
    d.ellipse((28, 33, 44, 39), outline=(160, 180, 170, 70), width=1)
    d.polygon([(48, 36), (56, 32), (56, 40)], fill=(70, 90, 86, 140))
    d.ellipse((30, 35, 33, 38), fill=(20, 28, 30, 180))
    save(fish, "fish_ripple")

    # 16 shoreline masks: bit 0=N, 1=E, 2=S, 3=W land neighbors
    for mask in range(16):
        img = new_rgba(TILE, TILE)
        d = ImageDraw.Draw(img, "RGBA")
        n = value_noise(TILE, TILE, 2400 + mask, scale=6, octaves=3)
        shore = mix((92, 74, 48), (70, 58, 40), n)
        overlay = Image.fromarray(clamp_rgb(shore), "RGB").convert("RGBA")
        alpha = np.zeros((TILE, TILE), dtype=np.uint8)
        band = 22
        if mask & 1:
            for y in range(band):
                alpha[y, :] = np.maximum(alpha[y, :], int(235 * (1 - y / band)))
        if mask & 4:
            for y in range(band):
                alpha[TILE - 1 - y, :] = np.maximum(alpha[TILE - 1 - y, :], int(235 * (1 - y / band)))
        if mask & 8:
            for x in range(band):
                alpha[:, x] = np.maximum(alpha[:, x], int(235 * (1 - x / band)))
        if mask & 2:
            for x in range(band):
                alpha[:, TILE - 1 - x] = np.maximum(alpha[:, TILE - 1 - x], int(235 * (1 - x / band)))
        overlay.putalpha(Image.fromarray(alpha, "L"))
        img.alpha_composite(overlay)
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(2500 + mask)
        if mask:
            for _ in range(8):
                x, y = int(g.integers(2, TILE - 6)), int(g.integers(2, TILE - 6))
                if alpha[y, x] > 40:
                    d.ellipse((x, y, x + 4, y + 3), fill=(*P["rock"], 180))
        save(img, f"shore_{mask}")


def mountain_and_ore() -> None:
    for mask in range(16):
        n = value_noise(TILE, TILE, 3000 + mask, scale=7, octaves=4)
        rgb = mix(P["rock_lo"], P["granite"], n)
        # directional lighting NW
        yy, xx = np.mgrid[0:TILE, 0:TILE]
        light = 0.78 + 0.28 * (1 - xx / TILE) + 0.18 * (1 - yy / TILE)
        rgb = rgb * light[..., None]
        img = Image.fromarray(clamp_rgb(rgb), "RGB").convert("RGBA")
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(3100 + mask)
        # jagged rocky masses with NW lighting
        peaks = 3 + (mask % 3)
        for i in range(peaks):
            cx = int(g.integers(12, TILE - 12))
            cy = int(g.integers(18, TILE - 8))
            h = int(g.integers(14, 26))
            w = int(g.integers(10, 20))
            left = [
                (cx, cy - h),
                (cx - w + int(g.integers(-2, 3)), cy - h // 3),
                (cx - w, cy + 6),
                (cx - 2, cy + 4),
            ]
            right = [
                (cx, cy - h),
                (cx + 2, cy + 4),
                (cx + w, cy + 8),
                (cx + w - 2, cy - h // 4),
            ]
            d.polygon(left, fill=(*P["rock_hi"], 235))
            d.polygon(right, fill=(*P["rock_lo"], 235))
            d.line([(cx, cy - h), (cx - w, cy + 6)], fill=(*P["stone_hi"], 190), width=1)
            # cracks
            d.line([(cx - 2, cy - h // 2), (cx + 4, cy)], fill=(20, 18, 18, 120), width=1)
        # connect toward neighbors so ranges read as ridges
        if mask & 1:
            d.polygon([(TILE // 2, 0), (TILE // 2 - 10, 18), (TILE // 2 + 12, 16)], fill=(*P["rock"], 200))
        if mask & 4:
            d.polygon([(TILE // 2, TILE), (TILE // 2 - 12, TILE - 16), (TILE // 2 + 10, TILE - 18)], fill=(*P["rock_lo"], 210))
        if mask & 8:
            d.polygon([(0, TILE // 2), (16, TILE // 2 - 10), (18, TILE // 2 + 12)], fill=(*P["rock_hi"], 180))
        if mask & 2:
            d.polygon([(TILE, TILE // 2), (TILE - 16, TILE // 2 - 12), (TILE - 18, TILE // 2 + 10)], fill=(*P["rock_lo"], 200))
        # ambient occlusion at south/east
        ao = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
        ad = ImageDraw.Draw(ao, "RGBA")
        ad.rectangle((0, TILE - 10, TILE, TILE), fill=(0, 0, 0, 50))
        ad.rectangle((TILE - 8, 0, TILE, TILE), fill=(0, 0, 0, 40))
        img.alpha_composite(ao)
        save(img, f"mountain_{mask}")

    def ore_tile(kind: str, vein, vein_hi, seed: int) -> Image.Image:
        base = Image.open(OUT / "mountain_15.png").convert("RGBA")
        d = ImageDraw.Draw(base, "RGBA")
        g = rng(seed)
        for _ in range(7):
            x = int(g.integers(8, TILE - 16))
            y = int(g.integers(10, TILE - 14))
            pts = [(x, y)]
            for _k in range(5):
                x += int(g.integers(-4, 7))
                y += int(g.integers(-3, 6))
                pts.append((x, y))
            d.line(pts, fill=(*vein, 230), width=3)
            d.line(pts, fill=(*vein_hi, 160), width=1)
        # outcrop chunks
        for _ in range(4):
            x, y = int(g.integers(10, TILE - 14)), int(g.integers(12, TILE - 12))
            d.polygon([(x, y), (x + 8, y + 2), (x + 6, y + 8), (x - 1, y + 6)], fill=(*vein, 220))
            d.line([(x + 1, y + 1), (x + 6, y + 3)], fill=(*vein_hi, 200), width=1)
        return base

    for i in range(3):
        save(ore_tile("coal", P["coal"], P["coal_hi"], 3300 + i), f"coal_{i}")
        save(ore_tile("iron", P["iron"], P["iron_hi"], 3400 + i), f"iron_{i}")
        save(ore_tile("gold", P["gold"], P["gold_hi"], 3500 + i), f"gold_{i}")


def trees_and_rocks() -> None:
    def pine(seed: int, dark=True) -> Image.Image:
        img = new_rgba(56, 72)
        d = ImageDraw.Draw(img, "RGBA")
        # shadow
        d.ellipse((10, 58, 50, 70), fill=(0, 0, 0, 90))
        d.rectangle((25, 48, 31, 64), fill=(*P["timber_lo"], 255))
        greens = [(16, 28, 18), (22, 36, 22), (12, 22, 14)] if dark else [(22, 36, 20), (28, 42, 24), (16, 28, 16)]
        layers = [(6, 30, 50, 54), (10, 20, 46, 44), (14, 10, 42, 34), (18, 2, 38, 22)]
        g = rng(seed)
        for i, box in enumerate(layers):
            jitter = int(g.integers(-2, 3))
            d.polygon(
                [(28 + jitter, box[1]), (box[0], box[3]), (box[2], box[3] + 1)],
                fill=(*greens[i % 3], 255),
            )
            d.line([(28, box[1] + 2), (box[0] + 4, box[3] - 2)], fill=(48, 62, 40, 110), width=1)
            # needle clusters
            for _ in range(4):
                nx = int(g.integers(box[0] + 2, box[2] - 2))
                ny = int(g.integers(box[1] + 2, box[3]))
                d.line((nx, ny, nx + 2, ny + 4), fill=(30, 44, 28, 140), width=1)
        return img

    def oak(seed: int) -> Image.Image:
        img = new_rgba(64, 68)
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(seed)
        d.ellipse((8, 54, 58, 66), fill=(0, 0, 0, 90))
        d.polygon([(30, 36), (26, 62), (36, 62), (34, 36)], fill=(*P["timber"], 255))
        d.line((32, 40, 18, 50), fill=(*P["timber_lo"], 255), width=2)
        d.line((32, 38, 48, 46), fill=(*P["timber_lo"], 255), width=2)
        blobs = [(8, 16, 42, 48), (22, 8, 58, 44), (14, 6, 50, 36), (18, 20, 54, 52), (12, 24, 36, 50)]
        cols = [(20, 32, 18), (26, 40, 22), (16, 28, 16), (30, 42, 24), (22, 34, 20)]
        for box, col in zip(blobs, cols):
            jitter = int(g.integers(-2, 3))
            d.ellipse((box[0] + jitter, box[1], box[2] + jitter, box[3]), fill=(*col, 245))
        # canopy highlight NW
        d.ellipse((18, 12, 34, 26), fill=(70, 86, 52, 70))
        return img

    def spruce(seed: int) -> Image.Image:
        img = new_rgba(48, 76)
        d = ImageDraw.Draw(img, "RGBA")
        d.ellipse((8, 64, 42, 74), fill=(0, 0, 0, 90))
        d.rectangle((21, 54, 27, 70), fill=(*P["timber_lo"], 255))
        y = 6
        width = 8
        while y < 58:
            d.polygon([(24, y), (24 - width, y + 14), (24 + width, y + 14)], fill=(14, 26, 16, 255))
            d.line((24, y + 2, 24 - width + 3, y + 12), fill=(36, 50, 32, 100), width=1)
            y += 9
            width += 3
        return img

    for i in range(4):
        save(pine(4000 + i), f"tree_pine_{i}")
        save(oak(4100 + i), f"tree_oak_{i}")
        save(spruce(4200 + i), f"tree_spruce_{i}")

    for i in range(4):
        img = new_rgba(28, 22)
        d = ImageDraw.Draw(img, "RGBA")
        d.ellipse((2, 14, 26, 21), fill=(0, 0, 0, 80))
        g = rng(4300 + i)
        d.polygon([(4, 14), (8, 4), (18, 3), (25, 10), (22, 16), (8, 17)], fill=(*P["rock"], 255))
        d.polygon([(8, 5), (16, 4), (14, 10), (7, 11)], fill=(*P["rock_hi"], 220))
        save(img, f"rock_{i}")


# --- building drawing helpers ------------------------------------------------

def drop_shadow(img: Image.Image, offset=(5, 7), blur=4, opacity=120) -> Image.Image:
    alpha = img.split()[-1]
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sh = Image.new("L", img.size, 0)
    sh.paste(alpha, offset)
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    shadow.putalpha(sh.point(lambda p: int(p * opacity / 255)))
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.alpha_composite(shadow)
    out.alpha_composite(img)
    return out


def masonry(draw: ImageDraw.ImageDraw, box, seed: int, base=None, hi=None, lo=None) -> None:
    base = base or P["stone"]
    hi = hi or P["stone_hi"]
    lo = lo or P["stone_lo"]
    x0, y0, x1, y1 = box
    draw.rectangle(box, fill=(*base, 255))
    g = rng(seed)
    row_h = 7
    y = y0
    row = 0
    while y < y1:
        x = x0 - (4 if row % 2 else 0)
        while x < x1:
            w = int(g.integers(8, 14))
            shade = int(g.integers(-12, 13))
            col = tuple(max(0, min(255, base[i] + shade)) for i in range(3))
            draw.rectangle((max(x0, x), y, min(x1, x + w - 1), min(y1, y + row_h - 1)), fill=(*col, 255), outline=(*P["mortar"], 255))
            if g.random() > 0.7:
                draw.line((max(x0, x) + 1, y + 1, min(x1, x + w - 2), y + 1), fill=(*hi, 90), width=1)
            x += w
        y += row_h
        row += 1
    # NW light / SE shade
    draw.line((x0, y0, x1, y0), fill=(*hi, 80), width=1)
    draw.line((x0, y0, x0, y1), fill=(*hi, 60), width=1)
    draw.line((x0, y1 - 1, x1, y1 - 1), fill=(*lo, 120), width=1)
    draw.line((x1 - 1, y0, x1 - 1, y1), fill=(*lo, 120), width=1)


def timber_wall(draw, box, seed: int) -> None:
    x0, y0, x1, y1 = box
    draw.rectangle(box, fill=(*P["timber"], 255))
    g = rng(seed)
    x = x0
    while x < x1:
        shade = int(g.integers(-10, 11))
        col = tuple(max(0, min(255, P["timber"][i] + shade)) for i in range(3))
        draw.rectangle((x, y0, min(x1, x + 5), y1), fill=(*col, 255))
        draw.line((x, y0, x, y1), fill=(*P["timber_lo"], 180), width=1)
        x += 6
    # beams
    draw.rectangle((x0, y0, x1, y0 + 3), fill=(*P["timber_lo"], 255))
    draw.rectangle((x0, y1 - 3, x1, y1), fill=(*P["timber_lo"], 255))
    draw.line((x0, y0, x1, y0), fill=(*P["timber_hi"], 90), width=1)


def slate_roof(draw, box, seed: int) -> None:
    x0, y0, x1, y1 = box
    draw.rectangle(box, fill=(*P["slate"], 255))
    g = rng(seed)
    y = y0
    row = 0
    while y < y1:
        x = x0 - (3 if row % 2 else 0)
        while x < x1:
            w = 8
            shade = int(g.integers(-8, 10))
            col = tuple(max(0, min(255, P["slate"][i] + shade)) for i in range(3))
            draw.rectangle((max(x0, x), y, min(x1 - 1, x + w - 1), min(y1 - 1, y + 5)), fill=(*col, 255), outline=(*P["slate_lo"], 255))
            x += w
        y += 5
        row += 1
    draw.line((x0, y0, x1, y0), fill=(*P["slate_hi"], 110), width=1)


def thatch_roof(draw, box, seed: int) -> None:
    x0, y0, x1, y1 = box
    draw.rectangle(box, fill=(*P["thatch"], 255))
    g = rng(seed)
    for _ in range((x1 - x0) * (y1 - y0) // 10):
        x = int(g.integers(x0, x1))
        y = int(g.integers(y0, y1))
        draw.line((x, y, x + int(g.integers(-1, 2)), min(y1 - 1, y + 5)), fill=(*P["thatch_lo"], 140), width=1)
    draw.line((x0, y0, x1, y0), fill=(140, 118, 70, 90), width=1)


def crenels(draw, box, merlon=6, gap=4) -> None:
    x0, y0, x1, y1 = box
    x = x0
    while x < x1:
        draw.rectangle((x, y0, min(x1, x + merlon), y0 + 5), fill=(*P["stone_hi"], 255), outline=(*P["mortar"], 255))
        x += merlon + gap


def window(draw, x, y, w=6, h=8) -> None:
    draw.rectangle((x, y, x + w, y + h), fill=(18, 16, 14, 255), outline=(*P["stone_lo"], 255))
    draw.line((x + w // 2, y, x + w // 2, y + h), fill=(*P["timber_lo"], 255), width=1)
    draw.rectangle((x + 1, y + 1, x + w - 1, y + 3), fill=(40, 36, 28, 180))


def chimney(draw, x, y) -> None:
    masonry(draw, (x, y, x + 8, y + 12), seed=x * 13 + y, base=P["stone_lo"])
    draw.rectangle((x + 1, y, x + 7, y + 2), fill=(20, 18, 16, 255))


def barrel(draw, x, y) -> None:
    draw.ellipse((x, y, x + 10, y + 6), fill=(*P["timber_hi"], 255), outline=(*P["timber_lo"], 255))
    draw.rectangle((x, y + 3, x + 10, y + 12), fill=(*P["timber"], 255), outline=(*P["timber_lo"], 255))
    draw.ellipse((x, y + 9, x + 10, y + 15), fill=(*P["timber_lo"], 255))
    draw.line((x, y + 6, x + 10, y + 6), fill=(*P["iron_metal"], 200), width=1)


def crate(draw, x, y, s=10) -> None:
    draw.rectangle((x, y, x + s, y + s), fill=(*P["timber"], 255), outline=(*P["timber_lo"], 255))
    draw.line((x, y, x + s, y + s), fill=(*P["timber_hi"], 120), width=1)


def logs(draw, x, y, n=3) -> None:
    for i in range(n):
        draw.ellipse((x, y + i * 5, x + 16, y + 5 + i * 5), fill=(*P["timber_hi"], 255), outline=(*P["timber_lo"], 255))
        draw.ellipse((x + 12, y + i * 5, x + 18, y + 5 + i * 5), fill=(*P["timber"], 255))


def sack(draw, x, y) -> None:
    draw.ellipse((x, y + 4, x + 10, y + 14), fill=(120, 104, 70, 255), outline=(70, 58, 38, 255))
    draw.polygon([(x + 2, y + 6), (x + 5, y), (x + 8, y + 6)], fill=(120, 104, 70, 255))


def brazier(draw, x, y) -> None:
    draw.rectangle((x + 2, y + 6, x + 8, y + 10), fill=(*P["iron_metal"], 255))
    draw.ellipse((x, y + 2, x + 10, y + 8), fill=(*P["ember"], 255))
    draw.ellipse((x + 2, y, x + 8, y + 6), fill=(*P["fire"], 255))
    draw.ellipse((x + 3, y + 1, x + 7, y + 4), fill=(*P["fire_hi"], 230))


def glow(img: Image.Image, xy, radius=16, color=(214, 122, 42, 70)) -> None:
    overlay = new_rgba(*img.size)
    d = ImageDraw.Draw(overlay, "RGBA")
    x, y = xy
    d.ellipse((x - radius, y - radius, x + radius, y + radius), fill=color)
    overlay = overlay.filter(ImageFilter.GaussianBlur(6))
    img.alpha_composite(overlay)


def canvas_for(fw: int, fh: int, pad: int = 10) -> tuple[Image.Image, int, int]:
    w, h = fw * TILE + pad * 2, fh * TILE + pad * 2
    return new_rgba(w, h), pad, pad


def finish_building(img: Image.Image, name: str) -> None:
    save(drop_shadow(img), name)


def rotate_keep_light(img: Image.Image, turns: int) -> Image.Image:
    if turns % 4 == 0:
        return img
    return img.rotate(-90 * (turns % 4), expand=True, resample=Image.Resampling.BICUBIC)


# --- individual buildings ----------------------------------------------------

def draw_castle() -> Image.Image:
    img, ox, oy = canvas_for(6, 6, pad=12)
    d = ImageDraw.Draw(img, "RGBA")
    x0, y0 = ox, oy
    x1, y1 = ox + 6 * TILE, oy + 6 * TILE
    # courtyard cobble
    cobble = Image.open(OUT / "path_1.png").convert("RGBA").resize((6 * TILE, 6 * TILE))
    img.paste(cobble, (x0, y0))
    # curtain wall with south extrusion
    masonry(d, (x0 + 8, y0 + 8, x1 - 8, y1 - 18), 11, base=(72, 68, 64))
    masonry(d, (x0 + 8, y1 - 28, x1 - 8, y1 - 6), 13, base=P["stone_lo"])
    masonry(d, (x0 + 32, y0 + 32, x1 - 32, y1 - 40), 12, base=(64, 60, 56))
    cobble2 = Image.open(OUT / "path_2.png").convert("RGBA").resize((6 * TILE - 80, 6 * TILE - 88))
    img.paste(cobble2, (x0 + 40, y0 + 40))
    crenels(d, (x0 + 10, y0 + 6, x1 - 10, y0 + 14), merlon=8, gap=5)
    # corner towers with 2.5D south faces
    towers = [(x0 + 2, y0 + 2), (x1 - 58, y0 + 2), (x0 + 2, y1 - 62), (x1 - 58, y1 - 62)]
    for i, (tx, ty) in enumerate(towers):
        masonry(d, (tx, ty, tx + 56, ty + 44), 20 + i)
        masonry(d, (tx, ty + 40, tx + 56, ty + 58), 30 + i, base=P["stone_lo"])
        crenels(d, (tx, ty - 2, tx + 56, ty + 8), merlon=8, gap=4)
        window(d, tx + 22, ty + 44, 10, 12)
        brazier(d, tx + 22, ty + 10)
        glow(img, (tx + 27, ty + 14), 20)
    # keep
    kx, ky = x0 + 2 * TILE + 4, y0 + 2 * TILE - 4
    masonry(d, (kx, ky, kx + 2 * TILE - 8, ky + 2 * TILE - 28), 40, base=(88, 84, 78))
    masonry(d, (kx, ky + 2 * TILE - 36, kx + 2 * TILE - 8, ky + 2 * TILE - 8), 42, base=P["stone_lo"])
    pitched_roof(d, (kx + 4, ky + 4, kx + 2 * TILE - 12, ky + TILE + 8), 41, "slate")
    crenels(d, (kx, ky - 2, kx + 2 * TILE - 8, ky + 8))
    window(d, kx + 28, ky + 2 * TILE - 32, 10, 14)
    window(d, kx + 78, ky + 2 * TILE - 32, 10, 14)
    # south gate + portcullis
    gx = x0 + 3 * TILE - 22
    gy = y1 - 36
    masonry(d, (gx, gy, gx + 44, y1 - 6), 50, base=(64, 60, 58))
    d.rectangle((gx + 10, gy + 8, gx + 34, y1 - 6), fill=(16, 14, 12, 255))
    for i in range(5):
        d.line((gx + 12 + i * 5, gy + 8, gx + 12 + i * 5, y1 - 8), fill=(*P["iron_metal"], 255), width=2)
    for j in range(4):
        d.line((gx + 10, gy + 12 + j * 6, gx + 34, gy + 12 + j * 6), fill=(*P["iron_metal"], 220), width=1)
    # crimson banners
    for bx in (x0 + 70, x1 - 86):
        d.rectangle((bx, y0 + 56, bx + 3, y0 + 92), fill=(*P["timber_lo"], 255))
        d.polygon([(bx + 3, y0 + 58), (bx + 22, y0 + 64), (bx + 3, y0 + 78)], fill=(*P["crimson"], 255))
        d.polygon([(bx + 3, y0 + 58), (bx + 16, y0 + 62), (bx + 3, y0 + 68)], fill=(*P["crimson_hi"], 180))
    brazier(d, gx - 10, gy + 10)
    brazier(d, gx + 44, gy + 10)
    glow(img, (gx - 5, gy + 14), 20)
    glow(img, (gx + 49, gy + 14), 20)
    return img


def pitched_roof(draw, box, seed: int, style="slate") -> None:
    x0, y0, x1, y1 = box
    mid = (y0 + y1) // 2
    if style == "thatch":
        north, south, ridge = (108, 88, 50), (72, 56, 32), (132, 110, 64)
    else:
        north, south, ridge = P["slate_hi"], P["slate_lo"], P["slate"]
    draw.polygon([(x0, y0), (x1, y0), (x1 - 4, mid), (x0 + 4, mid)], fill=(*north, 255))
    draw.polygon([(x0 + 4, mid), (x1 - 4, mid), (x1, y1), (x0, y1)], fill=(*south, 255))
    g = rng(seed)
    if style == "slate":
        y = y0 + 2
        row = 0
        while y < y1 - 2:
            x = x0 + 2 - (3 if row % 2 else 0)
            col = north if y < mid else south
            while x < x1 - 2:
                shade = int(g.integers(-8, 9))
                c = tuple(max(0, min(255, col[i] + shade)) for i in range(3))
                draw.rectangle((max(x0 + 1, x), y, min(x1 - 2, x + 7), min(y1 - 2, y + 4)), fill=(*c, 255), outline=(18, 20, 24, 180))
                x += 8
            y += 5
            row += 1
    else:
        for _ in range((x1 - x0) * (y1 - y0) // 8):
            x = int(g.integers(x0 + 2, x1 - 2))
            y = int(g.integers(y0 + 2, y1 - 2))
            draw.line((x, y, x + int(g.integers(-1, 2)), min(y1 - 2, y + 5)), fill=(*P["thatch_lo"], 150), width=1)
    draw.line((x0 + 3, mid, x1 - 3, mid), fill=(*ridge, 230), width=2)
    draw.line((x0, y0, x1, y0), fill=(255, 255, 255, 30), width=1)


def south_wall(draw, box, seed: int, wall="stone") -> None:
    if wall == "timber":
        timber_wall(draw, box, seed)
    else:
        masonry(draw, box, seed, base=P["stone_lo"])


def hut(kind: str, roof="thatch", wall="timber", props=None, seed=1) -> Image.Image:
    img, ox, oy = canvas_for(2, 2, 8)
    d = ImageDraw.Draw(img, "RGBA")
    x0, y0, x1, y1 = ox + 8, oy + 8, ox + 2 * TILE - 8, oy + 2 * TILE - 6
    # south facade
    south_wall(d, (x0, y1 - 28, x1, y1), seed, wall)
    pitched_roof(d, (x0 - 4, y0, x1 + 4, y1 - 22), seed + 1, roof)
    d.rectangle((x0 + 28, y1 - 24, x0 + 46, y1), fill=(22, 16, 12, 255), outline=(*P["timber_lo"], 255))
    window(d, x0 + 10, y1 - 22, 8, 10)
    chimney(d, x1 - 20, y0 + 4)
    if props:
        props(d, x0, y0, x1, y1)
    return img


def hall(fw, fh, roof="slate", wall="stone", props=None, seed=1) -> Image.Image:
    img, ox, oy = canvas_for(fw, fh, 10)
    d = ImageDraw.Draw(img, "RGBA")
    x0, y0 = ox + 8, oy + 10
    x1, y1 = ox + fw * TILE - 8, oy + fh * TILE - 6
    south_wall(d, (x0, y1 - 34, x1, y1), seed, wall)
    pitched_roof(d, (x0 - 5, y0, x1 + 5, y1 - 26), seed + 2, roof)
    d.rectangle(((x0 + x1) // 2 - 10, y1 - 30, (x0 + x1) // 2 + 10, y1), fill=(22, 16, 12, 255))
    window(d, x0 + 14, y1 - 28)
    window(d, x1 - 24, y1 - 28)
    chimney(d, x1 - 24, y0 + 2)
    if props:
        props(d, x0, y0, x1, y1)
    return img


def draw_all_buildings() -> None:
    finish_building(draw_castle(), "bld_castle")

    def woodcutter_props(d, x0, y0, x1, y1):
        logs(d, x0 - 2, y1 - 18, 3)
        d.rectangle((x1 - 22, y1 - 16, x1 - 8, y1 - 6), fill=(*P["timber_lo"], 255))  # axe block
        d.line((x1 - 20, y1 - 22, x1 - 10, y1 - 8), fill=(*P["iron_metal"], 255), width=2)

    finish_building(hut("woodcutter", props=woodcutter_props, seed=101), "bld_woodcutter")
    finish_building(hut("forester", roof="thatch", props=lambda d, x0, y0, x1, y1: (logs(d, x1 - 20, y1 - 16, 2), d.ellipse((x0 + 4, y1 - 18, x0 + 16, y1 - 6), fill=(28, 46, 26, 255))), seed=111), "bld_forester")
    finish_building(hut("hunter", props=lambda d, x0, y0, x1, y1: (d.polygon([(x1 - 20, y1 - 8), (x1 - 8, y1 - 22), (x1 - 4, y1 - 8)], fill=(70, 62, 50, 255)), crate(d, x0 + 4, y1 - 16)), seed=121), "bld_hunter")
    finish_building(hut("fisher", roof="thatch", props=lambda d, x0, y0, x1, y1: (d.arc((x1 - 28, y1 - 20, x1 - 4, y1 - 4), 200, 20, fill=(*P["timber_hi"], 255), width=2), barrel(d, x0 + 2, y1 - 18)), seed=131), "bld_fisher")
    finish_building(hut("smallHouse", roof="thatch", props=lambda d, x0, y0, x1, y1: sack(d, x1 - 16, y1 - 18), seed=141), "bld_smallHouse")

    finish_building(hall(3, 3, roof="slate", wall="timber", seed=201, props=lambda d, x0, y0, x1, y1: (logs(d, x0 + 4, y1 - 20, 3), d.rectangle((x1 - 40, y0 + 40, x1 - 8, y0 + 48), fill=(*P["iron_metal"], 255)), crate(d, x1 - 22, y1 - 18))), "bld_sawmill")
    finish_building(hall(3, 3, roof="slate", wall="stone", seed=211, props=lambda d, x0, y0, x1, y1: (d.rectangle((x0 + 8, y1 - 36, x0 + 14, y1 - 8), fill=(*P["timber"], 255)), d.line((x0 + 11, y1 - 36, x0 + 40, y1 - 28), fill=(*P["timber_hi"], 255), width=3), d.polygon([(x0 + 36, y1 - 30), (x0 + 48, y1 - 22), (x0 + 34, y1 - 18)], fill=(*P["stone"], 255)), d.rectangle((x1 - 28, y1 - 18, x1 - 10, y1 - 6), fill=(*P["stone_hi"], 255)))), "bld_quarry")

    def mine(kind, vein, seed):
        img, ox, oy = canvas_for(3, 3, 10)
        d = ImageDraw.Draw(img, "RGBA")
        # rocky pad
        rock = Image.open(OUT / f"{kind}_0.png").convert("RGBA").resize((3 * TILE - 16, 3 * TILE - 16))
        img.paste(rock, (ox + 8, oy + 8), rock)
        # timber shaft
        x0, y0 = ox + 28, oy + 36
        timber_wall(d, (x0, y0, x0 + 70, y0 + 70), seed)
        d.polygon([(x0 - 6, y0 + 8), (x0 + 35, y0 - 16), (x0 + 76, y0 + 8)], fill=(*P["timber_lo"], 255))
        d.rectangle((x0 + 22, y0 + 28, x0 + 50, y0 + 70), fill=(10, 10, 10, 255))
        # rails and cart
        d.line((x0 + 10, y0 + 78, x0 + 90, y0 + 96), fill=(*P["iron_metal"], 255), width=2)
        d.line((x0 + 10, y0 + 84, x0 + 90, y0 + 102), fill=(*P["iron_metal"], 255), width=2)
        d.rectangle((x0 + 54, y0 + 74, x0 + 78, y0 + 92), fill=(*P["timber"], 255), outline=(*P["timber_lo"], 255))
        d.rectangle((x0 + 58, y0 + 76, x0 + 74, y0 + 84), fill=(*vein, 255))
        return img

    finish_building(mine("coal", P["coal_hi"], 301), "bld_coalMine")
    finish_building(mine("iron", P["iron"], 311), "bld_ironMine")
    finish_building(mine("gold", P["gold_hi"], 321), "bld_goldMine")

    def farm_props(d, x0, y0, x1, y1):
        for i, yy in enumerate(range(y0 + 8, y1 - 8, 8)):
            d.line((x0 + 4, yy, x1 - 4, yy), fill=(*P["plow"], 200), width=2)
            if i % 2 == 0:
                d.line((x0 + 8, yy - 3, x1 - 10, yy - 3), fill=(*P["wheat"], 180), width=1)

    # farm is mostly field with a small barn
    img, ox, oy = canvas_for(4, 4, 10)
    d = ImageDraw.Draw(img, "RGBA")
    field = paint_noise_tile(P["plow"], P["mud"], 501, blades=False, pebbles=True).resize((4 * TILE - 12, 4 * TILE - 12))
    img.paste(field, (ox + 6, oy + 6))
    farm_props(d, ox + 8, oy + 8, ox + 4 * TILE - 8, oy + 4 * TILE - 8)
    timber_wall(d, (ox + 18, oy + 18, ox + 78, oy + 70), 502)
    thatch_roof(d, (ox + 12, oy + 8, ox + 84, oy + 32), 503)
    d.rectangle((ox + 40, oy + 46, ox + 56, oy + 70), fill=(28, 20, 14, 255))
    finish_building(img, "bld_wheatFarm")

    # mill with sails overlay separate
    img, ox, oy = canvas_for(3, 3, 10)
    d = ImageDraw.Draw(img, "RGBA")
    masonry(d, (ox + 48, oy + 40, ox + 120, oy + 150), 601, base=(96, 90, 80))
    # taper tower
    d.polygon([(ox + 54, oy + 40), (ox + 114, oy + 40), (ox + 124, oy + 150), (ox + 44, oy + 150)], outline=(*P["mortar"], 80))
    slate_roof(d, (ox + 50, oy + 22, ox + 118, oy + 48), 602)
    window(d, ox + 76, oy + 70, 10, 14)
    d.rectangle((ox + 76, oy + 118, ox + 94, oy + 150), fill=(26, 18, 12, 255))
    sack(d, ox + 28, oy + 140)
    sack(d, ox + 40, oy + 144)
    finish_building(img, "bld_mill")
    for frame in range(4):
        sails = new_rgba(3 * TILE + 20, 3 * TILE + 20)
        sd = ImageDraw.Draw(sails, "RGBA")
        cx, cy = ox + 84, oy + 78
        ang = frame * 22
        for k in range(4):
            a = math.radians(ang + k * 90)
            x2 = cx + math.cos(a) * 52
            y2 = cy + math.sin(a) * 52
            sd.line((cx, cy, x2, y2), fill=(*P["timber_hi"], 255), width=3)
            # cloth
            px = cx + math.cos(a + 0.18) * 40
            py = cy + math.sin(a + 0.18) * 40
            sd.polygon([(cx + math.cos(a) * 12, cy + math.sin(a) * 12), (x2, y2), (px, py)], fill=(150, 138, 108, 210))
        sd.ellipse((cx - 5, cy - 5, cx + 5, cy + 5), fill=(*P["timber_lo"], 255))
        save(sails, f"mill_sails_{frame}")

    def bakery_props(d, x0, y0, x1, y1):
        d.ellipse((x1 - 36, y1 - 28, x1 - 10, y1 - 8), fill=(*P["stone_lo"], 255), outline=(*P["mortar"], 255))
        d.ellipse((x1 - 30, y1 - 24, x1 - 16, y1 - 14), fill=(*P["ember"], 255))
        sack(d, x0 + 6, y1 - 18)

    finish_building(hall(3, 3, seed=701, props=bakery_props), "bld_bakery")

    img, ox, oy = canvas_for(3, 3, 10)
    d = ImageDraw.Draw(img, "RGBA")
    masonry(d, (ox + 20, oy + 30, ox + 90, oy + 120), 801)
    slate_roof(d, (ox + 16, oy + 16, ox + 94, oy + 42), 802)
    d.ellipse((ox + 100, oy + 70, ox + 150, oy + 130), fill=(*P["water1"], 255), outline=(*P["stone"], 255))
    d.ellipse((ox + 110, oy + 82, ox + 140, oy + 116), fill=(*P["water0"], 255))
    d.rectangle((ox + 70, oy + 70, ox + 112, oy + 78), fill=(*P["timber"], 255))
    barrel(d, ox + 24, oy + 128)
    finish_building(img, "bld_waterworks")

    def pen(kind_name, animal_color, seed):
        img, ox, oy = canvas_for(4, 4, 10)
        d = ImageDraw.Draw(img, "RGBA")
        mud = paint_noise_tile(P["mud"], P["dirt"], seed, blades=False).resize((4 * TILE - 12, 4 * TILE - 12))
        img.paste(mud, (ox + 6, oy + 6))
        # fence
        d.rectangle((ox + 10, oy + 10, ox + 4 * TILE - 10, oy + 4 * TILE - 10), outline=(*P["timber"], 255), width=3)
        timber_wall(d, (ox + 20, oy + 20, ox + 90, oy + 78), seed + 1)
        thatch_roof(d, (ox + 14, oy + 10, ox + 96, oy + 34), seed + 2)
        g = rng(seed)
        for _ in range(5):
            x, y = int(g.integers(ox + 40, ox + 200)), int(g.integers(oy + 90, oy + 200))
            d.ellipse((x, y, x + 16, y + 10), fill=(*animal_color, 255))
            d.ellipse((x + 12, y + 2, x + 20, y + 8), fill=(*animal_color, 255))
        barrel(d, ox + 200, oy + 200)
        return img

    finish_building(pen("pig", (92, 70, 62), 901), "bld_pigFarm")
    finish_building(pen("donkey", (110, 100, 88), 911), "bld_donkeyFarm")

    finish_building(hall(3, 3, seed=1001, props=lambda d, x0, y0, x1, y1: (d.ellipse((x0 + 10, y1 - 22, x0 + 28, y1 - 8), fill=(90, 40, 36, 255)), crate(d, x1 - 24, y1 - 18))), "bld_butcher")
    finish_building(hall(4, 4, seed=1011, props=lambda d, x0, y0, x1, y1: (sack(d, x0 + 8, y1 - 20), sack(d, x0 + 22, y1 - 18), barrel(d, x1 - 28, y1 - 22), crate(d, x1 - 48, y1 - 18))), "bld_granary")
    finish_building(hall(3, 3, roof="slate", wall="timber", seed=1021, props=lambda d, x0, y0, x1, y1: (window(d, x0 + 40, y0 + 48, 10, 12), sack(d, x0 + 8, y1 - 18))), "bld_mediumHouse")
    finish_building(hall(4, 4, seed=1031, props=lambda d, x0, y0, x1, y1: (window(d, x0 + 50, y0 + 50, 10, 14), window(d, x1 - 40, y0 + 50, 10, 14))), "bld_largeHouse")

    def forge(seed, accent):
        img = hall(3, 3, seed=seed, props=lambda d, x0, y0, x1, y1: None)
        d = ImageDraw.Draw(img, "RGBA")
        # furnace glow
        d.rectangle((img.size[0] // 2 - 16, img.size[1] - 48, img.size[0] // 2 + 16, img.size[1] - 22), fill=(30, 18, 12, 255))
        d.ellipse((img.size[0] // 2 - 12, img.size[1] - 44, img.size[0] // 2 + 12, img.size[1] - 26), fill=(*accent, 255))
        glow(img, (img.size[0] // 2, img.size[1] - 34), 22, (*accent, 80))
        d.rectangle((img.size[0] // 2 + 24, img.size[1] - 40, img.size[0] // 2 + 48, img.size[1] - 28), fill=(*P["iron_metal"], 255))  # anvil
        return img

    finish_building(forge(1101, P["fire"]), "bld_weaponsmith")
    finish_building(forge(1111, (196, 110, 48)), "bld_armorer")
    finish_building(hall(3, 3, roof="thatch", wall="timber", seed=1121, props=lambda d, x0, y0, x1, y1: (d.arc((x0 + 10, y1 - 28, x0 + 36, y1 - 6), 200, 20, fill=(*P["timber_hi"], 255), width=2), crate(d, x1 - 24, y1 - 18))), "bld_bowyer")

    def smelter(seed, glow_col):
        img = hall(4, 4, seed=seed)
        d = ImageDraw.Draw(img, "RGBA")
        chimney(d, img.size[0] // 2 - 6, 8)
        chimney(d, img.size[0] // 2 + 16, 12)
        d.rectangle((40, img.size[1] - 70, 90, img.size[1] - 28), fill=(24, 16, 12, 255))
        d.ellipse((48, img.size[1] - 62, 82, img.size[1] - 36), fill=(*glow_col, 255))
        glow(img, (65, img.size[1] - 48), 28, (*glow_col, 90))
        barrel(d, img.size[0] - 50, img.size[1] - 40)
        return img

    finish_building(smelter(1201, P["fire"]), "bld_ironSmelter")
    finish_building(smelter(1211, P["gold_hi"]), "bld_goldSmelter")
    finish_building(hall(3, 3, seed=1221, props=lambda d, x0, y0, x1, y1: (d.ellipse((x0 + 12, y1 - 22, x0 + 28, y1 - 8), fill=(*P["gold_hi"], 255)), crate(d, x1 - 24, y1 - 18))), "bld_mint")

    # barracks with yard
    img, ox, oy = canvas_for(4, 4, 10)
    d = ImageDraw.Draw(img, "RGBA")
    yard = Image.open(OUT / "path_0.png").convert("RGBA").resize((4 * TILE - 12, 4 * TILE - 12))
    img.paste(yard, (ox + 6, oy + 6))
    masonry(d, (ox + 16, oy + 16, ox + 150, oy + 100), 1301)
    slate_roof(d, (ox + 12, oy + 8, ox + 154, oy + 36), 1302)
    d.rectangle((ox + 70, oy + 68, ox + 96, oy + 100), fill=(24, 18, 12, 255))
    # weapon racks
    d.rectangle((ox + 170, oy + 40, ox + 176, oy + 110), fill=(*P["timber"], 255))
    for i in range(4):
        d.line((ox + 176, oy + 48 + i * 14, ox + 210, oy + 44 + i * 14), fill=(*P["iron_metal"], 255), width=2)
    d.ellipse((ox + 180, oy + 130, ox + 230, oy + 180), outline=(*P["dirt"], 200), width=2)
    finish_building(img, "bld_barracks")

    # walls: 16 connection masks, bit 0=N 1=E 2=S 3=W
    for mask in range(16):
        img = new_rgba(TILE, TILE)
        d = ImageDraw.Draw(img, "RGBA")
        masonry(d, (18, 18, 54, 54), 1400 + mask)
        crenels(d, (18, 14, 54, 22), merlon=6, gap=3)
        if mask & 1:
            masonry(d, (22, 0, 50, 22), 1410 + mask)
        if mask & 4:
            masonry(d, (22, 50, 50, TILE), 1420 + mask)
        if mask & 8:
            masonry(d, (0, 22, 22, 50), 1430 + mask)
        if mask & 2:
            masonry(d, (50, 22, TILE, 50), 1440 + mask)
        save(drop_shadow(img, offset=(3, 4), blur=3, opacity=100), f"wall_{mask}")

    # gate 3x1 and 1x3
    img, ox, oy = canvas_for(3, 1, 8)
    d = ImageDraw.Draw(img, "RGBA")
    masonry(d, (ox + 4, oy + 10, ox + 3 * TILE - 4, oy + TILE - 6), 1501)
    crenels(d, (ox + 4, oy + 6, ox + 3 * TILE - 4, oy + 14))
    d.rectangle((ox + TILE - 8, oy + 22, ox + 2 * TILE + 8, oy + TILE - 6), fill=(14, 12, 10, 255))
    for i in range(6):
        d.line((ox + TILE - 4 + i * 8, oy + 22, ox + TILE - 4 + i * 8, oy + TILE - 8), fill=(*P["iron_metal"], 255), width=2)
    for j in range(3):
        d.line((ox + TILE - 8, oy + 28 + j * 10, ox + 2 * TILE + 8, oy + 28 + j * 10), fill=(*P["iron_metal"], 220), width=1)
    finish_building(img, "bld_gate_h")
    finish_building(img.rotate(-90, expand=True, resample=Image.Resampling.BICUBIC), "bld_gate_v")

    # watchtower
    img, ox, oy = canvas_for(2, 2, 8)
    d = ImageDraw.Draw(img, "RGBA")
    masonry(d, (ox + 16, oy + 16, ox + 2 * TILE - 16, oy + 2 * TILE - 10), 1601)
    crenels(d, (ox + 14, oy + 12, ox + 2 * TILE - 14, oy + 22), merlon=7, gap=4)
    window(d, ox + 40, oy + 48, 10, 16)
    brazier(d, ox + 48, oy + 22)
    glow(img, (ox + 53, oy + 26), 20)
    finish_building(img, "bld_defenseTower")

    # construction scaffolding per footprint class
    for fw, fh, name in [(1, 1, "1x1"), (2, 2, "2x2"), (3, 3, "3x3"), (4, 4, "4x4"), (6, 6, "6x6"), (3, 1, "3x1"), (1, 3, "1x3")]:
        img, ox, oy = canvas_for(fw, fh, 8)
        d = ImageDraw.Draw(img, "RGBA")
        # stone foundation
        masonry(d, (ox + 4, oy + 4, ox + fw * TILE - 4, oy + fh * TILE - 4), 1700 + fw * 10 + fh, base=P["stone_lo"])
        # scaffold poles
        for x in (ox + 8, ox + fw * TILE - 12):
            d.rectangle((x, oy + 2, x + 4, oy + fh * TILE - 4), fill=(*P["timber"], 255))
        for y in (oy + 8, oy + fh * TILE - 16):
            d.rectangle((ox + 6, y, ox + fw * TILE - 6, y + 4), fill=(*P["timber_hi"], 255))
        d.line((ox + 10, oy + 10, ox + fw * TILE - 10, oy + fh * TILE - 12), fill=(*P["timber"], 220), width=2)
        save(img, f"scaffold_{name}")

    # rotated copies for non-square buildings already handled; square buildings rotate in engine visually via sprite rotation is OK
    # still export 4 rotations for castle/houses so lighting can be re-composited simply by rotating (acceptable at this scale)
    rotatable = [
        "castle", "granary", "smallHouse", "mediumHouse", "largeHouse", "barracks", "forester", "woodcutter",
        "sawmill", "hunter", "quarry", "coalMine", "ironMine", "goldMine", "wheatFarm", "mill", "bakery",
        "waterworks", "pigFarm", "butcher", "fisher", "ironSmelter", "goldSmelter", "mint", "weaponsmith",
        "armorer", "bowyer", "donkeyFarm", "defenseTower",
    ]
    for kind in rotatable:
        base = Image.open(OUT / f"bld_{kind}.png").convert("RGBA")
        save(base, f"bld_{kind}_r0")
        for r in range(1, 4):
            save(rotate_keep_light(base, r), f"bld_{kind}_r{r}")


def units() -> None:
    def person(body, hood, extra, seed, frame=0) -> Image.Image:
        img = new_rgba(36, 44)
        d = ImageDraw.Draw(img, "RGBA")
        bob = 1 if frame % 2 else 0
        d.ellipse((8, 34, 28, 42), fill=(0, 0, 0, 90))
        # legs
        d.rectangle((13, 26 + bob, 16, 36), fill=(36, 30, 26, 255))
        d.rectangle((20, 26 - bob, 23, 36), fill=(36, 30, 26, 255))
        # torso
        d.ellipse((10, 14 + bob, 26, 30 + bob), fill=(*body, 255))
        # head / hood
        d.ellipse((12, 6 + bob, 24, 18 + bob), fill=(*hood, 255))
        extra(d, bob)
        return img

    for f in range(4):
        save(person((78, 62, 44), (52, 42, 32), lambda d, bob: d.ellipse((22, 16 + bob, 32, 26 + bob), fill=(96, 78, 48, 255)), 2001, f), f"unit_carrier_{f}")
        save(person((70, 58, 42), (48, 40, 30), lambda d, bob: d.rectangle((24, 18 + bob, 30, 28 + bob), fill=(*P["timber"], 255)), 2011, f), f"unit_worker_{f}")
        save(person((64, 70, 52), (40, 48, 36), lambda d, bob: d.polygon([(26, 10 + bob), (32, 8 + bob), (28, 16 + bob)], fill=(90, 80, 50, 255)), 2021, f), f"unit_scout_{f}")

        # donkey
        img = new_rgba(44, 36)
        d = ImageDraw.Draw(img, "RGBA")
        bob = 1 if f % 2 else 0
        d.ellipse((6, 26, 38, 34), fill=(0, 0, 0, 90))
        d.ellipse((8, 12 + bob, 34, 26 + bob), fill=(108, 98, 86, 255))
        d.ellipse((30, 8 + bob, 42, 20 + bob), fill=(108, 98, 86, 255))
        d.polygon([(40, 8 + bob), (44, 4 + bob), (42, 12 + bob)], fill=(90, 82, 72, 255))
        d.rectangle((12, 10 + bob, 28, 16 + bob), fill=(78, 54, 34, 255))  # saddle
        d.rectangle((10, 24 + bob, 14, 32), fill=(70, 62, 54, 255))
        d.rectangle((26, 24 - bob, 30, 32), fill=(70, 62, 54, 255))
        save(img, f"unit_donkey_{f}")

        # swordsman
        def sword_extra(d, bob):
            d.ellipse((11, 7 + bob, 25, 16 + bob), fill=(*P["iron_metal"], 255))  # helm
            d.rectangle((24, 16 + bob, 27, 32 + bob), fill=(170, 174, 180, 255))  # sword
            d.ellipse((6, 16 + bob, 16, 28 + bob), fill=(88, 70, 48, 255), outline=(*P["iron_metal"], 255))  # shield
        save(person((72, 74, 80), (90, 92, 98), sword_extra, 2101, f), f"unit_swordsman_{f}")

        def spear_extra(d, bob):
            d.ellipse((11, 8 + bob, 25, 17 + bob), fill=(86, 84, 80, 255))  # kettle helm
            d.line((26, 4 + bob, 26, 36 + bob), fill=(*P["timber_hi"], 255), width=2)
            d.polygon([(26, 2 + bob), (24, 8 + bob), (28, 8 + bob)], fill=(*P["iron_metal"], 255))
        save(person((68, 70, 64), (80, 78, 72), spear_extra, 2111, f), f"unit_spearman_{f}")

        def archer_extra(d, bob):
            d.ellipse((12, 7 + bob, 24, 17 + bob), fill=(54, 46, 34, 255))
            d.arc((22, 10 + bob, 34, 30 + bob), 280, 80, fill=(*P["timber_hi"], 255), width=2)
            d.line((28, 12 + bob, 28, 28 + bob), fill=(180, 180, 170, 200), width=1)
        save(person((60, 68, 48), (46, 52, 36), archer_extra, 2121, f), f"unit_archer_{f}")


def effects_and_ui() -> None:
    for i in range(4):
        img = new_rgba(32, 40)
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(3000 + i)
        for k in range(5):
            x = 8 + int(g.integers(0, 10)) + i
            y = 28 - k * 6 - i
            r = 5 + k
            d.ellipse((x, y, x + r, y + r), fill=(90, 88, 84, 90 - k * 12))
        save(img.filter(ImageFilter.GaussianBlur(1)), f"fx_smoke_{i}")

    for i in range(3):
        img = new_rgba(24, 24)
        d = ImageDraw.Draw(img, "RGBA")
        d.ellipse((6, 8 - i, 18, 20 - i), fill=(*P["fire"], 200))
        d.ellipse((8, 6 - i, 16, 16 - i), fill=(*P["fire_hi"], 220))
        save(img, f"fx_ember_{i}")

    for i in range(4):
        img = new_rgba(40, 40)
        d = ImageDraw.Draw(img, "RGBA")
        d.ellipse((8, 16, 32, 34), fill=(40, 28, 20, 80))
        d.polygon([(20, 6 + i), (12, 28), (28, 28)], fill=(*P["fire"], 200))
        d.polygon([(20, 12 + i), (16, 28), (24, 28)], fill=(*P["fire_hi"], 220))
        save(img, f"fx_fire_{i}")

    # arrow
    img = new_rgba(20, 6)
    d = ImageDraw.Draw(img, "RGBA")
    d.line((1, 3, 16, 3), fill=(*P["timber_hi"], 255), width=1)
    d.polygon([(16, 3), (12, 1), (12, 5)], fill=(*P["iron_metal"], 255))
    save(img, "fx_arrow")

    # selection ring
    img = new_rgba(80, 80)
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse((6, 6, 74, 74), outline=(*P["gold_ui"], 220), width=3)
    save(img, "fx_select")

    # vignette
    vig = new_rgba(512, 512)
    arr = np.zeros((512, 512, 4), dtype=np.uint8)
    yy, xx = np.mgrid[0:512, 0:512]
    cx = cy = 255.5
    dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / 360.0
    alpha = np.clip((dist - 0.45) * 220, 0, 170).astype(np.uint8)
    arr[..., 3] = alpha
    save(Image.fromarray(arr, "RGBA"), "fx_vignette")

    # resource icons
    def icon(draw_fn, name):
        img = new_rgba(48, 48)
        d = ImageDraw.Draw(img, "RGBA")
        d.rounded_rectangle((2, 2, 46, 46), radius=8, fill=(28, 24, 20, 230), outline=(*P["gold_ui"], 180))
        draw_fn(d)
        save(img, f"icon_{name}")

    icon(lambda d: logs(d, 14, 16, 3), "planks")
    icon(lambda d: d.polygon([(12, 32), (18, 14), (30, 12), (36, 28), (24, 36)], fill=(*P["stone"], 255)), "stone")
    icon(lambda d: d.ellipse((12, 16, 36, 34), fill=(150, 112, 62, 255)), "bread")
    icon(lambda d: d.ellipse((12, 16, 36, 32), fill=(110, 48, 40, 255)), "meat")
    icon(lambda d: (d.ellipse((10, 18, 34, 30), fill=(70, 96, 104, 255)), d.polygon([(34, 24), (42, 18), (42, 30)], fill=(70, 96, 104, 255))), "fish")

    # HUD panel texture
    panel = Image.new("RGBA", (128, 128), (22, 20, 18, 235))
    n = value_noise(128, 128, 9, scale=12, octaves=3)
    rgb = mix((28, 24, 20), (40, 36, 30), n)
    panel = Image.fromarray(clamp_rgb(rgb), "RGB").convert("RGBA")
    pd = ImageDraw.Draw(panel, "RGBA")
    pd.rectangle((0, 0, 127, 127), outline=(*P["gold_ui"], 160), width=2)
    save(panel, "ui_panel")


def contact_sheet() -> None:
    names = [
        "grass_0", "grass_3", "mud_1", "forest_0", "water_0", "shore_5", "mountain_15",
        "coal_0", "iron_0", "gold_0", "path_1", "tree_pine_0", "tree_oak_1", "tree_spruce_2",
        "bld_castle", "bld_woodcutter", "bld_sawmill", "bld_quarry", "bld_coalMine",
        "bld_wheatFarm", "bld_mill", "bld_bakery", "bld_ironSmelter", "bld_barracks",
        "wall_15", "bld_gate_h", "bld_defenseTower", "unit_carrier_0", "unit_donkey_1",
        "unit_swordsman_0", "unit_spearman_1", "unit_archer_2", "scaffold_3x3",
    ]
    thumbs = []
    for n in names:
        im = Image.open(OUT / f"{n}.png").convert("RGBA")
        im.thumbnail((140, 140), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (148, 160), (16, 14, 12, 255))
        canvas.paste(im, ((148 - im.size[0]) // 2, 4), im)
        thumbs.append(canvas)
    cols = 8
    rows = math.ceil(len(thumbs) / cols)
    sheet = Image.new("RGB", (cols * 148, rows * 160), (16, 14, 12))
    for i, t in enumerate(thumbs):
        sheet.paste(t.convert("RGB"), ((i % cols) * 148, (i // cols) * 160))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    sheet.save(PREVIEW / "medieval_atlas_contact_sheet.png")


def sample_map_preview() -> None:
    """Composite a small playfield so we can visually QA tiling and buildings."""
    tw, th = 18, 14
    canvas = Image.new("RGBA", (tw * TILE, th * TILE), (*P["void"], 255))
    g = rng(42)
    for y in range(th):
        for x in range(tw):
            if 11 <= x <= 16 and 2 <= y <= 6:
                tile = Image.open(OUT / f"water_{ (x + y) % 4 }.png").convert("RGBA")
            elif 1 <= x <= 4 and 8 <= y <= 12:
                tile = Image.open(OUT / "mountain_15.png").convert("RGBA")
            elif 6 <= x <= 9 and 1 <= y <= 4:
                tile = Image.open(OUT / f"forest_{(x + y) % 4}.png").convert("RGBA")
            else:
                tile = Image.open(OUT / f"grass_{(x * 3 + y * 5) % 8}.png").convert("RGBA")
            canvas.paste(tile, (x * TILE, y * TILE))
            if 6 <= x <= 9 and 1 <= y <= 4:
                tree = Image.open(OUT / f"tree_pine_{(x + y) % 4}.png").convert("RGBA")
                canvas.alpha_composite(tree, (x * TILE + 8, y * TILE - 8))
            if 11 <= x <= 16 and 2 <= y <= 6:
                mask = 0
                if y == 2:
                    mask |= 1
                if x == 16:
                    mask |= 2
                if y == 6:
                    mask |= 4
                if x == 11:
                    mask |= 8
                shore = Image.open(OUT / f"shore_{mask}.png").convert("RGBA")
                canvas.alpha_composite(shore, (x * TILE, y * TILE))
    castle = Image.open(OUT / "bld_castle.png").convert("RGBA")
    canvas.alpha_composite(castle, (5 * TILE - 12, 6 * TILE - 12))
    hut = Image.open(OUT / "bld_woodcutter.png").convert("RGBA")
    canvas.alpha_composite(hut, (10 * TILE, 8 * TILE))
    mill = Image.open(OUT / "bld_mill.png").convert("RGBA")
    canvas.alpha_composite(mill, (1 * TILE, 1 * TILE))
    swords = Image.open(OUT / "unit_swordsman_0.png").convert("RGBA")
    canvas.alpha_composite(swords, (8 * TILE, 11 * TILE))
    carrier = Image.open(OUT / "unit_carrier_1.png").convert("RGBA")
    canvas.alpha_composite(carrier, (9 * TILE, 10 * TILE))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(PREVIEW / "medieval_map_preview.png")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    grass_variants()
    water_and_shores()
    mountain_and_ore()
    trees_and_rocks()
    draw_all_buildings()
    units()
    effects_and_ui()
    contact_sheet()
    sample_map_preview()
    files = list(OUT.glob("*.png"))
    print(f"Wrote {len(files)} PNGs to {OUT}")


if __name__ == "__main__":
    main()
