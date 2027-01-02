"""Map figures put together from finished art, where a change of colour alone
cannot make somebody: a face under a hood, a knight's own helm on a suit of
plate. Each takes one standing frame (RGBA) and its facing (down, up, east,
west). Used by rerender_overworld_sheets.py (DETAILS).
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from recolour import dress, to_hsv

PORTRAITS = Path(__file__).resolve().parents[1] / "docs/visual_refs/status_art_2027_01/portraits"
GOLD = np.array([(112, 72, 38), (190, 136, 62), (236, 192, 112)], float)
INK = np.array((20, 14, 24), float)


def _grown(mask: np.ndarray, by: int) -> np.ndarray:
    """The mask with `by` more pixels all round (fewer, when negative)."""
    image = Image.fromarray(mask.astype(np.uint8) * 255)
    size = 2 * abs(by) + 1
    return np.asarray(image.filter(ImageFilter.MaxFilter(size) if by > 0 else ImageFilter.MinFilter(size))) > 127


def _smooth(values: np.ndarray, radius: float) -> np.ndarray:
    image = Image.fromarray((values * 255).clip(0, 255).astype(np.uint8))
    return np.asarray(image.filter(ImageFilter.GaussianBlur(radius)), float) / 255.0


def _joined(mask: np.ndarray, seed: tuple[int, int]) -> np.ndarray:
    """The part of the mask that holds `seed`."""
    found = np.zeros_like(mask)
    found[seed] = mask[seed]
    while True:
        wider = _grown(found, 1) & mask
        if (wider == found).all():
            return found
        found = wider


def _measure(rgba: np.ndarray) -> tuple:
    """Solid pixels, the head's top row, the height, and x, y, share-of-height grids."""
    solid = rgba[:, :, 3] >= 128
    rows = np.flatnonzero(solid.any(axis=1))
    top, height = int(rows[0]), int(rows[-1] - rows[0] + 1)
    ys, xs = np.mgrid[0:rgba.shape[0], 0:rgba.shape[1]]
    return solid, top, height, xs, ys, (ys - top) / height


def _laid(canvas: np.ndarray, piece: Image.Image, at: tuple[float, float]) -> np.ndarray:
    """`piece` on an empty sheet the size of `canvas`, its corner at `at`."""
    sheet = Image.new("RGBA", (canvas.shape[1], canvas.shape[0]))
    sheet.paste(piece, (round(at[0]), round(at[1])))
    return np.asarray(sheet).astype(float)


# Somebody else's face, with the hair and scarf of the Cutter's portrait, at
# the size everybody else's is. Where the eyes are on the donor's frame, per
# facing, and where they sit in the opening of the hood (share of its size).
FACE = {"from": "sorrel",
        "steps": [dict(rows=(0.0, 0.47), hues=(2, 29), sats=(0.52, 1.0), values=(0.04, 0.80), new_hue=284, sat=0.50, value=0.72),
                  dict(rows=(0.20, 0.60), hues=(44, 120), sats=(0.18, 1.0), values=(0.04, 1.0), new_hue=282, sat=0.75, value=0.85),
                  dict(rows=(0.34, 0.60), hues=(0, 360), sats=(0.0, 0.26), values=(0.10, 1.0), new_hue=280, sat=2.6, value=0.42)],
        "eyes": {"down": (103.5, 63.0), "east": (113.0, 56.0), "west": (80.0, 56.0)},
        "sit": {"down": (0.50, 0.56), "east": (0.66, 0.56), "west": (0.34, 0.56)}}
# The plain hood is drawn on a far smaller head than the rest of the cast has:
# how wide it should be, and how much taller, as a share of the figure.
HOOD_WIDE = {"down": 0.58, "up": 0.56, "east": 0.50, "west": 0.50}
HOOD_TALL = 1.30
NECK = 0.395


def _opening(rgba: np.ndarray) -> np.ndarray:
    """The dark of the hood, which its eyes look out of."""
    solid, _top, _height, xs, ys, down = _measure(rgba)
    shade = to_hsv(rgba[:, :, :3] / 255.0)
    head = solid & (down > 0.08) & (down < 0.40)
    dark = head & (shade[:, :, 2] < 0.20) & _grown(solid, -4)
    glow = head & (shade[:, :, 2] > 0.5) & (down > 0.16) & (down < 0.30) & _grown(dark, 3)
    middle = (int(ys[glow].mean()), int(xs[glow].mean()))
    near = np.argwhere(dark)
    seed = tuple(near[np.abs(near - middle).sum(axis=1).argmin()])
    opening = _joined(_grown(_grown(dark | glow, 2), -2) & head, seed)
    return _joined((_smooth(opening, 7) > 0.56) & opening & (ys < ys[opening].max() - 3), seed)


def _larger_head(rgba: np.ndarray, opening: np.ndarray, facing: str) -> tuple[np.ndarray, np.ndarray]:
    """The same figure with its head at the cast's size and its cloak that much
    shorter, so it stands as tall as before; and the hood's opening with it."""
    solid, top, height, xs, _ys, down = _measure(rgba)
    neck = top + round(height * NECK)
    marked = rgba.copy()
    marked[:, :, 3] = np.where(solid, 255, 0)
    flag = np.zeros_like(rgba)
    flag[opening] = 255
    columns = xs[solid & (down < NECK - 0.06)]
    left, right = int(columns.min()), int(columns.max()) + 1
    middle = (left + right) / 2
    across = HOOD_WIDE[facing] * height / (right - left)
    tall = round((neck - top) * HOOD_TALL)
    foot = top + height

    def part(image, box, size):
        return Image.fromarray(image, "RGBA").crop(box).resize(size, Image.LANCZOS)

    wide = rgba.shape[1]
    cloak_from = neck - round(height * 0.05)
    cloak = part(marked, (0, cloak_from, wide, foot), (wide, foot - top - tall + round(height * 0.07)))
    # A hood's lowest folds spread over the shoulders; its sides do not reach past them.
    reach = (right - left) // 2 + 8
    box = (round(middle) - reach, top, round(middle) + reach, neck)
    size = (round(2 * reach * across), tall)
    at = (round(middle - size[0] / 2), top)
    sheet = Image.new("RGBA", (wide, rgba.shape[0]))
    sheet.paste(cloak, (0, foot - cloak.height))
    hood = part(marked, box, size)
    clear = np.array(hood)
    kept = clear[:, :, 3] >= 128
    # Below the cheeks the hood rounds in under the chin; the shoulders beside
    # it are the cloak's.
    hy, hx = np.mgrid[0:size[1], 0:size[0]]
    fall = ((hy / size[1] - 0.66) / 0.34).clip(0, 1)
    kept &= np.abs(hx - size[0] / 2) < HOOD_WIDE[facing] * height / 2 * np.sqrt(1 - 0.72 * fall ** 2)
    rim = np.pad(kept, 1)
    rim = (rim & ~_grown(rim, -2))[1:-1, 1:-1] & (fall > 0)
    clear[rim, :3] = (clear[rim, :3] * 0.30).astype(np.uint8)
    clear[:, :, 3] = np.where(kept, 255, 0)
    hood = Image.fromarray(clear, "RGBA")
    sheet.paste(hood, at, hood)
    out = np.array(sheet)
    out[:, :, 3] = np.where(out[:, :, 3] >= 128, 255, 0)
    mark = Image.new("RGBA", sheet.size)
    mark.paste(part(flag, box, size), at)
    return out, (np.asarray(mark)[:, :, 3] >= 128) & (out[:, :, 3] >= 128)


def embroidered_hood(rgba: np.ndarray, facing: str) -> np.ndarray:
    """A hooded cloak edged in gold, with a face under the hood."""
    from rerender_overworld_sheets import _frames
    opening = _opening(rgba) if facing != "up" else np.zeros(rgba.shape[:2], bool)
    rgba, opening = _larger_head(rgba, opening, facing)
    out = rgba.astype(float)
    solid, top, height, xs, ys, down = _measure(rgba)
    shade = to_hsv(out[:, :, :3] / 255.0)
    violet = solid & (shade[:, :, 0] > 240) & (shade[:, :, 0] < 310) & (shade[:, :, 2] > 0.13)
    # The legs under the cloak are a brighter violet and tan than it is.
    bright = solid & (down > 0.78) & (shade[:, :, 2] > 0.13) & ((shade[:, :, 1] > 0.56) | (shade[:, :, 0] < 60))
    legs = (_smooth(bright, 4) > 0.30) & (down > 0.78)
    edge = np.zeros_like(solid)
    if facing != "up":
        edge |= _grown(opening, 4) & ~opening & solid
        left, right, low, high = xs[opening].min(), xs[opening].max(), ys[opening].min(), ys[opening].max()
        donor = _frames(FACE["from"])[facing][0]
        frame = dress(Image.fromarray(donor, "RGBA"), FACE["steps"])
        # A little over the cast's own size: the hood hides the hair around it.
        scale = 1.16 * height / _measure(donor)[2]
        frame = frame.resize((round(frame.width * scale), round(frame.height * scale)), Image.LANCZOS)
        eye, sit = FACE["eyes"][facing], FACE["sit"][facing]
        face = _laid(rgba, frame, (left + sit[0] * (right - left) - eye[0] * scale, low + sit[1] * (high - low) - eye[1] * scale))
        seen = opening & (face[:, :, 3] >= 128)
        out[opening, :3] = (24, 15, 32)
        out[seen, :3] = face[seen, :3]
        # The hood keeps the light off the brow and the sides of the face.
        fall = (0.80 + 0.50 * (_smooth(opening, 4) - 0.5)) * (0.84 + 0.26 * ((ys - low) / (high - low)).clip(0, 0.5) / 0.5)
        out[opening, :3] *= fall.clip(0.35, 1.0)[opening, None]
    cloak = violet & (down > 0.50) & (down < 0.93) & ~legs
    feet = {int(x): int(np.flatnonzero(cloak[:, x])[-1]) for x in np.flatnonzero(cloak.any(axis=0))}
    usual = float(np.median(list(feet.values())))
    for x in feet:
        foot = int(np.median([feet[n] for n in range(x - 5, x + 6) if n in feet]))
        if abs(foot - usual) < height * 0.075:
            # A band just inside the cloak's lower edge, then a thinner one.
            edge[foot - 9: foot - 4, x] |= solid[foot - 9: foot - 4, x]
            edge[foot - 14: foot - 12, x] |= solid[foot - 14: foot - 12, x]
    edge &= ~legs
    weave = np.array((1, 2, 1))[(xs // 3 + ys // 3) % 3]
    out[edge, :3] = GOLD[np.where(shade[:, :, 2] < 0.10, 0, weave)[edge]]
    if facing != "up":
        at_y, at_x = high + 7, left + FACE["sit"][facing][0] * (right - left)
        ring = (xs - at_x) ** 2 + (ys - at_y) ** 2
        for reach, colour in ((82, INK), (58, GOLD[2]), (18, np.array((132, 66, 190)))):
            out[solid & (ring < reach), :3] = colour
    boots = solid & ((down > 0.86) | legs) & ~_grown(cloak, 1) & ~edge & (shade[:, :, 2] > 0.13)
    out[boots, :3] = (shade[:, :, 2:3] * np.array((181, 125, 99)))[boots]
    return out.clip(0, 255).astype(np.uint8)


# The knight's helm as outlined on the portrait, which looks to the left.
HELM = [(58, 92), (64, 64), (84, 28), (120, 6), (148, 6), (152, 20), (178, 30), (176, 68), (190, 94), (166, 106), (136, 118), (76, 152), (70, 138)]
HELM_WIDE, HELM_TALL = 0.36, 0.37     # of the figure, as the cast's heads are
# The portrait's own colours, dark to light.
STEEL = np.array([(38, 33, 38), (62, 55, 60), (92, 83, 87), (126, 116, 118), (166, 155, 154), (208, 198, 192)], float)
BRASS = np.array([(92, 60, 36), (160, 108, 58), (214, 162, 98)], float)
CLOTH = np.array([(30, 26, 30), (46, 41, 45), (62, 56, 60), (82, 74, 77)], float)


# The shield on the donor's frame (centre, half width, half height), per facing.
SHIELD = {"down": (180.5, 150.0, 25.0, 41.0), "west": (114.0, 137.0, 38.0, 41.0)}
CROSS = np.array([(112, 92, 78), (176, 152, 130), (214, 194, 172)], float)


def _cross(out: np.ndarray, where: np.ndarray, centre: tuple[float, float], wide: float, tall: float) -> None:
    """The pale cross of the order, flared at its ends, on the pixels `where`."""
    ys, xs = np.mgrid[0:out.shape[0], 0:out.shape[1]]
    # On the figure's own two-pixel grid.
    across, along = (xs // 2 * 2 + 1 - centre[0]) / wide, (ys // 2 * 2 + 1 - centre[1]) / tall
    upright = (np.abs(across) < 0.16 + 0.16 * (np.abs(along) > 0.72)) & (np.abs(along) < 1.0)
    bar = (np.abs(along + 0.18) < (0.16 + 0.16 * (np.abs(across) > 0.72)) * wide / tall) & (np.abs(across) < 1.0)
    shape = (upright | bar) & where
    out[_grown(shape, 2) & where, :3] *= 0.45
    out[shape, :3] = CROSS[1]
    out[shape & (across + along < -0.35), :3] = CROSS[2]
    out[shape & (across + along > 0.55), :3] = CROSS[0]


def _helm(facing: str, wide: int, tall: int) -> Image.Image:
    """The portrait's helm, `wide` by `tall`: the painting itself from the
    side, and drawn after it from the front and from behind."""
    if facing in ("east", "west"):
        portrait = Image.open(PORTRAITS / "unbound_mercenary.png").convert("RGBA")
        mask = Image.new("L", portrait.size)
        ImageDraw.Draw(mask).polygon(HELM, fill=255)
        cut = np.array(portrait)
        cut[:, :, 3] = np.minimum(cut[:, :, 3], np.asarray(mask))
        side = Image.fromarray(cut, "RGBA").crop((56, 6, 192, 152)).resize((wide, tall), Image.LANCZOS)
        return side.transpose(Image.FLIP_LEFT_RIGHT) if facing == "east" else side
    ys, xs = np.mgrid[0:tall, 0:wide]
    share = (ys + 0.5) / tall
    # A round crown, straight cheeks, and in to the jaw.
    reach = np.where(share < 0.40, np.sqrt((1 - (1 - share / 0.40) ** 2).clip(0, 1)), 1.0 - 0.30 * ((share - 0.58) / 0.42).clip(0, 1) ** 1.3)
    across = (xs + 0.5 - wide / 2) / (wide / 2)
    body = np.abs(across) <= reach
    if facing == "down":
        body &= share < 1.0 - 0.10 * (np.abs(across) / 0.7) ** 1.5   # the visor comes to a point
    round_to = (across / np.maximum(reach, 0.05)).clip(-1, 1)
    # Lit from the upper left, with a glint on the crown.
    light = 0.62 - 0.42 * round_to - 0.38 * (share - 0.30) - 0.30 * round_to ** 4
    light += 0.42 * np.exp(-(((across + 0.34) / 0.20) ** 2 + ((share - 0.20) / 0.10) ** 2))
    out = np.zeros((tall, wide, 4), np.uint8)
    paint = STEEL[(light * 4.7).astype(int).clip(0, 5)]
    pixel = 1.0 / tall

    def line(where, colours, shade=None):
        level = ((light if shade is None else shade) * 3).astype(int).clip(0, len(colours) - 1)
        paint[where & body] = colours[level[where & body]]

    line(np.abs(across) < 1.6 / wide * 1.3, BRASS)                                     # the ridge
    brow = 0.43 + 0.05 * np.abs(across) if facing == "down" else 0.52 - 0.04 * np.abs(across)
    line(np.abs(share - brow) < pixel * 0.9, BRASS)
    line((share > brow) & (share < brow + pixel * 2.0), STEEL[:1])
    line(np.abs(share - brow) < pixel * 0.9, BRASS)
    if facing == "down":
        slit = brow + 0.085
        line((np.abs(share - slit) < pixel * 1.3) & (np.abs(across) > 0.10) & (np.abs(across) < 0.80), np.array([(12, 9, 13)], float))
        line((np.abs(share - slit - pixel * 2.2) < pixel * 0.6) & (np.abs(across) > 0.10) & (np.abs(across) < 0.84), BRASS)
        for row, columns in ((0.70, (0.26, 0.46)), (0.79, (0.20, 0.38))):
            for column in columns:
                line((np.abs(share - row) < pixel * 0.55) & (np.abs(np.abs(across) - column) < 1.05 / wide), np.array([(16, 12, 17)], float))
        edge = 1.0 - 0.10 * (np.abs(across) / 0.7) ** 1.5
        line((share > edge - pixel * 2.4) & (share < edge - pixel * 1.0), BRASS)
        line((np.abs(np.abs(across) - 0.86) < 1.3 / wide) & (np.abs(share - brow) < pixel * 1.4), BRASS[2:])   # the hinges
    else:
        line(np.abs(share - 0.90) < pixel * 0.7, BRASS)
    out[:, :, :3] = paint.astype(np.uint8)
    out[:, :, 3] = np.where(body, 255, 0)
    return Image.fromarray(out, "RGBA")


def _in_pixels(piece: Image.Image) -> np.ndarray:
    """Outlined, and doubled onto the figure's own two-pixel grid."""
    pixels = np.array(piece)
    solid = np.pad(pixels[:, :, 3] >= 128, 1)
    rim = (solid & ~_grown(solid, -1))[1:-1, 1:-1]
    pixels[:, :, 3] = np.where(solid[1:-1, 1:-1], 255, 0)
    pixels[rim, :3] = (pixels[rim, :3] * 0.28).astype(np.uint8)
    return pixels.repeat(2, axis=0).repeat(2, axis=1)


def knights_helm(rgba: np.ndarray, facing: str) -> np.ndarray:
    """A figure in plate, in the portrait's helm with a cowl under it."""
    out = rgba.astype(float)
    solid, top, height, xs, ys, down = _measure(rgba)
    shade = to_hsv(out[:, :, :3] / 255.0)
    middle = float(np.median(xs[solid & (down < 0.28)]))
    if facing in SHIELD:
        # Black steel where the donor carries bare wood, with the cross on it.
        x, y, half, tall = SHIELD[facing]
        inside = solid & (((xs - x) / half) ** 2 + ((ys - y) / tall) ** 2 < 0.80)
        face = shade[:, :, 2].copy()
        boss = inside & (((xs - x) / half) ** 2 + ((ys - y) / tall) ** 2 < 0.16)
        face[boss] = float(np.median(face[inside & ~boss]))
        out[inside, :3] = (np.array((62, 56, 60)) + (face[:, :, None] - 0.25) * np.array((96, 88, 90)))[inside]
        _cross(out, inside, (x, y), half * 0.56, tall * 0.66)
    if facing == "down":
        # The donor's own device comes off the tabard first.
        chest = solid & (np.abs(xs - middle) < 15) & (down > 0.42) & (down < 0.53)
        out[chest & (shade[:, :, 2] < 0.20), :3] = np.median(out[chest & (shade[:, :, 2] >= 0.20), :3], axis=0)
        _cross(out, chest, (middle, top + height * 0.492), 8.0, 9.0)
    # Nothing of the old head stays.
    out[solid & (down < 0.29), 3] = 0
    out[solid & (down < 0.33) & (np.abs(xs - middle) < height * 0.17), 3] = 0
    wide = round(height * HELM_WIDE * (1.0 if facing in ("down", "up") else 0.90) / 2)
    helm = _in_pixels(_helm(facing, wide, round(height * HELM_TALL / 2)))
    chin = top + helm.shape[0]
    # The cowl: wound round the neck, inside the shoulders and behind the helm.
    half, deep = height * (0.165 if facing in ("down", "up") else 0.130), height * 0.080
    gx, gy = xs // 2 * 2 + 1, ys // 2 * 2 + 1
    off = (gx - middle) / half
    lap = (np.abs(off) < 1.0) & (gy > chin - 24) & (gy < chin - 6 + deep * np.sqrt((1 - off ** 2).clip(0, 1)))
    # Folds that hang in a curve from one side to the other.
    fold = ((gy - chin + 24 + 9 * off ** 2 + 4 * off) / 7.0) % 1.0
    tone = np.select([fold < 0.22, fold < 0.50, fold < 0.80], [0, 2, 3], 1) - (off > 0.45)
    out[lap, :3] = CLOTH[tone.clip(0, 3)][lap]
    out[lap, 3] = 255
    out[lap & ~_grown(lap, -2), :3] = INK
    worn = _laid(rgba, Image.fromarray(helm, "RGBA"), (middle - helm.shape[1] / 2, top))
    on = worn[:, :, 3] >= 128
    out[on] = worn[on]
    return out.clip(0, 255).astype(np.uint8)
