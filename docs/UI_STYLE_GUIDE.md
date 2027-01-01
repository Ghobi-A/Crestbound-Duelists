# Crestbound Duelists — interface style guide

The rules every player-facing screen follows, so boot, party setup,
overworld dialogue and battle read as one designed system rather than
four independently-styled screens.

Everything here is enforced in code by two files:

- `game/scripts/ui/ui_style.gd` (`UiStyle`) — static draw helpers for
  screens that render their own chrome in `_draw()`
- `game/scripts/ui/ui_panel.gd` (`UiPanel`) — a panel *node* for screens
  assembled from child nodes

Both render through the same helpers, so the two paths cannot drift.
`UiDecor` (`game/scripts/ui/ui_decor.gd`) is the node form of the
ornaments (rules, selection frames, portrait wells, fading plates).

## Visual language: obsidian and gilt

Dark glass with cut corners, lit from above, and thin gold edges that fade
away. Gold is kept for what the player can act on. (Direction: the project
owner's mockup of 2026-12-22, used as a reference.)

- **Palette.** `OBSIDIAN 0b1019`, `SLATE 17212e`, `GOLD c8a66b`,
  `TEXT e8e5dd` (ivory) and `CRIMSON a93d49`, all in `UiStyle`.
- **Type.** Cinzel for titles and place names, EB Garamond for staged
  dialogue, Barlow Semi Condensed (`INTERFACE`) for commands, names and
  values, IBM Plex Sans for body copy. Fonts are imported without MSDF:
  MSDF drew stray marks and stepped edges on the variable faces.
  `UiStyle.MIN_FONT_SIZE` is the floor and every helper clamps to it.
- **Surfaces.** `draw_panel` is the only framed surface. Corners are cut by
  `CHAMFER`; never draw a square box next to one. Full-screen pages stand on
  `UiBackdrop`, the live scene blurred into obsidian.
- **Focus.** `draw_selection_band` marks focus on every screen: lit from the
  left, a gilt outline and a diamond. `draw_button` is its unfocused plate.
- **Gauges.** `draw_bar` for HP and Resonance (cards ease to the new value
  and leave a pale trail showing the damage), `draw_slider` for settings.
- **The mark.** `draw_crest` is the blade between two crescents. It heads
  pages, the encounter title and results.
- **Battle screen.** Encounter title top left; the turn order top centre in
  true projected order with both teams together, the commanded Duelist large
  in their own place; commands on the right; one card per combatant below.
- **Results.** The battle HUD hides and the outcome takes the frame: blue
  silk and gold motes for a victory, with the rewards on a rail between two
  gilt rules; crimson cloud for a defeat (`result_backdrop.gdshader`, held
  still when Screen shake and flashes is Off).
- **Field menu.** `PauseLanding` opens over the live world: icon menu left,
  followed quest above it, map and party health right, purse and Crest along
  the foot. Confirm opens a page; Back always returns to the landing.
- **Abilities and Equip** (`LoadoutPage`): the Duelist stands left, their
  slots in the middle; choosing one unrolls a list of everything that fits,
  with the slot it is in now, and weighs it at the right against what the
  slot holds. Each kind of move has one colour here and in the battle list
  (`ActionMenu.KINDS`).
- **Following a quest.** Gold marks the story and violet an errand, on the
  HUD, the minimap, the menu and the map (`QuestMap.hue`). The shoulder keys,
  or a tap on the minimap, turn the HUD to the next quest under way, and the
  Map page lists them all. Getting on with the story always takes the HUD back.
- **Characters.** Conversations and the Party page use the detailed
  paintings in `assets/ui/art/characters/` (weapons away); battles and the
  other menu pages use the battle figures.
- **Illustrations.** `UiArt` looks for optional large art and falls back to
  existing art. See `UI_ART_REQUESTS.md`.

## Accent grammar

Accent colour carries meaning. It is not decoration, and it is not
chosen per screen — it is chosen per *role*.

| Role | Colour | Means | Used by |
| --- | --- | --- | --- |
| `UiStyle.COMMAND` | `CREST_GOLD` | The player's own agency | Action menu, acting unit's ring, dialogue, onboarding, boot title, party roster |
| `UiStyle.TARGET` | `SPECTRAL_VIOLET` | What an action affects | Target info panel, round preview, target ring, encounter detail |
| `UiStyle.NEUTRAL` | `MOON_SLATE_LIGHT` | Passive framing that should recede | Boot menu body |

A screen that is asking the player to *choose* is gold. A screen or
panel that is showing them *what their choice will hit* is violet.

## Palette

Defined in `game/assets/placeholders/palette.gd`. The slate and accent
values are the same hex codes `tools/generate_sprites.py` uses to draw
the Hollow Court background and dais, so interface and battlefield are
literally one palette.

| Token | Hex | Use |
| --- | --- | --- |
| `MOON_SLATE` | `2a2836` | Panel fill |
| `MOON_SLATE_DIM` | `1e1c28` | Recessed insets |
| `MOON_INDIGO` | `342f40` | Selection bands, alternate rows, panel bevel |
| `MOON_SLATE_LIGHT` | `6a6480` | Neutral borders (light enough to survive the border darkening) |
| `CREST_GOLD` | `caa24a` | Command accent |
| `CREST_GOLD_BRIGHT` | `f2cf7a` | Confirmation flash, awakening banner |
| `SPECTRAL_VIOLET` | `9b74d6` | Target accent |
| `SPECTRAL_VIOLET_DIM` | `6a4a9a` | Secondary violet |
| `STEEL_GUARD` | `6a8fb8` | Defensive states (Brace, intercept) |

`PANEL_BORDER` (`4a9eff`) is **retired** from all scripts — it read as
debug-tool blue against this palette. It remains defined only so older
saves and any external reference to the constant keep resolving.

## Panels

`UiStyle.draw_panel(canvas, rect, role, ornate)` draws a soft shadow, a
slate-to-obsidian fill, a cut-corner edge in the role accent that fades
downward and, when `ornate`, a gilt cap along the top.

For node-based screens use `UiPanel.create(pos, size, role)`, and
`.with_divider(y)` when the panel has a title that needs separating from
its body.

## Selection state

A selected row is **never** indicated by a cursor glyph alone. Use
`UiStyle.draw_selection_band(canvas, rect, role)`, which lights the
row from its leading edge, outlines it and marks it with a diamond.
Unselected rows drop to `TEXT_DIM`.

This applies to the battle action menu and the boot menu alike.

### Layering caveat

A `Control` paints itself **beneath** its children. On screens with a
full-rect background node (boot, party setup), a band drawn in `_draw()`
is invisible — it lands under the background. On those screens the band
must be a *node* inserted after the background and before the labels.
`boot_screen.gd` does exactly this and comments why.

## Dividers

`UiStyle.draw_divider(canvas, from, width, colour)` draws a hairline
rule with a small diamond pinch at its centre. Use it between a panel's
header and its body, or between a list and a detail block — not as
general decoration.

## Typeface

The interface uses one pixel face, **Crestbound** — a proportional 5x7
bitmap in a 5x8 cell, generated by `tools/generate_font.py` and emitted
as a BMFont pair (`crestbound_font.png` + `.fnt`) that Godot imports as a
`FontFile`.

It is wired up as the **project-wide default font**
(`gui/theme/custom_font` in `project.godot`), not per-Label. That means
every `Control` and every `draw_string(get_theme_default_font(), …)`
picks it up, so no screen can silently fall back to Godot's
anti-aliased default.

Two rules follow from it being a bitmap face:

1. **Always draw at size 8.** The face declares an em size of 8, so 8 is
   a 1:1 blit. Any other size resamples and goes soft — the old size-6
   detail text was visibly mushy until it was moved to 8. Integer
   multiples (16, 24) are safe if a display size is ever needed.
2. **Hierarchy comes from colour and framing, not size.** With one size
   available, rank is expressed through `TEXT_WARN` / `TEXT_MAIN` /
   `TEXT_DIM`, panel accent, and position.

| Level | Colour |
| --- | --- |
| Screen or panel title | `TEXT_WARN` |
| Body / selected row | `TEXT_MAIN` |
| Secondary / unselected / detail | `TEXT_DIM` |
| Alert | `TEXT_DANGER` |

Glyphs are white in the atlas and tinted by the label's font colour, so
one atlas serves the whole palette. Descenders (`g j p q y`) occupy the
eighth row, below the baseline — authored explicitly in the generator's
`DESCENDERS` table, because folding them above the baseline made
lowercase `g` render as a digit `9`.

## Icons

`tools/generate_icons.py` emits a 7x7 icon atlas plus a name→cell
manifest; `UiIcons` (`game/scripts/ui/ui_icons.gd`) draws them tinted, or
hands back an `AtlasTexture` for node-based screens.

7x7 matches the action menu's 9px row pitch, so an icon sits beside a
row of text without disturbing the list's rhythm. Icons are authored
white and tinted at the call site, following the same accent grammar as
panels: a gold icon is the player's command, a violet one is something
acting on them.

Current set: `slot_basic`, `slot_signature`, `slot_gambit`,
`slot_brace`, `status_hexed`, `status_awakened`, `status_down`,
`objective`.

In the action menu the slot icon **replaces** the old `> ` cursor
prefix — the selection band already says which row is focused, which
frees the glyph to say what kind of action the row is. `UiIcons` no-ops
when the atlas is missing, so a checkout without generated assets still
renders readable text-only menus.

## Layout constraints

Layout uses a **320x180** logical canvas drawn at 2x-6x. Two rules
follow from that and have both already caused real bugs:

1. **Clamp label width to the panel interior.** A label left at default
   width bleeds across panel borders into the neighbouring column. This
   happened to the party-setup roster ("Warden Elara Thorne" ran into the
   detail column).
2. **Check the longest real string, not a typical one.** Two pixels of
   label width decided whether "Riven-touched Raider" fit on one line;
   when it wrapped, it pushed the panel's last row out of view entirely.

Verify layout changes with `tools/capture_screenshots.sh`, which renders
screens at 640x360, 1280x720 or 1920x1080 through the real game.

## Current implementation and remaining art review

- Party rows, battle status cards and dialogue use bounded character portraits.
  Party setup shows class and Crest names beside the portrait rather than
  reserving empty slots for nonexistent icon/card paths.
- The shared `SURFACE_OUTER`, `SURFACE_INNER`, `SURFACE_RAISED` and
  `SURFACE_LINE` tokens give menus, status cards and dialogue consistent depth.
- Dialogue captures now cover portrait and text-only conversations in the
  Greymere world QA workflow.
- Walk-cycle contact frames require art polish. The side-facing audit in
  `tools/audit_walk_cycles.py` measures their visible alternation at native
  display height; the incomplete poses remain marked for review.
- Move descriptions keep `PWR`/`ACC` abbreviations; the description panel is
  57 logical px wide beside the command list.
