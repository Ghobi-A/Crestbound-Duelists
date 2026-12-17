# Astral Materials — Rare Loot & Equipment Progression

**Status:** Design proposal / deferred implementation (17 December 2026). Names,
rates, costs and unlocks are provisional; this is not shipped behavior or a balance
source of truth.

## Design intent

Capture the excitement of finding instantly recognisable, universally useful rare
upgrade loot in classic MMORPGs (notably Conquer Online's Dragon Balls and
Meteors). Crestbound should have its own names, silhouettes, sprites, animations,
sounds and economy. Do not reuse reference-game artwork.

The goal is for an ordinary encounter to occasionally produce a memorable
reward, while letting players keep equipment they like relevant over time.
This supports the limited Chapter One armour-set scope rather than requiring a
large catalogue of replacement armour.

## Materials

| Working name | Visual identity | Function |
|---|---|---|
| Astral Fragment | Small violet luminous bead with an asymmetrical inner fleck | Upgrade equipment level and base attributes without replacing it. |
| Astral Core | Larger faceted violet crystal with a bright suspended centre and uneven facets | Upgrade equipment quality/rarity; potentially unlock dormant equipment properties or evolve eligible relics. |

Both materials should be recognisable at the game's native pixel-art scale:
distinct size, silhouette and highlight pattern, not colour alone. Use original
sprites and an original crystalline pickup sound.

The materials are equipment catalysts, **not Crest fragments**. Their precise
in-world origin is undecided. They do not substitute for Crest bonds, class
classification, Resonance, awakening or Bonded Entity acquisition.

## Provisional encounter rewards

Illustrative probability of receiving one material from an eligible **won**
encounter; the two rolls may be independent, subject to balancing.

| Encounter type | Astral Fragment | Astral Core |
|---|---:|---:|
| Regular enemy | 2% | 0.05% |
| Elite enemy | 8% | 0.5% |
| Optional boss | 25% | 5% |
| Story boss | 100% | 10% |
| Hidden boss | 100% | 25% |

These are exploratory values, not production configuration. For example, a
0.05% Core rate implies a mean of 2,000 eligible regular wins per drop in
independent trials, so Chapter One pacing must be checked before committing to
it. Give meaningful guaranteed progression through normal play; do not require
rare-drop grinding to finish the story. One-time encounters remain one-time;
their unique rewards must not be replaced by random materials. Training and
Quick Battle should not become unintended economy-farming routes.

## Presentation: make the drop an event

- On victory, depict the material dropping onto the battlefield, separate from
  the ordinary reward display.
- Give both materials a distinctive violet pulse. A Core gets a brighter,
  unique reveal animation and a recognisable original audio cue.
- Offer the player a chance to inspect and collect the reward, with accessible
  textual identification. Preserve earned loot on transitions; never hinge
  collection on a precise click or a time-limited animation.
- Maintain Crestbound's round-based battle identity. This is a post-victory
  presentation, not an in-battle movement mechanic.

## Equipment progression

Illustrative quality ladder (not final tier names):

Iron Longsword → Refined Longsword → Superior Longsword → Exquisite Longsword →
Legendary Longsword.

- Fragments advance equipment level/base attributes within its allowed range.
- Cores promote quality or enable selected authored properties.
- Level and quality are distinct progression axes. Keep class-specific gear
  identity and elemental affinity intact; higher quality must not erase the
  tactical value of distinct builds.
- Costs, upgrade caps, eligible equipment, availability of a forge and whether
  relic evolution belongs in Chapter One remain open design decisions.
- The Rejected's unique relic/ability and existing one-time encounter rules
  are protected; this proposal does not change them.

## Future implementation checklist

- Review existing inventory, equipment, reward and save/load paths; define
  material IDs, reward eligibility, caps, costs and transaction behavior.
- Simulate expected material acquisition over plausible campaign routes,
  including variance, scarcity and the time required for upgrades.
- Keep approved balance configuration in YAML and export it through the
  existing pipeline. Godot consumes validated data; shared mechanical behavior
  must retain Python/Godot parity where applicable.
- Implement authoritative victory rewards and equipment transactions with
  deterministic seeded tests, duplicate-claim prevention, persistence and
  atomic spending; prevent drops on loss or fleeing.
- Produce original pixel-art inventory and battlefield sprites, animations and
  audio. Test visual readability, collection feedback and save/reload behavior.
- Verify upgrades do not trivialise classes, bosses or the Chapter One
  progression curve.

No runtime, assets, generated exports, balance snapshots or protected lore
documents are changed by this proposal.
