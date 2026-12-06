"""
Crestbound Duelists: equipped gear on Kai (presentation only)
==============================================================
Builds everything the game needs to show what Kai is wearing, from the
project owner's GPT Image references (tools/art_sources/):

    game/assets/ui/gear_preview/<item>.png      "Kai in this gear" stills for the Equip tab
    game/assets/battle/gear/items/<item>.png    weapon and off-hand art drawn along Kai's grip
    game/assets/battle/gear/kai_<class>_mask.png  per-frame masks, laid out like the class sheet:
                                                  R = the weapon drawn into the frame
    game/assets/battle/gear/gear_looks.json     per item: kind, art grip/tip, colour ramp, effect;
                                                per class: drawn weapon kind, grip/tip per frame

The battle sheets keep their own animation. Gear changes how they look:
a weapon of the same kind as the drawn one is recoloured (guard_rim
shader), a different kind hides the drawn weapon and draws the item along
the frame's grip-to-tip line (DuelistSprite). Nothing here affects combat.

Deterministic; run:

    python tools/build_gear_looks.py
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_gpt_art as art  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
REFS = ROOT / "tools/art_sources"
CAST = ROOT / "game/assets/battle/cast"
GEAR = ROOT / "game/assets/battle/gear"
PREVIEW = ROOT / "game/assets/ui/gear_preview"
PREVIEW_SIZE = (224, 264)   # 4x the Equip tab's 56x66 preview box
ITEM_LENGTH = 160           # weapon art's long axis, in pixels

# Reference figures, reading order per sheet (tools/art_sources/kai_gear_refs_*.png).
FIGURES = {
    "a": ["travellers_coat", "ridge_mail", "ashweave_robe", "shadowsilk_vest"],
    "b": ["iron_longsword", "emberbrand", "twin_daggers", "nightglass_daggers",
          "ashwood_bow", "galecaller_bow", "oak_staff", "tidecaller_staff"],
    "c": ["ember_wand", "hollow_wand", "iron_mace", "stormhead_mace",
          "round_shield", "tower_shield", "apprentice_grimoire", "umbral_grimoire"],
}

# How each piece looks on Kai. `ramp` recolours a drawn weapon of the same
# kind, dark to light; `effect` is a light mote along the weapon; `length`
# is relative to the drawn weapon when the item is drawn instead.
LOOKS = {
    "iron_longsword": {"ramp": ["2b2f36", "5d6670", "a3abb3", "e6ebef"], "effect": "", "length": 1.0},
    "emberbrand": {"ramp": ["120c0c", "2a1a18", "6a2a16", "ff9a3a"], "effect": "embers", "length": 1.0},
    "twin_daggers": {"ramp": ["2b2f36", "5d6670", "a3abb3", "e6ebef"], "effect": "", "length": 0.55},
    "nightglass_daggers": {"ramp": ["160c24", "3b1f5c", "7a4bb0", "d4b8ff"], "effect": "shadow", "length": 0.55},
    "ashwood_bow": {"ramp": ["3a2a1c", "7a5c3c", "c9a77a", "efe0c0"], "effect": "", "length": 1.15},
    "galecaller_bow": {"ramp": ["24331c", "4f7a3a", "a8d48a", "e8ffd8"], "effect": "wind", "length": 1.15},
    "oak_staff": {"ramp": ["2e2016", "5c4128", "9a7550", "d8c09a"], "effect": "", "length": 1.6},
    "tidecaller_staff": {"ramp": ["14303a", "2c6a7c", "6fc4d8", "d8fbff"], "effect": "water", "length": 1.6},
    "ember_wand": {"ramp": ["2a1a12", "6a3a1c", "e07a2a", "ffe0a0"], "effect": "embers", "length": 0.6},
    "hollow_wand": {"ramp": ["2c2c34", "70707e", "c4c8d8", "ffffff"], "effect": "", "length": 0.6},
    "iron_mace": {"ramp": ["24282e", "545c66", "9aa2aa", "dde2e6"], "effect": "", "length": 1.0},
    "stormhead_mace": {"ramp": ["24282e", "5a6070", "d8c860", "fffbd0"], "effect": "sparks", "length": 1.0},
    "round_shield": {"ramp": ["3a2414", "7a4a26", "b0804c", "e2c79a"], "effect": "", "length": 0.6},
    "tower_shield": {"ramp": ["14203c", "2c4478", "c8a050", "f4e4b0"], "effect": "", "length": 0.9},
    "apprentice_grimoire": {"ramp": ["2e1a12", "5e3622", "9a6a44", "e8d2a8"], "effect": "", "length": 0.45},
    "umbral_grimoire": {"ramp": ["120a1c", "34204e", "7a4ab8", "e0c8ff"], "effect": "shadow", "length": 0.45},
}

# What each class sheet holds in its weapon hand, and how to find it.
# sat_max / bright_min pick the blade's steel; min_length and min_ratio keep
# long thin shapes (blades), not armour plates.
CLASS_SHEETS = {
    "warrior": {"kind": "longsword", "sat_max": 0.22, "bright_min": 0.5, "min_length": 30, "min_ratio": 4.0},
}
GUARD_RADIUS = 7   # px round the blade's base: the crossguard, hidden with the blade
HAND_BACK = 9      # the hand sits this far behind the crossguard along the blade
HAND_CLEAR = 6     # px kept round the hand, so hiding a blade never erases it


def previews() -> list[str]:
    PREVIEW.mkdir(parents=True, exist_ok=True)
    written = []
    for sheet, ids in FIGURES.items():
        image = art.keyed(Image.open(REFS / f"kai_gear_refs_{sheet}.png").convert("RGB"))
        alpha = ndimage.binary_closing(np.asarray(image)[..., 3] > 40, iterations=6)
        labels, _ = ndimage.label(alpha)
        boxes = [(o[1].start, o[0].start, o[1].stop, o[0].stop)
                 for o in ndimage.find_objects(labels) if o[0].stop - o[0].start > 150]
        rows = sorted({round(b[1] / 200) for b in boxes})
        boxes.sort(key=lambda b: (rows.index(round(b[1] / 200)), b[0]))
        if len(boxes) != len(ids):
            raise SystemExit(f"kai_gear_refs_{sheet}: found {len(boxes)} figures, expected {len(ids)}")
        for item_id, box in zip(ids, boxes):
            figure = art.trimmed(image.crop(box))
            art.fit(figure, *PREVIEW_SIZE, 0.98, "bottom").save(PREVIEW / f"{item_id}.png")
            written.append(item_id)
    return written


def _axis(mask: np.ndarray):
    """Principal axis of a mask: (centre, unit axis, half-length)."""
    ys, xs = np.nonzero(mask)
    points = np.stack([xs, ys], 1).astype(float)
    centre = points.mean(0)
    _, _, vt = np.linalg.svd(points - centre, full_matrices=False)
    projected = (points - centre) @ vt[0]
    return centre, vt[0], projected


def item_art() -> dict[str, dict]:
    """Weapon and off-hand art from the icon composite, at full resolution.
    Icons are drawn grip bottom-left, tip top-right."""
    (GEAR / "items").mkdir(parents=True, exist_ok=True)
    source = Image.open(art.SOURCE).convert("RGB")
    source = art.cleared_grid(source, [(box, c, r) for box, c, r, _ in art.SHEETS])
    out = {}
    for box, columns, rows, ids in art.SHEETS:
        for item_id, crop in zip(ids, art.cells(source, box, columns, rows)):
            if item_id not in LOOKS:
                continue
            image = art.trimmed(art.keyed(crop))
            alpha = np.asarray(image)[..., 3] > 110
            centre, axis, projected = _axis(alpha)
            ends = [centre + axis * projected.min(), centre + axis * projected.max()]
            grip, tip = sorted(ends, key=lambda p: p[0] - p[1])   # lower-left first
            scale = ITEM_LENGTH / float(np.linalg.norm(tip - grip))
            size = (max(1, round(image.width * scale)), max(1, round(image.height * scale)))
            image.resize(size, Image.LANCZOS).save(GEAR / "items" / f"{item_id}.png")
            out[item_id] = {"image": f"res://assets/battle/gear/items/{item_id}.png",
                            "grip": [round(float(grip[0]) * scale, 1), round(float(grip[1]) * scale, 1)],
                            "tip": [round(float(tip[0]) * scale, 1), round(float(tip[1]) * scale, 1)]}
    return out


def class_masks() -> dict[str, dict]:
    out = {}
    for class_id, rule in CLASS_SHEETS.items():
        layout = json.loads((CAST / f"kai_{class_id}.json").read_text())
        sheet = np.asarray(Image.open(CAST / f"kai_{class_id}.png").convert("RGBA")).astype(float) / 255
        w, h, columns = layout["frame_width"], layout["frame_height"], layout["columns"]
        mask = np.zeros(sheet.shape[:2], np.uint8)
        frames: list = []
        for index in range(layout["frame_count"]):
            x, y = (index % columns) * w, (index // columns) * h
            pixels = sheet[y:y + h, x:x + w]
            rgb, opaque = pixels[..., :3], pixels[..., 3] > 0.5
            bright, low = rgb.max(-1), rgb.min(-1)
            steel = opaque & ((bright - low) / (bright + 1e-6) < rule["sat_max"]) & (bright > rule["bright_min"])
            labels, count = ndimage.label(ndimage.binary_dilation(steel, iterations=1))
            body = np.array(np.nonzero(opaque)).mean(1)[::-1]
            blade, best = np.zeros_like(steel), None
            for k in range(1, count + 1):
                part = (labels == k) & steel
                n = int(part.sum())
                if n < 30:
                    continue
                centre, axis, projected = _axis(part)
                spread = np.sqrt(np.mean(projected ** 2))
                ys, xs = np.nonzero(part)
                across = np.sqrt(np.mean(((np.stack([xs, ys], 1) - centre) @ np.array([-axis[1], axis[0]])) ** 2))
                length, width = 4 * spread, 4 * across
                if length < rule["min_length"] or length / (width + 1e-6) < rule["min_ratio"]:
                    continue
                blade |= part
                a, b = centre + axis * projected.min(), centre + axis * projected.max()
                if np.linalg.norm(a - body) > np.linalg.norm(b - body):
                    a, b = b, a
                if best is None or length > best[2]:
                    best = (a, b, length)
            if best is None:
                frames.append(None)
                continue
            # Cover the blade's outline and crossguard too, but never the hand.
            yy, xx = np.mgrid[0:h, 0:w]
            base, point = best[0], best[1]
            along = (point - base) / max(1e-6, float(np.linalg.norm(point - base)))
            hand = base - along * HAND_BACK
            guard = (xx - base[0]) ** 2 + (yy - base[1]) ** 2 <= GUARD_RADIUS ** 2
            cover = (ndimage.binary_dilation(blade, iterations=2) | guard) & opaque
            cover &= (xx - hand[0]) ** 2 + (yy - hand[1]) ** 2 > HAND_CLEAR ** 2
            mask[y:y + h, x:x + w][cover] = 255
            frames.append([round(float(v), 1) for v in (*best[0], *best[1])])
        # A frame where the blade blurs out borrows its neighbour's line in the same state.
        for state in layout["states"].values():
            span = range(state["start"], state["start"] + state["count"])
            for index in span:
                if frames[index] is None:
                    near = sorted((abs(j - index), j) for j in span if frames[j] is not None)
                    if near:
                        frames[index] = frames[near[0][1]]
        lengths = [np.hypot(f[2] - f[0], f[3] - f[1]) for f in frames if f]
        rgba = np.zeros((*mask.shape, 4), np.uint8)
        rgba[..., 0] = mask
        rgba[..., 3] = 255
        Image.fromarray(rgba, "RGBA").save(GEAR / f"kai_{class_id}_mask.png")
        out[class_id] = {"kind": rule["kind"], "mask": f"res://assets/battle/gear/kai_{class_id}_mask.png",
                         "length": round(float(np.median(lengths)), 1), "frames": frames}
    return out


def main() -> None:
    GEAR.mkdir(parents=True, exist_ok=True)
    shown = previews()
    items = item_art()
    for item_id, look in LOOKS.items():
        items.setdefault(item_id, {}).update(look)
    looks = {"items": items, "classes": class_masks(), "previews": sorted(shown)}
    (GEAR / "gear_looks.json").write_text(json.dumps(looks, indent=1, sort_keys=True) + "\n")
    print(f"{len(shown)} previews, {len(items)} item looks, {len(looks['classes'])} class masks")


if __name__ == "__main__":
    main()
