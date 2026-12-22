# Playtest report

Every run here is an input driver playing the real game at a set skill level.
It reads at a normal pace, walks to the marker, chooses its own moves and
retries when it loses. **No person has playtested this build.**

## Current build, with Almyra's healing: ten attempts, all finished

| Class | Skill | Minutes | Protect Joey losses | Anchor losses | Other losses |
| --- | --- | --- | --- | --- | --- |
| Warrior | steady | 30.5 | 0 | 5 | Gallery pair 2 |
| Guardian | steady | 29.4 | 0 | 1 | Gallery pair 1 |
| Mage | steady | 26.4 | 0 | 1 | Assessment 2 |
| Neutral | steady | 25.6 | 0 | 1 | |
| Sorcerer | steady | 30.4 | 0 | 8 | Assessment 2 |
| Assassin | steady | 28.7 | 1 | 3 | Assessment 1 |
| Warrior | novice | 28.7 | 0 | 4 | Stair pair 4 |
| Neutral | novice | 29.9 | 0 | 6 | Stair pair 4 |
| Sorcerer | novice | 30.9 | 1 | 5 | Rowan 1, stair pair 1, assessment 2 |
| Assassin | novice | 32.7 | 0 | 4 | Stair pair 3, Choir 1 |

*Protect Joey* is won first time in 8 of 10 runs; before the healing it was 0
of 8. The Anchor is still lost at least once in all ten. In the steady runs Kai
came out of Joey's fight with 29 to 53 of 102 HP and no potions, and the Anchor
follows at once. The driver then walks back to the stair shrine, rests, and
wins or gets close.

## Before the healing, eight attempts

| Class | Skill | Side quests | Minutes | Level | Protect Joey losses | Anchor losses | Other losses |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Warrior | steady | no | 28.0 | 5 | 2 | 4 | |
| Sorcerer | steady | yes | 37.2 | 7 | 2 | 1 | Rowan 1, wager 2, assessment 2 |
| Assassin | novice | no | 28.7 | 5 | 1 | 4 | Rowan 1 |
| Neutral | novice | no | 28.5 | 5 | 1 | 3 | Rowan 1 |
| Neutral | novice | no | 32.2 | 5 | 1 | 4 | Rowan 2, stair pair 4 |
| Sorcerer | novice | no | 28.7 | 5 | 1 | 6 | |
| Warrior | novice | no | 28.4 | 5 | 1 | 4 | |
| Neutral | novice | no | **stopped at 25.3** | 3 | 1 | **12** | Husk 1, stair pair 4 |

The driver gives up after 12 losses to one fight. In the last run it had
rested in between and still lost with the Anchor nearly broken, using novice
play. A person could get past it. Many would put the game down first.

## Baseline for comparison

Complete runs took 27.5 to 43.1 minutes depending on skill, resting and side
quests. With no quest pinned, the HUD gave no objective and the driver could
not finish. Part of that was the driver relying on the marker, so treat it as
evidence of missing guidance and not proof that a player would be stuck.

## Pace

In the final warrior run, 41% of the time went on reading, 32% on choosing
moves, 12% on watching attacks, 9% on cinematics and 5% on walking.
Exploration is thin by comparison.

## Difficulty by simulation

60 fights each at full health, so expect about 12 points of error. "Best" plays
well, "simple" picks the biggest number, "random" presses anything.

| Fight | Best | Simple | Random |
| --- | --- | --- | --- |
| Danfor spar | 100 | 100 | 93 |
| Rowan | 87 | 87 | 65 |
| Challenger | 90 | 90 | 55 |
| Roadside pair | 77 | 72 | 37 |
| Old Greymaw (optional) | 57 | 8 | 0 |
| Gallery Husk | 75 | 75 | 8 |
| Gallery pair | 83 | 82 | 5 |
| Protect Joey | 88 | 88 | 75 |
| Riven Anchor | 88 | 55 | 25 |
| Sealed Choir | 92 to 100 | 92 to 100 | 45 to 92 |

Assessment by class (best): Warrior 100, Neutral 92, Mage 73, Guardian 72,
Sorcerer 72, Assassin 65. The Rejected with supplies: Warrior and Mage 100,
Assassin 98, Neutral 92, Sorcerer 82, Guardian 58, Unsettled 22; without
supplies nobody passes 25.

## Stress

- 146 quit-and-continue cycles: no lost progress.
- Mashing buttons: finished in 21.2 minutes.
- Random input, 3 runs: two finished; the third wandered into the debug menu.
- Three window sizes: text crisp, seams found and fixed.
- Controller: every action is bound. Nobody has held one.
