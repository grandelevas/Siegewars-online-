#!/usr/bin/env python3
"""Deterministic Clash-inspired stylized medieval atlas for SiegeWars Online.

Sprites are drawn supersampled, then downsampled to Retina 3x PNGs.
Run from the repository root:

    python3 tools/generate_medieval_art.py
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "SiegeWarsOnline" / "Resources" / "MedievalArt"
PREVIEW = Path("/opt/cursor/artifacts")
TILE = 72  # 24 pt @3x
SS = 2  # supersample factor

P = {
    "void": (92, 168, 92),
    "grass0": (86, 176, 62),
    "grass1": (112, 196, 74),
    "grass2": (64, 154, 52),
    "meadow": (132, 206, 86),
    "clover": (48, 138, 58),
    "flower_y": (246, 214, 72),
    "flower_p": (232, 112, 168),
    "flower_w": (248, 248, 236),
    "dirt": (196, 148, 78),
    "dirt_lo": (164, 116, 58),
    "sand": (232, 204, 132),
    "sand_lo": (206, 170, 96),
    "water0": (42, 168, 206),
    "water1": (64, 196, 222),
    "water2": (28, 138, 186),
    "foam": (236, 250, 255),
    "rock": (168, 162, 150),
    "rock_hi": (214, 208, 194),
    "rock_lo": (118, 112, 104),
    "grass_tuft": (92, 176, 70),
    "coal": (52, 56, 64),
    "coal_hi": (120, 128, 140),
    "iron": (196, 92, 64),
    "iron_hi": (236, 150, 96),
    "gold": (236, 188, 52),
    "gold_hi": (255, 226, 110),
    "stone": (214, 190, 150),
    "stone_hi": (238, 220, 184),
    "stone_lo": (168, 140, 104),
    "mortar": (132, 104, 74),
    "timber": (166, 104, 52),
    "timber_hi": (206, 142, 74),
    "timber_lo": (112, 68, 34),
    "terra": (214, 86, 52),
    "terra_hi": (236, 122, 72),
    "terra_lo": (164, 58, 36),
    "royal": (46, 98, 196),
    "royal_hi": (78, 138, 230),
    "royal_lo": (28, 64, 140),
    "gold_roof": (232, 176, 48),
    "gold_roof_hi": (250, 214, 92),
    "outline": (72, 42, 24),
    "navy": (28, 42, 78),
    "banner": (42, 92, 196),
    "enemy": (214, 52, 52),
    "skin": (242, 196, 148),
    "shadow": (40, 70, 36, 90),
    "white": (255, 252, 244),
    "wood_ui": (168, 108, 52),
    "gold_ui": (236, 188, 64),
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
    for _ in range(octaves):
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
        acc += ((n00 * (1 - fx) + n01 * fx) * (1 - fy) + (n10 * (1 - fx) + n11 * fx) * fy) * amp
        total += amp
        amp *= 0.5
        scale *= 0.5
    return acc / total


def mix(a, b, t):
    t = np.clip(t, 0, 1)
    if np.isscalar(t):
        return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))
    t = t[..., None]
    return np.array(a, dtype=np.float32) * (1 - t) + np.array(b, dtype=np.float32) * t


def save(img: Image.Image, name: str) -> None:
    path = OUT / f"{name}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "PNG", optimize=True)


def new_rgba(w: int, h: int, color=(0, 0, 0, 0)) -> Image.Image:
    return Image.new("RGBA", (w, h), color)


def downsample(img: Image.Image, size: tuple[int, int] | None = None) -> Image.Image:
    if size is None:
        size = (img.size[0] // SS, img.size[1] // SS)
    return img.resize(size, Image.Resampling.LANCZOS)


def outline_sprite(img: Image.Image, color=None, width: int = 3) -> Image.Image:
    color = color or (*P["outline"], 255)
    alpha = img.split()[-1]
    dilated = alpha.filter(ImageFilter.MaxFilter(width * 2 + 1))
    ring = Image.fromarray(
        np.clip(np.array(dilated, dtype=np.int16) - np.array(alpha, dtype=np.int16), 0, 255).astype(np.uint8),
        "L",
    )
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ink = Image.new("RGBA", img.size, color)
    out.paste(ink, mask=ring)
    out.alpha_composite(img)
    return out


def drop_shadow(img: Image.Image, offset=(6, 8), blur=5, opacity=100) -> Image.Image:
    alpha = img.split()[-1]
    sh = Image.new("L", img.size, 0)
    sh.paste(alpha, offset)
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    shadow = Image.new("RGBA", img.size, (36, 64, 32, 0))
    shadow.putalpha(sh.point(lambda p: int(p * opacity / 255)))
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.alpha_composite(shadow)
    out.alpha_composite(img)
    return out


def paint_grass(seed: int, flowers=True, forest=False) -> Image.Image:
    s = TILE * SS
    base = P["grass2"] if forest else P["grass0"]
    accent = P["clover"] if forest else P["grass1"]
    n = value_noise(s, s, seed, scale=14, octaves=4)
    n2 = value_noise(s, s, seed + 9, scale=6, octaves=3)
    rgb = mix(base, accent, n * 0.7 + n2 * 0.3)
    mean = np.array(P["grass0"] if not forest else P["grass2"], dtype=np.float32)
    rgb = rgb * 0.88 + mean * 0.12
    # warm top-left sunlight
    yy, xx = np.mgrid[0:s, 0:s]
    light = 1.04 + 0.08 * (1 - xx / s) + 0.05 * (1 - yy / s)
    rgb = rgb * light[..., None]
    img = Image.fromarray(clamp_rgb(rgb), "RGB").convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    g = rng(seed + 40)
    for _ in range(18):
        x, y = int(g.integers(4, s - 6)), int(g.integers(6, s - 4))
        d.line((x, y, x + int(g.integers(-2, 3)), y - int(g.integers(4, 10))), fill=(*P["meadow"], 140), width=2)
    if flowers and not forest:
        for _ in range(5):
            x, y = int(g.integers(8, s - 10)), int(g.integers(8, s - 10))
            col = [P["flower_y"], P["flower_p"], P["flower_w"]][int(g.integers(0, 3))]
            d.ellipse((x, y, x + 5, y + 5), fill=(*col, 230))
            d.ellipse((x + 1, y + 1, x + 3, y + 3), fill=(*P["gold_hi"], 200))
        for _ in range(4):
            x, y = int(g.integers(6, s - 8)), int(g.integers(6, s - 8))
            d.ellipse((x, y, x + 7, y + 5), fill=(*P["clover"], 160))
    return downsample(img, (TILE, TILE))


def grass_variants() -> None:
    for i in range(8):
        save(paint_grass(1000 + i * 17, flowers=True), f"grass_{i}")
    for i in range(4):
        save(paint_grass(1400 + i * 11, flowers=False), f"mud_{i}")
    for i in range(4):
        save(paint_grass(1600 + i * 13, flowers=False, forest=True), f"forest_{i}")
    for i in range(4):
        s = TILE * SS
        n = value_noise(s, s, 1800 + i, scale=10, octaves=3)
        rgb = mix((176, 132, 72), P["dirt"], n)
        img = Image.fromarray(clamp_rgb(rgb), "RGB").convert("RGBA")
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(1900 + i)
        y = 4
        row = 0
        while y < s - 4:
            x = 4 - (8 if row % 2 else 0)
            while x < s - 4:
                w, h = int(g.integers(16, 26)), int(g.integers(12, 18))
                col = P["stone_hi"] if g.random() > 0.4 else P["stone"]
                d.rounded_rectangle((x, y, x + w, y + h), radius=5, fill=(*col, 255), outline=(*P["mortar"], 220), width=2)
                x += w + 2
            y += 16
            row += 1
        save(downsample(img, (TILE, TILE)), f"path_{i}")


def water_and_shores() -> None:
    for frame in range(4):
        s = TILE * SS
        n = value_noise(s, s, 2000 + frame * 3, scale=12, octaves=4)
        rgb = mix(P["water2"], P["water1"], n)
        yy, xx = np.mgrid[0:s, 0:s]
        shimmer = 0.5 + 0.5 * np.sin((xx * 0.18 + yy * 0.1 + frame * 1.2))
        rgb = rgb + shimmer[..., None] * 16
        img = Image.fromarray(clamp_rgb(rgb), "RGB").convert("RGBA")
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(2200 + frame)
        for _ in range(7):
            x, y = int(g.integers(8, s - 20)), int(g.integers(8, s - 14))
            d.arc((x, y, x + 22, y + 10), 200, 340, fill=(*P["foam"], 150), width=2)
            d.ellipse((x + 8, y + 2, x + 12, y + 6), fill=(255, 255, 255, 160))
        save(downsample(img, (TILE, TILE)), f"water_{frame}")

    fish = new_rgba(TILE * SS, TILE * SS)
    d = ImageDraw.Draw(fish, "RGBA")
    d.ellipse((40, 58, 104, 86), outline=(*P["foam"], 180), width=3)
    d.ellipse((52, 64, 90, 80), outline=(255, 255, 255, 120), width=2)
    d.polygon([(96, 72), (118, 62), (118, 82)], fill=(255, 196, 72, 220))
    d.ellipse((58, 68, 66, 76), fill=(28, 64, 90, 220))
    save(downsample(outline_sprite(fish, width=2), (TILE, TILE)), "fish_ripple")

    for mask in range(16):
        s = TILE * SS
        n = value_noise(s, s, 2400 + mask, scale=8, octaves=3)
        shore = mix(P["sand"], P["sand_lo"], n)
        overlay = Image.fromarray(clamp_rgb(shore), "RGB").convert("RGBA")
        alpha = np.zeros((s, s), dtype=np.float32)
        yy, xx = np.mgrid[0:s, 0:s]
        band = 46
        # rounded organic falloff instead of hard rectangular bands
        if mask & 1:
            alpha = np.maximum(alpha, np.clip(1 - yy / band, 0, 1) ** 0.7)
        if mask & 4:
            alpha = np.maximum(alpha, np.clip(1 - (s - 1 - yy) / band, 0, 1) ** 0.7)
        if mask & 8:
            alpha = np.maximum(alpha, np.clip(1 - xx / band, 0, 1) ** 0.7)
        if mask & 2:
            alpha = np.maximum(alpha, np.clip(1 - (s - 1 - xx) / band, 0, 1) ** 0.7)
        # soften corners
        alpha = np.clip(alpha * 1.05, 0, 1)
        overlay.putalpha(Image.fromarray((alpha * 240).astype(np.uint8), "L"))
        img = new_rgba(s, s)
        img.alpha_composite(overlay)
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(2500 + mask)
        if mask:
            for _ in range(7):
                x, y = int(g.integers(4, s - 12)), int(g.integers(4, s - 12))
                if alpha[y, x] > 0.25:
                    d.ellipse((x, y, x + 10, y + 7), fill=(*P["rock_hi"], 200), outline=(*P["outline"], 80))
        save(downsample(img, (TILE, TILE)), f"shore_{mask}")


def mountain_and_ore() -> None:
    for mask in range(16):
        s = TILE * SS
        # grassy base so hills sit in the meadow instead of reading as gray squares
        img = paint_grass(3000 + mask, flowers=False).resize((s, s), Image.Resampling.NEAREST).convert("RGBA")
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(3100 + mask)
        hills = 2 + mask % 3
        for i in range(hills):
            cx = int(g.integers(28, s - 28))
            cy = int(g.integers(40, s - 18))
            w = int(g.integers(28, 52))
            h = int(g.integers(26, 48))
            # rounded hill
            d.ellipse((cx - w, cy - h // 3, cx + w, cy + h // 2), fill=(*P["rock_lo"], 255))
            d.pieslice((cx - w, cy - h, cx + w, cy + h // 2), 200, 340, fill=(*P["rock_hi"], 255))
            d.ellipse((cx - w + 8, cy - h + 10, cx - 4, cy - 4), fill=(*P["rock"], 230))
            d.ellipse((cx - 10, cy - 6, cx + 8, cy + 6), fill=(*P["grass_tuft"], 220))
        if mask & 1:
            d.ellipse((s // 2 - 22, -10, s // 2 + 22, 36), fill=(*P["rock"], 240))
        if mask & 4:
            d.ellipse((s // 2 - 24, s - 34, s // 2 + 24, s + 12), fill=(*P["rock_lo"], 240))
        if mask & 8:
            d.ellipse((-12, s // 2 - 22, 34, s // 2 + 22), fill=(*P["rock_hi"], 230))
        if mask & 2:
            d.ellipse((s - 34, s // 2 - 22, s + 12, s // 2 + 22), fill=(*P["rock_lo"], 230))
        img = outline_sprite(img, width=2)
        save(downsample(img, (TILE, TILE)), f"mountain_{mask}")

    def ore_tile(vein, vein_hi, seed: int) -> Image.Image:
        base = Image.open(OUT / "mountain_15.png").convert("RGBA").resize((TILE * SS, TILE * SS), Image.Resampling.NEAREST)
        d = ImageDraw.Draw(base, "RGBA")
        g = rng(seed)
        for _ in range(5):
            x, y = int(g.integers(24, TILE * SS - 40)), int(g.integers(28, TILE * SS - 36))
            # crystal shards
            d.polygon([(x, y + 16), (x + 8, y), (x + 16, y + 16), (x + 8, y + 22)], fill=(*vein, 255), outline=(*P["outline"], 255))
            d.polygon([(x + 6, y + 6), (x + 8, y + 2), (x + 11, y + 8)], fill=(*vein_hi, 255))
        return downsample(base, (TILE, TILE))

    for i in range(3):
        save(ore_tile(P["coal"], P["coal_hi"], 3300 + i), f"coal_{i}")
        save(ore_tile(P["iron"], P["iron_hi"], 3400 + i), f"iron_{i}")
        save(ore_tile(P["gold"], P["gold_hi"], 3500 + i), f"gold_{i}")


def trees_and_rocks() -> None:
    def pine(seed: int) -> Image.Image:
        img = new_rgba(56 * SS, 72 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        d.ellipse((18, 118, 96, 140), fill=(40, 80, 36, 90))
        d.rounded_rectangle((50, 96, 64, 128), radius=4, fill=(*P["timber"], 255))
        layers = [(16, 58, 96, 112), (22, 36, 90, 88), (28, 16, 84, 64), (36, 4, 76, 40)]
        cols = [(46, 140, 58), (62, 168, 68), (38, 124, 52), (78, 186, 78)]
        for box, col in zip(layers, cols):
            d.polygon([(56, box[1]), (box[0], box[3]), (box[2], box[3])], fill=(*col, 255))
            d.polygon([(56, box[1] + 4), (box[0] + 10, box[3] - 4), (56, box[3] - 2)], fill=(*P["meadow"], 70))
        return downsample(outline_sprite(img, width=3), (56, 72))

    def oak(seed: int) -> Image.Image:
        img = new_rgba(64 * SS, 68 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(seed)
        d.ellipse((16, 112, 116, 132), fill=(40, 80, 36, 90))
        d.rounded_rectangle((56, 72, 74, 124), radius=5, fill=(*P["timber"], 255))
        blobs = [(16, 36, 78, 96), (48, 18, 114, 86), (28, 12, 96, 70), (36, 44, 108, 104)]
        cols = [(52, 150, 58), (72, 176, 68), (42, 132, 50), (88, 190, 78)]
        for box, col in zip(blobs, cols):
            j = int(g.integers(-3, 4))
            d.ellipse((box[0] + j, box[1], box[2] + j, box[3]), fill=(*col, 255))
        d.ellipse((40, 24, 70, 50), fill=(*P["meadow"], 90))
        return downsample(outline_sprite(img, width=3), (64, 68))

    def spruce(seed: int) -> Image.Image:
        img = new_rgba(48 * SS, 76 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        d.ellipse((14, 132, 84, 150), fill=(40, 80, 36, 90))
        d.rounded_rectangle((42, 112, 54, 142), radius=3, fill=(*P["timber_lo"], 255))
        y, width = 8, 14
        cols = [(40, 128, 54), (52, 150, 60), (64, 170, 68)]
        i = 0
        while y < 116:
            d.polygon([(48, y), (48 - width, y + 28), (48 + width, y + 28)], fill=(*cols[i % 3], 255))
            y += 18
            width += 7
            i += 1
        return downsample(outline_sprite(img, width=3), (48, 76))

    for i in range(4):
        save(pine(4000 + i), f"tree_pine_{i}")
        save(oak(4100 + i), f"tree_oak_{i}")
        save(spruce(4200 + i), f"tree_spruce_{i}")

    for i in range(4):
        img = new_rgba(28 * SS, 22 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        d.ellipse((6, 30, 50, 42), fill=(40, 80, 36, 80))
        d.ellipse((8, 8, 48, 36), fill=(*P["rock"], 255))
        d.ellipse((14, 10, 32, 22), fill=(*P["rock_hi"], 230))
        save(downsample(outline_sprite(img, width=2), (28, 22)), f"rock_{i}")


def masonry(draw, box, seed: int, base=None) -> None:
    base = base or P["stone"]
    x0, y0, x1, y1 = box
    draw.rounded_rectangle(box, radius=4, fill=(*base, 255), outline=(*P["outline"], 255), width=2)
    g = rng(seed)
    row_h = 12
    y = y0 + 2
    row = 0
    while y < y1 - 2:
        x = x0 + 2 - (6 if row % 2 else 0)
        while x < x1 - 2:
            w = int(g.integers(14, 24))
            shade = int(g.integers(-10, 12))
            col = tuple(max(0, min(255, base[i] + shade)) for i in range(3))
            draw.rounded_rectangle(
                (max(x0 + 2, x), y, min(x1 - 2, x + w - 2), min(y1 - 2, y + row_h - 2)),
                radius=2,
                fill=(*col, 255),
                outline=(*P["mortar"], 180),
            )
            x += w
        y += row_h
        row += 1
    draw.line((x0 + 4, y0 + 3, x1 - 4, y0 + 3), fill=(*P["stone_hi"], 140), width=2)


def timber_wall(draw, box, seed: int) -> None:
    x0, y0, x1, y1 = box
    draw.rounded_rectangle(box, radius=4, fill=(*P["timber"], 255), outline=(*P["outline"], 255), width=2)
    x = x0 + 4
    while x < x1 - 4:
        draw.line((x, y0 + 3, x, y1 - 3), fill=(*P["timber_lo"], 160), width=2)
        x += 10
    draw.rectangle((x0 + 2, y0 + 2, x1 - 2, y0 + 8), fill=(*P["timber_hi"], 255))
    # plaster panels for cottage charm
    draw.rounded_rectangle((x0 + 8, y0 + 12, x1 - 8, y1 - 8), radius=3, fill=(236, 214, 168, 255), outline=(*P["timber_lo"], 255))


def pitched_roof(draw, box, style="terra") -> None:
    x0, y0, x1, y1 = box
    mid = (y0 + y1) // 2
    if style == "royal":
        north, south, ridge = P["royal_hi"], P["royal_lo"], P["royal"]
    elif style == "gold":
        north, south, ridge = P["gold_roof_hi"], P["gold_roof"], (196, 140, 32)
    else:
        north, south, ridge = P["terra_hi"], P["terra_lo"], P["terra"]
    draw.polygon([(x0, y0 + 6), (x1, y0 + 6), (x1 - 6, mid), (x0 + 6, mid)], fill=(*north, 255), outline=(*P["outline"], 255))
    draw.polygon([(x0 + 6, mid), (x1 - 6, mid), (x1, y1), (x0, y1)], fill=(*south, 255), outline=(*P["outline"], 255))
    draw.line((x0 + 8, mid, x1 - 8, mid), fill=(*ridge, 255), width=4)
    # shingle hints
    y = y0 + 10
    while y < y1 - 4:
        draw.line((x0 + 8, y, x1 - 8, y), fill=(255, 255, 255, 35), width=1)
        y += 8


def window(draw, x, y, w=12, h=16) -> None:
    draw.rounded_rectangle((x, y, x + w, y + h), radius=2, fill=(86, 168, 214, 255), outline=(*P["outline"], 255), width=2)
    draw.line((x + w // 2, y + 1, x + w // 2, y + h - 1), fill=(*P["timber_lo"], 255), width=2)


def barrel(draw, x, y) -> None:
    draw.ellipse((x, y, x + 18, y + 10), fill=(*P["timber_hi"], 255), outline=(*P["outline"], 255))
    draw.rectangle((x, y + 5, x + 18, y + 22), fill=(*P["timber"], 255), outline=(*P["outline"], 255))
    draw.ellipse((x, y + 16, x + 18, y + 26), fill=(*P["timber_lo"], 255), outline=(*P["outline"], 255))


def crate(draw, x, y, s=18) -> None:
    draw.rounded_rectangle((x, y, x + s, y + s), radius=2, fill=(*P["timber_hi"], 255), outline=(*P["outline"], 255), width=2)
    draw.line((x + 2, y + 2, x + s - 2, y + s - 2), fill=(*P["timber"], 255), width=2)


def logs(draw, x, y, n=3) -> None:
    for i in range(n):
        draw.rounded_rectangle((x, y + i * 10, x + 32, y + 10 + i * 10), radius=4, fill=(*P["timber_hi"], 255), outline=(*P["outline"], 255))
        draw.ellipse((x + 24, y + i * 10, x + 36, y + 10 + i * 10), fill=(*P["timber"], 255), outline=(*P["outline"], 255))


def banner(draw, x, y, color=None) -> None:
    color = color or P["banner"]
    draw.rectangle((x, y, x + 4, y + 36), fill=(*P["timber_lo"], 255))
    draw.polygon([(x + 4, y + 2), (x + 28, y + 10), (x + 4, y + 22)], fill=(*color, 255), outline=(*P["outline"], 255))


def canvas_for(fw: int, fh: int, pad: int = 16) -> tuple[Image.Image, int, int]:
    w, h = (fw * TILE + pad * 2) * SS, (fh * TILE + pad * 2) * SS
    return new_rgba(w, h), pad * SS, pad * SS


def finish_building(img: Image.Image, name: str) -> None:
    outlined = outline_sprite(img, width=3)
    shadowed = drop_shadow(outlined, offset=(8, 10), blur=6, opacity=110)
    save(downsample(shadowed), name)


def hut(roof="terra", props=None, seed=1) -> Image.Image:
    img, ox, oy = canvas_for(2, 2, 12)
    d = ImageDraw.Draw(img, "RGBA")
    x0, y0, x1, y1 = ox + 16, oy + 16, ox + 2 * TILE * SS - 16, oy + 2 * TILE * SS - 12
    timber_wall(d, (x0, y1 - 70, x1, y1), seed)
    pitched_roof(d, (x0 - 10, y0, x1 + 10, y1 - 52), roof)
    d.rounded_rectangle((x0 + 52, y1 - 52, x0 + 88, y1), radius=3, fill=(*P["timber_lo"], 255), outline=(*P["outline"], 255), width=2)
    window(d, x0 + 16, y1 - 48)
    d.rounded_rectangle((x1 - 36, y0 + 8, x1 - 18, y0 + 36), radius=2, fill=(*P["stone_lo"], 255), outline=(*P["outline"], 255))
    if props:
        props(d, x0, y0, x1, y1)
    return img


def hall(fw, fh, roof="terra", props=None, seed=1) -> Image.Image:
    img, ox, oy = canvas_for(fw, fh, 14)
    d = ImageDraw.Draw(img, "RGBA")
    x0, y0 = ox + 16, oy + 16
    x1, y1 = ox + fw * TILE * SS - 16, oy + fh * TILE * SS - 12
    masonry(d, (x0, y1 - 80, x1, y1), seed)
    pitched_roof(d, (x0 - 12, y0, x1 + 12, y1 - 58), roof)
    d.rounded_rectangle(((x0 + x1) // 2 - 18, y1 - 58, (x0 + x1) // 2 + 18, y1), radius=3, fill=(*P["timber_lo"], 255), outline=(*P["outline"], 255), width=2)
    window(d, x0 + 22, y1 - 54)
    window(d, x1 - 40, y1 - 54)
    if props:
        props(d, x0, y0, x1, y1)
    return img


def draw_castle() -> Image.Image:
    img, ox, oy = canvas_for(6, 6, 16)
    d = ImageDraw.Draw(img, "RGBA")
    x0, y0 = ox, oy
    x1, y1 = ox + 6 * TILE * SS, oy + 6 * TILE * SS
    cobble = Image.open(OUT / "path_1.png").convert("RGBA").resize((6 * TILE * SS, 6 * TILE * SS), Image.Resampling.NEAREST)
    img.paste(cobble, (x0, y0))
    masonry(d, (x0 + 16, y0 + 16, x1 - 16, y1 - 16), 11)
    inner = Image.open(OUT / "path_2.png").convert("RGBA").resize((6 * TILE * SS - 120, 6 * TILE * SS - 140), Image.Resampling.NEAREST)
    img.paste(inner, (x0 + 60, y0 + 60))
    towers = [(x0 + 8, y0 + 8), (x1 - 100, y0 + 8), (x0 + 8, y1 - 108), (x1 - 100, y1 - 108)]
    for i, (tx, ty) in enumerate(towers):
        masonry(d, (tx, ty + 28, tx + 92, ty + 96), 20 + i)
        pitched_roof(d, (tx - 4, ty, tx + 96, ty + 48), "royal" if i % 2 == 0 else "terra")
        window(d, tx + 36, ty + 58, 16, 20)
        banner(d, tx + 40, ty + 8, P["banner"])
    kx, ky = x0 + 2 * TILE * SS, y0 + 2 * TILE * SS - 10
    masonry(d, (kx, ky + 40, kx + 2 * TILE * SS - 8, ky + 2 * TILE * SS - 16), 40, base=P["stone_hi"])
    pitched_roof(d, (kx - 8, ky, kx + 2 * TILE * SS, ky + 70), "gold")
    window(d, kx + 40, ky + 110, 18, 24)
    window(d, kx + 120, ky + 110, 18, 24)
    banner(d, kx + 80, ky + 20, P["banner"])
    gx = x0 + 3 * TILE * SS - 36
    gy = y1 - 70
    masonry(d, (gx, gy, gx + 72, y1 - 12), 50)
    d.rounded_rectangle((gx + 16, gy + 16, gx + 56, y1 - 12), radius=8, fill=(92, 58, 32, 255), outline=(*P["outline"], 255), width=2)
    d.ellipse((gx + 40, gy + 40, gx + 48, gy + 48), fill=(*P["gold_ui"], 255))
    return img


def draw_all_buildings() -> None:
    finish_building(draw_castle(), "bld_castle")

    finish_building(hut("terra", props=lambda d, x0, y0, x1, y1: (logs(d, x0 - 4, y1 - 28, 2), d.polygon([(x1 - 28, y1 - 8), (x1 - 8, y1 - 28), (x1 - 4, y1 - 8)], fill=(*P["stone"], 255), outline=(*P["outline"], 255))), seed=101), "bld_woodcutter")
    finish_building(hut("gold", props=lambda d, x0, y0, x1, y1: d.ellipse((x0 + 8, y1 - 28, x0 + 32, y1 - 8), fill=(*P["grass1"], 255), outline=(*P["outline"], 255)), seed=111), "bld_forester")
    finish_building(hut("terra", props=lambda d, x0, y0, x1, y1: crate(d, x1 - 28, y1 - 26), seed=121), "bld_hunter")
    finish_building(hut("royal", props=lambda d, x0, y0, x1, y1: (barrel(d, x0 + 4, y1 - 30), d.arc((x1 - 40, y1 - 30, x1 - 8, y1 - 6), 200, 20, fill=(*P["timber_hi"], 255), width=3)), seed=131), "bld_fisher")
    finish_building(hut("terra", props=lambda d, x0, y0, x1, y1: banner(d, x1 - 20, y0 + 20, P["gold_roof"]), seed=141), "bld_smallHouse")

    finish_building(hall(3, 3, "terra", seed=201, props=lambda d, x0, y0, x1, y1: (logs(d, x0 + 8, y1 - 30, 2), crate(d, x1 - 30, y1 - 26))), "bld_sawmill")
    finish_building(hall(3, 3, "gold", seed=211, props=lambda d, x0, y0, x1, y1: (d.rectangle((x0 + 16, y1 - 70, x0 + 24, y1 - 16), fill=(*P["timber"], 255)), d.line((x0 + 20, y1 - 70, x0 + 70, y1 - 50), fill=(*P["timber_hi"], 255), width=5), d.ellipse((x0 + 60, y1 - 36, x0 + 88, y1 - 12), fill=(*P["rock"], 255), outline=(*P["outline"], 255)))), "bld_quarry")

    def mine(vein, seed):
        img, ox, oy = canvas_for(3, 3, 14)
        d = ImageDraw.Draw(img, "RGBA")
        rock = Image.open(OUT / "mountain_15.png").convert("RGBA").resize((3 * TILE * SS - 24, 3 * TILE * SS - 24))
        img.paste(rock, (ox + 12, oy + 12), rock)
        x0, y0 = ox + 50, oy + 70
        timber_wall(d, (x0, y0, x0 + 130, y0 + 120), seed)
        pitched_roof(d, (x0 - 10, y0 - 36, x0 + 140, y0 + 20), "terra")
        d.rounded_rectangle((x0 + 40, y0 + 40, x0 + 90, y0 + 120), radius=6, fill=(48, 36, 28, 255), outline=(*P["outline"], 255), width=2)
        d.rounded_rectangle((x0 + 100, y0 + 100, x0 + 150, y0 + 136), radius=4, fill=(*P["timber"], 255), outline=(*P["outline"], 255), width=2)
        d.ellipse((x0 + 108, y0 + 104, x0 + 142, y0 + 122), fill=(*vein, 255))
        return img

    finish_building(mine(P["coal_hi"], 301), "bld_coalMine")
    finish_building(mine(P["iron"], 311), "bld_ironMine")
    finish_building(mine(P["gold"], 321), "bld_goldMine")

    img, ox, oy = canvas_for(4, 4, 14)
    d = ImageDraw.Draw(img, "RGBA")
    field = paint_grass(501, flowers=False).resize((4 * TILE * SS - 20, 4 * TILE * SS - 20))
    img.paste(field, (ox + 10, oy + 10))
    for i, yy in enumerate(range(oy + 30, oy + 4 * TILE * SS - 30, 16)):
        d.line((ox + 20, yy, ox + 4 * TILE * SS - 20, yy), fill=(*P["gold_roof"], 200), width=4)
        if i % 2 == 0:
            d.line((ox + 28, yy - 6, ox + 4 * TILE * SS - 30, yy - 6), fill=(*P["gold_hi"], 180), width=2)
    timber_wall(d, (ox + 30, oy + 30, ox + 150, oy + 130), 502)
    pitched_roof(d, (ox + 18, oy + 8, ox + 162, oy + 60), "gold")
    finish_building(img, "bld_wheatFarm")

    img, ox, oy = canvas_for(3, 3, 14)
    d = ImageDraw.Draw(img, "RGBA")
    masonry(d, (ox + 90, oy + 80, ox + 230, oy + 280), 601, base=P["stone_hi"])
    pitched_roof(d, (ox + 80, oy + 36, ox + 240, oy + 100), "royal")
    window(d, ox + 140, oy + 140, 18, 24)
    finish_building(img, "bld_mill")
    for frame in range(4):
        sails = new_rgba((3 * TILE + 28) * SS, (3 * TILE + 28) * SS)
        sd = ImageDraw.Draw(sails, "RGBA")
        cx, cy = ox + 160, oy + 150
        ang = frame * 22
        for k in range(4):
            a = math.radians(ang + k * 90)
            x2 = cx + math.cos(a) * 100
            y2 = cy + math.sin(a) * 100
            sd.line((cx, cy, x2, y2), fill=(*P["timber_hi"], 255), width=6)
            px = cx + math.cos(a + 0.2) * 78
            py = cy + math.sin(a + 0.2) * 78
            sd.polygon([(cx + math.cos(a) * 20, cy + math.sin(a) * 20), (x2, y2), (px, py)], fill=(*P["white"], 230), outline=(*P["outline"], 255))
        sd.ellipse((cx - 10, cy - 10, cx + 10, cy + 10), fill=(*P["gold_ui"], 255), outline=(*P["outline"], 255))
        save(downsample(outline_sprite(sails, width=2)), f"mill_sails_{frame}")

    finish_building(hall(3, 3, "terra", seed=701, props=lambda d, x0, y0, x1, y1: (d.ellipse((x1 - 60, y1 - 44, x1 - 16, y1 - 10), fill=(*P["stone_lo"], 255), outline=(*P["outline"], 255)), d.ellipse((x1 - 50, y1 - 36, x1 - 26, y1 - 18), fill=(255, 170, 64, 255)))), "bld_bakery")

    img, ox, oy = canvas_for(3, 3, 14)
    d = ImageDraw.Draw(img, "RGBA")
    masonry(d, (ox + 36, oy + 56, ox + 170, oy + 230), 801)
    pitched_roof(d, (ox + 24, oy + 24, ox + 182, oy + 80), "royal")
    d.ellipse((ox + 190, oy + 130, ox + 290, oy + 250), fill=(*P["water1"], 255), outline=(*P["outline"], 255), width=3)
    d.ellipse((ox + 214, oy + 156, ox + 266, oy + 220), fill=(*P["water0"], 255))
    barrel(d, ox + 40, oy + 240)
    finish_building(img, "bld_waterworks")

    def pen(animal, seed):
        img, ox, oy = canvas_for(4, 4, 14)
        d = ImageDraw.Draw(img, "RGBA")
        mud = paint_grass(seed, flowers=False).resize((4 * TILE * SS - 20, 4 * TILE * SS - 20))
        img.paste(mud, (ox + 10, oy + 10))
        d.rounded_rectangle((ox + 18, oy + 18, ox + 4 * TILE * SS - 18, oy + 4 * TILE * SS - 18), radius=10, outline=(*P["timber"], 255), width=6)
        timber_wall(d, (ox + 36, oy + 36, ox + 170, oy + 140), seed + 1)
        pitched_roof(d, (ox + 24, oy + 12, ox + 182, oy + 64), "terra")
        g = rng(seed)
        for _ in range(5):
            x, y = int(g.integers(ox + 80, ox + 400)), int(g.integers(oy + 170, oy + 400))
            d.ellipse((x, y, x + 32, y + 20), fill=(*animal, 255), outline=(*P["outline"], 255))
            d.ellipse((x + 24, y + 4, x + 40, y + 16), fill=(*animal, 255), outline=(*P["outline"], 255))
        return img

    finish_building(pen((232, 150, 140), 901), "bld_pigFarm")
    finish_building(pen((196, 176, 150), 911), "bld_donkeyFarm")

    finish_building(hall(3, 3, "terra", seed=1001, props=lambda d, x0, y0, x1, y1: crate(d, x1 - 30, y1 - 26)), "bld_butcher")
    finish_building(hall(4, 4, "gold", seed=1011, props=lambda d, x0, y0, x1, y1: (barrel(d, x0 + 16, y1 - 34), barrel(d, x0 + 40, y1 - 34), crate(d, x1 - 36, y1 - 28))), "bld_granary")
    finish_building(hall(3, 3, "terra", seed=1021, props=lambda d, x0, y0, x1, y1: banner(d, x1 - 24, y0 + 24)), "bld_mediumHouse")
    finish_building(hall(4, 4, "royal", seed=1031, props=lambda d, x0, y0, x1, y1: (window(d, x0 + 80, y1 - 70, 18, 22), banner(d, x1 - 28, y0 + 20))), "bld_largeHouse")

    def forge(seed, roof="terra"):
        img = hall(3, 3, roof, seed=seed)
        d = ImageDraw.Draw(img, "RGBA")
        d.rounded_rectangle((img.size[0] // 2 - 28, img.size[1] - 90, img.size[0] // 2 + 28, img.size[1] - 36), radius=4, fill=(80, 48, 28, 255), outline=(*P["outline"], 255), width=2)
        d.ellipse((img.size[0] // 2 - 20, img.size[1] - 80, img.size[0] // 2 + 20, img.size[1] - 46), fill=(255, 150, 48, 255))
        d.rounded_rectangle((img.size[0] // 2 + 40, img.size[1] - 70, img.size[0] // 2 + 84, img.size[1] - 48), radius=3, fill=(180, 186, 196, 255), outline=(*P["outline"], 255))
        return img

    finish_building(forge(1101), "bld_weaponsmith")
    finish_building(forge(1111, "royal"), "bld_armorer")
    finish_building(hall(3, 3, "gold", seed=1121, props=lambda d, x0, y0, x1, y1: d.arc((x0 + 16, y1 - 48, x0 + 64, y1 - 8), 200, 20, fill=(*P["timber_hi"], 255), width=4)), "bld_bowyer")

    def smelter(seed, glow):
        img = hall(4, 4, "terra", seed=seed)
        d = ImageDraw.Draw(img, "RGBA")
        d.rounded_rectangle((70, img.size[1] - 130, 160, img.size[1] - 40), radius=6, fill=(72, 44, 28, 255), outline=(*P["outline"], 255), width=2)
        d.ellipse((86, img.size[1] - 112, 144, img.size[1] - 58), fill=(*glow, 255))
        barrel(d, img.size[0] - 80, img.size[1] - 60)
        return img

    finish_building(smelter(1201, (255, 140, 48)), "bld_ironSmelter")
    finish_building(smelter(1211, P["gold_hi"]), "bld_goldSmelter")
    finish_building(hall(3, 3, "gold", seed=1221, props=lambda d, x0, y0, x1, y1: d.ellipse((x0 + 20, y1 - 36, x0 + 48, y1 - 10), fill=(*P["gold_hi"], 255), outline=(*P["outline"], 255))), "bld_mint")

    img, ox, oy = canvas_for(4, 4, 14)
    d = ImageDraw.Draw(img, "RGBA")
    yard = Image.open(OUT / "path_0.png").convert("RGBA").resize((4 * TILE * SS - 20, 4 * TILE * SS - 20))
    img.paste(yard, (ox + 10, oy + 10))
    masonry(d, (ox + 28, oy + 28, ox + 280, oy + 190), 1301)
    pitched_roof(d, (ox + 16, oy + 8, ox + 292, oy + 70), "royal")
    d.rounded_rectangle((ox + 130, oy + 120, ox + 180, oy + 190), radius=4, fill=(*P["timber_lo"], 255), outline=(*P["outline"], 255), width=2)
    # shield emblem
    d.polygon([(ox + 150, oy + 78), (ox + 190, oy + 78), (ox + 190, oy + 112), (ox + 170, oy + 128), (ox + 150, oy + 112)], fill=(*P["banner"], 255), outline=(*P["gold_ui"], 255))
    d.rectangle((ox + 320, oy + 70, ox + 332, oy + 200), fill=(*P["timber"], 255))
    for i in range(4):
        d.line((ox + 332, oy + 86 + i * 26, ox + 400, oy + 78 + i * 26), fill=(200, 206, 214, 255), width=4)
    finish_building(img, "bld_barracks")

    for mask in range(16):
        img = new_rgba(TILE * SS, TILE * SS)
        d = ImageDraw.Draw(img, "RGBA")
        masonry(d, (28, 28, 116, 116), 1400 + mask)
        if mask & 1:
            masonry(d, (40, 0, 104, 40), 1410 + mask)
        if mask & 4:
            masonry(d, (40, 104, 104, TILE * SS), 1420 + mask)
        if mask & 8:
            masonry(d, (0, 40, 40, 104), 1430 + mask)
        if mask & 2:
            masonry(d, (104, 40, TILE * SS, 104), 1440 + mask)
        save(downsample(drop_shadow(outline_sprite(img, width=2), offset=(4, 6), blur=3, opacity=90), (TILE, TILE)), f"wall_{mask}")

    img, ox, oy = canvas_for(3, 1, 12)
    d = ImageDraw.Draw(img, "RGBA")
    masonry(d, (ox + 8, oy + 16, ox + 3 * TILE * SS - 8, oy + TILE * SS - 8), 1501)
    pitched_roof(d, (ox + 4, oy, ox + 3 * TILE * SS - 4, oy + 36), "royal")
    d.rounded_rectangle((ox + TILE * SS - 10, oy + 40, ox + 2 * TILE * SS + 10, oy + TILE * SS - 8), radius=10, fill=(92, 58, 32, 255), outline=(*P["outline"], 255), width=3)
    finish_building(img, "bld_gate_h")
    finish_building(img.rotate(-90, expand=True, resample=Image.Resampling.BICUBIC), "bld_gate_v")

    img, ox, oy = canvas_for(2, 2, 12)
    d = ImageDraw.Draw(img, "RGBA")
    masonry(d, (ox + 28, oy + 36, ox + 2 * TILE * SS - 28, oy + 2 * TILE * SS - 16), 1601)
    pitched_roof(d, (ox + 16, oy + 8, ox + 2 * TILE * SS - 16, oy + 60), "royal")
    window(d, ox + 70, oy + 90, 18, 24)
    banner(d, ox + 78, oy + 16)
    finish_building(img, "bld_defenseTower")

    for fw, fh, name in [(1, 1, "1x1"), (2, 2, "2x2"), (3, 3, "3x3"), (4, 4, "4x4"), (6, 6, "6x6"), (3, 1, "3x1"), (1, 3, "1x3")]:
        img, ox, oy = canvas_for(fw, fh, 10)
        d = ImageDraw.Draw(img, "RGBA")
        masonry(d, (ox + 8, oy + 8, ox + fw * TILE * SS - 8, oy + fh * TILE * SS - 8), 1700 + fw * 10 + fh, base=P["stone_lo"])
        for x in (ox + 14, ox + fw * TILE * SS - 22):
            d.rectangle((x, oy + 4, x + 8, oy + fh * TILE * SS - 8), fill=(*P["timber"], 255), outline=(*P["outline"], 255))
        for y in (oy + 14, oy + fh * TILE * SS - 28):
            d.rectangle((ox + 10, y, ox + fw * TILE * SS - 10, y + 8), fill=(*P["timber_hi"], 255), outline=(*P["outline"], 255))
        save(downsample(outline_sprite(img, width=2)), f"scaffold_{name}")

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
            save(base.rotate(-90 * r, expand=True, resample=Image.Resampling.BICUBIC), f"bld_{kind}_r{r}")


def units() -> None:
    def person(tunic, extra, frame=0, enemy=False) -> Image.Image:
        img = new_rgba(40 * SS, 48 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        bob = 2 if frame % 2 else 0
        d.ellipse((16, 78, 64, 92), fill=(40, 80, 36, 100))
        d.rounded_rectangle((26, 54 + bob, 34, 78), radius=3, fill=(*P["timber_lo"], 255))
        d.rounded_rectangle((46, 54 - bob, 54, 78), radius=3, fill=(*P["timber_lo"], 255))
        d.ellipse((18, 28 + bob, 62, 62 + bob), fill=(*tunic, 255))
        d.ellipse((26, 10 + bob, 54, 38 + bob), fill=(*P["skin"], 255))
        extra(d, bob)
        return downsample(outline_sprite(img, width=3), (40, 48))

    for f in range(4):
        save(person(P["royal"], lambda d, bob: d.ellipse((48, 34 + bob, 70, 56 + bob), fill=(*P["dirt"], 255), outline=(*P["outline"], 255)), f), f"unit_carrier_{f}")
        save(person((86, 150, 72), lambda d, bob: d.rectangle((52, 36 + bob, 66, 58 + bob), fill=(*P["timber"], 255), outline=(*P["outline"], 255)), f), f"unit_worker_{f}")
        save(person((72, 140, 78), lambda d, bob: d.polygon([(56, 16 + bob), (70, 12 + bob), (60, 28 + bob)], fill=(*P["gold_ui"], 255)), f), f"unit_scout_{f}")

        img = new_rgba(48 * SS, 40 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        bob = 2 if f % 2 else 0
        d.ellipse((12, 64, 84, 78), fill=(40, 80, 36, 100))
        d.ellipse((16, 24 + bob, 72, 56 + bob), fill=(196, 176, 150, 255))
        d.ellipse((64, 16 + bob, 90, 42 + bob), fill=(196, 176, 150, 255))
        d.polygon([(86, 16 + bob), (94, 8 + bob), (90, 24 + bob)], fill=(160, 140, 118, 255))
        d.rounded_rectangle((28, 20 + bob, 60, 34 + bob), radius=3, fill=(*P["royal"], 255))
        d.rectangle((22, 52 + bob, 30, 70), fill=(150, 132, 112, 255))
        d.rectangle((52, 52 - bob, 60, 70), fill=(150, 132, 112, 255))
        save(downsample(outline_sprite(img, width=3), (48, 40)), f"unit_donkey_{f}")

        def sword_extra(color):
            def _draw(d, bob):
                d.ellipse((24, 12 + bob, 56, 34 + bob), fill=(210, 216, 224, 255), outline=(*P["outline"], 255))
                d.rectangle((56, 30 + bob, 64, 68 + bob), fill=(220, 226, 234, 255), outline=(*P["outline"], 255))
                d.ellipse((10, 34 + bob, 32, 60 + bob), fill=(*color, 255), outline=(*P["gold_ui"], 255), width=2)
            return _draw

        def spear_extra(color):
            def _draw(d, bob):
                d.ellipse((24, 14 + bob, 56, 36 + bob), fill=(196, 186, 150, 255), outline=(*P["outline"], 255))
                d.line((60, 6 + bob, 60, 78), fill=(*P["timber_hi"], 255), width=4)
                d.polygon([(60, 2 + bob), (54, 14 + bob), (66, 14 + bob)], fill=(220, 226, 234, 255))
                d.ellipse((12, 36 + bob, 30, 58 + bob), fill=(*color, 255), outline=(*P["outline"], 255))
            return _draw

        def archer_extra(color):
            def _draw(d, bob):
                d.ellipse((26, 12 + bob, 54, 36 + bob), fill=(*color, 255))
                d.arc((50, 18 + bob, 76, 64 + bob), 280, 80, fill=(*P["timber_hi"], 255), width=4)
            return _draw

        save(person(P["royal"], sword_extra(P["royal"]), f), f"unit_swordsman_{f}")
        save(person(P["royal"], spear_extra(P["royal"]), f), f"unit_spearman_{f}")
        save(person(P["royal"], archer_extra(P["royal"]), f), f"unit_archer_{f}")
        save(person(P["enemy"], sword_extra(P["enemy"]), f, True), f"unit_swordsman_enemy_{f}")
        save(person(P["enemy"], spear_extra(P["enemy"]), f, True), f"unit_spearman_enemy_{f}")
        save(person(P["enemy"], archer_extra(P["enemy"]), f, True), f"unit_archer_enemy_{f}")


def effects_and_ui() -> None:
    for i in range(4):
        img = new_rgba(32 * SS, 40 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        g = rng(3000 + i)
        for k in range(5):
            x = 16 + int(g.integers(0, 16)) + i * 2
            y = 56 - k * 12 - i * 2
            r = 12 + k * 2
            d.ellipse((x, y, x + r, y + r), fill=(255, 255, 255, 150 - k * 18), outline=(180, 190, 200, 80))
        save(downsample(img, (32, 40)), f"fx_smoke_{i}")

    for i in range(3):
        img = new_rgba(24 * SS, 24 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        d.ellipse((10, 14 - i * 2, 38, 40 - i * 2), fill=(255, 196, 64, 230))
        d.ellipse((16, 10 - i * 2, 32, 30 - i * 2), fill=(255, 236, 140, 240))
        save(downsample(img, (24, 24)), f"fx_ember_{i}")

    for i in range(4):
        img = new_rgba(40 * SS, 40 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        d.polygon([(40, 10 + i * 2), (22, 64), (58, 64)], fill=(255, 140, 48, 230))
        d.polygon([(40, 24 + i * 2), (30, 64), (50, 64)], fill=(255, 220, 90, 240))
        save(downsample(outline_sprite(img, width=2), (40, 40)), f"fx_fire_{i}")

    img = new_rgba(20 * SS, 8 * SS)
    d = ImageDraw.Draw(img, "RGBA")
    d.line((2, 8, 30, 8), fill=(*P["timber_hi"], 255), width=3)
    d.polygon([(30, 8), (22, 3), (22, 13)], fill=(220, 226, 234, 255), outline=(*P["outline"], 255))
    save(downsample(img, (20, 8)), "fx_arrow")

    spark = new_rgba(24 * SS, 24 * SS)
    d = ImageDraw.Draw(spark, "RGBA")
    d.polygon([(24, 4), (28, 20), (44, 24), (28, 28), (24, 44), (20, 28), (4, 24), (20, 20)], fill=(255, 236, 120, 240), outline=(*P["outline"], 255))
    save(downsample(spark, (24, 24)), "fx_spark")

    sparkle = new_rgba(16 * SS, 16 * SS)
    d = ImageDraw.Draw(sparkle, "RGBA")
    d.ellipse((10, 10, 22, 22), fill=(255, 255, 255, 220))
    save(downsample(sparkle, (16, 16)), "fx_sparkle")

    img = new_rgba(80 * SS, 80 * SS)
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse((10, 10, 150, 150), outline=(*P["gold_ui"], 240), width=6)
    save(downsample(img, (80, 80)), "fx_select")

    vig = new_rgba(512, 512)
    arr = np.zeros((512, 512, 4), dtype=np.uint8)
    yy, xx = np.mgrid[0:512, 0:512]
    dist = np.sqrt((xx - 255.5) ** 2 + (yy - 255.5) ** 2) / 360.0
    alpha = np.clip((dist - 0.55) * 90, 0, 70).astype(np.uint8)
    arr[..., 0] = 255
    arr[..., 1] = 214
    arr[..., 2] = 120
    arr[..., 3] = alpha
    save(Image.fromarray(arr, "RGBA"), "fx_vignette")

    def icon(draw_fn, name, badge):
        img = new_rgba(48 * SS, 48 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        d.rounded_rectangle((4, 4, 92, 92), radius=16, fill=(*badge, 255), outline=(*P["outline"], 255), width=4)
        d.rounded_rectangle((10, 10, 86, 40), radius=10, fill=(255, 255, 255, 50))
        draw_fn(d)
        save(downsample(img, (48, 48)), f"icon_{name}")

    icon(lambda d: logs(d, 30, 36, 2), "planks", (196, 132, 52))
    icon(lambda d: d.polygon([(24, 68), (36, 28), (64, 24), (76, 58), (48, 76)], fill=(*P["stone"], 255), outline=(*P["outline"], 255)), "stone", (150, 154, 160))
    icon(lambda d: d.ellipse((24, 32, 72, 70), fill=(232, 176, 78, 255), outline=(*P["outline"], 255)), "bread", (214, 122, 48))
    icon(lambda d: d.ellipse((24, 32, 72, 68), fill=(214, 86, 72, 255), outline=(*P["outline"], 255)), "meat", (196, 64, 64))
    icon(lambda d: (d.ellipse((18, 36, 68, 62), fill=(64, 168, 206, 255), outline=(*P["outline"], 255)), d.polygon([(68, 48), (84, 36), (84, 60)], fill=(64, 168, 206, 255))), "fish", (42, 128, 196))

    panel = Image.new("RGBA", (128, 128), (*P["wood_ui"], 255))
    n = value_noise(128, 128, 9, scale=14, octaves=3)
    rgb = mix((150, 96, 46), (186, 124, 62), n)
    panel = Image.fromarray(clamp_rgb(rgb), "RGB").convert("RGBA")
    pd = ImageDraw.Draw(panel, "RGBA")
    pd.rounded_rectangle((2, 2, 125, 125), radius=10, outline=(*P["gold_ui"], 255), width=4)
    save(panel, "ui_panel")


def contact_sheet() -> None:
    names = [
        "grass_0", "grass_3", "forest_0", "water_0", "shore_5", "mountain_15",
        "coal_0", "iron_0", "gold_0", "path_1", "tree_pine_0", "tree_oak_1", "tree_spruce_2",
        "bld_castle", "bld_woodcutter", "bld_sawmill", "bld_quarry", "bld_coalMine",
        "bld_wheatFarm", "bld_mill", "bld_bakery", "bld_ironSmelter", "bld_barracks",
        "wall_15", "bld_gate_h", "bld_defenseTower", "unit_carrier_0", "unit_donkey_1",
        "unit_swordsman_0", "unit_spearman_1", "unit_archer_2", "unit_swordsman_enemy_0",
        "scaffold_3x3", "icon_planks", "icon_fish",
    ]
    thumbs = []
    for n in names:
        im = Image.open(OUT / f"{n}.png").convert("RGBA")
        im.thumbnail((140, 140), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (148, 160), (86, 176, 62, 255))
        canvas.paste(im, ((148 - im.size[0]) // 2, 4), im)
        thumbs.append(canvas)
    cols = 8
    rows = math.ceil(len(thumbs) / cols)
    sheet = Image.new("RGB", (cols * 148, rows * 160), (86, 176, 62))
    for i, t in enumerate(thumbs):
        sheet.paste(t.convert("RGB"), ((i % cols) * 148, (i // cols) * 160))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    sheet.save(PREVIEW / "clash_atlas_contact_sheet.png")


def sample_map_preview() -> None:
    tw, th = 18, 14
    canvas = Image.new("RGBA", (tw * TILE, th * TILE), (*P["grass0"], 255))
    for y in range(th):
        for x in range(tw):
            if 11 <= x <= 16 and 2 <= y <= 6:
                tile = Image.open(OUT / f"water_{(x + y) % 4}.png").convert("RGBA")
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
    canvas.alpha_composite(Image.open(OUT / "bld_castle.png").convert("RGBA"), (5 * TILE - 12, 6 * TILE - 12))
    canvas.alpha_composite(Image.open(OUT / "bld_woodcutter.png").convert("RGBA"), (10 * TILE, 8 * TILE))
    canvas.alpha_composite(Image.open(OUT / "bld_mill.png").convert("RGBA"), (1 * TILE, 1 * TILE))
    canvas.alpha_composite(Image.open(OUT / "unit_swordsman_0.png").convert("RGBA"), (8 * TILE, 11 * TILE))
    canvas.alpha_composite(Image.open(OUT / "unit_carrier_1.png").convert("RGBA"), (9 * TILE, 10 * TILE))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(PREVIEW / "clash_map_preview.png")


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
