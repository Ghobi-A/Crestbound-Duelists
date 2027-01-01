"""Civara in Trial week (Chapter Two, Phase 0); compiled by build_greymere_world.py.

From the room the Registry lends Kai, through the Grand Forum to the Accord
Hall where he registers, to the Trial yard where he is examined, the Lodge
where he spends the night, and the gate of the Crossing at dawn. Lower Civara,
down the Forum's steps, is optional. The story itself is data:
game/data/dialogue/chapter_two.json.
"""

from build_greymere_world import entrance, house_chest, npc, prop, rect, spawn
from civara_world import CITY_BLOCKED, terrace

PAVED = {"path_symbols": ":^%", "path_material": "paving"}
CREST = "crest"
REST = {"location": "candidates_lodge", "spawn": "entrance"}


def _grid(width, height, border=2):
    grid = [["." for _ in range(width)] for _ in range(height)]
    for x, y, w, h in [(0, 0, width, border), (0, height - border, width, border),
                       (0, 0, border, height), (width - border, 0, border, height)]:
        rect(grid, x, y, w, h, "#")
    return grid


def _rows(grid):
    return ["".join(row) for row in grid]


def _resident(name, sprite, x, y, text, facing=(0, 1), **when):
    """Someone with one thing to say."""
    return dict(npc(name, sprite, "", x, y, facing), text=text, **when)


def _exit(tiles, direction, destination, spawn_id, verb="Travel", **extra):
    return dict(tiles=tiles, direction=list(direction), destination_location=destination, destination_spawn=spawn_id,
                transition_type="fade", verb=verb, marker=True, steps=False, **extra)


# Each district's track; docs/MUSIC_CHAPTER_02.md has the prompts and the
# stand-ins that play until a track is delivered.
MUSIC = {"registry_room": "lodge_night", "candidates_lodge": "lodge_night", "accord_hall": "accord_hall",
         "civara_forum": "civara_festival", "trial_yard": "trial_yard", "crossing_gate": "lower_civara",
         "lower_civara": "lower_civara"}


def _place(location_id, name, subtitle, grid, **fields):
    place = {
        "id": location_id, "name": name, "subtitle": subtitle, "hud_name": name,
        "scene": f"res://scenes/overworld/{location_id}.tscn", "rows": _rows(grid), "interior": False,
        "music_id": MUSIC.get(location_id, "civara"), "ambience_id": "civara", "props": [], "npcs": [], "spawn_points": {}, "doors": [],
        "exits": [], "interactions": [], "lights": [], "triggers": [], "recovery": dict(REST),
    }
    place.update(fields)
    return place


def _lamps(tiles):
    return [prop("crest_lamp", x, y) for x, y in tiles], [{"tile": [x, y], "color": CREST} for x, y in tiles]


# --- rooms ---------------------------------------------------------------

def _room(location_id, name, subtitle, left, width, props, npcs, interactions, door_to, door_spawn, lights,
          height=14, style="candlelit", **fields):
    """An interior on a 22-wide canvas: back wall two rows, floor from row 3,
    the way out under the doormat."""
    canvas = max(22, left + width + 1)
    grid = [["_" for _ in range(canvas)] for _ in range(height)]
    rect(grid, left, 1, width, height - 2, "#")
    rect(grid, left + 1, 3, width - 2, height - 5, "w")
    mat = canvas // 2 - 1
    rect(grid, mat, height - 3, 2, 1, ":")
    doors = [dict(entrance(location_id, x, height - 2, door_to, "entrance"), destination_spawn=door_spawn, verb="Leave")
             for x in (mat, mat + 1)]
    return _place(
        location_id, name, subtitle, grid, interior=True, ambience_id="interior", painted_interior={"style": style},
        props=[item if item["asset"] in ("interior_plant", "partition", "wall_door") else dict(item, align_to_footprint=True) for item in props],
        npcs=npcs, interactions=interactions, doors=doors,
        spawn_points={"entrance": spawn(mat, height - 4, (0, -1))},
        lights=[{"tile": [x, y], "color": "warm"} for x, y in lights], **fields)


def _registry_room():
    room = _room(
        "registry_room", "THE BORROWED ROOM", "Public Registry, upstairs", 5, 12,
        [prop("bed", 8, 5), prop("books", 14, 4), prop("table", 13, 8), prop("interior_plant", 10, 3),
         prop("interior_plant", 15, 10), prop("jars", 8, 10)],
        [],
        [{"tile": [8, 5], "verb": "Inspect",
          "text": "The bed is narrow and very clean. A card on the pillow says GUESTS, and somebody has added a question mark."},
         {"tile": [14, 4], "verb": "Inspect",
          "text": "Forty years of bound returns. Somebody has pressed a flower in Births, Deaths and Irregularities."},
         {"tile": [13, 8], "verb": "Inspect",
          "text": "Your classification papers. SOVEREIGN-CLASS ANOMALY, UNBONDED. Underneath, in smaller print: PETITION HELD."},
         {"tile": [8, 10], "verb": "Inspect",
          "text": "A jug, a basin and a towel. The towel is embroidered PROPERTY OF."}],
        "civara_registry", "room_return", [(12, 4), (8, 9)],
        triggers=[{"id": "ch2_wake", "dialogue": "ch2_wake", "show_if": ["stage>=festival"]}])
    room["spawn_points"]["bed"] = spawn(9, 6, (0, 1))
    room["recovery"] = {"location": "registry_room", "spawn": "bed"}
    return room


def _accord_hall():
    return _room(
        "accord_hall", "ACCORD HALL", "The Veiled Accord keeps its books here", 1, 24,
        [prop("crest_case", 5, 6), prop("crest_case", 9, 6), prop("reception", 13, 7), prop("books", 18, 4),
         prop("desk", 20, 9), prop("table", 5, 12), prop("books", 21, 4),
         prop("interior_plant", 2, 4), prop("interior_plant", 23, 12), prop("interior_plant", 2, 13), prop("interior_plant", 23, 5)],
        [
            npc("Avelan Clerk", "clerk", "ch2_register", 15, 7, (0, 1)),
            npc("Provost Rusk", "rusk", "ch2_rusk", 18, 9, (-1, 0)),
            dict(npc("Liora Sen", "mira", "ch2_medical", 8, 12, (-1, 0)), show_if=["!medical_done"]),
            dict(npc("Applicant", "visitor_lass", "ch2_applicant", 7, 8, (0, -1)), show_if=["stage<practicals"]),
            _resident("Hall Attendant", "city_guard", 3, 7,
                      "One at a time, hands open, nothing in your pockets. If it answers, you'll know. People always ask how they'll know. They know.", (0, 1)),
            _resident("Farm Hand", "visitor_lad", 10, 10,
                      "Eleven days' walk. My gran came in her year and nothing answered, so she had a look at the fountain and went home. She still talks about the fountain.", (0, -1),
                      show_if=["stage<duel"]),
            _resident("Nervous Father", "merchant", 10, 12,
                      "My daughter's in the queue. I keep hoping it answers. Then I read the notice about what happens if she's certified and I hope the other thing.", (0, -1),
                      show_if=["stage<duel"]),
        ],
        [{"tile": [5, 6], "verb": "Look", "dialogue": "ch2_trays"},
         {"tile": [9, 6], "verb": "Look", "dialogue": "ch2_trays"},
         {"tile": [18, 4], "verb": "Read", "kind": "lore", "lore": "accord_ranks",
          "text": "A framed schedule hangs beside the shelves, in letters large enough to read from the queue."},
         {"tile": [21, 4], "verb": "Read", "kind": "lore", "lore": "accord_surrender",
          "text": "One volume is on a chain. It falls open at a page a great many people have wanted to read."},
         {"tile": [20, 9], "verb": "Inspect",
          "text": "The Provost's desk. Two trays, IN and HELD. The second one is taller. A single folded form is kept under the glass, face down."}],
        "civara_forum", "accord_return", [(5, 7), (13, 7), (20, 8), (5, 11)],
        height=16, style="civic",
        triggers=[{"id": "ch2_answering", "dialogue": "ch2_answering", "show_if": ["seen_ch2_forum"]}])


def _candidates_lodge():
    lodge = _room(
        "candidates_lodge", "CANDIDATES' LODGE", "Beds for four hundred. Hooks for nine.", 1, 20,
        [prop("hearth", 6, 4), prop("books", 10, 4), prop("table", 7, 8), prop("counter", 4, 11), prop("partition", 13, 7),
         prop("bed", 15, 5), prop("bed", 18, 5), prop("bed", 15, 10), prop("weapon_rack", 8, 11),
         prop("interior_plant", 2, 4), prop("interior_plant", 12, 3)],
        [
            dict(npc("Rin", "rin", "ch2_night_rin", 9, 8, (-1, 0)), show_if=["stage>=lodge_night", "stage<crossing"]),
            _resident("Lodge Keeper", "lodge_keeper", 3, 9,
                      "Boots off, blades on the rack, no duels indoors. Breakfast is before you'd like it to be.", (0, 1)),
            _resident("Off-duty Duelist", "visitor_duelist", 11, 6,
                      "I was certified six years ago. I still come back for Trial week. Nobody will ever look at you again the way this city does tonight.", (-1, 0),
                      show_if=["stage<lodge_night"]),
            dict(npc("Marek", "marek", "ch2_marek", 5, 6, (0, 1)), show_if=["stage>=lodge_night", "stage<crossing"]),
        ],
        [{"tile": [6, 4], "verb": "Warm hands",
          "text": "The fire is real. The one in the next grate is Crest-fire, blue and very tidy, and nobody sits by it."},
         {"tile": [10, 4], "verb": "Read",
          "text": "Past candidates have written in the back of every book. Mostly names. Mostly a year. One says: GO HOME WHILE IT IS STILL YOUR IDEA."},
         {"tile": [15, 5], "verb": "Rest", "dialogue": "ch2_bed"},
         {"tile": [15, 10], "verb": "Rest", "dialogue": "ch2_bed"},
         {"tile": [18, 5], "verb": "Inspect",
          "text": "Somebody has folded this blanket with military corners. There is a name-card on the pillow, turned to the wall."}],
        "trial_yard", "lodge_return", [(6, 5), (7, 7), (17, 4)],
        triggers=[{"id": "ch2_night", "dialogue": "ch2_night", "show_if": ["stage>=lodge_night", "stage<crossing"]}])
    house_chest(lodge["props"], lodge["interactions"], 18, 10, "lodge_chest_opened",
                "Things past candidates left behind. A note is pinned inside the lid: IF YOU NEED IT, IT WAS ALWAYS YOURS.",
                {"items": {"hi_potion": 1, "smelling_salts": 1}})
    lodge["props"][-1]["align_to_footprint"] = True
    lodge["recovery"] = {"location": "candidates_lodge", "spawn": "entrance"}
    return lodge


# --- the Grand Forum -----------------------------------------------------

def _forum():
    grid = _grid(40, 29)
    rect(grid, 1, 8, 37, 1, ":")
    rect(grid, 2, 9, 36, 16, ":")
    rect(grid, 0, 11, 40, 3, ":")
    behind = terrace(grid, 1, 37, 8, [("house_dusk", 2), ("house_rose", 7), ("house_ochre_m", 12), ("house_sage", 26),
                                      ("house_chalk", 31), ("house_rose_m", 38)], 6)
    # Planted beds either side of the fountain.
    for x in (11, 25):
        rect(grid, x, 16, 4, 5, ".")
    # The terrace ends above the canal; steps go down to Lower Civara.
    rect(grid, 0, 25, 40, 1, ":")
    rect(grid, 0, 26, 40, 3, "~")
    rect(grid, 30, 26, 3, 3, "^")
    lamps, lights = _lamps([(4, 10), (13, 11), (25, 11), (35, 10), (4, 21), (10, 22), (28, 22), (36, 21)])
    houses = [("house_ochre", 4), ("house_sage_m", 6), ("house_chalk_m", 9),
              ("house_sky", 28), ("house_dusk", 33), ("house_cream", 36)]
    return _place(
        "civara_forum", "GRAND FORUM", "Civara, in Trial week", grid,
        painted=dict(PAVED), facades=9, blocked_symbols=CITY_BLOCKED,
        props=behind + [prop(name, x, 8) for name, x in houses]
        + [prop("accord_hall", 19, 9), prop("tree", 14, 8), prop("tree", 25, 8)]
        + [prop("fountain", 19, 18), prop("stall_badges", 7, 15), prop("stall_green", 7, 20), prop("stall_crimson", 32, 19),
           prop("odds_board", 31, 13), prop("notice", 28, 12)]
        + [prop("tree", x, 19) for x in (13, 27)] + [prop("hedge", x, 20) for x in (13, 27)]
        + [prop("hedge", x, 16) for x in (12, 26)]
        + [prop("standard", x, 11) for x in (15, 23)]
        + [prop("balustrade", x, 25) for x in (1, 4, 7, 10, 13, 16, 19, 22, 25, 28, 34, 37)]
        + [prop("barrels", x, y) for x, y in [(10, 9), (29, 9), (5, 17), (34, 16)]]
        + [prop("crates", 36, 18)]
        + [prop("bunting", 8, 4), prop("bunting", 31, 4)]
        + lamps,
        npcs=[
            dict(npc("Liora Sen", "mira", "ch2_liora_forum", 17, 11, (0, 1)), show_if=["stage<registration"]),
            npc("Badge Seller", "seller", "ch2_badges", 10, 15),
            npc("Card Collector", "card_child", "ch2_cards", 16, 21, (1, 0)),
            npc("Odds Keeper", "visitor_trader", "ch2_odds", 33, 13, (-1, 0)),
            dict(npc("Orsolo Agent", "orsolo_agent", "ch2_sponsor", 24, 15, (-1, 0)), show_if=["stage<lodge_night"]),
            _resident("City Guard", "city_guard", 28, 24,
                      "Steps down to Lower Civara. Nothing festive that way unless you're fond of laundry.", (0, -1)),
            _resident("Visitor from Solharbor", "visitor_lady", 21, 22,
                      "In Solharbor we'd have sold the fountain by now. Very handsome, though. What does it earn?", (0, -1)),
            _resident("Belgrave Officer", "visitor_duelist", 11, 12,
                      "At home we parade ours in ranks. Here they put them on a poster. I'm told the poster is the kinder one.", (0, 1)),
            _resident("Lamplighter", "lamplighter", 5, 11,
                      "Crest-fire. Never needs oil, never blows out. There's a bearer at the end of every street keeping his row lit. It's honest work. Don't ask him about holidays.", (0, 1)),
            _resident("Festival-goer", "visitor_lass", 14, 14,
                      "We come every year! I had a favourite once. She was certified and then she was posted somewhere, and nobody at the stall could tell me where.", (1, 0)),
            # He said he'd see Kai right (tools/greymere_story_world.py, _add_other_end).
            dict(npc("Hobb", "visitor_duelist", "hobb_civara", 31, 18, (-1, 0)), show_if=["hobb_walked"]),
            _resident("Small Boy", "child", 22, 20,
                      "I'm going to be S-rank. I've already got the gloves.", (0, 1)),
        ],
        spawn_points={
            "west": spawn(1, 12, (1, 0)), "entrance": spawn(1, 12, (1, 0)), "accord_return": spawn(19, 10),
            "east": spawn(38, 12, (-1, 0)), "steps": spawn(31, 26, (0, -1)),
        },
        doors=[entrance("accord", 19, 9, "accord_hall", "accord_return")],
        exits=[
            _exit([[0, y] for y in (11, 12, 13)], (-1, 0), "civara_forecourt", "forum_return", "Return"),
            _exit([[39, y] for y in (11, 12, 13)], (1, 0), "trial_yard", "west", "Enter", show_if=["medical_done"]),
            _exit([[x, 28] for x in (30, 31, 32)], (0, 1), "lower_civara", "steps", "Enter"),
        ],
        interactions=[
            {"tile": [7, 15], "verb": "Look", "dialogue": "ch2_badges"},
            {"tile": [6, 15], "verb": "Look", "dialogue": "ch2_badges"},
            {"tile": [31, 13], "verb": "Read", "dialogue": "ch2_odds"},
            {"tile": [30, 13], "verb": "Read", "dialogue": "ch2_odds"},
            {"tile": [7, 20], "verb": "Browse", "kind": "shop", "shop_title": "THE GREEN AWNING"},
            {"tile": [6, 20], "verb": "Browse", "kind": "shop", "shop_title": "THE GREEN AWNING"},
            {"tile": [32, 19], "verb": "Look",
             "text": "Prudentian lenses, Veritas inks and a tray of the First Warden's fingernails, slightly used."},
            {"tile": [31, 19], "verb": "Look",
             "text": "Prudentian lenses, Veritas inks and a tray of the First Warden's fingernails, slightly used."},
            {"tile": [28, 12], "verb": "Read", "kind": "lore", "lore": "civara_districts",
             "text": "A map of the city, painted on enamel. YOU ARE HERE has been worn away by fingers."},
            {"tile": [4, 8], "verb": "Read",
             "text": "A glover's. The gloves in the window are signed by three champions. The signatures are printed."},
            {"tile": [6, 8], "verb": "Read",
             "text": "LODGINGS. A card in the window: NO CANDIDATES. Under it, in the same hand: CERTIFIED DUELISTS HALF PRICE."},
            {"tile": [28, 8], "verb": "Read",
             "text": "OFFICE OF THE HOUSE OF ORSOLO. Sponsorship by appointment. The brass has been polished until the words are going."},
            {"tile": [36, 8], "verb": "Read",
             "text": "A bookshop. The whole window is one title: SO YOUR CHILD HAS BEEN ANSWERED."},
        ]
        # The basin, from any side.
        + [{"tile": [x, y], "verb": "Look",
            "text": "Coins on the bottom, more silver than copper. Greymere would have fished it out by supper."}
           for x in range(17, 22) for y in range(16, 20) if x in (17, 21) or y in (16, 19)],
        lights=lights,
        triggers=[
            {"id": "ch2_forum", "dialogue": "ch2_forum", "show_if": ["stage>=festival"]},
            {"id": "ch2_yard_shut", "dialogue": "ch2_yard_shut", "area": [37, 11, 1, 3], "once": False,
             "show_if": ["!medical_done"], "step_back": [-1, 0]},
        ])


# --- the Trial yard ------------------------------------------------------

def _trial_yard():
    grid = _grid(38, 28)
    rect(grid, 2, 8, 34, 18, ":")
    rect(grid, 0, 11, 38, 3, ":")
    behind = terrace(grid, 2, 34, 8, [("house_sage", 3), ("house_cream", 13), ("house_ochre", 20), ("house_sky", 35)], 6)
    # Planted corners behind the ring, where the crowd stands.
    for x in (2, 31):
        rect(grid, x, 21, 5, 4, ".")
    lamps, lights = _lamps([(3, 10), (13, 10), (35, 10), (9, 23), (29, 23)])
    before_night = ["stage<lodge_night"]
    return _place(
        "trial_yard", "TRIAL YARD", "Duelist Quarter", grid,
        painted=dict(PAVED), facades=8, blocked_symbols=CITY_BLOCKED,
        props=behind + [prop("candidates_lodge", 8, 8), prop("house_chalk", 16, 8), prop("crown_arena", 25, 8), prop("house_rose_m", 32, 8),
               prop("tree", 19, 7), prop("trial_ring", 19, 19)]
        + [prop("weapon_rack", 11, 11), prop("weapon_rack", 32, 14)]
        + [prop("training_dummy", x, y) for x, y in [(5, 15), (8, 15), (5, 19), (8, 19)]]
        + [prop("standard", x, y) for x, y in [(12, 15), (26, 15), (12, 23), (26, 23), (20, 10), (30, 10)]]
        + [prop("balustrade", x, 25) for x in range(3, 35, 3)]
        + [prop("tree", 5, 24), prop("tree", 33, 24), prop("hedge", 9, 24), prop("hedge", 29, 24)]
        + [prop("barrels", x, y) for x, y in [(12, 9), (35, 18)]] + [prop("crates", 34, 18)]
        + [prop("bunting", 16, 4), prop("bunting_short", 32, 4)]
        + lamps,
        npcs=[
            dict(npc("Marshal Garrick", "garrick", "ch2_garrick", 19, 14, (0, 1)), show_if=["stage<crossing"]),
            # Kai first meets Rin in the arena's stands.
            dict(npc("Rin", "rin", "ch2_rin", 14, 13, (0, 1)), show_if=["stage>=practicals", *before_night]),
            dict(npc("Lucien Voss", "lucien", "ch2_lucien", 24, 12, (-1, 0)), show_if=before_night),
            dict(npc("Severin", "severin", "ch2_severin", 29, 11, (0, -1)), show_if=before_night),
            dict(npc("Marek", "marek", "ch2_marek", 10, 18, (-1, 0)), show_if=before_night),
            dict(npc("Dagny", "dagny", "ch2_dagny", 6, 17, (0, 1)), show_if=before_night),
            dict(npc("Sorrel", "sorrel", "ch2_sorrel", 30, 21, (0, -1)), show_if=before_night),
            dict(npc("Evander Loring", "evander", "ch2_evander", 29, 16, (1, 0)), show_if=before_night),
            dict(npc("Liora Sen", "mira", "ch2_liora_yard", 16, 11, (0, 1)), show_if=["seep_closed", *before_night]),
            _resident("Autograph Hunter", "visitor_lady", 22, 11,
                      "Are you anyone yet? No? Sign it anyway. I've a cousin who sold one of these for a horse.", (0, 1), show_if=before_night),
            _resident("Yard Steward", "city_guard", 34, 12,
                      "The road to the Crossing opens at first bell tomorrow. Until then it's a wall with a good view.", (-1, 0),
                      show_if=["stage<crossing"]),
        ],
        spawn_points={
            "west": spawn(1, 12, (1, 0)), "entrance": spawn(1, 12, (1, 0)), "lodge_return": spawn(8, 9),
            "ring": spawn(19, 15, (0, -1)), "gate_return": spawn(36, 12, (-1, 0)),
        },
        doors=[entrance("lodge", 8, 8, "candidates_lodge", "lodge_return")],
        exits=[
            _exit([[0, y] for y in (11, 12, 13)], (-1, 0), "civara_forum", "east", "Return"),
            _exit([[37, y] for y in (11, 12, 13)], (1, 0), "crossing_gate", "road", "Travel", show_if=["stage>=crossing"]),
        ],
        interactions=[
            {"tile": [25, 8], "verb": "Go up", "dialogue": "ch2_arena"},
            {"tile": [16, 8], "verb": "Read",
             "text": "MESSRS TALLIS, OUTFITTERS TO THE TRIAL. The dummy in the window has a better coat than anybody in the yard."},
            {"tile": [32, 8], "verb": "Read",
             "text": "A school for young Duelists. Ages six to eleven. The motto over the door is STAND WHERE THEY CAN SEE YOU."},
            {"tile": [11, 11], "verb": "Inspect",
             "text": "Practice blades, blunt and honest. Someone has scratched a tally of broken wrists into the rack. It is not a short tally."},
            {"tile": [5, 15], "verb": "Inspect", "dialogue": "ch2_dummy"},
            {"tile": [8, 15], "verb": "Inspect", "dialogue": "ch2_dummy"},
        ],
        lights=lights,
        triggers=[
            {"id": "ch2_yard", "dialogue": "ch2_yard", "show_if": ["medical_done"]},
            {"id": "ch2_one_after", "dialogue": "ch2_one_after", "show_if": ["practical_one_done"]},
            {"id": "ch2_two_after", "dialogue": "ch2_two_after", "show_if": ["practical_two_done"]},
            {"id": "ch2_duel_after", "dialogue": "ch2_duel_after", "show_if": ["rin_bout_done"]},
            {"id": "ch2_road_shut", "dialogue": "ch2_road_shut", "area": [35, 11, 1, 3], "once": False,
             "show_if": ["stage<crossing"], "step_back": [-1, 0]},
        ],
        battle_background={
            "rows": [":" * 20] * 9,
            # The ring first: whatever stands behind it is drawn over its edge.
            "props": [prop("trial_ring", 10, 6, stretch=[1.72, 0.86]), prop("candidates_lodge", 3, 3), prop("crown_arena", 10, 3),
                      prop("house_rose_m", 16, 3)]
            + [prop("standard", x, 4) for x in (6, 14)],
        })


# --- the gate of the Crossing --------------------------------------------

def _crossing_gate():
    grid = _grid(30, 24)
    rect(grid, 2, 2, 26, 3, "#")
    rect(grid, 2, 5, 5, 3, "#")
    rect(grid, 24, 5, 4, 3, "#")
    rect(grid, 13, 6, 5, 16, ":")
    rect(grid, 7, 10, 16, 6, ":")
    rect(grid, 14, 20, 3, 4, ":")
    here = ["stage>=crossing"]
    return _place(
        "crossing_gate", "THE CROSSING", "The north road, before the first bell", grid,
        painted={"path_symbols": ":", "path_material": "dirt"}, ambience_id="route", facades=6,
        props=[prop("gate", 15, 6), prop("wall", 11, 7), prop("wall", 19, 7), prop("wall", 8, 7), prop("wall", 22, 7),
               prop("crates", 22, 17), prop("crates", 24, 18), prop("barrels", 20, 17), prop("lamp", 12, 9), prop("lamp", 18, 9),
               prop("route_sign", 18, 19)]
        + [prop("tree", x, y) for x, y in [(4, 8), (26, 9), (4, 14), (27, 15), (5, 19), (10, 20), (25, 21), (20, 22)]]
        + [prop("hedge", x, y) for x, y in [(8, 18), (25, 12)]],
        npcs=[
            dict(npc("Marshal Garrick", "garrick", "ch2_gate_garrick", 17, 8, (0, 1)), show_if=here),
            dict(npc("Rin", "rin", "ch2_gate_rin", 12, 12, (1, 0)), show_if=here),
            dict(npc("Joey", "joey", "ch2_gate_joey", 21, 15, (-1, 0)), show_if=here),
            dict(npc("Marek", "marek", "ch2_marek", 9, 11, (0, 1)), show_if=here),
            dict(npc("Dagny", "dagny", "ch2_dagny", 9, 14, (1, 0)), show_if=here),
            dict(npc("Sorrel", "sorrel", "ch2_sorrel", 7, 12, (1, 0)), show_if=here),
            dict(npc("Evander Loring", "evander", "ch2_evander", 21, 11, (-1, 0)), show_if=here),
            dict(npc("Lucien Voss", "lucien", "ch2_lucien", 19, 13, (0, -1)), show_if=here),
            dict(npc("Severin", "severin", "ch2_severin", 22, 13, (0, 1)), show_if=here),
        ],
        spawn_points={"road": spawn(15, 21, (0, -1)), "entrance": spawn(15, 21, (0, -1))},
        exits=[_exit([[x, 23] for x in (14, 15, 16)], (0, 1), "trial_yard", "gate_return", "Return")],
        interactions=[
            {"tile": [15, 6], "verb": "Look", "dialogue": "ch2_gate_shut"},
            {"tile": [18, 19], "verb": "Read", "text": "THE CROSSING. Three days. Five beacons. THE ACCORD ACCEPTS NO LIABILITY FOR WEATHER, WATER OR ONE ANOTHER."},
        ],
        lights=[{"tile": [12, 9], "color": "warm"}, {"tile": [18, 9], "color": "warm"}],
        triggers=[{"id": "ch2_gate", "dialogue": "ch2_gate", "area": [13, 14, 5, 3], "show_if": here}])


# --- Lower Civara --------------------------------------------------------

def _lower_civara():
    grid = _grid(34, 27)
    rect(grid, 2, 9, 30, 5, ":")
    behind = terrace(grid, 2, 30, 9, [("house_cream", 4), ("house_rose", 10), ("house_sky", 18), ("house_dusk", 24), ("house_rose_m", 28)], 7, gap=range(10, 18))
    rect(grid, 11, 0, 2, 10, "#")
    rect(grid, 16, 0, 1, 10, "#")
    rect(grid, 13, 0, 3, 11, "^")
    rect(grid, 0, 14, 34, 4, "~")
    rect(grid, 19, 14, 3, 4, ":")          # the footbridge
    rect(grid, 24, 14, 5, 1, ":")          # the laundry steps
    rect(grid, 2, 18, 30, 6, ":")
    rect(grid, 4, 21, 6, 3, ".")
    rect(grid, 24, 21, 6, 3, ".")
    lamps, lights = _lamps([(11, 11), (17, 11), (31, 12)])
    return _place(
        "lower_civara", "LOWER CIVARA", "Locks, kitchens, laundries", grid,
        painted=dict(PAVED), facades=9, blocked_symbols=CITY_BLOCKED,
        props=behind + [prop("house_dusk", 6, 9), prop("house_sky_m", 8, 9), prop("house_ochre", 20, 9), prop("house_sage_m", 22, 9),
               prop("house_chalk_m", 25, 9), prop("tree", 30, 8), prop("washing", 7, 5), prop("washing_b", 23, 5)]
        + [prop("crates", x, y) for x, y in [(4, 12), (16, 20), (31, 20)]]
        + [prop("barrels", x, y) for x, y in [(10, 10), (3, 13), (13, 23), (14, 23), (29, 10), (22, 23)]]
        + [prop("tree", 6, 23), prop("tree", 27, 23), prop("hedge", 9, 21), prop("hedge", 25, 21)]
        + lamps,
        npcs=[
            dict(npc("Liora Sen", "mira", "ch2_seep_liora", 23, 13, (1, 0)), show_if=["medical_done", "!seep_closed"]),
            _resident("Laundress", "laundress", 29, 13,
                      "The steps went cold a month since. Then they went purple. I've sent three notes up to the Hall. They sent one down, asking me to confirm the colour.", (-1, 0),
                      show_if=["!seep_closed"]),
            _resident("Laundress", "laundress", 28, 13,
                      "It's only cold water now. You'd not think a person could miss cold water. Bring me that shirt when it wants doing. No charge.", (0, 1),
                      show_if=["seep_closed", "!seep_watched"]),
            _resident("Laundress", "laundress", 28, 13,
                      "Three steps gone. She paid for them, mind. She didn't ask what they were for.", (0, 1),
                      show_if=["seep_watched"]),
            _resident("Lock-keeper", "visitor_trader", 17, 19,
                      "Everything the Forum drinks comes down past me first, and everything it's finished with comes down past me after.", (0, -1)),
            _resident("Kitchen Boy", "child", 11, 19,
                      "Trial week they hire anyone who can hold a spoon. There's cooks coming from all over. We've got them sleeping on the flour.", (0, 1)),
            _resident("Porter", "visitor_lad", 4, 19,
                      "Two in five down here went up those steps to be answered, one year or another. You can tell which. They don't look up at the lamps.", (1, 0)),
        ],
        spawn_points={"steps": spawn(14, 1, (0, 1)), "entrance": spawn(14, 1, (0, 1)), "quay": spawn(26, 13, (0, 1))},
        exits=[_exit([[x, 0] for x in (13, 14, 15)], (0, -1), "civara_forum", "steps", "Return")],
        interactions=[
            {"tile": [26, 15], "verb": "Look", "dialogue": "ch2_seep", "show_if": ["!seep_closed"]},
            {"tile": [26, 15], "verb": "Look", "show_if": ["seep_closed"],
             "text": "The canal goes by, brown and ordinary. Somebody has already hung a sheet to dry."},
            {"tile": [8, 9], "verb": "Read",
             "text": "No sign. A bucket of clean water stands by the step, and a lamp that is lit in daylight. People go in limping."},
            {"tile": [22, 9], "verb": "Read", "kind": "lore", "lore": "civara_unbound",
             "text": "An old notice, pasted over four times. The corner of the first one is still legible."},
            {"tile": [20, 9], "verb": "Read",
             "text": "BEDS BY THE WEEK. FESTIVAL STAFF WELCOME. Under the window there is a grating in the wall. The air that comes out of it is warm."},
        ],
        lights=lights + [{"tile": [26, 15], "color": "violet", "show_if": ["!seep_closed"]}],
        triggers=[{"id": "ch2_seep_after", "dialogue": "ch2_seep_after", "show_if": ["seep_closed"]}],
        battle_background={
            "rows": [":" * 20] * 9,
            "props": [prop(name, x, 2, shade="#79809c") for name, x in [("house_cream", 1), ("house_rose", 4), ("house_sky", 9), ("house_dusk", 12), ("house_cream", 18)]]
            + [prop("house_dusk", 3, 3), prop("house_sky_m", 6, 3), prop("house_ochre", 13, 3), prop("house_sage_m", 15, 3),
                      prop("washing", 4, 1), prop("washing_b", 14, 1), prop("crest_lamp", 10, 4)],
        })


def add_civara_trial(locations):
    for place in (_registry_room(), _accord_hall(), _candidates_lodge(), _forum(), _trial_yard(), _crossing_gate(), _lower_civara()):
        locations[place["id"]] = place
