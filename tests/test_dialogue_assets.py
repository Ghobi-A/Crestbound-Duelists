"""Dialogue-referenced assets must actually exist.

`DialogueBox` reads an optional "portrait" field per entry and, if the
path resolves, shows a portrait beside the text — but it fails silent:
a missing or renamed asset just means no portrait, never an error. A
typo here plays through fine in-engine and is easy to miss, so it's
checked here instead.
"""

from __future__ import annotations

import json
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parents[1]
DIALOGUE_DIR = REPO_ROOT / "game" / "data" / "dialogue"
PORTRAITS_DIR = REPO_ROOT / "game" / "assets" / "portraits"
PAINTINGS_DIR = REPO_ROOT / "game/assets/ui/art/characters"  # UiArt "characters"
SMALL_DIR = REPO_ROOT / "game/assets/ui/art/portraits"       # UiArt "portraits"
MAP_SHEETS = json.loads((REPO_ROOT / "game/assets/overworld/authored.json").read_text())["aliases"]
EXPRESSIONS = {"neutral", "determined", "injured", "surprised", "intense"}

DIALOGUE_FILES = sorted(DIALOGUE_DIR.glob("*.json"))


def _portrait_references() -> list[tuple[str, str, str]]:
    """(file name, dialogue key, portrait value) for every entry that sets one."""
    refs: list[tuple[str, str, str]] = []
    for path in DIALOGUE_FILES:
        data = json.loads(path.read_text(encoding="utf-8"))
        for key, entries in data.items():
            for entry in entries:
                portrait = entry.get("portrait")
                if portrait:
                    refs.append((path.name, key, portrait))
    return refs


CHARACTERS = json.loads((REPO_ROOT / "game/assets/rework/characters.json").read_text())


def _record_portrait(portrait: str) -> bool:
    """CharacterPresentation.portrait: a manifest record (by id or alias)
    crops its portrait_rect from its atlas, before any portraits/ folder.
    "player" is Kai as he is now (StoryStage.resolve): Unbonded until Civara."""
    if portrait == "player":
        portrait = "kai_unbonded"
    for record_id, record in CHARACTERS["characters"].items():
        if portrait == record_id or portrait in record.get("aliases", []):
            atlas = str(record.get("atlas", CHARACTERS["atlas"])).removeprefix("res://")
            return "portrait_rect" in record and (REPO_ROOT / "game" / atlas).is_file()
    return False


@pytest.mark.parametrize("file_name,key,portrait", _portrait_references())
def test_dialogue_portrait_asset_exists(file_name: str, key: str, portrait: str) -> None:
    painted = (PAINTINGS_DIR / f"{portrait}.png").is_file()   # StoryStage stands them up large
    small = (SMALL_DIR / f"{portrait}.png").is_file() or portrait in MAP_SHEETS   # or cut from who they are on the map
    assert painted or small or _record_portrait(portrait) or (PORTRAITS_DIR / portrait / "neutral.png").is_file(), (
        f"{file_name}:{key} references portrait '{portrait}', "
        f"but it has no painting, no character record and no portraits/ folder"
    )


@pytest.mark.parametrize("path", DIALOGUE_FILES, ids=lambda p: p.name)
def test_dialogue_file_is_valid_json(path: Path) -> None:
    json.loads(path.read_text(encoding="utf-8"))


@pytest.mark.parametrize("path", DIALOGUE_FILES, ids=lambda p: p.name)
def test_dialogue_entries_have_speaker_and_lines(path: Path) -> None:
    data = json.loads(path.read_text(encoding="utf-8"))
    for key, entries in data.items():
        assert isinstance(entries, list) and entries, f"{path.name}:{key} has no entries"
        for entry in entries:
            assert "speaker" in entry, f"{path.name}:{key} entry missing 'speaker'"
            lines = entry.get("lines")
            assert isinstance(lines, list) and lines, f"{path.name}:{key} entry has no lines"
            assert entry.get("expression", "neutral") in EXPRESSIONS, (
                f"{path.name}:{key} uses an unsupported portrait expression"
            )


def test_expression_portraits_may_fall_back_to_neutral() -> None:
    """The slice intentionally directs expressions before every authored crop
    exists; DialogueBox must retain the documented neutral fallback."""
    dialogue = (REPO_ROOT / "game/scripts/ui/dialogue_box.gd").read_text(encoding="utf-8")
    source = (REPO_ROOT / "game/scripts/art/character_presentation.gd").read_text(encoding="utf-8")
    assert "CharacterPresentation.apply_portrait" in dialogue
    assert 'path = "res://assets/portraits/%s/neutral.png" % key' in source
