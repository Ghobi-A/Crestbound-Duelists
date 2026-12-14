"""Chapter One combat depth: the Drowned Gallery pair's telegraph, the
planning HUD's enemy-intent readout and the Anchor readiness line.

The encounter numbers live in data/encounters.yaml; these tests pin the
shape the playtest asked for (docs/CHAPTER_ONE_PLAYTEST.md, Prototypes A-C)
rather than any particular value.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import loaders

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

import slice_balance  # noqa: E402

ENCOUNTERS = loaders.load_encounters()
MOVES = loaders.load_moves()


def _gallery_wisp() -> dict:
    party = ENCOUNTERS["court_gallery_pair"]["enemy_party"]
    return next(build for build in party if build.get("build") == "riven_wisp")


def test_gallery_wisp_opens_normally_then_telegraphs_undertow():
    phase = _gallery_wisp()["phases"][0]
    assert "wisp_undertow" in phase["move_ids"]
    rotation = phase["rotation"]
    # An ordinary first round, then the advertised wave.
    assert "wisp_undertow" not in rotation[0].get("pick", [rotation[0].get("move")])
    assert {"move": "wisp_undertow"} in rotation
    undertow = MOVES["wisp_undertow"]
    assert undertow["telegraph"] is True and undertow["target_rule"] == "all_enemies"


def test_undertow_stays_out_of_other_riven_fights():
    # Shared cast builds keep their kit: only the Gallery pair telegraphs it.
    for encounter_id, encounter in ENCOUNTERS.items():
        if encounter_id == "court_gallery_pair":
            continue
        for build in encounter["enemy_party"]:
            kits = [build.get("move_ids", [])] + [p.get("move_ids", []) for p in build.get("phases", [])]
            assert all("wisp_undertow" not in kit for kit in kits), encounter_id


def test_gallery_pair_is_a_short_second_fight():
    # Playtest target: median six to eight rounds for competent play, and
    # no more knockouts than the original pair produced.
    results = slice_balance.simulate("court_gallery_pair", sims=60, seed=42)
    tactical = results["unbonded/tactical"]
    assert 6 <= tactical["rounds_median"] <= 8
    assert tactical["win_rate"] >= 0.9


def test_parity_replays_cover_the_gallery_telegraph():
    replays = json.loads((ROOT / "game/data/combat_replays.json").read_text())["scenarios"]
    gallery = next(s for s in replays if s["id"] == "gallery_undertow")
    log = "\n".join(gallery["log"])
    assert "type=windup" in log and "move_name=Undertow" in log
    # The release hits the whole party: both players take Undertow damage.
    hit = {line.split("|target=")[1].split("|")[0] for line in gallery["log"]
           if line.startswith("type=damage") and "move_name=Undertow" in line}
    assert {"p0", "p1"} <= hit


def test_planning_hud_reads_intent_from_the_resolver():
    controller = (ROOT / "game/scripts/battle/battle_controller.gd").read_text()
    assert "resolver.pending_threats(runtime.all_units())" in controller
    resolver = (ROOT / "game/scripts/battle/battle_resolver.gd").read_text()
    # The guard fraction comes from the same config keys the resolver applies.
    body = resolver.split("func pending_threats", 1)[1].split("\nfunc ", 1)[0]
    assert 'cfg("telegraph_brace_multiplier")' in body and "_brace_fraction(" in body
    readout = (ROOT / "game/scripts/ui/battle/intent_readout.gd").read_text()
    assert "0.25" not in readout and "0.5" not in readout


def test_anchor_confirmation_shows_party_readiness():
    chapter = json.loads((ROOT / "game/data/dialogue/chapter_one.json").read_text(encoding="utf-8"))
    entry = next(e for e in chapter["chamber_anchor"] if e.get("choices"))
    assert entry.get("readiness") is True
    labels = [c["label"] for c in entry["choices"]]
    assert len(labels) == 2  # both existing choices stay
    assert any(c.get("effects", {}).get("battle") == "court_anchor" for c in entry["choices"])
