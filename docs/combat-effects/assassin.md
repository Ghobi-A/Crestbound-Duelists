# Assassin combat effects

See the [shared production brief](README.md). Use `tools/battle_sources/kai_assassin/idle_00.png` as the PixelLab reference. For each sprite prompt, append: “Match reference facing, costume, proportions and palette. Side-view full body, transparent background, fixed camera, motion in place, no effects or added objects.”

## Quick Strike

- **PixelLab prompt** — Crouch, snap into a narrow forward pass with the lead blade, then pull into a low ready stance.
- **Godot VFX** — One thin silver cut. Godot can trail two fading silhouettes.
- **ElevenLabs prompt** (0.5 s, `quick_strike.mp3`) — One short cloth flick and a needle-sharp blade zip with a tiny dry tick. Close and fast. Isolated game Foley, no music, no dialogue, no long reverb.

## Cripple

- **PixelLab prompt** — Feint high, shift weight down, cut low across the forward line, then rise back to guard.
- **Godot VFX** — A muted violet line runs low across the target.
- **ElevenLabs prompt** (0.7 s, `cripple.mp3`) — A light cloth feint followed by a fast low blade scrape with one gritty transient. Short tail. Isolated game Foley, no music, no dialogue, no long reverb.

## Lethal Edge

- **PixelLab prompt** — Hold a compact crouch for a beat, burst into a single crossing cut, hold the finishing pose, then recover.
- **Godot VFX** — Two directional streaks converge at one hit frame.
- **ElevenLabs prompt** (1.0 s, `lethal_edge.mp3`) — A brief hush and soft breath of air, followed by a very fast stereo blade pass and one clean glass-hard click. Isolated game Foley, no music, no dialogue, no long reverb.
