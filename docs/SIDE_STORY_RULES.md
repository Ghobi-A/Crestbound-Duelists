# Side stories that feel like the main one

What the research (December 2026) says, and the rules Crestbound takes from
it. The worked example is *The Other End* (`side_other_end` in
`data/quests.yaml`, conversations in `game/data/dialogue/side_quests.json`,
placement in `tools/greymere_story_world.py`, `_add_other_end`).

## What we looked at

| Source | What works | What players complained about |
|---|---|---|
| **GTA 6** ([Gfinity](https://www.gfinityesports.com/article/gta-6-sets-a-new-standard-for-open-world-side-content), [Kotaku](https://kotaku.com/grand-theft-auto-6-the-kotaku-review-2000757842), [SVG](https://www.svg.com/2346587/gta-6-random-encounters-explained/)) | Side content starts in the world: a shout, a noise, somebody at the roadside, often with no icon. A minor character asks for help, comes back several times, the job escalates to a set piece, turns, and asks for a choice. | Too many markers; the same steal-and-deliver job again; a late chapter that loses its pace. |
| **The Witcher 3 / Cyberpunk 2077** ([Game Developer](https://www.gamedeveloper.com/marketing/10-key-takeaways-from-the-quest-design-of-cyberpunk-2077-and-the-witcher-3)) | Hold information back so the player wants it. Small human gestures. Real dilemmas with a visible, later consequence. Minor characters return. | — |
| **Chrono Trigger** ([Game Developer](https://gamedeveloper.com/design/-i-chrono-trigger-i-s-design-secrets)) | Side quests are character arcs tied to the plot, and leave you stronger for the last boss. | — |
| **Suikoden II** ([Game8](https://game8.co/games/Suikoden-2/archives/497281)) | People you help visibly gather round you and do something useful. | — |
| **Chained Echoes / Octopath Traveler** ([Windows Central](https://www.windowscentral.com/gaming/chained-echoes-succeeded-where-octopath-traveler-failed)) | Clear guidance once a quest is taken. | Unmarked, obscure side quests; banter you can miss for good. |
| **Yakuza** ([PC Gamer](https://www.pcgamer.com/games/rpg/like-a-dragon-series-director-sums-up-why-sidequests-are-essential-to-a-great-rpg-with-a-single-metaphor-a-good-main-dish-alone-will-not-earn-you-a-michelin-star)) | Side stories balance the main story's mood. Fewer, better. | — |

## The rules

1. **It finds the player.** It starts in the world, on the way to somewhere
   else: a shout across the square (`barks`), not a board or a marker.
2. **It is about one person**, preferably somebody already met. They want
   something, and they are a bit ashamed of it.
3. **It shares its cause with the main story.** The fence that is the main
   plot's news that day is the side story's deadline.
4. **It escalates and it turns.** Ask, go, fight, and then something that is
   not a fight. No fetching, and no walking the same road twice: the giver
   knows a shorter way.
5. **One choice, about a person, with no right answer shown.** One answer
   pays now, the other pays later, and both are seen in the world.
6. **It pays off inside the main story.** Everyone Kai has helped is on the
   rope when he goes down for Joey, and sends something down after him.
7. **It is allowed to be missed, never to break.** Somebody warns the player
   before the door closes (Danfor); the journal lets go of what has lapsed
   (`lapses`); and what happened without Kai is shown, not scolded.
8. **Once it is taken, it is guided** (`guides`), and the HUD goes back to
   the story by itself when the errand is over.
9. **The town talks about it** (`_add_talk`): one caption each, in passing.
10. **It is short, and it changes the tone.** Chapter One has one of these.
    A second needs a better idea, not a second marker.

## The Other End, against the rules

| Beat | Stage | What happens |
|---|---|---|
| The shout | cordon | Wick, the smaller goat rustler, is in the square with his hat in his hands. Hobb has met "a man in good boots" who wants the ridge open before the fence goes up. |
| The hollow | cordon | By the quarry track, with Wick beside Kai. A hired sword, a hex-cutter, and rock that hums louder than it did. |
| The ledge | cordon | She stops cutting. The rock doesn't. Hold the rope, or go down it. |
| The choice | cordon | Hobb tells Danfor everything, or Hobb walks. |
| The rope | incident | Wick takes the end when Kai goes after Joey (*The Other End*: once per battle, a finishing blow leaves Kai on 1 HP). So does everybody else Kai has helped. A basket follows. |
| After | aftermath | Danfor writes Wick into the town book under "holds things". |
| Later | festival | If Hobb walked, he is in the Forum selling bitten maps, and pays what he owes. If he stayed, Almyra has his statement. |
| If nobody came | aftermath | Wick by the pond, with his arm in a sling. |

New to canon, and provisional: Wick, Hobb, and a buyer in good boots whose
name nobody learned. He knew the day the fence was going up. Who he works
for is deliberately open (`docs/rework/CHAPTER_ONE_PROVISIONAL_CANON.md`).
