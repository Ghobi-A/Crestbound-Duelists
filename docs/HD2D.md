# The HD-2D view

**Settings → World view** switches between *HD-2D* (the map standing in 3D) and
*Painted* (the same map, flat). It changes at once, in the field or on
the title screen, and is kept in `user://settings.cfg` (`[graphics] view`).
A new player starts in HD-2D; a saved choice always wins.

## The one rule

The 2D game stays the game. Movement, collision, triggers, NPCs, dialogue,
battle timing, HUD and saves all run in the same 2D nodes in both views. The
HD-2D view only reads them and draws them again in 3D, so nothing can play
differently. Never put a rule, a timer or a position that matters in
`scripts/hd2d/`.

## The map

`WorldLocation.refresh_view()` adds an `Hd2dWorld`. It hides the flat map with
a canvas layer (`HIDDEN`) and builds:

| Part | Script | What |
| --- | --- | --- |
| Scale and light tables | `hd2d.gd` | 1 tile = 1 unit, `Hd2d.place()`, light by time of day and by room |
| Ground | `hd2d_ground.gd` | the painted terrain on low hills, water, steps |
| Growth | `hd2d_growth.gd` | grass that parts around walkers, extra woods past the edge of the map |
| Rooms | `hd2d_room.gd` | floor, walls, wall tops, light through the windows |
| Props | `hd2d_prop.gd` | cards, trees with depth, solid blocks cut to the drawing |
| People | `hd2d_actor.gd` | every walker's current 2D frame |
| Air | `hd2d_air.gd` | sun, lamps, haze, motes |
| Camera | `hd2d_lens.gd` | follows the 2D camera; far and near blur on High |

Two rules keep it playable, and `hd2d_smoke` checks both on every map: no
added tree stands in front of ground Kai can walk on, and a building only goes
back as far as it can without covering someone the painted map shows.

## The battle

`BattleStage.build_background()` raises an `Hd2dArena` behind the fighters.
Fighters, effects and HUD stay 2D. A painted plate is cut into pieces that
stand at their own distance and line up into exactly the plate that was
painted; Civara's battlefields are built from the map's own houses. The lens
follows the 2D battle camera so that the fighters' plane matches it to a
twentieth of a pixel, while the houses behind and the leaves in front move by
their distance. Fighters throw real shadows, and blows light the stage.

## Adding things

- **A prop** in `environment.json`: run `python tools/build_hd2d_props.py`. It
  is a solid block unless its name is in one of the lists at the top of that
  file. A drawing that already shows its own top (a table, a chest) belongs in
  `CARDS`.
- **A battle plate**: add its pieces to `SETS` in
  `tools/build_battle_sets.py`, run it, and look at the cuts with
  `--sheet out.png`. A plate without a set is shown painted.
- **A map** needs nothing.

After either tool: `godot --headless --path game --import`.

## Presets

High: full distance blur, sharpest edges and shadows, thickest grass, every
mote. Medium: a cheaper blur, half the grass and motes. Low: no blur or edge
smoothing, little grass. Measured on an RTX 2070 at 1280x720, the
dearest map (Greymere) takes 2.5 ms a frame on High against 2.2 ms painted.

## Checks

    godot --headless --path game res://scenes/tools/hd2d_smoke.tscn
    python -m pytest tests/test_hd2d_view.py
    godot --path game res://scenes/tools/perf_probe.tscn -- view=hd2d preset=high
