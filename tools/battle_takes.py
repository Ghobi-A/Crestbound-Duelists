"""Reviewed combat clips: which frames play, and where each blow lands.

Every clip is one lossless strip, tools/battle_sources/<record>/takes/<state>.webp,
or takes/awakened/<state>.webp for the form a Duelist wears while Awakened.
Frame 0 of a strip is the pose it was animated from. An entry is
(frames, contact, fps): `frames` lists the frames that play, in order (None =
all of them), and `contact` is the position in that list where the blow lands,
picked by eye. Built by tools/build_battle_sheets.py; coverage is recorded in
docs/AWAKENED_ANIMATION_AUDIT.md.
"""
from __future__ import annotations

ALL = tuple(range(1, 12))

# Loops and reactions of the awakened form: (frames, fps, loop).
AWAKENED_BASE = {
    "idle": (tuple(range(8)), 9, True),
    "hit": ((2, 3, 4, 3, 2), 14, False),
    "brace": ((1, 2, 3, 4), 14, False),
    "awaken": (None, 13, False),
}
# Where the light breaks in the transformation, as a frame of its clip.
AWAKEN_BURST = 10
AWAKENED_BASE_TAKES = {
    "kai_sorcerer": {"hit": ((4, 4, 4, 4), 14, False)},   # the one frame that recoils
}
# Clips for the ordinary form. "attack" replaces the older basic attack.
NORMAL = {
    "kai_warrior": {
        "attack": ((1, 2, 3, 5, 6, 7, 8, 10, 11), 3, 14),
        "reckless_charge": ((1, 2, 3, 4, 5, 6, 7, 9, 10, 11), 4, 14),
        "sundering_blow": ((1, 2, 3, 4, 5, 6, 8, 10, 11), 4, 14),
        "iron_cleave": ((1, 2, 3, 4, 5, 6, 8, 9, 10, 11), 4, 14),
        "battle_trance": ((1, 3, 5, 6, 8, 9, 10, 11), 6, 13),
        "rallying_roar": ((2, 3, 4, 5, 6, 7, 8, 9, 10, 11), 2, 13),
    },
    "kai_guardian": {
        "attack": ((1, 2, 3, 4, 5, 6, 8, 9, 10, 11), 3, 14),
        "fortify": (ALL, 2, 13),
        "avalanche": ((1, 2, 3, 4, 5, 6, 9, 10, 11), 3, 13),
        "shield_toss": (ALL, 4, 14),
        "earthbreaker": ((1, 2, 3, 4, 5, 6, 7, 8, 10, 11), 3, 13),
        "tremor_bash": ((1, 2, 3, 4, 5, 6, 8, 9, 10, 11), 3, 13),
        "bulwark_hymn": ((1, 2, 3, 5, 6, 7, 8, 9, 10, 11), 4, 13),
    },
    "kai_assassin": {
        "attack": (ALL, 3, 15),
        "cripple": ((1, 2, 3, 4, 5, 6, 7, 8, 10, 11), 3, 15),
        # Frames 4 to 6 drip the venom as a hard ladder.
        "venom_blade": ((1, 3, 7, 8, 9, 10, 11, 12), 4, 13),
        "throat_strike": ((1, 2, 3, 5, 6, 7, 9, 10, 11), 3, 15),
        "hollow_mark": ((2, 3, 4, 5, 7, 8, 9, 10, 11), 5, 15),
        "smoke_step": ((2, 3, 4, 5, 6, 7, 8, 9), 4, 14),
    },
    "kai_mage": {
        "mind_pierce": ((1, 2, 3, 4, 6, 7, 8, 9, 10, 11), 4, 14),
        "overload": ((1, 2, 3, 4, 6, 8, 9, 10, 11), 6, 14),
        "stone_lance": ((3, 4, 5, 6, 8, 9, 10, 11), 5, 13),
        "binding_glyph": ((2, 3, 4, 5, 6, 7, 8, 9, 10, 11), 7, 14),
        "frost_bind": ((1, 3, 4, 5, 6, 7, 8, 9, 10, 11), 3, 14),
        "starfall": ((1, 2, 3, 4, 6, 7, 8, 9, 10, 11), 6, 14),
        "kindle_storm": ((1, 2, 3, 4, 5, 6, 8, 9, 10, 11), 7, 15),
    },
    "kai_sorcerer": {
        "attack": (ALL, 4, 15),
        # The turn that winds the swirl up in his palm: his everyday Flame.
        "maelstrom": ((0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 14, 15), 10, 18),
        "hex": ((1, 2, 3, 4, 6, 8, 9, 10, 11), 6, 14),
        "withering_curse": ((2, 3, 4, 5, 7, 9, 10, 11, 12), 6, 14),
        "stone_whisper": (ALL, 4, 14),
        "null_burst": ((1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12), 8, 14),
        "nightbloom": (ALL, 4, 13),
    },
    "kai_neutral": {
        "focus_shift": (ALL, 3, 14),
        "tidal_palm": (ALL, 4, 14),
        "mirror_stance": ((1, 3, 5, 6, 8, 10, 11, 12), 5, 13),
        "turning_point": (ALL, 4, 14),
        "wayfinder_gale": (ALL, 4, 14),
    },
    "kai_unbonded": {
        "shoulder_check": ((1, 2, 3, 5, 6, 7, 8, 9, 10, 11), 4, 14),
        "wild_swing": ((1, 2, 3, 4, 5, 6, 8, 10, 11), 4, 14),
        # Straight out of the raised guard, so it opens on the coiled pose.
        "counterblow": ((3, 4, 5, 6, 7, 8, 10, 11), 2, 14),
        "crest_flare": ((1, 2, 4, 6, 8, 9, 10, 11, 12), 5, 14),
        "overflow": ((1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12), 5, 14),
        "steady_footing": ((3, 4, 5, 6, 7, 8, 10, 11), 3, 12),
    },
    "almyra": {
        "aegis_rebuke": ((1, 2, 3, 4, 5, 6, 8, 9, 10, 11), 3, 14),
        "fortify": (ALL, 3, 13),
        "avalanche": ((1, 2, 3, 4, 5, 6, 7, 9, 10, 11), 4, 13),
        "shield_toss": (ALL, 4, 14),
    },
    "hale": {
        "hex": (ALL, 9, 16),
        "voidfire": ((1, 2, 3, 4, 5, 6, 8, 10, 11), 3, 13),
        "withering_curse": ((3, 4, 5, 6, 8, 9, 10, 11, 12), 6, 14),
        "black_lightning": ((1, 2, 3, 4, 5, 6, 8, 9, 10, 11), 7, 14),
    },
    "liora": {
        "binding_glyph": ((1, 2, 3, 4, 5, 7, 8, 9, 10, 11), 5, 14),
        "starfall": ((1, 2, 3, 4, 5, 6, 8, 9, 10, 11), 7, 14),
        "brace": ((1, 2, 3, 4), None, 14),
        "mind_pierce": ((1, 2, 3, 5, 6, 8, 9, 10, 11), 6, 14),
        "fireball": (ALL, 5, 14),
    },
    "danfor": {"danfor_shield_rush": (ALL, 4, 13)},
    "rin": {
        "rin_riposte": (ALL, 6, 15),
        "rin_last_courtesy": (ALL, 6, 15),
    },
    "garrick": {"garrick_weight": ((1, 2, 3, 4, 8, 9, 10, 11, 12), 5, 13)},
}
# The awakened kit and Art, one clip each.
# Frames left out here mostly drew a flat disc, beam or star where the effect
# goes: CrestCast (game/scripts/presentation/fx) throws the real one.
AWAKENED = {
    "kai_warrior": {
        "crimson_cleave": (ALL, 3, 14),
        "bloodrush": (ALL, 5, 15),
        "headsmans_leap": ((2, 3, 4, 5, 6, 8, 9, 10, 11, 12), 6, 14),
        "undercut_sweep": ((1, 2, 3, 4, 5, 8, 9, 10, 11), 6, 14),
    },
    "kai_guardian": {
        "tidewall": (ALL, 4, 14),
        "aegis_tide": ((1, 2, 3, 4, 7, 4, 7, 8, 9, 10, 11), 5, 14),
        "seawall_crash": ((1, 2, 3, 4, 5, 6, 7, 9, 10, 11), 3, 13),
        "aegis_rebuke": ((1, 2, 3, 4, 5, 6, 7, 8, 10, 11), 4, 14),
    },
    "kai_assassin": {
        # Frames 6 and 8 hold only stray shards: he would be gone too long.
        "shatterstep": ((2, 3, 4, 5, 7, 9, 10, 11), 6, 15),
        "mirror_flurry": (ALL, 9, 17),
        "final_glint": (ALL, 4, 13),
        "siphon_edge": (ALL, 5, 14),
    },
    "kai_mage": {
        "flame_lance": ((1, 2, 3, 4, 6, 7, 8, 9, 10, 12), 4, 14),
        "ember_rain": (ALL, 3, 13),
        "sunfall": ((1, 2, 2, 2, 2, 2, 8, 9, 10, 11), 7, 13),
        "fireball": ((1, 2, 3, 4, 7, 7, 8, 9, 10, 11), 6, 14),
    },
    "kai_sorcerer": {
        "void_chain": ((1, 2, 3, 4, 6, 7, 8, 9, 10, 11), 4, 14),
        "unweave": ((1, 2, 3, 4, 7, 7, 8, 9, 10, 11), 4, 14),
        "event_horizon": ((1, 2, 3, 3, 3, 3, 3, 9, 9, 10, 11), 7, 14),
        "black_lightning": ((1, 2, 3, 5, 6, 7, 8, 10, 11), 3, 13),
    },
    "kai_neutral": {
        "thornlash": ((1, 2, 3, 4, 5, 8, 9, 10, 11), 5, 15),
        "regrowth": (ALL, 5, 13),
        "worldroot_verdict": ((1, 2, 3, 5, 6, 7, 8, 9, 10, 11), 3, 13),
        # Frames 2 to 4 draw a wooden arrow; the arrow of light starts at 5.
        "wayfarers_bow": ((1, 5, 6, 7, 9, 10, 11), 5, 13),
    },
    "kai_unbonded": {
        "kai_strike": (ALL, 4, 15),
        "shoulder_check": (ALL, 3, 14),
        "crest_flare": ((1, 2, 3, 4, 4, 8, 9, 10, 11, 12), 5, 14),
        "overflow": ((1, 8, 9, 10, 9, 10, 9, 10, 11, 12), 6, 14),
    },
    "almyra": {
        "tidewall": (ALL, 4, 14),
        # Frames 6 and 8 to 11 carry a grey smudge above the ward.
        "aegis_tide": ((1, 2, 3, 4, 5, 7, 5, 7, 5, 12), 5, 13),
        "seawall_crash": (ALL, 4, 13),
        "aegis_rebuke": (ALL, 4, 14),
    },
    "hale": {
        "void_chain": ((1, 2, 3, 4, 5, 6, 10, 11), 4, 14),
        # Frames 4 to 7 drew something like a letter in the sigil.
        "unweave": ((1, 2, 3, 8, 9, 10, 11), 4, 13),
        "event_horizon": ((1, 2, 3, 3, 3, 3, 8, 9, 10, 11), 6, 13),
        "black_lightning": (ALL, 4, 14),
    },
    "liora": {
        "flame_lance": (ALL, 5, 14),
        "ember_rain": (ALL, 3, 14),
        "sunfall": ((1, 2, 3, 3, 3, 3, 6, 8, 9, 10, 11), 6, 14),
    },
}
# A move with no clip of its own plays the one that suits it best. Awakened
# sheets need no entry: a move outside the kit plays the kit's clip for its slot.
ALIASES = {
    # Only the Entity moves are left without a clip; Entities are switched off.
    "almyra": {"lionfall_verdict": "avalanche"},
    "hale": {"procession_of_antlers": "voidfire"},
    "rin": {"rin_true_edge": "rin_last_courtesy"},
    "kai_sorcerer": {"flame": "maelstrom", "second_wind": "brace"},
    "kai_warrior": {"second_wind": "brace"},
    "kai_guardian": {"second_wind": "brace"},
    "kai_mage": {"second_wind": "brace"},
    "kai_assassin": {"second_wind": "brace"},
    "kai_neutral": {"second_wind": "brace"},
    "kai_unbonded": {"second_wind": "steady_footing", "follow_through": "wild_swing"},
}
# Clips put together from frames the sheet already has, in any order.
BORROWED = {
    # Joey was only ever drawn to stand, wince and cheer. Leaning back and
    # coming forward is a throw; both arms up is how he points.
    "joey": {
        "joey_stone": {"frames": [8, 9, 9, 9, 26, 27, 27, 26, 8], "fps": 14, "loop": False, "contact": 5},
        "joey_point": {"frames": [32, 33, 32, 33, 34, 35, 35, 32], "fps": 12, "loop": False, "contact": 3},
    },
    # Arm up, round, and let the rope go; then he looks to see where it went.
    "wick": {
        "wick_rope": {"frames": [8, 9, 10, 11, 10, 11, 12, 13, 13, 8], "fps": 14, "loop": False, "contact": 6},
    },
}
# Kai's unsettled Crest belongs to no class, so its kit is spelled out.
AWAKENED_SLOTS = {
    "kai_unbonded": {"basic": "kai_strike", "signature": "crest_flare", "gambit": "overflow"},
}
AWAKENED_CLASS = {"almyra": "guardian", "hale": "sorcerer", "liora": "mage"}


def awakened_slots(name: str, classes: dict) -> dict:
    """Slot -> the clip a move of that slot plays in the awakened form."""
    if name in AWAKENED_SLOTS:
        return AWAKENED_SLOTS[name]
    record = classes[AWAKENED_CLASS.get(name, name.removeprefix("kai_"))]
    kit = record["awakened_move_ids"]
    slots = dict(zip(("basic", "signature", "gambit"), kit))
    art = record["art_move"]
    slots["art"] = art if art in AWAKENED[name] else kit[2]
    return slots
