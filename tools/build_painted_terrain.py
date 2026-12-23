"""Build the painted-terrain inputs for locations with a "painted" block.

Deterministic (numpy + Pillow, fixed seeds), so the committed outputs can be
regenerated and diffed:

* fields_<location>.png  RGBA material fields, 8 px per tile, blurred so
  the terrain shader can threshold them into organic edges: R path (dirt
  or cobbles), G water, B forest, A tall grass. Collision still reads the
  map rows.
* noise.png              tileable fBm (R broad, G medium, B fine).
* <material>.png         seamless material textures made from the reviewed
  PixelLab sources in tools/painted_sources/: ground is quilted from patches
  joined along their least visible line, floorboards are relaid plank by plank.
* <prop>.png             transparent dressing props (shore rocks, shrubs,
  rugs, plants, wall decor), pre-blurred foreground foliage, and procedural
  candle bokeh; interior floor and horizontally wrapping wall faces.

    python tools/build_painted_terrain.py            everything
    python tools/build_painted_terrain.py --fields   only the maps' fields
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
LOCATIONS = ROOT / "game/world/locations.json"
SOURCES = ROOT / "tools/painted_sources"
OUT = ROOT / "game/assets/environment/painted"
PX_PER_TILE = 8
# Blur radius per channel in field pixels: wide enough to round path corners
# and shorelines, narrow enough that walkable tiles never read as water.
CHANNELS = (
    ("path", None, 8.0),
    ("water", "~=", 2.5),
    ("forest", "#", 5.0),
    ("tall_grass", "g", 4.0),
)
# City paving and canals are ruled: only softened enough to carry a kerb.
PAVED_SIGMA = 2.4
# Quilted materials: crop box within the PixelLab output, and the average
# colour the result settles on (the baked-in sunlight is evened out).
QUILTED = {
    "grass": ((0, 56, 256, 240), (57, 74, 36), 14.0),
    "dirt": ((96, 0, 256, 176), (156, 116, 74), 9.0),
    "tall_grass": ((0, 34, 256, 256), (62, 78, 34), 16.0),
}
QUILT_SIZE = 512
MATERIALS = [*QUILTED, "cobble", "cobble_moss", "wood_floor", "water"]
WATER = ((0, 0, 200, 200), 256)
# Clear runs of single boards in wood_floor.png: (x0, x1, y0, y1).
BOARDS = (
    (95, 207, 25, 46), (2, 122, 50, 69), (131, 254, 50, 69), (2, 170, 75, 98),
    (47, 186, 144, 163), (2, 87, 168, 187), (157, 254, 168, 187), (89, 238, 216, 232),
)


def _gaussian(values: np.ndarray, sigma: float) -> np.ndarray:
    radius = int(np.ceil(sigma * 3))
    offsets = np.arange(-radius, radius + 1)
    kernel = np.exp(-(offsets ** 2) / (2 * sigma * sigma))
    kernel /= kernel.sum()
    # Edge-extend so the map border neither fades nor wraps.
    padded = np.pad(values, radius, mode="edge")
    rows = np.apply_along_axis(lambda r: np.convolve(r, kernel, mode="valid"), 1, padded)
    return np.apply_along_axis(lambda c: np.convolve(c, kernel, mode="valid"), 0, rows)


def build_fields(location: dict) -> Image.Image:
    rows = location["rows"]
    height, width = len(rows), len(rows[0])
    channels = []
    path_symbols = location["painted"]["path_symbols"]
    paved = location["painted"]["path_material"] == "paving"
    for name, symbols, sigma in CHANNELS:
        symbols = symbols or path_symbols
        if paved and name in ("path", "water"):
            sigma = PAVED_SIGMA
        mask = np.array([[1.0 if c in symbols else 0.0 for c in row] for row in rows])
        mask = np.kron(mask, np.ones((PX_PER_TILE, PX_PER_TILE)))
        channels.append(np.clip(np.round(_gaussian(mask, sigma) * 255), 0, 255).astype(np.uint8))
    assert channels[0].shape == (height * PX_PER_TILE, width * PX_PER_TILE)
    return Image.fromarray(np.dstack(channels), "RGBA")


def _value_noise(size: int, cells: int, rng: np.random.RandomState) -> np.ndarray:
    lattice = rng.rand(cells, cells)
    coords = np.arange(size) * cells / size
    i0 = np.floor(coords).astype(int)
    t = coords - i0
    t = t * t * (3 - 2 * t)
    i1 = (i0 + 1) % cells
    top = lattice[i0][:, i0] * (1 - t)[None, :] + lattice[i0][:, i1] * t[None, :]
    bottom = lattice[i1][:, i0] * (1 - t)[None, :] + lattice[i1][:, i1] * t[None, :]
    return top * (1 - t)[:, None] + bottom * t[:, None]


def build_noise(size: int = 256) -> Image.Image:
    rng = np.random.RandomState(1901)
    out = []
    for base in (4, 12, 40):
        total = np.zeros((size, size))
        amplitude, weight = 1.0, 0.0
        for octave in range(4):
            total += _value_noise(size, base * 2 ** octave, rng) * amplitude
            weight += amplitude
            amplitude *= 0.5
        total /= weight
        total = (total - total.min()) / (total.max() - total.min())
        out.append(np.round(total * 255).astype(np.uint8))
    return Image.fromarray(np.dstack(out), "RGB")


def even_light(rgb: np.ndarray, sigma: float) -> np.ndarray:
    """Take out broad light and shade, channel by channel, keeping detail."""
    pad = int(sigma * 3)
    out = np.empty_like(rgb)
    for c in range(3):
        field = _gaussian(np.pad(rgb[:, :, c], pad, mode="reflect"), sigma)[pad:-pad, pad:-pad]
        out[:, :, c] = rgb[:, :, c] * rgb[:, :, c].mean() / np.maximum(field, 4.0)
    return np.clip(out, 0, 255)


def _cut(old: np.ndarray, new: np.ndarray) -> np.ndarray:
    """Mask (True = keep old, on the left) along the cheapest top-to-bottom
    path through two overlapping strips."""
    cost = ((old - new) ** 2).sum(axis=2)
    total = cost.copy()
    for y in range(1, len(cost)):
        left = np.concatenate([[np.inf], total[y - 1, :-1]])
        right = np.concatenate([total[y - 1, 1:], [np.inf]])
        total[y] += np.minimum(np.minimum(left, total[y - 1]), right)
    x = int(np.argmin(total[-1]))
    keep = np.zeros(cost.shape, dtype=bool)
    for y in range(len(cost) - 1, -1, -1):
        keep[y, :x] = True
        if y:
            lo = max(0, x - 1)
            x = lo + int(np.argmin(total[y - 1, lo:x + 2]))
    return keep


def _join(old: np.ndarray, new: np.ndarray) -> np.ndarray:
    return np.where(_cut(old, new)[:, :, None], old, new)


def quilt(src: np.ndarray, width: int, height: int, step: int, overlap: int, seed: int) -> np.ndarray:
    """A width x height texture that wraps both ways, sewn from patches of the
    source. Every seam follows the line where the pieces already agree, so
    nothing is cross-faded and stones and blades stay whole."""
    rng = np.random.RandomState(seed)
    one_row = src.shape[0] == height          # wall faces only repeat sideways
    patch_w, patch_h = step + overlap, height if one_row else step + overlap
    cloth = np.zeros((height if one_row else height + overlap, width + overlap, 3))
    for y in range(0, height, height if one_row else step):
        for x in range(0, width, step):
            best, best_cost = None, np.inf
            for _ in range(140):
                sy = rng.randint(0, src.shape[0] - patch_h + 1)
                sx = rng.randint(0, src.shape[1] - patch_w + 1)
                piece = src[sy:sy + patch_h, sx:sx + patch_w]
                cost = 0.0
                if x:
                    cost += ((cloth[y:y + patch_h, x:x + overlap] - piece[:, :overlap]) ** 2).sum()
                if y:
                    cost += ((cloth[y:y + overlap, x:x + patch_w] - piece[:overlap]) ** 2).sum()
                if cost < best_cost:
                    best, best_cost = piece, cost
            piece = best.copy()
            under = cloth[y:y + patch_h, x:x + patch_w]
            keep = np.zeros(piece.shape[:2], dtype=bool)
            if x:
                keep[:, :overlap] |= _cut(under[:, :overlap], piece[:, :overlap])
            if y:
                keep[:overlap] |= _cut(under[:overlap].swapaxes(0, 1), piece[:overlap].swapaxes(0, 1)).T
            under[:] = np.where(keep[:, :, None], under, piece)
    cloth[:, :overlap] = _join(cloth[:, width:], cloth[:, :overlap])
    cloth = cloth[:, :width]
    if not one_row:
        cloth[:overlap] = _join(cloth[height:].swapaxes(0, 1), cloth[:overlap].swapaxes(0, 1)).swapaxes(0, 1)
    return cloth[:height]


def build_ground(name: str) -> np.ndarray:
    (x0, y0, x1, y1), colour, sigma = QUILTED[name]
    src = np.asarray(Image.open(SOURCES / f"{name}.png").convert("RGB")).astype(np.float64)
    src = even_light(src[y0:y1, x0:x1], sigma)
    src = src * np.array(colour) / src.mean(axis=(0, 1))
    return quilt(src, QUILT_SIZE, QUILT_SIZE, 64, 28, len(name))


def without_moss(cobbles: np.ndarray) -> np.ndarray:
    """The same stones with bare mortar where moss grows between them."""
    green = cobbles[:, :, 1] - np.maximum(cobbles[:, :, 0], cobbles[:, :, 2])
    bare = np.clip((green - 4.0) / 8.0, 0.0, 1.0)[:, :, None]
    grey = cobbles.mean(axis=2, keepdims=True) * 0.30 + np.array([48.0, 47.0, 46.0])
    return cobbles * (1 - bare) + grey * bare


def build_boards(width: int = 512, height: int = 256, rows: int = 10) -> np.ndarray:
    """Floorboards relaid from single boards of the source: long, staggered,
    each its own shade, with a groove, a lit edge and two nails at each end."""
    src = np.asarray(Image.open(SOURCES / "wood_floor.png").convert("RGB")).astype(np.float64)
    rng = np.random.RandomState(5)
    lay = np.zeros((height, width, 3))
    walnut = np.array([116.0, 72.0, 43.0])
    edges = np.round(np.linspace(0, height, rows + 1)).astype(int)
    for row in range(rows):
        top, tall = edges[row], edges[row + 1] - edges[row]
        start = rng.randint(0, 120) + (row % 2) * 60
        ends = [0]
        while width - ends[-1] > 210:
            ends.append(ends[-1] + rng.randint(104, 166))
        ends.append(width)
        for a, b in zip(ends, ends[1:]):
            long = b - a
            x0, x1, y0, y1 = BOARDS[rng.randint(len(BOARDS))]
            board = even_light(src[y0:y1, x0:x1], 7.0)
            board = board * walnut / board.mean(axis=(0, 1))
            board = walnut + (board - walnut) * 0.8
            image = Image.fromarray(np.clip(board, 0, 255).astype(np.uint8)).resize((long, tall), Image.BICUBIC)
            board = np.asarray(image).astype(np.float64)[:, :: rng.choice([-1, 1])]
            board = board * rng.uniform(0.84, 1.10) * np.array([1.0, rng.uniform(0.97, 1.03), rng.uniform(0.92, 1.05)])
            board[0] *= 1.16
            board[-3] *= 0.80
            board[-2:] *= 0.36
            board[:, 0] *= 1.10
            board[:, -2:] *= 0.36
            for nx in (5, long - 8):
                for ny in (6, tall - 9):
                    board[ny:ny + 2, nx:nx + 2] *= 0.45
            lay[top:top + tall, (np.arange(a, b) + start) % width] = board
    return lay


def build_partition(boards: np.ndarray, tiles: int = 5) -> Image.Image:
    """A timber wall seen end on, dividing a room from its back wall forward:
    the dark top it shows from above, its lit front post, and its shade on
    the floor to the right. Four pixels to one in game."""
    wide, post, shade = 40, 128, 26
    tall = tiles * 64 + 128
    rgba = np.zeros((tall, wide + shade, 4))
    timber = np.tile(boards.swapaxes(0, 1), (2, 1, 1))      # boards on end
    top = timber[:tall - post, :wide] * 0.42
    top[:, :3] += np.array([42.0, 29.0, 16.0])
    top[:, -3:] += np.array([20.0, 14.0, 8.0])
    front = timber[60:60 + post, 26:26 + wide] * 0.95
    front *= np.linspace(1.05, 0.55, post)[:, None, None]
    front[:7] = np.array([134.0, 92.0, 56.0])               # the beam's lit edge
    front[7:10] *= 0.4
    front[-9:] *= 0.55
    front[:, :3] *= 0.6
    front[:, -3:] *= 0.5
    rgba[:tall - post, :wide, :3] = top
    rgba[tall - post:, :wide, :3] = front
    rgba[:, :wide, 3] = 255
    fall = np.linspace(105, 0, shade)[None, :]
    rgba[128:, wide:, 3] = fall
    rgba[128:, wide:, :3] = (8, 5, 9)
    rgba[-10:, wide:, 3] *= np.linspace(1, 0, 10)[:, None]
    return Image.fromarray(np.clip(np.round(rgba), 0, 255).astype(np.uint8))


def woven(rug: Image.Image) -> Image.Image:
    """The rug with a plain ribbed centre: the source paints it in soft
    squares, which read as floor tiles once the rug is in a room."""
    rgba = np.asarray(rug).astype(np.float64).copy()
    h, w = rgba.shape[:2]
    x0, y0, x1, y1 = 26, 24, w - 26, h - 26
    field = rgba[y0:y1, x0:x1, :3]
    ys, xs = np.mgrid[y0:y1, x0:x1]
    thread = 1.0 + 0.07 * np.sin(ys * np.pi / 2 + 0.4) + 0.04 * np.where((xs + ys) % 4 < 2, 1, -1)
    rim = np.minimum(np.minimum(xs - x0, x1 - 1 - xs), np.minimum(ys - y0, y1 - 1 - ys))
    shade = 1.0 - 0.22 * np.exp(-rim / 5.0)
    rgba[y0:y1, x0:x1, :3] = field.mean(axis=(0, 1)) * 1.12 * (thread * shade)[:, :, None]
    return Image.fromarray(np.clip(np.round(rgba), 0, 255).astype(np.uint8))


def dyed(rug: Image.Image, order: tuple, gain: tuple) -> Image.Image:
    """The rug in another colour: its navy wool is redyed, its gold kept."""
    rgba = np.asarray(rug).astype(np.float64)
    wool = np.clip((rgba[:, :, 2] - rgba[:, :, 0] + 2) / 12.0, 0, 1)[:, :, None]
    new = rgba[:, :, list(order)] * np.array(gain)
    out = np.dstack([rgba[:, :, :3] * (1 - wool) + new * wool, rgba[:, :, 3]])
    return Image.fromarray(np.clip(np.round(out), 0, 255).astype(np.uint8))


def make_seamless(image: Image.Image, size: int) -> Image.Image:
    """Blend four half-rolled copies so every edge wraps.

    Each copy is weighted to zero along its own seams (the image edges for
    the original, the centre lines for the rolled copies), so no seam from
    any copy survives into the result.
    """
    src = np.asarray(image.convert("RGB").resize((size, size), Image.LANCZOS)).astype(np.float64)
    half = size // 2
    phase = np.pi * (np.arange(size) + 0.5) / size
    edge = np.sin(phase) ** 2      # zero at the image edges
    centre = np.cos(phase) ** 2    # zero along the centre line
    total = np.zeros_like(src)
    for shift_y, wy in ((0, edge), (half, centre)):
        for shift_x, wx in ((0, edge), (half, centre)):
            copy = np.roll(src, (shift_y, shift_x), axis=(0, 1))
            total += copy * np.outer(wy, wx)[:, :, None]
    # edge + centre == 1, so the four weights already sum to one.
    return Image.fromarray(np.clip(np.round(total), 0, 255).astype(np.uint8), "RGB")


# Transparent props: (file, crop box, edge feather px, blur sigma px, rounded).
# "Rounded" props were generated as a full bed of foliage; an irregular
# elliptical silhouette turns them into a single free-standing shrub.
PROPS = {
    "rocks": ("rocks.png", (0, 0, 138, 112), 10, 0.0, False),
    "bush": ("bush.png", None, 6, 0.0, True),
    "leaves_blur": ("leaves.png", None, 0, 3.2, False),
    "rug": ("rug.png", (26, 12, 232, 148), 2, 0.0, False),
    "plant": ("plant.png", None, 0, 0.0, False),
    "sconce": ("sconce.png", None, 0, 0.0, False),
    "banner": ("banner.png", None, 0, 0.0, False),
    "window": ("window.png", None, 0, 0.0, False),
}
# Back-wall faces wrap horizontally only; their height maps to the wall.
WALL = (0, 0, 184, 128)      # stone only: the source ends in a timber post


def build_prop(image: Image.Image, box, feather: int, sigma: float, rounded: bool = False) -> Image.Image:
    """Crop, fade cut-off edges into the ground, optionally round the
    silhouette and optionally blur (premultiplied, so blurred foliage keeps
    clean dark-free edges)."""
    if box is not None:
        image = image.crop(box)
    rgba = np.asarray(image.convert("RGBA")).astype(np.float64) / 255.0
    if rounded:
        h, w = rgba.shape[:2]
        ys, xs = np.mgrid[0:h, 0:w]
        angle = np.arctan2(ys - h * 0.58, xs - w / 2)
        rng = np.random.RandomState(7)
        wobble = sum(rng.rand() * 0.06 * np.sin(k * angle + rng.rand() * 6.28) for k in (3, 5, 7, 11))
        radius = np.hypot((xs - w / 2) / (w * 0.5), (ys - h * 0.58) / (h * 0.52))
        rgba[:, :, 3] *= np.clip((1.0 + wobble - radius) / 0.08, 0.0, 1.0)
    if feather:
        # Fade every cut-off edge (generated props run to the canvas edge),
        # strongest along the bottom where the prop meets the ground.
        h, w = rgba.shape[:2]
        ys, xs = np.arange(h)[:, None], np.arange(w)[None, :]
        side = np.minimum(xs, w - 1 - xs) / (feather * 1.5)
        rim = np.minimum(np.minimum(ys / (feather * 1.5), (h - 1 - ys) / feather), side)
        rgba[:, :, 3] *= np.clip(rim, 0.0, 1.0)
    if sigma > 0:
        pad = int(np.ceil(sigma * 3))
        rgba = np.pad(rgba, ((pad, pad), (pad, pad), (0, 0)))
        alpha = rgba[:, :, 3:4]
        colour = _blur_stack(rgba[:, :, :3] * alpha, sigma)
        alpha = _blur_stack(alpha, sigma)
        rgba = np.concatenate([np.where(alpha > 1e-4, colour / np.maximum(alpha, 1e-4), 0.0), alpha], axis=2)
    return Image.fromarray(np.clip(np.round(rgba * 255), 0, 255).astype(np.uint8), "RGBA")


def build_bokeh(size: int = 160) -> Image.Image:
    """Out-of-focus candle glints for the interior foreground layer."""
    rng = np.random.RandomState(23)
    ys, xs = np.mgrid[0:size, 0:size]
    rgba = np.zeros((size, size, 4))
    for _ in range(9):
        cx, cy, r = rng.uniform(20, size - 20), rng.uniform(20, size - 20), rng.uniform(7, 18)
        disc = np.clip((r - np.hypot(xs - cx, ys - cy)) / 4.0, 0.0, 1.0) * rng.uniform(0.35, 0.8)
        colour = np.array([1.0, rng.uniform(0.62, 0.8), rng.uniform(0.3, 0.45)])
        rgba[:, :, :3] = rgba[:, :, :3] * (1 - disc[:, :, None]) + colour * disc[:, :, None]
        rgba[:, :, 3] = np.maximum(rgba[:, :, 3], disc)
    rgba[:, :, 3] = _gaussian(rgba[:, :, 3], 2.0)
    return Image.fromarray(np.clip(np.round(rgba * 255), 0, 255).astype(np.uint8), "RGBA")


def _blur_stack(values: np.ndarray, sigma: float) -> np.ndarray:
    return np.dstack([_gaussian(values[:, :, c], sigma) for c in range(values.shape[2])])


def main(only_fields: bool = False) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    locations = json.loads(LOCATIONS.read_text())["locations"]
    for key in sorted(locations):
        if "painted" in locations[key]:
            build_fields(locations[key]).save(OUT / f"fields_{key}.png", optimize=True)
            battle = locations[key].get("battle_background")
            if battle:
                # The battle stage reuses the location's painted look.
                staged = {"rows": battle["rows"], "painted": locations[key]["painted"]}
                build_fields(staged).save(OUT / f"fields_{key}_battle.png", optimize=True)
    if only_fields:
        return
    build_noise().save(OUT / "noise.png", optimize=True)
    def save(rgb: np.ndarray, name: str) -> None:
        Image.fromarray(np.clip(np.round(rgb), 0, 255).astype(np.uint8)).save(OUT / f"{name}.png", optimize=True)

    for name in QUILTED:
        save(build_ground(name), name)
    # The cobbles were painted to tile, so they are used whole.
    cobbles = np.asarray(Image.open(SOURCES / "cobble.png").convert("RGB")).astype(np.float64)
    save(cobbles, "cobble_moss")
    save(without_moss(cobbles), "cobble")
    boards = build_boards()
    save(boards, "wood_floor")
    build_partition(boards).save(OUT / "partition.png", optimize=True)
    box, size = WATER
    make_seamless(Image.open(SOURCES / "water.png").crop(box), size).save(OUT / "water.png", optimize=True)
    wall = np.asarray(Image.open(SOURCES / "stone_wall.png").convert("RGB").crop(WALL)).astype(np.float64)
    # One lamp lit the source from the right: level each course sideways.
    along = np.stack([_gaussian(np.tile(wall[:, :, c].mean(axis=0), (3, 1)), 30.0)[1] for c in range(3)], axis=1)
    wall = wall * wall.mean(axis=(0, 1)) / along[None]
    for c in range(3):
        side = _gaussian(np.pad(wall[:, :, c], 48, mode="reflect"), 16.0)[48:-48, 48:-48]
        wall[:, :, c] *= side.mean(axis=1, keepdims=True) / side
    save(quilt(wall, 512, 128, 64, 32, 8), "stone_wall")
    build_bokeh().save(OUT / "bokeh_warm.png", optimize=True)
    for name, (file, box, feather, sigma, rounded) in sorted(PROPS.items()):
        build_prop(Image.open(SOURCES / file), box, feather, sigma, rounded).save(OUT / f"{name}.png", optimize=True)
    rug = woven(Image.open(OUT / "rug.png").convert("RGBA"))
    rug.save(OUT / "rug.png", optimize=True)
    dyed(rug, (2, 0, 0), (1.30, 0.66, 0.70)).save(OUT / "rug_red.png", optimize=True)
    dyed(rug, (0, 2, 0), (0.95, 0.98, 0.82)).save(OUT / "rug_green.png", optimize=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--fields", action="store_true", help="only the material fields of the maps")
    main(parser.parse_args().fields)
