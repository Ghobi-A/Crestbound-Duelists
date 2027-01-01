"""Compile the authored Greymere map definitions. No combat or story data is generated."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game/world"

def rect(grid, x, y, w, h, char):
    for j in range(y, y+h):
        for i in range(x, x+w):
            grid[j][i] = char

def prop(asset, x, y, **kwargs):
    return dict(asset=asset, tile=[x, y], **kwargs)

def house_chest(props, interactions, x, y, flag, text, loot):
    """A chest that opens once: its find, and the open lid it keeps after."""
    props.append(prop("chest", x, y, collected_asset="chest_open", collected_flag=flag))
    # The chest is two tiles wide and opens from either half.
    interactions += [dict(tile=[i, y], verb="Open", kind="chest", flag=flag, text=text, loot=loot) for i in (x - 1, x)]

def npc(name, key, dialogue, x, y, facing=(0, 1)):
    return dict(name=name, sprite_key=key, dialogue=dialogue, tile=[x,y], facing=list(facing))

def entrance(id, x, y, destination, return_spawn, locked=False):
    return dict(building_id=id, tile=[x,y], destination_location=destination,
                destination_scene=f"res://scenes/overworld/{destination}.tscn",
                destination_spawn="approach" if destination == "greymere" else "entrance", return_spawn=return_spawn,
                locked=locked, locked_dialogue_id="locked_door", transition_type="fade", verb="Enter")

def spawn(x,y,facing=(0,1)):
    return dict(tile=[x,y], facing=list(facing))

def compile_world():
    width, height = 46, 34
    grid = [["." for _ in range(width)] for _ in range(height)]
    for x,y,w,h in [(0,0,width,2),(0,height-2,width,2),(0,0,2,height),(width-2,0,2,height)]: rect(grid,x,y,w,h,"#")
    # Irregular central square, southern approach and upper gate staircase.
    for x,y,w,h in [(16,6,3,26),(14,13,7,10),(12,16,11,5),(8,10,18,2),(9,20,16,3),(9,10,2,14),(23,10,2,13)]:
        rect(grid,x,y,w,h,":")
    # The square is one paved space: no stray grass islands inside it, and
    # the west lane runs flush against it.
    rect(grid,11,12,12,4,":")
    rect(grid,11,16,1,4,":")
    rect(grid,15,6,5,3,"^")
    # Creek along the west edge of town. The west lane drops to a landing on
    # its bank and joins the main road; nothing crosses it (the far bank is
    # the town wall).
    rect(grid,3,21,3,10,"~")
    rect(grid,9,24,2,1,":")
    rect(grid,6,25,10,2,":")
    # East lane: Gell's shop and Joey's family home face it from the north;
    # a quieter path turns south to Kai's house at the edge of town.
    rect(grid,25,16,18,3,":")
    # It reaches the square behind the inn, whose walls fill the lane's own
    # west end: two tiles wide past the corner, then back along its roof.
    rect(grid,27,12,2,4,":")
    rect(grid,23,12,5,3,":")
    rect(grid,40,19,3,10,":")
    rect(grid,33,28,10,2,":")
    # Playtest: Kai's door had only the long way round to the square. A
    # short lane runs west from it, and a link turns north past the spring.
    rect(grid,19,28,14,2,":")
    rect(grid,25,21,2,7,":")
    buildings = [prop("study",10,10),prop("guardhouse",24,10),prop("herbalist",10,21),prop("inn",23,20),
                 prop("gell_shop",33,15),prop("joey_home",40,15),prop("kai_house",36,27)]
    props = buildings + [prop("gate",17,5),prop("spring",22,24),prop("notice",20,12)]
    props += [prop("wall",x,8) for x in [12,22]]
    props += [prop("wall",x,29) for x in [10]]
    props += [prop("crates",x,y) for x,y in [(7,22),(28,21),(28,11),(5,11),(37,22),(43,18)]]
    props += [prop("hedge",x,y) for x,y in [(13,23),(13,9),(21,9),(34,21),(6,15),(11,28)]]
    props += [prop("lamp",x,y) for x,y in [(13,21),(26,20),(13,10),(27,10),(15,7),(19,7),(15,28),(21,27),(32,19),(37,19),(39,27)]]
    # Overlapping edge canopies frame every approach without blocking lanes.
    props += [prop("tree",x,y) for x,y in [(3,6),(3,12),(3,18),(3,31),(30,6),(30,12),(32,24),(10,33),(13,33),(23,33),(28,33),(8,3),(13,3),(22,3),(28,3),(34,3),(40,3),(44,7),(44,13),(44,20),(44,26),(33,33),(39,33),(44,31)]]
    town=dict(id="greymere",name="GREYMERE TOWN",subtitle="Above the Hollow Court",scene="res://scenes/overworld/greymere.tscn",
              rows=["".join(r) for r in grid], music_id="greymere", ambience_id="greymere", interior=False, props=props,
              painted=dict(path_symbols=":^", path_material="cobble"),
              spawn_points=dict(approach=spawn(17,29,(0,-1)),court_return=spawn(17,7),lena_return=spawn(10,22),inn_return=spawn(23,21),silas_return=spawn(10,11),
                            gell_return=spawn(33,16),joey_return=spawn(40,16),kai_return=spawn(36,28)),
              doors=[entrance("lena",10,21,"lena_house","lena_return"),entrance("inn",23,20,"inn","inn_return"),entrance("silas",10,10,"silas_study","silas_return"),
                     entrance("gell",33,15,"gell_shop","gell_return"),entrance("joey",40,15,"joey_home","joey_return"),entrance("kai",36,27,"kai_house","kai_return"),entrance("guard",24,10,"greymere","approach",True)],
              interactions=[dict(tile=[17,5],verb="Inspect",dialogue="court_entrance",kind="court"),dict(tile=[20,12],verb="Read",dialogue="notice_board")],
              npcs=[npc("Warden Almyra","elara","elara_intro",19,9),npc("Liora Sen","mira","mira_intro",14,13,(1,0)),npc("Joey","townsfolk/farmboy","toby_flavor",15,20),npc("Danfor","townsfolk/guard_sword","guard_flavor",25,12),npc("Watchman Orrin","townsfolk/guard_spear","watchman_flavor",20,6),npc("Old Ferris","townsfolk/torch_bearer","ferris_flavor",14,27),npc("Hooded Stranger","townsfolk/hooded_stranger","stranger_flavor",6,27)],
              lights=[dict(tile=[x,y],color="warm") for x,y in [(10,21),(23,20),(10,10),(24,10),(15,28),(20,27),(33,15),(40,15),(36,27)]]+[dict(tile=[17,5],color="violet")])
    rooms={}
    # Interiors share the 22x14 canvas; each room sets its own wall box so
    # a cottage reads smaller than a shop. The doormat and exit stay at x=10.
    # Laid out as homes: hearth and shelves on the back wall, a table on its
    # rug (PaintedInterior.RUGS), and the bed behind a partition.
    full=(1,20)
    definitions=[
      dict(id="lena_house",name="LENA'S HOUSE",subtitle="Herbs, hearth and home",return_spawn="lena_return",walls=(3,16),
           props=[prop("hearth",5,4), prop("workbench",9,4), prop("table",9,8), prop("jars",5,8), prop("partition",12,7), prop("bed",14,5),
                  prop("bed",17,5), prop("interior_plant",15,4), prop("interior_plant",4,11), prop("interior_plant",17,11), prop("interior_plant",11,3)],
           npcs=[npc("Lena","townsfolk/herbalist_woman","wren_flavor",6,10)],
           chest=(17,9,"lena_chest_opened","Folded linen, and a parcel with a note in Lena's hand: KAI. TAKE THESE. DON'T ARGUE.",{"items":{"potion":1,"clearwater":1}}),
           inspect={(9,4):"Dried herbs hang above clean bottles. Everything is within easy reach."},
           lights=[(5,4),(9,3),(9,7),(15,6)]),
      dict(id="inn",name="GREYMERE INN",subtitle="Warmth along the road",return_spawn="inn_return",walls=full,
           props=[prop("hearth",5,4), prop("table",4,7), prop("table",8,7), prop("table",4,10), prop("table",15,10), prop("counter",14,6),
                  prop("jars",15,3), prop("jars",18,3), prop("crates",19,11), prop("interior_plant",9,3), prop("interior_plant",2,11)],
           npcs=[npc("Goodwife Senna","townsfolk/elder_woman","senna_flavor",12,4),npc("Joey","townsfolk/farmboy","toby_flavor",7,10),npc("Old Ferris","townsfolk/torch_bearer","ferris_flavor",18,8,(-1,0))],
           inspect={(14,6):"The timber smells of smoke and spilled ale. Someone has set out fresh mugs."},
           lights=[(5,4),(14,5),(8,6),(4,9),(15,9)]),
      dict(id="silas_study",name="SILAS'S STUDY",subtitle="Old papers. Older questions.",return_spawn="silas_return",walls=full,
           props=[prop("books",3,4), prop("books",6,4), prop("hearth",9,4), prop("books",12,4), prop("desk",6,8), prop("partition",14,7),
                  prop("jars",16,4), prop("bed",19,5), prop("table",17,10), prop("interior_plant",2,11), prop("interior_plant",2,6),
                  prop("interior_plant",19,11)],
           npcs=[npc("Elder Silas","townsfolk/village_elder","kassian_flavor",10,9)],
           chest=(19,7,"silas_chest_opened","Winter blankets and candle ends. A stoppered bottle is tucked between them, with a tag: FOR WHOEVER NEEDS IT.",{"items":{"resonance_tonic":1}}),
           inspect={(6,8):"Old maps lie beneath fresh notes. Several passages have been carefully covered."},
           lights=[(9,4),(6,7),(17,9)]),
      dict(id="gell_shop",name="GELL'S SHOP",subtitle="Goods from everywhere, says Gell",return_spawn="gell_return",walls=full,
           props=[prop("jars",4,4), prop("jars",7,3), prop("jars",12,3), prop("counter",9,6), prop("crates",4,9),
                  prop("partition",14,7), prop("books",16,4), prop("crates",19,4), prop("jars",18,7), prop("crates",16,11), prop("crates",19,11),
                  prop("interior_plant",2,11), prop("interior_plant",10,3)],
           npcs=[npc("Gell","townsfolk/farmhand_capped","pell_flavor",11,5)],
           chest=(3,7,"gell_chest_opened","Odds and ends Gell never got round to pricing. A card on top says: NEIGHBOURS, HELP YOURSELVES.",{"items":{"smelling_salts":1}}),
           inspect={(9,6):"Gell's ledger lies open beside a stack of Civara broadsheets he insists are recent.",
                    (18,7):"Lamp oil, salt, needles and thread, each priced in Gell's careful hand.",
                    (16,4):"Wares from passing merchants. Gell can say where each one was made, accurately or not."},
           lights=[(9,5),(4,3),(18,6)]),
      dict(id="joey_home",name="JOEY'S HOME",subtitle="Never quite tidy",return_spawn="joey_return",walls=(3,16),
           props=[prop("hearth",6,4), prop("jars",10,4), prop("table",8,8), prop("crates",5,11), prop("partition",12,7), prop("bed",14,5),
                  prop("bed",17,5), prop("interior_plant",15,4), prop("crates",17,11)],
           npcs=[],
           chest=(17,9,"joey_chest_opened","The lid won't quite close over the things Joey swears he found. One of them is your own coin purse.",{"crowns":12}),
           inspect={(8,8):"A deck of cards, a half-finished wager slip, and a Civara broadsheet folded open at the Duelist Trial. Joey has drawn himself into the picture.",
                    (6,4):"The fire is banked low. Joey's ma keeps a pot on it whatever the hour."},
           lights=[(6,3),(8,7),(15,6)]),
      dict(id="kai_house",name="KAI'S HOUSE",subtitle="Home",return_spawn="kai_return",walls=(4,14),
           props=[prop("hearth",6,4), prop("workbench",9,4), prop("table",7,8), prop("crates",6,11), prop("partition",11,7), prop("books",13,4),
                  prop("bed",16,5), prop("interior_plant",16,11), prop("interior_plant",12,5)],
           npcs=[],
           chest=(16,7,"kai_chest_opened","Work gloves, a spare shirt and the rope from yesterday's job. Your savings are where you left them.",{"crowns":15,"items":{"potion":1}}),
           inspect={(16,5):"Your bed. Made this morning, mostly.",
                    (7,8):"Bread, a knife and a note in Lena's hand: EAT SOMETHING.",
                    (9,4):"Tools for tomorrow's work, laid out the way you like them."},
           lights=[(6,3),(7,7),(9,3)])]
    for room in definitions:
        id=room["id"]
        left,inner=room["walls"]
        grid=[["_" for _ in range(22)] for _ in range(14)]
        rect(grid,left,1,inner,12,"#");rect(grid,left+1,3,inner-2,9,"w")
        rect(grid,10,11,2,1,":")
        found=[]
        if "chest" in room: house_chest(room["props"],found,*room["chest"])
        # Plants and the dividing wall stand on their own tile, not a footprint.
        furniture = [item if item["asset"] in ("interior_plant", "partition") else dict(item, align_to_footprint=True)
                     for item in room["props"]]
        rooms[id]=dict(id=id,name=room["name"],subtitle=room["subtitle"],scene=f"res://scenes/overworld/{id}.tscn",rows=["".join(r) for r in grid],interior=True,music_id="greymere",ambience_id="interior",props=furniture,npcs=room["npcs"],spawn_points={"entrance":spawn(10,10,(0,-1))},
          doors=[dict(building_id=id,tile=[x,12],destination_location="greymere",destination_scene="res://scenes/overworld/greymere.tscn",destination_spawn=room["return_spawn"],return_spawn="entrance",locked=False,locked_dialogue_id="locked_door",transition_type="fade",verb="Leave") for x in (10, 11)],
          interactions=[dict(tile=list(tile),verb="Browse" if id == "gell_shop" and tile == (9,6) else "Inspect",text=text,
                             **({"kind":"shop"} if id == "gell_shop" and tile == (9,6) else {})) for tile,text in room["inspect"].items()]+found,
          lights=[dict(tile=list(tile),color="warm") for tile in room["lights"]],
          painted_interior=dict(style="candlelit"))
    from route_01_world import add_route
    from hollow_court_world import add_court
    from greymere_story_world import add_story
    from civara_world import add_civara
    from civara_trial_world import add_civara_trial
    locations = {"greymere":town, **rooms}
    add_route(locations)
    add_court(locations)
    add_story(locations)
    add_civara(locations)
    add_civara_trial(locations)
    OUT.mkdir(exist_ok=True)
    (OUT/"locations.json").write_text(json.dumps({"revision":1,"locations":locations},indent=2)+"\n", newline="\n")

if __name__ == "__main__": compile_world()
