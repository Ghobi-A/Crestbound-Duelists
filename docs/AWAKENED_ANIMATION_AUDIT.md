# Awakened animation audit

**Status (2026-12-12):** the first-pass candidates from this queue were reviewed, and their routing was removed for now. Only Maelstrom ships, as the Kai Sorcerer awakened basic. The candidate strips remain in `game/assets/battle/candidates/`, unused, for a later pass. The tables below describe the shipped fallbacks.

The [Maelstrom pilot](KAI_ANIMATION_PILOT.md) audited 28 cast sidecars and established the contact and floor-alignment constraints. The [character reference audit](rework/GREYMERE_CHARACTER_REFERENCE_AUDIT.md) identifies the approved identities and resolves conflicts with older designs. This pass uses `data/classes.yaml`, `data/moves.yaml`, `data/crests.yaml`, `data/cast.yaml`, and `data/encounters.yaml` for combat and roster definitions, and the battle sprite sidecars for available poses.

## Coverage

Clip names describe the current shipped fallback unless the table explicitly names Maelstrom. The six class Arts retain their move IDs. Their existing awakened overrides resolve when Awakening is armed alongside the Art. Once the class kit swaps, the command menu presents the awakened kit. Almyra's Lionfall Verdict and Hale's Procession of Antlers are Entity signatures. The Crest Arts for these two characters come from their classes.

| Character / class | Normal basic / clip | Awakened basic / clip | Normal Crest Art / clip | Awakened Crest Art / clip | Transformation | Awakened idle | Missing bespoke clips |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Kai Warrior | Power Slash / attack | Crimson Cleave / attack | Undercut Sweep / undercut_sweep | Undercut Sweep / undercut_sweep | 6-frame awaken | 8-frame idle + rim | Basic, Art, idle |
| Kai Guardian | Shield Bash / shield_bash | Tidewall / attack | Aegis Rebuke / aegis_rebuke | Aegis Rebuke / aegis_rebuke | 6-frame awaken | 8-frame idle + rim | Basic, Art, idle, transformation refinement |
| Kai Assassin | Quick Strike / attack | Shatterstep / attack | Siphon Edge / siphon_edge | Siphon Edge / siphon_edge | 6-frame awaken | 8-frame idle + rim | Basic, Art, idle |
| Kai Mage | Arcane Bolt / arcane_bolt | Flame Lance / attack | Fireball / fireball | Fireball / fireball | 7-frame awaken | 8-frame idle + rim | Basic, Art, idle |
| Kai Sorcerer | Flame / attack | Void Chain / Maelstrom r4, 16 frames | Black Lightning / black_lightning | Black Lightning / black_lightning | 7-frame awaken | 8-frame idle + rim | Art, idle |
| Kai Neutral | Hybrid Strike / attack | Thornlash / attack | Wayfarer's Bow / wayfarers_bow | Wayfarer's Bow / wayfarers_bow | 7-frame awaken | 8-frame idle + rim | Basic, Art, idle, transformation refinement |
| Kai Unbonded | Strike / attack | N/A | N/A | N/A | N/A | N/A | None. No Crest or Awakening command. |
| Kai Unsettled, shared Unbonded sprite | Strike / attack | Strike / attack | N/A | N/A | 7-frame awaken | 8-frame idle + rim | Basic, idle |
| Warden Almyra / Guardian | Shield Bash / attack | Tidewall / attack | Aegis Rebuke / attack | Aegis Rebuke / attack | 7-frame awaken | 8-frame idle + rim | Basic, Art, idle |
| Specialist Corwen Hale / Sorcerer | Flame / attack | Void Chain / attack | Black Lightning / attack | Black Lightning / attack | 7-frame awaken | 8-frame idle + rim | Basic, Art, idle |
| Joey / protected story participant | No authored attacking move in the player-party build | N/A | N/A | N/A | N/A | N/A | None. No Crest. |

Almyra joins the party through authored dialogue. Hale is a player-side guest in the Hollow Court encounter. Joey is protected in his player-side encounter. His hostile spar build is a separate encounter role. The Unbonded sprite includes an `awaken` clip because the Unsettled story build uses the same sheet and gains the Unsettled Crest. Combat state distinguishes those builds.

The normal art stays on the authored sheets. The unused six-pose Warrior pilot strip (`candidates/kai_warrior_attack_r2.png`) is useful as a motion reference. Its baked flame competes with procedural impact and its feet shift between poses. Maelstrom r4 (`rev_3f39a4bcd76b42cdacdcc8af9f6429be`) and its existing vortex are reusable. Voidfire retains its dedicated clip and pillar. Reuse the other seven existing transformations initially, then check the in-engine read against the new idles and auras.

## Awakened identity and integration work

| Character | Basic movement and effects | Art, idle and transformation |
| --- | --- | --- |
| Kai Warrior | A planted, heavy rotational sword cut. Time a single fiery blade trail and low ground burst to the existing release. | Undercut Sweep reads low to high with a distinct rising cut. Use controlled red embers and visible weight over the front foot. |
| Kai Guardian | Tidewall uses the authored blue-and-gold shield and straight sword. The floor shockwave carries Tidewall's existing water identity and area read. | Aegis Rebuke builds a barrier before the counter. A planted idle holds the shield ready. In the transformation, the ward closes around the equipment. |
| Kai Assassin | Shatterstep snaps from a low feint into a precise two-dagger cross-cut. Short afterimages follow the direction change. | Siphon Edge uses a clean draw-back pose and a return flow from target to caster. The idle emphasizes stillness and readiness. |
| Kai Mage | Flame Lance uses a measured two-handed setup and straight palm release. Geometric marks and a narrow fire lane carry the spell. | Fireball has a longer controlled charge and a round fire mass. Keep the bare face and robe-led silhouette through idle and transformation. |
| Kai Sorcerer | Reuse the violet rotational Maelstrom, travelling ribbons and impact distortion. | Black Lightning uses deliberate upward gestures and vertical strikes. Keep the purple idle aura small enough to leave the hands and face clear. |
| Kai Neutral | Thornlash uses the existing sword and a fluid second cut with a white-silver release. Preserve its earth/area mechanics and ground response. | Wayfarer's Bow retains the established sword-plus-Verdant magic design, with the ranged form expressed through VFX. A fine white-silver idle flow and inward-to-outward transformation distinguish Pure Resonance. |
| Kai Unsettled | The village short sword stays the focus. Let a small uneven gold flare answer an otherwise grounded Strike. | The Unsettled Crest's unstable glow carries idle. Keep the village clothing and reuse its transformation. |
| Warden Almyra | Use a disciplined shield-and-sword stance, long silver hair, and a compact shield sweep. Push a broad Azure pressure front from a planted stance. | Aegis Rebuke emphasizes interposition and a brief controlled counter. Keep her shield visibly held on the idle. |
| Specialist Hale | Use the brass sigil rod, survey satchel and field coat. Trace concise geometrical Eclipse marks before a controlled release. | Black Lightning should feel measured and instrument-led. A faint sigil pulse around the rod distinguishes his idle from Kai Sorcerer's vortex. |

## Generation queue and budget

The planned set contains **27 missing or refinement clips**. Allow one subscription-backed generation for the first sheet of each, and at most one further attempt per clip after review. That gives 27 first attempts and a ceiling of 54 across the plan, assuming one submission per sheet. Provider-confirmed quota availability is a separate check. Local processing, retiming, and alignment use no generation calls.

1. **Representative Kai basics, five calls.** Crimson Cleave, Tidewall, Shatterstep, Flame Lance, Thornlash. Review Maelstrom as the Sorcerer representative without another submission. The Unbonded variant has no applicable generation.
2. **Remaining basics, three calls.** Unsettled Strike, Almyra Tidewall, Hale Void Chain.
3. **Awakened Crest Arts, eight calls.** Kai Warrior, Guardian, Assassin, Mage, Sorcerer and Neutral, then Almyra and Hale.
4. **Awakened idles, nine calls.** Six stabilised Kai classes, Unsettled, Almyra and Hale.
5. **Transformation refinements, two calls.** Kai Neutral, then Kai Guardian. Review the remaining seven reusable takes in engine.
6. **Reactions.** Queue only after a documented readability or motion issue in battle. None are counted in the estimate.

Run the remaining roster after the representative candidates pass art and Godot playback review. A second failed take goes to manual review. Preserve the revision lineage, prompt digest, job ID, original provider output, and the available quota evidence.
