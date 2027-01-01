# Future design proposal — Crest fusion classes (Chapter 2/3)

Status: **design proposal / deferred implementation**, recorded 2027-01-01. **Not implemented.** Do not treat as final canon or modify Chapter One gameplay from this document.

## Decisions and rationale
- Player-facing simplicity: **one Crest corresponds to one class/combat identity**. Existing `data/classes.yaml` and `data/crests.yaml` are currently separate; retain their underlying structures until a reviewed migration is planned.
- Six starting identities: Crimson/Warrior, Azure/Guardian, Ember/Mage, Eclipse/Sorcerer, Glass/Assassin, Verdant/Neutral.
- Kai's anomalous bond supports future dynamic Crest switching (Chapter Two direction); detailed switching rules remain open.
- Mastering **two distinct base classes/Crests** unlocks a **new fused Crest/class**, while preserving access to both parents. Six bases yield C(6,2)=15 unordered pairs; **21 total player-facing identities** if all are implemented.
- Target Chapter Two or Three, subject to story pacing, technical design, balance and testing. Not a commitment that all 15 will ship at once.
- The current Awakening experience does not communicate a sufficiently obvious immediate effect to the player. Fusion and Awakening need distinct, visible combat identities; each hybrid should have an immediately perceptible Awakening payoff, differentiated three-round awakened moves, and clear VFX/UI.
- Preserve turn-based **simultaneous-commitment** combat. Hybrids should be *slightly* stronger in well-played scenarios through flexibility, tactical synergies and move options, **not** higher base-stat totals. Initial aspirational advantage ~5–8% in suitable encounters; validate rather than assume.
- Keep original classes relevant as focused specialists. Hybrids must have trade-offs, costs and exploitable weaknesses.

## Proposed hybrid roster and initial non-HP base stats

ATK=physical attack; DEF=physical defence; MAG=magic power; RES=magic resistance; SPD=speed. **Each row totals exactly 260**, matching the current base-class non-HP budget. HP is excluded and requires separate tuning. Values below are *unvalidated design hypotheses*, not tuned gameplay data.

| Parent classes | Fused class | ATK | DEF | MAG | RES | SPD | Tactical identity |
|---|---|---:|---:|---:|---:|---:|---|
| Warrior + Guardian | Vanguard | 68 | 76 | 28 | 54 | 34 | Heavy frontline attacker/defender; slow |
| Warrior + Mage | Mystic Knight | 65 | 54 | 70 | 35 | 36 | Enchanted melee and reactive wards; physical/magical offence |
| Warrior + Sorcerer | Dark Knight | 63 | 49 | 70 | 40 | 38 | Melee aggression, curses and dark magic |
| Warrior + Assassin | Dragoon | 75 | 44 | 24 | 39 | 78 | Fast aerial spear burst; punishable delayed attacks |
| Warrior + Neutral | Berserker | 79 | 47 | 30 | 35 | 69 | Aggressive momentum, high-risk physical pressure |
| Guardian + Mage | Spellguard | 35 | 69 | 65 | 67 | 24 | Defensive spellcasting, wards, slow response |
| Guardian + Sorcerer | Dreadguard | 44 | 72 | 61 | 53 | 30 | Tanking, attrition and hexes |
| Guardian + Assassin | Sentinel | 63 | 67 | 25 | 47 | 58 | Interceptions and precision counterattacks |
| Guardian + Neutral | Cleric | 28 | 56 | 64 | 76 | 36 | Direct healing, cleansing, emergency protection |
| Mage + Sorcerer | Warlock | 25 | 34 | 91 | 65 | 45 | Extreme magical specialisation; fragile |
| Mage + Assassin | Magick Archer | 53 | 37 | 75 | 39 | 56 | Precision enchanted ranged attacks |
| Mage + Neutral | Druid | 30 | 42 | 76 | 70 | 42 | Regeneration, sustained healing, nature control |
| Sorcerer + Assassin | Shadowblade | 61 | 35 | 63 | 37 | 64 | Fast melee/hex hybrid |
| Sorcerer + Neutral | Hexweaver | 35 | 45 | 74 | 62 | 44 | Status manipulation and adaptive curse play |
| Assassin + Neutral | Ranger | 66 | 42 | 39 | 43 | 70 | Tracking, traps and ranged precision |

**Naming direction:** prefer **Mystic Knight** over Spellblade. Cleric (Guardian + Neutral) replaces an earlier proposed Warden for this pair. Druid (Mage + Neutral) is sustained support rather than the same direct healer role. Names and recipes are still provisional.

## Stat design method
Start with per-stat parent mean: `fusion_stat_i = (parent_A_i + parent_B_i)/2 + specialization_delta_i`, with `sum(delta)=0` so non-HP BST remains 260. Specialisation deltas reflect class fantasy and move utility; they are not an automatic algorithmic guarantee of balance. The proposed table is a hand-designed initial allocation; don't assume every row is an exact constrained-average optimisation.

Example: Warrior [70,68,34,40,48] + Guardian [44,70,44,66,36] averages to [57,69,39,53,42]. Vanguard redistributes to [68,76,28,54,34], still totalling 260.

**Important:** stat allocation alone cannot prove power parity. Moves, action priority, cooldowns, Resonance economy, Awakening, party healing, and enemy AI matter. In particular, Dragoon's ATK 75/SPD 78 and Warlock's MAG 91 need scrutiny. The proposed ~5–8% edge is a *testing objective*, not a measured result.

## Preliminary ability concepts (not final)
- Mystic Knight: **Runic Riposte** — enchanted counter to a committed attack.
- Dragoon: **Skyfall** — delayed aerial strike with defensive and recovery trade-offs.
- Cleric: **Sanctuary** — immediate healing and mitigation.
- Druid: **Renewal** — healing over time and minor cleanse.
- Each fusion requires its own Basic, Signature, Gambit, Resonance Art, Awakening passive/effect and three awakened commands, aligned with current combat conventions.

## Future implementation checklist
1. Resolve player-facing Crest/class synonymy vs existing many-to-many `compatible_classes` data, without breaking saves, parity, or current encounters.
2. Specify mastery thresholds, unlock pacing, whether Kai can fuse mid-combat, and how switching affects committed actions, equipment, cooldowns and Resonance.
3. Design healing, targeting and support actions for solo and party battles; ensure healing cannot stall fights indefinitely.
4. Build a data-driven fusion recipe registry; add validation for unique unordered pairs, valid parents, no duplicate fusion, and 260 BST.
5. Define HP budgets and full kits, visible activation VFX/UI and readable immediate Awakening impact.
6. Run parity and combat simulations across all six base classes and 15 hybrids, against random/basic-only/tactical policies, varied opponents and party compositions. Check class win rates, duration, action diversity, status/utility value and no dominant universal build.
7. Playtest human readability and class identity; revise names, stats and move kits before canon lock.
8. Integrate into Chapter Two/Three story only after continuity review of Kai's anomalous bond, Civara classification, Eidros lore and Elder Silas.

**Source baselines:** `data/classes.yaml`, `data/crests.yaml`, `docs/story/KAI_VERUS_CHARACTER_AND_CREST_PROGRESSION.md`. This file is a planning artifact, not a gameplay implementation request.
