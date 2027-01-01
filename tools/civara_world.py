"""Civara's Accord Quarter (Chapter One); compiled by build_greymere_world.py.

The north road arrives at the forecourt, which connects the Registry and the Provisioner
and the Classification Hall,
where Kai's Crest answers all six patterns, the player stabilises one, and
an Avelan assessor of the same class tests it. The southern road leads back to Greymere.
East of the forecourt the Grand Forum opens in Chapter Two (civara_trial_world.py).
"""

from build_greymere_world import entrance, house_chest, npc, prop, rect, spawn

# "%" is paved ground nobody walks: the yards behind a street front.
CITY_BLOCKED = ["#", "~", "_", "%"]


def terrace(grid, x, width, depth, back, y, gap=()):
    """The city goes on behind the street: paved yards, a second row of
    houses that fills the gaps in the shade of the first, and the roofs of a
    third behind those."""
    rect(grid, x, 0, width, depth, "%")
    names = ["house_dusk", "house_cream", "house_ochre_m", "house_sky_m", "house_chalk", "house_rose_m"]
    far = [prop(names[i % len(names)], at, y - 2, shade="#4c526c")
           for i, at in enumerate(range(x + 1, x + width - 1, 3)) if at not in gap]
    return far + [prop(name, at, y, shade="#79809c") for name, at in back]


def city_edge(grid, depth):
    """A city ends in clipped hedges on its own paving, not in a forest.

    `grid`'s border becomes paving nobody walks, and the hedges that close the
    street off along its sides and foot are returned. `depth` is the first row
    of the street, below the house fronts."""
    for row in grid:
        row[:] = ["%" if cell == "#" else cell for cell in row]
    height, width = len(grid), len(grid[0])

    def street(x, y):
        return 0 <= x < width and 0 <= y < height and grid[y][x] not in CITY_BLOCKED

    hedges = []
    for first, inward in ((0, 1), (width - 1, -1)):
        for y in range(depth + 1, height - 1, 2):
            x = first
            while 0 <= x < width and grid[y][x] == "%":
                x += inward
            if x != first and street(x, y):
                hedges.append(prop("hedge", x - 2 * inward, y))
    for y in range(depth + 1, height):
        for x in range(1, width - 1, 3):
            if all(street(at, y - 1) and grid[y][at] == "%" for at in (x - 1, x, x + 1)):
                hedges.append(prop("hedge", x, y))
    return hedges


CLASSES = ["warrior", "guardian", "mage", "sorcerer", "assassin", "neutral"]


def civic_interior(location_id, title, return_spawn, props, npcs, interactions, style="candlelit"):
    grid = [["_" for _ in range(22)] for _ in range(14)]
    rect(grid, 2, 1, 18, 12, "#")
    rect(grid, 3, 3, 16, 9, "w")
    rect(grid, 10, 11, 2, 1, ":")
    exit_doors = [dict(entrance(location_id, x, 12, "civara_forecourt", "entrance"), destination_spawn=return_spawn, verb="Leave")
                  for x in (10, 11)]
    return {
        "id": location_id,
        "name": title,
        "subtitle": "Civara",
        "scene": f"res://scenes/overworld/{location_id}.tscn",
        "rows": ["".join(row) for row in grid],
        "interior": True,
        "music_id": "civara",
        "ambience_id": "interior",
        "painted_interior": {"style": style},
        "props": [item if item["asset"] in ("interior_plant", "wall_door") else dict(item, align_to_footprint=True) for item in props],
        "npcs": npcs,
        "spawn_points": {"entrance": spawn(10, 10, (0, -1))},
        "doors": exit_doors,
        "interactions": interactions,
        "lights": [{"tile": [5, 4], "color": "warm"}, {"tile": [16, 4], "color": "warm"}],
        "recovery": {"location": "civara_hall", "spawn": "entrance"},
    }


def add_civara(locations):
    width, height = 30, 24
    grid = [["." for _ in range(width)] for _ in range(height)]
    rect(grid, 0, 0, width, 2, "#")
    rect(grid, 0, height - 2, width, 2, "#")
    rect(grid, 0, 0, 2, height, "#")
    rect(grid, width - 2, 0, 2, height, "#")
    # One paved civic square before the Hall, planted edges either side, and
    # the street that runs east to the Grand Forum.
    rect(grid, 4, 8, 22, 14, ":")
    rect(grid, 14, 21, 3, 3, ":")
    rect(grid, 26, 11, 4, 3, ":")
    behind = terrace(grid, 5, 20, 8, [("house_cream", 5), ("house_dusk_m", 11), ("house_sky_m", 19), ("house_sage", 25)], 6)
    edge = city_edge(grid, 8)
    lamps = [(5, 11), (12, 10), (18, 10), (25, 10), (6, 19), (24, 19)]
    forecourt = {
        "id": "civara_forecourt",
        "name": "CIVARA",
        "subtitle": "The Classification Hall forecourt",
        "scene": "res://scenes/overworld/civara_forecourt.tscn",
        "rows": ["".join(r) for r in grid],
        "music_id": "civara",
        "ambience_id": "civara",
        "interior": False,
        "painted": {"path_symbols": ":%", "path_material": "paving"},
        "blocked_symbols": CITY_BLOCKED,
        "facades": 8,
        "props": behind + [prop("classification_hall", 15, 8), prop("house_rose", 8, 8), prop("house_ochre_m", 22, 8),
                  prop("notice", 9, 12), prop("stall_crimson", 22, 16), prop("barrels", 26, 9), prop("barrels", 4, 9)]
        + [prop("crest_lamp", x, y) for x, y in lamps]
        + [prop("standard", x, 9) for x in (11, 19)]
        + [prop("hedge", x, y) for x, y in [(6, 15), (6, 17), (23, 20), (9, 21), (20, 21)]] + edge,
        "npcs": [
            # The Clerk is lent to the Accord Hall for Trial week.
            dict(npc("Avelan Clerk", "clerk", "civara_clerk", 13, 10, (0, 1)), show_if=["stage<festival"]),
            dict(npc("Warden Almyra", "elara", "almyra_civara", 18, 11, (-1, 0)), show_if=["!civara_assessment_won", "stage<festival"]),
            # The first morning of the Trial, until Kai goes on to the Forum.
            dict(npc("Warden Almyra", "elara", "ch2_almyra_square", 18, 11, (-1, 0)), show_if=["stage>=festival", "!seen_ch2_forum"]),
            dict(npc("Liora Sen", "mira", "ch2_liora_square", 25, 13, (-1, 0)), show_if=["stage>=festival", "!seen_ch2_forum"]),
            npc("Stall Keeper", "visitor_lad", "civara_stall", 25, 16),
            npc("City Guard", "city_guard", "civara_forum_guard", 26, 10, (0, 1)),
        ],
        "spawn_points": {
            "entrance": spawn(15, 20, (0, -1)),
            "hall_return": spawn(15, 9, (0, 1)),
            "registry_return": spawn(8, 9),
            "provisioner_return": spawn(22, 9),
            "forum_return": spawn(27, 12, (-1, 0)),
        },
        "doors": [
            entrance("hall", 15, 8, "civara_hall", "hall_return"),
            entrance("registry", 8, 8, "civara_registry", "registry_return"),
            entrance("provisioner", 22, 8, "civara_provisioner", "provisioner_return"),
        ],
        "exits": [{
            "tiles": [[x, 23] for x in range(14, 17)],
            "direction": [0, 1],
            "destination_location": "greymere",
            "destination_spawn": "civara_road",
            "transition_type": "fade",
            "verb": "Return",
            "marker": True,
        }, {
            "tiles": [[29, y] for y in (11, 12, 13)],
            "direction": [1, 0],
            "destination_location": "civara_forum",
            "destination_spawn": "west",
            "transition_type": "fade",
            "verb": "Enter",
            "marker": True,
            "steps": False,
            "show_if": ["seen_ch2_forecourt"],
        }],
        "interactions": [
            {"tile": [9, 12], "verb": "Read",
             "text": "CLASSIFICATION HALL. Registrants report to the clerk. Resonance testing in order of arrival. No Crest demonstrations in the forecourt."},
            {"tile": [22, 16], "verb": "Browse", "kind": "shop", "shop_title": "FORECOURT STALL"},
            {"tile": [21, 16], "verb": "Browse", "kind": "shop", "shop_title": "FORECOURT STALL"},
        ],
        "lights": [{"tile": [x, y], "color": "crest"} for x, y in lamps],
        "recovery": {"location": "civara_hall", "spawn": "entrance"},
        "hud_name": "CIVARA",
        "triggers": [
            {"id": "civara_arrive", "dialogue": "civara_arrive"},
            {"id": "ch2_forecourt", "dialogue": "ch2_forecourt", "show_if": ["seen_ch2_wake"]},
            # The Forum is being dressed for Trial week until Chapter Two.
            {"id": "civara_forum_shut", "dialogue": "civara_forum_shut", "area": [27, 11, 1, 3], "once": False,
             "show_if": ["!seen_ch2_forecourt"], "step_back": [-1, 0]},
        ],
        "battle_background": {
            "rows": [":" * 20] * 9,
            "props": [prop("classification_hall", 10, 3), prop("house_rose", 3, 3), prop("house_ochre_m", 15, 3)]
            + [prop("crest_lamp", x, 4) for x in (6, 14)],
        },
    }
    locations["civara_forecourt"] = forecourt

    grid = [["_" for _ in range(22)] for _ in range(14)]
    rect(grid, 1, 1, 20, 12, "#")
    rect(grid, 2, 3, 18, 9, "w")
    rect(grid, 10, 11, 2, 1, ":")
    hall = {
        "id": "civara_hall",
        "name": "CLASSIFICATION HALL",
        "subtitle": "Civara",
        "scene": "res://scenes/overworld/civara_hall.tscn",
        "rows": ["".join(r) for r in grid],
        "interior": True,
        "music_id": "civara",
        "ambience_id": "interior",
        "painted_interior": {"style": "civic"},
        "props": [prop("desk", 10, 5), prop("books", 4, 4), prop("books", 17, 4), prop("table", 15, 9), prop("desk", 5, 9)],
        "npcs": [
            dict(npc("Liora Sen", "mira", "liora_hall", 15, 7, (-1, 0)), show_if=["stage<festival"]),
            dict(npc("Assessor", "assessor", "assessor_hall", 6, 6, (1, 0)), show_if=["!civara_assessment_won", "stage<festival"]),
            # The evening after: where Chapter Two begins.
            dict(npc("Warden Almyra", "elara", "ch2_lodging", 12, 8, (-1, 0)), show_if=["stage>=complete", "stage<festival"]),
            dict(npc("Assessor", "assessor", "", 6, 6, (1, 0)), show_if=["stage>=festival"],
                 text="I'm still finding bruises. Don't apologise. I've put them in the file."),
        ],
        "spawn_points": {"entrance": spawn(10, 10, (0, -1))},
        "doors": [{"building_id": "civara_hall", "tile": [10, 12], "destination_location": "civara_forecourt",
                   "destination_scene": "res://scenes/overworld/civara_forecourt.tscn", "destination_spawn": "hall_return",
                   "return_spawn": "entrance", "locked": False, "locked_dialogue_id": "locked_door",
                   "transition_type": "fade", "verb": "Leave"}],
        "interactions": [
            {"tile": [5, 9], "verb": "Rest", "kind": "recovery", "spawn": "entrance",
             "text": "A bench for registrants. You sit. Nobody tells you to stand."},
            {"tile": [17, 4], "verb": "Read",
             "text": "Six resonance patterns, six columns in a ledger. In every row but one, a single column is ticked."},
        ],
        "lights": [{"tile": [5, 4], "color": "warm"}, {"tile": [15, 8], "color": "warm"}],
        "recovery": {"location": "civara_hall", "spawn": "entrance"},
        # The assessment is fought in the Hall itself (the opening's hall plate).
        "battle_backdrop": "res://assets/battle/backgrounds/civara_hall.webp",
        "battle_backdrop_tint": "#b6bece",
        "triggers": [
            {"id": "civara_classification", "dialogue": "civara_classification", "once": False,
             "show_if": ["!civara_classified"]},
            {"id": "civara_assess_retry", "dialogue": "civara_assess_retry", "once": False,
             "show_if": ["civara_classified", "!civara_assessment_won"]},
            {"id": "civara_after", "dialogue": "civara_after", "show_if": ["civara_assessment_won"]},
            {"id": "ch2_lodging", "dialogue": "ch2_lodging", "show_if": ["stage>=complete", "stage<festival"]},
        ],
    }
    locations["civara_hall"] = hall

    registry = locations["civara_registry"] = civic_interior(
        "civara_registry", "PUBLIC REGISTRY", "registry_return",
        [prop("wall_door", 12, 2), prop("books", 4, 4), prop("books", 14, 4), prop("books", 17, 4), prop("interior_plant", 6, 3), prop("desk", 10, 5), prop("desk", 5, 9),
         prop("table", 15, 9), prop("interior_plant", 3, 11), prop("interior_plant", 18, 11)],
        [npc("Registry Clerk", "registrar", "civara_registry_clerk", 10, 7),
         npc("Waiting Courier", "courier", "civara_registry_courier", 15, 7, (-1, 0))],
        [{"tile": [5, 9], "verb": "Read",
          "text": "A custody form in triplicate. One copy for the Hall, one for the Warden, and one stamped DO NOT RELEASE."}],
        style="civic",
    )
    # The room upstairs, lent to people the Registry has not decided about.
    registry["doors"].append(dict(entrance("registry_room", 12, 2, "registry_room", "room_return"), verb="Go up",
                                  locked_dialogue_id="civara_upstairs", show_if=["stage>=festival"]))
    registry["spawn_points"]["room_return"] = spawn(12, 3)
    locations["civara_provisioner"] = civic_interior(
        "civara_provisioner", "PROVISIONER", "provisioner_return",
        [prop("crates", 4, 4), prop("crates", 7, 4), prop("counter", 10, 5), prop("barrels", 12, 4), prop("barrels", 13, 5),
         prop("jars", 15, 4), prop("barrels", 17, 3), prop("barrels", 18, 3), prop("barrels", 18, 4), prop("table", 15, 9), prop("crates", 4, 11), prop("interior_plant", 18, 11)],
        # She serves at the end of her counter, boxed in by her own stock.
        [npc("Provisioner", "provisioner", "civara_provisioner_keeper", 12, 5),
         npc("Visiting Duelist", "visiting_duelist", "civara_provisioner_duelist", 15, 7, (-1, 0))],
        [{"tile": [10, 5], "verb": "Browse", "kind": "shop", "shop_title": "CIVARA PROVISIONER"},
         {"tile": [9, 5], "verb": "Browse", "kind": "shop", "shop_title": "CIVARA PROVISIONER"},
         {"tile": [15, 9], "verb": "Inspect",
          "text": "Padded cases for glass tonic bottles, with an extra slot for a signed travel permit."}],
    )
    store = locations["civara_provisioner"]
    house_chest(store["props"], store["interactions"], 4, 8, "provisioner_chest_opened",
                "Supplies set aside for travelling duelists. The label says: ONE EACH.", {"items": {"hi_potion": 1}})
    store["props"][-1]["align_to_footprint"] = True
