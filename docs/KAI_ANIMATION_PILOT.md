# Kai animation pilot: Maelstrom

> **Superseded (2026-12-24).** The Maelstrom clip was the first awakened attack. Every
> Crest bearer now has a full Awakened sheet, and Maelstrom is the Sorcerer's everyday
> Flame: the strip is `tools/battle_sources/kai_sorcerer/takes/maelstrom.webp` and the swirl is
> drawn by `CrestCast`. See [the combat animation audit](AWAKENED_ANIMATION_AUDIT.md).
> The rest of this page is kept as the record of the pilot.

Kai Sorcerer's awakened basic attack uses the Maelstrom clip by default.
Its strip and sidecar live in `game/assets/battle/clips/kai_sorcerer_maelstrom.{png,json}`.
There is no command-line flag. The sprite loads the clip whenever the file is present.

The pilot also tried other animations: a six-pose Kai Warrior attack strip (`--kai-attack-pilot`) and the opt-in awakened candidates
(`--awakened-animation-pass`: Crimson Cleave, Tidewall, Shatterstep, Flame Lance,
Thornlash, awakened Arts and idles, and Almyra, Hale and Unsettled takes). These
were reviewed against before/after captures on 2026-12-12, and their flags and routing
code were removed. The strips stay in `game/assets/battle/candidates/` for a later
awakened-animation pass, but nothing loads them. Every other class draws its awakened
basic, Art, idle and transformation from its authored cast sheet.

## Local art pipeline

Pixel Studio's repository importer reads matching PNG and JSON sidecars.
Native-detail mode skips palette quantisation and grid reduction. Revision
comparison shows the reference, raw and processed frames with pivot and ground
overlays. Reprocessing and restoring a revision reuse the saved provider image
and need no new generations. The Godot exporter packages approved
revisions as Crestbound drop-in PNG and JSON pairs.

## Normal and awakened Kai animation map

The cast-sidecar audit distinguishes the one-shot `awaken` transition
from the looping `idle` pose. All six classes continue to use their own
`idle` loop while awakened, with the active awakening rim and ambience
on graphics presets that support them. The runtime swaps the command kit
while awakening is active.

| Kai class | Normal basic and clip | Awakened basic and clip |
| --- | --- | --- |
| Warrior | Power Slash · `attack` | Crimson Cleave · `attack` |
| Guardian | Shield Bash · `shield_bash` | Tidewall · `attack` |
| Mage | Arcane Bolt · `arcane_bolt` | Flame Lance · `attack` |
| Assassin | Quick Strike · `attack` | Shatterstep · `attack` |
| Neutral | Hybrid Strike · `attack` | Thornlash · `attack` |
| Sorcerer | Flame · `attack` | Void Chain · 16-frame Maelstrom r4 |

Kai's Unbonded and Unsettled story kits use the
Unbonded sheet's `attack` for Strike. Unbonded has no awakening, and
Unsettled retains the same attack and idle clips with an active awakening.

Sorcerer's Voidfire uses its authored `voidfire` clip, spell beats and
Voidfire Pillar in both states. Other move-specific and Crest Art routes
continue to follow the existing sidecars and presentation. Maelstrom
uses Pixel Studio revision `rev_3f39a4bcd76b42cdacdcc8af9f6429be` with its
original 16 source poses. The sprite compresses the original 986 ms of
source timing to the selected basic's existing attack window, aligning
frame 11 (zero-based) with its contact cue. A Flame command armed with
Awaken can also use Maelstrom as soon as the Crest is active. Spiralling ribbons travel
toward the resolved target, then an expanding ring refracts the scene
and lights the ground on contact. On a miss the ribbons pass the target
without lighting or distorting the impact point.

### Recorder comparison

Run both commands with the Godot 4.7.2 executable from the repository root.
The awakened run starts with a full gauge, opens with Brace, then pairs
Awaken with Brace before selecting Void Chain from the awakened kit.
Add `--rng-seed=N` to seed the battle's dice, so damage, hits and enemy choices
repeat between takes. Menu-driven takes can still drift by a few frames during
command selection. For a frame-exact comparison, use a single controlled take,
for example `--study=awakened_basic --rng-seed=7`, which skips the menus.

```text
Godot --path game --fixed-fps 60 --resolution 1280x720 res://scenes/tools/battle_recorder.tscn -- --quick --class=sorcerer --encounter=civara_assessment_sorcerer --script=flame --every=2 --max-frames=230 --out=<normal-directory> --preset=medium
Godot --path game --fixed-fps 60 --resolution 1280x720 res://scenes/tools/battle_recorder.tscn -- --quick --class=sorcerer --encounter=civara_assessment_sorcerer --resonance=100 --script=brace,awaken,brace,void,void --every=2 --max-frames=670 --out=<awakened-directory> --preset=medium
```
