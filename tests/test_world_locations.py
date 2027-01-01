"""Navigation/transition obligations for every authored location, independent of renderer."""
import json
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCATIONS = json.loads((ROOT / "game/world/locations.json").read_text())["locations"]
ASSETS = json.loads((ROOT / "game/assets/environment/environment.json").read_text())["assets"]
DIRS = [(1,0),(-1,0),(0,1),(0,-1)]

def walkable(location):
    rows = location["rows"]
    cells = {(x,y) for y,row in enumerate(rows) for x,c in enumerate(row) if c not in location.get("blocked_symbols", "#~_")}
    for item in location["props"]:
        x,y = item["tile"]
        dx,dy,w,h = ASSETS[item["asset"]]["collision"]
        cells -= {(i,j) for i in range(x+dx,x+dx+w) for j in range(y+dy,y+dy+h)}
    cells -= {tuple(x["tile"]) for x in location["doors"]+location["npcs"]}
    return cells

def reachable(start,cells):
    seen={start};queue=deque([start])
    while queue:
        x,y=queue.popleft()
        for dx,dy in DIRS:
            next=(x+dx,y+dy)
            if next in cells and next not in seen: seen.add(next);queue.append(next)
    return seen

def test_all_doors_residents_and_inspections_are_reachable():
    for id,location in LOCATIONS.items():
        cells=walkable(location)
        for name,spawn in location["spawn_points"].items():
            start=tuple(spawn["tile"])
            assert start in cells,(id,name,"blocked spawn")
            seen=reachable(start,cells)
            for item in location["doors"]+location["npcs"]+location["interactions"]:
                x,y=item["tile"]
                assert any((x+dx,y+dy) in seen for dx,dy in DIRS),(id,name,item,"unreachable")

def test_door_destinations_and_return_spawns_exist():
    for location in LOCATIONS.values():
        for door in location["doors"]:
            destination=LOCATIONS[door["destination_location"]]
            assert door["destination_spawn"] in destination["spawn_points"]
            assert door["return_spawn"] in location["spawn_points"]
            assert door["destination_scene"]==destination["scene"]
            assert (ROOT/"game"/destination["scene"].removeprefix("res://")).is_file()
    assert sum(x["interior"] for x in LOCATIONS.values())>=3

def test_art_regions_and_footprints_have_valid_shapes():
    import struct
    for key,a in ASSETS.items():
        p=ROOT/"game"/a["sheet"].removeprefix("res://")
        w,h=struct.unpack(">II",p.read_bytes()[16:24])
        x,y,rw,rh=a["region"]
        assert min(x,y)>=0 and x+rw<=w and y+rh<=h,key
        assert 0<=a["anchor"][0]<=rw and 0<=a["anchor"][1]<=rh,key


def test_reused_building_exteriors_are_declared_placeholders():
    """Buildings without authored art reuse another exterior, visibly varied.

    Each variant must name the building it reuses, say why, keep the source
    region, mirror its anchor/footprint consistently when flipped, and be
    re-roofed so no two buildings in town read as the same house.
    """
    used = {item["asset"] for location in LOCATIONS.values() for item in location["props"]}
    variants = {key: a for key, a in ASSETS.items() if "placeholder" in a}
    assert {"gell_shop", "joey_home", "kai_house"} <= set(variants)
    for key, a in variants.items():
        base = ASSETS[a["placeholder"]["reuses"]]
        assert a["placeholder"]["reason"], key
        assert a["region"] == base["region"] and a["sheet"] == base["sheet"], key
        assert "roof" in a and a["roof"]["hue_shift"] != 0, key
        if a.get("flip_h"):
            assert a["anchor"][0] == base["region"][2] - base["anchor"][0], key
            bx, by, bw, bh = base["collision"]
            assert a["collision"] == [-(bx + bw - 1), by, bw, bh], key
        else:
            assert a["anchor"] == base["anchor"] and a["collision"] == base["collision"], key
        assert key in used, f"{key} is declared but never placed"
    signatures = [(a["placeholder"]["reuses"], a.get("flip_h", False), a["roof"]["hue_shift"]) for a in variants.values()]
    assert len(set(signatures)) == len(signatures), "two variants would look identical"


def test_court_passages_can_be_reached_from_every_room_spawn():
    for room in ("court_stair", "court_gallery", "court_chamber"):
        location = LOCATIONS[room]
        cells = walkable(location)
        for spawn in location["spawn_points"].values():
            seen = reachable(tuple(spawn["tile"]), cells)
            for passage in location["exits"]:
                assert {tuple(tile) for tile in passage["tiles"]} <= seen
                destination = LOCATIONS[passage["destination_location"]]
                assert passage["destination_spawn"] in destination["spawn_points"]
                assert (ROOT / "game" / destination["scene"].removeprefix("res://")).is_file()

def test_almyra_tends_the_party_before_the_fight_for_joey():
    gallery=LOCATIONS["court_gallery"]
    rest=next(x for x in gallery["triggers"] if x["id"]=="gallery_almyra_rest")
    assert "court_gallery_husk_won" in rest["show_if"]
    x,y,w,h=rest["area"]
    way_on=next(e for e in gallery["exits"] if e["destination_location"]=="court_chamber")
    for tile in way_on["tiles"]:
        assert y<=tile[1]<y+h and tile[0]==x+w, "nobody reaches the chamber without being tended"
    lines=json.loads((ROOT/"game/data/dialogue/chapter_one.json").read_text(encoding="utf-8"))["gallery_almyra_rest"]
    assert '"recover": true' in json.dumps(lines)

def test_gallery_marker_points_at_almyra():
    # Moving her without the marker leaves the player without guidance.
    import re
    almyra=next(x for x in LOCATIONS["court_gallery"]["npcs"] if x["name"]=="Warden Almyra")
    source=(ROOT/"game/scripts/ui/menu/quest_map.gd").read_text(encoding="utf-8")
    marker=re.search(r'"almyra": \["court_gallery", (\d+), (\d+)\]',source)
    assert [int(marker[1]),int(marker[2])]==almyra["tile"]


def test_every_house_chest_opens_once_and_holds_real_items():
    items = json.loads((ROOT / "game/data/items.json").read_text())
    flags = []
    for location in LOCATIONS.values():
        for item in location["props"]:
            if item["asset"] != "chest":
                continue
            assert item["collected_asset"] == "chest_open", location["id"]
            finds = [i for i in location["interactions"] if i.get("flag") == item["collected_flag"]]
            x, y = item["tile"]
            # Either half of the chest opens it, for the same single find.
            assert [i["tile"] for i in finds] == [[x - 1, y], [x, y]], location["id"]
            assert finds[0]["kind"] == "chest" and finds[0]["loot"] == finds[1]["loot"]
            assert finds[0]["loot"].get("crowns", 0) > 0 or finds[0]["loot"]["items"]
            assert all(key in items and n > 0 for key, n in finds[0]["loot"].get("items", {}).items())
            flags.append(item["collected_flag"])
    assert len(flags) == 7 and len(set(flags)) == 7
