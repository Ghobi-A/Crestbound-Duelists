"""The Status figures, conversation paintings, small portraits and Wick's map sheet, from the delivered
pictures in docs/visual_refs/status_art_2027_01.

* game/assets/ui/art/figures/<id>.png    the full figure on Status, Abilities,
  Equip and the formation screen. Where there is none, the battle sheet's own
  figure stands in (UiArt.apply_figure).
* game/assets/ui/art/characters/<id>.png the large paintings in conversations
  (StoryStage); the ones delivered with this set.
* game/assets/ui/art/portraits/<id>.png  the small square portraits: battle
  cards, the turn order, the menus and the plain dialogue box
  (CharacterPresentation.portrait). Townsfolk who never fight have one too.
* game/assets/overworld/wick.png and his entry in authored.json.

Two things happen to a portrait on the way in. The ones cut from keyed atlases
still carry a rim of the key colour, which is taken out next to the edge only,
so a purple scarf or a green cloak keeps its dye. And the heads are brought to
one size: a picture that shows a man to the belt is read at 13 pixels too.

    python tools/build_status_art.py
"""

import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "docs/visual_refs/status_art_2027_01"
ART = ROOT / "game/assets/ui/art"
OVERWORLD = ROOT / "game/assets/overworld"
SIZE = 256
RIM = 3            # how far in from the edge the key colour can have bled, in pixels
HEAD = 0.56        # a head's share of the portrait's height ...
HEAD_AT = 0.46     # ... and where its middle sits

# Which key colour each portrait was cut from.
KEYED = {
    "magenta": ("kai_warrior", "kai_guardian", "kai_mage", "kai_sorcerer", "kai_assassin", "kai_neutral"),
    "green": ("unbound_mercenary", "hexbound_adept"),
}
# Portraits that show too much of the figure: the head's middle and its height,
# crown to chin, in the delivered picture.
HEADS = {
    "hale": (118, 64, 106), "joey": (143, 68, 118), "kai_unbonded": (148, 67, 118), "marek": (126, 60, 93),
    "unbound_mercenary": (135, 74, 112), "wick": (125, 68, 115),
}


def unrimmed(picture: Image.Image, key: str) -> Image.Image:
    """The key colour's surplus, taken out of the pixels beside the edge."""
    a = np.asarray(picture).astype(np.float32).copy()
    solid = a[..., 3] > 127
    depth = ndimage.distance_transform_edt(solid)
    near = solid & (depth <= RIM) | (~solid & (a[..., 3] > 0))
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    if key == "magenta":
        surplus = np.where(near, np.clip(np.minimum(r, b) - g, 0, None), 0)
        a[..., 0] -= surplus
        a[..., 2] -= surplus
    else:
        surplus = np.where(near, np.clip(g - np.maximum(r, b), 0, None), 0)
        a[..., 1] -= surplus
    return Image.fromarray(a.clip(0, 255).round().astype(np.uint8), "RGBA")


def framed(picture: Image.Image, head: tuple) -> Image.Image:
    """The same portrait, moved in until its head has the standard size."""
    x, y, tall = head
    side = round(tall / HEAD)
    left = round(x - side / 2)
    top = round(y - side * HEAD_AT)
    bottom = picture.getchannel("A").getbbox()[3]
    top = min(top, bottom - side)   # never a gap under the shoulders
    return picture.crop((left, top, left + side, top + side)).resize((SIZE, SIZE), Image.LANCZOS)


def portrait(path: Path) -> Image.Image:
    picture = Image.open(path).convert("RGBA")
    for key, ids in KEYED.items():
        if path.stem in ids:
            picture = unrimmed(picture, key)
    if path.stem in HEADS:
        return framed(picture, HEADS[path.stem])
    bottom = picture.getchannel("A").getbbox()[3]
    if bottom < SIZE - RIM * 3:
        return picture   # a whole creature, not a bust
    # A bust stands on the frame's foot, not above it.
    inset = (SIZE - bottom) // 2
    return picture.crop((inset, 0, inset + bottom, bottom)).resize((SIZE, SIZE), Image.LANCZOS)


def main() -> None:
    for kind in ("figures", "characters", "portraits"):
        out = ART / kind
        out.mkdir(parents=True, exist_ok=True)
        for path in sorted((SOURCE / kind).glob("*.png")):
            picture = portrait(path) if kind == "portraits" else Image.open(path).convert("RGBA")
            picture.save(out / path.name, optimize=True)
    shutil.copyfile(SOURCE / "overworld/wick.png", OVERWORLD / "wick.png")
    registry = json.loads((OVERWORLD / "authored.json").read_text())
    delivered = json.loads((SOURCE / "overworld/authored-entry.json").read_text())
    delivered["entries"]["wick"]["body_height"] = 171   # as tools/audit_character_scale.py measures him
    registry["entries"] = dict(sorted({**registry["entries"], **delivered["entries"]}.items()))
    registry["aliases"].update(delivered["aliases"])
    (OVERWORLD / "authored.json").write_text(json.dumps(registry, indent=2) + "\n")
    print("Wrote", len(list((ART / "figures").glob("*.png"))), "figures,", len(list((ART / "portraits").glob("*.png"))), "portraits and Wick")


if __name__ == "__main__":
    main()
