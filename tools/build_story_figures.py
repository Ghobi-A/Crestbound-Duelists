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
        "liora": ((810, 720, 1250, 1078), 1074),
    },
    # Drawn head to foot: cut at mid-thigh here.
    GUESTS: {
        "route01_squire": ((740, 2, 1000, 517), 356),
        "route01_challenger": ((1060, 2, 1390, 517), 354),
    },
    STANDARD: {
        "clerk": ((480, 2, 745, 660), 420),
        "lena": ((1180, 2, 1505, 660), 420),
    },
}

# Pictures the owner drew one at a time: {id: (file, height kept)}. Sharper than
# the sheets, so these are imported with mipmaps.
DELIVERED = {"kai_unbonded": (ROOT / "docs/visual_refs/story_kai_unbonded.webp", 700)}

# The cast as redrawn in December 2026, one picture each, already cut out:
# {id: (middle of the head, bottom edge), in the picture's own pixels}. The
# edge is where the painting each one replaced stopped, so nobody changed size.
CAST = ROOT / "docs/visual_refs/story_cast_2026_12"
CAST_HEIGHT = 700
REDRAWN = {
    "assessor": (470, 1720),
    "dagny": (461, 1721),
    "danfor": (511, 1619),
    "evander": (512, 1578),
    "ferris": (527, 996),
    "garrick": (543, 1536),
    "gell": (543, 1409),
    "hale": (503, 1361),
    "joey": (574, 1461),
    "kai_assassin": (578, 1348),
    "kai_guardian": (633, 1287),
    "kai_mage": (506, 1333),
    "kai_neutral": (512, 1290),
    "kai_sorcerer": (677, 1191),
    "kai_warrior": (651, 1443),
    "lucien": (496, 1596),
    "marek": (567, 1414),
    "orrin": (553, 1330),     # his spear stands over his head
    "rin": (466, 1747),
    "route01_rowan": (755, 1043),
    "rusk": (519, 1562),
    "senna": (439, 1594),
    "severin": (452, 1721),
    "silas": (529, 1229),
    "sorrel": (481, 1721),
    "stranger": (508, 1130),
    "tamsin": (551, 1536),
}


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


def redrawn(path: Path, head: int, bottom: int) -> Image.Image:
    """One of the redrawn cast: loose specks cleaned off, cut at mid-thigh
    and the head put in the middle like the rest."""
    art = np.asarray(Image.open(path).convert("RGBA"))[:bottom].copy()
    label, count = ndimage.label(art[..., 3] > 40, structure=np.ones((3, 3)))
    sizes = np.bincount(label.ravel(), minlength=count + 1)
    keep = sizes > 400
    keep[0] = False
    body = keep[label]
    art[..., 3] = np.where(ndimage.binary_dilation(body, iterations=2), art[..., 3], 0)
    rows, columns = np.nonzero(body.any(axis=1))[0], np.nonzero(body.any(axis=0))[0]
    art = art[rows[0]:, columns[0]: columns[-1] + 1]
    spare = art.shape[1] - 2 * (head - columns[0])
    art = np.pad(art, ((0, 0), (max(0, spare), max(0, -spare)), (0, 0)))
    image = Image.fromarray(art).convert("RGBa")
    return image.resize((round(image.width * CAST_HEIGHT / image.height), CAST_HEIGHT), Image.LANCZOS).convert("RGBA")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (head, bottom) in REDRAWN.items():
        image = redrawn(CAST / f"{name}.webp", head, bottom)
        image.save(OUT / f"{name}.png", optimize=True)
        print(name, image.size)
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
