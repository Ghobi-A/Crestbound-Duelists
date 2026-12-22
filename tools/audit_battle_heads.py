"""Measure how large each person's head is on the battle screen.

Battle figures are scaled so that every body stands 39 logical pixels tall
(duelist_sprite.gd). That makes a big-headed drawing look like a child beside
the others even though its height is right, which is how Joey used to look.
This reports the head (crown to chin) at that scale next to Kai's.

The crown and chin rows are read by eye and kept in
battle_head_landmarks.json together with a hash of the picture they were read
from. After a redraw, read them again, edit the file and run --stamp.

    python tools/audit_battle_heads.py          # report
    python tools/audit_battle_heads.py --stamp  # record the measured pictures
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LANDMARKS = ROOT / "tools/battle_head_landmarks.json"
SOURCES = ROOT / "tools/battle_sources"
SHEETS = ROOT / "game/assets/battle/cast"
BODY = 39.0          # logical px, duelist_sprite.gd
KAI = ("kai_unbonded", "kai_warrior", "kai_guardian", "kai_mage", "kai_sorcerer", "kai_assassin", "kai_neutral")
TOLERANCE = 0.20     # of Kai's head
# Painted for conversations and drawn before this check; never seen in a battle.
STORY_ONLY = {"silas"}


def frame_hash(name: str) -> str:
    return hashlib.sha256((SOURCES / name / "idle_00.png").read_bytes()).hexdigest()


def measure() -> dict[str, float]:
    """Head height in logical px, per person."""
    heads = json.loads(LANDMARKS.read_text())["heads"]
    out = {}
    for name, (crown, chin) in heads.items():
        height = json.loads((SHEETS / f"{name}.json").read_text())["body_height"]
        out[name] = (chin - crown) * BODY / height
    return out


def kai(measured: dict[str, float]) -> float:
    return sum(measured[name] for name in KAI) / len(KAI)


def main() -> None:
    if "--stamp" in sys.argv:
        text = LANDMARKS.read_text()
        data = json.loads(text)
        stamps = ",\n".join(f'    "{name}": "{frame_hash(name)}"' for name in data["heads"])
        LANDMARKS.write_text(text[: text.index('  "frame"')] + '  "frame": {\n' + stamps + "\n  }\n}\n")
    measured = measure()
    reference = kai(measured)
    print(f"Kai's head, average of {len(KAI)} forms: {reference:.2f} px")
    for name, size in sorted(measured.items(), key=lambda item: -item[1]):
        off = size / reference - 1
        note = "never in battle" if name in STORY_ONLY else "" if abs(off) <= TOLERANCE else "OUT"
        print(f"{name:20} {size:5.2f} px  {off:+5.0%}  {note}")


if __name__ == "__main__":
    main()
