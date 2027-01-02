"""Combat sounds: what tools/build_combat_audio.py makes, and the rules the
battle plays them by (docs/COMBAT_SOUND.md)."""
from __future__ import annotations

import importlib.util
import json
import re
import shutil
from pathlib import Path

import numpy as np
import pytest

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
OUT = GAME / "assets/audio/sfx/battle"
CUES = json.loads((ROOT / "tools/audio_sources/combat_sfx.json").read_text(encoding="utf-8"))["cues"]
MOVES = json.loads((GAME / "data/moves.json").read_text(encoding="utf-8"))
SCRIPT = (GAME / "scripts/presentation/battle_presentation.gd").read_text(encoding="utf-8")
CRESTS = {"kai", "warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"}
spec = importlib.util.spec_from_file_location("build_combat_audio", ROOT / "tools/build_combat_audio.py")
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)


def resolves(cue: str) -> bool:
    return (OUT / f"{cue}.ogg").is_file() or (OUT / f"{cue}_1.ogg").is_file()


def constant(name: str) -> str:
    return re.search(rf"^const {name} := (.+)$", SCRIPT, re.M).group(1)


def noise(seconds: float, seed: int = 3) -> np.ndarray:
    return np.random.default_rng(seed).standard_normal((round(seconds * build.RATE), 1)) * 0.2


def steel_share(samples: np.ndarray) -> float:
    """How much of a sound sits where a blade rings (2.5-9 kHz)."""
    power = np.abs(np.fft.rfft(samples[:, 0])) ** 2
    pitch = np.fft.rfftfreq(len(samples), 1.0 / build.RATE)
    return float(power[(pitch > 2500) & (pitch < 9000)].sum() / power[pitch > 50].sum())


def test_every_cue_is_built_imported_and_has_its_sources():
    assert len({cue["id"] for cue in CUES}) == len(CUES)
    for cue in CUES:
        assert cue["role"] in build.ROLES, cue["id"]
        for take in cue["takes"]:
            assert build.source_for(cue, take).is_file(), (cue["id"], take)
        for layer in ("air", "edge"):
            assert len(cue.get(layer, cue["takes"])) == len(cue["takes"]), cue["id"]
            assert all((build.SOURCES / f"{stem}.mp3").is_file() for stem in cue.get(layer, [])), cue["id"]
        for out in build.outputs_for(cue):
            assert out.is_file(), out.name
            assert out.with_suffix(".ogg.import").is_file(), f"{out.name} not imported by Godot"
        if len(cue["takes"]) > 1:
            assert not (OUT / f"{cue['id']}.ogg").exists(), f"{cue['id']}.ogg would hide its numbered takes"


def test_every_crest_move_has_its_own_hit_and_swing():
    for move_id, move in MOVES.items():
        if move["class_id"] in CRESTS and move["slot"] != "art":
            assert resolves(f"impact_{move_id}"), move_id
            assert not move.get("sfx"), f"{move_id} borrows a sound over its own swing"
    for crest in CRESTS | {"body"}:
        assert resolves(f"swing_{crest}") and resolves(f"swing_{crest}_heavy"), crest
    assert all(resolves(f"awakening_{crest}") for crest in CRESTS - {"kai"})


def test_swings_are_as_long_as_the_battle_expects():
    assert float(constant("SWING_LEAD")) == build.LEADS["swing"]
    assert float(constant("SWING_LEAD_HEAVY")) == build.LEADS["swing_heavy"]
    assert float(constant("AWAKENING_BURST")) == build.AWAKENING_BURST


def test_who_holds_what_names_real_moves_and_people():
    for name in ("BARE_MOVES", "SWORD_MOVES"):
        assert set(json.loads(constant(name))) <= set(MOVES), name
    encounters = (ROOT / "data/encounters.yaml").read_text(encoding="utf-8")
    people = json.loads(constant("NO_STEEL"))
    assert set(people.values()) == {"wood", "fists"}
    for sheet in people:
        assert re.search(rf"\b{sheet}\b", encounters), sheet


def test_a_blow_starts_on_its_contact_with_weight_under_it():
    take = np.vstack([np.zeros((round(0.4 * build.RATE), 1)), noise(0.5) * np.linspace(1, 0, round(0.5 * build.RATE))[:, None] ** 3])
    light = build.build_take({"role": "basic", "crest": "assassin"}, take)
    heavy = build.build_take({"role": "gambit", "crest": "warrior"}, take)
    for blow, role in ((light, "basic"), (heavy, "gambit")):
        assert build.contact_at(blow) <= 0.01
        assert abs(build.window_rms_db(blow).max() - build.ROLES[role][0]) < 0.5
    low = lambda samples: build.window_rms_db(samples - build.without_rumble(samples, 250.0)).max() - build.window_rms_db(samples).max()
    assert low(heavy) > low(light) + 3.0


@pytest.mark.parametrize("role", ["swing", "swing_heavy"])
def test_a_swing_goes_quiet_before_the_blow(role):
    rise = np.sin(np.linspace(0, np.pi, round(0.4 * build.RATE)))[:, None] ** 2
    swing = build.build_take({"role": role}, noise(0.4) * rise)
    assert len(swing) <= round(build.LEADS[role] * build.RATE)
    levels = build.window_rms_db(swing, 0.02)
    assert levels[-1] < levels.max() - 12.0


def test_steel_rides_on_the_air_of_a_swing():
    t = np.arange(round(0.4 * build.RATE)) / build.RATE
    air = (np.sin(2 * np.pi * 400 * t) * np.sin(np.pi * t / 0.4) ** 2)[:, None] * 0.2
    strike = (np.sin(2 * np.pi * 4000 * t) * np.exp(-9 * t))[:, None]   # loudest at once, then fading
    plain, sword = (build.build_take({"role": "swing"}, *layers) for layers in ((air,), (strike, air)))
    assert steel_share(plain) < 0.05 < 0.3 < steel_share(sword)
    levels = build.window_rms_db(sword, 0.02)
    assert levels[0] < levels.max() - 6.0 and levels[-1] < levels.max() - 12.0


def test_every_sword_has_both_layers():
    assert {cue["id"] for cue in CUES if "air" in cue} == {"swing_kai", "swing_kai_heavy", "swing_warrior", "swing_warrior_heavy"}


@pytest.mark.skipif(shutil.which("ffmpeg") is None, reason="reads the built sounds with ffmpeg")
def test_a_sword_swing_rings_with_steel():
    swords = [cue for cue in CUES if "air" in cue]
    for cue in swords:
        for index, out in enumerate(build.outputs_for(cue)):
            air = build.build_take({"role": cue["role"]}, build.layer_for(cue, "air", index))
            built = build.decode(out, 1)
            assert steel_share(built) > 0.3, out.name
            assert steel_share(built) > 3 * steel_share(air), f"{out.name}: the blade is lost in the air"


def test_a_deep_boom_survives_a_phone_speaker():
    t = np.arange(build.RATE) / build.RATE
    boom = (np.sin(2 * np.pi * 55 * t) * np.exp(-3 * t))[:, None]
    above = lambda samples: build.window_rms_db(build.without_rumble(samples, 300.0)).max() - build.window_rms_db(samples).max()
    assert above(boom) < -30.0
    assert above(build.for_small_speakers(boom)) > -14.0
    bright = noise(0.3)
    assert build.for_small_speakers(bright) is bright
