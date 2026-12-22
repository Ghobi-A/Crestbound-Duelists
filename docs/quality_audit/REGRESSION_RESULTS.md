# Regression results

Run on the build with the final conversation figures.

| Check | Result |
| --- | --- |
| Python tests | 642 passed, 0 failed (baseline: 636 passed, 5 failed) |
| Project validator | Passed: 101 scripts, 40 scenes, 134 JSON files |
| Presentation, story, world, side quest, route, cinematic, progression, shop, Rejected checks | 0 failures in all nine |
| Playthroughs | 7 of 8 finished; the eighth is backlog item 1 |
| Screens | 89 captured; 77 compared with the baseline |

The five baseline failures were rebuild tests comparing PNG files byte by
byte. They now compare pixels.

**New checks:** nodes left behind when a room closes (fails on the old code);
the pause menu's first page and Back; painted speakers standing in everyday
talk; every speaker having a painting or a portrait.

Run them again:

    python -m pytest -q
    python tools/validate_godot_project.py
    godot --headless --path game res://scenes/tools/<name>_smoke.tscn
