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
PARTY = ROOT / "docs/visual_refs/story_cast_sheet.png"
TOWN = ROOT / "docs/visual_refs/story_townsfolk_sheet.png"
STANDARD = ROOT / "docs/visual_refs/story_standard_sheet.png"
GUESTS = ROOT / "docs/visual_refs/story_guests_sheet.png"
HEIGHT = 350         # about what a conversation shows at 1280x720

NEAR = 14            # this close to the backdrop's colour may be backdrop
GAP = 120            # an enclosed area this large and this flat is a gap
FLAT = 6.0           # between arm and body, not dark cloth
HALO = {GUESTS: 30}  # this sheet has a dim halo behind each figure
SCRAP = 14           # smaller loose specks are dropped

# sheet: {id: (search box, bottom edge of the painting)}
FIGURES = {
    PARTY: {
        "almyra": ((8, 0, 440, 368), 364),
        "kai_assassin": ((440, 0, 780, 368), 364),
        "kai_guardian": ((900, 0, 1260, 368), 364),
        "kai_mage": ((8, 366, 440, 720), 715),
        "kai_neutral": ((470, 366, 880, 720), 715),
        "kai_sorcerer": ((890, 366, 1440, 720), 715),
        "kai_warrior": ((225, 722, 660, 1078), 1074),
        "liora": ((810, 720, 1250, 1078), 1074),
    },
    # Drawn head to foot: cut at mid-thigh here.
    TOWN: {
        "hale": ((66, 2, 318, 340), 222),
        "gell": ((66, 378, 280, 754), 618),
        "silas": ((1150, 4, 1390, 340), 226),
        "route01_rowan": ((552, 378, 840, 754), 618),
        "stranger": ((438, 800, 566, 1038), 958),
        "ferris": ((704, 800, 866, 1038), 962),
    },
    GUESTS: {
        "danfor": ((60, 2, 330, 517), 352),
        "assessor": ((400, 2, 650, 517), 356),
        "route01_squire": ((740, 2, 1000, 517), 356),
        "route01_challenger": ((1060, 2, 1390, 517), 354),
        "senna": ((55, 575, 250, 1005), 835),
        "orrin": ((1005, 550, 1185, 1005), 835),
    },
    STANDARD: {
        "clerk": ((480, 2, 745, 660), 420),
        "tamsin": ((800, 2, 1140, 660), 420),
        "lena": ((1180, 2, 1505, 660), 420),
        "joey": ((1560, 2, 1935, 660), 420),      # the sheet labels him Gell
    },
}

# Pictures the owner drew one at a time: {id: (file, height kept)}. Sharper than
# the sheets, so these are imported with mipmaps.
DELIVERED = {"kai_unbonded": (ROOT / "docs/visual_refs/story_kai_unbonded.webp", 700)}


def backdrop(away: np.ndarray, near: int) -> np.ndarray:
    """The sheet's empty areas: joined to the outside, or enclosed and
    perfectly flat. Thin leaks into dark cloth are closed off first."""
    core = ndimage.binary_erosion(away < NEAR, iterations=1, border_value=1)
    label, count = ndimage.label(core)
    sizes = np.bincount(label.ravel(), minlength=count + 1)
    tone = ndimage.mean(away, label, np.arange(count + 1))
    empty = (sizes > GAP) & (tone < FLAT)
    empty[np.unique(np.concatenate([label[0], label[:, 0], label[:, -1]]))] = True
    empty[0] = False
    empty = ndimage.binary_dilation(empty[label], iterations=1) & (away < NEAR * 2)
    if near > NEAR:      # then in from the outside, through the halo only
        empty = ndimage.binary_dilation(empty, iterations=9, mask=away < near) | empty
    return empty


def navy(rgb: np.ndarray) -> np.ndarray:
    """STANDARD's backdrop by hue: ink there is warm, only the empty sheet is
    dark blue, so gaps in hair and under arms show even when they are small."""
    dark = rgb.max(axis=2) < 62
    blue = rgb[..., 2] - rgb[..., 0]
    empty = ndimage.binary_opening(dark & (blue > 9), iterations=1)
    label, count = ndimage.label(empty)
    sizes = np.bincount(label.ravel(), minlength=count + 1)
    # Shaded cloth is as dark, but blacker or uneven; the sheet is neither.
    ids = np.arange(count + 1)
    gap = (sizes > 100) & (ndimage.mean(rgb[..., 2], label, ids) >= 29.5)
    gap &= ndimage.standard_deviation(rgb[..., 2], label, ids) < 6.0
    gap[np.unique(np.concatenate([label[0], label[:, 0], label[:, -1]]))] = True
    gap[0] = False
    empty = gap[label]
    return ndimage.binary_dilation(empty, iterations=2, mask=dark & (blue > 3)) | empty


def cut(sheet: np.ndarray, box: tuple, bottom: int, near: int = NEAR, by_hue: bool = False) -> Image.Image:
    x0, y0, x1, y1 = box
    rgb = sheet[y0:y1, x0:x1].copy()
    paper = np.median(sheet[1:4].reshape(-1, 3), axis=0)
    away = np.abs(rgb - paper).max(axis=2)
    solid = ~(navy(rgb) if by_hue else backdrop(away, near))
    label, count = ndimage.label(solid, structure=np.ones((3, 3)))
    sizes = np.bincount(label.ravel(), minlength=count + 1)
    keep = sizes > SCRAP
    keep[np.unique(np.concatenate([label[0], label[:, 0], label[:, -1]]))] = False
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
    head = int(np.median(np.nonzero(main[crown: crown + 30])[1]))
    out = out[crown:]
    spare = out.shape[1] - 2 * head
    out = np.pad(out, ((0, 0), (max(0, spare), max(0, -spare)), (0, 0)))
    image = Image.fromarray(out)
    if not HEIGHT * 0.9 <= image.height <= HEIGHT * 1.1:
        image = image.resize((round(image.width * HEIGHT / image.height), HEIGHT), Image.LANCZOS)
    return image


def delivered(path: Path, tall: int) -> Image.Image:
    """A picture that arrived already cut out: faint haze and specks cleaned
    off, trimmed, and the head put in the middle like the rest."""
    art = np.asarray(Image.open(path).convert("RGBA")).copy()
    label, _ = ndimage.label(art[..., 3] > 40)
    body = label == int(np.argmax(np.bincount(label.ravel())[1:])) + 1
    art[..., 3] = np.where(ndimage.binary_dilation(body, iterations=1), art[..., 3], 0)
    ys, xs = np.nonzero(body)
    art = art[ys.min(): ys.max() - 3, xs.min(): xs.max() + 1]     # the last rows fade out
    head = int(np.median(np.nonzero(art[: art.shape[0] * 30 // HEIGHT, :, 3] > 40)[1]))
    spare = art.shape[1] - 2 * head
    art = np.pad(art, ((0, 0), (max(0, spare), max(0, -spare)), (0, 0)))
    # Scaled with the colour weighted by its cover, so no dark or pale rim creeps in.
    image = Image.fromarray(art).convert("RGBa")
    return image.resize((round(image.width * tall / image.height), tall), Image.LANCZOS).convert("RGBA")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (path, tall) in DELIVERED.items():
        image = delivered(path, tall)
        image.save(OUT / f"{name}.png", optimize=True)
        print(name, image.size)
    for source, figures in FIGURES.items():
        sheet = np.asarray(Image.open(source).convert("RGB")).astype(np.float32)
        for name, (box, bottom) in figures.items():
            image = cut(sheet, box, bottom, HALO.get(source, NEAR), source == STANDARD)
            image.save(OUT / f"{name}.png", optimize=True)
            print(name, image.size)


if __name__ == "__main__":
    main()
