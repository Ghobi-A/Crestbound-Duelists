# Combat sound

How a fight sounds, why, and how to change it. The sounds were made with
ElevenLabs (`eleven_text_to_sound_v3`) on 2027-01-01 and 2027-01-02; rights are in
[Audio sources](AUDIO_SOURCES.md).

## The idea

Taken from how other studios describe their battle sound (sources below):

1. **One blow, three parts.** A swing on the way, a moment of quiet, then the
   hit. The swing dies just before contact, which is what makes the hit land.
2. **A material for each Crest.** You should know who struck with your eyes
   shut.
3. **One game.** Every blow shares the same low thump and the same
   saturation underneath its own material.
4. **Bigger moves are longer and louder**, and the music steps back for them.
5. **Help with timing.** A thin high glint sounds just before the ring on an
   enemy's blow closes.

| Crest | Material |
|---|---|
| Kai, and any other sword | Plain steel |
| Warrior | Heavy iron, forge |
| Guardian | Bronze, stone, deep water |
| Mage | Crystal, fire |
| Sorcerer | Hollow, breathy, low |
| Assassin | Thin razor, glass, dry |
| Neutral | Wood, leaves, wind |

## Swords

A sword's swing is two layers: a rush of air, and the ring of a steel take
made to swell and die along with it. Its hit is a blade cutting into or
clashing on armour.

`BattlePresentation._arms` decides what a blow is made with:

- A move with no weapon in it (`BARE_MOVES`) or a buff has a plain swing.
- Rowan (wooden sword) and Garrick (staff) knock on wood; Joey uses his fists.
  None of them ring (`NO_STEEL`).
- A Crest's move swings with that Crest's weapon.
- A creature uses the sound its move names (`sfx` in `data/moves.yaml`).
- Any other move marked `property: edge` is a sword.

## The cues

| Cue | When |
|---|---|
| `swing_<crest>`, `swing_<crest>_heavy` | Ends as the blow lands. Heavy for gambits and Awakened moves. `swing_body` is the one with no weapon. |
| `impact_<move>` | The move's own hit. A move that strikes nobody (a guard, a roar) plays it at the end of the animation. |
| `hit_blade`, `hit_blade_heavy`, `hit_wood`, `hit_physical`, `hit_magic`, `hit_heavy` | A hit from a move with no sound of its own |
| `press_cue` | 0.32 s before the ring on an enemy's blow closes |
| `guard_perfect`, `strike_perfect` | A perfectly timed press |
| `awakening_<crest>` | Over the shared `awakening`; its burst falls where the form breaks out |
| `miss` | A blow that finds nobody |

`impact_arcane_bolt`, `lethal_edge`, `shield_bash`, `voidfire` and `wild_card`
are older and not in the cue list; they sit at the same level.

## Changing a sound

`tools/audio_sources/combat_sfx.json` lists each cue with its prompt and the
`takes` in use; the sources are in `tools/audio_sources/sfx/combat/` as
`<cue>__<take>.mp3`. Put a new take there, change the number, then:

```bash
python tools/build_combat_audio.py
```

and open the project in Godot once so it imports the result. Several takes
become numbered variants, and the game never plays the same one twice running.
To hear any move, open the debug menu and choose **Move preview**.

## How the takes were chosen

By ear: the project owner picked one take for each cue on 2027-01-02. Only the
Sorcerer's heavy swing was left open; it keeps the two takes that measured
best. Swings and hits with one take still vary a little, because `AudioRouter`
shifts their pitch on each play.

## Sources

- [Final Fantasy VII Remake's sound team](https://www.asoundeffect.com/final-fantasy-7-remake-sound/):
  effects lead the music in battle, repeats are limited, and moves built in
  parts with pauses between them.
- [Clair Obscur: Expedition 33's sound team](https://www.asoundeffect.com/clair-obscur-expedition-33-game-audio/):
  a shared, realistic weapon layer under each character's own, and quiet just
  before a hit.
