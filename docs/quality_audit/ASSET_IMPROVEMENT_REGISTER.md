# Asset improvement register

> **23 December 2026:** A1 to A7, A9, A11, A14 and A17 are in the game. A16 is partly done
> (see the backlog). Every candidate that was not chosen is on the sheets in
> `tools/art_candidates/`, at native size, labelled by name.

Every image named here is in `screenshots/`, old on the left, new on the right. Priorities match the
backlog.

## A. Needs new art

| # | Asset | Path | Problem | Needed | Tool | Priority |
| --- | --- | --- | --- | --- | --- | --- |
| A1 | Old Greymaw | `game/assets/battle/cast/greymaw.png` | Defeat reads as a playful bow, attack as a small hop | Defeat (collapse), attack (lunge) | PixelLab | P1 |
| A2 | The Rejected | `…/the_rejected.png` | Barely falls | Defeat | PixelLab | P1 |
| A3 | Riven Husk | `…/riven_husk.png` | Barely falls | Defeat (comes apart) | PixelLab | P1 |
| A4 | Hale | `…/hale.png` | Defeat lifts one foot; hit shows stray purple marks | Defeat, hit | PixelLab | P1 |
| A5 | Riven Wisp | `…/riven_wisp.png` | Loses its colour mid-attack and never dissolves | Attack 1 to 3, defeat | PixelLab | P2 |
| A6 | Almyra, Danfor | `…/almyra.png`, `…/danfor.png` | Shield changes shape during the attack | Attack; Danfor also defeat | PixelLab | P2 |
| A7 | Kai, Neutral | `…/kai_neutral.png` | Attack hardly swings | Attack | PixelLab | P2 |
| A8 | Kai, Sorcerer | `…/kai_sorcerer.png` | Idle has no orb, though the attack does | Idle | PixelLab | P3 |
| A9 | Party | `…/kai_*.png`, `almyra`, `liora` | No victory pose | One short loop each | PixelLab | P2 |
| A10 | Hit frames | assessor, joey, danfor, kai_unbonded, the_rejected | White flash painted into the frame, on top of the engine's own | Clean hit frame | PixelLab | P3 |
| A11 | The Clerk's walking sprite | `townsfolk/elder_woman`, drawn as Senna | Her painting is in; the small figure is another person | Same specification as A17 | PixelLab | P1 |
| A18 | Five more Civara people | Registry Clerk, Provisioner, Stall Keeper, Courier, Duelist | No paintings yet | Prompt in `docs/UI_ART_REQUESTS.md` | ChatGPT | P2 |
| A19 | Furniture | `game/assets/environment/furniture.png` | Nine pieces serve every home, shop and office | List in `docs/UI_ART_REQUESTS.md` section 6 | PixelLab | P2 |
| A17 | Tamsin's walking sprite | `townsfolk/farmhand_capped`, drawn as Gell | You redesigned her; the town still shows Gell's sprite | 4 directions, 4 frames; specification in `docs/UI_ART_REQUESTS.md` | PixelLab | P1 |
| A12 | Hollow Court battle background | `game/assets/rework/hollow_court.png` | You asked for a new one with the same lighting | Prompt in `UI_ART_REQUESTS.md` | ChatGPT | P2 |
| A13 | Crest stones, items | `game/assets/ui/art/crests`, `items` | Drawn in code, or enlarged icons | Prompts in `UI_ART_REQUESTS.md` | ChatGPT | P2 |
| A14 | Civara | `story_civara.png` | One storey, no windows, no crowd, against "six storeys high" | Backdrop, facades | ChatGPT | P1 |
| A15 | Court props | `story_court_*.png` | Town fountain and village furniture in a sealed ruin | Basin, broken stone, seal fragments | ChatGPT | P2 |
| A16 | Civara extras | `game/world/locations.json` | Clerk, Provisioner and four others use Greymere villagers' sprites | Overworld sprites, portraits | PixelLab | P3 |

## B. Fixable in code or data

| # | Problem | Evidence | Files | Priority |
| --- | --- | --- | --- | --- |
| B4 | Blue trees in Greymere, green on the Route, with no reason given | `overworld`, `route_01` | `locations.json` | P3 |
| B6 | Large empty cobbles in the square | `town_square` | `locations.json` | P3 |

## C. Separate workflow: requirements only

**Awakened animations.** 27 clips are specified in
`docs/AWAKENED_ANIMATION_AUDIT.md`; only Maelstrom ships today. Each must
match the 256x224 frame, the sheet's anchor and its body height, and be listed
in the character's JSON sidecar. Depends on A6 and A7: an Awakened version
drawn from a sheet whose shield morphs will inherit the fault, so fix the base
sheet first.

**Astral loot.** Design in `docs/ASTRAL_MATERIALS_DESIGN.md`. Needs item icons
at 48x48 and, if shown large, 1024x1024 under `game/assets/ui/art/items/`. The
results screen and Inventory already show any item by id. Not started: data,
drop rules and save fields. The results rail holds up to two rows; more drops
than that need a design decision.

## Done in this pass

Paintings for Kai (seven outfits), Almyra, Liora, Hale, Danfor, Joey, Lena,
Silas, Gell, the Assessor, Rowan, the Squire, the Challenger, Senna, Tamsin,
Orrin, the Stranger, Ferris and the Clerk; Kai, Joey, Lena, Tamsin and the
Clerk use your standardised sheet. Ground, floor and wall textures rebuilt
without ghosted seams, moss only beside grass, homes laid out with kitchens and
separate bedrooms, furniture grounded, fallen stone in the square. Idle loops cleaned of flashes and ghosted legs. Court
tint and time of day.
