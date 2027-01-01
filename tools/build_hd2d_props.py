"""Give every prop its shape for the HD-2D view (game/scripts/hd2d).

The HD-2D view stands the painted props up in a 3D scene. A house or a crate
needs thickness there, so this traces the solid part of each drawing (thin
bits such as signs, vines and lamp arms are left as a flat card) and records
how deep it goes. Deterministic, from environment.json and its sheets.

    python tools/build_hd2d_props.py

Also draws the tufts of grass that stand up in it (painted/tufts.png: four
tall, two short, two in flower, 24 px cells).

Writes game/assets/environment/hd2d_props.json:
  kind     solid (a block cut to the outline), card (stands flat), tree
           (a card with foliage behind it), flat (lies on the ground), hang
           (over the street, above everyone's heads) or wall (an inner
           wall painted from above)
  box      the opaque part of the region, in region pixels [x0, y0, x1, y1]
  outline  the solid part, in region pixels, clockwise (solid only)
  depth    how far back it goes, in tiles
  plain    its sides carry on the drawing's edge, not the drawing (solid only)
  slates   a patch of nothing but roof [x0, y0, x1, y1], in region pixels, and
  roof     the outline's edges (by their first point) it covers (buildings only)
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "game/assets/environment/environment.json"
OUT = ROOT / "game/assets/environment/hd2d_props.json"
TUFTS = ROOT / "game/assets/environment/painted/tufts.png"

FLAT = {"bridge", "trial_ring"}
WALLS = {"partition"}      # a wall seen from above, running away from the viewer
HANG = {"bunting", "bunting_short", "washing", "washing_b"}
TREES = {"tree", "route_oak"}
CARDS = {"lamp", "crest_lamp", "standard", "interior_plant", "route_sign", "camp_fire", "court_rope",
         "court_rope_basket", "training_dummy", "weapon_rack", "court_lantern", "route_fence"}
# Painted from above with their own top showing: the drawing already has the
# depth, and a block behind it would repeat the candle on the table.
CARDS |= {"table", "desk", "counter", "reception", "workbench", "crest_case", "bed", "chest_open", "route_chest",
          "route_chest_open", "chest", "court_basin", "fountain", "spring", "rejected_grave", "court_pack", "barrels", "crates"}
# Joinery: its top and sides are plain boards, not more of what it holds.
PLAIN = {"books", "jars", "hearth", "notice", "odds_board", "wall_door"}
# Tiles of depth where the drawing's own width is a bad guess.
DEPTHS = {"gate": 1.0, "wall": 0.6, "hedge": 0.55, "balustrade": 0.35, "partition": 0.45, "wall_door": 0.4, "ridge_face": 2.4, "ridge_crack": 2.4, "accord_hall": 4.0, "crown_arena": 4.0,
          "candidates_lodge": 4.0, "classification_hall": 4.0, "odds_board": 0.25, "court_column": 0.5, "notice": 0.25, "hearth": 0.8,
          "books": 0.6, "stall_crimson": 1.2, "stall_badges": 1.2, "stall_green": 1.2}
BUILDINGS = ("house_", "study", "guardhouse", "herbalist", "inn", "gell_shop", "joey_home", "kai_house")
GRID = 128          # the outline is traced at most this many cells across
OPAQUE = 128


def body(mask: np.ndarray, radius: int) -> np.ndarray:
    """The mask without anything thinner than twice `radius`: largest piece, no holes."""
    padded = np.pad(mask, radius + 2)
    offsets = np.arange(-radius, radius + 1)
    disc = offsets[:, None] ** 2 + offsets[None, :] ** 2 <= radius * radius
    opened = ndimage.binary_opening(padded, disc)
    labels, count = ndimage.label(opened if opened.any() else padded)
    sizes = ndimage.sum_labels(np.ones_like(labels), labels, range(1, count + 1))
    return ndimage.binary_fill_holes(labels == 1 + int(np.argmax(sizes)))[radius + 2:-(radius + 2), radius + 2:-(radius + 2)]


def trace(mask: np.ndarray) -> list[tuple[int, int]]:
    """The corner points of the mask's outer edge, clockwise on screen."""
    height, width = mask.shape
    filled = lambda x, y: 0 <= x < width and 0 <= y < height and bool(mask[y, x])
    y0 = int(np.argmax(mask.any(axis=1)))
    x0 = int(np.argmax(mask[y0]))
    x, y, dx, dy = x0, y0, 1, 0      # along the top edge, the mask on the right hand
    points = []
    while True:
        points.append((x, y))
        x, y = x + dx, y + dy
        # The two cells ahead of this corner: on the left hand and on the right.
        ahead_right = filled(x + (dx - dy - 1) // 2, y + (dy + dx - 1) // 2)
        ahead_left = filled(x + (dx + dy - 1) // 2, y + (dy - dx - 1) // 2)
        if ahead_left:
            dx, dy = dy, -dx
        elif not ahead_right:
            dx, dy = -dy, dx
        if (x, y) == (x0, y0):
            return points


def simplify(points: np.ndarray, tolerance: float) -> np.ndarray:
    """Douglas-Peucker on a closed outline, split at its two farthest points."""
    def run(line: np.ndarray) -> np.ndarray:
        if len(line) < 3:
            return line[:-1]
        a, b = line[0], line[-1]
        along = b - a
        length = np.hypot(*along)
        away = np.abs(along[0] * (line[:, 1] - a[1]) - along[1] * (line[:, 0] - a[0])) / length if length else np.hypot(*(line - a).T)
        i = int(np.argmax(away))
        if away[i] <= tolerance:
            return line[:1]
        return np.concatenate([run(line[:i + 1]), run(line[i:])])
    far = int(np.argmax(np.hypot(*(points - points[0]).T)))
    return np.concatenate([run(points[:far + 1]), run(np.concatenate([points[far:], points[:1]]))])


def slates(sheet: np.ndarray, outline: np.ndarray, step: int) -> dict:
    """The biggest patch of blue slates in the upper half of a building, and
    the edges of its outline that are roof: seen from behind, a roof is
    slates all the way back, not the gable end's timber."""
    hsv = np.asarray(Image.fromarray(sheet[..., :3]).convert("HSV")).astype(int)
    blue = (np.abs(hsv[..., 0] - 160) < 20) & (hsv[..., 1] > 70) & (sheet[..., 3] >= OPAQUE)
    height, width = blue.shape
    cells = ndimage.binary_closing(blue)[:height - height % step, :width - width % step]
    cells = cells.reshape(height // step, step, width // step, step).mean(axis=(1, 3)) >= 0.9
    best, patch = 0, None
    tall = np.zeros(cells.shape[1], dtype=int)
    for y in range(cells.shape[0] // 2):
        tall = np.where(cells[y], tall + 1, 0)
        for x in range(len(tall)):
            low = tall[x]
            for x1 in range(x, len(tall)):
                low = min(low, tall[x1])
                if low * (len(tall) - x) <= best and low * (x1 - x + 1) <= best:
                    break
                if min(low, x1 - x + 1) >= 4 and low * (x1 - x + 1) > best:
                    best, patch = low * (x1 - x + 1), [x, y - low + 1, x1 + 1, y + 1]
    if patch is None or best < 0.008 * cells.size:
        return {}
    edges = []
    for i, a in enumerate(outline):
        along = outline[(i + 1) % len(outline)] - a
        length = float(np.hypot(*along))
        if length == 0 or along[0] / length < 0.12 or a[1] > height * 0.6:
            continue                       # it faces the ground, or straight out
        inward = np.array([-along[1], along[0]]) / length
        spots = [a + along * t + inward * width * d for t in (0.2, 0.5, 0.8) for d in (0.01, 0.025, 0.04, 0.06, 0.08)]
        found = [blue[int(np.clip(y, 0, height - 1)), int(np.clip(x, 0, width - 1))] for x, y in spots]
        if np.mean(found) >= 0.25:
            edges.append(i)
    return {"slates": [int(v) * step for v in patch], "roof": edges} if edges else {}


def shape(name: str, asset: dict, sheet: Image.Image) -> dict:
    x, y, w, h = asset["region"]
    alpha = np.asarray(sheet.crop((x, y, x + w, y + h)).getchannel("A")) >= OPAQUE
    rows, columns = np.flatnonzero(alpha.any(axis=1)), np.flatnonzero(alpha.any(axis=0))
    box = [int(columns[0]), int(rows[0]), int(columns[-1]) + 1, int(rows[-1]) + 1]
    kind = ("flat" if name in FLAT else "hang" if name in HANG else "wall" if name in WALLS else "tree" if name in TREES else "card" if name in CARDS else "solid")
    wide = (box[2] - box[0]) * asset["width"] / w / 16.0
    building = name.startswith(BUILDINGS)
    depth = DEPTHS.get(name, 3.0 if building else round(min(0.9, wide * 0.4), 2))
    record = {"kind": kind, "box": box, "depth": depth}
    if kind == "solid":
        step = max(1, round(max(w, h) / GRID))
        small = alpha[:h - h % step, :w - w % step].reshape(h // step, step, w // step, step).mean(axis=(1, 3)) >= 0.5
        solid = body(small, max(1, round(small.shape[1] * (0.05 if building else 0.02))))
        outline = simplify(np.array(trace(solid), dtype=float), 0.9) * step
        record["outline"] = [[int(px), int(py)] for px, py in outline]
        if building or name == "candidates_lodge":
            record |= slates(np.asarray(sheet.crop((x, y, x + w, y + h))), outline, step)
        elif name in PLAIN:
            record["plain"] = True
    return record


def tufts() -> Image.Image:
    """Eight little clumps of grass, in the meadow's own greens."""
    cell = 24
    rng = np.random.RandomState(1901)
    sheet = np.zeros((cell, cell * 8, 4), dtype=np.uint8)
    root, tip = np.array([34, 50, 22]), np.array([112, 134, 58])
    for index in range(8):
        tall = index < 4
        flowers = [(236, 214, 120), (226, 226, 236)][index - 6] if index >= 6 else None
        for blade in range(15 if tall else 10):
            high = rng.randint(12, 23) if tall else rng.randint(5, 11)
            x0 = rng.uniform(5, 19)
            bend = (x0 - 12) * rng.uniform(0.1, 0.55) + rng.uniform(-2.0, 2.0)
            bright = rng.uniform(0.72, 1.12)
            for step in range(high):
                along = step / max(1, high - 1)
                x = int(round(x0 + bend * along * along))
                y = cell - 1 - step
                colour = np.clip((root + (tip - root) * along ** 1.3) * bright, 0, 255)
                for wide in range(2 if along < 0.45 else 1):
                    if 0 <= x + wide < cell:
                        sheet[y, index * cell + x + wide] = [*colour.astype(int), 255]
            if flowers is not None and blade % 4 == 0 and 1 <= x < cell - 1:
                for ox, oy in ((0, 0), (1, 0), (0, 1), (1, 1)):
                    sheet[max(0, y - 1 + oy), index * cell + x + ox - (1 if x + ox >= cell else 0)] = [*flowers, 255]
    return Image.fromarray(sheet, "RGBA")


def main() -> None:
    tufts().save(TUFTS)
    assets = json.loads(ASSETS.read_text(encoding="utf-8"))["assets"]
    sheets: dict[str, Image.Image] = {}
    shapes = {}
    for name, asset in sorted(assets.items()):
        path = asset["sheet"]
        if path not in sheets:
            sheets[path] = Image.open(ROOT / "game" / path.removeprefix("res://")).convert("RGBA")
        shapes[name] = shape(name, asset, sheets[path])
    lines = [f" {json.dumps(name)}: {json.dumps(record, separators=(',', ':'))}" for name, record in shapes.items()]
    OUT.write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8", newline="\n")
    solids = [r for r in shapes.values() if r["kind"] == "solid"]
    print(f"{len(shapes)} props, {len(solids)} solid, {sum(len(r['outline']) for r in solids)} outline points -> {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
