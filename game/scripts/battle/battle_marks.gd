class_name BattleMarks
extends RefCounted
## What an examiner writes down. An encounter's `assessment` names what is
## measured and what counts as good or fair (loaders.py lists the measures);
## this watches the resolver's events and reads the field when the fight is
## over. It never changes a rule or an outcome.

var _calls := 0          # called attacks that landed on the party
var _calls_braced := 0
var _dealt := 0          # damage to the enemy side while anything but a decoy stood
var _dealt_decoy := 0    # of that, to enemies tagged "decoy"
var _danger := true      # an enemy that is not a decoy was standing before these events


func observe(action: Dictionary, events: Array, runtime: EncounterRuntime) -> void:
	## `action` is the committed action the events came from ({} at round end).
	var released: bool = bool(action.get("release", false)) and action.get("actor") != null and action.actor.team == "enemy"
	for event in events:
		match str(event.get("type", "")):
			"damage":
				if event.target.team == "enemy":
					_note_damage(event.target, int(event.amount))
				elif released:
					_calls += 1
			"counter", "dot":
				if event.target.team == "enemy":
					_note_damage(event.target, int(event.amount))
			"crest":
				if released and str(event.event) == "telegraph_braced" and event.unit.team == "player":
					_calls_braced += 1
	_danger = runtime.living("enemy").any(func(foe): return not foe.tags.has("decoy"))


func _note_damage(target: BattleUnit, amount: int) -> void:
	if not _danger:
		return
	_dealt += amount
	if target.tags.has("decoy"):
		_dealt_decoy += amount


func measure(what: String, runtime: EncounterRuntime, won: bool) -> float:
	match what:
		"won":
			return 1.0 if won else 0.0
		"rounds":   # rounds stood before falling; a win stood them all
			return INF if won else float(runtime.rounds_completed() - 1)
		"calls_braced":
			return 1.0 if _calls == 0 else float(_calls_braced) / _calls
		"damage_dealt":
			var total := 0
			var left := 0
			for unit in runtime.enemy_units:
				total += unit.max_hp
				left += maxi(0, unit.hp)
			return 1.0 - float(left) / maxi(1, total)
		"kai_hp":
			return runtime.player_units[0].hp_ratio()
		"ally_hp":
			var worst := 1.0
			for unit in runtime.player_units.slice(1):
				worst = minf(worst, unit.hp_ratio())
			return worst
		"phase":
			var furthest := 1
			for unit in runtime.enemy_units:
				furthest = maxi(furthest, unit.phase_index + 1)
			return float(furthest)
		"focus":
			return 1.0 if _dealt == 0 else 1.0 - float(_dealt_decoy) / _dealt
	push_error("BattleMarks: unknown measure '%s'." % what)
	return 0.0


func evaluate(runtime: EncounterRuntime, won: bool) -> Dictionary:
	## The finished sheet: {title, examiner, rows: [{id, label, grade, line}],
	## commended, remark}, or {} for a fight nobody is marking.
	var sheet: Dictionary = runtime.encounter.get("assessment", {})
	if sheet.is_empty():
		return {}
	var rows: Array = []
	var good := 0
	for mark in sheet.marks:
		var value := measure(str(mark.measure), runtime, won) + 0.0001
		var grade := "good" if value >= float(mark.good) else "fair" if value >= float(mark.fair) else "poor"
		good += int(grade == "good")
		rows.append({"id": str(mark.id), "label": str(mark.label), "grade": grade, "line": str(mark.lines[grade])})
	var praise: Dictionary = sheet.get("commendation", {})
	var commended := not praise.is_empty() and good >= int(praise.good_marks)
	return {
		"id": str(sheet.get("id", runtime.encounter.get("id", ""))), "title": str(sheet.title), "examiner": str(sheet.examiner),
		"rows": rows, "commended": commended, "commendation_flag": str(praise.get("flag", "")),
		"remark": str(praise.line) if commended else str(sheet.get("remark", "")),
	}
