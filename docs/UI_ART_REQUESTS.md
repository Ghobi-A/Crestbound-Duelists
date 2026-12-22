# UI art requests

Everything here is optional: the game already works with the art it has. Save
a picture at the path shown and it is used on the next launch, with no code
change. Until then the current art stays.

Rules for sections 3 and 4: PNG, **transparent background**, no text, no
frame, no drop shadow.

## 1. ChatGPT: people in conversations (highest impact)

Conversations and the Party page use detailed paintings; battles keep the
sprites. Done: Kai (all seven outfits), Almyra, Liora, Hale, Joey, Lena,
Silas, Gell, Rowan, the Hooded Stranger and Ferris.

Seven need another pass. They are on `docs/visual_refs/regenerate_cast.png`
with the change each one needs:

- **Danfor, the Assessor, the Squire, the Challenger**: weapons put away.
  The armed versions stand in until then.
- **Senna** came out as two different women. The grey-haired one stands in.
- **Tamsin and Orrin** came out as children. They keep the small portrait.

Attach that sheet and the finished character sheet, and paste:

> Redraw these seven people as one new sheet, in exactly the style, line
> weight and lighting of the second image, following the note under each
> name. One figure per person. Grown adults with realistic proportions. Calm
> conversation poses, three-quarter view facing right. Show each one only
> from the top of the hair to mid-thigh, cut off flat, so the figures are
> large. Four in the first row, three in the second. Flat dark navy
> background, one single colour, no glow. Wide empty space between the
> figures so none touch or overlap. No text, no labels, no frames.

Send the sheet over; cutting it out is one step
(`tools/build_story_figures.py`).

Later, for Civara: the Clerk, Registry Clerk, Provisioner, Stall Keeper,
Waiting Courier and Visiting Duelist all borrow Greymere villagers' sprites.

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

Shown large on the Crests page; until then a stone is drawn in code. Path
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

The Awakened animations and astral loot have their own workflow and are not
listed here.
