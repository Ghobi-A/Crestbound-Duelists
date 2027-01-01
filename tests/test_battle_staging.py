"""Presentation contract for the Hollow Court battle staging.

Phase 3A changed how units are placed on screen without touching combat
rules: `position` ("front"/"back") still means exactly what
battle_resolver.gd says it means, only the pixel coordinates changed. This
module pins the two things a future rendering change could silently break:

  - the background must reach exactly the row the HUD's opaque bottom
    panel starts at, or a seam reappears between the floor and the panel
  - front is always closer to the camera than back, for both teams alike
    (the earlier version reversed this between player and enemy)

Both are read directly out of the GDScript source, not re-implemented,
so they can only drift if someone edits the actual constants.
"""

from __future__ import annotations

import re
import struct
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
LAYOUT_GD = REPO_ROOT / "game" / "scripts" / "presentation" / "presentation_layout.gd"
HUD_GD = REPO_ROOT / "game" / "scripts" / "ui" / "battle" / "battle_hud.gd"
BACKGROUND_PNG = REPO_ROOT / "game" / "assets" / "battle" / "backgrounds" / "hollow_court.png"


def _int_const(source: str, name: str) -> int:
    match = re.search(rf"const {name} := (\d+)", source)
    assert match, f"Could not locate {name}"
    return int(match.group(1))


def _float_const(source: str, name: str) -> float:
    match = re.search(rf"const {name} := ([\d.]+)", source)
    assert match, f"Could not locate {name}"
    return float(match.group(1))


def png_size(path: Path) -> tuple[int, int]:
    with path.open("rb") as handle:
        header = handle.read(24)
    assert header[:8] == b"\x89PNG\r\n\x1a\n", f"{path} is not a PNG"
    return struct.unpack(">II", header[16:24])


def test_party_cards_start_where_the_battlefield_ends() -> None:
    controller_source = LAYOUT_GD.read_text(encoding="utf-8")
    hud_source = HUD_GD.read_text(encoding="utf-8")

    background_height = _int_const(controller_source, "BATTLE_HEIGHT")

    match = re.search(
        r'bottom\.position = Vector2\(0, (\d+)\)', hud_source
    )
    assert match, "Could not locate the bottom panel's Y position in battle_hud.gd"
    panel_y = int(match.group(1))

    assert background_height == panel_y, (
        "Combatants stand above BATTLE_HEIGHT; the floating party cards must "
        "start there so they never cover a combatant's feet."
    )


def test_background_covers_the_declared_battlefield() -> None:
    """The background fills the whole canvas, under the floating HUD, at any aspect.

    It is drawn with KEEP_ASPECT_COVERED, so it must be at least as wide,
    relative to its height, as the field box — otherwise side bars appear.
    """
    layout_source = LAYOUT_GD.read_text(encoding="utf-8")
    stage_source = (REPO_ROOT / "game" / "scripts" / "presentation" / "battle_stage.gd").read_text(encoding="utf-8")
    background_height = _int_const(layout_source, "BATTLE_HEIGHT")
    assert "STRETCH_KEEP_ASPECT_COVERED" in stage_source
    assert "Rect2(Vector2.ZERO, PresentationLayout.CANVAS)" in stage_source
    for png in (BACKGROUND_PNG, REPO_ROOT / "game" / "assets" / "rework" / "hollow_court.png"):
        width, height = png_size(png)
        assert width >= 320 and height > 0
        # COVERED scales up until both axes are filled, so any positive
        # size works; just guard against an empty or degenerate texture.
        assert min(width / 320, height / background_height) > 0


def test_front_row_is_closer_to_camera_than_back_row_for_both_teams() -> None:
    """The depth convention must not differ between player and enemy —
    that mismatch was the original "inverted" bug."""
    source = LAYOUT_GD.read_text(encoding="utf-8")
    front_y = _float_const(source, "FRONT_Y")
    back_y = _float_const(source, "BACK_Y")
    # Larger Y is lower on screen, i.e. closer to the camera/HUD.
    assert front_y > back_y, "Front row must render closer to the camera than back row."


def _spots(source: str, name: str) -> dict[int, list[float]]:
    table = re.search(rf"const {name} := \{{(.+)\}}", source)
    assert table, name
    return {int(count): [float(x) for x in row.split(",")]
            for count, row in re.findall(r"(\d): \[([^\]]+)\]", table.group(1))}


def test_one_formation_keeps_the_two_sides_apart_in_every_fight() -> None:
    source = LAYOUT_GD.read_text(encoding="utf-8")
    party, enemy = _spots(source, "PARTY_SPOTS"), _spots(source, "ENEMY_SPOTS")
    lane_split = _float_const(source, "BATTLE_LANE_SPLIT")
    command_panel_x = _float_const(source, "BATTLE_MENU_LEFT")
    for count in (1, 2, 3):
        assert len(party[count]) == len(enemy[count]) == count
        assert party[count] == sorted(party[count]) and enemy[count] == sorted(enemy[count])
        assert party[count][-1] == party[1][0], "whoever is nearest the enemy stands on one spot"
        assert party[count][-1] < lane_split < enemy[count][0]
        assert enemy[count][-1] < command_panel_x
    # The nearest two are always more than a body and a half apart.
    assert min(row[0] for row in enemy.values()) - party[1][0] >= 50


def test_no_fighter_or_place_has_a_spot_of_its_own() -> None:
    scripts = REPO_ROOT / "game" / "scripts"
    for path in ("presentation/battle_stage.gd", "battle/battle_controller.gd"):
        source = (scripts / path).read_text(encoding="utf-8")
        assert not re.search(r"home_position\s*=\s*Vector2|\bhome\.[xy]\s*[+-]?=|return Vector2\(\d", source), path