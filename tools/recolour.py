"""Repaint drawn art: one colour of cloth, plaster or hair becomes another.

Used by the sheets that dress one drawing several ways (build_city_art.py for
houses and stalls, rerender_overworld_sheets.py for people in a crowd). Shading
and outline are kept; only the pixels of the named colour change.
"""
from __future__ import annotations

import numpy as np
from PIL import Image


def to_hsv(rgb: np.ndarray) -> np.ndarray:
    """rgb 0..1 -> hue in degrees, saturation, value."""
    high, low = rgb.max(axis=2), rgb.min(axis=2)
    span = np.where(high - low == 0, 1.0, high - low)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    hue = np.select([high == low, high == r, high == g],
                    [0.0, ((g - b) / span) % 6, (b - r) / span + 2], (r - g) / span + 4) * 60
    return np.dstack([hue, np.where(high == 0, 0, (high - low) / np.where(high == 0, 1, high)), high])


def from_hsv(hsv: np.ndarray) -> np.ndarray:
    h, s, v = (hsv[..., 0] % 360) / 60, np.clip(hsv[..., 1], 0, 1), np.clip(hsv[..., 2], 0, 1)
    c = v * s
    x = c * (1 - np.abs(h % 2 - 1))
    zero = np.zeros_like(c)
    sector = np.floor(h).astype(int) % 6
    r = np.choose(sector, [c, x, zero, zero, x, c])
    g = np.choose(sector, [x, c, c, x, zero, zero])
    b = np.choose(sector, [zero, zero, x, c, c, x])
    return np.dstack([r, g, b]) + (v - c)[..., None]


def repaint(image: Image.Image, hues: tuple, sats: tuple, values: tuple, new_hue: float, sat: float, value: float,
            keep: tuple = (), only: tuple = ()) -> Image.Image:
    """The pixels inside one range of hue (degrees; may cross 0), saturation
    and value take a new hue, with their saturation and value multiplied.
    `keep` and `only` are boxes to leave alone, or to stay within."""
    rgba = np.asarray(image).astype(np.float64)
    hsv = to_hsv(rgba[:, :, :3] / 255)
    low, high = hues
    hue = hsv[:, :, 0]
    mask = ((hue >= low) & (hue <= high)) if low <= high else ((hue >= low) | (hue <= high))
    mask &= (hsv[:, :, 1] >= sats[0]) & (hsv[:, :, 1] <= sats[1]) & (hsv[:, :, 2] >= values[0]) & (hsv[:, :, 2] <= values[1])
    if only:
        inside = np.zeros_like(mask)
        for x0, y0, x1, y1 in only:
            inside[y0:y1, x0:x1] = True
        mask &= inside
    for x0, y0, x1, y1 in keep:
        mask[y0:y1, x0:x1] = False
    painted = from_hsv(np.dstack([np.full_like(hue, new_hue), hsv[:, :, 1] * sat, hsv[:, :, 2] * value])) * 255
    rgba[:, :, :3] = np.where(mask[:, :, None], painted, rgba[:, :, :3])
    return Image.fromarray(np.clip(np.round(rgba), 0, 255).astype(np.uint8), "RGBA")


def dress(image: Image.Image, steps: list) -> Image.Image:
    """One figure in other clothes. Each step is repaint()'s ranges and new
    colour, with `rows` = (top, bottom) as fractions of the body's height, so
    the same step fits the front, back and side views."""
    left, top, right, bottom = image.convert("RGBA").getbbox()
    for step in steps:
        step = dict(step)
        y0, y1 = step.pop("rows", (0.0, 1.0))
        tall = bottom - top
        image = repaint(image, only=((left, top + round(y0 * tall), right, top + round(y1 * tall)),), **step)
    return image
