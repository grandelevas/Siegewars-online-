#!/usr/bin/env python3
"""Copy the painterly art pack, build walk cycles, and refresh sprite anchors."""

from __future__ import annotations

import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "SiegeWarsOnline" / "Resources" / "MedievalArt"
PACK = Path("/tmp/artpack/siegewars-art-pack")
MANIFEST = json.loads((PACK / "manifest.json").read_text())


def spritekit_anchor(manifest_anchor: list[float]) -> list[float]:
    return [float(manifest_anchor[0]), float(1.0 - manifest_anchor[1])]


def save_png(image: Image.Image, path: Path) -> None:
    image.save(path, format="PNG", optimize=True)


def copy_pack() -> dict[str, list[float]]:
    anchors: dict[str, list[float]] = {}
    for asset in MANIFEST["assets"]:
        src = PACK / asset["file"]
        name = Path(asset["file"]).stem
        shutil.copy2(src, ART / asset["file"])
        anchors[name] = spritekit_anchor(asset["anchor"])
    return anchors


def make_walk_frames(base_name: str, out_prefix: str) -> None:
    image = Image.open(ART / f"{base_name}.png").convert("RGBA")
    arr = np.array(image)
    height = arr.shape[0]
    split = int(height * 0.62)
    phases = [
        {"left": (-4, 2), "right": (3, -1), "torso": (1, 0)},
        {"left": (-1, -1), "right": (1, 1), "torso": (0, -1)},
        {"left": (3, -1), "right": (-4, 2), "torso": (-1, 0)},
        {"left": (1, 1), "right": (-1, -1), "torso": (0, 0)},
    ]
    mid = arr.shape[1] // 2
    for index, phase in enumerate(phases):
        frame = np.zeros_like(arr)
        torso = arr[:split].copy()
        tdx, tdy = phase["torso"]
        src_y0 = max(0, -tdy)
        src_x0 = max(0, -tdx)
        dst_y0 = max(0, tdy)
        dst_x0 = max(0, tdx)
        copy_h = min(torso.shape[0] - src_y0, frame.shape[0] - dst_y0)
        copy_w = min(torso.shape[1] - src_x0, frame.shape[1] - dst_x0)
        frame[dst_y0 : dst_y0 + copy_h, dst_x0 : dst_x0 + copy_w] = torso[src_y0 : src_y0 + copy_h, src_x0 : src_x0 + copy_w]
        legs = arr[split:]
        left = legs.copy()
        right = legs.copy()
        left[:, mid:] = 0
        right[:, :mid] = 0
        for part, (dx, dy) in ((left, phase["left"]), (right, phase["right"])):
            dest_y = split + dy
            dest_x = dx
            y0 = max(0, dest_y)
            x0 = max(0, dest_x)
            y1 = min(height, dest_y + part.shape[0])
            x1 = min(arr.shape[1], dest_x + part.shape[1])
            sy = y0 - dest_y
            sx = x0 - dest_x
            patch = part[sy : sy + (y1 - y0), sx : sx + (x1 - x0)]
            dest = frame[y0:y1, x0:x1]
            mask = patch[..., 3] > 0
            dest[mask] = patch[mask]
        save_png(Image.fromarray(frame, "RGBA"), ART / f"{out_prefix}_{index}.png")


def make_rabbit_hops() -> None:
    arr = np.array(Image.open(ART / "wildlife_rabbit_base.png").convert("RGBA"))
    height, width = arr.shape[:2]
    scales = [1.0, 0.92, 1.04, 0.96]
    lifts = [0, 6, 2, 0]
    for index, (scale, lift) in enumerate(zip(scales, lifts)):
        frame = Image.fromarray(arr, "RGBA")
        resized = frame.resize((width, max(8, int(height * scale))), Image.Resampling.BICUBIC)
        canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        canvas.paste(resized, (0, height - resized.height - lift), resized)
        save_png(canvas, ART / f"wildlife_rabbit_walk_{index}.png")


def make_organic_shadow() -> None:
    width, height = 128, 48
    yy, xx = np.ogrid[:height, :width]
    ellipse = ((xx - width / 2) / (width * 0.42)) ** 2 + ((yy - height / 2) / (height * 0.38)) ** 2
    alpha = np.clip(1.0 - ellipse, 0, 1) ** 1.8 * 150
    arr = np.zeros((height, width, 4), dtype=np.uint8)
    arr[..., 3] = alpha.astype(np.uint8)
    save_png(Image.fromarray(arr, "RGBA"), ART / "contact_shadow.png")


def make_dirt_decal() -> None:
    dirt = Image.open(PACK / "terrain_dirt_sand.png").convert("RGBA").resize((256, 128), Image.Resampling.BICUBIC)
    arr = np.array(dirt)
    height, width = arr.shape[:2]
    yy, xx = np.ogrid[:height, :width]
    ellipse = ((xx - width / 2) / (width * 0.46)) ** 2 + ((yy - height / 2) / (height * 0.42)) ** 2
    fade = np.clip(1.15 - ellipse, 0, 1) ** 1.35
    arr[..., 3] = (fade * 210).astype(np.uint8)
    save_png(Image.fromarray(arr, "RGBA"), ART / "dirt_decal.png")


def tint_enemy(image: Image.Image) -> Image.Image:
    arr = np.array(image.convert("RGBA")).astype(np.float32)
    opaque = arr[..., 3] > 8
    arr[..., 0] = np.where(opaque, np.clip(arr[..., 0] * 1.05 + 18, 0, 255), arr[..., 0])
    arr[..., 1] = np.where(opaque, arr[..., 1] * 0.78, arr[..., 1])
    arr[..., 2] = np.where(opaque, arr[..., 2] * 0.74, arr[..., 2])
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def bottom_anchor(path: Path) -> list[float]:
    arr = np.array(Image.open(path).convert("RGBA"))
    opaque = arr[..., 3] > 18
    if not opaque.any():
        return [0.5, 0.05]
    ys, _ = np.where(opaque)
    return [0.5, float(1.0 - (int(ys.max()) + 1) / arr.shape[0])]


def update_anchors(pack_anchors: dict[str, list[float]]) -> None:
    path = ART / "anchors.json"
    current = json.loads(path.read_text()) if path.exists() else {}
    current.update(pack_anchors)
    generated = {
        "contact_shadow": [0.5, 0.5],
        "dirt_decal": [0.5, 0.5],
        "terrain_meadow": [0.5, 0.5],
        "terrain_water": [0.5, 0.5],
        "terrain_dirt_sand": [0.5, 0.5],
    }
    prefixes = [
        "unit_archer",
        "unit_carrier",
        "unit_donkey",
        "unit_enemy_raider",
        "unit_hunter",
        "unit_spearman",
        "unit_swordsman",
        "unit_woodcutter",
        "unit_worker",
        "unit_scout",
        "unit_archer_enemy",
        "unit_spearman_enemy",
        "unit_swordsman_enemy",
        "wildlife_deer",
        "wildlife_rabbit",
    ]
    for prefix in prefixes:
        base = ART / f"{prefix}_base.png"
        if base.exists():
            generated[f"{prefix}_base"] = bottom_anchor(base)
        for index in range(4):
            walk = ART / f"{prefix}_walk_{index}.png"
            alias = ART / f"{prefix}_{index}.png"
            if walk.exists():
                generated[f"{prefix}_walk_{index}"] = bottom_anchor(walk)
            if alias.exists():
                generated[f"{prefix}_{index}"] = bottom_anchor(alias)
    current.update(generated)
    path.write_text(json.dumps(current, indent=2, sort_keys=True) + "\n")


def main() -> None:
    ART.mkdir(parents=True, exist_ok=True)
    anchors = copy_pack()
    for base, prefix in [
        ("unit_archer_base", "unit_archer_walk"),
        ("unit_carrier_base", "unit_carrier_walk"),
        ("unit_donkey_base", "unit_donkey_walk"),
        ("unit_enemy_raider_base", "unit_enemy_raider_walk"),
        ("unit_hunter_base", "unit_hunter_walk"),
        ("unit_spearman_base", "unit_spearman_walk"),
        ("unit_swordsman_base", "unit_swordsman_walk"),
        ("unit_woodcutter_base", "unit_woodcutter_walk"),
        ("unit_woodcutter_base", "unit_worker_walk"),
    ]:
        make_walk_frames(base, prefix)
    make_rabbit_hops()
    make_organic_shadow()
    make_dirt_decal()

    shutil.copy2(ART / "unit_woodcutter_base.png", ART / "unit_worker_base.png")
    shutil.copy2(ART / "unit_enemy_raider_base.png", ART / "unit_swordsman_enemy_base.png")
    save_png(tint_enemy(Image.open(ART / "unit_archer_base.png")), ART / "unit_archer_enemy_base.png")
    save_png(tint_enemy(Image.open(ART / "unit_spearman_base.png")), ART / "unit_spearman_enemy_base.png")
    for index in range(4):
        shutil.copy2(ART / f"unit_enemy_raider_walk_{index}.png", ART / f"unit_swordsman_enemy_walk_{index}.png")
        save_png(tint_enemy(Image.open(ART / f"unit_archer_walk_{index}.png")), ART / f"unit_archer_enemy_walk_{index}.png")
        save_png(tint_enemy(Image.open(ART / f"unit_spearman_walk_{index}.png")), ART / f"unit_spearman_enemy_walk_{index}.png")
        for prefix in [
            "unit_scout",
            "unit_archer",
            "unit_carrier",
            "unit_donkey",
            "unit_hunter",
            "unit_spearman",
            "unit_swordsman",
            "unit_woodcutter",
            "unit_worker",
            "unit_archer_enemy",
            "unit_spearman_enemy",
            "unit_swordsman_enemy",
            "wildlife_deer",
            "wildlife_rabbit",
        ]:
            source = ART / f"{prefix}_walk_{index}.png"
            if source.exists():
                shutil.copy2(source, ART / f"{prefix}_{index}.png")

    for index in range(4):
        shutil.copy2(ART / "tree_oak_lush.png", ART / f"tree_oak_{index}.png")
        shutil.copy2(ART / "tree_pine_tall.png" if index % 2 == 0 else ART / "tree_pine_mossy.png", ART / f"tree_pine_{index}.png")
        shutil.copy2(ART / "tree_spruce_slender.png", ART / f"tree_spruce_{index}.png")

    update_anchors(anchors)
    print("Art pack integrated into", ART)


if __name__ == "__main__":
    main()
