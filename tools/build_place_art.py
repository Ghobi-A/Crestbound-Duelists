"""Fit the painted places to the game: battle plates and the Hollow Court's stonework.

tools/painted_sources/battle/ and tools/painted_sources/court/ hold the chosen
PixelLab pictures, unedited. From them this writes:

* game/assets/battle/backgrounds/<plate>.png   what a fight stands in front of
* game/assets/environment/court.png            the Court's basin, stones and rubble
* game/assets/environment/painted/court_*.png  what PaintedInterior hangs and
  lays there: the breach, its roots, the broken steps, the bridge, the statue
* radial_chamber.png, where the Court's guardian is fought: the Court as the
  title screen paints it, closed in under the rock of the opening's chamber
* the matching entries in environment.json, so a region can never drift
  from the sheet it was cut for

    python tools/build_place_art.py
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

from build_city_art import ENVIRONMENT, OUT, ROOT, pack
from recolour import repaint

BATTLE = ROOT / "tools/painted_sources/battle"
COURT = ROOT / "tools/painted_sources/court"
PLATES = ROOT / "game/assets/battle/backgrounds"
COURT_PAINTING = ROOT / "game/assets/rework/hollow_court.png"
CHAMBER_PAINTING = ROOT / "tools/cinematic_sources/opening/s4_chamber.png"

# Fighters stand between canvas y 114 and 128. Each picture is raised by this
# many of its own rows so that its open ground starts behind the back row, and
# the ground is carried on below, where the battle panels sit. The second
# number is how deep a strip of the foreground may be used for that.
RAISE = {
    "greymere_square": (44, 60),
    "forest_road": (52, 26),
    "wolf_ridge": (20, 60),
    "unmarked_grave": (20, 60),
    "collapsed_stair": (62, 70),
    "drowned_gallery": (44, 60),
}

# (anchor in the picture's own pixels, width in game pixels, footprint in tiles)
PIECES = {
    "court_basin": ("basin", (72, 106), 34, [-1, -1, 3, 2]),
    "court_blocks": ("blocks", (56, 66), 24, [-1, 0, 2, 1]),
    "court_slab": ("slab", (48, 60), 18, [0, 0, 1, 1]),
    "court_column": ("column", (92, 74), 46, [-1, 0, 3, 1]),
    "court_obelisk": ("obelisk", (64, 152), 21, [0, 0, 1, 1]),
    "court_obelisk_broken": ("obelisk_broken", (56, 118), 26, [0, 0, 1, 1]),
    "court_lantern": ("lantern", (38, 44), 15, [0, 0, 0, 0]),
    "court_pack": ("pack", (40, 60), 18, [0, 0, 1, 1]),
}


def raised(picture: Image.Image, rows: int, strip: int) -> Image.Image:
    pixels = np.asarray(picture.convert("RGB"))
    ground = pixels[-strip:]
    more, turned = [], True
    while sum(len(part) for part in more) < rows:
        more.append(ground[::-1] if turned else ground)
        turned = not turned
    return Image.fromarray(np.concatenate([pixels[rows:], np.concatenate(more)[:rows]]), "RGB")


def weathered(picture: Image.Image) -> Image.Image:
    """The stone came back bluer than the floor it lies on; gold stays gold."""
    pixels = np.asarray(picture.convert("RGBA")).astype(np.float32)
    grey = (pixels[:, :, :3] @ np.array([0.3, 0.55, 0.15], np.float32))[:, :, None] * np.array([0.97, 1.0, 1.05], np.float32)
    cold = pixels[:, :, 2] >= pixels[:, :, 0]
    pixels[:, :, :3] = np.where(cold[:, :, None], pixels[:, :, :3] * 0.4 + grey * 0.6, pixels[:, :, :3])
    return Image.fromarray(np.clip(np.round(pixels), 0, 255).astype(np.uint8), "RGBA")


def marker() -> Image.Image:
    """The Eidros stone as it stands underground: no moss, no grass, no sun."""
    stone = Image.open(ROOT / "game/assets/route01/eidros_stone.png").convert("RGBA")
    bare = repaint(stone, (45, 150), (0.12, 1.0), (0.0, 1.0), 215, 0.22, 0.72)
    pixels = np.asarray(bare).astype(np.float32)
    grey = pixels[:, :, :3] @ np.array([0.3, 0.55, 0.15], np.float32)
    pixels[:, :, :3] = pixels[:, :, :3] * 0.4 + grey[:, :, None] * np.array([0.52, 0.62, 0.72], np.float32)
    return Image.fromarray(np.clip(np.round(pixels), 0, 255).astype(np.uint8), "RGBA")


def level_bridge() -> Image.Image:
    """The bridge without its legs (they would stand on the bank), and with
    its deck the same width from end to end, as the map lays it."""
    source = Image.open(COURT / "bridge.png").convert("RGBA").crop((0, 0, 144, 172))
    level = Image.new("RGBA", source.size)
    for y in range(source.height):
        half = 26.0 + 14.0 * min(max((y - 20) / 140.0, 0.0), 1.0)
        width = round(source.width * 36.0 / half)
        row = source.crop((0, y, source.width, y + 1)).resize((width, 1), Image.Resampling.NEAREST)
        level.paste(row, ((source.width - width) // 2, y))
    return level


def breach() -> Image.Image:
    """The hole Kai fell through, lifted out of the Stair's battle picture so
    the room and the fight show the same one."""
    view = Image.open(BATTLE / "collapsed_stair.png").convert("RGBA").crop((96, 0, 316, 150))
    y, x = np.mgrid[0:view.height, 0:view.width].astype(np.float32)
    away = np.hypot((x - 108) / 108, (y - 52) / 92)
    pixels = np.asarray(view).copy()
    pixels[:, :, 3] = np.round(np.clip((1.0 - away) / 0.35, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(pixels, "RGBA")


def _rise(values, low, high):
    share = np.clip((values - low) / (high - low), 0, 1)
    return share * share * (3 - 2 * share)


def radial_chamber() -> Image.Image:
    """The Court's heart: its great ring and seal, underground, lit by a breach.

    The Court painting is cropped so that the ring hangs over the guardian's
    place on the field (canvas x 184). Its night sky becomes the roof of the
    cave, and only the light falling through the ring is left bright.
    """
    width, height, middle = 688, 384, 0.575
    court = Image.open(COURT_PAINTING).convert("RGB").crop((0, 62, 1454, 922))
    court = court.resize((width, court.height), Image.LANCZOS).resize((width, height), Image.LANCZOS)
    court = np.asarray(court).astype(float)
    roof = np.asarray(Image.open(CHAMBER_PAINTING).convert("RGB")).astype(float)
    roof = np.roll(roof, round(width * (middle - 0.5)), axis=1)      # its breach over the ring
    ys, xs = np.mgrid[0:height, 0:width]
    bright = ndimage.gaussian_filter(court @ [0.3, 0.59, 0.11], 1.0)
    cold = court[..., 2] - court[..., 0]
    air = _rise(bright, 46, 66) * _rise(cold, 14, 26) * (ys < 219)
    air = ndimage.gaussian_filter(ndimage.median_filter(air, 3), 0.6)[..., None]
    shaft = np.exp(-(((xs - middle * width) / (70 + ys * 0.28)) ** 2))
    far = court * (0.34 + 0.72 * shaft)[..., None] * [0.92, 0.94, 1.06]
    moon = _rise(-np.hypot((xs - 518) / 46, (ys - 4) / 30), -1.3, -0.6)[..., None]
    far = far * (1 - moon) + roof * 0.8 * moon
    above = 0.8 * (1 - _rise(ys, 40, 150))[..., None]
    far = far * (1 - above) + roof * 1.05 * above
    # Stone away from the shaft sits in the dark; what the candles reach does not.
    candle = _rise(-cold, 8, 40)
    shade = (0.80 + 0.30 * shaft) * (1 - candle) + 1.08 * candle
    near = court * np.where(air[..., 0] > 0.5, 1.0, shade)[..., None]
    picture = near * (1 - air) + far * air
    return Image.fromarray(np.clip(np.round(picture), 0, 255).astype(np.uint8), "RGB")


def main() -> None:
    radial_chamber().save(PLATES / "radial_chamber.png", optimize=True)
    for name, (rows, strip) in RAISE.items():
        picture = raised(Image.open(BATTLE / f"{name}.png"), rows, strip)
        if name == "unmarked_grave":
            # The Rejected drains the light out of its own fight; leave it some moon to take.
            picture = picture.point([round(255 * (v / 255) ** 0.66) for v in range(256)] * 3)
        picture.save(PLATES / f"{name}.png", optimize=True)

    environment = json.loads(ENVIRONMENT.read_text(encoding="utf-8"))
    painted = OUT / "painted"
    for name in ("steps", "roots", "drowned"):
        Image.open(COURT / f"{name}.png").convert("RGBA").save(painted / f"court_{name}.png", optimize=True)
    level_bridge().save(painted / "court_bridge.png", optimize=True)
    breach().save(painted / "court_breach.png", optimize=True)

    items = [(name, weathered(Image.open(COURT / f"{piece[0]}.png")), piece) for name, piece in PIECES.items()]
    items.append(("court_marker", marker(), ("", (64, 174), 14, [0, 0, 1, 1])))
    sheet, places = pack(items, 512)
    sheet.save(OUT / "court.png", optimize=True)
    for name, picture, (_, anchor, width, collision) in items:
        environment["assets"][name] = {
            "sheet": "res://assets/environment/court.png", "region": [*places[name], picture.width, picture.height],
            "anchor": list(anchor), "width": width, "collision": collision}
    ENVIRONMENT.write_text(json.dumps(environment, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("court.png", sheet.size)


if __name__ == "__main__":
    main()
