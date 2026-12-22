# Crestbound Duelists: handoff, 22 December 2026

For whoever continues this work, person or AI. Repository:
https://github.com/Ghobi-A/Crestbound-Duelists, branch `main`.

## Where it stands

Godot 4.7 JRPG. Chapter One plays from title to ending. A quality pass on it is
finished and on `main`. Chapter Two has not been started.

Done in the pass:

- One obsidian-and-gilt interface: HUD, menus, title, results.
- Painted conversation figures for 25 characters.
- Rebuilt ground, floor and wall textures; homes laid out with kitchens and bedrooms.
- Quest guidance, a retry warning on the defeat screen, light that follows the story.
- Almyra heals the party before *Protect Joey*.
- Six indoor chests hold potions, crowns and other items, once each.

Last checks: 647 tests pass, the project validator passes, all nine in-game
smoke scenes pass. Ten automated playthroughs finished the chapter in 26 to 33
minutes. Those ran before the chests were added; no full run has been made since.
Nobody outside the project has played it, and the audio has not been judged by ear.

## Open decisions for the owner

1. **The Riven Anchor is too hard.** All ten runs lost it at least once, one
   eight times. Kai arrives at 29 to 53 of 102 HP in the steady runs. Suggested:
   a second rest once Joey is safe (`tools/hollow_court_world.py`,
   `game/data/dialogue/chapter_one.json`; copy `gallery_almyra_rest`).
2. **The Clerk's name.** Her art sheet says "Liora Vale", which clashes with the
   party member Liora Sen, so the game shows "Clerk".

## Next work

1. Walking sprites for Tamsin and the Clerk. They still walk as Gell and Senna.
2. Weak battle animations, mainly defeats: Greymaw, the Rejected, the Husk, Hale.
3. New furniture, a Civara facade, Hollow Court props and background.

Exact sizes, frames and prompts: [UI_ART_REQUESTS.md](UI_ART_REQUESTS.md).
Everything else, ranked:
[PRIORITISED_BACKLOG.md](quality_audit/PRIORITISED_BACKLOG.md). Full findings:
[CRESTBOUND_AUDIT.md](quality_audit/CRESTBOUND_AUDIT.md).

The owner agreed to PixelLab for sprites, was promised a cost preview before
anything is generated, and picks from candidates. No PixelLab art has been made
in this pass. Awakened animations and astral loot are a separate workflow.

## Rules that are easy to break

- Read `AGENTS.md` first.
- `game/world/locations.json` is generated. Edit `tools/build_greymere_world.py`
  and the `*_world.py` files beside it, then run
  `python tools/build_greymere_world.py`.
- `game/data/*.json` is exported from `data/*.yaml`. Only
  `game/data/dialogue/*.json` is written by hand.
- The tests rewrite `game/assets/overworld/kai_assassin.png` and
  `kai_warrior.png`. Restore them before committing.
- Godot rewrites many `.import` files. Commit only those of new assets.
- Ask the owner before changing combat rules, story, character designs or
  progression.

## Commands

    python -m pytest -q
    python tools/validate_godot_project.py
    godot --headless --path game res://scenes/tools/route_smoke.tscn

The other smoke scenes: presentation, story, world, cinematic, progression,
side_quest, shop, rejected.
