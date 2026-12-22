"""Draw the open house chest from the closed one in furniture.png.

The lid is the chest's own, tipped back with its hollow in shadow, standing
behind an empty box. Same canvas as the closed chest,
so both share one anchor.
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance

ROOT = Path(__file__).resolve().parents[1] / "game/assets/environment"
REGION = (0, 836, 418, 1254)
LEFT, RIGHT, LID_TOP, SEAM = 54, 380, 86, 197


def build():
    chest = Image.open(ROOT / "furniture.png").convert("RGBA").crop(REGION)
    out = Image.new("RGBA", chest.size, (0, 0, 0, 0))

    lid = chest.crop((LEFT, LID_TOP, RIGHT, SEAM))
    # Cover the hasp with the plain planks beside it.
    hasp = (132, 78, 190, SEAM - LID_TOP)
    lid.paste(lid.crop((hasp[0], 30, hasp[2], 30 + hasp[3] - hasp[1])), hasp[:2])
    width, height = RIGHT - LEFT, 100
    shell = lid.resize((width, height), Image.Resampling.LANCZOS)
    out.alpha_composite(ImageEnhance.Brightness(shell).enhance(0.8), (LEFT, 72))
    # Its hollow: the same planks, smaller and in shadow, inside the rim.
    hollow = lid.resize((width - 44, height - 14), Image.Resampling.LANCZOS)
    rim = Image.new("RGBA", hollow.size, (12, 7, 6, 255))
    rim.putalpha(hollow.getchannel("A"))
    out.alpha_composite(rim, (LEFT + 22, 86))
    hollow = hollow.resize((width - 54, height - 20), Image.Resampling.LANCZOS)
    out.alpha_composite(ImageEnhance.Brightness(ImageEnhance.Color(hollow).enhance(0.6)).enhance(0.42), (LEFT + 27, 92))

    # The mouth of the box: dark, with a worn brass lip.
    draw = ImageDraw.Draw(out)
    draw.rectangle((68, 166, 366, 214), fill=(9, 6, 7, 255))
    for step in range(20):
        shade = 34 - step
        draw.line((74, 172 + step, 360, 172 + step), fill=(shade, int(shade * 0.62), int(shade * 0.45), 255))
    box = chest.crop((0, 204, 418, 418))
    plank = box.crop((106, 2, 146, 24)).resize((56, 22))
    box.paste(plank, (187, 2))  # where the hasp hung
    out.alpha_composite(box, (0, 204))
    draw.rectangle((68, 200, 366, 206), fill=(150, 104, 44, 255))
    draw.line((68, 207, 366, 207), fill=(20, 11, 8, 255))
    out.save(ROOT / "chest_open.png")


if __name__ == "__main__":
    build()
