"""Cut the Civara art into the sheets the game loads.

tools/painted_sources/civara/ holds the chosen PixelLab pictures, unedited.
From them, with fixed seeds, this writes:

* game/assets/environment/civara.png      fronts, stalls and fittings
* game/assets/environment/festival.png    bunting and washing lines (these
                                          sway, so each has room around it)
* game/assets/environment/painted/paving.png     cut-stone city paving
* game/assets/environment/trial_ring.png         the sanded ring
* game/assets/cinematics/chapter_two/view_city.png   the city from the window
* game/assets/story/view_arena.png               the arena from its stands
* the matching entries in environment.json, so a region can never drift
  from the sheet it was cut for

    python tools/build_city_art.py
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from build_painted_terrain import _gaussian, _value_noise
from recolour import repaint, to_hsv

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "tools/painted_sources/civara"
OUT = ROOT / "game/assets/environment"
ENVIRONMENT = OUT / "environment.json"
VIEWS = {"view_city": ROOT / "game/assets/cinematics/chapter_two/view_city.png",
         "view_arena": ROOT / "game/assets/story/view_arena.png"}
PAD = 6                 # clear space round every piece, so mipmaps never bleed
PER_PIXEL = 0.30        # game pixels to one drawn pixel, for most of the city


# --- cutting -------------------------------------------------------------

def source(name: str, box: tuple) -> Image.Image:
    return Image.open(SOURCES / f"{name}.png").convert("RGBA").crop(box)


def cut_out(image: Image.Image, outline: list) -> Image.Image:
    """Only what lies inside a hand-drawn outline."""
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).polygon(outline, fill=255)
    rgba = np.asarray(image).copy()
    rgba[:, :, 3] = np.minimum(rgba[:, :, 3], np.asarray(mask))
    return Image.fromarray(rgba, "RGBA")


def behind_arches(image: Image.Image) -> Image.Image:
    """The arena's open arches look on to its far wall, not on to whatever
    ground the building happens to stand on."""
    alpha = np.asarray(image)[:, :, 3]
    outside = Image.fromarray(np.where(alpha < 128, 0, 255).astype(np.uint8)).convert("L")
    framed = Image.new("L", (outside.width + 2, outside.height + 2), 0)
    framed.paste(outside, (1, 1))
    ImageDraw.floodfill(framed, (0, 0), 128)
    holes = (np.asarray(framed)[1:-1, 1:-1] == 0)
    rgba = np.asarray(image).astype(np.float64).copy()
    height = np.linspace(0, 1, image.height)[:, None]
    for c, (top, foot) in enumerate(((88, 46), (84, 42), (104, 58))):
        rgba[:, :, c] = np.where(holes, top + (foot - top) * np.clip(height * 3.2, 0, 1), rgba[:, :, c])
    rgba[:, :, 3] = np.where(holes, 255, rgba[:, :, 3])
    return Image.fromarray(np.round(rgba).astype(np.uint8), "RGBA")


def balustrade(bays: int) -> Image.Image:
    """The Accord Hall's roof rail brought down to the street: one drawn bay,
    repeated between posts, with the slate behind it turned to shade."""
    strip = source("accord", (54, 160, 158, 191))
    bay, post = strip.crop((0, 0, 46, 31)), strip.crop((0, 0, 10, 31))
    rail = Image.new("RGBA", (46 * bays + 10, 31))
    for i in range(bays):
        rail.paste(bay, (46 * i, 0))
    rail.paste(post, (46 * bays, 0))
    rgba = np.asarray(rail).astype(np.float64)
    hsv = to_hsv(rgba[:, :, :3] / 255)
    slate = (hsv[:, :, 0] > 195) & (hsv[:, :, 0] < 275) & (hsv[:, :, 1] > 0.15)
    glow = (hsv[:, :, 1] > 0.55) & (hsv[:, :, 2] > 0.5)
    rgba[slate | glow, :3] = rgba[slate | glow, :3].mean(axis=1, keepdims=True) * np.array([0.42, 0.38, 0.40])
    return Image.fromarray(np.clip(np.round(rgba), 0, 255).astype(np.uint8), "RGBA")


def standard(cloth: Image.Image) -> Image.Image:
    """An Avelan banner from the Hall's front, hung on a pole of its own."""
    w, h = cloth.size
    out = Image.new("RGBA", (w + 16, h + 44))
    draw = ImageDraw.Draw(out)
    dark, iron, light = (22, 20, 34, 255), (58, 62, 82, 255), (104, 112, 134, 255)
    x = 4
    draw.rectangle((x - 1, 6, x + 4, h + 40), fill=dark)
    draw.rectangle((x, 6, x + 3, h + 39), fill=iron)
    draw.line((x + 1, 7, x + 1, h + 38), fill=light)
    draw.polygon([(x - 2, 7), (x + 1, 0), (x + 2, 0), (x + 5, 7)], fill=(196, 158, 86, 255), outline=dark)
    draw.rectangle((x - 3, h + 36, x + 6, h + 43), fill=dark)
    draw.rectangle((x - 2, h + 37, x + 5, h + 42), fill=(118, 112, 106, 255))
    draw.line((x - 2, h + 37, x + 5, h + 37), fill=(166, 158, 146, 255))
    out.alpha_composite(cloth, (x + 4, 9))
    return out


# --- drawn here ----------------------------------------------------------

DARK = (24, 20, 32)


def _rope(width: int, sag: float, top: int) -> np.ndarray:
    x = np.arange(width)
    return top + sag * 4 * (x / (width - 1)) * (1 - x / (width - 1))


def bunting(width: int = 450, sag: float = 26, pennant: int = 26) -> Image.Image:
    """A string of festival pennants. Drawn to the same pixel as the stalls."""
    image = Image.new("RGBA", (width + 24, 96))
    draw = ImageDraw.Draw(image)
    line = _rope(width, sag, 8)
    colours = [(44, 62, 122), (212, 172, 84), (222, 208, 182), (168, 58, 62)]
    count = width // (pennant + 4)
    step = width / count
    for i in range(count):
        a, b = int(i * step + 3), int((i + 1) * step - 2)
        ya, yb = line[a], line[b]
        tip = ((a + b) / 2 + 1, (ya + yb) / 2 + pennant + 5)
        colour = np.array(colours[i % 4], dtype=float)
        left, right = (a + 12, ya), (b + 12, yb)
        point = (tip[0] + 12, tip[1])
        middle = ((a + b) / 2 + 12, (ya + yb) / 2)
        draw.polygon([left, right, point], fill=DARK + (255,))
        inner = [(left[0] + 2, left[1] + 1), (right[0] - 2, right[1] + 1), (point[0], point[1] - 4)]
        draw.polygon(inner, fill=tuple(int(v) for v in colour) + (255,))
        draw.polygon([(middle[0], middle[1] + 1), inner[1], inner[2]], fill=tuple(int(v * 0.74) for v in colour) + (255,))
        draw.line([inner[0], inner[1]], fill=tuple(int(min(255, v * 1.22 + 14)) for v in colour) + (255,), width=2)
    for x in range(width):
        y = int(round(line[x]))
        draw.rectangle((x + 12, y - 1, x + 12, y + 1), fill=DARK + (255,))
        draw.point((x + 12, y - 1), fill=(150, 124, 84, 255))
    return image


GARMENTS = {        # box in lodge.png, and the cloth's outline within it
    "towel": ((109, 286, 137, 334), [(1, 1), (26, 1), (26, 43), (24, 47), (1, 46)]),
    "red": ((141, 286, 162, 319), [(1, 1), (19, 1), (19, 28), (17, 31), (1, 32)]),
    "shirt": ((163, 286, 188, 315), [(2, 1), (21, 1), (24, 18), (20, 27), (5, 28), (2, 18), (1, 12)]),
    "amber": ((269, 286, 294, 324), [(1, 1), (23, 1), (23, 32), (13, 30), (8, 35), (2, 35), (3, 20)]),
}


def washing(order: list, width: int = 300, sag: float = 13) -> Image.Image:
    """The Lodge's balcony laundry on a line of its own."""
    image = Image.new("RGBA", (width + 24, 88))
    line = _rope(width, sag, 8)
    x = 26
    for name in order:
        box, outline = GARMENTS[name.split("+")[0]]
        cloth = cut_out(source("lodge", box), outline)
        if name.endswith("+blue"):
            cloth = repaint(cloth, (0, 359), (0.05, 1.0), (0.22, 1.0), 212, 1.05, 0.95)
        image.alpha_composite(cloth, (x, int(line[min(width - 1, x)]) - 1))
        x += cloth.width + (width - 40 - sum(GARMENTS[n.split('+')[0]][0][2] - GARMENTS[n.split('+')[0]][0][0] for n in order)) // max(1, len(order) - 1)
    draw = ImageDraw.Draw(image)
    for i in range(width):
        y = int(round(line[i]))
        draw.rectangle((i + 12, y - 1, i + 12, y + 1), fill=DARK + (255,))
        draw.point((i + 12, y - 1), fill=(186, 170, 140, 255))
    return image


def paving(size: int = 512, cell: int = 32, seed: int = 23) -> np.ndarray:
    """Cut paving for the capital: squared slabs of several sizes fitted
    together, in the warm stone the Halls are built of. Wraps both ways."""
    rng = np.random.RandomState(seed)
    n = size // cell
    owner = -np.ones((n, n), dtype=int)
    slabs = []
    shapes = [(3, 2), (2, 2), (2, 2), (2, 3), (2, 1), (1, 2), (1, 1)]
    for cy in range(n):
        for cx in range(n):
            if owner[cy, cx] >= 0:
                continue
            for k in rng.permutation(len(shapes)):
                w, h = shapes[k]
                spots = [((cy + j) % n, (cx + i) % n) for j in range(h) for i in range(w)]
                if all(owner[s] < 0 for s in spots):
                    for s in spots:
                        owner[s] = len(slabs)
                    slabs.append((cx * cell, cy * cell, w * cell, h * cell))
                    break
    grain = [_value_noise(size, c, rng) for c in (16, 64, 128)]
    wear = grain[0] * 0.5 + grain[1] * 0.32 + grain[2] * 0.18
    wobble_x, wobble_y = _value_noise(size, 64, rng) - 0.5, _value_noise(size, 64, rng) - 0.5
    out = np.zeros((size, size, 3)) + np.array([74.0, 68.0, 64.0])           # the joints
    out *= (0.86 + 0.28 * grain[1])[:, :, None]
    tones = np.array([[151, 142, 126], [143, 135, 121], [158, 148, 130], [137, 131, 121], [148, 137, 119]], dtype=float)
    ys, xs = np.mgrid[0:size, 0:size]
    for x0, y0, w, h in slabs:
        # Distance to the slab's edge, measured round the wrap and shaken a
        # little, so no two edges are ruled with the same line.
        lx = (xs - x0) % size + wobble_x * 3.4
        ly = (ys - y0) % size + wobble_y * 3.4
        inside = (lx > -4) & (lx < w + 4) & (ly > -4) & (ly < h + 4)
        corner = 5.0
        dx = np.maximum(corner - np.minimum(lx, w - lx), 0)
        dy = np.maximum(corner - np.minimum(ly, h - ly), 0)
        edge = np.where((dx > 0) & (dy > 0), corner - np.hypot(dx, dy), np.minimum(np.minimum(lx, w - lx), np.minimum(ly, h - ly)))
        stone = inside & (edge > 1.6)
        base = tones[rng.randint(len(tones))] * rng.uniform(0.93, 1.06)
        # Four flat shades, as the rest of the ground is painted.
        shade = 0.90 + 0.05 * np.digitize(wear, [0.36, 0.50, 0.64])
        shade = np.where(np.minimum(lx, ly) < 4.2, shade * 1.13, shade)
        shade = np.where(np.minimum(w - lx, h - ly) < 4.4, shade * 0.80, shade)
        colour = base[None, None, :] * shade[:, :, None]
        out[stone] = colour[stone]
        # A few slabs are cracked or chipped.
        if rng.rand() < 0.34 and min(w, h) > cell:
            px, py = rng.uniform(0.2, 0.8) * w, 4.0
            angle = rng.uniform(1.1, 2.0)
            for _ in range(int(rng.uniform(0.4, 0.95) * h)):
                qx, qy = int(x0 + px) % size, int(y0 + py) % size
                if 5 < px < w - 5 and 5 < py < h - 5:
                    out[qy, qx] *= 0.60
                    out[(qy + 1) % size, (qx + 1) % size] *= 1.08
                px += np.cos(angle)
                py += np.sin(angle)
                angle += rng.uniform(-0.42, 0.42)
    return np.clip(np.round(out), 0, 255).astype(np.uint8)


def trial_ring(width: int = 640, height: int = 400) -> Image.Image:
    """The yard's ring: raked sand inside a low kerb of set stones."""
    rng = np.random.RandomState(31)
    sand = np.asarray(Image.open(OUT / "painted/dirt.png").convert("RGB")).astype(np.float64)
    sand = np.tile(sand, (2, 2, 1))[:height, :width]
    pale = np.array([198.0, 172.0, 128.0])
    sand = pale + (sand - sand.mean(axis=(0, 1))) * 0.62
    ys, xs = np.mgrid[0:height, 0:width]
    u, v = (xs - width / 2) / (width / 2 - 4), (ys - height / 2) / (height / 2 - 4)
    radius = (np.abs(u) ** 2.5 + np.abs(v) ** 2.5) ** (1 / 2.5)
    angle = np.arctan2(v, u)
    noise = _value_noise(1024, 32, rng)[:height, :width]
    # Raked in arcs, scuffed bare where people actually stand.
    rake = np.sin(radius * 96 + noise * 5)
    scuffed = _gaussian(_value_noise(1024, 12, rng)[:height, :width], 3) + np.exp(-((u * 1.7) ** 2 + (v * 2.1) ** 2) * 2.2) * 0.55
    sand *= (1 + np.where(scuffed < 0.62, rake * 0.045, 0) - np.clip(scuffed - 0.62, 0, 0.4) * 0.34)[:, :, None]
    sand *= (1.0 - 0.26 * np.clip((radius - 0.74) / 0.16, 0, 1))[:, :, None]
    rgba = np.dstack([sand, np.where(radius < 0.90, 255.0, 0.0)])
    # The kerb: stones laid along the edge, each its own shade.
    count = 58
    turn = (angle + np.pi) / (2 * np.pi) * count + 0.12 * np.sin(angle * 9)
    index = np.floor(turn).astype(int) % count
    tone = rng.uniform(0.84, 1.10, count)[index]
    along = turn - np.floor(turn)
    across = (radius - 0.895) / 0.085
    kerb = (across > 0) & (across < 1)
    joint = (along < 0.06) | (along > 0.95)
    stone = np.array([160.0, 150.0, 132.0])[None, None, :] * tone[:, :, None]
    lit = np.where(across < 0.26, 0.74 + 0.30 * (v < 0), np.where(across > 0.80, 0.66 + 0.26 * (v < 0), 1.0))
    stone = stone * lit[:, :, None] * (0.93 + 0.12 * noise)[:, :, None]
    stone[joint] = (62, 56, 54)
    rgba[kerb, :3] = stone[kerb]
    rgba[kerb, 3] = 255
    rim = (across >= 1) & (across < 1.18)
    rgba[rim, :3] = DARK
    rgba[rim, 3] = np.clip(1.18 - across[rim], 0, 0.18) / 0.18 * 130
    seam = (across > -0.12) & (across <= 0)
    rgba[seam, :3] *= 0.55
    return Image.fromarray(np.clip(np.round(rgba), 0, 255).astype(np.uint8), "RGBA")


# --- the sheet -----------------------------------------------------------

# The lit panes of the timbered house, which keep their glow in any colour.
HOUSE_WINDOWS = ((100, 82, 125, 109), (88, 146, 136, 196), (60, 250, 92, 300), (134, 250, 167, 300),
                 (54, 376, 110, 420), (134, 364, 180, 452))


def pieces() -> list:
    """(name, picture, entry). Anchors and widths are in the picture's own
    pixels and in game pixels, as environment.json wants them."""
    ochre = source("houses", (22, 23, 249, 489))
    rose = source("houses", (278, 36, 492, 489))
    plaster = dict(hues=(13, 42), sats=(0.47, 0.80), values=(0.34, 0.92), keep=HOUSE_WINDOWS)
    awning = dict(hues=(338, 14), sats=(0.40, 1.0), values=(0.28, 1.0), only=((24, 338, 130, 384),))
    paint = dict(hues=(338, 20), sats=(0.17, 0.60), values=(0.26, 0.95))
    chalk = repaint(repaint(ochre, new_hue=40, sat=0.34, value=1.12, **plaster), new_hue=212, sat=0.86, value=0.92, **awning)
    dusk = repaint(repaint(ochre, new_hue=206, sat=0.42, value=0.98, **plaster), new_hue=150, sat=0.62, value=0.86, **awning)
    front = PER_PIXEL
    house_o = dict(anchor=[196, 451], collision=[-3, -7, 4, 8])
    house_r = dict(anchor=[131, 438], collision=[-2, -7, 4, 8])
    banner = cut_out(source("accord", (191, 194, 218, 298)), [(2, 3), (25, 3), (25, 92), (13, 102), (2, 92)])
    barrels = cut_out(source("accord", (41, 462, 84, 505)),
                      [(4, 11), (3, 13), (1, 15), (1, 31), (3, 33), (4, 38), (6, 40), (9, 41), (16, 41), (20, 40), (23, 37), (24, 35),
                       (26, 36), (34, 37), (38, 36), (39, 32), (41, 31), (41, 20), (40, 15), (38, 10), (34, 9), (26, 9), (24, 11), (19, 11), (9, 11)])
    # The townhouse's own front door, for rooms that lead on to other rooms.
    door = cut_out(source("houses", (381, 385, 443, 482)),
                   [(4, 1), (56, 1), (56, 87), (60, 88), (60, 95), (0, 95), (0, 88), (4, 87)])
    return [
        ("accord_hall", source("accord", (4, 4, 507, 503)), dict(anchor=[251, 482], width=503 * 0.29, collision=[-4, -7, 9, 8])),
        ("classification_hall", source("classhall", (4, 10, 507, 503)),
         dict(anchor=[252, 476], width=503 * 0.26, collision=[-4, -6, 9, 7])),
        ("crown_arena", behind_arches(source("arena", (4, 12, 507, 503))), dict(anchor=[250, 474], width=503 * 0.29, collision=[-4, -7, 9, 8])),
        ("candidates_lodge", source("lodge", (41, 11, 494, 498)), dict(anchor=[230, 470], width=453 * 0.29, collision=[-4, -7, 8, 8])),
        ("house_ochre", ochre, dict(house_o, width=227 * front)),
        ("house_chalk", chalk, dict(house_o, width=227 * front)),
        ("house_dusk", dusk, dict(house_o, width=227 * front)),
        ("house_rose", rose, dict(house_r, width=214 * front)),
        ("house_cream", repaint(rose, new_hue=43, sat=0.92, value=1.06, **paint), dict(house_r, width=214 * front)),
        ("house_sage", repaint(rose, new_hue=104, sat=0.50, value=0.94, **paint), dict(house_r, width=214 * front)),
        ("house_sky", repaint(rose, new_hue=205, sat=0.62, value=0.98, **paint), dict(house_r, width=214 * front)),
        ("stall_badges", source("festival", (26, 45, 240, 218)), dict(anchor=[107, 158], width=214 * 0.27, collision=[-2, -1, 4, 2])),
        ("stall_crimson", repaint(source("festival", (26, 45, 240, 218)), (195, 245), (0.30, 1.0), (0.2, 0.9), 354, 0.95, 1.12,
                                  only=((0, 0, 214, 72),)), dict(anchor=[107, 158], width=214 * 0.27, collision=[-2, -1, 4, 2])),
        ("stall_green", repaint(source("festival", (26, 45, 240, 218)), (195, 245), (0.30, 1.0), (0.2, 0.9), 146, 0.68, 0.94,
                                only=((0, 0, 214, 72),)), dict(anchor=[107, 158], width=214 * 0.27, collision=[-2, -1, 4, 2])),
        ("odds_board", source("festival", (304, 37, 470, 206)), dict(anchor=[83, 156], width=166 * 0.27, collision=[-1, 0, 3, 1])),
        ("fountain", source("festival", (38, 294, 226, 470)), dict(anchor=[94, 142], width=188 * 0.40, collision=[-2, -2, 5, 4])),
        ("crest_lamp", source("festival", (326, 278, 432, 467)), dict(anchor=[56, 176], width=106 * 0.24, collision=[0, 0, 1, 1])),
        ("weapon_rack", source("trial", (32, 25, 235, 228)), dict(anchor=[101, 186], width=203 * 0.17, collision=[-1, 0, 3, 1])),
        ("training_dummy", source("trial", (335, 33, 439, 236)), dict(anchor=[52, 190], width=104 * 0.155, collision=[0, 0, 1, 1])),
        ("crest_case", source("trial", (31, 325, 231, 469)), dict(anchor=[100, 112], width=200 * 0.24, collision=[-1, -1, 3, 2])),
        ("reception", source("trial", (281, 318, 486, 470)), dict(anchor=[102, 118], width=205 * 0.30, collision=[-2, -1, 4, 2])),
        ("balustrade", balustrade(3), dict(anchor=[74, 25], width=148 * 0.32, collision=[-1, 0, 3, 1])),
        ("standard", standard(banner), dict(anchor=[6, 140], width=43 * 0.34, collision=[0, 0, 1, 1])),
        ("barrels", barrels, dict(anchor=[21, 34], width=43 * 0.38, collision=[0, 0, 1, 1])),
        ("wall_door", door, dict(anchor=[30, 72], width=62 * front, collision=[0, 0, 1, 1])),
    ]


def pack(items: list, width: int = 2048) -> tuple:
    """Shelves, tallest first; the same input always lands in the same place."""
    x = y = shelf = 0
    places = {}
    for name, picture, _entry in sorted(items, key=lambda item: (-item[1].height, item[0])):
        w, h = picture.width + PAD * 2, picture.height + PAD * 2
        if x + w > width:
            x, y, shelf = 0, y + shelf, 0
        places[name] = (x + PAD, y + PAD)
        x, shelf = x + w, max(shelf, h)
    sheet = Image.new("RGBA", (width, y + shelf))
    for name, picture, _entry in items:
        sheet.paste(picture, places[name])
    return sheet, places


def main() -> None:
    environment = json.loads(ENVIRONMENT.read_text(encoding="utf-8"))
    assets = environment["assets"]

    def register(name: str, sheet: str, picture: Image.Image, at: tuple, entry: dict) -> None:
        extra = {k: v for k, v in entry.items() if k not in ("anchor", "width", "collision")}
        assets[name] = {"sheet": f"res://assets/environment/{sheet}", "region": [at[0], at[1], picture.width, picture.height],
                        "anchor": entry["anchor"], "width": round(entry["width"], 2), "collision": entry["collision"], **extra}

    items = pieces()
    sheet, places = pack(items)
    sheet.save(OUT / "civara.png", optimize=True)
    for name, picture, entry in items:
        register(name, "civara.png", picture, places[name], entry)
        if name.startswith("house_"):
            # The same front the other way round, its door on the other side.
            x, y, w, h = entry["collision"]
            mirrored = dict(entry, anchor=[picture.width - entry["anchor"][0], entry["anchor"][1]],
                            collision=[1 - x - w, y, w, h], flip_h=True)
            register(name + "_m", "civara.png", picture, places[name], mirrored)

    hung = [
        ("bunting", bunting(), dict(anchor=[237, 8], width=474 * 0.27, collision=[0, 0, 0, 0], layer=9, sway=1.0)),
        ("bunting_short", bunting(300, 17), dict(anchor=[162, 8], width=324 * 0.27, collision=[0, 0, 0, 0], layer=9, sway=1.0)),
        ("washing", washing(["towel", "shirt", "red", "shirt+blue", "amber", "red+blue"]),
         dict(anchor=[162, 8], width=324 * 0.27, collision=[0, 0, 0, 0], layer=9, sway=0.8)),
        ("washing_b", washing(["amber", "red+blue", "towel", "shirt", "shirt+blue", "red"]),
         dict(anchor=[162, 8], width=324 * 0.27, collision=[0, 0, 0, 0], layer=9, sway=0.8)),
    ]
    festival, places = pack(hung, 1024)
    festival.save(OUT / "festival.png", optimize=True)
    for name, picture, entry in hung:
        register(name, "festival.png", picture, places[name], entry)

    ring = trial_ring()
    ring.save(OUT / "trial_ring.png", optimize=True)
    register("trial_ring", "trial_ring.png", ring, (0, 0),
             dict(anchor=[320, 200], width=640 * 0.275, collision=[0, 0, 0, 0], layer=-9))
    Image.fromarray(paving(), "RGB").save(OUT / "painted/paving.png", optimize=True)
    # Two whole pictures: the city from Kai's window, which opens the chapter,
    # and the Crown Arena from its stands, which a conversation stands before.
    for name, place in VIEWS.items():
        place.parent.mkdir(parents=True, exist_ok=True)
        Image.open(SOURCES / f"{name}.png").convert("RGB").save(place, optimize=True)
    ENVIRONMENT.write_text(json.dumps(environment, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("civara.png", sheet.size, "festival.png", festival.size)


if __name__ == "__main__":
    main()
