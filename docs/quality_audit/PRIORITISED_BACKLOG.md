# Prioritised backlog

P0 blocks release, P1 should land before Chapter Two, P2 should land before
release, P3 is worthwhile. **There are no open P0 items.** Complexity: S is
hours, M is days, L is a week or more of ordinary development.

**Needs your decision** marks a redesign. None of those has been started.

## P1

### 1. The Protect Joey trap. *Needs your decision*
- **Evidence:** won 88% at full health in simulation (60 fights); lost on the first try in 8 of 8 runs on the final build. The Drowned Gallery pair before it left Kai with 0 to 46 HP of about 102. The Riven Anchor straight after cost another 1 to 6 losses in seven runs, and 12 in the eighth, which was stopped there. Potions had run out. Resting at the stair shrine is possible, so it is not a dead end, but nothing suggests it.
- **Player impact:** the emotional peak becomes a retry loop, and retrying restores the same low HP.
- **Files:** `game/world/locations.json`, `game/data/dialogue/chapter_one.json`; `gallery_almyra_freed` already restores the party, but before the fight that hurts.
- **Solution:** let Almyra tend the party after the Gallery pair. One line of dialogue and the existing recovery. The alternative, a weaker pair, loses a good fight.
- **Complexity:** S. **Depends on:** nothing.
- **Done when:** steady runs win Protect Joey first time in at least 4 of 6 classes, and no class loses the Anchor more than twice.

### 2. Boss and ally defeats that do not read
- **Evidence:** register A1 to A4.
- **Player impact:** the largest fights end without a finish.
- **Solution:** PixelLab defeat clips as candidates, chosen by you.
- **Complexity:** M. **Depends on:** the PixelLab connection and your approval of the cost.
- **Done when:** each defeat reads correctly from its last frame alone.

### 3. Early fights are solved by Strike. *Needs your decision*
- **Evidence:** the best line of play used Strike for every move in several Unbonded fights.
- **Player impact:** the first ten minutes teach that choices do not matter.
- **Solution:** one readable heavy attack in the spar that Brace clearly beats, before Rowan. No change to classes or elements.
- **Files:** `data/encounters.yaml`, `data/moves.yaml`. **Complexity:** S to M.
- **Done when:** the best line in the spar and Rowan uses at least two different actions.

### 4. Civara does not match its description. *Needs your decision*
- **Evidence:** `story_civara.png` against "six storeys high, with people in every window".
- **Player impact:** the chapter ends on its emptiest place.
- **Solution:** a tall painted facade behind the forecourt, and people. Rewriting the line is the cheap alternative.
- **Complexity:** M. **Depends on:** art A14.
- **Done when:** the arrival shot supports the line without the text.

### 5. The Clerk's painting and Tamsin's sprite
- **Evidence:** `story_classification`; Tamsin beside the fountain in `talk_tamsin`, where the small figure is still Gell.
- **Player impact:** the Clerk is the one thumbnail left in a story scene, and it is the class ceremony. Tamsin is two different people at once.
- **Files:** `tools/build_story_figures.py`, `game/assets/overworld/authored.json`.
- **Solution:** prompts and sizes are in `docs/UI_ART_REQUESTS.md`.
- **Complexity:** S once the art arrives. **Depends on:** art A11, A17.
- **Done when:** no speaker in a story scene uses a thumbnail and Tamsin matches herself.

### 6. Five first-time players
- **Evidence:** nothing in this audit measures confusion, fun or audio.
- **Solution:** watch five people play without help, one on a controller, with sound.
- **Complexity:** S. **Done when:** notes exist for each and the P1 list is reordered from them.

## P2

| # | Item | Evidence | Solution | Files | Size | Done when |
| --- | --- | --- | --- | --- | --- | --- |
| 7 | Aftermath and goats are told, not shown. *Needs your decision* | `story_aftermath` | Scorched stone and broken stalls after the Choir; use the existing goat game at the story beat | `locations.json`, `chapter_one.json` | M | Both can be seen with the text hidden |
| 8 | Rooms look alike and furniture floats | B1, B2 | Ground furniture, then give each home one own feature | `painted_interior.gd`, `locations.json` | M | Each room can be named from a screenshot |
| 9 | Weak attacks, no victory pose | A5 to A7, A9 | PixelLab candidates | cast sheets | M | Shield keeps its shape; party celebrates |
| 10 | Grass repeats in rectangles and grids | B3 | Broken edges, varied tufts | painted terrain | M | No straight grass edge over two tiles |
| 11 | Every Riven enemy has the same entrance line | `locations.json` | Three lines, one per kind | `locations.json` | S | No line repeats |
| 12 | Gallery runs two long fights back to back. *Needs your decision* | 13 and 11 rounds | Shorter second wave | `data/encounters.yaml` | S | Pair ends in 8 rounds or fewer |
| 13 | New Court background | your request | Prompt is ready | `hollow_court.png` | S | Fitted behind the current lights |
| 14 | Documents contradict the game | spec: no levels, 49 minutes | Update the spec | `VERTICAL_SLICE_SPEC.md` | S | No contradictions |
| 15 | Web build untested | no run | Play one chapter in a browser | export | S | Completes without errors |

## P3

| # | Item | Files | Size |
| --- | --- | --- | --- |
| 16 | Unused older pause menu | `world_hud.gd` | S |
| 17 | *Gell's Delivery* never says to lift the crate first; Joey's practice crates stand on a walkable tile | `data/quests.yaml`, `locations.json` | S |
| 18 | Tree colours differ by area | `locations.json` | S |
| 19 | Husk overlaps the stairs | `locations.json` | S |
| 20 | Unsettled Kai wins 22% against the optional Rejected even with supplies, other classes 58 to 100% | `data/encounters.yaml` | S |
| 21 | Six Civara extras share villagers' sprites (A16) | `locations.json` | M |
| 22 | First load of Greymere takes 1.5 s | preload | S |

## Quick wins (safe, no decision needed)

11, 14, 16, 17 and 19. Together they are one short session.

## Substantial redesigns (decision first)

1, 3, 4, 7 and 12.
