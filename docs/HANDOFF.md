# Crestbound Duelists: handoff, 24 December 2026

For whoever continues this work, person or AI. Repository:
https://github.com/Ghobi-A/Crestbound-Duelists. Chapter Two's opening is merged (PR 47).
The owner's playtest notes that followed are done on branch
`claude/brave-mendel-29i0lf` (PR 48), which is not merged.

## Where it stands

Godot 4.7 JRPG. Chapter One plays from title to ending, and Chapter Two's
opening follows it: festival Civara, registration, Garrick's two practicals, the
duel with Rin, and the gate of the Crossing.

- **Design:** all of Chapter Two is in [CHAPTER_02_STORY.md](CHAPTER_02_STORY.md).
  Section 12 lists what is built.
- **Audit:** what was fixed and what is left is at the top of
  [PRIORITISED_BACKLOG.md](quality_audit/PRIORITISED_BACKLOG.md).
- **Cast:** every figure was checked for size and drawing style;
  [CAST_PROPORTIONS.md](quality_audit/CAST_PROPORTIONS.md).

- **Combat clips:** every learned move of every playable fighter has its own, and
  Awakened Kai has a second set. What was found and changed:
  [AWAKENED_ANIMATION_AUDIT.md](AWAKENED_ANIMATION_AUDIT.md).
- **Attack effects:** drawn in code by `game/scripts/presentation/fx/`, one method per
  attack. Watch any of them in the debug menu's move viewer.
- **Class and Crest** read as one name on screen ("Azure Guardian",
  `GameState.calling`), with one Class page. The rules and the lore still hold two things.
- **Debug menu** (`?debug=1`): jumps to any part of either chapter, and the move viewer.
- **Difficulty:** raised after the owner's playtest, except the Rejected. The Choir and
  the open seep set `class_scale`, so each class meets them at its own measure.
  Current rates are in section 10 of `VERTICAL_SLICE_SPEC.md`.
- **Cutscenes:** built by `tools/build_crest_awakening.py` (six, one per Crest) and
  `tools/build_story_cutscenes.py` (memory, ending, Chapter Two opening). Dmitri's
  lines are recorded with `tools/build_cutscene_voice.py`.
- **Music:** [MUSIC_CHAPTER_02.md](MUSIC_CHAPTER_02.md) lists every Chapter Two track
  with its Suno prompt. None is delivered yet; stand-ins play.
- **Bonded Entities** are switched off for everyone for now.

Automated players finish Chapter One in 26 to 39 minutes and the new opening in
15 to 28. The owner has played both; nobody new has, and the audio has not been
judged by ear.

## Decisions for the owner

1. **Canon.** Ten conflicts are listed in section 14 of the story file, and every
   invented name in section 15. The lore bible and outline are untouched.
2. **The stair fight** punishes tired novices (backlog, "New finding").
3. **The Clerk's name.** Her art sheet says "Liora Vale", which clashes with
   Liora Sen, so the game shows "Clerk".
4. **Pull requests 40 to 43** are already contained in `main` and can be closed.

## Next work

1. The Crossing (Phase I): section 12 of the story file says what it needs.
2. Five first-time players, with sound.
3. Furniture for Greymere's homes.
4. The first 14 tracks of the Chapter Two music list.
5. Proper map sprites for the Cutter and the Hired Sword. The ones in the game are
   stand-ins the owner has turned down; the first section of `docs/UI_ART_REQUESTS.md`
   has the request.

## Rules that are easy to break

- Read `AGENTS.md` first.
- `game/world/locations.json` is generated. Edit the `tools/*_world.py` files, run
  `python tools/build_greymere_world.py`, then
  `python tools/build_painted_terrain.py --fields`.
- `game/data/*.json` is exported from `data/*.yaml`. Only
  `game/data/dialogue/*.json` is written by hand. The cutscenes in
  `game/data/cinematics/` come from the two builders above.
- A changed Awakened battle sheet moves the timing of that Crest's cutscene: rerun
  `python tools/build_crest_awakening.py`.
- PixelLab art goes through `tools/pixellab.py`, which stops at 1,700 generations.
  1,692 are spent, so more art needs a new allowance. The owner wants every new piece as detailed as the best already
  in the game.
- Tests may rewrite `kai_assassin.png` and `kai_warrior.png` in
  `game/assets/overworld/`, and Godot rewrites two music `.import` files. Restore
  them before committing.

## Commands

    python -m pytest -q
    python tools/validate_godot_project.py
    godot --headless --path game res://scenes/tools/route_smoke.tscn
    godot --headless --fixed-fps 30 --path game res://scenes/tools/chapter_playthrough.tscn -- class=warrior seed=1 skill=steady chapters=2 out=/tmp/run.jsonl

The other smoke scenes: presentation, story, world, cinematic, progression,
side_quest, shop, rejected.
