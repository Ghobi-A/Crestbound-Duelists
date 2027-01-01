# Opening Movie — The Last Accord

Status: **provisional canon** (2026-11). This note adds history set several
centuries before the game. It does not change the protected documents
(`docs/LORE_BIBLE.md`, `docs/STORY_OUTLINE.md`,
`docs/GAME_DESIGN_FOUNDATION.md`). The powers use the rework names from
`docs/rework/STORY_SYNOPSIS.md`: Avelan, Draco Factum, Prudentia, Opulena.

Deliberately **unrevealed**: the original catastrophe, Eidros's death, and
whatever lies beyond the Veil. The movie should leave the player with the
sense that civilisation is built on a promise nobody truly kept.

| | First playthrough | After the ending |
|---|---|---|
| The war | Crests caused a terrible war. | Humanity misunderstood what the Crests were. |
| The Accord | It saved civilisation. | It institutionalised competition over dangerous power. |
| The chamber | It holds something dangerous. | It may have been protecting civilisation all along. |
| The awakening | Something ancient is waking. | An ancient containment system is beginning to fail. |

Tone: melancholic, mysterious, cinematic dark fantasy. Length: 1:40.5.

## How it plays

- It plays when a new story game begins, after class selection, and fades
  into Greymere with wind and birdsong.
- **Watch Opening** on the title menu replays it and returns to the menu.
- Any key shows "Hold Z to skip". Holding Confirm (Z) skips, and Back (X)
  skips at once while the prompt is showing.

The timeline is authored in
`game/data/cinematics/opening_the_last_accord.json`. Its art is in
`game/assets/cinematics/opening/`, built by `tools/build_cinematic.py` from
the PixelLab sources in `tools/cinematic_sources/opening/`. The war in
silhouette (hill, armies, banners, the burning valley) is composed there from
those same paintings and the battle cast.

Every painting has a depth map (`game/assets/cinematics/depth/`, built by
`tools/build_cinematic_depth.py`), so near things slide further than far ones
as the camera moves. A new painting in any movie needs a line there.

## Shot list

The pictures follow the words: what men believed, what they built, what they
did with it, and only then what it cost.

| Time | Shot | What happens |
|---|---|---|
| 0:00-0:07 | A blessing | Sunset over a village. A hooded Duelist on a hill raises a light, and far away a winged lion gathers, slowly, out of light and mist. Nobody runs from it. |
| 0:07-0:10 | Kingdoms | A castle going up under scaffolding. |
| 0:10-0:13 | Banners | The four banners of the later Accord rise one after another into the evening sky. |
| 0:13-0:17 | More | The same valley, burning red. Two armies face each other, and something vast stands behind each. |
| 0:17-0:21 | War | The armies run at each other; two Duelists meet, sword on shield; the lion and a seraph collide. White. |
| 0:21-0:33 | Battlefield at dawn | What is left: broken weapons, abandoned banners, a vast stone structure split in two. An exhausted, unnamed Duelist carries an injured child through it. On the horizon the lion breaks apart into light. |
| 0:32-0:37 | The hall | Four representatives around a circular stone table, under the same four banners. |
| 0:36-0:45 | The treaty | **THE VEILED ACCORD**. Four signatures, one after another, under the music's brief hopeful swell. |
| 0:44-0:50 | Soldiers home | The same valley again, as it was: soldiers return to their families. |
| 0:49-0:59 | Generations | Civara grown around its river, then its arena: two Duelists, a full house. |
| 0:58-1:02 | Scholars | Fragments recovered from ancient ruins. |
| 1:02-1:05 | Avelan | Officials seal ancient documents in an underground archive. |
| 1:04-1:07 | Draco Factum | Soldiers drill with experimental Crest-powered weapons. |
| 1:07-1:10 | Prudentia | Scholars observe an unstable fragment in a containment chamber. |
| 1:09-1:12 | Opulena | A concealed Crest is traded for a chest of gold aboard a ship. |
| 1:11-1:18 | Descent | The music fades. The camera sinks through mountains, earth and buried architecture. |
| 1:18-1:30 | The chamber | A chamber older than the four nations; six worn monuments around a central structure. One cracks (1:22). On each distant heartbeat (1:24, 1:26, 1:28) two more of the six light from within. Something moves in the dark (1:26). Cut to black at 1:30. |
| 1:31-1:39 | Title | The crest, then **CRESTBOUND / DUELISTS**, among embers. |
| 1:39-1:40 | Into Greymere | Wind through trees and birdsong; fade into Greymere. |

## Audio you supply

Every sound is optional. A missing file is silent, so add each one whenever
it's ready, with no code change. Use **Ogg Vorbis (`.ogg`)**, 44.1 or
48 kHz, under `game/assets/audio/`; Godot imports it on the next editor
open or export.

### Narration (ElevenLabs)

**Done.** Recorded with the ElevenLabs voice **Dmitri** (model
`eleven_multilingual_v2`, speed 0.88, each line given its neighbours for
continuous delivery). Sources are in `tools/audio_sources/narration/`, and
`tools/build_opening_audio.py` trims, levels and encodes them. It also ducks
the music about 5 dB under each line, easing in and out over 0.8 s. To re-record a line, replace its mp3
and re-run the script.

One file per line. Each starts at its time below, which is also when its
subtitle appears. Keep each recording within its window. **Voice:** an
older, weary narrator, quiet and unhurried, as if remembering. No grandeur,
and no villainy.

| File | Starts | Window | Line |
|---|---|---|---|
| `voice/opening/vo_01.ogg` | 0:01.5 | 5.3 s | There was a time when men believed that power was a blessing. |
| `voice/opening/vo_02.ogg` | 0:07.3 | 5.3 s | They built their kingdoms upon it. Raised their banners in its name. |
| `voice/opening/vo_03.ogg` | 0:13.2 | 5.6 s | And when their neighbours grew stronger, they asked for more. |
| `voice/opening/vo_04.ogg` | 0:25.5 | 7.0 s | When the cost became greater than any kingdom could bear, the surviving nations made a promise. |
| `voice/opening/vo_05.ogg` | 0:34.5 | 6.5 s | Never again would the power of the Crests determine the fate of mankind. |
| `voice/opening/vo_06.ogg` | 0:46.5 | 3.0 s | Peace endured. |
| `voice/opening/vo_07.ogg` | 0:52.5 | 5.0 s | Cities flourished. Generations passed. |
| `voice/opening/vo_08.ogg` | 0:59.5 | 8.0 s | And the things we promised to bury were quietly brought back into the light. |

From 1:10 the movie has no narration.

### Music (Suno)

**Done.** The full Suno track "The Veiled Accord" (3:34) is in
`tools/audio_sources/the_veiled_accord.mp3`. `tools/build_opening_audio.py`
cuts it to `music/opening_theme.ogg` (1:40.5): the opening plays at full
level to 1:10, fades to a quiet bed under the descent, cuts to silence at
1:30, and the track's own ending plays under the title. The brief below was
the original target.

One continuous track, `music/opening_theme.ogg`, about 1:40, starting at
0:00. It should be orchestral and sparse: strings, low choir, a solo
instrument, distant percussion.

| Time | Section | Direction |
|---|---|---|
| 0:00–0:20 | The blessing and the war | Slow, mournful, low strings and a solo voice or cello; wide and empty. |
| 0:20–0:34 | Aftermath | Gentle motion; warmer harmony towards the promise. |
| 0:34–0:45 | The Accord | Builds solemnly. **Brief hopeful swell at ~0:38–0:45** as the treaty is signed. |
| 0:45–1:10 | Peace, then the broken promise | Hope drains; uneasy, secretive, a quiet pulse under the four vignettes. |
| 1:10–1:18 | Descent | **The music fades** to near silence (a low drone at most). |
| 1:18–1:30 | The chamber | Near silence; the heartbeat carries it. Cut to silence at 1:30. |
| 1:31–1:40 | Title | A single restrained motif or choir note under the title, decaying into the wind. |

If the title motif is easier as a separate file, make
`music/opening_title.ogg`. It starts at 1:31.5 and replaces the theme.

### Sound effects

**Done.** Generated with ElevenLabs sound effects (sources in
`tools/audio_sources/sfx/`), levelled and faded by `tools/build_opening_audio.py`.

| File | When | Sound |
|---|---|---|
| `sfx/world/heartbeat.ogg` | 1:24.0, 1:26.2, 1:28.4 | A single distant, muffled "lub-dub", about 0.7 s, barely audible. |
| `sfx/world/wind_trees.ogg` | End (into Greymere) | Wind through trees, 6–10 s. |
| `sfx/world/birdsong.ogg` | End (into Greymere) | Morning birdsong, 6–10 s. |
| `sfx/battle/beast_roar.ogg` | 0:05.3 | The lion, far away, once it is whole. Shared with the battles. |
| `sfx/battle/guard_clang.ogg` | 0:19.0 | Sword on shield. Shared with the battles. |
| `sfx/battle/riven_slam.ogg` | 0:20.7 | The two giants meeting. Shared with the battles. |
