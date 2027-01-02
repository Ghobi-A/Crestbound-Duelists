"""The story cutscenes: every one points at art, clips and sounds that exist,
and the six Crest awakenings are six different scenes."""
from __future__ import annotations

import json
import re
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
CLASSES = ["warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"]
STORY = ["bond_memory", "chapter_one_ending", "chapter_two_opening"]
AWAKENINGS = [f"crest_awakening_{c}" for c in CLASSES]
KAIS = [f"kai_{c}" for c in ["unbonded", *CLASSES]]


def load(name: str) -> dict:
    return json.loads((GAME / f"data/cinematics/{name}.json").read_text())


def pictures(timeline: dict):
    keys = [shot["image"] for shot in timeline["shots"]]
    keys += [e["key"] for shot in timeline["shots"] for e in shot["elements"] if "key" in e]
    for key in keys:
        for full in ([key.replace("{kai}", kai) for kai in KAIS] if "{kai}" in key else [key]):
            yield (full if full.startswith("res://") else timeline["assets"] + full).replace("res://", "") + ".png"


@pytest.mark.parametrize("name", STORY + AWAKENINGS)
def test_a_cutscene_only_uses_what_exists(name):
    timeline = load(name)
    assert timeline["id"] == name
    for path in pictures(timeline):
        assert (GAME / path).exists(), path
    for shot in timeline["shots"]:
        assert shot["start"] + shot["duration"] <= timeline["duration"] + 0.6
        for element in shot["elements"]:
            assert element.get("end", 9999.0) > element.get("start", 0.0), element   # no times: all through the shot
            if element["type"] == "clip":
                states = json.loads((GAME / f"assets/battle/cast/{element['sheet']}.json").read_text())["states"]
                assert set(element["states"]) <= set(states)
    for cue in timeline["cues"]:
        if cue["kind"] == "voice":
            assert (GAME / f"assets/audio/voice/{cue['id']}.ogg").exists(), cue
        elif cue["kind"] in ("battle", "world", "ui"):
            sound = GAME / f"assets/audio/sfx/{cue['kind']}/{cue['id']}"   # one file, or numbered takes
            assert any(sound.with_name(sound.name + end).exists() for end in (".ogg", "_1.ogg")), cue


@pytest.mark.parametrize("name", STORY + AWAKENINGS)
def test_narration_never_overlaps_and_the_picture_never_drops_out(name):
    timeline = load(name)
    lines = timeline["narration"]
    assert all(a["end"] <= b["start"] for a, b in zip(lines, lines[1:]))
    # Between the first shot and the closing fade there is always a shot running.
    shots = sorted(timeline["shots"], key=lambda s: s["start"])
    if name == "chapter_two_opening":
        assert shots[0]["start"] <= max(t["end"] for t in timeline["titles"])   # it opens on its title
    for a, b in zip(shots, shots[1:]):
        clear = b["start"] + b.get("fade_in", 0.0)
        assert clear <= a["start"] + a["duration"] + 0.001, f"{name}: {b['id']} fades in over nothing"


def test_every_crest_awakens_in_its_own_scene():
    scenes = [load(name) for name in AWAKENINGS]
    middle = [next(s for s in t["shots"] if s["id"] == "place") for t in scenes]
    assert len({s["image"] for s in middle}) == 6
    assert len({json.dumps(s["camera"]) for s in middle}) == 6
    assert len({t["narration"][-1]["text"] for t in scenes}) == 6
    for class_id, timeline, place in zip(CLASSES, scenes, middle):
        clips = [e for e in place["elements"] if e["type"] == "clip"]
        assert clips and all(c["sheet"] == f"kai_{class_id}_awakened" for c in clips)
        assert any("awaken" in c["states"] for c in clips)
        assert any(e.get("key", "").endswith(f"kai_{class_id}") for s in timeline["shots"] for e in s["elements"])
        music = [c["id"] for c in timeline["cues"] if c["kind"] == "music"]
        assert music == [f"awakening_{class_id}"]
        router = (GAME / "scripts/presentation/audio_router.gd").read_text()
        assert re.search(rf'"awakening_{class_id}": "\w+"', router), "silent until its track is delivered"


@pytest.mark.parametrize("name", STORY + AWAKENINGS)
def test_every_line_is_spoken(name):
    timeline = load(name)
    voices = [c["at"] for c in timeline["cues"] if c["kind"] == "voice"]
    assert voices == [line["start"] for line in timeline["narration"]]


def test_the_story_cutscenes_are_built_not_edited():
    import sys
    sys.path.insert(0, str(ROOT / "tools"))
    import build_crest_awakening
    import build_story_cutscenes
    for class_id in CLASSES:
        assert build_crest_awakening.timeline(class_id) == load(f"crest_awakening_{class_id}")
    for build in (build_story_cutscenes.bond_memory, build_story_cutscenes.chapter_one_ending, build_story_cutscenes.chapter_two_opening):
        built = build()
        committed = load(built["id"])
        assert json.loads(json.dumps(built["shots"])) == committed["shots"]
        assert built["narration"] == committed["narration"]
