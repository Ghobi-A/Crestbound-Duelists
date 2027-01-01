"""Chapter One staging for Greymere; compiled by build_greymere_world.py.

The town map itself is authored in build_greymere_world.py. This module adds
what the story needs on top of it, without moving a wall:

* who stands where at each story stage (NPC `show_if` variants);
* the conversations they hold (chapter_one.json, by key);
* the triggers that start story beats (arriving, stepping into the square);
* the cordon on the north arch and the closed south road before the lesson.

The class-first prototype ("legacy" stage: Quick Battle and the battle
tools) keeps its original residents, so `stage<morning` marks them. Stages
are GameState.STORY_STAGES; see docs/VERTICAL_SLICE_SPEC.md.
"""

from build_greymere_world import npc, prop, spawn

LEGACY = ["stage<morning"]
STORY = ["stage>=morning"]


def _legacy_only(items, names):
    for item in items:
        if item.get("name") in names or item.get("dialogue") in names or item.get("kind") in names:
            item["show_if"] = list(LEGACY)


def _story_npc(name, key, dialogue, x, y, facing=(0, 1), show_if=()):
    return dict(npc(name, key, dialogue, x, y, facing), show_if=[*STORY, *show_if])


def add_story(locations):
    town = locations["greymere"]
    # The prototype's Almyra and Liora at the arch, its Joey and Danfor, and
    # the old raider battle at the north arch belong to the legacy flow only.
    _legacy_only(town["npcs"], {"Warden Almyra", "Liora Sen", "Joey", "Danfor"})
    _legacy_only(town["interactions"], {"court"})
    town["spawn_points"]["aftermath"] = spawn(17, 12, (0, 1))
    # Danfor's lesson and Joey's wager are fought on the square's cobbles.
    town["battle_backdrop"] = "res://assets/battle/backgrounds/greymere_square.png"
    town["spawn_points"]["civara_road"] = spawn(17, 8, (0, 1))
    town["spawn_points"]["fountain"] = spawn(22, 25, (0, -1))
    # The south road stays shut until Danfor's lesson (flag set by start_story).
    for exit in town["exits"]:
        exit["show_if"] = ["!south_road_closed"]
    town["npcs"] += [
        # Morning to the cordon: Joey and his goats, Danfor on his rounds.
        _story_npc("Joey", "townsfolk/farmboy", "joey_talk", 15, 20, (0, 1), ["stage<incident"]),
        _story_npc("Danfor", "townsfolk/guard_sword", "danfor_talk", 20, 26, (-1, 0), ["stage<cordon"]),
        # The inspection party at the arch, and Danfor holding the cordon.
        _story_npc("Warden Almyra", "elara", "almyra_cordon", 18, 9, (0, 1), ["stage>=cordon", "stage<incident"]),
        _story_npc("Specialist Hale", "hale", "hale_cordon", 15, 9, (0, 1), ["stage>=cordon", "stage<incident"]),
        _story_npc("Danfor", "townsfolk/guard_sword", "danfor_cordon", 17, 9, (0, 1), ["stage>=cordon", "stage<incident"]),
        # Aftermath: the square, damaged and standing.
        _story_npc("Danfor", "townsfolk/guard_sword", "danfor_aftermath", 20, 13, (-1, 0), ["stage>=aftermath"]),
        # From the first morning of the Trial Joey is staying with an aunt he hasn't got.
        _story_npc("Joey", "townsfolk/farmboy", "joey_aftermath", 14, 14, (1, 0), ["stage>=aftermath", "stage<festival"]),
        _story_npc("Warden Almyra", "elara", "almyra_aftermath", 18, 10, (0, 1), ["stage>=aftermath", "stage<civara"]),
    ]
    # Old Ferris keeps the lamps and the stories. The hooded stranger keeps
    # one story to himself until the Court is sealed (The Rejected).
    for resident in town["npcs"]:
        if resident["name"] == "Old Ferris":
            resident["dialogue"] = "ferris_talk"
        if resident["name"] == "Hooded Stranger":
            resident["dialogue"] = "stranger_talk"
    town["props"] += [
        # The cordon: Avelan survey stakes and crates across the arch.
        dict(prop("crates", 14, 8), show_if=["stage>=cordon", "stage<aftermath"]),
        dict(prop("crates", 21, 8), show_if=["stage>=cordon", "stage<aftermath"]),
        # Aftermath: fallen stone in the square.
        dict(prop("route_rock", 13, 17), show_if=["stage>=aftermath"]),
        dict(prop("route_rock", 22, 15), show_if=["stage>=aftermath"]),
        dict(prop("route_stone", 19, 18), show_if=["stage>=aftermath"]),
        *(dict(prop("rubble", x, y), show_if=["stage>=aftermath"]) for x, y in [(8, 13), (21, 18), (24, 14), (14, 11)]),
        dict(prop("crates", 10, 14), show_if=["stage>=aftermath"]),
    ]
    town["interactions"] += [
        {"tile": [17, 5], "verb": "Look", "show_if": ["stage>=morning", "stage<cordon"],
         "text": "The north arch. Past it, the ridge path climbs to the old ruins. Nobody goes up there, which is mostly why Joey does."},
        {"tile": [17, 5], "verb": "Descend", "show_if": ["stage>=incident", "stage<aftermath", "!rope_held"], "dialogue": "the_rope"},
        {"tile": [17, 5], "verb": "Descend", "show_if": ["stage>=incident", "stage<aftermath", "rope_held"], "dialogue": "court_descend"},
        # The way back down stays open after the Choir: two of the five stones are there.
        {"tile": [17, 5], "verb": "Descend", "show_if": ["stage>=aftermath", "stage<civara"], "dialogue": "court_descend_again"},
        {"tile": [17, 5], "verb": "Travel", "show_if": ["stage>=civara"], "dialogue": "travel_to_civara"},
        # The town spring is a rest point at every stage (it heals, saves and
        # becomes the checkpoint); the iron taste is its line that week.
        {"tile": [22, 24], "verb": "Rest", "kind": "recovery", "spawn": "fountain",
         "show_if": STORY + ["stage<abnormal"],
         "text": "You sit on the spring's lip and drink. Cold, clean, and the ache goes out of you."},
        {"tile": [22, 24], "verb": "Rest", "kind": "recovery", "spawn": "fountain",
         "show_if": ["stage>=abnormal", "stage<aftermath"],
         "text": "The spring water tastes of iron this week. Everyone has noticed. Nobody has said so to Silas. It still does you good."},
        {"tile": [22, 24], "verb": "Rest", "kind": "recovery", "spawn": "fountain",
         "show_if": ["stage>=aftermath"],
         "text": "The spring runs clear again. You drink, and rest a while."},
    ]
    town["triggers"] = [
        {"id": "after_spar", "dialogue": "after_spar", "show_if": ["greymere_spar_danfor_won"]},
        {"id": "south_road_closed", "dialogue": "south_road_closed", "area": [16, 31, 3, 1], "once": False,
         "step_back": [0, -1],
         "show_if": ["south_road_closed"]},
        # Silas has asked his question; then the sixth goat, which is what
        # takes Kai up to the ridge (_add_duchess).
        {"id": "duchess_missing", "dialogue": "duchess_missing", "once": False,
         "show_if": ["stage>=village", "stage<abnormal", "talked_silas_ridge", "!duchess_asked"]},
        # Abnormal signs: the night after Kai has felt the ground hum himself.
        {"id": "abnormal_signs", "dialogue": "abnormal_signs",
         "show_if": ["stage>=village", "stage<abnormal", "duchess_found"]},
        {"id": "almyra_arrives", "dialogue": "almyra_arrives", "area": [11, 11, 13, 10],
         "show_if": ["stage>=abnormal", "stage<cordon"]},
        {"id": "aftermath", "dialogue": "aftermath", "show_if": ["court_sealed_choir_won"]},
    ]

    # ── Interiors ───────────────────────────────────────────────────
    house = locations["kai_house"]
    house["spawn_points"]["bed"] = spawn(14, 6, (0, 1))
    house["triggers"] = [{"id": "morning_wake", "dialogue": "morning_wake", "show_if": STORY}]
    house["interactions"] = [
        dict(item, dialogue="kai_note") if item["tile"] == [7, 8] else item
        for item in house["interactions"]
    ]
    house["interactions"] += [
        {"tile": [15, 5], "verb": "Rest", "kind": "recovery", "spawn": "bed", "show_if": STORY,
         "text": "You lie down for a moment. It helps more than you expected."},
        {"tile": [13, 4], "verb": "Inspect", "show_if": ["stage>=festival"],
         "text": "The peg by the books is where your good coat lives. At the moment it's only a peg."},
    ]
    locations["joey_home"]["interactions"] += [
        {"tile": [14, 5], "verb": "Inspect", "show_if": ["stage>=festival"],
         "text": "Joey's bed has been made. Joey has never made a bed. On the blanket there's a rind of cheese wax, with a neat round piece cut out of it."},
    ]
    # One bed interaction per tile: the story's rest replaces the inspection.
    house["interactions"] += [{"tile": [15, 5], "verb": "Inspect", "text": "Your bed. Made this morning, mostly.", "show_if": LEGACY}]

    for room_id, dialogue in [("lena_house", "lena_talk"), ("silas_study", "silas_talk"), ("gell_shop", "gell_talk")]:
        for resident in locations[room_id]["npcs"]:
            resident["dialogue"] = dialogue
    inn = locations["inn"]
    _legacy_only(inn["npcs"], {"Joey", "Old Ferris"})
    for resident in inn["npcs"]:
        if resident["name"] == "Goodwife Senna":
            resident["dialogue"] = "senna_talk"
    shop = locations["gell_shop"]
    shop["interactions"] += [
        *({"tile": [x, 9], "verb": "Lift", "flag": "crates_picked", "show_if": ["gell_crates_asked", "!crates_picked"],
           "text": "A crate of lamp oil, labelled INN in Gell's careful hand. It is heavier than Gell said."} for x in (3, 4)),
    ]

    route = locations["route_01"]
    # The unmarked grave in Greymaw's old clearing (The Rejected). Nothing
    # points here but the stranger's story; it is never in the journal.
    route["props"].append(dict(prop("rejected_grave", 6, 29), disturbed_soil=True))
    route["spawn_points"]["rejected_grave"] = spawn(7, 29, (-1, 0))
    route.setdefault("triggers", []).append(
        {"id": "rejected_wake", "dialogue": "rejected_wake", "once": False, "show_if": ["rejected_woke"]})
    # Very rarely, once the Court is sealed, a wild encounter is not one.
    route["rare_encounter"] = {"encounter": "the_rejected", "probability": 0.01,
                               "show_if": ["stage>=aftermath", "!rejected_defeated"]}
    route["interactions"] += [
        {"tile": [6, 29], "verb": "Look", "show_if": ["stage<aftermath"],
         "text": "A low mound of earth with no stone and no name. Wildflowers grow all around it, but not on it."},
        {"tile": [6, 29], "verb": "Inspect Grave", "show_if": ["stage>=aftermath", "!rejected_defeated"], "dialogue": "rejected_grave"},
        {"tile": [6, 29], "verb": "Look", "show_if": ["rejected_defeated"],
         "text": "The grave lies open and empty. Whatever was kept here is not coming back."},
    ]
    _add_side_quests(locations)
    _add_duchess(route)
    _add_other_end(locations)
    _add_talk(town)
    route["interactions"] += [
        {"tile": [27, 7], "verb": "Gather", "flag": "herbs_gathered", "show_if": ["lena_herbs_asked", "!herbs_gathered"], "reeds": True,
         "text": "Marshwort, growing thick in the reeds at the pond's edge. You cut what Lena asked for and a little more."},
        {"tile": [28, 7], "verb": "Gather", "flag": "herbs_gathered", "show_if": ["lena_herbs_asked", "!herbs_gathered"], "reeds": True,
         "text": "Marshwort, growing thick in the reeds at the pond's edge. You cut what Lena asked for and a little more."},
        {"tile": [29, 7], "verb": "Gather", "flag": "herbs_gathered", "show_if": ["lena_herbs_asked", "!herbs_gathered"], "reeds": True,
         "text": "Marshwort, growing thick in the reeds at the pond's edge. You cut what Lena asked for and a little more."},
    ]


def _add_duchess(route):
    """The sixth goat: seen ahead on the road three times, taken by two
    chancers at the Ridge Foot, and found in front of the crack in the hill."""
    asked, out = "duchess_asked", "!duchess_found"
    here = [asked, "!route01_rustlers_won"]
    route["runaways"].append({
        "id": "duchess", "name": "Duchess", "sprite_key": "goat", "reach": 4, "show_if": [asked, out],
        "spots": [
            {"tile": [19, 12], "facing": [-1, 0], "flag": "duchess_seen_bend",
             "flee": [[19, 11], [32, 11]],
             "line": "Duchess. Duchess, no."},
            {"tile": [31, 9], "facing": [0, -1], "flag": "duchess_seen_pond",
             "flee": [[34, 11], [39, 11], [39, 19]],
             "line": "She stopped for a drink. And half of Lena's marshwort."},
            {"tile": [47, 25], "facing": [1, 0], "flag": "duchess_seen_road",
             "flee": [[54, 25], [54, 22], [64, 22]],
             "line": "East? There's nothing east but the old quarry track."},
            {"tile": [69, 22], "facing": [-1, 0], "flag": "duchess_seen_camp", "reach": 60,
             "show_if": ["route01_rustlers_won", "duchess_loose"],
             "flee": [[77, 22], [77, 9]],
             "speaker": "Joey", "line": "She does that."},
        ],
    })
    route["npcs"] += [
        dict(npc("Hobb", "visitor_duelist", "duchess_camp", 65, 21, (1, 0)), show_if=here),
        dict(npc("Wick", "traveller", "duchess_camp", 68, 20, (-1, 0)), show_if=here),
        dict(npc("Duchess", "goat", "duchess_tied", 69, 22, (-1, 0)), show_if=here),
        dict(npc("Duchess", "goat", "duchess_hollow", 77, 7, (0, -1)), show_if=["duchess_seen_camp", out]),
    ]
    route["followers"].append({"name": "Joey", "sprite_key": "townsfolk/farmboy",
                               "show_if": ["route01_rustlers_won", "duchess_loose", out]})
    route["triggers"] += [
        # The camp's mouth: a lost or refused fight can be taken up again.
        {"id": "duchess_camp", "dialogue": "duchess_camp", "area": [60, 21, 2, 3], "once": False,
         "step_back": [-1, 0], "show_if": here},
        {"id": "duchess_loose", "dialogue": "duchess_loose", "show_if": ["route01_rustlers_won", "!duchess_loose"]},
        {"id": "duchess_hollow", "dialogue": "duchess_hollow", "area": [74, 7, 8, 2], "once": False,
         "show_if": ["duchess_seen_camp", out]},
    ]
    route["barks"] += [
        {"id": "squire_goat", "speaker": "Travelling Squire", "area": [18, 10, 8, 3],
         "show_if": ["duchess_seen_bend", "!duchess_seen_road"],
         "lines": ["Was that yours? It had right of way."]},
        {"id": "duchess_track", "speaker": "Kai", "area": [56, 21, 2, 3], "show_if": ["duchess_seen_road", out],
         "lines": ["Hoofprints. And two pairs of boots, going the same way."]},
        {"id": "joey_bridge", "speaker": "Joey", "area": [76, 16, 3, 2], "show_if": ["duchess_loose", out],
         "lines": ["Mind the third board.", "I'd imagine. It looks like a third board you'd mind."]},
        {"id": "joey_path", "speaker": "Kai", "area": [76, 11, 3, 2], "show_if": ["duchess_loose", out],
         "lines": ["You know this path very well."]},
        {"id": "ridge_water", "speaker": "", "area": [74, 16, 8, 2], "show_if": [asked, "!duchess_loose"],
         "lines": ["The stream comes straight off the hill. It smells of coins."]},
    ]
    fire = {"tile": [66, 19], "verb": "Rest", "kind": "recovery", "spawn": "ridge_camp"}
    route["interactions"] += [
        dict(fire, show_if=["route01_rustlers_won"],
             text="You sit down at a fire you have now won fairly. It's a good fire. You feel better for it."),
        {"tile": [66, 19], "verb": "Look", "show_if": ["!route01_rustlers_won"],
         "text": "Somebody's fire, still warm. Two bedrolls, one pan, and no sign of anybody who'd own up to them."},
        {"tile": [77, 5], "verb": "Look", "show_if": ["!duchess_asked"],
         "text": "The back of the ridge. There's a crack in it, about as wide as a thin person. Cold air comes out."},
        {"tile": [77, 5], "verb": "Look", "show_if": ["duchess_found", "stage<aftermath"],
         "text": "The crack in the hollow. The candle stub is gone from its ledge. So are the washers."},
        {"tile": [77, 5], "verb": "Look", "show_if": ["stage>=aftermath"],
         "text": "The crack has closed. The rock has come together as neatly as a mouth."},
    ]


def _add_other_end(locations):
    """The Other End (data/quests.yaml): the smaller of the two rustlers asks
    Kai for help while the fence goes up, and is on the rope that night when
    Kai goes down for Joey. The rules it follows: docs/SIDE_STORY_RULES.md."""
    town, route, stair = (locations[key] for key in ("greymere", "route_01", "court_stair"))
    owed, helped = ["route01_rustlers_won", "!wick_helped"], "wick_helped"
    inspecting, after = ["stage>=cordon", "stage<incident"], ["stage>=aftermath"]
    town["npcs"] += [
        _story_npc("Wick", "traveller", "wick_asks", 19, 15, (-1, 0), [*inspecting, *owed]),
        _story_npc("Wick", "traveller", "wick_town", 30, 17, (0, 1), [*inspecting, helped]),
        _story_npc("Hobb", "visitor_duelist", "hobb_town", 22, 11, (0, 1), [*inspecting, "hobb_stays"]),
        # Afterwards: Wick in the town book, Hobb on the roofs, or neither.
        _story_npc("Wick", "traveller", "wick_town", 15, 19, (0, 1), [*after, helped]),
        _story_npc("Hobb", "visitor_duelist", "hobb_town", 28, 17, (0, 1), [*after, "hobb_stays"]),
        _story_npc("Wick", "traveller", "wick_alone", 7, 25, (-1, 0), [*after, "wick_asked", "!wick_helped"]),
    ]
    town["barks"] = town.get("barks", []) + [
        # Nothing on the map says he is there. He shouts.
        {"id": "wick_shouts", "speaker": "Wick", "area": [9, 10, 16, 12],
         "show_if": [*inspecting, *owed, "!wick_met"],
         "lines": ["Oi! Goat lad!", "...Please."]},
    ]

    asked, up = "wick_asked", "!route01_buyers_won"
    waiting = [asked, up, "stage<incident"]
    route["npcs"] += [
        dict(npc("The Cutter", "ridge_cutter", "buyers_hollow", 78, 6, (0, -1)), show_if=waiting),
        dict(npc("Hired Sword", "hired_sword", "buyers_hollow", 79, 8, (0, 1)), show_if=waiting),
        dict(npc("Hobb", "visitor_duelist", "buyers_hollow", 76, 7, (1, 0)), show_if=waiting),
    ]
    route["followers"].append({"name": "Wick", "sprite_key": "traveller",
                               "show_if": [asked, "!wick_helped", "stage<incident"]})
    route["triggers"] += [
        {"id": "buyers_hollow", "dialogue": "buyers_hollow", "area": [74, 10, 8, 2], "once": False,
         "step_back": [0, 1], "show_if": waiting},
        {"id": "hobb_ledge", "dialogue": "hobb_ledge", "once": False,
         "show_if": ["route01_buyers_won", "!wick_helped", "stage<incident"]},
    ]
    route["barks"] += [
        {"id": "wick_shortcut", "speaker": "Wick", "show_if": waiting,
         "lines": ["Quarry track. Nobody uses it.", "It's how we got your goat out."]},
        {"id": "wick_fire", "speaker": "Wick", "area": [61, 20, 6, 4], "show_if": waiting,
         "lines": ["That was a good fire.", "He's not a bad man. He's always got a reason, that's all."]},
        {"id": "wick_board", "speaker": "Kai", "area": [76, 16, 3, 2], "show_if": waiting,
         "lines": ["Mind the third board."]},
        {"id": "wick_board_answer", "speaker": "Wick", "area": [76, 13, 3, 1], "show_if": waiting,
         "lines": ["I know the third board. I've met it."]},
        {"id": "wick_hum", "speaker": "Wick", "area": [74, 12, 8, 1], "show_if": waiting,
         "lines": ["There. Hear that? It wasn't that loud this morning."]},
    ]

    # The foot of the rope, just inside the breach.
    held, opened = "rope_held", "basket_opened"
    stair["props"] += [
        dict(prop("court_rope_basket", 5, 3), show_if=[held, "!" + opened, "stage<aftermath"]),
        dict(prop("court_rope", 5, 3), show_if=[opened, "stage<aftermath"]),
    ]
    stair["interactions"] += [
        {"tile": [5, 3], "verb": "Open", "dialogue": "rope_basket", "show_if": [held, "!" + opened]},
        {"tile": [5, 3], "verb": "Tug", "show_if": [opened, "stage<aftermath"],
         "text": "You give the rope a pull. A long way up, somebody gives it one back."},
    ]


def _add_talk(town):
    """The town talks about what Kai did, whether or not he is listening:
    one caption each, where the speaker would be standing."""
    town["barks"] = town.get("barks", []) + [
        {"id": "talk_goat", "speaker": "Tamsin", "area": [20, 21, 6, 4],
         "show_if": ["route01_rustlers_won", "stage>=abnormal", "stage<incident"],
         "lines": ["Is it true you fought two men over a goat?", "Who won? The goat, I mean."]},
        {"id": "talk_wolf", "speaker": "Watchman Orrin", "area": [15, 7, 9, 3],
         "show_if": ["greymaw_den_won"],
         "lines": ["That's him. That's the one with the tooth."]},
        {"id": "talk_inn", "speaker": "From the inn window", "area": [20, 20, 7, 3],
         "show_if": ["crates_delivered", "stage>=abnormal", "stage<incident"],
         "lines": ["That's the lad who carries things for Gell. Somebody should tell him."]},
        {"id": "talk_lena", "speaker": "From Lena's window", "area": [7, 21, 6, 3],
         "show_if": ["herbs_delivered", "stage>=abnormal", "stage<incident"],
         "lines": ["Out for SIX, Kai. That was four."]},
        {"id": "talk_lamps", "speaker": "Old Ferris", "area": [12, 25, 6, 5],
         "show_if": ["ferris_ledger_returned", "stage>=abnormal", "stage<incident"],
         "lines": ["You're in the ledger now. Under 'oil, saved'."]},
        {"id": "talk_after", "speaker": "A neighbour, sweeping", "area": [9, 12, 16, 8],
         "show_if": ["seen_aftermath", "stage>=aftermath", "stage<civara"],
         "lines": ["Don't stare at his hand.", "You're staring at his hand."]},
        {"id": "talk_wick", "speaker": "Gell", "area": [30, 16, 8, 3],
         "show_if": ["wick_helped", "stage>=aftermath"],
         "lines": ["Best carrier I've had. He brings back the CHANGE, Kai."]},
    ]


def _add_side_quests(locations):
    """The combat-audit side quests: errands, Eidros carvings and two
    mini-games (data/quests.yaml, data/lore.yaml, data/minigames.yaml)."""
    town = locations["greymere"]
    town["props"] += [
        prop("eidros_stone", 31, 8),   # the waystone at the north lane
        prop("eidros_stone", 6, 31),   # the offering stone by the pond
    ]
    town["npcs"].append(_story_npc("Tamsin", "tamsin", "fountain_tamsin", 24, 25, (-1, 0),
                                   ["stage>=village"]))
    town["interactions"] += [
        {"tile": [31, 8], "verb": "Read", "kind": "lore", "lore": "shard_waystone", "show_if": STORY,
         "text": "A waystone, worn smooth. There are letters on it if you tilt your head."},
        {"tile": [6, 31], "verb": "Read", "kind": "lore", "lore": "shard_pond_stone", "show_if": STORY,
         "text": "A flat stone at the water's edge, polished by hands. Letters run along its rim."},
        # Joey's yard: the goats get out (mini-game). The square's crates
        # (Joey's Training, after the Court).
        {"tile": [43, 19], "verb": "Look", "dialogue": "goat_pen", "show_if": ["stage>=village"]},
        {"tile": [28, 11], "verb": "Restack", "flag": "joey_crates_restacked",
         "show_if": ["joey_training_asked", "!joey_crates_restacked"],
         "text": "Practice crates, tipped over by the tremor. You stack them corners-in, the way Danfor likes."},
    ]
    route = locations["route_01"]
    route["props"].append(dict(prop("route_stone", 7, 15), show_if=["ferris_ledger_asked", "!ferris_ledger_found"]))
    route["interactions"].append(
        {"tile": [7, 15], "verb": "Pick Up", "flag": "ferris_ledger_found",
         "show_if": ["ferris_ledger_asked", "!ferris_ledger_found"],
         "text": "Wedged behind a stone by the sign: a brown ledger with an oil stain shaped like the coast. Ferris's."})

