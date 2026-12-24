# Combat animation audit

**Status: 2026-12-23.** Every Crest bearer now fights in a different form while Awakened, with a
clip of its own for every awakened move. Most ordinary moves that used to share the basic swing have
their own clip too. This page replaces the 2026-12-12 queue.

## What was wrong

* Awakened fighters wore their everyday clothes. Only the Sorcerer's Void Chain had a clip of its own; the
  other 17 awakened moves replayed the basic attack or the class Art with a coloured rim.
* Two or three ordinary moves per class shared one swing.
* Almyra, Hale and Liora had one attack each for almost everything.
* Beams and falling spells stopped at the edge of the caster's sprite.

## The Awakened form

Each bearer has a second sheet, `game/assets/battle/cast/<record>_awakened.png`, with an idle loop, a hit, a
Brace, the transformation itself (ordinary clothes to the new form) and one clip per move. `DuelistSprite`
puts it on with the transformation and takes it off when the awakening ends. Victory and defeat use the
ordinary sheet.

| Fighter | The form | Clips of their own |
|---|---|---|
| Kai, Warrior | Cape and hair of ember, a blade of red heat | Crimson Cleave, Bloodrush, Headsman's Leap, Undercut Sweep |
| Kai, Guardian | A mantle of tide-light, the shield doubled in blue | Tidewall, Aegis Tide, Seawall Crash, Aegis Rebuke |
| Kai, Assassin | Ribbons of pale glass and a second, glass blade | Shatterstep, Mirror Flurry, Final Glint, Siphon Edge |
| Kai, Mage | Robes edged in fire, a flame in each hand | Flame Lance, Ember Rain, Sunfall, Fireball |
| Kai, Sorcerer | Torn violet wings and lit gauntlets | Void Chain, Unweave, Event Horizon, Black Lightning |
| Kai, Neutral | Leaf-light at the hem, a living blade | Thornlash, Regrowth, Worldroot Verdict, Wayfarer's Bow |
| Kai, Unsettled Crest | A sword of raw gold light; nothing has settled yet | Strike, Shoulder Check, Crest Flare, Overflow |
| Almyra | White hair loose, sword and shield in storm blue | Tidewall, Aegis Tide, Seawall Crash, Aegis Rebuke |
| Hale | A violet sigil at the hand, coat edged in light | Void Chain, Unweave, Event Horizon, Black Lightning |
| Liora | Pages and sparks in orbit, the book alight | Flame Lance, Ember Rain, Sunfall |

An ordinary move used while Awakened plays the awakened clip of its slot, so nobody changes clothes in the middle of
a fight.

## New ordinary clips

| Fighter | New clips |
|---|---|
| Kai, Warrior | basic attack, Reckless Charge |
| Kai, Guardian | basic attack, Fortify, Avalanche |
| Kai, Assassin | basic attack, Cripple |
| Kai, Mage | Mind Pierce, Overload |
| Kai, Sorcerer | basic attack, Hex |
| Kai, Neutral | Focus Shift |
| Kai, Unbonded | Shoulder Check, Wild Swing, Counterblow, Crest Flare, Overflow |
| Almyra | Aegis Rebuke, Fortify, Avalanche |
| Hale | Hex, Voidfire |
| Liora | Binding Glyph, Starfall, Brace |
| Danfor | Shield Rush |
| Rin | Riposte, Last Courtesy |
| Garrick | The Weight of It |

Moves still without a clip borrow the one that suits them best; the list is `ALIASES` in `tools/battle_takes.py`.

## Movement and spells

* Eight new ways of moving: whirl, flurry, descend, blink, glint, bulwark, ascend and lash, plus the short counter.
  They live in `duelist_sprite.gd`; `AWAKENED_STYLES` in `battle_presentation.gd` says which clip uses which.
* Afterimages take the Crest's colour. Flurries land their lead cuts one at a time before the damage.
* `game/scripts/presentation/fx/` draws what crosses the field. `CrestFx` holds the pieces, one shader each: waves,
  geysers, torrents of fire or void, swirls, cuts, blasts, rings, cracks in the floor, thorned roots, sprays.
  `CrestCast` puts them together, one method per attack, so the blow lands on the contact frame.
* A finishing blow (Headsman's Leap, Seawall Crash, Sunfall, Event Horizon, Final Glint, Worldroot Verdict, and
  Overflow for Kai's unsettled Crest) opens the place its Crest answers from behind the fighters, and closes it again.
  The Low graphics preset leaves the place out and halves the sprays.
* Everyday attacks use the same pieces at a smaller size (`EVERYDAY` in `crest_cast.gd`). The Sorcerer's Flame
  is Maelstrom again; the awakened Void Chain throws the larger one.
* `move_reel.tscn` films any of it: `--enemy` from the far side, `--low` at the Low preset.
* The transformation gathers for three quarters of a second; the burst, the pillar and the shake wait for the frame where
  the light breaks.

Damage still lands once, on the contact frame, and nothing here touches a rule.

## How the clips are made

1. A still of the transformed fighter is drawn from the ordinary idle pose, then every clip is animated from
   that still, so face, build and outfit stay the same. Prompts and costs are in
   `tools/art_candidates/ledger.jsonl`.
2. Every frame of a clip is kept in one lossless strip, `tools/battle_sources/<record>/takes/`.
3. `tools/battle_takes.py` lists the frames that play and the frame where the blow lands, chosen by eye. Frames with a stray
   blade, a smudge or something like a letter in them are left out there.
4. `python3 tools/build_battle_sheets.py` builds the sheets; `tests/test_battle_sheets.py` checks them.

## Looking at them

* In the game: the Debug tab of the pause menu, **Move preview**. Left and right change fighter, up and down the move.
* As pictures: `res://scenes/tools/move_reel.tscn` films every move of one fighter into a folder.

## Still open

* The new basics a class can learn (Hilt Strike, Guard Strike and the like) share the basic attack's clip.
* Riven, Greymaw and the Choir keep their older clips; they were not part of this pass.
* The Bonded Entities are switched off, so their own moves were left alone.
