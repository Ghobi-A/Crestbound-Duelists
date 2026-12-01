extends RefCounted
## Chapter One player techniques, applied only to Kai's story battle kit.
## The baseline combat simulation continues to use the shared class move sets.

const MOVES := {
	"warrior": {"name": "Crimson Sweep", "power": 29, "property": "edge",
		"animation_key": "low_sweep", "vfx_key": "slash_arc",
		"target_stat_mods": [{"stat": "spd", "amount": -12}]},
	"guardian": {"name": "Mirror Shield", "power": 0, "target_rule": "self",
		"move_type": "magical", "property": "impact", "is_buff_move": true,
		"animation_key": "mirror_ward", "vfx_key": "fortify_glow", "description": "Reduce damage by 28% and reflect 25%. Lasts two rounds."},
	"mage": {"name": "Ember Renewal", "power": 28, "move_type": "magical", "property": "arcane",
		"animation_key": "ember_orb", "vfx_key": "flame_burst", "lifesteal": 0.40,
		"description": "Fireball. Heals Kai for 40% of damage dealt."},
	"sorcerer": {"name": "Black Lightning", "power": 35, "move_type": "magical", "property": "arcane",
		"animation_key": "dark_lightning", "vfx_key": "voidfire_pillar"},
	"neutral": {"name": "Ghost Arrow", "power": 25, "property": "edge",
		"animation_key": "bow_shot", "vfx_key": "quick_flash", "description": "An arrow that grants 25% evasion for three rounds."},
	"assassin": {"name": "Glass Step", "power": 32, "property": "edge",
		"animation_key": "stab", "vfx_key": "lethal_gleam", "speed": 4},
}


static func for_class(class_id: String) -> Dictionary:
	if not MOVES.has(class_id):
		return {}
	var move := {"id": "awakened_" + class_id, "slot": "gambit", "move_type": "physical",
		"target_rule": "enemy", "accuracy": 0.94, "cooldown": 2, "speed": 0}
	move.merge(MOVES[class_id].duplicate(true), true)
	return move
