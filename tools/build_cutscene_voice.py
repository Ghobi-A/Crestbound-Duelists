"""Voice the story cutscenes with ElevenLabs (voice "Dmitri"), like the opening.

For each cinematic below, every narration line in its timeline becomes
tools/audio_sources/narration/<voice set>/vo_NN.mp3 (generated only when
missing), then game/assets/audio/voice/<voice set>/vo_NN.ogg with silence
trimmed and loudness evened exactly as tools/build_opening_audio.py does, and
the timeline gains one `voice` cue per line at the line's start. The six Crest
awakenings share one voice set (their narration is the same).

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
# timeline id -> voice set (folder)
VOICED = {"bond_memory": "bond_memory", "chapter_one_ending": "chapter_one_ending"}
VOICED.update({f"crest_awakening_{c}": "crest_awakening" for c in CLASSES})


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
    built: set[str] = set()
    for timeline_id, voice_set in VOICED.items():
        path = CINEMATICS / f"{timeline_id}.json"
        timeline = json.loads(path.read_text())
        cues = [c for c in timeline.get("cues", []) if c.get("kind") != "voice"]
        for index, line in enumerate(timeline.get("narration", []), start=1):
            name = f"vo_{index:02d}"
            source = SOURCES / voice_set / f"{name}.mp3"
            out = VOICE_OUT / voice_set / f"{name}.ogg"
            if voice_set not in built:
                if not source.exists():
                    source.parent.mkdir(parents=True, exist_ok=True)
                    print(f"speaking {voice_set}/{name}")
                    source.write_bytes(speak(line["text"].replace("\n", " "), key))
                out.parent.mkdir(parents=True, exist_ok=True)
                subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(source), "-af", TRIM,
                                "-ar", "44100", "-c:a", "libvorbis", "-q:a", "5", str(out)], check=True)
                window = float(line["end"]) - float(line["start"])
                spoken = length(out)
                flag = "  (runs past its caption)" if spoken > window + 0.8 else ""
                print(f"{voice_set}/{name}: {spoken:.1f} s spoken, caption {window:.1f} s{flag}")
            cues.append({"kind": "voice", "id": f"{voice_set}/{name}", "at": float(line["start"])})
        built.add(voice_set)
        timeline["cues"] = sorted(cues, key=lambda c: float(c["at"]))
        path.write_text(json.dumps(timeline, indent=1) + "\n")


if __name__ == "__main__":
    main()
