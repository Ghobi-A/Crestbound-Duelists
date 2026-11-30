# Warrior combat effects

See the [shared production brief](README.md). Use `tools/battle_sources/kai_warrior/idle_00.png` as the PixelLab reference. For each sprite prompt, append: “Match reference facing, costume, proportions and palette. Side-view full body, transparent background, fixed camera, motion in place, no effects or added objects.”

## Power Slash

- **PixelLab prompt** — Load onto the rear leg, step into a broad two-handed diagonal cut, follow through below hip height, then recover.
- **Godot VFX** — Copper blade arc with a narrow edge and two ember flecks at contact.
- **ElevenLabs prompt** (0.7 s, `power_slash.mp3`) — A close heavy sword cutting air in one wide sweep, followed by a single dry metallic impact and a short warm steel ring. Isolated game Foley, no music, no dialogue, no long reverb.

## Armor Break

- **PixelLab prompt** — Raise the sword above the shoulder, plant the front boot, drive the blade down and let the arms rebound.
- **Godot VFX** — A tight burst of angular gold fragments on contact.
- **ElevenLabs prompt** (0.9 s, `armor_break.mp3`) — One hard downward steel blow on plate armor, a short brittle crack and three tiny metal fragments settling. Isolated game Foley, no music, no dialogue, no long reverb.

## Reckless Charge

- **PixelLab prompt** — Pitch forward into two heavy running steps, swing through with the whole torso, skid and regain balance.
- **Godot VFX** — Boot dust precedes a wide copper crescent on the final swing.
- **ElevenLabs prompt** (1.3 s, `reckless_charge.mp3`) — Two heavy leather boot strikes on stone accelerate into a broad sword rush and a single deep steel impact, ending in a short grit skid. Isolated game Foley, no music, no dialogue, no long reverb.
