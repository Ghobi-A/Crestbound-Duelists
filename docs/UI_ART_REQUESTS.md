# UI art requests

The menus already work with the art in the game. Each picture below is an
optional upgrade: save it at the path shown and the screen uses it on the
next launch, with no code change. Until then the fallback is shown.

Shared rules: PNG with a **transparent background**, no text, no frame, no
border, no drop shadow, nothing cut off at the edges. Painted pictures are
shown at up to 5x the 320x180 canvas, so 1024x1536 is plenty.

## 1. ChatGPT: Crest stones (highest impact)

Shown large on the Crests page. Fallback: a stone drawn in code.
Path: `game/assets/ui/art/crests/<id>.png`, portrait, 1024x1536.

Prompt (replace the parts in brackets):

> A single upright cut crystal, [COLOUR], floating, seen straight on. Sharp
> elongated facets, a bright inner spine, fine gold filigree wrapped around
> the lower third, five small shards drifting around it. Dark fantasy JRPG
> key art, painterly with crisp edges, lit from the upper left. [MOOD].
> Centred with clear space on all sides, transparent background, no text,
> no frame, no shadow on the ground.

| File | COLOUR | MOOD |
| --- | --- | --- |
| `crimson_crest.png` | deep crimson red | Heat held in, embers inside the stone |
| `azure_crest.png` | clear azure blue | Still water, calm and heavy |
| `verdant_crest.png` | forest green | Living veins like leaf ribs inside |
| `ember_crest.png` | burnt orange | A slow flame at its heart |
| `glass_crest.png` | nearly colourless pale cyan | Mirror-like, thin, dangerous edges |
| `eclipse_crest.png` | violet-black with a pale rim | A dark core with a corona of light |
| `unsettled_crest.png` | pale grey-violet, shifting | Fractured, facets slightly out of place |

Generate all seven in one chat, starting with Crimson, and ask for "the same
stone and framing, changed only as follows" so they match.

## 2. ChatGPT: character illustrations

Shown behind Status, Abilities and Equip. Fallback: the battle figure.
Path: `game/assets/ui/art/characters/<id>.png`, portrait, 1024x1536.

Attach the character's image from `game/assets/battle/cast/<id>.png` (first
frame) as the reference.

> Waist-up illustration of the character in the attached sprite. Keep the
> same face, hair, outfit, colours and weapon exactly. Three-quarter view
> facing left, calm and resolute. Dark fantasy JRPG character art, painterly
> with crisp edges, cool rim light from behind, face clearly lit.
> Transparent background, no text, no frame.

In order: `kai_unbonded`, `almyra`, then `kai_warrior`, `kai_guardian`,
`kai_mage`, `kai_sorcerer`, `kai_assassin`, `kai_neutral`, then `liora`.

## 3. ChatGPT: item pictures (optional)

Shown large in the Inventory. Fallback: the 48px icon enlarged.
Path: `game/assets/ui/art/items/<id>.png`, square, 1024x1024:
`potion`, `hi_potion`, `clearwater`, `resonance_tonic`.

> The item in the attached icon as a single painted object, same shape and
> colours, dark fantasy JRPG, crisp edges, soft light from the upper left,
> centred, transparent background, no text.

## 4. PixelLab: animations

These need frames that match the existing 256x224 battle sprites, so they
suit PixelLab. Sources live in `tools/battle_sources/<id>/`; details and
evidence are in `ASSET_IMPROVEMENT_REGISTER.md`. Priority order:

1. `greymaw` defeat (reads as a playful bow) and attack (weak pounce)
2. `the_rejected` and `riven_husk` defeat (they barely fall)
3. `hale` defeat (only lifts a foot) and hit (stray purple marks)
4. `riven_wisp` attack and defeat (loses its colour, never dissolves)
5. `almyra` attack and `danfor` attack/defeat (the shield changes shape)
6. `kai_neutral` attack (hardly a swing); a victory pose for the party

The Awakened animations and astral loot belong to their own workflow and are
not listed here.
