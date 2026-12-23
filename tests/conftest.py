"""Shared fixtures for the Crestbound Duelists test suite."""

from __future__ import annotations

import random
import sys
from pathlib import Path

import pytest
from PIL import Image

# Make the repository root and its tools (which import one another) importable
# regardless of where pytest is invoked.
ROOT = Path(__file__).resolve().parent.parent
for folder in (ROOT / "tools", ROOT):
    if str(folder) not in sys.path:
        sys.path.insert(0, str(folder))


@pytest.fixture(autouse=True)
def seeded_rng():
    """Seed the global RNG before every test so results are reproducible."""
    random.seed(1337)
    yield


@pytest.fixture
def rebuilds_identically():
    """Run a builder and check that its outputs still show the same picture.

    PNGs are compared by decoded pixels: the bytes depend on the zlib that
    Pillow was built with, so they differ between machines for equal art.
    The committed files are put back afterwards, so a test run never leaves
    the working tree rewritten.
    """
    def content(path):
        if path.suffix == ".png":
            with Image.open(path) as image:
                return image.mode, image.size, image.tobytes()
        return path.read_bytes().replace(b"\r\n", b"\n")

    def check(paths, build):
        paths = list(paths)
        before = {path: content(path) for path in paths}
        committed = {path: path.read_bytes() for path in paths}
        try:
            build()
            changed = [path.name for path in paths if content(path) != before[path]]
        finally:
            for path, data in committed.items():
                if path.read_bytes() != data:
                    path.write_bytes(data)
        assert not changed, changed

    return check
