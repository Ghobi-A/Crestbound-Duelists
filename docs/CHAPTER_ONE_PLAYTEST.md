# The road to the Sealed Choir

**Chapter One gameplay review  /  Crestbound Duelists  /  14 December 2026**

The best moment in this run came after Kai fell. Almyra held on for two more Braces, then Hale faced the Choir alone. On his last command he had 6 HP and the Choir had 3. He cast Flame. Preserve that possibility when tuning the chapter.

**Recommendation.** Keep the current locations and battle system. The next milestone is a new player who can find the Court unaided, recognise a dangerous turn, and explain why they won. The village loses direction between quests, and three long fights demand similar decisions before the chapter's best encounter. Fix those pressure points before adding equipment visuals or another region.

## What was played

Godot 4.7 on Windows, base 6393015, rendered at 1280 × 720 after forcing the configured window size. New Game through the ending with Crimson / Warrior, including a save and Continue during the village. The final save recorded complete, level 5, 196 XP, Warrior and the Road Charm. The game used an audit-only save path. New Game reset the story after menu capture fixtures.

This was an instrumented run. I directed routes, choices, retries and inspection through a local input driver. It walked tiles with collision checks, set facing for interactions, advanced dialogue, selected choices and issued combat commands. It used actual battle outcomes, with no forced wins or stat edits on the story route. I switched from repeated basics to a damage estimate heuristic after losing to Rowan. It used potions at low HP and Braced against pending attacks. There were repeated automatic retries at the Anchor. A stretch of recovery movement during a capture pause is absent from the reel. The paired battle clips are separate, same-seed sparring replays. All footage is silent. I did not judge the mix or controller feel by ear or hand.

**Timing method.** Game seconds below are differences between logged process frames divided by 30, including accelerated dialogue confirmation where applicable. Combat starts at first command and ends at result. Real execution ran faster than playback. Pauses for inspection, a restart, retries and rapid inputs make a single human completion time misleading. The 119-second highlights reel samples every fourth game frame at 15 fps, about double speed, with cuts. The 16-second comparisons use every frame at 30 fps.

## Route and pacing

| Beat | Recorded observation | Design judgement and next step |
|---|---|---|
| Title → The Last Accord → Kai’s house | 100.7 s from opening scene to wake-up. The note was readable before leaving. | Let the first watch breathe. Make the existing hold-to-skip gesture easy to find on replay. |
| Square → Joey → Danfor | 10 rounds, 16.5 s with Strike and rapid confirmation. The goat story flag advanced through dialogue. | The safest lesson can be cleared by repetition. Give one readable cue to compare Brace and Strike before the first heavy hit. |
| Gell → Lena → Silas → Ferris | The day quest finished before the inspection started. The south road was open, with no pinned goal in the run. | The missing handoff looks like a dead end. A new field and map hint points to Rowan after Silas. |
| South road → Rowan → town | A basic-only attempt lost. On Continue, the ledger near the first sign and a four-round Rowan win took the route forward. That win took 8.8 s. Returning the ledger earned a Road Charm. | Keep the optional loop. Hint at the sign through Ferris and let the player decide whether to detour. An alternate three-trainer trigger also exists. |
| Inspection → cordon | The first visit left the arch empty. Re-entering from Silas’s study made Danfor appear. | Fixed in place. The new marker leads to the guard. Choosing to wait can expose the descent without another town load. |
| Collapsed Stair | Single Wisp 7.7 s, pair 8.3 s. The run inspected the lantern, stone, basin and supply pack. | The short fights and breaks work. Give the second group a distinct opening decision before raising durability. |
| Drowned Gallery | Husk 13 rounds / 45.1 s, pair 11 rounds / 41.1 s. Almyra joined the action. | The pair follows a long rescue with another sustained fight. Prototype a shorter second wave or a different first target. |
| Protect Joey → Anchor | Joey won on retry, 16.8 s on the winning attempt. The Anchor began at 5/106 HP with no potion. Repeated retries restored 5 HP. After recovery at 106 HP, the winning attempt took 9.9 s. | Attrition matters, but the recovery consequence must be legible. Make retreat explicit and let the player retain the challenge. |
| Bond → six patterns → Choir | The six-way choice occurred before the boss. 18 rounds / 73.9 s. Almyra and Hale Awakened. Kai fell before the finish. | This battle earns more time than the Gallery. Keep the ensemble payoff and strengthen the lead-in to the release turn. |
| Aftermath → Civara → assessment → ending | Explored the custody questions and took the normal route. Warrior assessment 7 rounds / 14.1 s. Ending to demo screen 26.2 s. | The assessment works best as a short demonstration after the climax. Avoid a second endurance boss. |

Optional coverage has limits. Ferris was completed in the story. Delivery pickup, side quests, Greymaw persistence and the Rejected were checked through targeted fixtures or integration tests. I did not defeat every optional opponent in the playthrough. No secret is marked by the new guidance.

## Changes on the branch

- Greymere now rebuilds residents, trainer positions and collision occupancy on a stage change after dialogue. Conditional interactions refresh even when the stage stays the same. A rendered replay at the arch opened danfor_cordon without leaving town.
- The delivery marker now leads to the crate at (4, 10), then Senna at the inn (12, 4). HUD and map guidance cover the gap after Silas and the cordon. A pinned active quest takes precedence.
- Combat prompts follow command, item, target and plan screens and clear in resolution. Backing out of a target keeps the inspected move or item selected. The first actor no longer sees a Back command that does nothing.
- Retry explains that HP and items reset to their pre-fight values. The second option names the actual destination or recovery action. No healing, rewards or enemy values changed.
- Formation avoids a blank class lookup for Unbound Kai. The chamber floor uses non-crossing diamond vertices to address the triangulation errors seen during the run. Recheck the inlay in a full rendered chamber pass.

## Combat experiment

**Each cell is wins out of 100.** The last column gives average rounds under damage-first. Seeds 1000–1099 were reset for each policy in Godot’s resolver. Unbound used the fresh kit against Rowan. Each class used its own assessment at 156 XP, the run’s pre-assessment total. The Assessor build varies by class. These numbers measure encounter and policy combinations, not intrinsic class rankings or human win rates.

| Kit | Basic | Damage | React | Save gauge | Rounds |
|---|---:|---:|---:|---:|---:|
| Unbound | 68 | 79 | 79 | 79 | 4.72 |
| Warrior | 3 | 94 | 94 | 82 | 6.85 |
| Guardian | 0 | 44 | 44 | 30 | 14.67 |
| Assassin | 4 | 50 | 50 | 20 | 5.45 |
| Magic Mage | 6 | 31 | 31 | 8 | 6.14 |
| Sorcerer | 23 | 40 | 40 | 40 | 5.99 |
| Neutral | 30 | 78 | 78 | 67 | 6.22 |

Basic repeats the basic attack. Damage maximises estimated damage midpoint times hit probability among available offensive moves. React also Braces against a pending attack and arms Awakening when available. Save gauge adds a ban on paid Arts until free. These are deliberately narrow policies, without items, equipment optimisation, support rotations or planning ahead. All use the first living enemy and skip self-targeted moves. The probe ran 2,800 bouts with a 40-round cap. A separate level-one dry run was excluded.

**Interpretation.** Basic spam worked against Danfor and often Rowan. It performed poorly at assessment. Immediate damage and React returned identical wins and durations in this sample. Check whether opponents create a visible reason to defend before buffing Brace. Guardian spent over twice as many rounds as Warrior. Assassin and Mage paid a large cost for saving the gauge. Sorcerer showed no change across the three stronger policies. Neutral had the highest basic success among the assessments. Retest each with a class-aware policy, particularly Guardian sustain and Mage setup.

**Combat direction.** Show the threatened actor and release turn using the resolver’s existing pending action. Keep the projected rail distinct from a guaranteed speed order. Highlight the eligible counter on the next turn after a successful guard. Surface resistance, weakness, Hex and cooldown reasons before commitment. Test element and property interactions separately on the same target before tuning multipliers. The current evidence cannot isolate elemental or status balance. Preserve the Rejected’s visual and audio exceptions.

## Interface review

| Surface | Finding and decision |
|---|---|
| Title, controls and settings | Strong title silhouette and readable menu. Preserve the shared audio sliders. Check skip discovery, focus persistence and controller glyphs on hardware. |
| Dialogue and six patterns | The gold line and large serif read well. The six lines cover the speaker art. Use the confirmation beat to preview one tactical consequence per pattern without spoiling the lore. |
| Field, journal and map | The journal shows progress clearly, but a finished quest can leave no next instruction. Added guidance and corrected the delivery destination. Keep debug options out of player builds. |
| Party, stats, abilities, Crests and Entities | Separate panels are readable. The selected ability needs an explicit swap affordance. Link Resonance sources to the in-battle gauge wording. Empty Entity slots explain their purpose. |
| Shop, inventory and equipment | Prices and stock are easy to scan. Preview net stat changes on the purchase row and flag unusable gear. Keep the current character art pipeline. |
| Setup, commands and targeting | The formation rows explain exposure. The target panel already estimates damage and accuracy. New controls show how to cycle targets, edit a plan and return to the same move. |
| Victory, defeat and ending | Rewardless fixtures show a sparse banner. Preserve short dismissal for trivial fights. The defeat screen now explains retry cost. Keep the final story beat clear of reward summaries. |

## Priorities and review prototypes

| Priority | Next change | Acceptance test |
|---|---|---|
| P0 · implemented | Cordon and delivery refresh, route guidance, reversible targeting, recovery labels | Reach Danfor and lift the crate in one visit. Compare a second move, cancel and keep focus. |
| P1 | Combat teaching and enemy intent | In a blind session, ask what will happen next and who is threatened. Four of five players should identify a sensible response without coaching. |
| P1 | Gallery pacing and assessment fairness | Compare first-run turn counts, damage taken, healing use and retry rates across all six kits. Retain at least two viable opening choices. |
| P1 | Recovery before the Anchor | Compare the new defeat labels with a pre-fight low-HP warning. Verify that players can find a basin without replaying a cleared battle. |
| P2 | Town and reward feedback | Let Ferris acknowledge the ledger on later visits. Test whether players notice and equip the charm without a forced menu. |
| Deferred | Layered equipment, new maps and Chapter Two | Revisit after blind playtests of the existing route. |

**Prototype A · one dangerous turn.** On an isolated spar branch, show Danfor’s intended heavy hit for one planning turn. Compare attacking through it with Brace followed by Riposte. Reuse existing guard, damage and status rules. At contact, test a two-frame hold at 60 fps on heavy hits only, a short enemy recoil and a distinct guard transient. Keep the HUD stationary, respect reduced motion and skip camera movement for routine hits. Compare the same seeded replay with and without the feedback. Measure input latency, missed tells and perceived impact. No new timeline assets required.

**Prototype B · the second Gallery fight.** Preserve the rescue. In a test encounter, let one enemy advertise a disruptive action while the other pressures the front row. Compare focus fire, guard and interruption using legal actions. Aim for a median of six to eight rounds for the pair and no increase in deaths before Joey. Keep any shared data changes in YAML, regenerate exports and verify parity before adoption.

**Prototype C · recovery.** At the existing Anchor confirmation, show current HP, potion count and the last visited recovery point. Keep both existing choices. Compare retreat rate and time to a viable second attempt. Do not grant free healing or change the checkpoint until this is tested.

## Follow-up: Prototypes A–C built

These were built on top of the fixes above. All three still need the blind playtest described in their acceptance tests.

- **A · enemy intent.** `BattleResolver.pending_threats` is a read-only query over the existing pending telegraph. It reuses the resolver's own brace and telegraph multipliers. During planning, the message line names the move, its target, when it lands, the unbraced damage range and the share a Brace would take. The Brace row is flagged THREAT, and the caster's rail token gets the WIND-UP rim. When no threat is coiled, a ready Riposte is announced instead. No combat rules changed.
- **B · second Gallery fight.** Only in `court_gallery_pair`, the Wisp opens normally and then telegraphs Undertow, a new all-party move. It lands in round 3 and every third round after. Husk HP ×0.65 and Wisp HP ×0.7 shorten the fight. A Python seeded run (5,000 sims, seed 42) moves the competent-policy median from 11 rounds to 7–8. The tactical win rate rises from 80% to 100%. The rest of the snapshot is unchanged. The new `gallery_undertow` replay passes in Godot.
- **C · Anchor recovery.** The Anchor confirmation now shows Kai's HP, healing items and the last rest point (`"readiness": true` on the dialogue entry). It turns amber below half HP. Both choices, checkpoints and healing are unchanged.

## Vestige integration plan only

Main already chooses and stabilises a class during chamber_choir, plays its awakening, and confirms classification at Civara. Older saves can still choose there. Moving the first selection to the Assessor would require a new pre-Choir kit, six timeline decisions and save migration. Keep that as a separate narrative review.

1. Preserve the aftermath gate, hidden Route 01 encounter and grave, grayscale, glitches, music, dialogue, phases and permanent Defy Rejection. On confirmed victory only, persist a private dormant flag alongside the existing reward. No toast, inventory entry, map marker, quest or Resonance change.
2. At the Assessor, resolve classification first, including the legacy choice. If dormant and unclaimed, play the exclusive unexplained Crest manifestation. Warrior receives Fire, Guardian Ice, Assassin Thunder, Sorcerer Dark, Magic Mage Light and Neutral a Wind bow. Keep stats comparable to conventional upgrades. Distinguish them through affinity, appearance, VFX and sound.
3. Use an idempotent ownership grant and one claim flag in the same save transaction. Retry or reload cannot duplicate the reward. An interrupted cinematic resumes or safely skips to the grant. Skipping the encounter leaves standard classification intact.
4. Test all six choices with and without victory, defeat, reload, repeat assessment and old saves. Decide separately how a first victory after classification should work. Do not infer a link in dialogue or award a weapon retroactively without approval.

## Verification and limitations

Nine Godot suites reported zero failures across story, presentation, progression, world, route, shop, side quests, cinematics and the Rejected. Static validation covered 95 scripts, 38 scenes and 134 JSON files. All 639 Python tests passed. The extended checks exercise the live cordon transition, delivery state, marker cleanup and targeting cancellation. Rendered comparisons cover the gate, command prompts and defeat choices. The entire chapter was played on the baseline, with focused reruns after changes.

Godot reported resource and ObjectDB warnings on test shutdown, missing art coverage for several non-route encounters, and unavailable shader caching under the isolated profile. The initial import also reported a font load and editor safe-save warning. Subsequent renders loaded the font. The full run should be repeated with normal audio and human-paced inputs before calling the chapter release-ready.
