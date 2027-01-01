"""Build the opening movie's game assets from reviewed PixelLab sources.

Sources live in tools/cinematic_sources/opening/:

* <key>.png          a chosen still (688x384, or 384x688 for the descent) or
                     a transparent element sprite;
* <key>/NN.png       the frames of an animated element (animate_image
                     output; frame 00 is the input pose and is skipped).

Writes, deterministically, to game/assets/cinematics/opening/:

* <key>.png          stills and sprites, unchanged except that a pale
                     border frame left by the generator is trimmed;
* <key>.png + .json  animated elements as one row of frames plus a sidecar
                     (frame_width, frame_height, frame_count).

* hill, field_war, host_left, host_right, banner_*   the war in silhouette,
                     composed here from the stills above and the battle cast.

The timeline that places them is authored by hand in
game/data/cinematics/opening_the_last_accord.json.

    python tools/build_cinematic.py
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "tools/cinematic_sources/opening"
OUT = ROOT / "game/assets/cinematics/opening"
CAST = ROOT / "game/assets/battle/cast"


def _save(image: Image.Image, path: Path) -> None:
    # Strip ancillary chunks so a rebuild is byte-identical.
    image.save(path, optimize=True)


def _trim_pale_border(image: Image.Image) -> Image.Image:
    """Drop edge rows/columns the generator left near-white (a 1-3 px frame
    some outputs carry), so a camera at the edge never shows a white line."""
    rgba = np.asarray(image)
    pale = (rgba[..., :3].min(axis=2) > 225) & (rgba[..., 3] > 0)
    left, top, right, bottom = 0, 0, rgba.shape[1], rgba.shape[0]
    # Columns go at a lower share: one output left a pale strip down only
    # part of an edge. Rows keep the stricter test, so a bright sky stays.
    while left < right - 1 and pale[:, left].mean() > 0.2:
        left += 1
    while right > left + 1 and pale[:, right - 1].mean() > 0.2:
        right -= 1
    while top < bottom - 1 and pale[top].mean() > 0.5:
        top += 1
    while bottom > top + 1 and pale[bottom - 1].mean() > 0.5:
        bottom -= 1
    return image.crop((left, top, right, bottom))


def build_still(path: Path) -> None:
    _save(_trim_pale_border(Image.open(path).convert("RGBA")), OUT / path.name)


def build_strip(folder: Path) -> dict:
    frames = [Image.open(p).convert("RGBA") for p in sorted(folder.glob("*.png"))][1:]
    w, h = frames[0].size
    strip = Image.new("RGBA", (w * len(frames), h))
    for i, frame in enumerate(frames):
        strip.paste(frame, (i * w, 0))
    _save(strip, OUT / f"{folder.name}.png")
    sidecar = {"frame_width": w, "frame_height": h, "frame_count": len(frames)}
    (OUT / f"{folder.name}.json").write_text(json.dumps(sidecar, indent=2) + "\n")
    return sidecar


# ── The war, in silhouette ───────────────────────────────────────────────

INK = (15, 10, 18)
# The four banners hanging in the Accord's hall, as they were once carried.
BANNERS = {
    "avelan": [(70, 0), (113, 0), (113, 139), (92, 178), (70, 137)],
    "draco": [(207, 38), (221, 46), (236, 47), (236, 163), (222, 193), (206, 163)],
    "prudentia": [(454, 49), (469, 47), (484, 39), (484, 165), (469, 192), (454, 165)],
    "opulena": [(575, 0), (617, 0), (617, 140), (595, 176), (575, 140)],
}
LEFT_HOST = [("route01_challenger", "idle"), ("danfor", "idle"), ("garrick", "idle"), ("route01_squire", "idle"),
             ("almyra", "idle"), ("riven_raider", "attack"), ("marek", "idle"), ("assessor", "idle")]
RIGHT_HOST = [("unbound_mercenary", "idle"), ("hexbound_adept", "idle"), ("route01_rowan", "idle"), ("rin", "idle"),
              ("danfor", "attack"), ("wick", "attack"), ("garrick", "attack"), ("unbound_mercenary", "attack")]


def _shape(sheet: str, state: str) -> Image.Image:
    """One fighter's outline, cut to its own size."""
    info = json.loads((CAST / f"{sheet}.json").read_text())
    clip = info["states"][state]
    frame = clip["start"] + (clip["count"] // 2 if state == "attack" else 0)
    w, h, columns = info["frame_width"], info["frame_height"], info["columns"]
    x, y = frame % columns * w, frame // columns * h
    with Image.open(CAST / f"{sheet}.png") as image:
        alpha = image.convert("RGBA").crop((x, y, x + w, y + h)).getchannel("A")
    return alpha.crop(alpha.getbbox())


# Pillow draws slanted lines and filled shapes a pixel differently from one
# version to the next, so the armies' spears and flags are drawn by the row.
def _spear(draw: ImageDraw.ImageDraw, foot: tuple, tip: tuple, wide: int) -> None:
    for y in range(round(tip[1]), round(foot[1]) + 1):
        x = round(tip[0] + (foot[0] - tip[0]) * (y - tip[1]) / (foot[1] - tip[1]))
        draw.rectangle([x, y, x + wide - 1, y], fill=255)


def _fill(draw: ImageDraw.ImageDraw, corners: list) -> None:
    for y in range(round(min(c[1] for c in corners)), round(max(c[1] for c in corners))):
        crossings = sorted(
            a[0] + (b[0] - a[0]) * (y + 0.5 - a[1]) / (b[1] - a[1])
            for a, b in zip(corners, corners[1:] + corners[:1]) if (a[1] <= y + 0.5) != (b[1] <= y + 0.5))
        for left, right in zip(crossings[::2], crossings[1::2]):
            if round(right) > round(left):
                draw.rectangle([round(left), y, round(right) - 1, y], fill=255)


def build_host(name: str, members: list, seed: int, flip: bool) -> None:
    """An army seen against the sky: three ranks, the far ones in the haze,
    with spears and pennants standing over their heads."""
    rng = np.random.RandomState(seed)
    shapes = [_shape(*member) for member in members]
    w, h = 560, 190
    picture = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for rank, (foot, tall, haze) in enumerate([(128, 34, (92, 44, 44)), (150, 46, (52, 26, 32)), (186, 66, INK)]):
        alpha = Image.new("L", (w, h), 0)
        draw = ImageDraw.Draw(alpha)
        # The ranks thin out towards the enemy.
        x, edge = -10.0, w - 90 + rank * 30
        while x < edge:
            size = tall * (0.92 + rng.rand() * 0.16)
            shape = shapes[rng.randint(len(shapes))]
            shape = shape.resize((max(1, round(shape.width * size / shape.height)), round(size)), Image.LANCZOS)
            top = round(foot - size + rng.rand() * 3)
            alpha.paste(255, (round(x), top), shape)
            if rng.rand() < 0.62:
                lean = (rng.rand() - 0.3) * tall * 0.35
                tip = (x + shape.width * 0.5 + lean, top - tall * (0.35 + rng.rand() * 0.55))
                _spear(draw, (x + shape.width * 0.5, foot - 4), tip, 1 + rank // 2)
                if rng.rand() < 0.24:
                    fly = tall * (0.5 + rng.rand() * 0.3)
                    flag = [(0, 0), (-fly, 0.12), (-fly * 0.8, 0.24), (-fly, 0.36), (-1, 0.34)]
                    _fill(draw, [(tip[0] + dx, tip[1] + tall * down) for dx, down in flag])
            x += shape.width * (0.42 + rng.rand() * 0.25)
        _fill(draw, [(0, foot - 5), (edge, foot - 3), (w, foot + 6), (w, h), (0, h)])
        picture.paste(Image.new("RGBA", (w, h), (*haze, 255)), (0, 0), alpha)
    _save(picture.transpose(Image.FLIP_LEFT_RIGHT) if flip else picture, OUT / f"{name}.png")


def build_hill() -> None:
    """The near slope the first Duelist stands on: a dark rise, grass along
    its edge and the sunset caught on the blades."""
    rng = np.random.RandomState(7)
    w, h = 760, 230
    picture = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(picture)
    x = np.arange(w)
    crest = 92 - 52 * np.exp(-(((x - 250) / 170.0) ** 2)) + 7 * np.sin(x / 47.0) + 3 * np.sin(x / 13.0) + (x / w) * 26
    for at in range(w):
        draw.line([(at, crest[at]), (at, h)], fill=(*INK, 255))
    for _ in range(1500):
        at = rng.randint(4, w - 4)
        deep = rng.rand() ** 2 * 60
        tall, lean = 4 + rng.rand() * 9, (rng.rand() - 0.25) * 6
        lit = max(0.0, 1.0 - deep / 14.0) * rng.rand()
        ink = tuple(int(a + (b - a) * lit * 0.55) for a, b in zip(INK, (232, 150, 88)))
        root = crest[at] + deep + 2
        draw.line([(at, root), (at + lean, root - tall)], fill=(*ink, 255))
    _save(picture, OUT / "hill.png")


def build_field_war() -> None:
    """The valley of the homecoming, years before it: the same painting under
    smoke, with the fires of the village for its only warm light."""
    image = Image.open(OUT / "s2_return.png").convert("RGB")
    rgb = np.asarray(image, dtype=np.float64) / 255.0
    h, w = rgb.shape[:2]
    grey = (rgb @ np.array([0.30, 0.55, 0.15]))[..., None]
    graded = (rgb * 0.45 + grey * 0.55) * np.array([1.02, 0.46, 0.40]) * 0.92
    rng = np.random.RandomState(41)
    smoke = np.zeros((h, w))
    for cells, weight in ((5, 0.5), (11, 0.3), (23, 0.2)):
        lattice = Image.fromarray((rng.rand(cells, cells * 2) * 255).astype(np.uint8))
        smoke += np.asarray(lattice.resize((w, h), Image.BICUBIC), dtype=np.float64) / 255.0 * weight
    rise = np.clip(1.15 - np.arange(h)[:, None] / (h * 0.62), 0.0, 1.0)
    veil = (np.clip((smoke - 0.38) * 2.2, 0.0, 1.0) * rise * 0.72)[..., None]
    graded = graded * (1 - veil) + np.array([0.125, 0.06, 0.08]) * veil
    _save(Image.fromarray((np.clip(graded, 0, 1) * 255).astype(np.uint8)), OUT / "field_war.png")


def build_banners() -> None:
    hall = Image.open(OUT / "s2_hall.png").convert("RGB")
    for name, outline in BANNERS.items():
        mask = Image.new("L", hall.size, 0)
        ImageDraw.Draw(mask).polygon(outline, fill=255)
        xs, ys = [p[0] for p in outline], [p[1] for p in outline]
        box = (min(xs), min(ys), max(xs) + 1, max(ys) + 1)
        cloth = hall.crop(box).convert("RGBA")
        # Out of the hall's gloom and into the sunset.
        lit = np.asarray(cloth.convert("RGB"), dtype=np.float64) * np.array([1.9, 1.62, 1.5]) + np.array([10, 4, 2])
        cloth = Image.fromarray(np.clip(lit, 0, 255).astype(np.uint8)).convert("RGBA")
        cloth.putalpha(mask.crop(box))
        cloth = cloth.resize((46, 190), Image.LANCZOS)
        picture = Image.new("RGBA", (64, 420), (0, 0, 0, 0))
        draw = ImageDraw.Draw(picture)
        draw.rectangle([30, 6, 33, 419], fill=(*INK, 255))
        draw.polygon([(28, 10), (32, 0), (36, 10)], fill=(214, 168, 92, 255))
        picture.alpha_composite(cloth, (9, 18))
        draw.rectangle([5, 15, 58, 18], fill=(*INK, 255))
        for end in (4, 57):
            draw.rectangle([end, 13, end + 3, 20], fill=(214, 168, 92, 255))
        _save(picture, OUT / f"banner_{name}.png")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for path in sorted(SOURCES.glob("*.png")):
        build_still(path)
    for folder in sorted(p for p in SOURCES.iterdir() if p.is_dir()):
        build_strip(folder)
    build_hill()
    build_field_war()
    build_banners()
    build_host("host_left", LEFT_HOST, 1901, False)
    build_host("host_right", RIGHT_HOST, 1907, True)


if __name__ == "__main__":
    main()
