#!/usr/bin/env python3
"""Clash-style resource, transport, and army icons for the castle panel."""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "SiegeWarsOnline" / "Resources" / "MedievalArt"
OUTLINE = (72, 42, 24, 255)


def save(img: Image.Image, name: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    img.save(OUT / f"{name}.png", optimize=True)


def badge(fill: tuple[int, int, int]) -> tuple[Image.Image, ImageDraw.ImageDraw]:
    img = Image.new("RGBA", (96, 96), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    draw.rounded_rectangle((4, 4, 92, 92), radius=18, fill=fill + (255,), outline=OUTLINE, width=4)
    draw.rounded_rectangle((12, 12, 84, 40), radius=10, fill=(255, 255, 255, 48))
    return img, draw


def main() -> None:
    img, d = badge((214, 168, 52))
    d.ellipse((28, 30, 68, 70), fill=(255, 220, 80, 255), outline=OUTLINE)
    d.ellipse((38, 40, 58, 60), fill=(255, 240, 150, 255))
    save(img, "icon_coins")

    img, d = badge((150, 96, 46))
    d.rounded_rectangle((22, 38, 74, 54), radius=6, fill=(176, 112, 52, 255), outline=OUTLINE)
    d.rounded_rectangle((26, 50, 78, 66), radius=6, fill=(196, 132, 62, 255), outline=OUTLINE)
    save(img, "icon_logs")

    img, d = badge((70, 72, 78))
    d.polygon([(24, 62), (36, 34), (70, 30), (76, 58), (48, 72)], fill=(42, 44, 50, 255), outline=OUTLINE)
    save(img, "icon_coal")

    img, d = badge((168, 86, 48))
    d.polygon([(26, 64), (40, 32), (72, 36), (68, 68)], fill=(196, 110, 64, 255), outline=OUTLINE)
    d.polygon([(40, 40), (58, 38), (54, 52)], fill=(140, 144, 150, 255))
    save(img, "icon_ironOre")

    img, d = badge((214, 176, 48))
    d.polygon([(30, 62), (42, 30), (70, 34), (64, 68)], fill=(255, 214, 80, 255), outline=OUTLINE)
    d.polygon([(48, 28), (54, 40), (46, 40)], fill=(255, 244, 170, 255))
    save(img, "icon_goldOre")

    img, d = badge((120, 124, 132))
    d.rounded_rectangle((28, 36, 68, 64), radius=4, fill=(176, 180, 188, 255), outline=OUTLINE)
    save(img, "icon_iron")

    img, d = badge((214, 176, 48))
    d.rounded_rectangle((28, 36, 68, 64), radius=4, fill=(255, 214, 80, 255), outline=OUTLINE)
    save(img, "icon_gold")

    img, d = badge((214, 186, 72))
    d.ellipse((30, 34, 46, 70), fill=(236, 206, 78, 255), outline=OUTLINE)
    d.ellipse((50, 34, 66, 70), fill=(246, 220, 92, 255), outline=OUTLINE)
    save(img, "icon_wheat")

    img, d = badge((232, 220, 190))
    d.ellipse((28, 36, 68, 70), fill=(248, 242, 226, 255), outline=OUTLINE)
    save(img, "icon_flour")

    img, d = badge((64, 156, 206))
    d.polygon([(48, 24), (68, 52), (48, 74), (28, 52)], fill=(92, 196, 230, 255), outline=OUTLINE)
    save(img, "icon_water")

    img, d = badge((196, 132, 92))
    d.ellipse((26, 38, 70, 68), fill=(232, 176, 140, 255), outline=OUTLINE)
    d.ellipse((58, 34, 74, 50), fill=(232, 176, 140, 255), outline=OUTLINE)
    save(img, "icon_pig")

    img, d = badge((150, 154, 160))
    d.polygon([(30, 58), (48, 28), (66, 58)], fill=(196, 200, 208, 255), outline=OUTLINE)
    d.rectangle((44, 56, 52, 72), fill=(120, 78, 42, 255))
    save(img, "icon_sword")

    img, d = badge((150, 110, 62))
    d.rectangle((44, 24, 52, 74), fill=(176, 132, 72, 255), outline=OUTLINE)
    d.polygon([(36, 28), (48, 16), (60, 28)], fill=(196, 200, 208, 255), outline=OUTLINE)
    save(img, "icon_spear")

    img, d = badge((120, 78, 42))
    d.arc((24, 24, 72, 76), 200, 340, fill=(92, 58, 28, 255), width=5)
    d.line((30, 62, 66, 34), fill=(220, 220, 210, 255), width=3)
    save(img, "icon_bow")

    img, d = badge((90, 110, 150))
    d.ellipse((28, 28, 68, 72), fill=(120, 150, 196, 255), outline=OUTLINE)
    d.ellipse((40, 40, 56, 58), fill=(214, 176, 48, 255))
    save(img, "icon_shield")

    img, d = badge((110, 114, 122))
    d.rounded_rectangle((30, 28, 66, 72), radius=8, fill=(160, 164, 172, 255), outline=OUTLINE)
    save(img, "icon_armor")

    img, d = badge((130, 150, 110))
    d.rounded_rectangle((32, 30, 64, 70), radius=8, fill=(176, 196, 140, 255), outline=OUTLINE)
    save(img, "icon_lightArmor")

    img, d = badge((150, 96, 46))
    d.polygon([(28, 60), (68, 36), (72, 44), (32, 68)], fill=(220, 220, 210, 255), outline=OUTLINE)
    save(img, "icon_arrows")

    img, d = badge((166, 124, 72))
    d.ellipse((24, 40, 70, 68), fill=(196, 154, 96, 255), outline=OUTLINE)
    d.ellipse((58, 32, 76, 50), fill=(196, 154, 96, 255), outline=OUTLINE)
    d.rectangle((30, 62, 36, 76), fill=(120, 78, 42, 255))
    d.rectangle((56, 62, 62, 76), fill=(120, 78, 42, 255))
    save(img, "icon_donkey")

    img, d = badge((92, 132, 176))
    d.ellipse((36, 22, 60, 46), fill=(242, 196, 148, 255), outline=OUTLINE)
    d.rounded_rectangle((30, 46, 66, 76), radius=8, fill=(70, 110, 168, 255), outline=OUTLINE)
    save(img, "icon_carrier")

    print("generated resource icons")


if __name__ == "__main__":
    main()
