# Crestbound combat pilot

One move per class from the [combat effects briefs](../../docs/combat-effects/README.md). The MP3s are ElevenLabs Sound Effects v3 one-shots. The PNGs are PixelLab Animate with Text v3 frames produced from the original 256 × 224 battle references. Numbered PNGs retain the provider's frame order.

These source files stay outside Godot's import tree. `tools/build_battle_sheets.py` packs the selected poses into move-specific states, and `tools/build_gameplay_audio.py` produces the trimmed contact cues. Battle presentation uses the authored move VFX and triggers the custom cue on the first unguarded hit. Blocked or missed attacks keep their own feedback. Other moves use their class animation and existing sound cues.

| Class | Move | Review focus |
| --- | --- | --- |
| Warrior | Armor Break | The overhead preparation reads clearly. Check that the cut travels far enough before assigning its contact frame. |
| Guardian | Shield Bash | Runtime uses the shield-visible part of the take and reverses it into guard. |
| Assassin | Lethal Edge | The attack reads as a lunge. Clean up the doubled blade shapes around contact. |
| Mage | Arcane Bolt | The casting gesture reads, but baked fire and magenta marks compete with the planned cyan projectile. |
| Sorcerer | Voidfire | Check the downstroke and keep the erupting column as a separate effect. |
| Neutral | Wild Card | The weight shift reads, but the generated move stays grounded. Godot supplies the vault trajectory. |
