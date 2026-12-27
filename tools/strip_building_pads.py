#!/usr/bin/env python3
"""Strip harsh isometric diamond pads while keeping building structure intact."""

from __future__ import annotations

import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "SiegeWarsOnline" / "Resources" / "MedievalArt"
ORIGINALS = Path("/tmp/orig_bld")
PREVIEW = Path("/tmp/strip_preview")


def ch(rgb):
    r = rgb[..., 0].astype(np.int16)
    g = rgb[..., 1].astype(np.int16)
    b = rgb[..., 2].astype(np.int16)
    sat = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
    luma = (r.astype(np.float32) + g.astype(np.float32) + b.astype(np.float32)) / 3.0
    return r, g, b, sat, luma


def grass(rgb):
    r, g, b, sat, luma = ch(rgb)
    vivid = (g > r + 2) & (g > b + 16) & (g > 32) & (b < 80) & (luma < 195) & (r < 180)
    olive = (g > 34) & (b < 72) & (g + 10 >= r) & (g > b + 14) & (r < 185) & (luma < 185)
    dark = (g > r) & (g > b + 8) & (g > 22) & (b < 70) & (luma < 90)
    return vivid | olive | dark


def roof(rgb):
    r, g, b, sat, luma = ch(rgb)
    clay = (r > 108) & (r > g + 50) & (r > b + 52) & (g < 108) & (b < 92) & (sat > 36) & (luma < 150)
    blue = (b > 70) & (b > r + 10) & (b > g + 2)
    thatch = (r > 145) & (g > 108) & (g < 168) & (b < 100) & (r < g + 55) & (r > b + 48) & (sat > 34)
    gold = (r > 176) & (g > 132) & (g < 190) & (b < 88) & (r < g + 48) & (r > b + 90) & (g > b + 50)
    return clay | blue | thatch | gold


def yard_path(rgb):
    r, g, b, sat, luma = ch(rgb)
    tan = (r > 188) & (g > 118) & (g < 185) & (b > 55) & (b < 125) & (r > g + 42) & (g > b + 32) & (luma > 125)
    return tan & ~grass(rgb) & ~roof(rgb)


def sand(rgb):
    r, g, b, sat, luma = ch(rgb)
    pale = (luma > 145) & (r > 175) & (g > 135) & (b > 90) & (r > b + 12) & (g > b + 4) & (sat < 145)
    return pale & ~grass(rgb) & ~roof(rgb)


def dirt(rgb):
    r, g, b, sat, luma = ch(rgb)
    brown = (
        (r > 48)
        & (r + 8 >= g)
        & (r > b + 8)
        & (g > b + 4)
        & (b < 120)
        & (luma > 36)
        & (luma < 165)
        & (sat > 12)
        & (sat < 150)
        & (g < 130)
    )
    return brown & ~grass(rgb) & ~roof(rgb) & ~yard_path(rgb)


def plaza(rgb):
    r, g, b, sat, luma = ch(rgb)
    cobble = (
        (luma > 88)
        & (luma < 210)
        & (sat < 100)
        & (r > 100)
        & (g > 78)
        & (b > 58)
        & (r + 12 >= g)
        & (g + 18 >= b)
        & (r < g + 80)
    )
    warm = (r > 175) & (g > 120) & (b > 80) & (r > b + 20) & (sat < 120) & (luma > 130)
    return (cobble | warm) & ~grass(rgb) & ~roof(rgb)


def gravel(rgb):
    r, g, b, sat, luma = ch(rgb)
    pebbles = (sat < 78) & (luma > 34) & (luma < 165) & (r < 185) & (np.abs(r - g) < 40) & ~grass(rgb)
    warm = dirt(rgb) | yard_path(rgb) | sand(rgb)
    return (pebbles | warm) & ~roof(rgb)


def hedge(rgb):
    r, g, b, sat, luma = ch(rgb)
    return (g > 42) & (g > r + 6) & (g > b + 8) & (luma < 130) & (b < 78)


def flowers(rgb):
    r, g, b, sat, luma = ch(rgb)
    pink = (r > 140) & (b > 80) & (r > g + 4) & (b + 10 > g)
    white = (luma > 190) & (sat < 48)
    yellow = (r > 165) & (g > 135) & (b < 95) & (g > b + 36)
    return pink | white | yellow


def dilate(mask, size=3):
    size = max(3, int(size) | 1)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (size, size))
    return cv2.dilate(mask.astype(np.uint8), kernel) > 0


def erode(mask, size=3):
    size = max(3, int(size) | 1)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (size, size))
    return cv2.erode(mask.astype(np.uint8), kernel) > 0


def grow(seed, allowed, steps=420):
    cur = seed.copy()
    allowed = allowed | seed
    for _ in range(steps):
        nxt = dilate(cur, 3) & allowed
        if np.array_equal(nxt, cur):
            break
        cur = nxt
    return cur


def flood_border(walk):
    height, width = walk.shape
    cur = np.zeros((height, width), dtype=bool)
    cur[0, :] = walk[0, :]
    cur[-1, :] = walk[-1, :]
    cur[:, 0] |= walk[:, 0]
    cur[:, -1] |= walk[:, -1]
    for _ in range(height + width + 8):
        nxt = dilate(cur, 3) & walk
        if np.array_equal(nxt, cur):
            break
        cur = nxt
    return cur


def fill_holes(mask):
    inv = ~mask
    flooded = flood_border(inv)
    return mask | (inv & ~flooded)


def edges(rgb):
    gray = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    gx = cv2.Sobel(gray, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(gray, cv2.CV_32F, 0, 1, ksize=3)
    return np.sqrt(gx * gx + gy * gy)


def keep_connected(mask, seed):
    count, labels, stats, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8), 8)
    if count <= 1:
        return mask
    ids = set(labels[seed & mask].tolist()) - {0}
    if not ids:
        areas = stats[1:, cv2.CC_STAT_AREA]
        ids = {1 + int(np.argmax(areas))}
    kept = np.isin(labels, list(ids))
    near = dilate(kept, 14)
    for index in range(1, count):
        if index in ids:
            continue
        if stats[index, cv2.CC_STAT_AREA] < 16:
            continue
        if np.any((labels == index) & near):
            kept |= labels == index
    return kept


def feather(arr, keep, radius=5):
    out = arr.copy()
    alpha = arr[..., 3].astype(np.float32)
    k = max(3, int(radius) | 1)
    soft = cv2.GaussianBlur(keep.astype(np.uint8) * 255, (k, k), 0).astype(np.float32) / 255.0
    out[..., 3] = np.clip(alpha * np.clip(soft * 1.16, 0, 1), 0, 255).astype(np.uint8)
    out[..., 3][~dilate(keep, 3)] = 0
    return out


def strip_grass_ring(arr, keep=None):
    rgb = arr[..., :3]
    opaque = arr[..., 3] > 14
    if keep is None:
        keep = opaque
    luma = ch(rgb)[4]
    outline = keep & dilate(~keep, 12) & ((luma < 98) | grass(rgb))
    walk = (~keep) | (keep & grass(rgb)) | outline
    flooded = flood_border(walk)
    keep = keep & ~flooded
    outline2 = keep & dilate(~keep, 7) & ((luma < 102) | grass(rgb))
    flooded2 = flood_border((~keep) | outline2 | (keep & grass(rgb) & dilate(~keep, 9)))
    return keep & ~flooded2


def upper_seed(keep, mask, frac=0.62):
    ys = np.where(keep)[0]
    if len(ys) == 0:
        return keep & mask
    cut = ys.min() + frac * (ys.max() - ys.min())
    return keep & mask & (np.arange(keep.shape[0])[:, None] <= cut)


def strip_hut(arr, fisher=False):
    rgb = arr[..., :3]
    opaque = arr[..., 3] > 14
    mag = edges(rgb)
    luma = ch(rgb)[4]
    keep = strip_grass_ring(arr)
    pad = yard_path(rgb) | sand(rgb) | dirt(rgb)
    if fisher:
        r, g, b, sat, luma_s = ch(rgb)
        beach = (luma_s > 120) & (r > 150) & (g > 110) & (b > 70) & (r > b + 8) & (sat < 150) & ~roof(rgb)
        pad = sand(rgb) | beach | yard_path(rgb) | dirt(rgb)

    seed = upper_seed(keep, roof(rgb), 0.70)
    if fisher:
        r, g, b, sat, luma2 = ch(rgb)
        wood = keep & (r > g + 8) & (r > b + 14) & (luma2 > 28) & (luma2 < 155) & (sat > 18) & ~sand(rgb)
        seed |= wood & dilate(upper_seed(keep, roof(rgb), 0.62), 28)
    if not seed.any():
        seed = upper_seed(keep, ~pad & ~grass(rgb), 0.52)

    structure = grow(seed, keep & ~pad & ~grass(rgb))
    timber = keep & pad & (mag > 46) & dilate(structure, 7)
    structure = (structure | timber) & keep
    props = keep & dilate(structure, 15) & ~grass(rgb) & ~(pad & (mag < 40))
    structure = (structure | props) & keep

    yard = keep & ~dilate(structure, 2) & (pad | grass(rgb) | ((luma < 88) & (mag < 52)))
    rim = keep & dilate(~keep | ~opaque, 10) & ~dilate(structure, 2)
    flooded = flood_border((~keep) | yard | rim)
    keep2 = ((keep & ~flooded) | structure) & opaque
    keep2 &= ~(pad & ~dilate(structure, 3))
    keep2 &= ~(grass(rgb) & ~dilate(structure, 2))
    keep2 = keep_connected(keep2, structure if structure.any() else keep2)
    keep2 &= ~(pad & dilate(~keep2, 5) & ~dilate(structure, 2))
    if fisher:
        # Keep a short irregular sand apron under the hut and dock, not the diamond beach.
        apron = opaque & pad & dilate(structure, 8)
        yy, xx = np.ogrid[: arr.shape[0], : arr.shape[1]]
        wobble = 0.5 + 0.5 * np.sin(xx * 0.19) * np.cos(yy * 0.15)
        apron &= dilate(structure, 5) | (wobble > 0.42)
        keep2 |= apron
        keep2 = keep_connected(keep2, structure if structure.any() else keep2)
    return feather(arr, keep2 & opaque, radius=8 if fisher else 7)


def strip_plaza(arr):
    """Keep the stone courtyard, then soften the 45° diamond rim into the meadow."""
    rgb = arr[..., :3]
    opaque = arr[..., 3] > 14
    luma = ch(rgb)[4]
    keep = strip_grass_ring(arr)
    rim = keep & dilate(~opaque, 5) & (luma < 68) & ~plaza(rgb)
    keep2 = (keep & ~rim) & opaque
    keep2 = keep_connected(keep2, keep2 & ~plaza(rgb) if np.any(keep2 & ~plaza(rgb)) else keep2)
    # Soften the 45° plaza rim so the courtyard feathers into meadow instead of a hard diamond.
    dist = cv2.distanceTransform(keep2.astype(np.uint8), cv2.DIST_L2, 5)
    yy, xx = np.ogrid[: arr.shape[0], : arr.shape[1]]
    wobble = 0.55 + 0.45 * np.sin(xx * 0.17) * np.cos(yy * 0.13)
    plaza_rim = keep2 & plaza(rgb) & (dist < (7.0 + 5.0 * wobble))
    keep2 &= ~plaza_rim | (dist >= 4.0)
    out = feather(arr, keep2, radius=13)
    dist = cv2.distanceTransform((out[..., 3] > 18).astype(np.uint8), cv2.DIST_L2, 5)
    edge = (out[..., 3] > 0) & plaza(rgb) & (dist < 14)
    fade = np.clip(dist / 14.0, 0, 1)
    alpha = out[..., 3].astype(np.float32)
    alpha[edge] *= 0.12 + 0.88 * fade[edge]
    out[..., 3] = np.clip(alpha, 0, 255).astype(np.uint8)
    return out


def strip_farm(arr):
    rgb = arr[..., :3]
    keep = strip_grass_ring(arr)
    luma = ch(rgb)[4]
    fringe = keep & dilate(~keep, 10) & (grass(rgb) | ((luma < 96) & ~dilate(keep & ~grass(rgb), 3)))
    keep &= ~fringe
    field = keep & ~grass(rgb)
    keep = keep_connected(keep, field if field.any() else keep)
    keep &= ~(grass(rgb) & dilate(~keep, 4))
    return feather(arr, keep, radius=9)


def strip_mine(arr):
    rgb = arr[..., :3]
    opaque = arr[..., 3] > 14
    r, g, b, sat, luma = ch(rgb)
    mag = edges(rgb)
    keep = strip_grass_ring(arr)
    timber = keep & (r > g + 14) & (r > b + 18) & (luma > 28) & (luma < 170) & (sat > 24) & (mag > 28)
    roof_seed = upper_seed(keep, roof(rgb) | timber, 0.58)
    block = keep & (r > 168) & (g > 118) & (b > 78) & (luma > 128) & (sat < 120) & (mag > 16) & ~dilate(~opaque, 12)
    rock = keep & (sat < 46) & (luma > 50) & (luma < 175) & (mag > 22) & ~dilate(~opaque, 8)
    seed = roof_seed | (block & dilate(roof_seed, 40)) | (rock & dilate(roof_seed, 30))
    if not seed.any():
        seed = upper_seed(keep, mag > 36, 0.5)
    structure = grow(seed, keep & ~gravel(rgb) & (timber | block | rock | roof(rgb) | dilate(seed, 3) | (mag > 42)))
    structure |= block & dilate(structure, 18)
    structure |= rock & dilate(structure, 10) & ~dilate(~keep, 8)
    pad = keep & ~dilate(structure, 1) & (gravel(rgb) | dirt(rgb) | sand(rgb) | grass(rgb) | yard_path(rgb) | ((luma < 88) & (sat < 86)))
    rim = keep & dilate(~keep, 14) & ~dilate(structure, 2)
    flooded = flood_border((~keep) | pad | rim)
    keep2 = ((keep & ~flooded) | structure) & opaque
    keep2 &= ~(gravel(rgb) & ~dilate(structure, 5))
    apron = opaque & gravel(rgb) & dilate(structure, 8)
    yy, xx = np.ogrid[: arr.shape[0], : arr.shape[1]]
    wobble = 0.5 + 0.5 * np.sin(xx * 0.16) * np.cos(yy * 0.14)
    apron &= dilate(structure, 5) | (wobble > 0.40)
    keep2 |= apron
    keep2 = keep_connected(keep2, structure if structure.any() else keep2)
    return feather(arr, keep2, radius=8)


def strip_wall(arr):
    rgb = arr[..., :3]
    opaque = arr[..., 3] > 14
    sat = ch(rgb)[3]
    luma = ch(rgb)[4]
    mag = edges(rgb)
    keep = strip_grass_ring(arr)
    stone = keep & (sat < 82) & (luma > 48) & (luma < 230) & ~grass(rgb)
    structure = grow(stone if stone.any() else keep & (mag > 24), keep & ~grass(rgb) & ((sat < 92) | (mag > 22) | stone))
    pad = keep & ~dilate(structure, 1) & (grass(rgb) | dirt(rgb) | sand(rgb) | yard_path(rgb) | ((luma < 96) & (mag < 48)))
    rim = keep & dilate(~keep, 8) & ~dilate(structure, 1)
    flooded = flood_border((~keep) | pad | rim)
    keep2 = ((keep & ~flooded) | structure) & opaque & ~grass(rgb)
    keep2 = keep_connected(keep2, structure if structure.any() else keep2)
    return feather(arr, keep2)


def strip_yard(arr):
    """Barracks and smithies keep courtyard walls and packed earth; outer grass goes."""
    rgb = arr[..., :3]
    keep = strip_grass_ring(arr)
    luma = ch(rgb)[4]
    fringe = keep & dilate(~keep, 7) & (grass(rgb) | ((luma < 90) & ~dilate(keep & ~grass(rgb), 2)))
    keep &= ~fringe
    keep = keep_connected(keep, keep & ~grass(rgb) if np.any(keep & ~grass(rgb)) else keep)
    return feather(arr, keep, radius=7)


def strip_garden(arr):
    """Keep the manor, hedges, lawn, flowers, and stairs; peel the outer stone curb."""
    rgb = arr[..., :3]
    opaque = arr[..., 3] > 14
    luma = ch(rgb)[4]
    keep = strip_grass_ring(arr)
    seed = upper_seed(keep, roof(rgb), 0.55)
    if not seed.any():
        seed = upper_seed(keep, ~grass(rgb), 0.48)
    manor = grow(seed, keep & ~grass(rgb) & ~hedge(rgb))
    hedges = keep & hedge(rgb)
    garden_core = fill_holes(dilate(hedges | manor, 6))
    lawn = keep & grass(rgb) & garden_core
    blooms = keep & flowers(rgb) & dilate(garden_core, 4)
    path = keep & yard_path(rgb) & dilate(manor | hedges, 20)
    stairs = keep & plaza(rgb) & dilate(manor, 18) & ~dilate(~opaque, 10)
    interior = keep & garden_core & ~plaza(rgb)
    keep2 = (manor | hedges | lawn | blooms | path | stairs | interior) & opaque
    curb = keep2 & ~dilate(hedges | manor | blooms | path | stairs, 1)
    curb &= plaza(rgb) | dirt(rgb) | sand(rgb) | ((luma < 110) & ~grass(rgb) & ~hedge(rgb))
    keep2 &= ~curb
    rim = keep2 & dilate(~keep2 | ~opaque, 6) & ~hedges & ~manor & ~blooms & ~stairs & ~path
    keep2 &= ~rim
    keep2 = keep_connected(keep2, manor | hedges)
    out = feather(arr, keep2, radius=11)
    dist = cv2.distanceTransform((out[..., 3] > 18).astype(np.uint8), cv2.DIST_L2, 5)
    edge = (out[..., 3] > 0) & (dist < 8) & ~hedge(rgb) & ~roof(rgb)
    fade = np.clip(dist / 8.0, 0, 1)
    alpha = out[..., 3].astype(np.float32)
    alpha[edge] *= 0.22 + 0.78 * fade[edge]
    out[..., 3] = np.clip(alpha, 0, 255).astype(np.uint8)
    return out


def kind_of(name):
    if name.startswith("wall_"):
        return "wall"
    if name.startswith(("bld_gate", "bld_castle", "bld_defenseTower")):
        return "plaza"
    if name.startswith("bld_largeHouse"):
        return "garden"
    if name.startswith(("bld_wheatFarm", "bld_pigFarm", "bld_donkeyFarm")):
        return "farm"
    if name.startswith(("bld_quarry", "bld_coalMine", "bld_ironMine", "bld_goldMine")):
        return "mine"
    if name.startswith("bld_fisher"):
        return "fisher"
    if name.startswith(("bld_barracks", "bld_armorer", "bld_weaponsmith")):
        return "yard"
    return "hut"


def strip(arr, name):
    kind = kind_of(name)
    if kind == "wall":
        return strip_wall(arr)
    if kind == "plaza":
        return strip_plaza(arr)
    if kind == "garden":
        return strip_garden(arr)
    if kind == "farm":
        return strip_farm(arr)
    if kind == "mine":
        return strip_mine(arr)
    if kind == "fisher":
        return strip_hut(arr, fisher=True)
    if kind == "yard":
        return strip_yard(arr)
    return strip_hut(arr)


def anchor_for(image: Image.Image) -> list[float]:
    arr = np.array(image.convert("RGBA"))
    opaque = arr[..., 3] > 24
    if not opaque.any():
        return [0.5, 0.2]
    ys, _ = np.where(opaque)
    return [0.5, float(1.0 - (int(ys.max()) + 1) / arr.shape[0])]


def preview(image: Image.Image, dest: Path, shore: bool = False) -> None:
    if shore:
        canvas = Image.new("RGBA", (image.width + 48, image.height + 48), (36, 110, 150, 255))
    else:
        meadow = Image.open(ART / "terrain_meadow.png").convert("RGBA").resize((image.width + 48, image.height + 48))
        canvas = meadow.copy()
    canvas.alpha_composite(image, (24, 24))
    canvas.convert("RGB").save(dest, quality=90)


def source_image(path: Path) -> Image.Image:
    original = ORIGINALS / path.name
    if original.exists():
        return Image.open(original)
    return Image.open(path)


SAMPLES = {
    "bld_fisher_r0.png",
    "bld_smallHouse_r0.png",
    "bld_woodcutter_r0.png",
    "bld_castle_r0.png",
    "bld_wheatFarm_r0.png",
    "bld_quarry_r0.png",
    "bld_bakery_r0.png",
    "bld_defenseTower_r0.png",
    "bld_gate_h.png",
    "bld_gate_v.png",
    "wall_0.png",
    "wall_15.png",
    "bld_coalMine_r0.png",
    "bld_pigFarm_r0.png",
    "bld_sawmill_r0.png",
    "bld_largeHouse_r0.png",
    "bld_largeHouse_r2.png",
    "bld_barracks_r0.png",
    "bld_hunter_r0.png",
    "bld_mill_r0.png",
    "bld_waterworks_r0.png",
    "bld_mediumHouse_r0.png",
    "bld_donkeyFarm_r0.png",
    "bld_goldMine_r0.png",
    "bld_ironMine_r0.png",
    "bld_mint_r0.png",
    "bld_granary_r0.png",
    "bld_forester_r0.png",
    "bld_goldSmelter_r0.png",
    "bld_armorer_r0.png",
    "bld_weaponsmith_r0.png",
}


def main() -> None:
    PREVIEW.mkdir(parents=True, exist_ok=True)
    paths = sorted(ART.glob("bld_*.png")) + sorted(ART.glob("wall_*.png"))
    preview_only = "--preview-only" in sys.argv
    anchors_path = ART / "anchors.json"
    anchors = json.loads(anchors_path.read_text()) if anchors_path.exists() else {}
    for path in paths:
        stripped = Image.fromarray(strip(np.array(source_image(path).convert("RGBA")), path.name), "RGBA")
        if not preview_only:
            stripped.save(path, format="PNG", optimize=True)
            anchors[path.stem] = anchor_for(stripped)
        if path.name in SAMPLES or preview_only:
            preview(stripped, PREVIEW / f"{path.stem}.jpg", shore=path.name.startswith("bld_fisher"))
            stripped.save(PREVIEW / f"{path.stem}.png")
            magenta = Image.new("RGBA", stripped.size, (255, 0, 255, 255))
            magenta.alpha_composite(stripped)
            magenta.convert("RGB").save(PREVIEW / f"{path.stem}_magenta.jpg", quality=90)
        kept = int((np.array(stripped)[..., 3] > 18).sum())
        orig = int((np.array(source_image(path).convert("RGBA"))[..., 3] > 18).sum())
        print(f"{path.name}: kept {kept}/{orig} ({kept / max(orig, 1):.2f})")
    if not preview_only:
        anchors_path.write_text(json.dumps(anchors, indent=2, sort_keys=True) + "\n")
    print(f"stripped {len(paths)} sprites")


if __name__ == "__main__":
    main()
