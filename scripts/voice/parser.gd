extends RefCounted

# Normalized forms from docs/commands.md.
const FORMS := {
	"river": {
		"мост": "bridge", "переправу": "bridge", "переправа": "bridge",
		"мельница": "mill", "мельницу": "mill", "мельничку": "mill",
		"брод": "ford", "отмель": "ford",
		"высота": "hill", "высоту": "hill", "холм": "hill",
		"склад": "depot", "базу": "depot", "база": "depot",
		"ворота": "gate", "въезд": "gate",
	},
	"port": {
		"причал": "pier", "пирс": "pier",
		"ангар": "hangar", "навес": "hangar",
		"маяк": "beacon", "вышку": "beacon", "вышка": "beacon",
		"кран": "crane", "подъемник": "crane",
		"док": "dock", "эллинг": "dock",
		"форт": "fort", "бастион": "fort",
	},
	"build": {
		"пулемет": "mg_nest", "пулеметное гнездо": "mg_nest",
		"миномет": "mortar", "минометный расчет": "mortar",
		"зенитку": "aa_gun", "зенитка": "aa_gun", "пво": "aa_gun",
		"пушку": "at_gun", "пушка": "at_gun", "противотанковую пушку": "at_gun",
		"радар": "radar_tower", "рлс": "radar_tower",
	},
	"ability": {
		"авиаудар": "airstrike", "авиацию": "airstrike",
		"залп": "artillery", "артиллерию": "artillery",
		"импульс": "emp_flare", "эми": "emp_flare",
	},
	"upgrade": {
		"усиль": "", "улучши": "",
	},
}

var _separator := RegEx.create_from_string("[\\p{P}\\p{Z}\\s]+")


func parse(raw: String, map_id: String) -> Dictionary:
	var empty := {"action": "none", "target": "", "tower_type": "", "ability_name": ""}
	if map_id in ["river", "port"]:
		var phrase := _separator.sub(raw.to_lower().replace("ё", "е"), " ", true).strip_edges()
		var parts := phrase.split(" на ")
		var actions: Array = ["build", "ability"]
		if parts.size() == 1:
			parts = phrase.split(" ", true, 1)
			actions = ["upgrade"]
		if parts.size() == 2 and FORMS[map_id].has(parts[1]):
			var match_action := ""
			for action: String in actions:
				if FORMS[action].has(parts[0]):
					if not match_action.is_empty():
						print("Voice: неоднозначная команда")
						return empty
					match_action = action
			if not match_action.is_empty():
				var id: String = FORMS[match_action][parts[0]]
				return {
					"action": match_action, "target": FORMS[map_id][parts[1]],
					"tower_type": id if match_action == "build" else "",
					"ability_name": id if match_action == "ability" else "",
				}
	print("Voice: неизвестная карта или команда")
	return empty
