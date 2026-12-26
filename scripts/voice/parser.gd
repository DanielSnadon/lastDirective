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
	"activate": {"активируй": ""},
	"special": {"спецрежим": ""},
	"upgrade": {
		"усиль": "", "улучши": "",
	},
}

var _separator := RegEx.create_from_string("[\\p{P}\\p{Z}\\s]+")


const DIRECTIVES := ["огонь по своим координатам", "вызываю огонь на себя"]


func normalize(raw: String) -> String:
	return _separator.sub(raw.to_lower().replace("ё", "е"), " ", true).strip_edges()


# Maintenance never enters the approximate order matcher.
func maintenance(phrase: String, map_id: String) -> Dictionary:
	if map_id not in ["river", "port"]:
		return {}
	match phrase:
		"подтверждаю снос":
			return {"action": "confirm", "slot_id": ""}
		"отмена":
			return {"action": "cancel", "slot_id": ""}
	var words := phrase.split(" ")
	if words.size() != 2 or not FORMS[map_id].has(words[1]):
		return {}
	var slot: String = FORMS[map_id][words[1]]
	match words[0]:
		"почини", "ремонт", "отремонтируй":
			return {"action": "repair", "slot_id": slot}
		"снеси", "снести", "демонтируй":
			return {"action": "demolish", "slot_id": slot}
	return {}


func rally_count(phrase: String) -> int:
	# Validate the entire transcript before publishing any impulses.
	var words := phrase.split(" ")
	var index := 0
	var count := 0
	while index < words.size():
		match words[index]:
			"огонь", "держись", "держать":
				index += 1
			"не":
				if index + 1 >= words.size() or words[index + 1] != "сдаваться":
					return 0
				index += 2
			_:
				return 0
		count += 1
	return count


func parse(raw: String, map_id: String, allow_short: bool = false) -> Dictionary:
	return parse_normalized(normalize(raw), map_id, allow_short)


const WAVE_START := ["начатьволну", "запуститьволну", "следующаяволна", "начатьбой", "старт"]


func parse_normalized(phrase: String, map_id: String, allow_short: bool) -> Dictionary:
	var order := resolve_order(phrase, map_id, allow_short)
	if order.action == "skill":
		return {"action": "none", "target": "", "tower_type": "", "ability_name": ""}
	return order


func resolve_order(phrase: String, map_id: String, allow_short: bool) -> Dictionary:
	var compact := phrase.replace(" ", "")
	if map_id in ["river", "port"] and compact.length() in range(5, 40):
		var command := _match_order(compact, map_id, allow_short)
		if not command.is_empty():
			return command
	print("Voice: неизвестная или неоднозначная команда")
	return {"action": "none", "target": "", "tower_type": "", "ability_name": ""}


func _match_order(text: String, map_id: String, allow_short: bool) -> Dictionary:
	# An exact place name locks the target, even on the wrong map.
	var other := "port" if map_id == "river" else "river"
	for foreign: String in FORMS[other]:
		if text.ends_with(foreign):
			return {}
	var slots: Dictionary = FORMS[map_id]
	var exact := ""
	for slot: String in slots:
		if text.ends_with(slot):
			exact = slot
			break

	# Keep the grammar boundary intact. A long tower name must not pay
	# for a missing preposition, an unrelated target or a second order.
	var best := 100
	var winners := {}
	for slot: String in slots:
		if exact != "" and exact != slot:
			continue
		var budget := 0 if exact != "" else maxi(1, floori(slot.length() * 0.2))
		for size: int in range(slot.length() - budget, slot.length() + budget + 1):
			if size >= text.length():
				continue
			var suffix := text.right(size)
			var cost := 0 if suffix == slot else _distance(suffix, slot)
			if cost > budget or cost > best:
				continue
			var prefix := text.left(-size)
			var has_na := prefix.ends_with("на")
			var word := prefix.trim_suffix("на")
			for action: String in ["upgrade", "build", "ability", "activate", "special"]:
				var skill := action in ["activate", "special"]
				if skill and (map_id != "river" or has_na != (action == "special")):
					continue
				if action == "upgrade" and has_na:
					continue
				if not skill and not has_na and action != "upgrade" and not (allow_short and action == "ability"):
					continue
				for form: String in FORMS[action]:
					var ref := form.replace(" ", "")
					var length := ref.length() + slot.length() + (2 if has_na else 0)
					var limit := mini(best, floori(length * 0.2))
					if cost + absi(ref.length() - word.length()) > limit:
						continue
					var score := cost + (0 if ref == word else _distance(word, ref))
					if score > limit or score - cost >= ref.length():
						continue
					if score < best:
						winners.clear()
						best = score
					var id: String = FORMS[action][form]
					var target: String = slots[slot]
					var kind := "skill" if skill else action
					winners[[kind, target, id]] = {
						"action": kind, "target": target,
						"tower_type": id if action == "build" else "",
						"ability_name": id if action == "ability" else "",
					}
	return winners.values()[0] if winners.size() == 1 else {}


func _distance(a: String, b: String) -> int:
	var row := range(b.length() + 1)
	for i: int in a.length():
		var diagonal: int = row[0]
		row[0] = i + 1
		for j: int in b.length():
			var above: int = row[j + 1]
			var edit := 0 if a[i] == b[j] else 1
			row[j + 1] = mini(diagonal + edit, 1 + mini(above, row[j]))
			diagonal = above
	return row[b.length()]
