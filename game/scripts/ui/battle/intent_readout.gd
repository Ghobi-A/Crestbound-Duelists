extends RefCounted
class_name IntentReadout
## Planning-phase wording for enemy intent and ready counters. Every number
## comes from BattleResolver.pending_threats / the unit itself; this file
## only chooses the words.


static func when_text(rounds: int) -> String:
	if rounds <= 0: return "this round"
	if rounds == 1: return "next round"
	return "in %d rounds" % rounds


static func percent(fraction: float) -> String:
	return "%d%%" % roundi(fraction * 100.0)


static func threat_line(threats: Array, viewer: BattleUnit) -> String:
	## One line for the message plate, written for the Duelist being
	## commanded: their own danger first, then any other coiled attack.
	var mine: Array = threats.filter(func(threat): return threat.targets.has(viewer))
	var shown: Dictionary = mine[0] if not mine.is_empty() else (threats[0] if not threats.is_empty() else {})
	if shown.is_empty():
		return ""
	var move_name := str(shown.move.get("name", "?"))
	var when := when_text(int(shown.rounds))
	var extra := "" if threats.size() <= 1 else "  (+%d more)" % (threats.size() - 1)
	if shown.targets.has(viewer):
		var hit: Vector2i = shown.hits[viewer]
		return "%s aims %s at %s %s: %d–%d. Brace takes %s.%s" % [
			shown.caster.display_name, move_name,
			viewer.display_name, when, hit.x, hit.y, percent(float(shown.guarded[viewer])), extra]
	if shown.targets.is_empty():
		return "%s's %s lands %s.%s" % [shown.caster.display_name, move_name, when, extra]
	var names: Array = shown.targets.map(func(unit): return unit.display_name)
	return "%s will hit %s %s.%s" % [move_name, " & ".join(PackedStringArray(names)), when, extra]


static func riposte_line(unit: BattleUnit, bonus: float) -> String:
	if unit.riposte_rounds <= 0:
		return ""
	return "Riposte ready: %s's next attack deals +%s." % [unit.display_name, percent(bonus)]


static func brace_hint(threats: Array, viewer: BattleUnit) -> Dictionary:
	## Brace row note/description when the commanded unit is the target.
	for threat in threats:
		if threat.targets.has(viewer):
			return {
				"note": "THREAT",
				"description": "%s lands %s. Braced, you take %s of it." % [
					str(threat.move.get("name", "?")), when_text(int(threat.rounds)), percent(float(threat.guarded[viewer]))],
			}
	return {}
