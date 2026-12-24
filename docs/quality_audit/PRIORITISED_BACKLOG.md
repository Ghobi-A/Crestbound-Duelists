# Prioritised backlog

P0 blocks release, P1 should land before Chapter Two, P2 should land before
release, P3 is worthwhile. **There are no open P0 items.** Complexity: S is
hours, M is days, L is a week or more of ordinary development.

**Needs your decision** marks a redesign.

## Status, 24 December 2026

You approved every redesign. The entries below keep their original wording as
the record of what was found.

| # | State | Note |
| --- | --- | --- |
| 1 | Done | Almyra tends the party before the Anchor. Losses fell from 1 to 8 a run to 0 to 2 |
| 2, 9 | Done | New defeats, recoils, attacks and a victory pose |
| 3 | Done | Danfor calls his heavy blow; Brace beats it |
| 4 | Done | A street front three rows deep, people, and a line that matches ("four storeys") |
| 5 | Done | Tamsin and the Clerk have their own figures |
| 7 | Done | The round-up is played |
| 8 | Partly | A reception desk and the Trial's pieces were drawn; Greymere's homes still share furniture |
| 12 | Done | The second wave ends in 8 rounds or fewer |
| 14, 16, 17 | Done | |
| 21 | Partly | Clerk, Provisioner, Registrar and Assessor have figures; festival visitors are recoloured townspeople |
| 6 | Yours | Five first-time players |
| 13 | Done | The Court's first two floors and their battlefields were redrawn |
| 15, 18, 20, 22 | Open | |

**Found and fixed, 23 December:** with Bonded Entities switched off, the mage's
assessor in Civara had become a wall (20 losses in 7 automated runs, up to ten in a
row). The mage, sorcerer and assassin assessors were made weaker. If Entities come back, look at these three again.

**Changed, 24 December:** the owner found every fight but the Rejected easy. Harder
now: the Squire, Danfor, Old Greymaw, both stair fights, the second Gallery wave,
protecting Joey, the Anchor, the Choir, Joey's rematch, five of the six assessors and
the seep. Over twelve matched automated
runs of both chapters, careful play lost 21 fights (17 before) and careless play 40 (25
before). Careful play should win each fight 70 to 100% of the time from full health.

**New finding, not changed:** *two Riven Wisps on the stair* beats novice play
four times running in about half the automated runs. Retry starts with the same
worn-out health, so a tired player stays tired. A partial heal on Retry, or a
rest beside that fight, would fix it.

## P1

### 1. The Riven Anchor inherits the trap. *Needs your decision*
- **Done:** you approved healing before *Protect Joey*. Almyra now tends the party after the Gallery pair, and 5 of 6 classes win that fight first time (it was 0 of 8 runs).
- **Evidence:** the wear moved one fight on. Kai leaves Joey's fight with 29 to 53 of 102 HP and no potions, and the Anchor starts at once. All 6 steady runs lost it the first time: 1, 1, 1, 3, 5 and 8 losses.
- **Player impact:** a retry loop just before the finale. Walking back to the stair shrine fixes it, but nothing suggests it.
- **Solution:** the same rest once Joey is safe, before the Anchor. One line and the existing recovery.
- **Files:** `tools/hollow_court_world.py`, `game/data/dialogue/chapter_one.json`. **Complexity:** S.
- **Done when:** no class loses the Anchor more than twice.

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

### 5. Walking sprites for Tamsin and the Clerk
- **Done:** the Clerk has a painting, so nobody in a story scene speaks from a thumbnail.
- **Evidence:** `talk_tamsin` and `talk_clerk`: the small figure is still Gell for one and Senna for the other.
- **Player impact:** both are two different people at once.
- **Files:** `game/assets/overworld/authored.json`. Sizes are in `docs/UI_ART_REQUESTS.md`.
- **Complexity:** S once the art arrives. **Depends on:** PixelLab, art A11 and A17.
- **Done when:** each matches their painting.

### 6. Five first-time players
- **Evidence:** nothing in this audit measures confusion, fun or audio.
- **Solution:** watch five people play without help, one on a controller, with sound.
- **Complexity:** S. **Done when:** notes exist for each and the P1 list is reordered from them.

## P2

| # | Item | Evidence | Solution | Files | Size | Done when |
| --- | --- | --- | --- | --- | --- | --- |
| 7 | Goats are told, not shown. *Needs your decision* | The square now has fallen stone after the Choir | Use the existing goat game at the story beat | `locations.json`, `chapter_one.json` | M | Both can be seen with the text hidden |
| 8 | Homes share nine pieces of furniture | Layouts are done: kitchens, bedrooms behind a partition, a stockroom, a bar | New pieces, listed in `UI_ART_REQUESTS.md` section 6 | `environment.json` | M | Each room can be named from a screenshot |
| 9 | Weak attacks, no victory pose | A5 to A7, A9 | PixelLab candidates | cast sheets | M | Shield keeps its shape; party celebrates |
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
| 20 | Unsettled Kai wins 22% against the optional Rejected even with supplies, other classes 58 to 100% | `data/encounters.yaml` | S |
| 21 | Six Civara extras share villagers' sprites (A16) | `locations.json` | M |
| 22 | First load of Greymere takes 1.5 s | preload | S |

## Quick wins (safe, no decision needed)

14, 16 and 17. Together they are one short session.

## Substantial redesigns (decision first)

1, 3, 4, 7 and 12.

## Closed since the first version

Healing before *Protect Joey*; the Clerk's painting; grass, cobble, floor and
wall textures (10); a line of its own for each Riven entrance (11); the Husk
over the stairs (19); home layouts (most of 8); damage in the square (part of 7).
