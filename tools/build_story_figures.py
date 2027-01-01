"""Cut the delivered pictures into the detailed figures conversations use.

Conversations (StoryStage) and the Party page show a character large, so they
use these paintings; the battle sheets stay for battles. Each output is one
Duelist from the top of the hair to mid-thigh, facing right, head in the
middle of the picture, on a transparent background:

    game/assets/ui/art/characters/<canonical id>.png

A hand-delivered picture following the same framing (docs/UI_ART_REQUESTS.md)
can be saved to the same folder and needs no build step. The pictures that came
with the Status set are tools/build_status_art.py's.

    python tools/build_story_figures.py
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game/assets/ui/art/characters"
HEIGHT = 350         # what the head-and-crown measures below are given in

# Pictures the owner drew one at a time: {id: (file, height kept)}.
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


if __name__ == "__main__":
    main()
