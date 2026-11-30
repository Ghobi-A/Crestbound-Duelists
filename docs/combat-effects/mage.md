# Mage combat effects

See the [shared production brief](README.md). Use `tools/battle_sources/kai_mage/idle_00.png` as the PixelLab reference. For each sprite prompt, append: “Match reference facing, costume, proportions and palette. Side-view full body, transparent background, fixed camera, motion in place, no effects or added objects.”

## Arcane Bolt

- **PixelLab prompt** — Keep boots planted, draw a small circle with the casting hand, then snap it forward and settle.
- **Godot VFX** — A crisp cyan projectile with a small white core and shrinking wake.
- **ElevenLabs prompt** (0.7 s, `arcane_bolt.mp3`) — One clear glass ping opens into a rising electric zip and ends with a compact bright pop. Isolated game Foley, no music, no dialogue, no long reverb.

## Mind Pierce

- **PixelLab prompt** — Bring the casting hand to eye level, hold a measured aim, push straight forward, then relax the wrist.
- **Godot VFX** — Three thin cyan guides converge into one needle-point flare.
- **ElevenLabs prompt** (0.9 s, `mind_pierce.mp3`) — A narrow crystalline charge rising in pitch, ending in one focused needle-like snap and a dry glass tick. Isolated game Foley, no music, no dialogue, no long reverb.

## Overload

- **PixelLab prompt** — Lift both arms as if resisting pressure, compress inward, then release outward in a single beat.
- **Godot VFX** — Nested blue glyphs contract, then collapse into a bright expanding ring.
- **ElevenLabs prompt** (1.3 s, `overload.mp3`) — A controlled two-stage electrical swell tightening to one bright discharge, then a short granular fizz. Isolated game Foley, no music, no dialogue, no long reverb.
