"""Build the six Crest awakening cutscenes (game/data/cinematics/crest_awakening_<class>.json).

One template, tinted per Crest: the glow colour comes from each Crest's
awakening VFX sidecar (game/assets/vfx/awakening/<crest>.json) and the name
from data/crests.yaml, so nothing here is a second source of either. Played
after Kai confirms his Crest at the Sealed Choir (chapter_one.json
class_confirm_<class>). Deterministic: rerun after editing the template.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "tools"))

import loaders  # noqa: E402
from generate_combat_parity import CLASSES, DEFAULT_CRESTS  # noqa: E402

OUT = ROOT / "game/data/cinematics"
VFX = ROOT / "game/assets/vfx/awakening"
DURATION = 12.5
HAND = [322, 172]   # the burning sigil on Kai's hand in s5_crest.png


NARRATION = [(1.6, 4.6, "The six colours stop fighting.\nOne of them stays."),
             (5.6, 8.4, "It doesn't ask permission.\nIt answers.")]


def voice_cues() -> list:
    # Voiced by tools/build_cutscene_voice.py (shared crest_awakening set).
    return [{"kind": "voice", "id": f"crest_awakening/vo_{i:02d}", "at": start}
            for i, (start, _end, _text) in enumerate(NARRATION, start=1)
            if (ROOT / f"game/assets/audio/voice/crest_awakening/vo_{i:02d}.ogg").exists()]


def spaced(text: str) -> str:
    return "   ".join(" ".join(word) for word in text.upper().split())


def timeline(class_id: str) -> dict:
    crest_id = DEFAULT_CRESTS[class_id]
    crest = loaders.load_crests()[crest_id]
    glow = json.loads((VFX / f"{crest_id}.json").read_text())["glow"]
    return {
        "id": f"crest_awakening_{class_id}",
        "title": f"{crest['name']} awakens",
        "assets": "res://assets/cinematics/opening/",
        "duration": DURATION,
        "shots": [{
            "id": "awakening",
            "image": "s5_crest",
            "start": 0.0,
            "duration": DURATION,
            "fade_in": 1.2,
            "camera": {"from": [344, 192, 1.0], "to": [HAND[0] - 20, HAND[1] + 10, 1.35]},
            "elements": [
                {"type": "motes", "at": [0, 0], "size": [688, 384], "amount": 50, "lifetime": 5.0, "speed": 4,
                 "mote": 1.3, "color": glow, "drift": 0.3, "start": 0.5, "end": DURATION, "fade": 1.2},
                {"type": "glow", "at": HAND, "radius": 22, "color": glow, "grow_from": 0.2, "pulse": 0.18,
                 "rate": 0.8, "start": 1.5, "end": 5.2, "fade": 0.6},
                {"type": "glow", "at": HAND, "radius": 70, "color": glow, "grow_from": 0.1, "pulse": 0.1,
                 "rate": 0.5, "start": 5.0, "end": DURATION, "fade": 1.0},
                {"type": "glow", "at": [344, 192], "radius": 420, "color": glow, "alpha": 0.28,
                 "start": 5.1, "end": DURATION, "fade": 1.6},
            ],
        }],
        "narration": [{"id": f"c{i}", "start": start, "end": end, "text": text}
                      for i, (start, end, text) in enumerate(NARRATION, start=1)],
        "titles": [
            {"text": spaced(crest["name"]), "y": 30, "size": 12, "tracking": 3.0, "start": 8.4, "end": 11.8,
             "fade": 1.0, "color": glow},
            {"text": "A W A K E N E D", "y": 45, "size": 7, "tracking": 3.0, "start": 8.9, "end": 11.8,
             "fade": 1.0, "color": "#c9a55a"},
        ],
        "pulses": [5.0],
        "fades": [{"start": 11.4, "end": DURATION + 0.5, "fade": 1.0}],
        "cues": [
            {"kind": "battle", "id": "resonance_gain", "at": 1.5, "volume_db": -6.0},
            {"kind": "battle", "id": "awakening", "at": 5.0, "volume_db": -2.0},
            {"kind": "battle", "id": "resonance_ready", "at": 8.4, "volume_db": -4.0},
        ] + voice_cues(),
        "end_cues": [],
    }


def main() -> None:
    for class_id in CLASSES:
        path = OUT / f"crest_awakening_{class_id}.json"
        path.write_text(json.dumps(timeline(class_id), indent=1) + "\n")
        print(f"Wrote {path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
