# Chapter One playtest and combat audit

**Decision. Keep the playable combat rules at baseline.** Supplies and formation explain enough of the discrepancy to make a boss nerf premature. Keep 25–40% as the provisional target for a specified tactical story state. A single target across an empty bag and five Potions would obscure the largest effect in the experiment. The corrected fixed-seed gate recorded one Mage victory in 20 random fights. That gate is open as an issue and closed to tuning.

## Baseline and coverage

Main was 3957d1f, immediately after 756d6b5. Free-action, once-per-fight Awakening, +20% awakened damage, +10% at full gauge and Quick Battle stock were present. The original default sweep omitted The Rejected and forced every stabilised class forward. The corrected sweep includes the grave and uses the back row for Mage and Sorcerer. Unsettled is a separate build. The current story chooses a class before the Choir. Unsettled at the grave is a compatibility/debug scenario.

With the original code, seed 42 and the legacy supply pack, Warrior won 78/100 and 166/200. Assassin won 99/100 and 199/200. The original 81% Warrior estimate is consistent with these samples. Its exact seed set and trial count were unavailable.

The [class-by-encounter CSV](../results/playtest/class-encounter-matrix.csv) contains 454 rows for 21 encounters, with the same seeds and strategies before and after the formation correction. Rows follow authored parties, from Unbonded Kai through the class-specific assessments. Each half has 227 rows and 50 fights per row. The [original](../results/playtest/original-seed317.json) and [corrected](../results/playtest/slice-seed317.json) 100-trial sweeps also compare the legacy policies and boss inventories. The original sweep explicitly includes the grave for comparison. No player-facing balance parameter changed between these matrices.

The CSV gives Wilson 95% intervals, round counts, Kai's attack damage, party damage prevented by Brace and Deflect, item healing, inventory use, executed commands, command entropy, phase exposure and defeat markers. Gauge metrics measure full-gauge command rounds, eligible points lost to overflow, points spent on moves, first Art and Awakening timing. Damage per point counts paid Arts only. Timing medians condition on activation and include the denominator. Phase and move counts are totals across the sample. Final KO move and phase describe how a loss ended. They cannot establish its strategic cause. Damage prevented uses the actual random roll with the guard multiplier removed, excluding avoidance and redirects. Enemy phase indices are zero-based. Command entropy includes items, Brace and free-action Awakening.

## The Rejected

Paired battle seeds 70000–70099, tactical policy, default kit and Crest, 40-round cap. Each cell is victories in 100 fights. Wilson intervals and individual conditions are in [the sensitivity results](../results/playtest/sensitivity.json).

| Kai | Empty | Legacy fixture | Quick Battle stock |
|---|---:|---:|---:|
| Warrior | 2 | 87 | 98 |
| Mage | 5 | 97 | 100 |
| Assassin | 23 | 100 | 100 |
| Guardian | 0 | 72 | 85 |
| Sorcerer | 1 | 95 | 99 |
| Stabilised Neutral | 0 | 70 | 94 |
| Unsettled | 0 | 12 | 46 |

Legacy stock is three Potions, one Hi-Potion and one Clearwater. Quick stock is five Potions and one Hi-Potion. The grave is a story encounter, outside the ordinary Quick Battle challenge list.

**Warrior.** With legacy stock, tactical play won 87/100 (95% CI 79–92%). Replacing half the policy's Brace decisions with aggressive attacks won 79. Delaying Awakening until round 16 won 84, never awakening won 87 and replacing one in four decisions with random decisions won 52. With an empty bag the tactical result was 2/100 (0.6–7.0%). A human also sees hidden boss HP and must interpret a telegraph. The policy reads the pending attack, target, due round, internal HP, affinity and damage range. The interventions simulate mistakes rather than measuring how often the owner made them. The owner's inventory, commands and perceived cues remain unknown.

**Story resources.** [One specified itinerary](../results/playtest/story-inventory.json) starts from the actual new-game inventory, carries current HP and item consumption, awards encounter drops, applies recovery, and changes Kai's build before the Choir. It includes optional fights, no purchases or chest pickups, and ends a run at the first loss. Of 200 Warrior starts, 122 beat Greymaw, 18 beat the stair pair, four beat the Choir and all four arrived at the grave empty-handed. None won. This identifies an attainable depleted state. The four arrivals are too few, and the route too selective, for a population win-rate estimate.

**Round cap.** With Quick stock, Guardian went from 85 wins, six defeats and nine timeouts at round 40 to 93 wins and seven defeats at round 80. Warrior stayed at 98. With legacy stock Guardian stayed at 72. Report timeouts separately and extend unresolved defensive runs before drawing difficulty conclusions.

## Class identity and causes

One-at-a-time changes were made to in-memory research copies. [Ablations](../results/playtest/ablations.json) use the same 100 seeds and legacy stock.

| Class | Evidence and design implication |
|---|---|
| Warrior | Armor Break supplies the guard-break role but appeared only 31 times against 260 Reckless Charges in 50 competent grave fights. Undercut Sweep appeared 242 times. Prioritise showing the opening created by a break before changing Sweep. |
| Mage | The competent policy used no Mind Pierce and never awakened across 50 supplied grave fights. Ember needs two debuffs. Burst can win while skipping the advertised setup loop. Compare resistance-break value and how the game communicates Ember's condition. |
| Assassin | Removing Siphon Edge lifesteal took 100 wins to 49. Removing healing items took it to 23. Removing both took it to zero. Median-class ATK or speed, suppressing Glass's passive, Gambit-hit gauge gain, awakened accuracy, or default weapon affinities individually left 100 wins under stocked conditions. Ceiling saturation limits inference about those effects. Prototype sustain conditional on exploiting an opening. |
| Guardian | Removing only the phase-one Impact resistance raised wins from 72 to 86. Removing all default property interactions lowered them to 63, since the final phase rewards Impact. Fortify was never selected by the competent grave policy. Protection needs a party context to be valued. Keep phase-specific counterplay. |
| Sorcerer | Suppressing move-applied statuses dropped 95 wins to 53 while preserving stat debuffs. Hex and Black Lightning provide repeatable denial. Look for an alternative response to a resisted curse before increasing base damage. |
| Neutral | Adaptive damage selection yielded 70 wins, physical-only 70, magical-only 65 and neutralised weapon properties 67. Adaptive chooses the better ATK/DEF or MAG/RES ratio. Attack property is a separate mechanic. One boss gives little evidence for the value of split stats. Varying properties on purpose is the more informative prototype. |

The specialist rules are explicit class heuristics. Six candidate policies were screened on 40 seeds starting at 34000. The competent policy won or tied for first in each class; ties use candidate order. Independent validation starting at 81000 produced Warrior 85, Guardian 66, Mage 100, Sorcerer 94, Assassin 100 and Neutral 69 wins out of 100. These are the best tested choices under this protocol. Optimality across all legal commands is unproven. The CSV also includes random, aggressive, defensive and conserving policies. Low action frequency is evidence of policy preference, insufficient to prove strict dominance.

**Build access.** Story class selection assigns its default Crest and equips the default moves. The chapter encounter rewards contain no alternative class move unlocks. Quick Battle grants alternative moves to the roster and permits an Entity choice, but its challenge list excludes the grave. Compatible Crest swaps and alternative Flex combinations in the [design trials](../results/playtest/design-trials.json) are debug sensitivity tests. Their win rates do not count towards story viability.

## Resonance and Awakening

In 50 supplied Warrior fights starting at 93000, holding the gauge won 28, immediate Awakening 41, and Art-first or phase-two Awakening 46 each. Immediate activation occurred at median round four. Delaying to phase two moved that to round ten. Holding the gauge produced 934 full-gauge decision rounds and 14,855 points of overflow across 50 fights. Art-first produced 32 and 281 respectively.

The factorial design trials independently varied the +10% bonus, a single additional Tonic and spending strategy. Removing the bonus from the hold strategy moved Warrior from 17/50 to 18/50 and Mage from 44 to 38. Guardian won zero either way. Under current rules Art-first achieved 38 Warrior and 50 Mage wins on those seeds. The bonus can improve holding for some classes. These fixed-policy comparisons measure incentives, not whether human players are discouraged from using Arts. Adding a Tonic reduced immediate-policy Guardian wins from 30 to three: the current policy can spend a turn on a Tonic before a Crest-specific activation condition has been met. Check condition and danger before recommending a Tonic.

The [Awakening prototype](../tools/playtest/awakened_variants.yaml) overlays the default Basic, Signature, Gambit and Art for each class only inside the experiment. It uses the existing awakened move resolver, gate, duration, free action, universal bonus and Crest effect. Warrior adds guard breaking and exposure, Mage adds area combinations, Assassin combines precision and exposure with reduced awakened drain, Guardian gains deflection and multi-target retaliation pressure, Sorcerer spreads Hex, and Neutral differentiates properties while retaining adaptive resolution. A held-gauge or awakened decision deserves a class-specific animation cue only after its mechanical purpose survives testing.

**Decision on the prototype.** On 50 paired seeds Warrior's Choir wins went from 35 to 48 while its grave wins stayed at 39. Guardian's grave wins went from 30 to 25 and Sorcerer's from 45 to 40. Assassin and Mage remained at 50/50 on both grave versions. Mage often fails to enter Awakening under the competent policy, so an unchanged result cannot establish equivalent kits. Reject a wholesale rollout. A focused Warrior interruption trial, conditional Assassin drain and Sorcerer curse payoff are candidates for a future playable comparison. Preserve the optional boss's three affinities and hidden HP.

## Progression and playtest controls

In the seed-317 tactical sweep, supplied Greymaw won by the player in 81/100, supplied Choir in 70–100/100 across classes and Civara in 50–92/100. Civara runs here begin at full HP with an empty bag. The class-specific assessments, availability of allies and victory conditions differ; use encounter-level comparisons.

Main already includes Greymere fountain and major-fight recovery (4fe5593), Hollow Court room dressing (94a3cff), battle UI fixes (8155f90), the lone back-row fighter floor-line fix (808529b) and the pre-Choir memory track (3957d1f). The world and mobile web verifiers cover the opening and Greymere, while cinematic and presentation smoke checks exercise their respective scenes. Owner judgement on telegraph readability and the redesigned rooms still requires a human playtest.

Open the field Debug tab in a debug build or through the web debug parameter. Browse choices with left/right and confirm to apply. The first action enters temporary playtest mode and blocks the normal save writer, including autosaves. Reload the actual story to exit. The panel supports encounter, class, compatible Crest, available loadout, Kai's starting HP percentage and gauge, Awakening availability, inventory preset and individual counts, deterministic seed and battle speed. F6 restarts during command or target selection or preview, F7 copies the round-indexed event log, and F8 displays a statistics snapshot. The menu remains absent in ordinary release play.

## Reproduction and verification

Run from the repo root. The party harnesses use only live YAML unless an explicit design-trial overlay is selected.

```sh
python tools/rejected_playtest.py
python tools/rejected_ablations.py
python tools/story_inventory_audit.py
python tools/combat_strategies.py
python tools/combat_strategies.py --original-rows
python tools/playtest_matrix.py
python tools/rejected_design_trials.py
godot --headless --path game --script res://scripts/tools/combat_parity_smoke.gd -- --replays="$PWD/results/playtest/seed70000-replays.json"
```

Python regression suite: 572 passed, one failed. The original fixed-seed random-play test fails on back-row Mage (1/20). The six other tested builds recorded 0/20. Seeds, threshold and boss parameters are preserved. A zero count in 20 fights still permits a Wilson upper bound of 16.1%.

The gate’s single victory uses policy seed `49` and combat dice seed `4200133`. Back-row Mage finished round 20 at 1/96 HP after using Defy Rejection. The same seed pair from the front row lost in round 19 with the boss at 1/385 HP. The winning policy chose Brace six times and cast two Fireballs. It consumed no items.

Godot 4.3 verified 216 damage cases and 41 existing replays, plus seven recorded grave fights with matching events, outcome and dice consumption. Story, progression, world, route, shop, presentation, cinematic and Rejected smoke checks passed. Static validation covered 90 scripts, 37 scenes and 117 JSON files. Export regenerated metadata only. The PR snapshot command completed at seed 42 with 1,000 simulations and 250 policy simulations. Desktop and mobile web verifiers passed against a real local release export using Chromium 158. The runs substituted the installed browser executable because Playwright's browser download returned HTTP 403. No deployment was performed.

## Counterplay follow-up

The battle HUD now names the charged attack and says when it will land on the character being commanded. Target selection flags when Armor Break or another guard-breaking move will bypass Brace. Siphon Edge shows whether the selected target qualifies for drain. Targets qualify when Exposed or carrying a negative stat modifier, such as Cripple. This applies to both versions of the Art. The original drain fractions are retained to reward setup without further reducing Assassin's sustain elsewhere.

Paired seed-317 samples, 100 tactical fights per cell, compare the original drain with conditional drain:

| Assassin matchup | Before | After |
|---|---:|---:|
| The Rejected, empty bag | 26% | 9% |
| The Rejected, audit stock | 100% | 98% |
| The Sealed Choir, empty bag | 81% | 72% |
| The Sealed Choir, audit stock | 91% | 87% |
| Civara, empty bag | 50% | 50% |

The change makes Assassin's sustain depend on setup. The capped sample still shows a large inventory effect. Warrior's simulated odds are unchanged by the visual cues. The Choir class spread and Rejected supply sensitivity need further playtesting. The fixed-seed random-play gate still blocks boss tuning.

## Difficulty playtest revision

The Choir's Ward keeps its Arcane weakness and drops its opening Impact and Edge resistances. The Rejected has a shorter health bar, higher strike pressure, and Impact openings before the final phase. Unmaking hits harder, and the existing False Stillness telegraph now tells players about the subsequent Exposed window. Awakened Fireball trades drain for direct burst. Wayfarer's Bow retains evasion for a shorter window. Greymaw and Civara keep their authored encounter values.

The validation run used 120 independent combat seeds starting at 901000, with the same seeds before and after each change and a 60-round simulation cap. The Rejected's two-Potion preset is a controlled playtest comparison. Story inventory varies by route and prior item use.

| Class | Choir empty, before → after | Rejected empty, before → after | Rejected two Potions, before → after | Rejected audit stock, before → after |
|---|---:|---:|---:|---:|
| Warrior | 54% → 65% | 2% → 11% | 3% → 62% | 88% → 78% |
| Guardian | 72% → 84% | 0% → 8% | 2% → 43% | 74% → 100% |
| Mage | 96% → 98% | 3% → 12% | 44% → 38% | 100% → 98% |
| Sorcerer | 94% → 97% | 2% → 3% | 43% → 19% | 92% → 90% |
| Assassin | 67% → 87% | 16% → 42% | 61% → 47% | 97% → 92% |
| Neutral | 99% → 99% | 0% → 5% | 8% → 29% | 71% → 82% |

Warrior’s two-Potion win rate is 62% with a 95% Wilson interval of 53–70%. Sorcerer’s is 19% with an interval of 13–27%. This is a playtest revision. It narrows the Choir’s class spread, but does not meet the provisional 25–40% target for every class or remove the inventory effect. The independent empty-bag sample includes wins for all six stabilised classes. Unsettled still recorded zero wins with zero or two Potions and 17 wins with audit stock.

The fixed random-play gate passes at 0/20 for each kit with the original seed and test code. Python passed 573 tests. Godot matched 216 damage cases and 41 battle replays, and its presentation and Rejected smoke checks passed.

## Integration onto current main — 21 December 2026

The December 3 audit outputs above are historical measurements, not new estimates for the current game. Main subsequently introduced levels, gear, elemental affinities, hybrid damage, stagger and additional boss tuning. During integration the newer main boss stat scales and phase affinities were retained (including element affinities); the superseded boss-scale experiment was not reapplied. The Art adjustments, conditional Siphon Edge drain, formation-aware analytics, counterplay hints and save-isolated playtest controls were integrated. Generated exports and replay fixtures were regenerated from the merged rules.

Validation: 641 Python tests passed, including the previously failing seeded random-play gate; Godot replay parity (216 damage cases and 54 replays), presentation and progression smoke tests reported zero failures on Godot 4.8, and static validation passed. The presentation smoke still reported missing/corrupt asset warnings and exit resource leaks; those are follow-up polish work, not combat-rule changes.
