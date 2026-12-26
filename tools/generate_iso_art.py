#!/usr/bin/env python3
"""Cut illustrated isometric Clash sprites and build the Retina atlas.

Run from the repository root:

    python3 tools/generate_iso_art.py
"""

from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "iso_sources"
OUT = ROOT / "SiegeWarsOnline" / "Resources" / "MedievalArt"
PREVIEW = Path("/opt/cursor/artifacts")
SCALE = 3  # @3x
TILE_W = 48 * SCALE
TILE_H = 24 * SCALE

BUILDINGS = {
    "castle": ("iso_castle_v2.jpg", 420),
    "granary": ("iso_granary.jpg", 300),
    "smallHouse": ("iso_smallHouse.jpg", 210),
    "mediumHouse": ("iso_mediumHouse_v2.jpg", 270),
    "largeHouse": ("iso_largeHouse_v2.jpg", 320),
    "barracks": ("iso_barracks.jpg", 320),
    "forester": ("iso_forester.jpg", 210),
    "woodcutter": ("iso_woodcutter.jpg", 210),
    "sawmill": ("iso_sawmill.jpg", 270),
    "hunter": ("iso_hunter.jpg", 210),
    "quarry": ("iso_quarry.jpg", 270),
    "coalMine": ("iso_coalMine.jpg", 270),
    "ironMine": ("iso_ironMine.jpg", 270),
    "goldMine": ("iso_goldMine.jpg", 270),
    "wheatFarm": ("iso_wheatFarm.jpg", 320),
    "mill": ("iso_mill.jpg", 270),
    "bakery": ("iso_bakery.jpg", 270),
    "waterworks": ("iso_waterworks.jpg", 270),
    "pigFarm": ("iso_pigFarm.jpg", 320),
    "butcher": ("iso_butcher.jpg", 270),
    "fisher": ("iso_fisher.jpg", 210),
    "ironSmelter": ("iso_ironSmelter.jpg", 320),
    "goldSmelter": ("iso_goldSmelter.jpg", 320),
    "mint": ("iso_mint.jpg", 270),
    "weaponsmith": ("iso_weaponsmith.jpg", 270),
    "armorer": ("iso_armorer.jpg", 270),
    "bowyer": ("iso_bowyer.jpg", 270),
    "donkeyFarm": ("iso_donkeyFarm.jpg", 320),
    "defenseTower": ("iso_defenseTower.jpg", 210),
}

UNITS = {
    "worker": "iso_worker.jpg",
    "carrier": "iso_carrier.jpg",
    "scout": "iso_scout.jpg",
    "swordsman": "iso_swordsman.jpg",
    "spearman": "iso_spearman.jpg",
    "archer": "iso_archer.jpg",
    "donkey": "iso_donkey.jpg",
    "swordsman_enemy": "iso_enemyKnight.jpg",
    "spearman_enemy": "iso_enemySpearman.jpg",
    "archer_enemy": "iso_enemyArcher.jpg",
}

TREES = {
    "pine": "iso_pine.jpg",
    "oak": "iso_oak.jpg",
    "spruce": "iso_spruce.jpg",
}

ROCKS = {
    "mountain": ("iso_mountain.jpg", 168),
    "gold": ("iso_goldRock.jpg", 156),
    "iron": ("iso_ironRock.jpg", 156),
    "coal": ("iso_coalRock.jpg", 156),
}


def save(img: Image.Image, name: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    img.save(OUT / f"{name}.png", optimize=True)


def load_src(name: str) -> Image.Image:
    path = SRC / name
    if not path.exists():
        raise FileNotFoundError(path)
    return Image.open(path).convert("RGBA")


def chroma_key(img: Image.Image) -> Image.Image:
    arr = np.asarray(img).astype(np.float32)
    rgb = arr[..., :3]
    h, w = rgb.shape[:2]
    corners = np.stack(
        [rgb[6, 6], rgb[6, w - 7], rgb[h - 7, 6], rgb[h - 7, w - 7], rgb[6, w // 2], rgb[h - 7, w // 2]]
    )
    key = np.median(corners, axis=0)
    dist = np.linalg.norm(rgb - key, axis=-1)
    magenta = np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]
    alpha = np.clip((dist - 40.0) / 34.0, 0.0, 1.0)
    alpha = np.minimum(alpha, np.clip((118.0 - magenta) / 52.0, 0.0, 1.0))

    mask = Image.fromarray((alpha * 255).astype(np.uint8), "L")
    mask = mask.filter(ImageFilter.MinFilter(3))
    mask = mask.filter(ImageFilter.GaussianBlur(radius=0.7))
    alpha = np.asarray(mask).astype(np.float32) / 255.0

    # Despill magenta fringe on semi-transparent edges.
    fringe = (alpha > 0.02) & (alpha < 0.98)
    spill = np.clip((magenta - 18.0) / 80.0, 0.0, 1.0) * fringe
    rgb[..., 0] = rgb[..., 0] * (1.0 - 0.55 * spill) + rgb[..., 1] * (0.55 * spill)
    rgb[..., 2] = rgb[..., 2] * (1.0 - 0.55 * spill) + rgb[..., 1] * (0.55 * spill)

    out = np.dstack([np.clip(rgb, 0, 255), np.clip(alpha * 255.0, 0, 255)]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def crop_opaque(img: Image.Image, pad: int = 8) -> Image.Image:
    alpha = np.asarray(img.split()[-1])
    ys, xs = np.where(alpha > 18)
    if len(xs) == 0:
        return img
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(img.width, int(xs.max()) + pad + 1)
    y1 = min(img.height, int(ys.max()) + pad + 1)
    return img.crop((x0, y0, x1, y1))


def measure_anchor(img: Image.Image, kind: str) -> tuple[float, float]:
    alpha = np.asarray(img.split()[-1])
    ys, xs = np.where(alpha > 24)
    if len(xs) == 0:
        return 0.5, 0.18
    if kind == "stand":
        south = int(ys.max())
        band = ys >= south - max(6, img.height // 18)
        cx = float(xs[band].mean()) if band.any() else float(xs.mean())
        cy = float(south)
    else:
        south = int(ys.max())
        lower = ys >= ys.min() + int(0.62 * (ys.max() - ys.min() + 1))
        left = int(xs[lower].min())
        right = int(xs[lower].max())
        width = max(8, right - left)
        cx = (left + right) / 2.0
        cy = south - width / 4.0
        cy = min(max(cy, float(ys.min())), float(south))
    ax = cx / max(img.width, 1)
    ay = 1.0 - (cy / max(img.height, 1))  # SpriteKit y-up
    return float(np.clip(ax, 0.05, 0.95)), float(np.clip(ay, 0.04, 0.55))


def add_contact_shadow(img: Image.Image, anchor: tuple[float, float], strength: int = 90) -> Image.Image:
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(shadow, "RGBA")
    cx = anchor[0] * img.width
    cy = (1.0 - anchor[1]) * img.height
    rx = max(10, img.width * 0.28)
    ry = max(5, img.height * 0.07)
    draw.ellipse((cx - rx, cy - ry * 0.35, cx + rx, cy + ry), fill=(32, 58, 28, strength))
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=max(2, img.width // 80)))
    canvas = Image.new("RGBA", img.size, (0, 0, 0, 0))
    canvas.alpha_composite(shadow)
    canvas.alpha_composite(img)
    return canvas


def fit_max(img: Image.Image, max_side: int) -> Image.Image:
    scale = max_side / max(img.size)
    if scale >= 1:
        return img
    size = (max(1, int(round(img.width * scale))), max(1, int(round(img.height * scale))))
    return img.resize(size, Image.Resampling.LANCZOS)


def process_sprite(src_name: str, max_side: int, kind: str, shadow: bool = True) -> tuple[Image.Image, tuple[float, float]]:
    keyed = crop_opaque(chroma_key(load_src(src_name)))
    keyed = fit_max(keyed, max_side)
    anchor = measure_anchor(keyed, kind)
    if shadow:
        keyed = add_contact_shadow(keyed, anchor, 80 if kind == "stand" else 70)
        # Shadow can expand the opaque region slightly; keep the same canvas.
        anchor = measure_anchor(keyed, kind)
    return keyed, anchor


def diamond_mask(width: int, height: int, feather: float = 3.4) -> Image.Image:
    yy, xx = np.mgrid[0:height, 0:width]
    cx = (width - 1) / 2.0
    cy = (height - 1) / 2.0
    dist = np.abs(xx - cx) / (width / 2.0) + np.abs(yy - cy) / (height / 2.0)
    # Expand slightly past the mathematical diamond so neighboring tiles overlap and hide seams.
    alpha = np.clip((1.10 - dist) / (feather / max(width / 2.0, 1.0)), 0.0, 1.0)
    return Image.fromarray((alpha * 255).astype(np.uint8), "L")


def sample_texture(tex: Image.Image, width: int, height: int, ox: int, oy: int) -> Image.Image:
    tiled = Image.new("RGB", (width, height))
    tw, th = tex.size
    for y in range(-th, height + th, th):
        for x in range(-tw, width + tw, tw):
            tiled.paste(tex, (x + ox % tw, y + oy % th))
    return tiled.crop((0, 0, width, height))


def make_diamond(tex: Image.Image, ox: int, oy: int, tint: tuple[int, int, int] | None = None, dark: float = 1.0) -> Image.Image:
    pad = 8
    w, h = TILE_W + pad * 2, TILE_H + pad * 2
    rgb = sample_texture(tex.convert("RGB"), w, h, ox, oy)
    if dark != 1.0:
        rgb = ImageEnhance.Brightness(rgb).enhance(dark)
    if tint is not None:
        overlay = Image.new("RGB", rgb.size, tint)
        rgb = Image.blend(rgb, overlay, 0.18)
    diamond = rgb.convert("RGBA")
    diamond.putalpha(diamond_mask(w, h))
    return diamond


def shore_overlay(mask: int) -> Image.Image:
    pad = 8
    w, h = TILE_W + pad * 2, TILE_H + pad * 2
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    cx, cy = w / 2.0, h / 2.0
    north, east, south, west = (cx, 4), (w - 5, cy), (cx, h - 5), (4, cy)
    # Grid neighbors: bit0 = y+1 SW, bit1 = x+1 SE, bit2 = y-1 NE, bit3 = x-1 NW
    edges = {
        0: (west, south),
        1: (south, east),
        2: (east, north),
        3: (north, west),
    }
    sand = (232, 206, 138, 235)
    foam = (236, 250, 255, 170)
    for bit, (a, b) in edges.items():
        if mask & (1 << bit):
            mx, my = (a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0
            inward = (cx * 0.42 + mx * 0.58, cy * 0.42 + my * 0.58)
            deeper = (cx * 0.22 + mx * 0.78, cy * 0.22 + my * 0.78)
            draw.polygon([a, b, deeper], fill=sand)
            draw.line([a, b], fill=foam, width=4)
    alpha = np.minimum(np.asarray(img.split()[-1]), np.asarray(diamond_mask(w, h)))
    img.putalpha(Image.fromarray(alpha, "L"))
    return img.filter(ImageFilter.GaussianBlur(radius=0.6))


def select_diamond(color: tuple[int, int, int, int]) -> Image.Image:
    pad = 8
    w, h = TILE_W + pad * 2, TILE_H + pad * 2
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    cx, cy = w / 2.0, h / 2.0
    pts = [(cx, 3), (w - 4, cy), (cx, h - 4), (3, cy)]
    draw.polygon(pts, fill=color)
    draw.line(pts + [pts[0]], fill=(255, 255, 255, 200), width=3)
    return img


def wall_variant(base: Image.Image, mask: int) -> Image.Image:
    img = base
    east_west = (mask & 0b0010) or (mask & 0b1000)
    north_south = (mask & 0b0001) or (mask & 0b0100)
    if north_south and not east_west:
        img = ImageOps.mirror(img)
    return img


def unit_frames(sprite: Image.Image) -> list[Image.Image]:
    frames = []
    for i, dy in enumerate((0, -2, 0, 2)):
        canvas = Image.new("RGBA", (sprite.width, sprite.height + 4), (0, 0, 0, 0))
        canvas.alpha_composite(sprite, (0, 2 + dy))
        frames.append(canvas)
    return frames


def tree_variants(sprite: Image.Image) -> list[Image.Image]:
    return [
        sprite,
        ImageOps.mirror(sprite),
        sprite.resize((int(sprite.width * 0.92), int(sprite.height * 1.04)), Image.Resampling.LANCZOS),
        ImageOps.mirror(sprite).resize((int(sprite.width * 1.05), int(sprite.height * 0.96)), Image.Resampling.LANCZOS),
    ]


def keep_existing_fx() -> None:
    needed = [
        "fx_smoke_0", "fx_ember_0", "fx_fire_0", "fx_arrow", "fx_spark", "fx_sparkle",
        "fx_select", "fx_vignette", "ui_panel", "icon_planks", "scaffold_2x2", "fish_ripple",
    ]
    missing = [name for name in needed if not (OUT / f"{name}.png").exists()]
    if missing:
        from generate_medieval_art import effects_and_ui, draw_all_buildings

        # Rebuild only the procedural FX / UI / scaffolds if the atlas was wiped.
        effects_and_ui()
        if not (OUT / "scaffold_2x2.png").exists():
            draw_all_buildings()


def build_atlas() -> dict[str, list[float]]:
    OUT.mkdir(parents=True, exist_ok=True)
    anchors: dict[str, list[float]] = {}
    grass = load_src("tex_grass.jpg")
    water = load_src("tex_water.jpg")
    path = load_src("tex_path.jpg")

    for i in range(8):
        save(make_diamond(grass, i * 3, i * 2), f"grass_{i}")
    for i in range(4):
        save(make_diamond(grass, 4 + i * 2, 3 + i * 2, dark=0.9), f"forest_{i}")
        save(make_diamond(water, i * 29, i * 13), f"water_{i}")
        save(make_diamond(path, i * 21, i * 15), f"path_{i}")
    for i in range(16):
        save(make_diamond(grass, i * 9, i * 7, tint=(150, 146, 132), dark=0.9), f"mountain_{i}")
        save(shore_overlay(i), f"shore_{i}")
    for i in range(3):
        save(make_diamond(grass, 40 + i * 11, 20 + i * 9, tint=(70, 72, 78), dark=0.78), f"coal_{i}")
        save(make_diamond(grass, 50 + i * 11, 24 + i * 9, tint=(168, 92, 64), dark=0.86), f"iron_{i}")
        save(make_diamond(grass, 60 + i * 11, 28 + i * 9, tint=(214, 176, 64), dark=0.9), f"gold_{i}")

    save(select_diamond((72, 196, 86, 110)), "iso_select_ok")
    save(select_diamond((214, 64, 64, 120)), "iso_select_bad")
    save(select_diamond((236, 196, 72, 90)), "iso_select_ring")

    for kind, (src, max_side) in BUILDINGS.items():
        sprite, anchor = process_sprite(src, max_side, "footprint")
        save(sprite, f"bld_{kind}")
        save(sprite, f"bld_{kind}_r0")
        anchors[f"bld_{kind}"] = [anchor[0], anchor[1]]
        anchors[f"bld_{kind}_r0"] = [anchor[0], anchor[1]]
        for rot in range(1, 4):
            flipped = ImageOps.mirror(sprite) if rot % 2 else sprite
            save(flipped, f"bld_{kind}_r{rot}")
            anchors[f"bld_{kind}_r{rot}"] = [1.0 - anchor[0] if rot % 2 else anchor[0], anchor[1]]

    gate, gate_anchor = process_sprite("iso_gate.jpg", 280, "footprint")
    save(gate, "bld_gate_h")
    save(ImageOps.mirror(gate), "bld_gate_v")
    anchors["bld_gate_h"] = [gate_anchor[0], gate_anchor[1]]
    anchors["bld_gate_v"] = [1.0 - gate_anchor[0], gate_anchor[1]]

    wall, wall_anchor = process_sprite("iso_wall.jpg", 120, "footprint")
    for mask in range(16):
        variant = wall_variant(wall, mask)
        save(variant, f"wall_{mask}")
        ax = 1.0 - wall_anchor[0] if variant is not wall and mask & 0b0101 and not (mask & 0b1010) else wall_anchor[0]
        if ImageOps.mirror(wall).tobytes() == variant.tobytes():
            ax = 1.0 - wall_anchor[0]
        anchors[f"wall_{mask}"] = [ax, wall_anchor[1]]

    for kind, src in TREES.items():
        sprite, anchor = process_sprite(src, 150, "stand")
        for i, variant in enumerate(tree_variants(sprite)):
            save(variant, f"tree_{kind}_{i}")
            ax = 1.0 - anchor[0] if i in (1, 3) else anchor[0]
            anchors[f"tree_{kind}_{i}"] = [ax, anchor[1]]

    for i, src in enumerate(("iso_mountain.jpg", "iso_goldRock.jpg", "iso_ironRock.jpg", "iso_coalRock.jpg")):
        sprite, anchor = process_sprite(src, 96, "footprint")
        save(sprite, f"rock_{i}")
        anchors[f"rock_{i}"] = [anchor[0], anchor[1]]

    mountain, m_anchor = process_sprite("iso_mountain.jpg", 168, "footprint")
    save(mountain, "prop_mountain")
    anchors["prop_mountain"] = [m_anchor[0], m_anchor[1]]
    for ore, src in (("gold", "iso_goldRock.jpg"), ("iron", "iso_ironRock.jpg"), ("coal", "iso_coalRock.jpg")):
        sprite, anchor = process_sprite(src, 156, "footprint")
        save(sprite, f"prop_{ore}")
        anchors[f"prop_{ore}"] = [anchor[0], anchor[1]]

    for kind, src in UNITS.items():
        sprite, anchor = process_sprite(src, 78 if kind != "donkey" else 86, "stand")
        for i, frame in enumerate(unit_frames(sprite)):
            save(frame, f"unit_{kind}_{i}")
            anchors[f"unit_{kind}_{i}"] = [anchor[0], max(0.06, anchor[1] - 0.02)]

    keep_existing_fx()
    (OUT / "anchors.json").write_text(json.dumps(anchors, indent=2, sort_keys=True) + "\n")
    return anchors


def paste_sprite(canvas: Image.Image, sprite: Image.Image, iso: tuple[float, float], anchor: tuple[float, float], origin: tuple[float, float]) -> None:
    x = origin[0] + iso[0] - anchor[0] * sprite.width
    y = origin[1] + iso[1] - (1.0 - anchor[1]) * sprite.height
    canvas.alpha_composite(sprite, (int(round(x)), int(round(y))))


def grid_to_iso_preview(x: float, y: float, tw: float = 36, th: float = 18) -> tuple[float, float]:
    # Preview images are Y-down.
    return ((x - y) * (tw / 2.0), (x + y) * (th / 2.0))


def contact_sheet() -> None:
    names = [
        "grass_0", "forest_0", "water_0", "path_1", "shore_5", "mountain_15",
        "prop_mountain", "prop_gold", "prop_iron", "prop_coal",
        "tree_pine_0", "tree_oak_1", "tree_spruce_2",
        "bld_castle", "bld_smallHouse", "bld_granary", "bld_barracks", "bld_woodcutter",
        "bld_sawmill", "bld_quarry", "bld_wheatFarm", "bld_mill", "bld_bakery",
        "bld_ironSmelter", "bld_defenseTower", "wall_15", "bld_gate_h",
        "unit_worker_0", "unit_carrier_0", "unit_swordsman_0", "unit_spearman_0",
        "unit_archer_0", "unit_donkey_0", "unit_swordsman_enemy_0", "unit_archer_enemy_0",
        "iso_select_ok",
    ]
    thumbs = []
    for name in names:
        im = Image.open(OUT / f"{name}.png").convert("RGBA")
        im.thumbnail((150, 150), Image.Resampling.LANCZOS)
        cell = Image.new("RGBA", (160, 172), (86, 176, 62, 255))
        cell.paste(im, ((160 - im.size[0]) // 2, 8), im)
        thumbs.append(cell)
    cols = 8
    rows = math.ceil(len(thumbs) / cols)
    sheet = Image.new("RGB", (cols * 160, rows * 172), (86, 176, 62))
    for i, thumb in enumerate(thumbs):
        sheet.paste(thumb.convert("RGB"), ((i % cols) * 160, (i // cols) * 172))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    sheet.save(PREVIEW / "clash_atlas_contact_sheet.png")


def preview_terrain(x: int, y: int) -> str:
    if 11 <= x <= 15 and 1 <= y <= 4:
        return "water"
    if 0 <= x <= 3 and 8 <= y <= 11:
        return "mountain"
    if 12 <= x <= 15 and 8 <= y <= 11:
        return "forest"
    if 4 <= x <= 10 and 6 <= y <= 9:
        return "path"
    return "grass"


def raster_iso_ground(cols: int, rows: int, tw: float, th: float, origin: tuple[float, float], size: tuple[int, int]) -> Image.Image:
    grass = np.asarray(load_src("tex_grass.jpg").convert("RGB"))
    water = np.asarray(load_src("tex_water.jpg").convert("RGB"))
    path = np.asarray(load_src("tex_path.jpg").convert("RGB"))
    canvas = np.zeros((size[1], size[0], 4), dtype=np.uint8)
    canvas[..., 0] = 92
    canvas[..., 1] = 168
    canvas[..., 2] = 92
    canvas[..., 3] = 255
    gh, gw = grass.shape[:2]
    wh, ww = water.shape[:2]
    ph, pw = path.shape[:2]
    yy, xx = np.mgrid[0:size[1], 0:size[0]]
    iso_x = xx - origin[0]
    iso_y = yy - origin[1]
    term_x = iso_x / (tw / 2.0)
    term_y = iso_y / (th / 2.0)
    gx = (term_x + term_y) / 2.0
    gy = (term_y - term_x) / 2.0
    inside = (gx >= 0) & (gy >= 0) & (gx < cols) & (gy < rows)
    ix = np.clip(gx, 0, cols - 0.001)
    iy = np.clip(gy, 0, rows - 0.001)
    tx = ix.astype(np.int32)
    ty = iy.astype(np.int32)
    sx = np.mod((gx * 28).astype(np.int32), gw)
    sy = np.mod((gy * 28).astype(np.int32), gh)
    grass_px = grass[sy, sx]
    water_px = water[np.mod((gy * 28).astype(np.int32), wh), np.mod((gx * 28).astype(np.int32), ww)]
    path_px = path[np.mod((gy * 28).astype(np.int32), ph), np.mod((gx * 28).astype(np.int32), pw)]
    kind = np.full(gx.shape, 0, dtype=np.int32)
    kind[(tx >= 11) & (tx <= 15) & (ty >= 1) & (ty <= 4)] = 1
    kind[(tx >= 0) & (tx <= 3) & (ty >= 8) & (ty <= 11)] = 2
    kind[(tx >= 12) & (tx <= 15) & (ty >= 8) & (ty <= 11)] = 3
    kind[(tx >= 4) & (tx <= 10) & (ty >= 6) & (ty <= 9)] = 4
    rgb = grass_px.copy()
    rgb[kind == 1] = water_px[kind == 1]
    rgb[kind == 2] = (grass_px[kind == 2] * 0.72 + np.array([150, 146, 132]) * 0.28).astype(np.uint8)
    rgb[kind == 3] = (grass_px[kind == 3] * 0.82).astype(np.uint8)
    rgb[kind == 4] = path_px[kind == 4]
    # Soft sandy shoreline: blend water toward sand near land-facing tile edges.
    water_tile = kind == 1
    fx = gx - tx
    fy = gy - ty
    sand = np.zeros(gx.shape, dtype=np.float32)
    land_w = ~((tx - 1 >= 11) & (tx - 1 <= 15) & (ty >= 1) & (ty <= 4))
    land_e = ~((tx + 1 >= 11) & (tx + 1 <= 15) & (ty >= 1) & (ty <= 4))
    land_n = ~((tx >= 11) & (tx <= 15) & (ty - 1 >= 1) & (ty - 1 <= 4))
    land_s = ~((tx >= 11) & (tx <= 15) & (ty + 1 >= 1) & (ty + 1 <= 4))
    sand = np.maximum(sand, np.where(water_tile & land_w, np.clip((0.28 - fx) / 0.28, 0, 1), 0))
    sand = np.maximum(sand, np.where(water_tile & land_e, np.clip((fx - 0.72) / 0.28, 0, 1), 0))
    sand = np.maximum(sand, np.where(water_tile & land_n, np.clip((0.28 - fy) / 0.28, 0, 1), 0))
    sand = np.maximum(sand, np.where(water_tile & land_s, np.clip((fy - 0.72) / 0.28, 0, 1), 0))
    sand_rgb = np.array([232, 206, 138], dtype=np.float32)
    blend = sand[..., None]
    rgb = (rgb.astype(np.float32) * (1.0 - 0.82 * blend) + sand_rgb * (0.82 * blend)).astype(np.uint8)
    canvas[inside, :3] = rgb[inside]
    return Image.fromarray(canvas, "RGBA")


def sample_map_preview(anchors: dict[str, list[float]]) -> None:
    tw, th = 36.0, 18.0
    cols, rows = 16, 12
    width = int((cols + rows) * tw / 2 + 220)
    height = int((cols + rows) * th / 2 + 280)
    origin = (width / 2.0, 90.0)
    canvas = raster_iso_ground(cols, rows, tw, th, origin, (width, height))

    props: list[tuple[float, Image.Image, tuple[float, float], tuple[float, float]]] = []

    def add_prop(name: str, gx: float, gy: float, scale: float) -> None:
        sprite = Image.open(OUT / f"{name}.png").convert("RGBA")
        sprite = sprite.resize((max(1, int(sprite.width * scale)), max(1, int(sprite.height * scale))), Image.Resampling.LANCZOS)
        ax, ay = anchors.get(name, [0.5, 0.2])
        iso = grid_to_iso_preview(gx, gy, tw, th)
        props.append((gx + gy, sprite, iso, (ax, ay)))

    for y in range(rows):
        for x in range(cols):
            if preview_terrain(x, y) == "forest":
                kind = ["pine", "oak", "spruce"][(x + y) % 3]
                add_prop(f"tree_{kind}_{(x + y) % 4}", x + 0.5, y + 0.55, 0.40)
            if preview_terrain(x, y) == "mountain" and (x + y) % 2 == 0:
                add_prop("prop_mountain", x + 0.5, y + 0.5, 0.36)
            if x == 1 and y == 9:
                add_prop("prop_gold", x + 0.5, y + 0.5, 0.34)
            if x == 2 and y == 10:
                add_prop("prop_iron", x + 0.5, y + 0.5, 0.34)

    add_prop("bld_wheatFarm", 5.0, 8.6, 0.34)
    add_prop("bld_smallHouse", 4.6, 5.4, 0.36)
    add_prop("wall_15", 6.0, 6.4, 0.32)
    add_prop("bld_gate_h", 6.8, 9.0, 0.34)
    add_prop("bld_castle", 8.0, 7.2, 0.46)
    add_prop("bld_defenseTower", 10.2, 5.0, 0.34)
    add_prop("bld_mill", 11.0, 6.6, 0.34)
    add_prop("bld_barracks", 10.4, 8.8, 0.34)
    add_prop("unit_worker_0", 7.4, 9.4, 0.50)
    add_prop("unit_carrier_0", 8.0, 9.7, 0.50)
    add_prop("unit_swordsman_0", 8.8, 9.5, 0.52)
    add_prop("unit_archer_0", 9.4, 9.8, 0.50)
    add_prop("unit_donkey_0", 7.7, 10.0, 0.50)
    add_prop("unit_swordsman_enemy_0", 13.4, 6.2, 0.52)

    props.sort(key=lambda item: item[0])
    for _, sprite, iso, anchor in props:
        paste_sprite(canvas, sprite, iso, anchor, origin)

    PREVIEW.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(PREVIEW / "clash_map_preview.png")


def main() -> None:
    if not SRC.exists():
        raise SystemExit(f"Missing illustrated sources in {SRC}")
    anchors = build_atlas()
    contact_sheet()
    sample_map_preview(anchors)
    files = list(OUT.glob("*.png"))
    print(f"Wrote {len(files)} PNGs to {OUT}")


if __name__ == "__main__":
    main()
