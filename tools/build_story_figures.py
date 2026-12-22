"""Cut the character sheet into the detailed figures conversations use.

Conversations (StoryStage) and the Party page show a character large, so they
use these paintings; the battle sheets stay for battles. Each output is one
Duelist from the top of the hair to mid-thigh, facing right, head in the
middle of the picture, on a transparent background:

    game/assets/ui/art/characters/<canonical id>.png

A hand-delivered picture following the same framing (docs/UI_ART_REQUESTS.md)
can be saved to the same folder and needs no build step.

    python tools/build_story_figures.py
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game/assets/ui/art/characters"
SHEET = ROOT / "docs/visual_refs/story_cast_sheet.png"

NEAR = 11            # this close to the backdrop's colour may be backdrop
GAP = 120            # an enclosed area this large and this flat is a gap
FLAT = 6.0           # between arm and body, not dark cloth
SCRAP = 14           # smaller loose specks are dropped

# id: (search box, bottom edge of the painting)
FIGURES = {
    "almyra": ((8, 0, 440, 368), 364),
    "kai_assassin": ((440, 0, 780, 368), 364),
    "kai_guardian": ((900, 0, 1260, 368), 364),
    "kai_mage": ((8, 366, 440, 720), 715),
    "kai_neutral": ((470, 366, 880, 720), 715),
    "kai_sorcerer": ((890, 366, 1440, 720), 715),
    "kai_unbonded": ((40, 722, 220, 1078), 1074),
    "kai_warrior": ((225, 722, 660, 1078), 1074),
    "liora": ((810, 720, 1250, 1078), 1074),
}


def backdrop(away: np.ndarray) -> np.ndarray:
    """The sheet's empty areas: joined to the outside, or enclosed and
    perfectly flat. Thin leaks into dark cloth are closed off first."""
    core = ndimage.binary_erosion(away < NEAR, iterations=1, border_value=1)
    label, count = ndimage.label(core)
    sizes = np.bincount(label.ravel(), minlength=count + 1)
    tone = ndimage.mean(away, label, np.arange(count + 1))
    empty = (sizes > GAP) & (tone < FLAT)
    empty[np.unique(np.concatenate([label[0], label[:, 0], label[:, -1]]))] = True
    empty[0] = False
    return ndimage.binary_dilation(empty[label], iterations=1) & (away < NEAR * 2)


def cut(sheet: np.ndarray, box: tuple, bottom: int) -> Image.Image:
    x0, y0, x1, y1 = box
    rgb = sheet[y0:y1, x0:x1].copy()
    paper = np.median(sheet[1:4].reshape(-1, 3), axis=0)
    away = np.abs(rgb - paper).max(axis=2)
    solid = ~backdrop(away)
    label, count = ndimage.label(solid, structure=np.ones((3, 3)))
    sizes = np.bincount(label.ravel(), minlength=count + 1)
    keep = sizes > SCRAP
    keep[label[0]] = False
    keep[int(np.argmax(np.where(np.arange(count + 1) > 0, sizes, 0)))] = True
    keep[0] = False
    body = keep[label]
    # One soft pixel along the outline, with the backdrop taken back out.
    rim = body & ~ndimage.binary_erosion(body, border_value=1)
    alpha = np.where(rim, np.clip(away / 46.0, 0.25, 1.0), body.astype(np.float32))
    a = np.maximum(alpha, 0.25)[..., None]
    rgb = np.where(rim[..., None], np.clip((rgb - paper * (1.0 - a)) / a, 0, 255), rgb)
    out = np.dstack([rgb, alpha * 255.0]).astype(np.uint8)[: bottom - y0]
    # The head: the widest thing just under the highest hair of the body.
    main = label == int(np.argmax(np.where(np.arange(count + 1) > 0, sizes, 0)))
    crown = int(np.nonzero(main.any(axis=1))[0][0])
    head = int(np.median(np.nonzero(main[crown: crown + 45])[1]))
    out = out[crown:]
    spare = out.shape[1] - 2 * head
    out = np.pad(out, ((0, 0), (max(0, spare), max(0, -spare)), (0, 0)))
    return Image.fromarray(out)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    sheet = np.asarray(Image.open(SHEET).convert("RGB")).astype(np.float32)
    for name, (box, bottom) in FIGURES.items():
        image = cut(sheet, box, bottom)
        image.save(OUT / f"{name}.png", optimize=True)
        print(name, image.size)


if __name__ == "__main__":
    main()
