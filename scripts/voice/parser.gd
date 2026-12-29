extends RefCounted

const FreeSpeech := preload("free_speech.gd")
const Coordinates := preload("coordinates.gd")
var skipped_fragments := 0

# Normalized forms from docs/commands.md.
const FORMS := {
	"river": {
		"моста": "bridge", "мосту": "bridge", "мостом": "bridge", "переправе": "bridge", "переправы": "bridge",
		"мельницы": "mill", "мельнице": "mill", "мельничке": "mill",
		"брода": "ford", "броду": "ford", "броде": "ford", "отмели": "ford",
		"высоте": "hill", "высоты": "hill", "холма": "hill", "холме": "hill", "холму": "hill",
		"склада": "depot", "складу": "depot", "складе": "depot", "базе": "depot", "базы": "depot",
		"воротам": "gate", "воротах": "gate", "ворот": "gate", "въезда": "gate", "въезде": "gate", "въезду": "gate",
		"мост": "bridge", "переправу": "bridge", "переправа": "bridge",
		"мельница": "mill", "мельницу": "mill", "мельничку": "mill",
		"брод": "ford", "отмель": "ford",
		"высота": "hill", "высоту": "hill", "холм": "hill",
		"склад": "depot", "базу": "depot", "база": "depot",
		"ворота": "gate", "въезд": "gate",
	},
	"port": {
		"причала": "pier", "причале": "pier", "причалу": "pier", "пирса": "pier", "пирсе": "pier", "пирсу": "pier",
		"ангара": "hangar", "ангаре": "hangar", "ангару": "hangar", "навеса": "hangar", "навесу": "hangar",
		"маяка": "beacon", "маяке": "beacon", "маяку": "beacon", "вышке": "beacon", "вышки": "beacon",
		"крана": "crane", "кране": "crane", "крану": "crane", "подъемнике": "crane", "подъемника": "crane",
		"дока": "dock", "доке": "dock", "доку": "dock", "эллинга": "dock", "эллинге": "dock",
		"форта": "fort", "форту": "fort", "форте": "fort", "бастиона": "fort", "бастионе": "fort",
		"причал": "pier", "пирс": "pier",
		"ангар": "hangar", "навес": "hangar",
		"маяк": "beacon", "вышку": "beacon", "вышка": "beacon",
		"кран": "crane", "подъемник": "crane",
		"док": "dock", "эллинг": "dock",
		"форт": "fort", "бастион": "fort",
	},
	"build": {
		"тесла": "tesla", "теслу": "tesla", "башню тесла": "tesla", "катушку теслы": "tesla",
		"снайпер": "sniper", "снайпера": "sniper", "снайперскую башню": "sniper",
		"пулемет": "mg_nest", "пулеметное гнездо": "mg_nest",
		"миномет": "mortar", "минометный расчет": "mortar",
		"зенитку": "aa_gun", "зенитка": "aa_gun", "пво": "aa_gun",
		"пушку": "at_gun", "пушка": "at_gun", "противотанковую пушку": "at_gun",
		"радар": "radar_tower", "рлс": "radar_tower",
	},
	"ability": {
		"авиацией": "airstrike", "авиация": "airstrike", "авиаударом": "airstrike",
		"артиллерия": "artillery", "артиллерией": "artillery", "залпом": "artillery",
		"импульсом": "emp_flare",
		"авиаудар": "airstrike", "авиацию": "airstrike",
		"залп": "artillery", "артиллерию": "artillery",
		"импульс": "emp_flare", "эми": "emp_flare",
	},
	"activate": {"активируй": ""},
	"special": {"спецрежим": "", "включи навык": "", "активируй навык": "", "включи спецрежим": "", "навык": ""},
	"upgrade": {
		"прокачай": "", "усиль": "", "улучши": "",
	},
}

var _separator := RegEx.create_from_string("[\\p{P}\\p{Z}\\s]+")


const DIRECTIVES := ["огонь по своим координатам", "вызываю огонь на себя", "вызываю огонь на свои координаты", "огонь на себя", "огонь по моим координатам"]


func normalize(raw: String) -> String:
	return _separator.sub(raw.to_lower().replace("ё", "е"), " ", true).strip_edges()


func coordinate_id(raw: String) -> String:
	return Coordinates.resolve(normalize(raw))


func canonicalize_coordinates(normalized: String) -> String:
	return Coordinates.canonicalize(normalized)


# Maintenance never enters the approximate order matcher.
func maintenance(phrase: String, map_id: String) -> Dictionary:
	phrase = canonicalize_coordinates(phrase)
	map_id = vocabulary(map_id)
	if map_id not in ["river", "port"]:
		return {}
	match phrase:
		"подтверждаю снос", "подтверждаю продажу", "подтверждаю демонтаж":
			return {"action": "confirm", "slot_id": ""}
		"отмена", "отмени снос", "отмени продажу", "отмени демонтаж":
			return {"action": "cancel", "slot_id": ""}
	var words := phrase.split(" ")
	if words.size() < 2:
		return {}
	var slot: String = FORMS[map_id].get(words[-1], Coordinates.resolve(words[-1],false))
	if slot == "":
		return {}
	match phrase.left(phrase.rfind(" ")):
		"почини", "ремонт", "отремонтируй", "подлатай", "почини башню на", "подлатай башню на", "обслужи", "сделай ремонт", "проведи ремонт", "выполни ремонт", "почини на", "ремонт на", "восстанови прочность на", "ремонт башни на":
			return {"action": "repair", "slot_id": slot}
		"снеси", "снести", "демонтируй", "убери башню на", "снеси башню на", "демонтируй башню на", "продай", "продать", "продай башню на", "продать башню на", "удали башню на", "удалить башню на", "разбери башню на", "разобрать башню на", "снеси башню в клетке", "продай башню в клетке":
			return {"action": "demolish", "slot_id": slot}
	return {}


const RALLY_PHRASES := [
	"не сдаваться","не сдаемся","не сдавайся","не сдавайтесь","так держать","держимся вместе","держитесь команда",
	"мы справимся","у нас получится","у нас все получится","вперед команда","давай команда","держись команда",
	"огонь","держись","держать","держимся","держитесь","ура","стойте","выстоим",
	"держитесь друзья","мы вместе","не отступаем","держим позицию","не унывать",
	"команда держитесь","все вместе","вперед друзья","выше нос","держимся до конца","выстоим вместе"
]

func rally_count(phrase: String) -> int:
	# Validate the complete transcript; pick longest exact cheer, never
	# extract generic praise from unrelated conversation. At most 20 pulses.
	var words := phrase.split(" ",false)
	var index := 0
	var count := 0
	while index < words.size():
		var length := 0
		for form: String in RALLY_PHRASES:
			var parts := form.split(" ",false)
			if parts.size() > length and index+parts.size() <= words.size() and " ".join(words.slice(index,index+parts.size())) == form:
				length = parts.size()
		if length == 0 or count >= 20:
			return 0
		index += length
		count += 1
	return count


func parse(raw: String, map_id: String, allow_short: bool = false) -> Dictionary:
	return parse_normalized(normalize(raw), map_id, allow_short)


const WAVE_START := ["начатьволну", "запуститьволну", "следующаяволна", "начатьбой", "старт", "пускайволну", "начинаем", "вперед", "пустиволну"]


func parse_normalized(phrase: String, map_id: String, allow_short: bool) -> Dictionary:
	var order := resolve_order(phrase, map_id, allow_short)
	if order.action == "skill":
		return {"action": "none", "target": "", "tower_type": "", "ability_name": ""}
	return order


func resolve_order(phrase: String, map_id: String, allow_short: bool) -> Dictionary:
	map_id = vocabulary(map_id)
	var compact := phrase.replace(" ", "")
	if map_id in ["river", "port"] and compact.length() in range(5, 64) and not FreeSpeech.new(self).has_negated_anchor(phrase):
		compact = _canonical_order(compact, map_id)
		var command := _match_order(compact, map_id, allow_short) if not compact.is_empty() else {}
		if not command.is_empty():
			return command
	# Accept one complete coordinate order on the strict legacy API too.
	# The free-speech parser calls _match_order, not resolve_order, so
	# this bridge cannot recurse. Never fuzzy-match raw cell letters/rows.
	var orders := FreeSpeech.new(self).interpret(phrase,map_id,allow_short)
	if orders.size() == 1 and orders[0].kind == "order" and Coordinates.is_id(orders[0].order.target):
		return orders[0].order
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
				if skill and has_na != (action == "special"):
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


const TACTICS := {
	"ускорь": ["speed", "2"], "быстрее": ["speed", "2"], "двойная скорость": ["speed", "2"],
	"обычная скорость": ["speed", "1"], "замедли": ["speed", "1"],
	"пауза": ["pause", ""], "стоп": ["pause", ""], "поставь на паузу": ["pause", ""],
	"продолжить": ["resume", ""], "продолжай": ["resume", ""], "снять паузу": ["resume", ""],
	"помощь": ["help", ""], "какие команды": ["help", ""], "покажи команды": ["help", ""],
	"закрыть помощь": ["close_help", ""], "понятно": ["close_help", ""],
	"начать заново": ["restart", ""], "перезапустить бой": ["restart", ""],
	"вернуться в меню": ["menu", ""], "выйти в меню": ["menu", ""],
}
const TARGET_ACTIONS := {
	"выбери": "select", "выбрать": "select", "выбери башню на": "select",
	"смени цель на": "target", "сменить цель на": "target",
	"мощность на": "branch_power", "выбери мощность на": "branch_power",
	"скорострельность на": "branch_speed", "выбери скорострельность на": "branch_speed",
}
const UNITS := {"пехоту":"I","бтр":"B","дрон":"D","танк":"T","бегун":"S","бегуна":"S","тяжелый":"H","тяжелого":"H","тяжелый отряд":"H","тень":"C","тени":"C","искру":"R","искра":"R","щит":"V","щита":"V","мотылек":"M","мотылька":"M"}


func vocabulary(map_id: String) -> String:
	return "river" if map_id in ["canyon", "tundra", "marsh", "forest", "station", "quarry", "islands", "ridge"] else map_id


func tactical(phrase: String, map_id: String) -> Array:
	phrase = canonicalize_coordinates(phrase)
	if vocabulary(map_id) in ["river","port"] and Coordinates.is_marker_selection(phrase):
		return ["select", Coordinates.resolve(phrase)]
	if TACTICS.has(phrase):
		return TACTICS[phrase]
	var boundary := phrase.rfind(" ")
	if boundary < 0:
		return []
	var verb := phrase.left(boundary)
	var arg := phrase.substr(boundary + 1)
	if verb in ["отправь", "пошли"] and UNITS.has(arg):
		return ["send", UNITS[arg]]
	var places := vocabulary(map_id)
	if places in ["river", "port"] and TARGET_ACTIONS.has(verb):
		var slot: String = FORMS[places].get(arg, Coordinates.resolve(arg,false))
		if slot != "":
			return [TARGET_ACTIONS[verb], slot]
	return []


const VERBS := {
	"поставь": "build", "построй": "build", "ставь": "build", "установи": "build",
	"вызови": "ability", "дай": "ability", "накрой": "ability", "нанеси": "ability",
}
const PREPOSITIONS := ["около", "возле", "на", "у", "к"]


# Only remove a conversational wrapper if the remaining object and place
# can form one order. Never search for an order inside arbitrary speech.
func _canonical_order(text: String, places: String) -> String:
	var family := ""
	for verb: String in VERBS:
		if text.begins_with(verb):
			family = VERBS[verb]
			text = text.substr(verb.length())
			break
	var lead := ""
	for prep: String in PREPOSITIONS:
		if text.begins_with(prep):
			lead = prep
			break
	for slot: String in FORMS[places]:
		if text.ends_with(slot):
			var head := text.left(-slot.length())
			for prep: String in PREPOSITIONS:
				if not head.ends_with(prep):
					continue
				var obj := head.trim_suffix(prep)
				if family == "" or _known_object(obj, family):
					return obj + "на" + slot
			if family != "":
				return ""
		if lead == "" and family != "ability":
			continue
		if text.begins_with(lead + slot):
			var obj := text.substr(lead.length() + slot.length())
			var required := family
			if family == "":
				for verb: String in VERBS:
					if obj.begins_with(verb):
						obj = obj.trim_prefix(verb)
						required = VERBS[verb]
						break
			if _known_object(obj, required):
				return obj + "на" + slot
	return text if family == "" else ""


func _known_object(word: String, family: String) -> bool:
	for kind: String in ["build", "ability"]:
		if family != "" and family != kind:
			continue
		for form: String in FORMS[kind]:
			if word == form.replace(" ", ""):
				return true
	return false

## Ordered commands for a natural utterance. The original strict API remains
## available for the command table, compatibility and the final-game directive.
func parse_utterance(raw: String, map_id: String, allow_short: bool = false) -> Array[Dictionary]:
	var interpreter := FreeSpeech.new(self)
	var result: Array[Dictionary] = interpreter.interpret(raw,map_id,allow_short)
	skipped_fragments = interpreter.skipped
	return result

# Used only by the live voice UI. No inferred action or location is executed.
func incomplete_prefix(raw: String,map_id: String) -> String:
	return FreeSpeech.new(self).incomplete_prefix(raw,map_id)


func continuation_place(raw: String,map_id: String,heard := false,require_prep := false) -> String:
	return FreeSpeech.new(self).continuation_place(raw,map_id,heard,require_prep)


func continuation_object(raw: String,map_id: String) -> String:
	return FreeSpeech.new(self).continuation_object(raw,map_id)


func place_label(raw: String,map_id: String) -> String:
	return FreeSpeech.new(self).place_label(raw,map_id)


func object_label(raw: String,map_id: String) -> String:
	return FreeSpeech.new(self).object_label(raw,map_id)
