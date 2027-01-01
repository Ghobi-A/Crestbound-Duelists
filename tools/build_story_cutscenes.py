"""Build the three story cutscenes that are not Crest awakenings:

    bond_memory           the anchor breaks and Kai sees the chamber as it was
    chapter_one_ending    the Hall files him away, and Liora does not
    chapter_two_opening   the first morning of the Trial

Writes game/data/cinematics/<id>.json. The spoken lines are the ones recorded
in game/assets/audio/voice/<id>/, so change a line only together with its
recording (tools/build_cutscene_voice.py). Deterministic: rerun after editing.
"""
from __future__ import annotations

import json
import math
import random

from build_crest_awakening import OUT, ROOT, VISIONS, cracks, mist, motes, ring, shine

OPENING = "res://assets/cinematics/opening/"
CHARACTERS = "res://assets/ui/art/characters/"
CANDLE, DAWN = "#ffd890", "#ffd58a"


def figure(who: str, at: list, tall: float, start: float, end: float, **more) -> dict:
    """A conversation portrait set into a shot, `at` being the middle of its lower edge."""
    from PIL import Image

    more = {"depth": 1.1, "ease": "out", **more}
    # {kai} is whichever Kai the player has. The pictures differ in size, so the player scales to `tall`.
    if who == "{kai}":
        place = [round(at[0], 1), round(at[1] - tall / 2, 1)]
        slide = more.pop("slide", 0)
        return {"type": "sprite", "key": CHARACTERS + who, "at": [round(place[0] + slide, 1), place[1]], "to": place,
                "tall": tall, "start": start, "end": end, "fade": 0.6, **more}
    with Image.open(ROOT / f"game/assets/ui/art/characters/{who}.png") as image:
        width, height = image.size
        left, _, right, _ = image.convert("RGBA").getbbox()
    scale = round(tall / height, 3)
    lean = (width / 2 - (left + right) / 2) * scale * (-1 if more.get("flip") else 1)
    place = [round(at[0] + lean, 1), round(at[1] - tall / 2, 1)]
    slide = more.pop("slide", 0)
    return {"type": "sprite", "key": CHARACTERS + who, "at": [round(place[0] + slide, 1), place[1]], "to": place,
            "scale": scale, "start": start, "end": end, "fade": 0.6, **more}


def signature(x: float, y: float, seed: int, width: float = 66) -> list:
    """One run of a pen: a tall first letter, then a name nobody could read."""
    rng = random.Random(seed)
    path = [[x, y], [x + 4, y - 9], [x + 8, y - 16], [x + 10, y - 7], [x + 13, y + 1], [x + 9, y - 6], [x + 5, y - 6], [x + 16, y - 5]]
    steps = 34
    for i in range(steps):
        u = i / steps
        tall = 3.4 + (5.5 if i in (6, 7, 19, 20) else 0) * rng.uniform(0.8, 1.1)
        path.append([round(x + 16 + (width - 16) * u + 1.6 * math.sin(i * 1.55), 1), round(y - 2.5 - tall * max(0.0, math.sin(i * 1.55)) + 0.6 * rng.random(), 1)])
    path += [[x + width + 6, y - 1], [x + width - 14, y + 5], [x + 12, y + 4]]
    return [[round(a, 1), round(b, 1)] for a, b in path]


def card(chapter: str, title: str, start: float, end: float, fade: float) -> list:
    """A chapter's title card, under the game's mark."""
    return [{"crest": 9.0, "y": 62, "start": start, "end": end, "fade": fade},
            {"text": chapter, "y": 86, "size": 9, "tracking": 7.0, "start": round(start + 0.2, 2), "end": end, "fade": fade, "color": "#c9a55a"},
            {"text": title, "y": 104, "size": 14, "tracking": 1.0, "start": round(start + 0.6, 2), "end": end, "fade": fade}]


def line(name: str, start: float, end: float, text: str, **more) -> dict:
    return {"id": name, "start": start, "end": end, "text": text, **more}


def cue(kind: str, name: str, at: float, **more) -> dict:
    return {"kind": kind, "id": name, "at": round(at, 2), **more}


def bond_memory() -> dict:
    """The dead chamber, then the same room alive; closer and closer, until the one
    at the centre speaks and it breaks."""
    speaks, breaks = 10.6, 13.2
    centre = [344, 192]
    lamps = [[22, 212], [96, 214], [246, 236], [604, 212], [668, 212]]
    return {
        "id": "bond_memory", "title": "The impossible memory", "assets": OPENING, "duration": 17.0,
        "shots": [
            {"id": "ruin", "image": "s4_chamber", "start": 0.0, "duration": 4.2, "fade_in": 1.0,
             "camera": {"from": [344, 200, 1.0], "to": [344, 194, 1.1]},
             "elements": [motes("#ffe3a0", 26, 3, 1.2, 0.2, 4.4), mist([-60, 230, 810, 190], "#6f8fb4", 0.02, alpha=0.4, depth=0.9),
                          ring([344, 268], 420, "#ffe9a8", 1.5, 1.8, squash=0.3),
                          shine([344, 214], 90, "#ffd36e", 1.0, 4.6, grow_from=0.1, pulse=0.1, rate=0.45)]},
            {"id": "whole", "image": VISIONS + "choir", "start": 2.4, "duration": 4.7, "fade_in": 1.6, "layer": 1,
             "camera": {"from": [344, 194, 1.03], "to": [300, 220, 1.22]},
             "elements": [motes("#ffe3a0", 70, 6, 1.4, 0.2, 5.0), mist([40, 190, 610, 110], "#ffcf7a", 0.02, alpha=0.35), shine(centre, 120, "#ffd36e", 0.0, 5.0, pulse=0.08, rate=0.45, alpha=0.6),
                          *[shine(at, 22, "#ffb350", 0.4 + 0.15 * i, 5.0, pulse=0.25, rate=0.5 + 0.07 * i, alpha=0.4) for i, at in enumerate(lamps)]]},
            # The faces, from among them: along the left side of the ring, then across to the right.
            {"id": "ring", "image": VISIONS + "choir", "start": 6.7, "duration": 4.0, "fade_in": 0.35, "layer": 2,
             "camera": {"from": [120, 306, 2.2], "to": [540, 306, 2.2]},
             "elements": [motes("#ffe3a0", 60, 5, 1.2, 0.3, 4.2), mist([-20, 200, 730, 120], "#ffcf7a", 0.04, alpha=0.4)]},
            {"id": "centre", "image": VISIONS + "choir", "start": speaks - 0.3, "duration": 6.7, "fade_in": 0.35, "layer": 3,
             "camera": {"from": [344, 206, 1.9], "to": [344, 196, 3.3], "by": 4.0},
             "elements": [
                 motes("#fff0c0", 80, 10, 1.1, 0.0, 5.0),
                 shine(centre, 60, "#ffe9a8", 0.0, 6.0, grow_from=0.5, pulse=0.14, rate=0.9),
                 *[{"type": "ring", "at": centre, "radius": 170, "color": "#ffe9a8", "squash": 1.0, "start": at, "end": at + 1.3, "fade": 0.3}
                   for at in (0.9, 1.5, 2.1)],
                 {"type": "crack", "together": True, "width": 0.9, "color": "#ffffff", "start": breaks - speaks + 0.3,
                  "end": breaks - speaks + 0.75, "fade": 0.0, "persist": True,
                  "paths": [[[x, 192 + (y - 192) * 3.2] for x, y in path] for path in cracks(centre, 150, 3)]}]},
        ],
        "narration": [line("m1", 2.4, 6.4, "The chamber. Whole. Lamplit.\nFull of people who are not you."),
                      line("m2", 6.9, 10.2, "Every one of them holding\nthe same single note."),
                      line("m3", speaks, 13.0, "Someone at the centre says a word\nyou cannot hear.")],
        "titles": [], "pulses": [],
        "flashes": [{"at": breaks + 0.5, "length": 2.4, "color": "#fff6dc", "alpha": 1.0}],
        "shakes": [{"at": breaks, "strength": 4.0, "length": 1.6}],
        "fades": [{"start": 14.6, "end": 17.5, "fade": 1.0}],
        "cues": [cue("music", "bond_memory", 0.3, fade=2.0), cue("battle", "resonance_ready", 2.3, volume_db=-8.0),
                 cue("battle", "choir_chant", 6.7, volume_db=-9.0),
                 cue("world", "heartbeat", speaks + 0.2, volume_db=-3.0), cue("world", "heartbeat", speaks + 1.4, volume_db=0.0),
                 cue("battle", "choir_shatter", breaks, volume_db=-3.0), cue("battle", "phase", breaks + 0.1, volume_db=-4.0),
                 cue("music_stop", "", 14.4, fade=1.8)],
        "end_cues": [],
    }


def chapter_one_ending() -> dict:
    """The Hall, the form, the wrong signature, and the one person who keeps reading."""
    words = [("CLASSIFIED", 2.05, 132), ("STABILISED", 2.75, 158), ("ASSESSED", 3.35, 184)]   # as he says them
    form, signed, desk = 1.5, 6.3, 10.0
    return {
        "id": "chapter_one_ending", "title": "Chapter One ending", "assets": OPENING, "duration": 26.0,
        "shots": [
            {"id": "hall", "image": "s2_hall", "start": 0.0, "duration": 2.1, "fade_in": 1.0,
             "camera": {"from": [344, 226, 1.25], "to": [344, 206, 1.1]}, "elements": [motes("#ffe3a0", 40, 2, 1.2, 0.1, 2.4)]},
            {"id": "form", "image": "s2_treaty", "start": form, "duration": 5.0, "fade_in": 0.6, "layer": 1,
             "camera": {"from": [344, 168, 1.5], "to": [344, 172, 1.75]},
             "elements": [
                 *[shine(at, 26, CANDLE, 0.0, 5.4, pulse=0.2, rate=0.5 + 0.1 * i) for i, at in enumerate([[168, 16], [140, 52], [508, 18], [536, 36], [138, 256]])],
                 *[{"type": "text", "text": text, "at": [344, y], "size": 15, "tracking": 3.0, "color": "#5a2a1c",
                    "start": round(at - form, 2), "end": 5.4, "fade": 0.12} for text, at, y in words]]},
            # The lines are for Kai. Neither of these is him.
            {"id": "signed", "image": "s2_treaty", "start": signed, "duration": 4.5, "fade_in": 0.15, "layer": 2,
             "camera": {"from": [330, 288, 2.1], "to": [356, 290, 2.35]},
             "elements": [
                 shine([138, 256], 30, CANDLE, 0.0, 4.8, pulse=0.2, rate=0.6),
                 *[{"type": "strokes", "width": 1.3, "color": "#1c1626", "start": round(at - signed, 2), "end": round(at + 0.9 - signed, 2), "fade": 0.0,
                    "persist": True, "paths": [signature(x, 271, 11)]} for x, at in [(262, 6.8), (362, 8.55)]]]},
            {"id": "archive", "image": "s3_avelan", "start": desk - 0.3, "duration": 5.0, "fade_in": 1.0, "layer": 3,
             "camera": {"from": [250, 196, 1.05], "to": [420, 232, 1.75]},
             "elements": [motes("#ffe3a0", 30, 2, 1.1, 0.1, 4.8),
                          *[shine(at, 18, CANDLE, 0.0, 4.8, pulse=0.15, rate=0.5 + 0.1 * i) for i, at in enumerate([[146, 176], [282, 188], [472, 202], [418, 250]])]]},
            {"id": "liora", "image": "s3_avelan", "start": 14.0, "duration": 5.4, "fade_in": 0.6, "layer": 4, "shade": "#55525e",
             "camera": {"from": [344, 192, 1.12], "to": [352, 192, 1.18]},
             "elements": [shine([470, 230], 170, "#c98a3a", 0.0, 6.0, pulse=0.08, rate=0.6, alpha=0.5),
                          mist([120, 200, 620, 220], "#c98a3a", 0.02, alpha=0.25, depth=0.6), figure("liora", [196, 392], 330, 0.2, 6.0, slide=-22),
                          motes("#ffe3a0", 36, 3, 1.2, 0.2, 6.0)]},
        ],
        "narration": [line("e1", 2.0, 6.0, "Classified. Stabilised. Assessed.\nCivara writes it all down."),
                      line("e2", 6.6, 9.6, "Almyra signs where Kai's name goes.\nTwice."),
                      line("e3", 10.4, 14.3, "Somewhere in the Hall's archive, Liora Sen\nstarts a new notebook."),
                      line("e4", 14.6, 17.0, "The first page has one word on it.", x=82, say="The first page has one word on it. Anomalous.")],
        "titles": [{"text": "ANOMALOUS", "x": 82, "y": 70, "size": 15, "tracking": 2.0, "start": 16.6, "end": 19.2, "fade": 0.5, "color": "#e9c17a"},
                   *card("CHAPTER ONE", "The Crest at Greymere", 19.9, 25.6, 1.2)],
        "pulses": [], "flashes": [], "shakes": [{"at": at, "strength": 1.0, "length": 0.25} for _, at, _ in words],
        "fades": [{"start": 18.6, "end": 20.0, "fade": 0.8}, {"start": 25.4, "end": 27.0, "fade": 0.8}],
        "cues": [cue("music", "chapter_ending", 0.0, fade=2.5), *[cue("battle", "brace", at, volume_db=-12.0) for _, at, _ in words],
                 cue("world", "door", desk - 0.2, volume_db=-10.0), cue("battle", "resonance_gain", 16.6, volume_db=-8.0)],
        "end_cues": [],
    }


def chapter_two_opening() -> dict:
    """Dawn over Civara, the four thousand, and one of them at a window."""
    arena, window = 12.4, 15.1
    dark = {"tint": "#140f1c"}
    return {
        "id": "chapter_two_opening", "title": "Chapter Two opening", "assets": "res://assets/cinematics/chapter_two/", "duration": 21.0,
        "shots": [
            {"id": "city", "image": "view_city", "start": 4.6, "duration": 8.4, "fade_in": 1.4,
             "camera": {"from": [560, 86, 2.5], "to": [404, 236, 1.55]},
             "elements": [motes("#ffe3a0", 34, 3, 1.2, 0.35, 8.8), shine([110, 60], 150, DAWN, 0.0, 8.8, pulse=0.08, rate=0.4, alpha=0.7),
                          *[shine(at, 22, DAWN, 0.6 + 0.3 * i, 8.8, pulse=0.2, rate=0.5) for i, at in enumerate([[252, 322], [312, 328], [388, 288], [470, 300]])]]},
            # The stands, and the four worth watching go past in front of them.
            {"id": "arena", "image": "res://assets/story/view_arena", "start": arena, "duration": 3.4, "fade_in": 0.4, "layer": 1,
             "camera": {"from": [250, 210, 1.25], "to": [420, 196, 1.25]},
             "elements": [motes("#ffe9c0", 40, 4, 1.3, 0.4, 3.6), shine([300, 250], 200, DAWN, 0.0, 3.6, alpha=0.35),
                          *[{"type": "banner", "key": f"{OPENING}banner_{power}", "from": [x, 330], "to": [x, 200], "by": 1.3, "ease": "out",
                             "start": round(0.12 * i, 2), "end": 4.5, "scale": 0.5, "fade": 0.0, "depth": 0.8, "phase": i * 0.7}
                            for i, (power, x) in enumerate([("avelan", 160), ("draco", 285), ("prudentia", 410), ("opulena", 535)])],
                          *[figure(who, [x, 412], 250, round(0.1 + 0.22 * i, 2), 3.6, slide=70, fade=0.35, bob=[2.0, 1.5 + 0.1 * i], **dark)
                            for i, (who, x) in enumerate([("rin", 210), ("garrick", 330), ("lucien", 455), ("severin", 570)])]]},
            {"id": "window", "image": "view_city", "start": window, "duration": 5.9, "fade_in": 0.6, "layer": 2,
             "camera": {"from": [330, 210, 1.5], "to": [344, 192, 1.0], "by": 4.6},
             "elements": [motes("#ffe3a0", 40, 3, 1.2, 0.35, 6.0), shine([110, 60], 150, DAWN, 0.0, 6.0, pulse=0.08, rate=0.4, alpha=0.7),
                          figure("{kai}", [196, 420], 300, 0.0, 6.0, **dark)]},
        ],
        "narration": [line("o1", 6.2, 10.8, "The first morning of the Trial.\nNobody in Civara sleeps through it."),
                      line("o2", 12.8, 17.8, "Four thousand people have come to be chosen.\nMost of them will be thanked, and go home.")],
        "titles": card("CHAPTER TWO", "The Veiled Accord", 0.4, 4.7, 0.9),
        "pulses": [], "flashes": [{"at": arena, "length": 0.6, "color": "#fff0cc", "alpha": 0.7}], "shakes": [],
        "fades": [{"start": 19.8, "end": 22.0, "fade": 1.0}],
        "cues": [cue("music", "festival_morning", 0.0, fade=2.0), cue("world", "birdsong", 4.8, volume_db=-8.0),
                 cue("battle", "round_start", arena, volume_db=-8.0)],
        "end_cues": [],
    }


def main() -> None:
    for build in (bond_memory, chapter_one_ending, chapter_two_opening):
        timeline = build()
        voices = ROOT / "game/assets/audio/voice" / timeline["id"]
        timeline["cues"] += [cue("voice", f"{timeline['id']}/vo_{i:02d}", spoken["start"]) for i, spoken in enumerate(timeline["narration"], start=1)
                             if (voices / f"vo_{i:02d}.ogg").exists()]
        timeline["cues"].sort(key=lambda entry: entry["at"])
        path = OUT / f"{timeline['id']}.json"
        path.write_text(json.dumps(timeline, indent=1) + "\n")
        print(f"Wrote {path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
