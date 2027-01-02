"""Build the combat sounds from the committed ElevenLabs takes.

Reads tools/audio_sources/combat_sfx.json and tools/audio_sources/sfx/combat/
<cue>__<take>.mp3, and writes game/assets/audio/sfx/battle/<cue>.ogg, or
<cue>_1.ogg ... when a cue keeps several takes (AudioRouter then never plays
the same one twice running). docs/COMBAT_SOUND.md says why it is built so:

* a blow starts on its contact: everything before the hit is cut, because the
  swing already said it was coming;
* a swing ends SWING_LEAD seconds after it starts, which is when the blow
  lands, and is silent for the last of it;
* every blow carries the same weight under it (a short low thump made here,
  heavier for heavier moves) and the same saturation, so six Crests made of
  different materials still belong to one game;
* a deep boom keeps enough overtones to be heard on a phone's speaker;
* levels climb with the move: basic, signature, gambit, Awakened;
* a sword is heard to be one: its swing is a rush of air (`air`, one source per
  take) with the ring of the steel take swelling and dying along with it.

The build is deterministic. To swap a take, change `takes` and rebuild:

    python tools/build_combat_audio.py            (needs ffmpeg and numpy)
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_gameplay_audio import RATE, decode, encode, fade, level, window_rms_db  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "tools/audio_sources/combat_sfx.json"
SOURCES = ROOT / "tools/audio_sources/sfx/combat"
OUT = ROOT / "game/assets/audio/sfx/battle"

# role -> level (loudest 100 ms, dBFS), longest it may ring (s), weight (0-1).
# The music's loudest 100 ms sit near -15 dBFS.
ROLES = {
    "basic": (-17.0, 0.60, 0.45),
    "signature": (-16.0, 1.10, 0.60),
    "gambit": (-14.5, 1.60, 1.00),
    "awakened_basic": (-15.5, 1.20, 0.75),
    "awakened_signature": (-15.0, 1.60, 0.85),
    "awakened_gambit": (-13.5, 2.20, 1.15),
    "hit": (-18.0, 0.45, 0.45),
    "hit_heavy": (-15.5, 0.70, 1.00),
    "self": (-20.0, 1.30, 0.0),
    "awakened_self": (-18.0, 1.80, 0.0),
    "accent": (-16.0, 0.80, 0.0),
    "cue": (-25.0, 0.40, 0.0),
    "miss": (-22.0, 0.50, 0.0),
    "swing": (-22.0, 0.26, 0.0),
    "swing_heavy": (-20.0, 0.46, 0.0),
    "awakening": (-14.5, 2.40, 0.0),
}
# How much of the shared weight each Crest's material takes: iron and stone a
# lot, a thin blade hardly any.
MATERIAL = {"warrior": 1.0, "guardian": 1.0, "sorcerer": 0.8, "kai": 0.75, "neutral": 0.65, "mage": 0.6, "assassin": 0.35}
# BattlePresentation.SWING_LEAD, SWING_LEAD_HEAVY and AWAKENING_BURST.
LEADS = {"swing": 0.26, "swing_heavy": 0.46}
AWAKENING_BURST = 0.7
QUIET_BEFORE_BLOW = 0.02
HEAVY_RISE = 0.34    # a heavy swing is audible this long, slowed down to reach it
SMALL_SPEAKER = (300.0, -11.0)    # above this pitch, at least this level against the whole (dB)
STEEL = 1.3    # the blade's ring against the air it cuts
DRIVE = 1.7


def envelope(samples: np.ndarray) -> np.ndarray:
    return window_rms_db(samples, 0.01)


def contact_at(samples: np.ndarray) -> float:
    """Seconds to the blow: the first 10 ms that come within 7 dB of the loudest."""
    env = envelope(samples)
    return float(np.nonzero(env >= env.max() - 7.0)[0][0]) * 0.01


def from_time(samples: np.ndarray, start: float) -> np.ndarray:
    """The take from `start` seconds on; a start before the take is silence."""
    at = round(start * RATE)
    return samples[at:] if at >= 0 else np.vstack([np.zeros((-at, samples.shape[1])), samples])


def without_rumble(samples: np.ndarray, cutoff: float = 38.0) -> np.ndarray:
    spectrum = np.fft.rfft(samples[:, 0])
    freqs = np.fft.rfftfreq(len(samples), 1.0 / RATE)
    spectrum *= 1.0 / (1.0 + (cutoff / np.maximum(freqs, 1e-3)) ** 6)
    return np.fft.irfft(spectrum, len(samples))[:, None]


def for_small_speakers(samples: np.ndarray) -> np.ndarray:
    """Give a sound that is nearly all bass the overtones a phone can play: the
    ear fills in the low note from them. A sound that has them is left alone."""
    pitch, share = SMALL_SPEAKER
    whole = window_rms_db(samples).max()
    short = whole + share - window_rms_db(without_rumble(samples, pitch)).max()
    if short <= 0.0:
        return samples
    drive = samples / max(1e-9, np.abs(samples).max())
    tones = without_rumble(np.tanh(6.0 * drive) + 0.5 * np.abs(np.tanh(6.0 * drive)), pitch)
    return samples + tones * 10 ** ((whole + share - window_rms_db(tones).max()) / 20)


def weight(frames: int, amount: float, hard: bool) -> np.ndarray:
    """The thump every blow shares: a falling low tone, its upper partial (the
    part a phone speaker can play) and, for steel and stone, a 6 ms click."""
    t = np.arange(frames) / RATE
    ring = 0.05 + 0.09 * amount
    pitch = 52.0 + 95.0 * np.exp(-t / 0.035)
    phase = 2 * np.pi * np.cumsum(pitch) / RATE
    body = np.sin(phase) * np.exp(-t / ring) + 0.45 * np.sin(2.6 * phase) * np.exp(-t / (ring * 0.45))
    if hard:
        noise = np.random.default_rng(11).standard_normal(frames)
        body += 0.35 * noise * np.exp(-t / 0.0025)
    return (body / np.abs(body).max())[:, None]


def loudness_curve(samples: np.ndarray, window: float = 0.012) -> np.ndarray:
    """The take's level, sample by sample, smoothed over `window` seconds."""
    width = max(1, round(window * RATE))
    kernel = np.hanning(width + 2)[1:-1]
    return np.sqrt(np.convolve(samples[:, 0] ** 2, kernel / kernel.sum(), mode="same"))


def slowed(samples: np.ndarray) -> np.ndarray:
    """A heavy swing takes its time: a short whoosh is played back slower, which
    also makes it deeper, until it is heard for HEAVY_RISE seconds."""
    env = envelope(samples)
    heard = 0.01 * np.count_nonzero(env >= env.max() - 24.0)
    factor = float(np.clip(HEAVY_RISE / max(heard, 0.01), 1.0, 2.0))
    at = np.arange(int(len(samples) * factor)) / factor
    return np.interp(at, np.arange(len(samples)), samples[:, 0])[:, None]


def steel_on(air: np.ndarray, blade: np.ndarray) -> np.ndarray:
    """A sword's ring, which a take gives as a strike that fades, made to follow
    the swing instead: flattened, then given the air's own rise and fall."""
    start = max(0, round((contact_at(blade) + 0.01) * RATE))
    ring = without_rumble(blade, 900.0)[start: start + len(air)]
    curve = loudness_curve(ring)
    ring = ring / np.maximum(curve, curve.max() * 0.01)[:, None]
    ring = np.pad(ring, ((0, len(air) - len(ring)), (0, 0)))
    return air + STEEL * ring * loudness_curve(air)[:, None]


def build_take(cue: dict, samples: np.ndarray, air: np.ndarray | None = None, edge: np.ndarray | None = None) -> np.ndarray:
    """One finished sound. For a sword's swing `samples` is the steel and `air`
    the whoosh it rides on; `edge` is a second take laid over a blow, contact
    on contact, for the biggest of them."""
    role = cue["role"]
    loudness, longest, heft = ROLES[role]
    if role in LEADS:
        lead = LEADS[role]
        steel, samples = samples, without_rumble(samples if air is None else air)
        if role == "swing_heavy":
            samples = slowed(samples)
        peak = float(window_rms_db(samples, 0.03).argmax()) * 0.03 + 0.015
        out = from_time(samples, peak - (lead - 0.10))[: round(lead * RATE)]
        out = np.pad(out, ((0, round(lead * RATE) - len(out)), (0, 0)))
        if air is not None:
            out = steel_on(out, steel)
        out = fade(out[: round((lead - QUIET_BEFORE_BLOW) * RATE)], 0.03, 0.07)
        return level(for_small_speakers(out), loudness)
    samples = without_rumble(samples)
    if role == "awakening":
        out = from_time(samples, contact_at(samples) - AWAKENING_BURST)
    else:
        out = from_time(samples, contact_at(samples) - 0.004)
    out = out[: round(longest * RATE)]
    out = out / max(1e-9, np.abs(out).max())
    if edge is not None:
        over = from_time(without_rumble(edge), contact_at(edge) - 0.004)[: round(longest * RATE)]
        frames = max(len(out), len(over))
        out, over = (np.pad(part, ((0, frames - len(part)), (0, 0))) for part in (out, over))
        out = out + 0.8 * over / np.abs(over).max()
    heft *= MATERIAL.get(cue.get("crest", ""), 0.8)
    if heft > 0.0:
        out = out + 0.75 * heft * weight(len(out), heft, cue.get("crest") not in ("mage", "sorcerer"))
        out = out / np.abs(out).max()
    out = for_small_speakers(np.tanh(DRIVE * out) / np.tanh(DRIVE))
    return level(fade(out, 0.002, min(0.35, 0.4 * len(out) / RATE)), loudness)


def outputs_for(cue: dict) -> list[Path]:
    if len(cue["takes"]) == 1:
        return [OUT / f"{cue['id']}.ogg"]
    return [OUT / f"{cue['id']}_{i + 1}.ogg" for i in range(len(cue["takes"]))]


def source_for(cue: dict, take: int) -> Path:
    return SOURCES / f"{cue['id']}__{take}.mp3"


def layer_for(cue: dict, layer: str, index: int) -> np.ndarray | None:
    """A cue's second layer (`air` or `edge`): a source named by its file."""
    return decode(SOURCES / f"{cue[layer][index]}.mp3", 1) if layer in cue else None


def drop_old_outputs(cue: dict) -> None:
    """AudioRouter plays <cue>.ogg before any numbered take, so the files of a
    cue that used to keep another number of takes must not stay behind."""
    current = outputs_for(cue)
    for old in [OUT / f"{cue['id']}.ogg", *(OUT / f"{cue['id']}_{i}.ogg" for i in range(1, 9))]:
        if old not in current:
            old.unlink(missing_ok=True)
            old.with_suffix(".ogg.import").unlink(missing_ok=True)


def main() -> None:
    for cue in json.loads(MANIFEST.read_text(encoding="utf-8"))["cues"]:
        drop_old_outputs(cue)
        for index, (take, out) in enumerate(zip(cue["takes"], outputs_for(cue), strict=True)):
            samples = decode(source_for(cue, take), 1)
            encode(build_take(cue, samples, layer_for(cue, "air", index), layer_for(cue, "edge", index)), out)


if __name__ == "__main__":
    main()
