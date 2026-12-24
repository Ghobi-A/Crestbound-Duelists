# Chapter Two music: track listing and Suno prompts

38 tracks. **Make the first 14 first:** those play in the part of the chapter that is
already built, and each one is wired up. Save a track as
`game/assets/audio/music/<cue>.ogg` and it replaces its stand-in with no code.

- **Format.** Ogg Vorbis, about -18 LUFS, loop point at the start of the file.
- **Suno settings.** Instrumental on. Paste the prompt as the style. Put *vocals, lyrics,
  EDM, trap, lo-fi, distorted guitar* in Exclude. Make two to four takes and keep the one
  that loops cleanly and leaves room for dialogue.
- **Voice of the score.** Same orchestra as Chapter One: strings, horn, harp, frame drums,
  wordless choir. Civara adds harpsichord, lute and brass.

## Four themes that come back

Suno will not keep a tune between songs on its own. Make the first track of each theme,
then use **Cover** or **Persona/Reuse style** on it for the later ones.

| Theme | Make it first in | Comes back in |
|---|---|---|
| **The festival** (bright, five-note brass call) | `civara_festival` | `festival_morning`, `grand_exhibition`, `exhibition_battle`, `ceremony` (half empty) |
| **Rin** (solo violin, precise, a little lonely) | `rin_duel` | `campfire`, `your_highness`, `sixth_room` |
| **Kitchen** (warm accordion and lute, 3/4) | `senna_kitchen` | `the_stove` (one instrument, unfinished) |
| **"Still?"** (one held choir note that slides down a semitone) | `battlefield_memory` | `undercroft`, all three `nameless_*`, `veiled_accord_ending` |

## A. Needed now (14)

| # | Cue | Plays | Length | Loop | Stand-in until then |
|---|---|---|---|---|---|
| 1 | `festival_morning` | Chapter Two's opening scene | 0:25 | no | `civara` |
| 2 | `civara_festival` | The Grand Forum | 2:30 | yes | `civara` |
| 3 | `accord_hall` | Accord Hall, Registry, medical assessment | 2:00 | yes | `civara` |
| 4 | `trial_yard` | Trial yard and the Crown Arena stand | 2:00 | yes | `civara` |
| 5 | `lodge_night` | The borrowed room and the Lodge | 2:00 | yes | `greymere_home` |
| 6 | `trial_battle` | Garrick's two practicals | 2:30 | yes | `danfor_spar` |
| 7 | `rin_duel` | Rin | 2:45 | yes | `battle` |
| 8 | `lower_civara` | Lower Civara, and the gate of the Crossing | 2:15 | yes | `civara` |
| 9 | `awakening_warrior` | Crimson Crest awakening scene | 0:18 | no | `bond_memory` |
| 10 | `awakening_guardian` | Azure Crest awakening scene | 0:18 | no | `bond_memory` |
| 11 | `awakening_assassin` | Glass Crest awakening scene | 0:18 | no | `bond_memory` |
| 12 | `awakening_mage` | Ember Crest awakening scene | 0:18 | no | `bond_memory` |
| 13 | `awakening_sorcerer` | Eclipse Crest awakening scene | 0:18 | no | `bond_memory` |
| 14 | `awakening_neutral` | Verdant Crest awakening scene | 0:18 | no | `bond_memory` |

The seep fight in Lower Civara keeps `court_battle`: same enemies, same song, on purpose.

**1. `festival_morning`**
> Cinematic fantasy RPG cue, a Renaissance capital waking on festival morning. Distant church bells, one pigeon-soft flute, then harpsichord and pizzicato strings begin to walk, brass answers with a bright five-note call and the full orchestra opens up like shutters. Wonder, sunlight, nerves. Ends on a held open chord. 104 BPM, F major, twenty-five seconds.

**2. `civara_festival`**
> Joyful Renaissance festival theme for a crowded fantasy city market. Bright five-note brass call, lively violin and recorder melody, lute and harpsichord strumming, tambourine and hand drums, a dancing bass. Celebratory and generous, slightly too perfect. Busy but light enough to talk over. 116 BPM, F major, instrumental, seamless loop.

**3. `accord_hall`**
> Quiet, stately underscore for a marble hall of clerks and queues in a fantasy capital. Harpsichord ticking like a clock, soft pizzicato cellos, a polite string melody that keeps being put on hold, an occasional low horn. Elegant, dry, faintly comic, a little cold. No drums. 84 BPM, D minor, instrumental, seamless loop.

**4. `trial_yard`**
> Confident training-ground theme for young fantasy duelists. Snare rim taps and marching frame drum, spiccato strings, a proud horn tune with a grin in it, brief brass fanfares from far away as if from an arena. Eager, athletic, competitive but friendly. 108 BPM, B flat major, instrumental, seamless loop.

**5. `lodge_night`**
> Intimate night-time theme for a fantasy inn full of strangers far from home. Solo acoustic guitar and soft felt piano, a low clarinet, one warm cello line, very quiet sustained strings like lamplight. Tired, kind, a little homesick. No drums. 66 BPM, G major, instrumental, seamless loop.

**6. `trial_battle`**
> Energetic orchestral battle theme for an exam, not a war. Driving marching snare and taiko, spiccato strings, strict brass phrases like shouted orders, a stubborn heroic melody that keeps getting back up. Focused, tough, good-humoured. Room for sound effects. 138 BPM, D minor to F major, instrumental, seamless loop.

**7. `rin_duel`**
> Elegant virtuoso duel theme for a fantasy RPG rival. A fast, precise solo violin leads over galloping strings, harpsichord runs, castanets and tight frame drums, with short silences like a held blade. Graceful, arrogant, thrilling, with a lonely middle section for violin and cello alone before the chase returns. 152 BPM, E minor, instrumental, seamless loop.

**8. `lower_civara`**
> Gentle working-class district theme under a rich fantasy city, evening. Accordion and muted trumpet, plucked double bass, brushed drum, dripping-water percussion, a soft viola tune. Laundry lines, kitchens, tired laughter, and one uneasy low note underneath. Warm but worn. 88 BPM, C minor, instrumental, seamless loop.

Tracks 9 to 14 share one shape, so the music lands with the picture: quiet for the light
in Kai's hand, **the burst at five seconds**, and a held, proud chord from about **eleven
and a half seconds**, when his portrait and the Crest's name come up. If a take has the
right sound but bursts late, trim its start.

**9. `awakening_warrior`**
> Eighteen-second fantasy transformation cue, fire and resolve. A single low drum like a heartbeat, a swelling cello, then war drums and full brass burst open with a male choir shout and a roaring rising melody. Hard stop with a long ember-like ring. 150 BPM, D minor.

**10. `awakening_guardian`**
> Eighteen-second fantasy transformation cue, deep water and shelter. A low cathedral organ note, slow choir swell like a rising tide, one enormous drum, then broad noble horns and strings crash in as a wave and settle into a calm bright chord. 90 BPM, E flat major.

**11. `awakening_assassin`**
> Eighteen-second fantasy transformation cue, glass and silence. One high glass harmonica note, a whispering string tremolo, sudden full silence for a beat, then rapid staccato violins, shattering crystal percussion and a cold female vocalise that cuts off sharply. 160 BPM, B minor.

**12. `awakening_mage`**
> Eighteen-second fantasy transformation cue, a small flame becoming a sun. Solo celesta and flickering harp, strings climbing in quick steps, then a radiant explosion of full orchestra, cymbals and soaring soprano choir in golden light. Joyful and dangerous. 132 BPM, A major.

**13. `awakening_sorcerer`**
> Eighteen-second fantasy transformation cue, an eclipse. A reversed choir breath, a sub-bass pulse, a detuned music box, then pipe organ and dark low choir open like a void with violet synth shimmer and one tolling bell. Beautiful and wrong. 70 BPM, C sharp minor.

**14. `awakening_neutral`**
> Eighteen-second fantasy transformation cue, everything growing at once. A wooden flute alone, a soft hand drum, then folk strings, harp and a warm mixed choir bloom upward together like spring filmed fast, ending on an open unresolved fifth. 112 BPM, G mixolydian.

## B. For the rest of the chapter (24)

Names are fixed, so these can be made in any order. None is wired yet, because the scenes
are not built.

| # | Cue | Phase | Plays | Length | Loop |
|---|---|---|---|---|---|
| 15 | `the_crossing` | I | Marshes and the drowned road | 2:30 | yes |
| 16 | `last_light` | I | The same road when daylight is running out | 2:00 | yes |
| 17 | `marsh_battle` | I | Marsh fights, keeping the lamp lit | 2:15 | yes |
| 18 | `waymarker_boss` | I | The Waymarker | 2:45 | yes |
| 19 | `institute` | II | Resonance Institute, the six rooms | 2:15 | yes |
| 20 | `sixth_room` | II | The Sixth Room, which copies you | 2:30 | yes |
| 21 | `battlefield_memory` | II | The old battlefield, and Kai falling | 0:50 | no |
| 22 | `campfire` | III | Cohort camp at night | 2:15 | yes |
| 23 | `senna_kitchen` | III | Senna cooking in Lower Civara | 1:45 | yes |
| 24 | `cohort_battle` | III | Barge, case and seal operations | 2:30 | yes |
| 25 | `cohort_four` | III | Coralie Fenn's team | 2:45 | yes |
| 26 | `grand_exhibition` | IV | Crown Arena, stands and tunnels | 2:15 | yes |
| 27 | `exhibition_battle` | IV | Exhibition bouts and Rin's rematch | 2:30 | yes |
| 28 | `your_highness` | IV | The delegation bows to Rin | 0:45 | no |
| 29 | `lucien_voss` | IV | Lucien, five rounds | 2:45 | yes |
| 30 | `undercroft` | V | Going down | 2:15 | yes |
| 31 | `evacuation` | V | Getting people out | 2:30 | yes |
| 32 | `nameless_manifestation` | V | Nameless Riven, phase one | 2:00 | yes |
| 33 | `nameless_fracture` | V | Phase two, the floor goes | 2:00 | yes |
| 34 | `nameless_containment` | V | Phase three | 2:30 | yes |
| 35 | `the_stove` | V | Senna | 1:15 | no |
| 36 | `the_notice` | After | The names, the embankment, Greymere's inn | 2:15 | yes |
| 37 | `ceremony` | After | Fifty-two people in a half-empty hall | 1:30 | no |
| 38 | `veiled_accord_ending` | After | The road, and the credits | 3:00 | no |

**15. `the_crossing`**
> Travelling theme across a wide flooded marsh in a fantasy RPG. Low whistle and fiddle carry a wandering folk melody over soft hand drum, plucked bouzouki and airy strings. Mist, reeds, long horizons, good company. Hopeful with a chill under it. 92 BPM, A dorian, instrumental, seamless loop.

**16. `last_light`**
> Tense dusk version of a marsh travelling theme. The same low whistle, now breathy and alone, over a ticking frame drum that slowly tightens, bowed bass drone, cold high strings and distant bird-like glissandi. The light is going and there is a long way left. 92 BPM, A minor, instrumental, seamless loop.

**17. `marsh_battle`**
> Folk-orchestral battle music in a drowned marsh at night, protecting a single lamp. Urgent bodhran and taiko, sawing fiddle ostinato, stabbing low strings, a fragile bell figure that keeps surviving the noise. Scrappy and determined. 134 BPM, A minor, instrumental, seamless loop.

**18. `waymarker_boss`**
> Boss battle against an ancient roadside shrine that only moves in the dark. Sudden silences, wooden clappers, scraping stone percussion, a slow heavy taiko step, male throat singing, then bursts of full orchestra with a pleading fiddle when the light returns. Folk horror, playful and frightening. 126 BPM, F sharp minor, instrumental, seamless loop.

**19. `institute`**
> Clean, curious laboratory theme for a magical research institute. Marimba and celesta in interlocking patterns, glass harmonica, soft clarinet, muted strings, precise and beautiful, with one repeated note that does not belong. Bright rooms, closed doors. 100 BPM, E lydian, instrumental, seamless loop.

**20. `sixth_room`**
> Puzzle-like boss theme for an examination machine that copies its opponent. Every phrase by solo violin is echoed a bar later by cold mechanical harpsichord and pizzicato strings, clockwork percussion, the echo growing quicker and closer until both play together. Clever, dizzying, relentless. 144 BPM, B minor, instrumental, seamless loop.

**21. `battlefield_memory`**
> Cinematic cue: a memory of a battlefield centuries old that belongs to someone else. Wind, a far war horn, a held wordless choir note, very slow cello. The choir note slides down one semitone and everything beneath it changes. A heartbeat, a rush upward, then cut to nothing. Vast, grieving, familiar. 56 BPM, D minor, fifty seconds.

**22. `campfire`**
> Warm campfire theme for four young rivals becoming friends. Fingerpicked acoustic guitar, soft concertina, a violin that starts stiff and formal and slowly relaxes, low hum of cello, no drums. Funny, tender, late. 76 BPM, D major, instrumental, seamless loop.

**23. `senna_kitchen`**
> Cosy kitchen waltz. Accordion and lute carry a simple generous tune, plucked bass, wooden-spoon percussion, a clarinet answering like a joke. Steam, onions, someone telling you to sit down and eat. Unhurried and full of love. 3/4 time, 96 BPM, C major, instrumental, seamless loop.

**24. `cohort_battle`**
> Team battle theme, four fighters learning to trust each other. Driving strings and drums, with four lead voices, violin, horn, clarinet and low brass, interrupting one another at first and locking into one big shared melody by the end. Exciting, warm, triumphant. 142 BPM, G minor to G major, instrumental, seamless loop.

**25. `cohort_four`**
> Polished show-stopping boss theme for a famous, perfectly drilled team. Glittering brass, castanets and flamenco-style strings, synchronised hits, confident swagger, applause-worthy flourishes, and a sharp fast bridge when they stop smiling. 148 BPM, C sharp minor, instrumental, seamless loop.

**26. `grand_exhibition`**
> Huge arena theme for a festival with forty thousand spectators. Massed trumpets with a five-note fanfare, crowd-like choir on open vowels, big drums, swaggering strings, a thrilling march that feels like walking out into sunlight. 120 BPM, F major, instrumental, seamless loop.

**27. `exhibition_battle`**
> Crowd-pleasing duel music in a sunlit arena. Fast festival rhythms with tambourine and big drums, leaping brass, fiddle runs, playful call and response between orchestra and choir. Fighting for the joy of it. 156 BPM, F major, instrumental, seamless loop.

**28. `your_highness`**
> Cinematic cue: forty thousand people fall silent. A festive fanfare breaks off mid-phrase, one long high string note, a single slow royal drum, then a solo violin plays a lonely noble melody over low brass that sounds like a door closing. 60 BPM, E minor, forty-five seconds.

**29. `lucien_voss`**
> Refined, unsettling boss theme for a charming man who is not trying. A slow seductive waltz for solo piano and cello, smiling, over a hidden fast pulse of low strings. It lunges into violent full-orchestra bursts without warning and returns to the waltz as if nothing happened. 3/4 time, 132 BPM, G sharp minor, instrumental, seamless loop.

**30. `undercroft`**
> Descending dread under a great city. Dripping echoes, a low iron hum, bowed metal, slow footstep-like bass, and one held choir note that slides down a semitone now and then. Patient, enormous, very sad. No drums. 58 BPM, D minor, instrumental, seamless loop.

**31. `evacuation`**
> Urgent rescue music, saving people instead of winning. Relentless eighth-note strings and pounding drums, alarm bells in the harmony, a brave horn melody that keeps being interrupted and keeps returning, wordless choir pushing upward. Desperate, breathless, unselfish. 150 BPM, D minor, instrumental, seamless loop.

**32. `nameless_manifestation`**
> First phase of a tragic final boss that recognises the hero. A heavy pattern of three blows and a rest, over and over, played by taiko, low brass and piano. Above it one held choir note sliding down a semitone, and a broken music box. Inexorable, not angry. 108 BPM, D minor, instrumental, seamless loop.

**33. `nameless_fracture`**
> Second phase of a tragic final boss as the floor collapses. The three-blow pattern breaks into uneven 7/8, strings tumble downward, choir in overlapping cries, glassy distortion, frantic low piano, sudden drops into emptiness. Chaos with grief in the middle of it. 140 BPM, D minor, instrumental, seamless loop.

**34. `nameless_containment`**
> Final phase of a tragic final boss, many people holding one thing together. The held choir note becomes a full anthem: massive orchestra, organ, war drums, solo violin and solo horn finally in harmony, hope and heartbreak at once, the semitone fall still inside every phrase. 146 BPM, D minor to D major, instrumental, seamless loop.

**35. `the_stove`**
> Almost nothing. A solo accordion, far away, plays the first half of a kitchen waltz very slowly and does not finish it. A little room tone, one low piano note, long silences. No strings, no choir, no swell. Restrained grief. 3/4 time, 50 BPM, C major, seventy-five seconds.

**36. `the_notice`**
> Quiet morning after a disaster. Felt piano and solo viola, a soft low string pad, wide pauses, a melody that keeps starting again. Dignified, numb, gentle. No percussion. 60 BPM, A minor, instrumental, seamless loop.

**37. `ceremony`**
> A grand festival fanfare played by too few people in a half-empty hall. One trumpet, one harpsichord, a small string group, honest and slightly out of breath, room echo where the crowd should be. It almost becomes triumphant and chooses not to. 88 BPM, F major, ninety seconds.

**38. `veiled_accord_ending`**
> Ending theme and credits for the second chapter of a fantasy RPG. A solo acoustic guitar walks along a road, a violin joins as a friend, the orchestra grows slowly with a warm choir, a brief shadow of a sliding semitone passes through and is left behind. Grieving, free, going on anyway. 80 BPM, D major, three minutes.
