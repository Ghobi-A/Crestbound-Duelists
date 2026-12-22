"""Nobody in battle has a head much larger or smaller than Kai's.

Every body is scaled to the same height, so a drawing with a big head reads
as a child next to the rest of the cast. Joey's did, by 31 percent."""
import importlib.util
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("audit_battle_heads", ROOT / "tools/audit_battle_heads.py")
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)

# Beasts and Riven constructs are not person-shaped.
NOT_PEOPLE = {"greymaw", "riven_wisp", "riven_husk", "riven_anchor", "sealed_choir", "the_rejected"}


def test_every_person_who_fights_is_measured():
    people = {p.name for p in audit.SOURCES.iterdir() if p.is_dir()} - NOT_PEOPLE
    assert people == set(audit.measure())


def test_the_measurements_belong_to_the_current_art():
    stamped = json.loads(audit.LANDMARKS.read_text())["frame"]
    stale = [name for name in audit.measure() if stamped.get(name) != audit.frame_hash(name)]
    assert not stale, f"redrawn since they were measured: {stale} (see tools/audit_battle_heads.py)"


def test_heads_match_kai():
    measured = audit.measure()
    reference = audit.kai(measured)
    out = {name: round(size / reference - 1, 2) for name, size in measured.items()
           if name not in audit.STORY_ONLY and abs(size / reference - 1) > audit.TOLERANCE}
    assert not out, f"head size against Kai's: {out}"
