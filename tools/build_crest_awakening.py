"""Build the six Crest awakening cutscenes (game/data/cinematics/crest_awakening_<class>.json).

Three shots each: the light on Kai's hand, the place that Crest opens on to,
and Kai as it leaves him. The first and last are shared; the middle one is
staged per Crest in STAGES. The glow colour comes from each Crest's awakening
VFX sidecar (game/assets/vfx/awakening/<crest>.json), the name from
data/crests.yaml and the figure from the Awakened battle sheet, so nothing
here is a second source of any of them. Played after Kai confirms his Crest at
the Sealed Choir (chapter_one.json class_confirm_<class>). Deterministic:
rerun after editing.
"""
from __future__ import annotations

import json
import math
import random
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "tools"))

import loaders  # noqa: E402
from generate_combat_parity import CLASSES, DEFAULT_CRESTS  # noqa: E402

OUT = ROOT / "game/data/cinematics"
VFX = ROOT / "game/assets/vfx/awakening"
CAST = ROOT / "game/assets/battle/cast"
VISIONS = "res://assets/cinematics/visions/"
DURATION = 18.0
OPENS, STANDS = 5.0, 11.4          # when the place appears, when Kai fills the frame
ASIDE = 80                         # how far right of centre the words stand beside his portrait
HAND = [322, 172]                  # the burning sigil on Kai's hand in s5_crest.png
CRESTS = ["#ff6149", "#2293ff", "#ff8b1f", "#a655ff", "#95e4ff", "#3bff89"]

NARRATION = [(1.6, 4.6, "The six colours stop fighting.\nOne of them stays."),
             (5.6, 8.4, "It doesn't ask permission.\nIt answers.")]
# The third line is each Crest's own (voice/crest_awakening/<class>.ogg).
ANSWERS = {
    "warrior": "Crimson, for the ones\nwho get back up.",
    "guardian": "Azure, for the ones\nwho stand in the doorway.",
    "mage": "Ember, for the ones\nwho cannot leave a thing alone.",
    "sorcerer": "Eclipse, for the ones\nwho decide where the light falls.",
    "assassin": "Glass, for the ones\nwho only need one opening.",
    "neutral": "Verdant, for the ones\nwho will not be one thing.",
}


def motes(glow: str, amount: int, speed: float, size: float, drift: float, end: float, **more) -> dict:
    return {"type": "motes", "at": [0, 0], "size": [688, 384], "amount": amount, "lifetime": 5.0, "speed": speed,
            "mote": size, "color": glow, "drift": drift, "start": 0.0, "end": end, "fade": 0.8, **more}


def shine(at: list, radius: float, glow: str, start: float, end: float, **more) -> dict:
    return {"type": "glow", "at": at, "radius": radius, "color": glow, "start": start, "end": end, "fade": 0.6, **more}


def mist(box: list, glow: str, drift: float, **more) -> dict:
    """Low cloud in a box [x, y, width, height] of the painting."""
    return {"type": "mist", "at": box[:2], "size": box[2:], "color": glow, "drift": drift, "fade": 0.0, **more}


def ring(at: list, radius: float, glow: str, start: float, length: float = 1.3, **more) -> dict:
    return {"type": "ring", "at": at, "radius": radius, "color": glow, "start": start, "end": start + length, "fade": 0.35, **more}


def cracks(at: list, reach: float, seed: int) -> list:
    """Jagged splits running out over the ground from under his feet."""
    rng = random.Random(seed)
    paths = []
    for i in range(9):
        angle = math.tau * (i + rng.uniform(-0.3, 0.3)) / 9
        x, y = at
        path = [[x, y]]
        for _ in range(rng.randint(5, 8)):
            turn = angle + rng.uniform(-0.6, 0.6)
            step = reach / 6 * rng.uniform(0.6, 1.25)
            x, y = x + math.cos(turn) * step, y + math.sin(turn) * step * 0.24
            path.append([round(x, 1), round(y, 1)])
        paths.append(path)
    return paths


def tendrils(at: list) -> list:
    """Shoots that run out over the floor from his feet and curl up at the end."""
    paths = []
    for side, reach, lift, curl in [(-1, 112, 34, 15), (1, 124, 40, 17), (-1, 186, 20, 12), (1, 196, 24, 13), (-1, 62, 20, 9), (1, 70, 24, 10)]:
        x, y = at
        path = [[round(x + side * reach * i / 14, 1), round(y + 14 * math.sin(math.pi * i / 14) - lift * (i / 14) ** 4, 1)] for i in range(15)]
        cx, cy = path[-1][0], path[-1][1] - curl
        path += [[round(cx + side * curl * (1 - k / 22) * math.sin(k * 0.42), 1), round(cy + curl * (1 - k / 22) * math.cos(k * 0.42), 1)]
                 for k in range(1, 20)]
        paths.append(path)
    return paths


class Figure:
    """Kai's Awakened battle sheet, set down at `feet` and `tall` pixels high."""

    def __init__(self, class_id: str, feet: list, tall: float):
        self.sheet = f"kai_{class_id}_awakened"
        self.info = json.loads((CAST / f"{self.sheet}.json").read_text())
        self.feet = feet
        self.scale = round(tall / self.info["body_height"], 3)

    def clip(self, states: list, start: float, end: float, **more) -> dict:
        return {"type": "clip", "sheet": self.sheet, "states": states, "at": self.feet, "scale": self.scale,
                "start": start, "end": end, "fade": 0.25, **more}

    def lands(self, states: list, start: float, name: str) -> float:
        """When `name`'s blow lands, for a clip that begins at `start`."""
        at = start
        for state in states:
            entry = self.info["states"][state]
            if state == name:
                return round(at + entry["contact"] / entry["fps"], 2)
            at += entry["count"] / entry["fps"]
        raise KeyError(name)


def crimson(glow: str, end: float) -> dict:
    """The field where the old wars ended. He was down; he is getting up."""
    kai = Figure("warrior", [338, 350], 182)
    states = ["hit", "brace", "awaken", "crimson_cleave", "idle"]
    rises, cuts = kai.lands(states, 0.7, "awaken"), kai.lands(states, 0.7, "crimson_cleave")
    x, y = kai.feet
    return {
        "image": "res://assets/cinematics/opening/s1_battlefield", "camera": {"from": [300, 300, 2.0], "to": [350, 226, 1.14], "by": 3.0},
        "elements": [
            motes(glow, 70, 16, 1.8, 0.5, end),
            shine([x, y - 90], 190, glow, rises - 0.4, end, grow_from=0.3, pulse=0.12, rate=1.6, alpha=0.75),
            {"type": "crack", "together": True, "width": 1.3, "color": "#ff9a5c", "alpha": 0.95, "start": rises, "end": rises + 0.45,
             "fade": 0.0, "persist": True, "paths": cracks([x, y], 230, 7)},
            {"type": "crack", "together": True, "width": 4.5, "color": glow, "alpha": 0.28, "start": rises, "end": rises + 0.45,
             "fade": 0.0, "persist": True, "paths": cracks([x, y], 230, 7)},
            ring([x, y], 260, glow, rises),
            {"type": "shadow", "at": [x, y], "radius": 44, "start": 0.3, "end": end, "alpha": 0.7},
            kai.clip(states, 0.7, end, silhouette="#1a0f12", reveal=2.0)],
        "blows": [(rises, 3.6), (cuts, 2.6)],
        "sounds": [("rejected_hum", 0.3, -8.0), ("heavy_physical", rises, -2.0), ("hit_heavy", cuts, -3.0)]}


def azure(glow: str, end: float) -> dict:
    """The Drowned Gallery's two watchers light, one after the other, and he stands between them."""
    kai = Figure("guardian", [344, 348], 186)
    states = ["brace", "awaken", "aegis_tide", "idle"]
    rises, shuts = kai.lands(states, 2.0, "awaken"), kai.lands(states, 2.0, "aegis_tide")
    x, y = kai.feet
    return {
        "image": VISIONS + "azure", "camera": {"from": [196, 88, 2.1], "to": [344, 232, 1.12], "by": 3.1},
        "elements": [
            motes(glow, 46, 5, 1.5, 0.0, end),
            shine([196, 66], 15, "#9fe0ff", 0.4, end, pulse=0.12, rate=0.6),
            shine([484, 66], 15, "#9fe0ff", 1.2, end, pulse=0.12, rate=0.6),
            shine([196, 150], 90, glow, 0.6, end, alpha=0.5, grow_from=0.3),
            shine([484, 150], 90, glow, 1.4, end, alpha=0.5, grow_from=0.3),
            shine([x, y - 90], 210, glow, rises - 0.4, end, grow_from=0.3, pulse=0.06, rate=0.5, alpha=0.7),
            ring([x, y], 180, glow, rises, 1.8), ring([x, y], 260, glow, rises + 0.35, 1.9), ring([x, y], 340, "#bfe9ff", shuts, 1.6),
            {"type": "shadow", "at": [x, y], "radius": 50, "start": 1.6, "end": end, "alpha": 0.7},
            kai.clip(states, 2.0, end, silhouette="#0a1420", reveal=1.4)],
        "blows": [(rises, 2.0), (shuts, 3.2)],
        "sounds": [("spell_gather", 0.4, -8.0), ("art_aegis", rises, -2.0), ("guard_clang", shuts, -3.0)]}


def ember(glow: str, end: float) -> dict:
    """A library on fire, and the one person in it still reading. The camera climbs with the pages."""
    kai = Figure("mage", [334, 352], 188)
    states = ["awaken", "ember_rain", "idle"]
    rises, rains = kai.lands(states, 1.0, "awaken"), kai.lands(states, 1.0, "ember_rain")
    x, y = kai.feet
    return {
        "image": VISIONS + "ember", "camera": {"from": [334, 330, 2.1], "to": [338, 200, 1.04], "by": 4.4},
        "elements": [
            motes("#ffb347", 110, 26, 2.0, 0.35, end),
            shine([320, 300], 150, "#ff7a1a", 0.0, end, pulse=0.18, rate=1.9, alpha=0.7),
            shine([330, 120], 170, "#ff7a1a", rises, end, grow_from=0.2, pulse=0.14, rate=1.3, alpha=0.6),
            ring([x, y], 240, glow, rises), ring([x, y], 330, "#ffd27a", rains, 1.6),
            {"type": "shadow", "at": [x, y], "radius": 46, "start": 0.6, "end": end, "alpha": 0.65},
            kai.clip(states, 1.0, end, silhouette="#241006", reveal=1.2)],
        "blows": [(rises, 2.4), (rains, 2.6)],
        "sounds": [("spell_gather", 0.6, -5.0), ("art_fireball", rises, -2.0), ("impact_voidfire", rains, -5.0)]}


def eclipse(glow: str, end: float) -> dict:
    """The black sun first, held; then the small dark shape beneath it turns out to be the one doing it."""
    kai = Figure("sorcerer", [346, 354], 176)
    states = ["awaken", "event_horizon", "idle"]
    rises, shuts = kai.lands(states, 2.4, "awaken"), kai.lands(states, 2.4, "event_horizon")
    x, y = kai.feet
    return {
        "image": VISIONS + "eclipse", "camera": {"from": [346, 126, 2.4], "to": [346, 214, 1.04], "by": 4.2},
        "elements": [
            motes(glow, 40, 4, 1.4, 0.0, end),
            shine([346, 336], 130, glow, 1.6, end, grow_from=0.4, pulse=0.12, rate=0.45, alpha=0.45),
            ring([x, y], 300, glow, shuts, 1.6),
            {"type": "shadow", "at": [x, y], "radius": 44, "start": 1.2, "end": end, "alpha": 0.8},
            kai.clip(["idle"], 1.0, 2.5, tint="#120a1e"),
            kai.clip(states, 2.4, end, silhouette="#120a1e", reveal=1.3),
            ring([346, 126], 330, "#d9b8ff", rises, 1.7, squash=1.0)],
        "blows": [(rises, 2.2), (shuts, 3.0)],
        "sounds": [("rejected_hum", 0.2, -5.0), ("magic", rises, -2.0), ("impact_voidfire", shuts, -3.0)]}


def glass(glow: str, end: float) -> dict:
    """He is in one mirror, then another, then in the room: three quick cuts and a stop."""
    kai = Figure("assassin", [346, 352], 180)
    states = ["shatterstep", "awaken", "final_glint", "idle"]
    lands, cuts = kai.lands(states, 1.9, "awaken"), kai.lands(states, 1.9, "final_glint")
    x, y = kai.feet
    ghost = {"tint": "#bfe9ff", "alpha": 0.8, "fade": 0.1}
    left, right = dict(kai.clip(["mirror_flurry"], 0.5, 1.15, **ghost), at=[190, 322], scale=round(kai.scale * 0.72, 3)), \
        dict(kai.clip(["siphon_edge"], 1.15, 1.8, flip=True, **ghost), at=[494, 326], scale=round(kai.scale * 0.8, 3))
    return {
        "image": VISIONS + "glass", "camera": {"from": [250, 236, 1.32], "to": [350, 224, 1.12], "by": 2.3},
        "elements": [
            motes("#e4f6ff", 80, 3, 1.3, 0.1, end),
            left, right,
            {"type": "crack", "width": 1.6, "color": "#f4fcff", "start": 0.95, "end": 1.25, "linger": 0.35, "fade": 0.0,
             "paths": [[[96, 150], [300, 330]]]},
            {"type": "crack", "width": 1.6, "color": "#f4fcff", "start": 1.6, "end": 1.9, "linger": 0.35, "fade": 0.0,
             "paths": [[[590, 150], [370, 340]]]},
            shine([x, y - 95], 190, glow, lands - 0.4, end, grow_from=0.3, pulse=0.05, rate=0.7, alpha=0.6),
            ring([x, y], 240, "#dff4ff", lands, 0.9),
            {"type": "shadow", "at": [x, y], "radius": 42, "start": 1.9, "end": end, "alpha": 0.7},
            kai.clip(states, 1.9, end, silhouette="#dff4ff", reveal=0.5),
            {"type": "crack", "width": 2.4, "color": "#ffffff", "start": cuts - 0.05, "end": cuts + 0.12, "linger": 0.4, "fade": 0.0,
             "paths": [[[120, 214], [600, 286]]]}],
        "blows": [(1.0, 1.4), (1.65, 1.4), (lands, 2.0), (cuts, 3.8)],
        "sounds": [("miss", 0.5, -6.0), ("miss", 1.15, -6.0), ("hit_magic", lands, -4.0), ("impact_lethal_edge", cuts, -1.0)]}


def verdant(glow: str, end: float) -> dict:
    """The camera walks in under the branches. Things grow where he puts his feet."""
    kai = Figure("neutral", [350, 348], 186)
    states = ["awaken", "regrowth", "idle"]
    rises, grows = kai.lands(states, 1.5, "awaken"), kai.lands(states, 1.5, "regrowth")
    x, y = kai.feet
    vine = {"type": "strokes", "width": 1.8, "color": "#7dffa8", "alpha": 0.8, "start": rises, "end": rises + 1.8, "fade": 0.0,
            "persist": True, "together": True, "paths": tendrils([x, y])}
    return {
        "image": VISIONS + "verdant", "camera": {"from": [150, 250, 1.6], "to": [352, 214, 1.1], "by": 3.4},
        "elements": [
            motes("#d8ffb0", 70, 6, 1.6, 0.6, end),
            shine([352, 120], 150, "#b8ff9a", 0.0, end, pulse=0.06, rate=0.4, alpha=0.4),
            vine,
            shine([x, y - 90], 200, glow, rises - 0.4, end, grow_from=0.3, pulse=0.08, rate=0.6, alpha=0.6),
            ring([x, y], 230, glow, rises, 1.5), ring([x, y], 320, "#d8ffb0", grows, 1.7),
            {"type": "shadow", "at": [x, y], "radius": 48, "start": 1.1, "end": end, "alpha": 0.65},
            kai.clip(states, 1.5, end, silhouette="#0c1a10", reveal=1.4)],
        "blows": [(rises, 1.8), (grows, 1.6)],
        "sounds": [("heal", 0.8, -6.0), ("art_bow", rises, -4.0), ("resonance_gain", grows, -4.0)]}


STAGES = {"warrior": crimson, "guardian": azure, "mage": ember, "sorcerer": eclipse, "assassin": glass, "neutral": verdant}


def portrait(class_id: str, glow: str, end: float) -> list:
    """Kai as the party sees him from here on, half the frame high, with the light behind him."""
    path = ROOT / f"game/assets/ui/art/characters/kai_{class_id}.png"
    with Image.open(path) as image:
        width, height = image.size
        left, _, right, _ = image.convert("RGBA").getbbox()
    scale = round(356 / height, 3)
    # Set him down by his own middle: the pictures leave different room for capes.
    x = round(214 + (width / 2 - (left + right) / 2) * scale)
    y = round(396 - height * scale / 2)
    return [
        shine([226, 190], 300, glow, 0.0, end, alpha=0.75, pulse=0.05, rate=0.5),
        mist([-60, 130, 810, 260], glow, 0.03, alpha=0.35, depth=0.5),
        {"type": "sprite", "key": f"res://assets/ui/art/characters/kai_{class_id}", "at": [x - 26, y], "to": [x, y],
         "scale": scale, "start": 0.1, "end": end, "fade": 0.5, "ease": "out", "by": 3.2, "depth": 1.1},
        motes(glow, 60, 10, 1.7, 0.3, end, depth=1.4),
    ]


def voice_cues(class_id: str) -> list:
    # Voiced by tools/build_cutscene_voice.py: two shared lines and one per class.
    lines = [("vo_01", NARRATION[0][0]), ("vo_02", NARRATION[1][0]), (class_id, STANDS + 0.6)]
    return [{"kind": "voice", "id": f"crest_awakening/{name}", "at": at} for name, at in lines
            if (ROOT / f"game/assets/audio/voice/crest_awakening/{name}.ogg").exists()]


def timeline(class_id: str) -> dict:
    crest_id = DEFAULT_CRESTS[class_id]
    crest = loaders.load_crests()[crest_id]
    glow = json.loads((VFX / f"{crest_id}.json").read_text())["glow"]
    length = STANDS - OPENS + 0.4
    stage = STAGES[class_id](glow, length)
    last = DURATION - STANDS
    narration = [*NARRATION, (STANDS + 0.6, STANDS + 4.8, ANSWERS[class_id])]
    # All six at once, each for a moment, until one is left.
    flicker = [shine(HAND, 46, colour, round(1.2 + i * 0.42, 2), round(1.8 + i * 0.42, 2), fade=0.2)
               for i, colour in enumerate([c for c in CRESTS if c != glow] + [glow])]
    return {
        "id": f"crest_awakening_{class_id}",
        "title": f"{crest['name']} awakens",
        "assets": "res://assets/cinematics/opening/",
        "duration": DURATION,
        "shots": [
            {"id": "hand", "image": "s5_crest", "start": 0.0, "duration": OPENS + 0.1, "fade_in": 1.2,
             "camera": {"from": [344, 192, 1.0], "to": [HAND[0] - 4, HAND[1] + 6, 1.9]},
             "elements": [motes(glow, 50, 4, 1.3, 0.3, OPENS + 0.4), *flicker,
                          shine(HAND, 80, glow, 3.9, OPENS + 0.6, grow_from=0.2, pulse=0.1, rate=2.2)]},
            {"id": "place", "image": stage["image"], "start": OPENS, "duration": length, "layer": 1,
             "camera": stage["camera"],
             "elements": [mist([-60, 210, 810, 200], glow, 0.05, alpha=0.3, depth=0.7), *stage["elements"]]},
            {"id": "kai", "image": stage["image"], "start": STANDS, "duration": last, "layer": 2, "shade": "#6a6a78",
             "camera": {"from": [360, 194, 1.05], "to": [330, 188, 1.16]}, "elements": portrait(class_id, glow, last + 1.0)},
        ],
        "narration": [{"id": f"c{i}", "start": round(start, 2), "end": round(end, 2), "text": text, **({"x": ASIDE} if i == 3 else {})}
                      for i, (start, end, text) in enumerate(narration, start=1)],
        "titles": [
            {"crest": 7.5, "x": ASIDE, "y": 28, "start": STANDS + 0.5, "end": DURATION - 0.5, "fade": 0.8, "color": "#e6c27a"},
            {"text": crest["name"].upper(), "x": ASIDE, "y": 52, "size": 13, "tracking": 1.6, "start": STANDS + 0.9, "end": DURATION - 0.5,
             "fade": 0.8, "color": glow},
            {"text": "AWAKENED", "x": ASIDE, "y": 66, "size": 7, "tracking": 4.0, "start": STANDS + 1.5, "end": DURATION - 0.5,
             "fade": 0.8, "color": "#e6c27a"},
        ],
        "pulses": [],
        "flashes": [{"at": OPENS, "length": 0.9, "color": "#ffffff", "alpha": 0.95}]
        + [{"at": round(OPENS + at, 2), "length": 0.45, "color": glow, "alpha": 0.4} for at, _ in stage["blows"][-2:]]
        + [{"at": STANDS, "length": 0.7, "color": glow, "alpha": 0.85}],
        "shakes": [{"at": round(OPENS + at, 2), "strength": strength, "length": 0.55} for at, strength in stage["blows"]],
        "fades": [{"start": DURATION - 1.0, "end": DURATION + 0.6, "fade": 0.9}],
        "cues": [{"kind": "music", "id": f"awakening_{class_id}", "at": 0.0, "fade": 2.0},
                 {"kind": "battle", "id": "resonance_gain", "at": 1.5, "volume_db": -6.0},
                 {"kind": "battle", "id": "awakening", "at": OPENS, "volume_db": -2.0}]
        + [{"kind": "battle", "id": name, "at": round(OPENS + at, 2), "volume_db": level} for name, at, level in stage["sounds"]]
        + [{"kind": "battle", "id": "resonance_ready", "at": STANDS, "volume_db": -3.0}] + voice_cues(class_id),
        "end_cues": [],
    }


def main() -> None:
    for class_id in CLASSES:
        path = OUT / f"crest_awakening_{class_id}.json"
        path.write_text(json.dumps(timeline(class_id), indent=1) + "\n")
        print(f"Wrote {path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
