#!/usr/bin/env python3
"""Extra Clash-style sprites for deposits, wildlife, hunter, saplings, and stumps."""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "SiegeWarsOnline" / "Resources" / "MedievalArt"
ANCHORS = OUT / "anchors.json"


def save(img: Image.Image, name: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    img.save(OUT / f"{name}.png", optimize=True)


def diamond(size: tuple[int, int], fill: tuple[int, int, int], speck: tuple[int, int, int]) -> Image.Image:
    w, h = size
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.polygon([(w // 2, 2), (w - 3, h // 2), (w // 2, h - 3), (3, h // 2)], fill=fill + (255,))
    for i in range(18):
        x = 10 + (i * 17) % (w - 20)
        y = 8 + (i * 11) % (h - 16)
        draw.ellipse((x, y, x + 5, y + 3), fill=speck + (180,))
    return img.filter(ImageFilter.SMOOTH)


def boulder_prop(palette: list[tuple[int, int, int]], sparkle: tuple[int, int, int] | None = None) -> Image.Image:
    img = Image.new("RGBA", (168, 148), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.ellipse((28, 108, 140, 138), fill=(40, 70, 36, 90))
    rocks = [(36, 70, 92, 124), (70, 48, 132, 118), (50, 36, 108, 96), (88, 62, 146, 120)]
    for i, box in enumerate(rocks):
        color = palette[i % len(palette)]
        draw.ellipse(box, fill=color + (255,), outline=(72, 42, 24, 255))
        hi = tuple(min(255, c + 40) for c in color)
        draw.ellipse((box[0] + 10, box[1] + 8, box[0] + 28, box[1] + 22), fill=hi + (180,))
    if sparkle:
        for x, y in ((78, 58), (104, 74), (62, 86)):
            draw.polygon([(x, y - 6), (x + 4, y), (x, y + 6), (x - 4, y)], fill=sparkle + (230,))
    return img


def animal(kind: str, frame: int) -> Image.Image:
    img = Image.new("RGBA", (96, 84), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    hop = [0, -6, -2, -8][frame % 4] if kind == "rabbit" else [0, -2, 0, -3][frame % 4]
    draw.ellipse((18, 62, 78, 76), fill=(40, 70, 36, 80))
    if kind == "deer":
        body = (168, 112, 62)
        draw.ellipse((22, 34 + hop, 74, 62 + hop), fill=body + (255,), outline=(72, 42, 24, 255))
        draw.ellipse((58, 22 + hop, 84, 46 + hop), fill=body + (255,), outline=(72, 42, 24, 255))
        draw.polygon([(70, 24 + hop), (66, 8 + hop), (74, 22 + hop)], fill=(92, 58, 28, 255))
        draw.polygon([(78, 24 + hop), (86, 8 + hop), (80, 24 + hop)], fill=(92, 58, 28, 255))
        draw.rectangle((30, 56 + hop, 36, 70 + hop), fill=(92, 58, 28, 255))
        draw.rectangle((58, 56 + hop, 64, 70 + hop), fill=(92, 58, 28, 255))
        draw.ellipse((74, 30 + hop, 78, 34 + hop), fill=(28, 22, 18, 255))
    else:
        body = (214, 196, 168)
        draw.ellipse((28, 40 + hop, 70, 66 + hop), fill=body + (255,), outline=(72, 42, 24, 255))
        draw.ellipse((54, 28 + hop, 78, 50 + hop), fill=body + (255,), outline=(72, 42, 24, 255))
        draw.ellipse((60, 14 + hop, 68, 34 + hop), fill=(232, 180, 180, 255))
        draw.ellipse((70, 14 + hop, 78, 34 + hop), fill=(232, 180, 180, 255))
        draw.ellipse((68, 36 + hop, 72, 40 + hop), fill=(28, 22, 18, 255))
        draw.ellipse((62, 58 + hop, 74, 68 + hop), fill=(236, 236, 230, 255))
    return img


def sapling() -> Image.Image:
    img = Image.new("RGBA", (72, 96), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.ellipse((16, 78, 56, 92), fill=(40, 70, 36, 80))
    draw.rectangle((33, 48, 39, 84), fill=(122, 78, 38, 255))
    draw.ellipse((18, 28, 54, 62), fill=(86, 176, 62, 255), outline=(48, 110, 42, 255))
    draw.ellipse((26, 18, 50, 44), fill=(132, 206, 86, 255))
    return img


def stump() -> Image.Image:
    img = Image.new("RGBA", (72, 64), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.ellipse((14, 42, 58, 58), fill=(40, 70, 36, 80))
    draw.ellipse((18, 28, 54, 50), fill=(150, 98, 48, 255), outline=(72, 42, 24, 255))
    draw.ellipse((24, 32, 48, 46), fill=(196, 148, 78, 255))
    return img


def recolor_unit(src: Path, tint: tuple[float, float, float]) -> Image.Image:
    img = Image.open(src).convert("RGBA")
    r, g, b, a = img.split()
    rgb = Image.merge("RGB", (r, g, b))
    overlay = Image.new("RGB", img.size, tuple(int(255 * c) for c in tint))
    mixed = Image.blend(rgb, overlay, 0.28)
    out = mixed.convert("RGBA")
    out.putalpha(a)
    return out


def main() -> None:
    anchors = json.loads(ANCHORS.read_text()) if ANCHORS.exists() else {}
    tile = Image.open(OUT / "grass_0.png").size

    stone_fills = [((214, 210, 198), (236, 232, 220)), ((204, 200, 188), (228, 224, 210)), ((222, 218, 206), (244, 240, 230))]
    coal_fills = [((42, 44, 48), (78, 82, 90)), ((28, 30, 34), (64, 68, 76)), ((36, 38, 42), (88, 92, 100))]
    iron_fills = [((168, 86, 48), (120, 124, 130)), ((184, 92, 52), (140, 144, 150)), ((156, 78, 44), (110, 114, 122))]
    gold_fills = [((214, 176, 48), (255, 226, 110)), ((232, 188, 52), (255, 236, 140)), ((198, 160, 40), (250, 214, 92))]

    for i, (fill, speck) in enumerate(stone_fills):
        save(diamond(tile, fill, speck), f"stone_{i}")
    for i, (fill, speck) in enumerate(coal_fills):
        save(diamond(tile, fill, speck), f"coal_{i}")
    for i, (fill, speck) in enumerate(iron_fills):
        save(diamond(tile, fill, speck), f"iron_{i}")
    for i, (fill, speck) in enumerate(gold_fills):
        save(diamond(tile, fill, speck), f"gold_{i}")

    save(boulder_prop([(214, 210, 198), (188, 184, 172), (236, 232, 220), (168, 164, 154)]), "prop_stone")
    save(boulder_prop([(28, 30, 34), (48, 50, 56), (18, 18, 22), (70, 74, 82)]), "prop_coal")
    save(boulder_prop([(168, 86, 48), (120, 124, 130), (196, 110, 64), (90, 94, 100)]), "prop_iron")
    save(boulder_prop([(214, 176, 48), (168, 162, 150), (255, 214, 80), (120, 116, 108)], sparkle=(255, 236, 140)), "prop_gold")
    save(boulder_prop([(214, 210, 198), (176, 172, 162), (236, 232, 220), (150, 146, 138)]), "prop_mountain")

    save(sapling(), "tree_sapling")
    save(stump(), "tree_stump")
    anchors["prop_stone"] = [0.5, 0.28]
    anchors["tree_sapling"] = [0.5, 0.12]
    anchors["tree_stump"] = [0.5, 0.18]
    anchors["prop_mountain"] = anchors.get("prop_mountain", [0.5, 0.3])
    anchors["prop_coal"] = [0.5, 0.3]
    anchors["prop_iron"] = [0.5, 0.3]
    anchors["prop_gold"] = [0.5, 0.3]

    for frame in range(4):
        save(animal("deer", frame), f"wildlife_deer_{frame}")
        save(animal("rabbit", frame), f"wildlife_rabbit_{frame}")
        anchors[f"wildlife_deer_{frame}"] = [0.5, 0.12]
        anchors[f"wildlife_rabbit_{frame}"] = [0.5, 0.12]
        worker = OUT / f"unit_worker_{frame}.png"
        if worker.exists():
            save(recolor_unit(worker, (0.42, 0.55, 0.28)), f"unit_hunter_{frame}")
            anchors[f"unit_hunter_{frame}"] = anchors.get(f"unit_worker_{frame}", [0.4, 0.06])

    ANCHORS.write_text(json.dumps(anchors, indent=2, sort_keys=True) + "\n")
    print("generated gameplay art")


if __name__ == "__main__":
    main()
