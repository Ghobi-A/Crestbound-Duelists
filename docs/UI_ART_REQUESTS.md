# UI art requests

Everything here is optional: the game already works with the art it has. Save
a picture at the path shown and it is used on the next launch, with no code
change. Until then the current art stays.

Rules for sections 3 and 4: PNG, **transparent background**, no text, no
frame, no drop shadow.

## Wanted next: the Cutter and the Hired Sword on the map

The map sprites of the two strangers in Hobb and Wick's side quest are
**stand-ins**, and the project owner has looked at them and wants proper art.
`tools/figure_details.py` puts them together from other figures (Sorrel's face
in the plain hood, a drawn helm on the squire's plate). Their portraits and
battle sprites are right, so the map sprites should be drawn after those:

| Save as | Draw after |
|---|---|
| `game/assets/overworld/ridge_cutter.png` | `game/assets/ui/art/portraits/ridge_cutter.png` and `game/assets/battle/cast/hexbound_adept.png`: a woman in a deep violet hooded cloak with gold embroidery on the hood, mantle and hem, a round gold clasp, a pendant, dark violet hair over her brow, brown boots |
| `game/assets/overworld/hired_sword.png` | `game/assets/ui/art/portraits/hired_sword.png` and `game/assets/battle/cast/unbound_mercenary.png`: a knight in worn dark steel with brass edges, closed helm with an angled visor, a dark scarf inside the shoulders, black tabard and kite shield with a pale cross, longsword |

Each is one sheet, 1024 x 1024 on flat magenta (#FF00FF), 4 x 4 frames of
256 x 256: rows facing down, up, right, left; columns standing, left step,
standing, right step. Head and face as large as the rest of the cast's (see
`sorrel.png`, `danfor.png` and `hobb.png` beside them), feet on one line 11
pixels above the bottom of each frame, hard pixel edges. Then take both names
out of `DRESSED` and `DETAILS` in `tools/rerender_overworld_sheets.py` (or it
paints over them), and run `tools/build_overworld_metadata.py` and
`tools/audit_character_scale.py --write`.

Hobb's battle sprite (`game/assets/battle/cast/hobb.png`) is Rowan's in Hobb's
colours. It matches him on the map, and his own is welcome too: 256 x 224
frames facing right, 8 idle, 8 attack, 7 hit and 6 defeat.

## 1. People in conversations: done for Chapter One

Conversations and the Party page use detailed paintings; battles keep the
sprites. Everyone who speaks on a staged scene is in: 28 cut from single pictures
by `tools/build_story_figures.py`, and eight (Almyra, Lena, Liora, the Clerk, the
Challenger, the Squire, Wick and Hobb) delivered with the Status figures and small
portraits and brought in by `tools/build_status_art.py`.

**Still wanted:** small portraits for `visitor_lad`, `visitor_lass`, `merchant`,
`lamplighter`, `laundress` and `traveller`. Until they arrive the game cuts a
portrait from each one's map sheet.

**For new speakers** (Civara's Registry Clerk, Provisioner, Stall Keeper,
Waiting Courier and Visiting Duelist are next), attach
`docs/visual_refs/story_standard_sheet.png` and paste:

> Draw these people as one new sheet, in exactly the style, line weight,
> colours and warm edge light of the attached image. [WHO THEY ARE.] Calm
> conversation poses, weapons put away, body to the front and face turned
> slightly to the right. Full figure, head to boots. Flat dark navy
> background, one single colour, no glow. Wide empty space between the
> figures. No text, no frames.

**Walking sprites (PixelLab): Tamsin and the Clerk.** The town still shows
Gell in Tamsin's place, and Senna in the Clerk's.

- One 1024x1024 PNG each, transparent, 4 columns by 4 rows of 256x256 cells.
- Rows: facing down, up, east, west. Each row: standing, step, standing, other step.
- Body 210 px tall, feet at x 128, y 245 in every cell.
- Tamsin: `docs/visual_refs/tamsin_reference.png`, saved as
  `game/assets/overworld/tamsin.png`.
- Clerk: front, side and back views are on `docs/visual_refs/clerk_sheet.png`,
  saved as `game/assets/overworld/clerk.png`.

## 2. ChatGPT: new Hollow Court battle background

Replaces `game/assets/rework/hollow_court.png` (also seen on the title,
party setup and Quick Battle). 1672x941 or larger, 16:9, **no transparency**.
Send it over rather than overwriting the file, so the lights, mist and
fighters can be lined up with the new floor. Attach the current picture:

> Repaint this scene as a richer version of the same place: a ruined gothic
> court at night, a great broken stone ring with a hanging sigil, waterfalls
> and a distant castle behind it, kneeling statues to the sides. Keep the
> lighting exactly as it is: cold blue moonlight from behind, clusters of
> small warm candles low on both sides, soft gold reflections on wet stone.
> Detailed painterly pixel art, dark fantasy JRPG. Keep the camera and
> composition: the floor is flat, open and empty across the lower 40 percent,
> its far edge at the same height, because characters stand there. Keep the
> top right quiet and dark, because a menu sits over it. No people, no text,
> no frame. 16:9.

## 3. ChatGPT: Crest stones

Shown large on the Class page; until then a stone is drawn in code. Path
`game/assets/ui/art/crests/<name>`, 1024x1536.

> A single upright cut crystal, [COLOUR], floating, seen straight on. Sharp
> elongated facets, a bright inner spine, fine gold filigree wrapped around
> the lower third, five small shards drifting around it. Dark fantasy JRPG
> key art, painterly with crisp edges, lit from the upper left. [MOOD].
> Centred with clear space on all sides, transparent background, no text,
> no frame.

| File | COLOUR | MOOD |
| --- | --- | --- |
| `crimson_crest.png` | deep crimson red | Heat held in, embers inside the stone |
| `azure_crest.png` | clear azure blue | Still water, calm and heavy |
| `verdant_crest.png` | forest green | Living veins like leaf ribs inside |
| `ember_crest.png` | burnt orange | A slow flame at its heart |
| `glass_crest.png` | nearly colourless pale cyan | Mirror-like, thin, dangerous edges |
| `eclipse_crest.png` | violet-black with a pale rim | A dark core with a corona of light |
| `unsettled_crest.png` | pale grey-violet, shifting | Fractured, facets slightly out of place |

Make all seven in one chat, starting with Crimson, and ask for "the same
stone and framing, changed only as follows" so they match.

## 4. ChatGPT: item pictures (optional)

Shown large in the Inventory; until then the 48px icon is enlarged. Path
`game/assets/ui/art/items/<id>.png`, 1024x1024: `potion`, `hi_potion`,
`clearwater`, `resonance_tonic`.

> The item in the attached icon as a single painted object, same shape and
> colours, dark fantasy JRPG, crisp edges, soft light from the upper left,
> centred, transparent background, no text.

## 5. PixelLab: battle animations

These need frames that match the 256x224 battle sprites. Sources live in
`tools/battle_sources/<id>/`; the evidence is in
`ASSET_IMPROVEMENT_REGISTER.md`. In order:

1. `greymaw` defeat (reads as a playful bow) and attack (weak pounce)
2. `the_rejected` and `riven_husk` defeat (they barely fall)
3. `hale` defeat (only lifts a foot) and hit (stray purple marks)
4. `riven_wisp` attack and defeat (loses its colour, never dissolves)
5. `almyra` attack and `danfor` attack and defeat (the shield changes shape)
6. `kai_neutral` attack (hardly a swing); a victory pose for the party

## 6. PixelLab: furniture and places

The homes are laid out as homes now, but they share nine pieces of furniture.
Same style, light and view as `game/assets/environment/furniture.png`,
transparent, 418x418 per piece:

1. A kitchen range with a pot, a washstand, a wardrobe, a low dresser
2. A single chair and a bench; a reading chair for Silas
3. A sofa or settle for the inn, and a narrow staircase going up
4. A clerk's front desk with ledgers and a bell, for the Registry and the Hall

Places: a tall Civara facade for behind the forecourt, and for the Hollow Court
a stone basin (it borrows the town fountain), a broken statue and fallen stone.

The Awakened animations and astral loot have their own workflow and are not
listed here.
