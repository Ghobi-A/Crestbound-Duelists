# Audio sources and rights

Every sound in the game, where it came from and how it is built. All files
are Ogg Vorbis under `game/assets/audio/`, played through `AudioRouter`
(`game/scripts/presentation/audio_router.gd`). A missing file is silent, so
any cue can be replaced by dropping in a new `.ogg` with the same name.

## Rights

| Source | Used for | Rights position |
|---|---|---|
| **Suno** (made by the project owner) | `music/opening_theme.ogg` (cut from "The Veiled Accord") | Suno grants ownership and commercial use of songs made while subscribed to a paid plan. Songs made on the free plan are for non-commercial use only. **Confirm the plan each track was made on before a commercial release.** |
| **Suno** (tracks supplied by the project owner) | Eight Chapter One cues listed in [Music manifest](MUSIC_MANIFEST.md) | Supplied MP3s converted to Ogg Vorbis. Four exploration/battle tracks use a baked loop crossfade. |
| **Suno** (tracks supplied by the project owner) | `music/greymere.ogg` ("Silent Echoes"), `music/greymere_battle.ogg` ("Silent Echoes Battle") and `music/greymere_route.ogg` ("Green Outskirts") | Supplied MP3s, ends trimmed, 3 s baked loop crossfade, levelled to −18 LUFS, Ogg Vorbis q6. "Green Outskirts" starts 1.72 s in, after a clashing flute note, and its last chord rings on under the restart. Same Suno terms as above. |
| **Project owner** (supplied tracks) | `music/main_theme.ogg`, `music/battle.ogg`, `music/greymere_home.ogg` (formerly `greymere.ogg`) | Added to the repository by the owner. The same Suno terms apply if they were made there. |
| **ElevenLabs** text to speech (voice "Dmitri", model `eleven_multilingual_v2`), generated on the project owner's account | `voice/opening/vo_01.ogg` … `vo_08.ogg`; the story cutscenes' narration in `voice/bond_memory/`, `voice/chapter_one_ending/`, `voice/chapter_two_opening/` and `voice/crest_awakening/` (built by `tools/build_cutscene_voice.py` from `tools/audio_sources/narration/`) | ElevenLabs allows commercial use of output generated on a paid plan. Free-plan output is non-commercial and needs attribution. **Confirm the account's plan before a commercial release.** |
| **ElevenLabs** sound effects, generated on the project owner's account | Everything under `sfx/` and `ambience/` | Same terms as ElevenLabs text to speech, above. |

No third-party sample packs, library sounds or recordings are used.

## Gameplay sound effects

- **Cue list:** `tools/audio_sources/gameplay_sfx.json` holds each cue's
  ElevenLabs prompt, length, kind and target level.
- **Generation:** `tools/generate_gameplay_sfx.py` asks ElevenLabs only
  for sources that are missing. The sources are committed in
  `tools/audio_sources/sfx/gameplay/`. To try a new take, delete one
  source and run the script again.
- **Build:** `tools/build_gameplay_audio.py` builds the game files from
  those sources, with no network. Its output is byte-for-byte repeatable.

| Kind | What the build does | Output |
|---|---|---|
| one-shot | Trims silence, adds a short fade-out, mono | `sfx/<category>/<cue>.ogg` |
| steps | Splits a take of several footsteps at each footfall and keeps the four most even | `sfx/world/step_<surface>_1..4.ogg` |
| loop | Crossfades the end into the start (2 s, equal power) so it loops seamlessly; tames peaks to 14 dB above the average; stereo | `ambience/<cue>.ogg` |

### Levels

The music measures about **−18 LUFS** integrated (battle, Greymere, route,
title and opening themes: −17.5 to −18.1). Each cue's `level` is its
loudest 100 ms RMS window in dBFS, with peaks kept under −1 dBFS. The
music's loudest 100 ms sits near −15 dBFS.

| Group | Level (dBFS) | Intent |
|---|---|---|
| Footsteps | −27 to −29 | Felt under the music, never over it |
| Menu move, cancel and denied | −25 to −27 | Light ticks |
| Menu confirm, door, chest | −21 to −23 | Clear acknowledgement |
| Attack swings, miss, brace, heal, hex | −20 to −22 | |
| Hits, block, KO, court door | −15 to −19 | The punch of a round |
| Encounter sting, awakening, victory, defeat | −15 to −18 | Moments that interrupt the music |
| Ambience beds | −32 to −34 average | Beneath everything |

### In the game

- **Footsteps:** they follow the surface under the player
  (`WorldLocation.surface_at`): cobble, dirt, grass, or wood indoors.
  AudioRouter picks a different variant each step, with ±6 % pitch and
  ±1.5 dB jitter.
- **Stacking guard:** the same cue retriggered within 45 ms is dropped.
  At most 8 sound effects play at once; past that, the oldest is cut,
  a landing blow last of all.
- **Ambience:** each location names its bed in `ambience_id` (Greymere,
  Route 01, interiors). It fades in on arrival, keeps playing across
  places that share it, and stops for battles, the title screen and the
  opening movie.

| Cue | Where it plays |
|---|---|
| `ui/move`, `ui/confirm`, `ui/cancel` | Title, party setup and battle menus. `move` also plays, softly, as a dialogue line advances. |
| `ui/denied` | A locked door |
| `world/step_*` | Each tile step, at the footfall |
| `world/door` | Entering or leaving a building |
| `world/travel` | Leaving along a road edge |
| `world/interact` | Reading a sign or a notice board |
| `world/chest` | Opening a chest |
| `world/encounter` | A wild encounter or a trainer engaging |
| `world/court_transition` | Entering the Hollow Court |
| `battle/swing_*`, `impact_*`, `hit_*`, `miss`, `guard_perfect`, `strike_perfect`, `press_cue`, `awakening_*` | The combat sounds: [Combat sound](COMBAT_SOUND.md) |
| `battle/physical`, `magic`, `heavy_physical` | The wind-up of an attack with no weapon or sound of its own (`heavy_physical` for gambits) |
| `battle/block` | A hit on a braced target |
| `battle/brace`, `hex`, `heal`, `ko`, `awakening` | Those battle events |
| `battle/victory`, `battle/defeat` | The result screen |
| `battle/beast_snarl`, `beast_claw`, `beast_roar`, `beast_howl` | Old Greymaw's moves (Lunge and Feint, Rend and Frenzied Rend, Pounce, Howl) |
| `battle/riven_hum`, `riven_slam`, `riven_pulse` | The Riven Wisp, Husk and Anchor's moves |
| `battle/choir_toll`, `choir_chant`, `choir_shatter` | The Sealed Choir's Toll, Dirge and Requiem, and Collapse |
| `battle/rejected_grasp`, `rejected_crack`, `rejected_hum` | The Rejected's moves (generated with ElevenLabs on 2026-11-30, from the prompts in the cue list) |
| `battle/art_sweep`, `art_lightning`, `art_fireball`, `art_siphon`, `art_bow`, `art_aegis` | The six Resonance Arts (Undercut Sweep, Black Lightning, Fireball, Siphon Edge, Wayfarer's Bow, Aegis Rebuke), generated with ElevenLabs on 2026-12-02 from the prompts in the cue list |
| (reused) `beast_howl`, `choir_chant`, `rejected_hum` | The boss Arts Old Blood, Final Verse and Unmaking reuse their boss's existing cue |
| `battle/guard_clang` | A blow landing on Brace, layered over `block`: sharper than any clean-hit cue |
| `battle/spell_gather`, `spell_release` | A Signature or Gambit spell's gather and release beats (BattlePresentation `_spell_beats`) |
| `battle/boss_phase` | A boss phase change with a banner (the Choir fracturing and collapsing, Greymaw enraging) |
| `battle/resonance_gain` | A Resonance gain big enough to show a number (5 or more) |
| `ui/quest` | A quest starting, moving on or completing; the line shows under the location plate once any conversation has closed |

A move names its own sound with an optional `sfx` key in `data/moves.yaml`,
which plays as the move starts in place of the generic swing. It is
presentation data and changes nothing in combat. The creature and Resonance
cues were generated with ElevenLabs on 2026-11-27, from the prompts in the
cue list; the guard, spell and boss-phase cues on 2026-11-30.

## The opening movie

The narration, the opening theme and the opening's own sound effects
(`sfx/world/heartbeat`, `wind_trees` and `birdsong`) are built by
`tools/build_opening_audio.py`. See `docs/rework/OPENING_THE_LAST_ACCORD.md`.

## Not verified

These levels are measured, not listened to. That includes the creature
and Resonance cues and every combat sound: their spectrograms and levels were checked, but nobody
has heard them yet. Judge the mix by ear in the
game and the web build, and adjust a cue's `level` in the cue list, then
rebuild.

Still missing: the Chapter One themes listed in `docs/MUSIC_MANIFEST.md`
(the Hollow Court, Old Greymaw, the Sealed Choir, Civara, the incident, the
ending, victory and defeat). Each has an integration point, a fallback that
plays until it arrives, and a Suno prompt there. The Court and Civara
ambience beds and the tremor are generated (ElevenLabs, through the cue
list above).
