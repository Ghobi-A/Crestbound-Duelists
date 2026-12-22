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
from PIL import Image, ImageFilter
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game/assets/ui/art/characters"
PARTY = ROOT / "docs/visual_refs/story_cast_sheet.png"
TOWN = ROOT / "docs/visual_refs/story_townsfolk_sheet.png"
GUESTS = ROOT / "docs/visual_refs/story_guests_sheet.png"   # inked on paper: see from_paper
HEIGHT = 350         # about what a conversation shows at 1280x720

NEAR = 14            # this close to the backdrop's colour may be backdrop
GAP = 120            # an enclosed area this large and this flat is a gap
FLAT = 6.0           # between arm and body, not dark cloth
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
        "kai_unbonded": ((40, 722, 220, 1078), 1074),
        "kai_warrior": ((225, 722, 660, 1078), 1074),
        "liora": ((810, 720, 1250, 1078), 1074),
    },
    # Drawn head to foot: cut at mid-thigh here.
    TOWN: {
        "hale": ((66, 2, 318, 340), 222),
        "joey": ((625, 2, 822, 340), 222),
        "lena": ((905, 6, 1085, 340), 224),
        "silas": ((1150, 4, 1390, 340), 226),
        "gell": ((66, 378, 280, 754), 618),
        "route01_rowan": ((552, 378, 840, 754), 618),
        "stranger": ((438, 800, 566, 1038), 958),
        "ferris": ((704, 800, 866, 1038), 962),
    },
    GUESTS: {
        "danfor": ((60, 2, 330, 540), 345),
        "assessor": ((400, 2, 650, 540), 345),
        "route01_squire": ((740, 2, 1000, 540), 345),
        "route01_challenger": ((1070, 2, 1400, 540), 345),
        "senna": ((262, 590, 430, 1000), 850),
        "tamsin": ((735, 585, 850, 1000), 845),
        "orrin": ((1205, 580, 1360, 1000), 850),
    },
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
    if image.height < HEIGHT * 0.9:
        image = image.resize((round(image.width * HEIGHT / image.height), HEIGHT), Image.LANCZOS)
    return image


def grade(rgb: np.ndarray, paper: np.ndarray) -> np.ndarray:
    """Ink on warm paper to the look of the other sheets: the paper's tint
    out, its lifted blacks down, a little more colour and a cooler light."""
    x = np.clip(rgb / paper, 0, 1)
    x = np.clip((x - 0.10) / 0.90, 0, 1) ** 1.16
    grey = (x * [0.30, 0.59, 0.11]).sum(axis=2, keepdims=True)
    return np.clip((grey + (x - grey) * 1.16) * [0.95, 0.955, 1.0] * 248, 0, 255)


def from_paper(sheet: np.ndarray, box: tuple, bottom: int, bare: bool) -> Image.Image:
    """Cut a figure drawn on pale paper, and match it to the rest."""
    x0, y0, x1, y1 = box
    rgb = sheet[y0:y1, x0:x1].copy()
    paper = np.median(sheet[2:12, 300:420].reshape(-1, 3), axis=0)
    away = np.abs(rgb - paper).max(axis=2)
    label, count = ndimage.label(ndimage.binary_erosion(away < 26, border_value=1))
    sizes = np.bincount(label.ravel())
    tone = ndimage.mean(away, label, np.arange(count + 1))
    empty = (sizes > 14) & (tone < 7.5)
    # Bare heads: small gaps in the hair. (Under a helmet they are highlights.)
    if bare:
        hair = np.unique(label[: int(0.17 * (y1 - y0))])
        empty[hair] = (sizes[hair] > 3) & (tone[hair] < 16)
    empty[np.unique(np.concatenate([label[0], label[:, 0], label[:, -1]]))] = True
    empty[0] = False
    label, _ = ndimage.label(~(ndimage.binary_dilation(empty[label], iterations=2) & (away < 60)))
    sizes = np.bincount(label.ravel())
    sizes[0] = 0
    body = ndimage.binary_erosion(label == int(np.argmax(sizes)), border_value=1)
    rim = body & ~ndimage.binary_erosion(body, iterations=2, border_value=1)
    alpha = np.where(rim, np.clip((away - 14) / 90, 0, 1), body.astype(np.float32))
    a = np.maximum(alpha, 0.3)[..., None]
    rgb = np.where(rim[..., None], np.clip((rgb - paper * (1 - a)) / a, 0, 255), rgb)
    settled = np.asarray(Image.fromarray(rgb.astype(np.uint8)).filter(ImageFilter.MedianFilter(3)))
    rgb = grade(0.55 * rgb + 0.45 * settled, paper)      # settle the paper's grain
    top = int(np.nonzero(body.any(axis=1))[0][0])
    out = np.dstack([rgb, alpha * 255]).astype(np.uint8)[top: bottom - y0]
    spare = out.shape[1] - 2 * int(np.median(np.nonzero(body[top: top + 36])[1]))
    image = Image.fromarray(np.pad(out, ((0, 0), (max(0, spare), max(0, -spare)), (0, 0))))
    image = image.resize((round(image.width * HEIGHT / image.height), HEIGHT), Image.LANCZOS)
    crisp = image.convert("RGB").filter(ImageFilter.UnsharpMask(1.2, 60, 2)).convert("RGBA")
    crisp.putalpha(image.getchannel("A"))
    return crisp


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for source, figures in FIGURES.items():
        sheet = np.asarray(Image.open(source).convert("RGB")).astype(np.float32)
        for name, (box, bottom) in figures.items():
            if source == GUESTS:
                image = from_paper(sheet, box, bottom, name not in ("danfor", "orrin", "senna"))
            else:
                image = cut(sheet, box, bottom)
            image.save(OUT / f"{name}.png", optimize=True)
            print(name, image.size)


if __name__ == "__main__":
    main()
