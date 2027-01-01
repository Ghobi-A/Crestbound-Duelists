"""The opening movie, "The Last Accord": a well-formed, reproducible timeline."""
import importlib.util
import json
from itertools import pairwise
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
TIMELINE = json.loads((GAME / "data/cinematics/opening_the_last_accord.json").read_text())
ASSETS = GAME / "assets/cinematics/opening"
spec = importlib.util.spec_from_file_location("build_cinematic", ROOT / "tools/build_cinematic.py")
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


def _picture(key: str) -> Path:
    return GAME / f"{key.removeprefix('res://')}.png" if key.startswith("res://") else ASSETS / f"{key}.png"


def test_timeline_runs_90_to_125_seconds_in_order():
    assert 90.0 <= TIMELINE["duration"] <= 125.0
    starts = [shot["start"] for shot in TIMELINE["shots"]]
    assert starts == sorted(starts)
    for shot in TIMELINE["shots"]:
        assert shot["start"] + shot["duration"] <= TIMELINE["duration"], shot["id"]
    for block in TIMELINE["narration"] + TIMELINE["titles"]:
        assert 0.0 <= block["start"] < block["end"] <= TIMELINE["duration"]


def test_every_referenced_asset_exists():
    for shot in TIMELINE["shots"]:
        # A shot without a painting is played over black (the title).
        if "image" in shot:
            assert _picture(shot["image"]).exists(), shot["id"]
        for element in shot.get("elements", []):
            if "key" in element:
                assert _picture(element["key"]).exists(), element["key"]
            if "sheet" in element:
                info = json.loads((GAME / f"assets/battle/cast/{element['sheet']}.json").read_text())
                assert set(element["states"]) <= set(info["states"]), element["sheet"]


def test_no_moment_is_left_empty():
    # Until the cut to black before the title, a picture is always showing.
    until = 0.0
    for shot in TIMELINE["shots"]:
        if shot["id"] == "title":
            break
        assert shot["start"] <= until + 0.001 or shot["start"] == 0.0, shot["id"]
        until = max(until, shot["start"] + shot["duration"] + shot.get("hold", 0.0))
    assert until >= 90.0


def test_the_lion_gathers_before_it_is_whole():
    lion = next(e for e in TIMELINE["shots"][0]["elements"] if e.get("key") == "colossus")
    assert lion["gather_by"] - lion["start"] >= 3.0 and lion["fade"] >= 1.0
    assert lion["gather_by"] < TIMELINE["shots"][0]["duration"]
    # A shader that forgets the node's own fade makes it pop in instead.
    for shader in (GAME / "scripts/cinematics").glob("*.gdshader"):
        assert "* worn" in shader.read_text(), shader.name


def test_paintings_have_depth():
    from tools import build_cinematic_depth as depth

    for timeline in (GAME / "data/cinematics").glob("*.json"):
        for shot in json.loads(timeline.read_text(encoding="utf-8"))["shots"]:
            if "image" in shot:
                name = shot["image"].split("/")[-1]
                assert name in depth.PAINTINGS and (depth.OUT / f"{name}.png").exists(), (timeline.stem, name)


def test_depth_maps_rebuild_identically(rebuilds_identically):
    from tools import build_cinematic_depth as depth

    rebuilds_identically([*sorted(depth.OUT.glob("*.png")), depth.OUT.parent / "mist.png"], depth.main)


def test_narration_lines_never_overlap_and_each_has_a_voice_slot():
    lines = TIMELINE["narration"]
    for before, after in pairwise(lines):
        assert before["end"] <= after["start"], after["id"]
    voices = {cue["id"] for cue in TIMELINE["cues"] if cue["kind"] == "voice"}
    assert voices == {f"opening/{line['id']}" for line in lines}


def test_audio_cues_follow_the_router_naming_contract():
    allowed = {"music", "music_stop", "voice", "world", "ui", "battle"}
    for cue in TIMELINE["cues"] + TIMELINE["end_cues"]:
        assert cue["kind"] in allowed, cue
        assert cue["id"].replace("/", "").replace("_", "").isalnum(), cue
    music = {cue["id"] for cue in TIMELINE["cues"] if cue["kind"] == "music"}
    assert "opening_theme" in music


def test_cues_are_documented_for_the_audio_team():
    doc = (ROOT / "docs/rework/OPENING_THE_LAST_ACCORD.md").read_text()
    for cue in TIMELINE["cues"]:
        name = cue["id"].split("/")[-1]
        assert name in doc, cue["id"]


def test_assets_rebuild_identically(rebuilds_identically):
    rebuilds_identically(sorted(ASSETS.glob("*.png")) + sorted(ASSETS.glob("*.json")), builder.main)


def test_movie_is_presentation_only_and_wired_into_the_boot_flow():
    forbidden = {"damage", "power", "accuracy", "cooldown", "status_chance"}

    def keys(value):
        if isinstance(value, dict):
            for key, item in value.items():
                yield key
                yield from keys(item)
        elif isinstance(value, list):
            for item in value:
                yield from keys(item)

    assert forbidden.isdisjoint(keys(TIMELINE))
    boot = (GAME / "scripts/ui/boot_screen.gd").read_text()
    assert "Watch Opening" in boot and "OPENING_SCENE" in boot
    player = (GAME / "scripts/cinematics/cinematic_player.gd").read_text()
    assert "AudioRouter.play_voice" in player and "skip()" in player
