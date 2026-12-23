"""Civara's art: every committed sheet comes from its builder and sources."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import build_city_art as builder  # noqa: E402


def test_city_art_is_reproducible(rebuilds_identically):
    outputs = [builder.OUT / name for name in ("civara.png", "festival.png", "trial_ring.png", "painted/paving.png")]
    rebuilds_identically([*outputs, *builder.VIEWS.values(), builder.ENVIRONMENT], builder.main)
