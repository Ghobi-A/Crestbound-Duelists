"""Voice the story cutscenes with ElevenLabs (voice "Dmitri"), like the opening.

Every narration line of the cutscenes below becomes
tools/audio_sources/narration/<voice set>/<name>.mp3 (generated only when
missing), then game/assets/audio/voice/<voice set>/<name>.ogg with silence
trimmed and loudness evened exactly as tools/build_opening_audio.py does. Then
the timelines are rebuilt, which is what gives a recorded line its cue. The six
Crest awakenings share two lines and have one each of their own, named after
the class.

    python tools/build_cutscene_voice.py      (needs ffmpeg; the API key is
                                               ELEVENLABS_API_KEY or proxy-injected)
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

import build_crest_awakening
import build_story_cutscenes

ROOT = Path(__file__).resolve().parents[1]
CINEMATICS = ROOT / "game/data/cinematics"
SOURCES = ROOT / "tools/audio_sources/narration"
VOICE_OUT = ROOT / "game/assets/audio/voice"
VOICE_ID = "Q90naXa7ojJMBxR55oW0"   # "Dmitri", the opening's narrator
MODEL = "eleven_multilingual_v2"
TRIM = ("silenceremove=start_periods=1:start_threshold=-45dB,areverse,"
        "silenceremove=start_periods=1:start_threshold=-45dB,areverse,"
        "loudnorm=I=-14:TP=-1.0:LRA=7")
CLASSES = ["warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"]
STORY = ["bond_memory", "chapter_one_ending", "chapter_two_opening"]


def lines() -> list[tuple[str, str, dict]]:
    """(voice set, file name, narration line) for every line there is."""
    found = [(name, f"vo_{i:02d}", line) for name in STORY
             for i, line in enumerate(json.loads((CINEMATICS / f"{name}.json").read_text())["narration"], start=1)]
    for class_id in CLASSES:
        spoken = json.loads((CINEMATICS / f"crest_awakening_{class_id}.json").read_text())["narration"]
        if class_id == CLASSES[0]:
            found += [("crest_awakening", f"vo_{i:02d}", line) for i, line in enumerate(spoken[:2], start=1)]
        found.append(("crest_awakening", class_id, spoken[2]))
    return found


def speak(text: str, key: str) -> bytes:
    body = json.dumps({"text": text, "model_id": MODEL,
                       "voice_settings": {"stability": 0.5, "similarity_boost": 0.75}}).encode()
    request = urllib.request.Request(
        f"https://api.elevenlabs.io/v1/text-to-speech/{VOICE_ID}", data=body, method="POST",
        headers={"xi-api-key": key, "Content-Type": "application/json", "Accept": "audio/mpeg"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                return response.read()
        except OSError as error:
            if attempt == 3:
                raise
            print(f"  retry after {error}", file=sys.stderr)
            time.sleep(2 ** attempt)
    raise RuntimeError("unreachable")


def length(path: Path) -> float:
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)],
                         check=True, capture_output=True, text=True).stdout
    return float(out.strip())


def main() -> None:
    key = os.environ.get("ELEVENLABS_API_KEY", "proxy-injected")
    build_crest_awakening.main()
    build_story_cutscenes.main()
    for voice_set, name, line in lines():
        source = SOURCES / voice_set / f"{name}.mp3"
        out = VOICE_OUT / voice_set / f"{name}.ogg"
        if not source.exists():
            source.parent.mkdir(parents=True, exist_ok=True)
            print(f"speaking {voice_set}/{name}")
            source.write_bytes(speak(line.get("say", line["text"]).replace("\n", " "), key))
        out.parent.mkdir(parents=True, exist_ok=True)
        if not out.exists() or out.stat().st_mtime < source.stat().st_mtime:
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(source), "-af", TRIM,
                            "-ar", "44100", "-c:a", "libvorbis", "-q:a", "5", str(out)], check=True)
        window = float(line["end"]) - float(line["start"])
        spoken = length(out)
        flag = "  (runs past its caption)" if spoken > window + 0.8 else ""
        print(f"{voice_set}/{name}: {spoken:.1f} s spoken, caption {window:.1f} s{flag}")
    build_crest_awakening.main()
    build_story_cutscenes.main()


if __name__ == "__main__":
    main()
