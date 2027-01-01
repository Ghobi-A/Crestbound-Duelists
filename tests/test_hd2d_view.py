"""The HD-2D view's generated data matches the art it was cut from."""
import json
from pathlib import Path

import numpy as np
from PIL import Image

from tools import build_battle_sets, build_hd2d_props

ROOT = Path(__file__).resolve().parents[1]
SHAPES = json.loads(build_hd2d_props.OUT.read_text(encoding="utf-8"))
ASSETS = json.loads(build_hd2d_props.ASSETS.read_text(encoding="utf-8"))["assets"]
STAGES = json.loads((build_battle_sets.OUT / "sets.json").read_text(encoding="utf-8"))


def _sheet(asset: dict) -> Image.Image:
    return Image.open(ROOT / "game" / asset["sheet"].removeprefix("res://")).convert("RGBA")


def test_every_prop_has_its_current_shape():
    sheets: dict[str, Image.Image] = {}
    assert set(SHAPES) == set(ASSETS)
    for name, asset in ASSETS.items():
        sheet = sheets.setdefault(asset["sheet"], _sheet(asset))
        built = json.loads(json.dumps(build_hd2d_props.shape(name, asset, sheet)))
        assert SHAPES[name] == built, f"{name}: run python tools/build_hd2d_props.py"


def test_greymere_roofs_are_slates_from_behind():
    for name in ("inn", "gell_shop", "herbalist", "joey_home", "kai_house", "study"):
        shape = SHAPES[name]
        x0, y0, x1, y1 = shape["slates"]
        assert 0 <= x0 < x1 <= ASSETS[name]["region"][2] and 0 <= y0 < y1 <= ASSETS[name]["region"][3]
        assert all(0 <= edge < len(shape["outline"]) for edge in shape["roof"])


def test_every_painted_plate_has_its_set():
    assert set(STAGES) == set(build_battle_sets.SETS)
    for name, stage in STAGES.items():
        plate = Image.fromarray(np.asarray(build_battle_sets.load(name))[..., :3].astype(np.uint8))
        atlas = Image.open(build_battle_sets.OUT / f"{name}.png").convert("RGBA")
        assert list(plate.size) == stage["plate"] and list(atlas.size) == stage["size"], name
        assert [p["name"] for p in stage["pieces"]] == [p["name"] for p in build_battle_sets.SETS[name]["pieces"]], name
        # The nearest piece is never covered, so its paint is the plate's own.
        front = stage["pieces"][-1]
        x, y, w, h = front["region"]
        cut = np.asarray(atlas.crop((x, y, x + w, y + h))).astype(int)
        left, top = (round(front["box"][i] * plate.size[0] / build_battle_sets.CANVAS[0]) for i in (0, 1))
        there = np.asarray(plate.crop((left, top, left + w, top + h))).astype(int)
        solid = cut[..., 3] == 255
        assert solid.any(), name
        assert (np.abs(cut[..., :3] - there).max(axis=2)[solid] <= 2).mean() > 0.95, f"{name}: run python tools/build_battle_sets.py"
