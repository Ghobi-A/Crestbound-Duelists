"""The large figures of conversations and the Party page."""
from __future__ import annotations

import importlib.util
from pathlib import Path

import pytest
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("build_story_figures", ROOT / "tools/build_story_figures.py")
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


@pytest.mark.parametrize("name", builder.REDRAWN)
def test_a_redrawn_figure_is_sharp_and_stands_on_the_bottom_edge(name):
    with Image.open(builder.OUT / f"{name}.png") as picture:
        alpha = picture.convert("RGBA").getchannel("A").point(lambda v: 255 if v > 40 else 0)
    assert alpha.height == builder.CAST_HEIGHT
    box = alpha.getbbox()
    assert box[1] <= 4 and box[3] == alpha.height, f"{name} floats in its picture"
    # Shown at half size: without mipmaps the line work shimmers.
    settings = (builder.OUT / f"{name}.png.import").read_text(encoding="utf-8")
    assert "mipmaps/generate=true" in settings


def test_figures_rebuild_identically(rebuilds_identically):
    rebuilds_identically([builder.OUT / f"{name}.png" for name in builder.REDRAWN], builder.main)
