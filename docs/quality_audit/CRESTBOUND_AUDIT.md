# Crestbound: Chapter One quality audit

22 December 2026. Branch `audit/chapter-one-quality`, commits `2d79366`
(baseline) onward. Nothing is pushed.

**Verdict.** Chapter One is complete, stable, and holds together from title to
ending. Its story and class design are ahead of its presentation. This pass
closed most of the interface gap and the largest guidance gap. What still
separates it from a commercial release is more varied environment art, a handful of weak
battle animations, and one difficulty trap in the Hollow Court.

Scores are in [QUALITY_SCORECARD.md](QUALITY_SCORECARD.md), work left in
[PRIORITISED_BACKLOG.md](PRIORITISED_BACKLOG.md), and the go/no-go for the
next chapter in [CHAPTER_TWO_READINESS.md](CHAPTER_TWO_READINESS.md).

## How it was judged

- Complete runs of the chapter by an input driver that plays the real game:
  it walks, talks, chooses, fights and retries, with no forced wins. All six
  classes, three skill levels, with and without side quests.
- Frame-by-frame review of rendered footage and of 77 fixed screens, before
  and after.
- 60 simulated fights per encounter with three styles of play.
- Profiling, node-leak laps, and 146 quit-and-continue cycles.

**What this cannot tell you.** No person outside the project played it. I
cannot hear, so the audio score covers coverage and wiring only, not the mix.
Controller bindings were checked, not controller feel.

## What was wrong, and what changed

| Area | Found | Now |
| --- | --- | --- |
| Guidance | With no quest pinned the HUD showed no objective, and the quests between story beats went quiet | The story is followed by default, with a marker for each next step |
| Interface | Several panel styles, small text that blurred when scaled, clipped tags, overlapping status cards | One obsidian-and-gilt system across HUD, menus, title, results and setup |
| Pause menu | A full-screen list | Opens over the live world with quest, map and party health; the Party page is a full character spread |
| Conversations | Enlarged battle sprites in 25 staged scenes, thumbnails everywhere else | Detailed paintings for 25 figures, in everyday talk as well |
| Results | Small panel over the battlefield | Full-frame victory and defeat, rewards on a rail |
| Retries | A lost fight reloads the HP you entered with, without saying so | The defeat screen says so before you choose |
| Ground and rooms | Ghosted stones, smeared grass, furniture scattered in one big hall | Clean textures, moss only beside grass, homes with kitchens and bedrooms |
| Battle idles | Flashes and ghosted legs in idle loops | Cleaned |
| Mood | Same light all day, Court in village colours | Light follows the story's hours; the Court is cold |
| Stability | One node left behind by each visit to a dry Court room | Fixed, with a check proven to fail on the old code |
| Scaling | Visible seams in fades at 1600x900 | One gradient quad per fade |

## Findings by discipline

**Combat.** Six classes play differently and all finish the chapter. Two
problems. The party arrived at *Protect Joey* worn out by the Drowned Gallery
and lost it first time in all 8 early runs. Almyra now tends them first, and 5
of 6 classes win it on the first try. The Riven Anchor, straight after, still
starts with Kai at a third to a half of his health, and all 6 steady runs lost
it at least once. And while Kai is Unbonded, the best move is nearly always
Strike, so the early fights ask for few choices.

**World.** The ground used to show its joins: ghosted stones, smeared grass,
floorboards like brick. Those textures are rebuilt, moss keeps to the edges of
the grass, and each home now has a kitchen, a table and a separate bedroom.
What is left needs new art: homes share nine pieces of furniture, the Hollow
Court reuses the town fountain, and Civara, described as six storeys high with
people in every window, is an empty forecourt.

**Narrative.** The strongest part. Voices are distinct, the lore is
restrained, and Joey's thread pays off. Weak spots: the goat round-up is only
described, and the damage after the Choir is only a little fallen stone.

**Animation.** Attacks mostly read. Several defeats do not: Greymaw bows, the
Rejected and the Husk barely fall, Hale lifts a foot. No one has a victory pose.

**Technical.** Well inside budget: see
[PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md).

## Where documents and game disagree

- `VERTICAL_SLICE_SPEC.md` says "No XP and no levels". The game has both, up
  to level 7 in the chapter.
- The same document plans 49 minutes for the critical path. Runs took 27 to 34.
- *Gell's Delivery* tracks one step, "Carry the lamp oil to the inn", but the
  crate must first be lifted inside the shop, which nothing says.
- `world_hud.gd` still contains an older pause menu that nothing opens.
- An unpushed branch, `warrior-modular-v2` (`2caf02a`), diverges from this
  work and is in neither line. Decide whether to keep it.

## Kept out of scope

Awakened animations and astral loot have their own PixelLab workflow. Their
requirements and dependencies are listed in
[ASSET_IMPROVEMENT_REGISTER.md](ASSET_IMPROVEMENT_REGISTER.md) and nothing was
produced for them.
