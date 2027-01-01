"""Paint the small map of every location for the HUD and the pause menu.

Each map is the place itself seen small: its ground from the tile rows, with
the same painted buildings, trees and furniture the world uses stood on it,
brightened and outlined so they still read a few pixels high. Anything that
comes and goes with the story (`show_if`) is left off; people, doors and
objectives are drawn live by the game on top (scripts/ui/menu/quest_map.gd).

    python tools/build_maps.py            # game/assets/ui/maps/<location>.png
"""
from __future__ import annotations

import json
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
OUT = GAME / "assets/ui/maps"
PAINTED = GAME / "assets/environment/painted"
TILE = 12          # map pixels per world tile
WORLD_TILE = 16    # world pixels per tile

# The colour each ground reads as, and the painting that gives it its grain.
GROUND = {
    "grass": ((88, 122, 66), "grass"), "tall": ((66, 104, 52), "tall_grass"),
    "dirt": ((196, 158, 108), "dirt"), "cobble": ((158, 152, 146), "cobble"),
    "paving": ((196, 184, 164), "paving"), "water": ((58, 122, 158), "water"), "deep": ((30, 62, 92), "water"),
    "wood": ((48, 76, 54), "grass"), "floor": ((150, 102, 64), "wood_floor"),
    "stone": ((98, 112, 128), "paving"), "wall": ((58, 52, 58), None), "flowers": ((104, 134, 74), "grass"),
}
INK = (18, 24, 30)
STEP = 8           # how far apart the finished map's shades are
# Which ground lies over which, and whether its edge is inked.
ORDER = ["grass", "flowers", "tall", "cobble", "paving", "dirt", "floor", "stone", "water", "deep", "wood", "wall"]


@lru_cache
def painting(name: str) -> Image.Image:
    return Image.open(PAINTED / f"{name}.png").convert("RGB")


@lru_cache
def sheet(path: str) -> Image.Image:
    return Image.open(GAME / path.removeprefix("res://")).convert("RGBA")


def grounds(place: dict) -> list[list[str]]:
    """The ground under every tile, by name."""
    path = place.get("painted", {}).get("path_material", "cobble")
    stone = str(place["id"]).startswith("court_")
    inside = bool(place.get("interior"))
    key = {".": "grass", "g": "tall", "f": "flowers", "r": "grass", "|": "dirt", ",": "dirt", "=": "dirt",
           ":": path, "^": path, "%": path, "~": "water", "#": "wood", "w": "floor", "_": ""}
    if inside:
        key |= {"#": "wall", ":": "floor"}
        if place["painted_interior"]["style"] == "civic":
            key |= {"w": "paving", ":": "paving"}
    if stone:
        key |= {"w": "stone", ":": "stone", "~": "deep"}
    return [[key[symbol] for symbol in row] for row in place["rows"]]


def texture(name: str, size: tuple[int, int]) -> np.ndarray:
    """A ground's colour with a little of its painting's light and dark in it."""
    colour, grain = GROUND[name]
    flat = np.full((size[1], size[0], 3), colour, np.float32)
    if grain is None:
        return flat
    source = painting(grain)
    small = source.resize((source.width * TILE // 48, source.height * TILE // 48), Image.LANCZOS).convert("L")
    light = np.asarray(small, np.float32)
    light = (light - light.mean()) / max(6.0, light.std())
    tiled = np.tile(light, (size[1] // light.shape[0] + 1, size[0] // light.shape[1] + 1))[: size[1], : size[0]]
    return flat * (1.0 + np.clip(tiled, -2, 2)[..., None] * 0.055)


def soft_mask(cells: np.ndarray) -> np.ndarray:
    """Tiles to pixels, with the corners worn round."""
    big = Image.fromarray((cells * 255).astype(np.uint8)).resize((cells.shape[1] * TILE, cells.shape[0] * TILE), Image.NEAREST)
    worn = np.asarray(big.filter(ImageFilter.GaussianBlur(TILE * 0.34)), np.float32) / 255.0
    return np.clip((worn - 0.5) * 5.0 + 0.5, 0.0, 1.0)


def prop_image(item: dict, assets: dict) -> tuple[Image.Image, int, int]:
    """A prop's own painting at map size, and where its top left corner goes."""
    data = assets[item["asset"]]
    x, y, w, h = data["region"]
    scale = data["width"] / w * TILE / WORLD_TILE
    art = sheet(data["sheet"]).crop((x, y, x + w, y + h))
    anchor_x = data["anchor"][0]
    if data.get("flip_h"):
        art = art.transpose(Image.FLIP_LEFT_RIGHT)
    if "roof" in data:
        # The same trick as roof_variant.gdshader: turn the roof's hue.
        hue, sat, val = art.convert("RGB").convert("HSV").split()
        turned = Image.merge("HSV", (hue.point(lambda v, by=data["roof"].get("hue_shift", 0): int(v + by * 255) % 256), sat, val)).convert("RGB")
        r, g, b = (np.asarray(c, np.int16) for c in art.convert("RGB").split())
        cool = Image.fromarray((((g - r) > 4) & ((b - r) > 4)).astype(np.uint8) * 255)
        alpha = art.getchannel("A")
        art = Image.composite(turned, art.convert("RGB"), cool).convert("RGBA")
        art.putalpha(alpha)
    size = (max(1, round(w * scale)), max(1, round(h * scale)))
    # Across, then down: left to itself, which comes first depends on the version of Pillow.
    small = art.convert("RGBa").resize((size[0], h), Image.LANCZOS).resize(size, Image.LANCZOS).convert("RGBA")
    left = (item["tile"][0] + 0.5) * TILE - anchor_x * scale
    top = (item["tile"][1] + 0.5) * TILE - data["anchor"][1] * scale
    return small, round(left), round(top)


def stand(canvas: Image.Image, art: Image.Image, left: int, top: int) -> None:
    """Brighten one prop, ink round it, and stand it on its shadow."""
    alpha = art.getchannel("A")
    colour = ImageEnhance.Color(ImageEnhance.Brightness(art.convert("RGB")).enhance(1.55)).enhance(1.15)
    pad = 3
    solid = Image.new("L", (art.width + pad * 2, art.height + pad * 2))
    solid.paste(alpha, (pad, pad))
    shadow = ImageChops.offset(solid, 2, 1).filter(ImageFilter.GaussianBlur(1.3)).point(lambda v: int(v * 0.5))
    outline = solid.filter(ImageFilter.MaxFilter(3)).point(lambda v: int(v * 0.8))
    at = (left - pad, top - pad)
    for mask in (shadow, outline):
        layer = Image.new("RGBA", solid.size, INK + (0,))
        layer.putalpha(mask)
        canvas.alpha_composite(layer, (max(0, at[0]), max(0, at[1])), (max(0, -at[0]), max(0, -at[1])))
    body = colour.convert("RGBA")
    body.putalpha(alpha)
    canvas.alpha_composite(body, (max(0, left), max(0, top)), (max(0, -left), max(0, -top)))


def paint(place: dict, assets: dict) -> Image.Image:
    cells = grounds(place)
    rows, columns = len(cells), len(cells[0])
    size = (columns * TILE, rows * TILE)
    names = np.array(cells)
    picture = texture("floor" if place.get("interior") else "grass", size)
    for name in ORDER:
        if name == "grass" or not (names == name).any():
            continue
        mask = soft_mask(names == name)
        edge = np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.1)), np.float32) / 255.0
        rim = np.clip(1.0 - np.abs(edge - 0.5) * 2.0, 0.0, 1.0)[..., None]
        picture = picture * (1 - mask[..., None]) + texture(name, size) * mask[..., None]
        if name not in ("flowers", "tall"):
            picture = picture * (1 - rim * 0.42) + np.array(INK, np.float32) * rim * 0.42
        if name in ("water", "deep"):
            shore = np.clip((mask - np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)), np.float32) / 255.0), 0, 1)[..., None]
            picture += shore * np.array((70, 90, 92), np.float32)
    rng = np.random.default_rng(7)
    for y, x in np.argwhere(names == "flowers"):
        for _ in range(3):
            px, py = (int(v) for v in rng.integers(1, TILE - 1, 2))
            picture[y * TILE + py, x * TILE + px] = [(232, 214, 130), (224, 150, 170), (236, 236, 226)][int(rng.integers(3))]
    canvas = Image.fromarray(np.clip(picture, 0, 255).astype(np.uint8)).convert("RGBA")
    for symbol, across in (("=", False), ("^", False)):
        for y, row in enumerate(place["rows"]):   # planks and steps
            for x, found in enumerate(row):
                if found == symbol:
                    for step in range(0, TILE, 3):
                        canvas.paste(INK + (255,) if symbol == "=" else (122, 112, 100, 255), (x * TILE, y * TILE + step, (x + 1) * TILE, y * TILE + step + 1))
    if not place.get("interior"):
        # The edge of the wood is a canopy, not a flat block.
        kinds = [item["asset"] for item in place["props"] if item["asset"] in ("tree", "route_oak")]
        tree, _, _ = prop_image({"asset": max(sorted(set(kinds)) or ["tree"], key=kinds.count), "tile": [0, 0]}, assets)
        crown = tree.crop((0, 0, tree.width, int(tree.height * 0.72)))
        for y, x in np.argwhere(names == "wood"):
            if (x + y * 2) % 3 == 0:
                jitter = int((x * 7 + y * 13) % 5) - 2
                stand(canvas, crown, x * TILE + TILE // 2 - crown.width // 2 + jitter, y * TILE + TILE // 2 - crown.height // 2)
    props = [item for item in place.get("props", []) if not item.get("show_if")]
    props.sort(key=lambda item: (assets[item["asset"]].get("layer", 0) >= 0 and item["asset"] != "bridge", item["tile"][1], item["tile"][0]))
    for item in props:
        if int(assets[item["asset"]].get("layer", 0)) <= 0:   # bunting and washing hang over the streets
            stand(canvas, *prop_image(item, assets))
    void = Image.fromarray(((names == "") * 255).astype(np.uint8)).resize(size, Image.NEAREST)
    canvas.putalpha(ImageChops.subtract(canvas.getchannel("A"), void))
    # Fewer, flatter colours. Pillow's own quantize picks them differently from
    # one version to the next, and this picture has to rebuild the same anywhere.
    flat = canvas.convert("RGB").point(lambda v: min(255, (v + STEP // 2) // STEP * STEP)).convert("RGBA")
    flat.putalpha(canvas.getchannel("A").point(lambda v: 255 if v > 127 else 0))
    return flat


def main() -> None:
    places = json.loads((GAME / "world/locations.json").read_text(encoding="utf-8"))["locations"]
    assets = json.loads((GAME / "assets/environment/environment.json").read_text(encoding="utf-8"))["assets"]
    OUT.mkdir(parents=True, exist_ok=True)
    for name, place in places.items():
        paint(place, assets).save(OUT / f"{name}.png", optimize=True)


if __name__ == "__main__":
    main()
