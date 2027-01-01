"""Build the depth maps that give the movies' paintings parallax.

Each painting gets a small greyscale picture of how near things are: black
is the sky, white is at the lens. CinematicPlayer slides the near parts
further than the far ones when its camera moves, so a still feels deep.
The layout of every painting is described by hand below, in its own pixels.

    python tools/build_cinematic_depth.py     -> game/assets/cinematics/depth/<name>.png
                                                 game/assets/cinematics/mist.png
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "game/assets"
OUT = ASSETS / "cinematics/depth"
SCALE = 2          # a depth map is half the painting's size
SOFT = 7.0         # blur, in painting pixels: no tear may show at an edge

# name: (picture, ground, [(shape, nearness)]). The ground is
#   ("plain", horizon)          open country: near at the foot, sky above
#   ("room", x, y, back)        walls, floor and ceiling running back to (x, y)
#   ("shaft",)                  a cutaway: nearer towards both sides
#   ("flat", nearness)          a table top
# A shape is a box (x0, y0, x1, y1) or a list of points.
_RETURN = (("plain", 150), [([(0, 0), (120, 0), (45, 105), (0, 190)], 0.95), ((80, 30, 262, 190), 0.28), ((48, 205, 195, 352), 0.72)])
PAINTINGS = {
    "s1_battlefield": ("cinematics/opening", ("plain", 150), [((0, 20, 112, 384), 0.85), ((565, 105, 688, 384), 0.85), ((408, 70, 494, 162), 0.06)]),
    "s2_rebuild": ("cinematics/opening", ("plain", 110), [((95, 55, 445, 235), 0.34), ((598, 15, 688, 384), 0.92)]),
    "s2_return": ("cinematics/opening", *_RETURN),
    "field_war": ("cinematics/opening", *_RETURN),
    "s2_scholars": ("cinematics/opening", ("room", 500, 200, 0.25), [((165, 20, 365, 260), 0.45), ((330, 225, 612, 312), 0.52)]),
    "s2_hall": ("cinematics/opening", ("room", 344, 205, 0.20), [((110, 198, 172, 318), 0.5), ((214, 196, 268, 302), 0.38), ((425, 200, 482, 302), 0.38), ((512, 196, 566, 320), 0.5), ((258, 240, 432, 304), 0.42)]),
    "s2_treaty": ("cinematics/opening", ("flat", 0.25), [([(232, 42), (456, 42), (482, 332), (206, 332)], 0.42), ((120, 0, 185, 96), 0.9), ((500, 0, 550, 100), 0.9), ((112, 240, 170, 322), 0.95), ((460, 58, 590, 190), 0.6)]),
    "s3_avelan": ("cinematics/opening", ("room", 280, 200, 0.20), [((518, 78, 645, 302), 0.42), ((130, 205, 312, 335), 0.62), ((325, 205, 482, 305), 0.42), ((552, 288, 688, 384), 0.95)]),
    "s3_draco": ("cinematics/opening", ("plain", 190), [((345, 20, 645, 205), 0.14), ((0, 125, 205, 384), 0.86), ((572, 175, 688, 384), 0.95)]),
    "s3_prudentia": ("cinematics/opening", ("room", 344, 215, 0.20), [((268, 0, 424, 285), 0.42), ((0, 268, 222, 384), 0.9), ((458, 268, 688, 384), 0.9)]),
    "s3_opulena": ("cinematics/opening", ("room", 340, 190, 0.25), [((196, 98, 335, 335), 0.58), ((378, 106, 504, 352), 0.6), ((330, 195, 405, 312), 0.58), ((0, 245, 196, 384), 0.82), ((532, 225, 688, 384), 0.85)]),
    "s4_descent": ("cinematics/opening", ("shaft",), []),
    "s4_chamber": ("cinematics/opening", ("room", 344, 200, 0.25), [((258, 192, 434, 292), 0.4), ((60, 88, 112, 300), 0.58), ((585, 88, 640, 300), 0.58), ((158, 140, 202, 275), 0.4), ((494, 100, 526, 275), 0.4)]),
    "s5_crest": ("cinematics/opening", ("room", 260, 190, 0.3), [([(268, 384), (288, 285), (250, 265), (242, 150), (262, 62), (345, 62), (345, 205), (405, 245), (418, 60), (500, 8), (602, 60), (640, 185), (688, 228), (688, 384)], 0.95)]),
    "view_city": ("cinematics/chapter_two", ("plain", 120), [([(0, 0), (518, 0), (72, 32), (72, 330), (305, 384), (0, 384)], 1.0), ((440, 55, 610, 120), 0.1)]),
    "view_arena": ("story", ("plain", 185), [((0, 20, 688, 200), 0.18), ([(0, 300), (160, 330), (344, 345), (540, 328), (688, 250), (688, 384), (0, 384)], 0.92), ((612, 0, 688, 100), 0.9)]),
    "azure": ("cinematics/visions", ("room", 344, 185, 0.25), [((148, 35, 224, 244), 0.5), ((446, 35, 522, 244), 0.5), ((58, 188, 136, 290), 0.75), ((566, 188, 644, 290), 0.75)]),
    "choir": ("cinematics/visions", ("room", 344, 190, 0.20), [((286, 175, 400, 300), 0.38), ((0, 285, 262, 384), 0.9), ((420, 285, 688, 384), 0.9)]),
    "eclipse": ("cinematics/visions", ("plain", 262), [((48, 20, 172, 215), 0.5), ((498, 75, 618, 262), 0.5), ((600, 30, 688, 160), 0.7)]),
    "ember": ("cinematics/visions", ("room", 344, 205, 0.20), [((256, 35, 404, 335), 0.5), ((590, 310, 688, 384), 0.95)]),
    "glass": ("cinematics/visions", ("room", 344, 215, 0.25), [((0, 0, 110, 320), 0.8), ((488, 118, 566, 304), 0.55), ((140, 225, 220, 300), 0.5)]),
    "verdant": ("cinematics/visions", ("room", 344, 205, 0.20), [((48, 185, 128, 325), 0.62), ((592, 170, 688, 384), 0.9)]),
}


def _ground(kind: tuple, w: int, h: int) -> np.ndarray:
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    if kind[0] == "plain":
        return np.clip((y - kind[1]) / (h - kind[1]), 0.0, 1.0) ** 0.85
    if kind[0] == "room":
        _, vx, vy, back = kind
        across = np.where(x < vx, (vx - x) / vx, (x - vx) / (w - vx))
        down = np.where(y < vy, (vy - y) / vy * 0.75, (y - vy) / (h - vy))
        return np.clip((np.maximum(across, down) - back) / (1.0 - back), 0.0, 1.0)
    if kind[0] == "shaft":
        return np.abs(x / w - 0.5) * 1.7
    return np.full((h, w), float(kind[1]))


def depth_map(size: tuple, kind: tuple, shapes: list) -> Image.Image:
    depth = _ground(kind, *size)
    for shape, nearness in shapes:
        mask = Image.new("L", size, 0)
        draw = ImageDraw.Draw(mask)
        if isinstance(shape, tuple):
            draw.rounded_rectangle(shape, 14, fill=255)
        else:
            draw.polygon(shape, fill=255)
        share = ndimage.gaussian_filter(np.asarray(mask, dtype=np.float64) / 255.0, 4.0)
        depth = depth * (1.0 - share) + nearness * share
    depth = ndimage.gaussian_filter(depth, SOFT, mode="nearest")
    picture = Image.fromarray((np.clip(depth, 0.0, 1.0) * 255).astype(np.uint8))
    return picture.resize((size[0] // SCALE, size[1] // SCALE), Image.BOX)


def mist() -> Image.Image:
    """A patch of drifting smoke that tiles in both directions."""
    rng = np.random.RandomState(23)
    size, total = 256, np.zeros((256, 256))
    for sigma, weight in ((26, 0.55), (12, 0.3), (5, 0.15)):
        layer = ndimage.gaussian_filter(rng.randn(size, size), (sigma * 0.55, sigma), mode="wrap")
        total += weight * layer / layer.std()
    share = np.clip((total - total.min()) / (total.max() - total.min()) * 1.5 - 0.35, 0.0, 1.0)
    return Image.fromarray((share * 255).astype(np.uint8))


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (folder, kind, shapes) in PAINTINGS.items():
        with Image.open(ASSETS / folder / f"{name}.png") as painting:
            size = painting.size
        depth_map(size, kind, shapes).save(OUT / f"{name}.png", optimize=True)
    mist().save(OUT.parent / "mist.png", optimize=True)
    print(f"Wrote {len(PAINTINGS)} depth maps and the mist")


if __name__ == "__main__":
    main()
