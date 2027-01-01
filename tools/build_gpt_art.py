"""
Crestbound Duelists: slice the project owner's GPT Image art sheet
====================================================================
The source (tools/art_sources/gpt_image_2026-12-06.png) is one composite
of every sheet the art brief asked for, each on flat magenta. This script
cuts it up, keys out the magenta, trims each object, dyes the few pieces that
are another piece in other colours, and writes:

    game/assets/ui/item_icons.png + item_icons.json   gear and supplies (48 px cells)
    game/assets/minigames/*.png                       goat sheet, yard, fence, basin, ripple, band
    game/assets/route01/eidros_stone.png              the carved Eidros stone prop

Cell sizes are 4x the 320x180 canvas size they are drawn at, so they land
pixel-for-pixel at the 1280x720 window. Deterministic; run:

    python tools/build_gpt_art.py
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from recolour import dress

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "tools/art_sources/gpt_image_2026-12-06.png"
UI = ROOT / "game/assets/ui"
MINI = ROOT / "game/assets/minigames"
PROP = ROOT / "game/assets/route01/eidros_stone.png"
ICON = 48
INSET = 5   # px trimmed from each grid cell, past the sheet's grid lines

# (x0, y0, x1, y1, columns, rows, ids in reading order); None leaves a cell empty.
SHEETS = [
    ((66, 11, 750, 292), 4, 2, ["iron_longsword", "emberbrand", "twin_daggers", "nightglass_daggers",
                                "ashwood_bow", "galecaller_bow", "oak_staff", "tidecaller_staff"]),
    ((786, 12, 1471, 293), 4, 2, ["ember_wand", "hollow_wand", "iron_mace", "stormhead_mace",
                                  "round_shield", "tower_shield", "apprentice_grimoire", "umbral_grimoire"]),
    ((66, 337, 748, 663), 4, 3, ["travellers_coat", "ridge_mail", "ashweave_robe", "shadowsilk_vest",
                                 "greymaw_fang", "wardens_sigil", "drowned_bell", "road_charm",
                                 "whetstone_token", "lamplighters_glass", None, None]),
    ((789, 337, 1471, 662), 4, 2, ["potion", "hi_potion", "clearwater", "panacea",
                                   "resonance_tonic", "smelling_salts", None, None]),
]
# Gear drawn from another piece in other colours: id -> (the piece, recolour.dress steps).
DYED = {
    "orsolo_jacket": ("ashweave_robe", [
        dict(hues=(200, 345), sats=(0.0, 1.0), values=(0.05, 1.0), new_hue=342, sat=1.9, value=1.25),
        dict(hues=(5, 55), sats=(0.45, 1.0), values=(0.30, 1.0), new_hue=43, sat=0.74, value=1.04)]),
}
GOATS = (61, 707, 361, 970)          # 4x4: rows down, up, left, right; columns idle, walk 1-3
FENCE = (611, 724, 834, 949)          # 2x2: horizontal, post, corner run, gate
YARD = (390, 730, 584, 936)
BASIN = (864, 737, 1302, 850)
RIPPLE = (891, 889, 1046, 969)
BAND = (1090, 889, 1271, 969)
STONE = (1327, 721, 1482, 959)


def hobnail(token: Image.Image) -> Image.Image:
    """A boot nail on the whetstone's own leather loop: drawn here, not on the sheet."""
    icon = Image.new("RGBA", token.size, (0, 0, 0, 0))
    loop = token.crop((22, 0, 48, 30))
    icon.alpha_composite(loop, (22, 0))
    ImageDraw.Draw(icon).polygon([(0, 14), (24, 14), (30, 24), (30, 48), (0, 48)], fill=(0, 0, 0, 0))
    big = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
    pen = ImageDraw.Draw(big)
    ink, dark, iron, pale, glint = (18, 16, 24, 255), (62, 60, 74, 255), (112, 112, 124, 255), (164, 166, 174, 255), (226, 228, 230, 255)
    # Shank first, four-sided and tapering, then the domed head over it.
    pen.polygon([(19, 20), (30, 20), (27, 38), (24, 45), (21, 38)], fill=ink)
    pen.polygon([(21, 21), (24, 21), (24, 42), (22, 37)], fill=pale)
    pen.polygon([(25, 21), (28, 21), (26, 37), (25, 41)], fill=dark)
    pen.pieslice([10, 6, 38, 34], 180, 360, fill=ink)
    pen.rectangle([10, 19, 38, 23], fill=ink)
    pen.pieslice([12, 8, 36, 32], 180, 360, fill=iron)
    pen.rectangle([12, 19, 36, 21], fill=dark)
    pen.pieslice([14, 9, 30, 27], 180, 300, fill=pale)
    pen.pieslice([17, 12, 34, 30], 180, 360, fill=iron)
    pen.rectangle([17, 11, 21, 12], fill=glint)
    pen.rectangle([15, 13, 17, 15], fill=glint)
    icon.alpha_composite(big.rotate(-38, resample=Image.NEAREST, center=(24, 24), translate=(-6, 4)))
    return icon


def keyed(image: Image.Image) -> Image.Image:
    """Magenta (and its anti-aliased fringe) to transparent; edges despilled."""
    rgb = np.asarray(image.convert("RGB")).astype(int)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    magenta = np.minimum(r, b) - g                     # high on #FF00FF and its blends
    alpha = np.clip(255 - (magenta - 40) * 255 // 90, 0, 255)
    dark_line = (r < 60) & (g < 60) & (b < 60) & (magenta > 10)
    alpha[dark_line] = 0
    spill = (alpha < 255) & (alpha > 0)
    out = rgb.copy()
    out[..., 0] = np.where(spill, np.minimum(r, g + 40), r)
    out[..., 2] = np.where(spill, np.minimum(b, g + 40), b)
    rgba = np.dstack([out, alpha]).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA")


def without_rule_fragments(image: Image.Image) -> Image.Image:
    """Drops leftover slivers of the sheet's ruled lines: opaque blobs no
    more than 7 px thick in one direction (art is never that thin and long
    on its own), and specks of a few pixels."""
    from scipy import ndimage
    pixels = np.asarray(image).copy()
    labels, count = ndimage.label(pixels[..., 3] > 24)
    areas = ndimage.sum(np.ones(labels.shape), labels, range(1, count + 1)) if count else []
    main = int(np.argmax(areas)) + 1 if count else 0
    rows, columns = labels.shape
    for index, found in enumerate(ndimage.find_objects(labels), start=1):
        height, width = found[0].stop - found[0].start, found[1].stop - found[1].start
        area = int(areas[index - 1])
        # A neighbouring cell's art spilling over the line touches this cell's edge.
        at_edge = found[0].start == 0 or found[1].start == 0 or found[0].stop == rows or found[1].stop == columns
        if index != main and (min(height, width) <= 7 or area < 12 or at_edge):
            pixels[..., 3][labels == index] = 0
    return Image.fromarray(pixels, "RGBA")


def trimmed(image: Image.Image) -> Image.Image:
    image = without_rule_fragments(image)
    alpha = np.asarray(image)[..., 3]
    ys, xs = np.nonzero(alpha > 24)
    if len(xs) == 0:
        raise SystemExit("empty cell in the art sheet")
    return image.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))


def fit(image: Image.Image, width: int, height: int, fill: float = 0.92, anchor: str = "center") -> Image.Image:
    """Scale into width x height keeping aspect, with hard alpha edges."""
    scale = min(width * fill / image.width, height * fill / image.height)
    size = (max(1, round(image.width * scale)), max(1, round(image.height * scale)))
    small = image.resize(size, Image.LANCZOS)
    pixels = np.asarray(small).copy()
    pixels[..., 3] = np.where(pixels[..., 3] > 110, 255, 0)
    small = Image.fromarray(pixels, "RGBA")
    cell = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    x = (width - size[0]) // 2
    y = (height - size[1]) // 2 if anchor == "center" else height - size[1]
    cell.alpha_composite(small, (x, y))
    return cell


def cleared_grid(source: Image.Image, sheets) -> Image.Image:
    """Paints each sheet's ruled grid and border lines magenta. Only rows
    and columns within a few pixels of a cell boundary are considered, and
    only when they are almost entirely non-magenta (a line, not art)."""
    rgb = np.asarray(source).copy()
    for (x0, y0, x1, y1), columns, rows in sheets:
        ys = {round(y0 + (y1 - y0) * i / rows) + d for i in range(rows + 1) for d in range(-4, 5)}
        xs = {round(x0 + (x1 - x0) * i / columns) + d for i in range(columns + 1) for d in range(-4, 5)}
        for y in ys:
            row = rgb[y, x0:x1].astype(int)
            magenta = (np.minimum(row[:, 0], row[:, 2]) - row[:, 1]) > 90
            if magenta.mean() < 0.5:
                rgb[y, x0:x1][(~magenta) & (row.sum(axis=1) < 360)] = (255, 0, 255)
        for x in xs:
            col = rgb[y0:y1, x].astype(int)
            magenta = (np.minimum(col[:, 0], col[:, 2]) - col[:, 1]) > 90
            if magenta.mean() < 0.5:
                rgb[y0:y1, x][(~magenta) & (col.sum(axis=1) < 360)] = (255, 0, 255)
    return Image.fromarray(rgb)


def cells(source: Image.Image, box, columns: int, rows: int):
    x0, y0, x1, y1 = box
    w, h = (x1 - x0) / columns, (y1 - y0) / rows
    for row in range(rows):
        for column in range(columns):
            left, top = int(x0 + column * w) + INSET, int(y0 + row * h) + INSET
            yield source.crop((left, top, int(x0 + (column + 1) * w) - INSET, int(y0 + (row + 1) * h) - INSET))


def main() -> None:
    source = Image.open(SOURCE).convert("RGB")
    source = cleared_grid(source, [(box, c, r) for box, c, r, _ in SHEETS] + [(GOATS, 4, 4), (FENCE, 2, 2)])
    # ── Icons ──
    drawn: dict[str, Image.Image] = {}
    for box, columns, rows, ids in SHEETS:
        for icon_id, crop in zip(ids, cells(source, box, columns, rows)):
            if icon_id:
                drawn[icon_id] = trimmed(keyed(crop))
    drawn |= {icon_id: dress(drawn[base], steps) for icon_id, (base, steps) in DYED.items()}
    icons = {icon_id: fit(image, ICON, ICON) for icon_id, image in drawn.items()}
    icons["lucky_hobnail"] = hobnail(icons["whetstone_token"])
    columns = 8
    atlas = Image.new("RGBA", (columns * ICON, -(-len(icons) // columns) * ICON), (0, 0, 0, 0))
    manifest = {"icon_size": ICON, "columns": columns, "atlas": "item_icons.png", "icons": {}}
    for index, (icon_id, image) in enumerate(icons.items()):
        cell = [index % columns, index // columns]
        atlas.alpha_composite(image, (cell[0] * ICON, cell[1] * ICON))
        manifest["icons"][icon_id] = cell
    UI.mkdir(parents=True, exist_ok=True)
    atlas.save(UI / "item_icons.png")
    (UI / "item_icons.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    # ── Mini-games ──
    MINI.mkdir(parents=True, exist_ok=True)
    goat = Image.new("RGBA", (4 * 64, 4 * 64), (0, 0, 0, 0))
    frames = [trimmed(keyed(crop)) for crop in cells(source, GOATS, 4, 4)]
    # One scale for every frame, so the goat does not grow and shrink as it walks.
    side = max(max(f.width, f.height) for f in frames)
    for index, frame in enumerate(frames):
        padded = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        padded.alpha_composite(frame, ((side - frame.width) // 2, side - frame.height))
        goat.alpha_composite(fit(padded, 64, 64, 0.9, "bottom"), ((index % 4) * 64, (index // 4) * 64))
    goat.save(MINI / "goat.png")
    fence = Image.new("RGBA", (4 * 64, 64), (0, 0, 0, 0))
    for index, crop in enumerate(cells(source, FENCE, 2, 2)):
        fence.alpha_composite(fit(trimmed(keyed(crop)), 64, 64, 1.0, "bottom"), (index * 64, 0))
    fence.save(MINI / "pen_fence.png")
    yard = trimmed(keyed(source.crop(YARD)))
    inner = yard.crop((8, 8, yard.width - 8, yard.height - 8)).convert("RGB")
    inner.resize((64, 64), Image.LANCZOS).save(MINI / "yard_tile.png")
    fit(trimmed(keyed(source.crop(BASIN))), 864, 160, 1.0).save(MINI / "spring_basin.png")
    fit(trimmed(keyed(source.crop(RIPPLE))), 48, 96, 1.0).save(MINI / "ripple_marker.png")
    fit(trimmed(keyed(source.crop(BAND))), 96, 48, 1.0).save(MINI / "gold_band.png")
    # ── The carved stone (painted-prop scale, drawn ~14 px wide in the world) ──
    stone = trimmed(keyed(source.crop(STONE)))
    fit(stone, 128, round(128 * stone.height / stone.width), 1.0, "bottom").save(PROP)
    print(f"{len(icons)} icons, mini-game sheets, eidros_stone")


if __name__ == "__main__":
    main()
