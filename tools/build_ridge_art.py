"""Ridge Foot props, composed from the route kit's own painted pieces.

    python tools/build_ridge_art.py

Writes game/assets/route01/ridge.png: a rock face, the same face split by the
crack in the ridge hollow, a camp fire (a ring of the route's stones with
the hearth's flames), and the rope the town holds (tools/greymere_story_world.py). No new painting: every pixel comes from
scenery.png and indoors.png (bar the dark in the crack and the rope), so the pieces sit in the same light as the rest
of the road. Regions and footprints are in environment.json.
"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
ASSETS = json.loads((ROOT / "game/assets/environment/environment.json").read_text())["assets"]
OUT = ROOT / "game/assets/route01/ridge.png"
FACE = (640, 480)   # one rock face; drawn 80 px wide on the map
ROPE = (112, 368)   # the rope the town holds; 14 px wide


def piece(name: str) -> Image.Image:
    record = ASSETS[name]
    x, y, w, h = record["region"]
    sheet = Image.open(ROOT / "game" / record["sheet"].removeprefix("res://")).convert("RGBA")
    art = sheet.crop((x, y, x + w, y + h))
    return art.crop(art.getbbox())


def lit(image: Image.Image, amount: float) -> Image.Image:
    alpha = image.getchannel("A")
    out = ImageEnhance.Brightness(image.convert("RGB")).enhance(amount).convert("RGBA")
    out.putalpha(alpha)
    return out


def rock_face(seed: int, split: bool = False) -> Image.Image:
    """Boulders banked three deep: dark and high at the back, lit at the foot.
    `split` leaves the crack between them, about as wide as Joey."""
    rng = np.random.default_rng(seed)
    rock = piece("route_rock")
    face = Image.new("RGBA", FACE)
    for row, (foot, wide, tone) in enumerate([(250, 330, 0.55), (350, 350, 0.74), (468, 330, 0.96)]):
        if split and row == 2:
            face = _crack(face)
        for i in range(3):
            if split and row == 2 and i == 1:
                continue   # the way in
            width = int(wide * rng.uniform(0.94, 1.08))
            if split and row == 2:
                width = int(width * 0.86)
            stone = rock.resize((width, int(rock.height * width / rock.width * 1.12)), Image.LANCZOS)
            if (i + row) % 2:
                stone = stone.transpose(Image.FLIP_LEFT_RIGHT)
            at = int(i * (FACE[0] - width) / 2 + rng.integers(-14, 15))
            at = max(0, min(FACE[0] - width, at))
            face.alpha_composite(lit(stone, tone), (at, foot - stone.height))
    return face


def _crack(face: Image.Image) -> Image.Image:
    """The dark between the stones, cut on the art's own pixel grid."""
    grid = 4
    small = (FACE[0] // grid, FACE[1] // grid)
    path = [(76, 26), (79, 24), (84, 27), (86, 44), (91, 58), (93, 76), (99, 92), (101, 112),
            (58, 112), (61, 94), (66, 78), (69, 60), (73, 46)]
    mask = Image.new("L", small)
    ImageDraw.Draw(mask).polygon(path, fill=255)
    rim = mask.filter(ImageFilter.MaxFilter(5))
    out = face.copy()
    shade = Image.new("RGBA", small, (10, 12, 16, 255))
    fade = np.array(rim.point(lambda a: int(a * 0.6)))
    fade[111:] = 0   # the ground in front of it stays lit
    shade.putalpha(Image.fromarray(fade))
    out.alpha_composite(shade.resize(FACE, Image.NEAREST))
    dark = np.zeros((small[1], small[0], 4), dtype="uint8")
    ys, xs = np.mgrid[0:small[1], 0:small[0]]
    # A breath of the Court's light, a long way down, in three flat steps.
    near = 1.0 - np.clip(np.hypot((xs - 80) / 13.0, (ys - 96) / 26.0), 0, 1)
    step = np.floor(near * 4) / 4
    for channel, (low, high) in enumerate([(7, 34), (9, 52), (14, 78)]):
        dark[..., channel] = (low + (high - low) * step).astype("uint8")
    dark[..., 3] = np.array(mask)
    out.alpha_composite(Image.fromarray(dark).resize(FACE, Image.NEAREST))
    return out


def camp_fire() -> Image.Image:
    out = Image.new("RGBA", (320, 320))
    stone = piece("route_stone")
    ring = [(np.cos(a) * 104, np.sin(a) * 44) for a in np.linspace(0, 2 * np.pi, 9, endpoint=False) + 0.2]
    ash = Image.new("RGBA", out.size)
    ImageDraw.Draw(ash).ellipse((66, 200, 254, 282), fill=(34, 28, 26, 235))
    out.alpha_composite(ash)
    hearth = piece("hearth")
    w, h = hearth.size
    fire = np.array(hearth.crop((int(w * 0.37), int(h * 0.62), int(w * 0.62), int(h * 0.775))).convert("RGBA")).astype(float)
    warmth = (fire[..., 0] - fire[..., 2]) / 255.0
    fire[..., 3] *= (warmth > 0.42) & (fire[..., 0] > 150)
    flame = Image.fromarray(fire.astype("uint8"))
    flame = flame.crop(flame.getbbox()).resize((150, 150), Image.LANCZOS)
    logs = ImageDraw.Draw(out)
    logs.line([(112, 262), (206, 226)], fill=(52, 34, 26, 255), width=17)
    logs.line([(114, 228), (208, 260)], fill=(74, 48, 32, 255), width=17)
    drawn = False
    for x, y in sorted(ring, key=lambda p: p[1]):
        if y >= 0 and not drawn:
            out.alpha_composite(flame, (85, 100))
            drawn = True
        small = lit(stone.resize((62, 46), Image.LANCZOS), 0.70 if y < 0 else 0.95)
        out.alpha_composite(small, (int(160 + x - 31), int(240 + y - 28)))
    return out


def rope(basket: bool = False) -> Image.Image:
    """The line down into the Collapsed Stair: out of the light, onto the
    floor, on the art's own pixel grid. `basket` hangs supper off the end."""
    grid = 4
    wide, tall = ROPE[0] // grid, ROPE[1] // grid
    art = Image.new("RGBA", (wide, tall))
    draw = ImageDraw.Draw(art)
    lay = [(198, 160, 104, 255), (150, 112, 68, 255), (96, 68, 44, 255)]
    end = tall - 22 if basket else tall - 7
    for y in range(end):
        sway = round(1.2 * np.sin(y / 15.0))
        fade = min(1.0, 0.25 + y / 26.0)
        for x in range(4):   # a laid rope: the light runs round it
            tone = lay[(x + y // 2) % 3] if x in (1, 2) else lay[2]
            draw.point((wide // 2 - 2 + x + sway, y), fill=(*tone[:3], int(255 * fade)))
    middle = wide // 2 - 1
    if basket:
        top, foot = tall - 22, tall - 4
        draw.arc((middle - 10, top - 7, middle + 11, top + 16), 180, 360, fill=(110, 78, 46, 255), width=2)
        for y in range(top + 5, foot):
            half = 10 - (y - top - 5) // 5
            for x in range(middle - half, middle + half + 1):
                weave = ((x // 2 + (y // 2) % 2) % 2)
                tone = (168, 122, 70) if weave else (124, 86, 50)
                if x in (middle - half, middle + half) or y == foot - 1:
                    tone = (72, 48, 32)
                draw.point((x, y), fill=(*tone, 255))
        # The cloth, tucked in by somebody who meant it to stay tucked.
        draw.polygon([(middle - 10, top + 6), (middle - 5, top + 1), (middle + 6, top + 1), (middle + 11, top + 6)], fill=(214, 204, 186, 255))
        for x in range(middle - 9, middle + 11, 4):
            draw.line([(x, top + 5), (x + 2, top + 2)], fill=(176, 72, 66, 255))
        draw.line([(middle - 10, top + 6), (middle + 11, top + 6)], fill=(150, 138, 120, 255))
    else:
        for i, (rx, ry) in enumerate([(10, 4), (8, 3), (5, 2)]):
            y = tall - 6 - i * 2
            draw.ellipse((middle - rx, y - ry, middle + rx, y + ry), outline=lay[2], width=2)
            draw.arc((middle - rx, y - ry, middle + rx, y + ry), 190, 340, fill=lay[0], width=1)
    return art.resize(ROPE, Image.NEAREST)


def main() -> None:
    sheet = Image.new("RGBA", (FACE[0] * 2 + 320 + ROPE[0] * 2, FACE[1]))
    sheet.paste(rock_face(11), (0, 0))
    sheet.paste(rock_face(4, split=True), (FACE[0], 0))
    sheet.paste(camp_fire(), (FACE[0] * 2, 0))
    sheet.paste(rope(), (FACE[0] * 2 + 320, 0))
    sheet.paste(rope(basket=True), (FACE[0] * 2 + 320 + ROPE[0], 0))
    sheet.save(OUT, optimize=True)


if __name__ == "__main__":
    main()
