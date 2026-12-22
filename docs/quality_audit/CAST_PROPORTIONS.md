# Cast audit: proportions and drawing style

22 December 2026. Every character who appears in a battle or on a map, compared
with Kai. It started with Joey, whose proportions the owner thought were off.

**They were.** Joey's head in battle was 31% larger than Kai's. He is redrawn, and
nobody who fights is more than 15% away from Kai now.

![Kai, Joey and Hale in battle, before and now](cast_battle_before_after.png)

## Battle

The game scales every figure so the body stands 39 pixels tall. A drawing with a big
head therefore looks like a child beside the others, even though its height is right.
So this audit measures the head, crown to chin, at the size the game shows it.

| Who | Head before | Head now | Kai's average is 6.95 px |
| --- | --- | --- | --- |
| **Joey** | 9.00 px | 6.76 px | +31% before, 3% smaller now |
| Kai in his village clothes | 6.84 px | 6.67 px | 4% smaller |
| Hale | 6.00 px | 5.97 px | 14% smaller |
| Rin, Marek, Garrick (new) | | 6.57, 6.04, 5.89 px | 6 to 15% smaller |
| Gell | 7.96 px | 7.96 px | 15% larger. Never fights |
| Elder Silas | 9.07 px | 9.07 px | 31% larger. Never fights, and conversations use his painting |

There were also two drawing styles in the same battle: a painted one (most of the cast)
and a flatter one with near-black outlines (Joey, village Kai, Hale, the Assessor, Gell,
Lena, Silas). Joey, Kai and Hale are redrawn in the painted style with the same clothes,
colours and poses. The Assessor already sits well beside the others and was left alone.

![Everyone in battle, at one scale](cast_battle.png)

## Maps

Head sizes were already consistent on the maps. The faults were elsewhere:

- **Resolution.** Kai in his village clothes, Almyra, Hale and Liora were drawn at half the
  size of everyone else and looked blocky when enlarged. All four are redrawn at a higher
  resolution, every walking frame, with the same design.
- **Joey's vest** was green on the map and brown in his painting and in battle. It is brown.
- **Tamsin and the Clerk** borrowed Gell's and Senna's bodies. They have their own.
- **The Assessor** stood on the map as her battle picture and never turned round. She has
  a map figure now.

![Map figures, before and now](cast_map_before_after.png)

![Everyone on the maps, at one scale](cast_map.png)

## What keeps it this way

- `python tools/audit_battle_heads.py` prints the table above. `tests/test_battle_heads.py`
  fails if a head is more than 20% away from Kai's, or if somebody is redrawn without being
  measured again.
- `python tools/audit_character_scale.py` does the same for maps, and its approved baseline
  was recorded again for the new art.
- The sources are in `tools/battle_sources/` and `tools/overworld_sources/`. Any one figure
  can be put back from Git without touching the others.

## Not changed

Beasts and Riven are not person-shaped and are left out. Silas, Gell and Lena have
battle pictures in the older style that no scene shows; they are worth redrawing only if
one of them ever fights.
