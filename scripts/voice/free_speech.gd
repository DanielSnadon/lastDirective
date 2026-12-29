extends RefCounted
## Flexible local interpretation of finalized Russian transcripts for the game.
## No command is inferred from arbitrary substrings: match an entire clause
## (or a full segmentation into clauses), then dispatch only canonical game IDs.

const FILLERS := ["ну","давай","давайте","пожалуйста","короче","значит","так","вот","э","эм","ээ","эээ","мм","ка","сейчас","ладно","окей","хорошо","типа","блин","наверное","сначала","сразу","побыстрее","поскорее","можешь","можете","попробуй","попробуйте","еще","подожди","секунду","секундочку","погоди","слушай","слушайте","бро","чувак","внимание","прямо","теперь","да","быстро","аккуратно"]
const BREAKS := ["и","а","потом","затем","далее","следом","дальше","плюс","|"]
const NEGATIVE := ["не","нет","нельзя","никогда","без","если","ли","вместо","почему","зачем","сказал","сказали","сказала","сказать","говорил","говорила","говорит","думал","думала","расскажи","представь","например","допустим","цитирую","опиши","объясни","написал","написала","написано","просил","просила","просили","спросил","спросила","спросили","прочитал","прочитала","слышал","слышала","услышал","услышала"]
const EXCLUSIVE := ["снеси","снести","демонтируй","демонтировать","убери","подтверждаю","подтвердить","отмена","снос","сноса"]
const BUILD_VERBS := {
	"поставь":"build","построй":"build","ставь":"build","установи":"build",
	"поставить":"build","построить":"build","ставим":"build","строим":"build","строй":"build","строить":"build","построим":"build","добавь":"build","установить":"build","размести":"build",
	"вызови":"ability","дай":"ability","накрой":"ability","нанеси":"ability","вызвать":"ability","используй":"ability","применить":"ability","примени":"ability","вызов":"ability",
}
const TARGET_VERBS := {
	"прокачай":"upgrade","усиль":"upgrade","улучши":"upgrade","улучшить":"upgrade","усилить":"upgrade","прокачать":"upgrade","улучшим":"upgrade","прокачиваем":"upgrade","усилим":"upgrade",
	"активируй":"skill","активируй навык":"skill","включи навык":"skill","включи спецрежим":"skill","спецрежим":"skill","навык":"skill","прожми навык":"skill","используй навык":"skill","включи умение":"skill","активируй умение":"skill",
	"выбери":"select","выбрать":"select","выбери башню":"select",
	"смени цель":"target","сменить цель":"target",
	"мощность":"branch_power","мощь":"branch_power","выбери мощность":"branch_power","выбери мощь":"branch_power","ветка мощи":"branch_power","выбери ветку мощь":"branch_power","выбери ветку мощность":"branch_power","выбери ветку мощности":"branch_power","путь мощи":"branch_power","путь мощности":"branch_power",
	"путь импульс":"branch_power","путь метеор":"branch_power","путь призма":"branch_power","путь титан":"branch_power","путь маяк":"branch_power","путь молния":"branch_power","путь фокус":"branch_power",
	"скорострельность":"branch_speed","выбери скорострельность":"branch_speed","темп":"branch_speed","выбери темп":"branch_speed","ветка темпа":"branch_speed","выбери ветку темпа":"branch_speed","выбери ветку темп":"branch_speed","путь темпа":"branch_speed",
	"путь шквал":"branch_speed","путь иней":"branch_speed","путь рой":"branch_speed","путь купол":"branch_speed","путь полюс":"branch_speed","путь эхо":"branch_speed",
}
const OBJECT_ALIASES := {
	"элитка":"aa_gun","элитку":"aa_gun","ракетка":"aa_gun","ракетку":"aa_gun",
	"зенит":"aa_gun","зенитную":"aa_gun","зенитная":"aa_gun","зенитную установку":"aa_gun","зенитную башню":"aa_gun",
	"пулеметку":"mg_nest","пулеметную башню":"mg_nest","пулеметчик":"mg_nest","пулеметчика":"mg_nest",
	"минометчик":"mortar","минометчика":"mortar","минометную башню":"mortar",
	"противотанковая пушка":"at_gun","противотанковая":"at_gun","противотанковую":"at_gun",
	"радиолокатор":"radar_tower","радиолокационную башню":"radar_tower","катушку":"tesla","катушка":"tesla",
	"снайперку":"sniper","снайперка":"sniper","снайперскую":"sniper"
}
const ABILITY_ALIASES := {"авиа":"airstrike","авианалет":"airstrike","артобстрел":"artillery","электроимпульс":"emp_flare"}
const EXTRA_TACTICS := {
	"ускорить":["speed","2"],"ускоряемся":["speed","2"],"в два раза быстрее":["speed","2"],"скорость два":["speed","2"],"скорость один":["speed","1"],"нормальная скорость":["speed","1"],"медленнее":["speed","1"],
	"остановись":["pause",""],"останови игру":["pause",""],"пауза пожалуйста":["pause",""],"возобнови":["resume",""],"продолжи":["resume",""],"продолжить игру":["resume",""],
	"покажи помощь":["help",""],"что можно сказать":["help",""],"закрой помощь":["close_help",""],"закрыть справку":["close_help",""],
	"карта противника":["rival_map","show"],"покажи карту противника":["rival_map","show"],"покажи карту врага":["rival_map","show"],"карта врага":["rival_map","show"],"карту врага":["rival_map","show"],"моя карта":["rival_map","hide"],"покажи мою карту":["rival_map","hide"],"своя карта":["rival_map","hide"],"на свою карту":["rival_map","hide"],"переключи карту":["rival_map","toggle"],
	"приказы противнику":["orders_tab","show"],"открой приказы":["orders_tab","show"],"открой вкладку приказов":["orders_tab","show"],"открой вкладку отправки":["orders_tab","show"],"закрой приказы":["orders_tab","hide"],"закрой вкладку приказов":["orders_tab","hide"],"переключи приказы":["orders_tab","toggle"],
}
const WAVES := ["начни волну","начнем волну","начинаем волну","запускай волну","запусти волну","пускай волну","пускай следующую волну","давай следующую","следующую волну","следующая","следующую","новая волна","начни бой","запускаем волну","поехали","запускай","стартуй","начинай"]
const PREPS := ["на","у","к","около","возле","в"]
const UNIT_FORMS := {"пехоту":"I","пехота":"I","пехотинцев":"I","бтр":"B","дрон":"D","дрона":"D","танк":"T"}
const LABELS := {
	"bridge":"мост","mill":"мельница","ford":"брод","hill":"высота","depot":"склад","gate":"ворота",
	"pier":"причал","hangar":"ангар","beacon":"маяк","crane":"кран","dock":"док","fort":"форт",
	"mg_nest":"Пулемёт","mortar":"Миномёт","aa_gun":"Зенитка","at_gun":"Пушка","radar_tower":"Радар","tesla":"Тесла","sniper":"Снайпер",
	"airstrike":"Авиаудар","artillery":"Залп","emp_flare":"Импульс","upgrade":"Улучшить","skill":"Навык",
	"select":"Выбрать","target":"Сменить режим","branch_power":"Ветка мощи","branch_speed":"Ветка темпа",
	"speed":"Скорость","pause":"Пауза","resume":"Продолжить","help":"Справка","close_help":"Закрыть справку",
	"restart":"Заново","menu":"Меню","send":"Отправить","I":"пехоту","B":"БТР","D":"дрон","T":"танк",
	"repair":"Ремонт","demolish":"Снос","confirm":"Подтвердить","cancel":"Отмена",
}
var _p: RefCounted
var _punct := RegEx.create_from_string("[,;.!?…\\n]+")
var _memo := {}
var _single_cache := {}
var _map := ""
var _short := false
var skipped := 0

func _init(parser: RefCounted) -> void:
	_p = parser


func interpret(raw: String, map_id: String, allow_short: bool = false) -> Array[Dictionary]:
	skipped = 0
	_map = _p.vocabulary(map_id)
	_short = allow_short
	_memo.clear()
	_single_cache.clear()
	var out: Array[Dictionary] = []
	if _map not in ["river","port"] or raw.length() > 450:
		return out
	var whole: String = _p.normalize(raw)
	if whole.is_empty():
		return out
	# Semantically sensitive game actions remain exact and exclusive. A chain
	# cannot create and confirm the same sale/demolition or trigger the finale.
	var maintenance: Dictionary = _p.maintenance(whole, map_id)
	if not maintenance.is_empty():
		out.append(_maintenance(maintenance))
		return out
	var tokens: PackedStringArray = whole.split(" ",false)
	if tokens.size() > 72:
		return out
	for word: String in tokens:
		if word in NEGATIVE or word in EXCLUSIVE:
			return out
	# A complete command is preferred over punctuation boundaries (a speaker
	# may pause between the object and its location).
	var direct := _single(whole,"")
	if direct.is_empty():
		direct = _legacy_single(_clean(whole))
	if not direct.is_empty():
		out.append(direct)
		return out
	# Preserve punctuation and spoken connectors as possible clause boundaries.
	var marked: String = _punct.sub(raw, " \ue000 ", true)
	var clean: String = _p.normalize(marked)
	clean = clean.replace("\ue000"," | ").replace("после этого"," затем ").replace("после того"," затем ")
	var groups: Array[PackedStringArray] = []
	var group := PackedStringArray()
	var context := ""
	for word: String in clean.split(" ",false):
		if word in BREAKS:
			if not group.is_empty():
				groups.append(group)
				group = PackedStringArray()
		else:
			group.append(word)
	if not group.is_empty():
		groups.append(group)
	for words: PackedStringArray in groups:
		var prepared := _clean(" ".join(words))
		if prepared.is_empty():
			continue
		var parts := prepared.split(" ",false)
		_memo.clear()
		var result: Array = _segment(parts,0,context)
		if result.is_empty():
			var legacy := _legacy_single(prepared)
			if not legacy.is_empty():
				result = [legacy]
		if result.is_empty():
			var extracted := _extract_explicit(parts,context)
			if not extracted.is_empty():
				result = [extracted]
				skipped += 1
		if result.is_empty():
			# If an unrecognized fragment still mentions a valid resource or
			# place, the sentence may be an ambiguous compound instruction.
			# Reject it rather than guessing which location the player meant.
			if _orphan(parts):
				return []
			skipped += 1
			continue
		for action: Dictionary in result:
			out.append(action)
			context = action.get("slot","")
			if out.size() > 8:
				return []
	# A menu/restart action changes the entire context; no compound execution.
	for action: Dictionary in out:
		if out.size() > 1 and action.kind == "tactic" and action.action in ["menu","restart"]:
			return []
	return out


func _clean(phrase: String) -> String:
	# Common conversational wrappers are removed, not arbitrary vocabulary.
	var padded := " " + phrase + " "
	for pair: Array in [[" для начала "," "],[" будь добр "," "],[" будь добра "," "],[" хочу чтобы ты "," "],[" в районе "," на "],[" рядом с "," у "],[" возле самого "," возле "],[" у самого "," у "],[" на самом "," на "],[" можешь ли "," можешь "]]:
		padded = padded.replace(pair[0],pair[1])
	var kept := PackedStringArray()
	for word: String in padded.split(" ",false):
		if word not in FILLERS:
			kept.append(word)
	return " ".join(kept)


func _segment(words: PackedStringArray, index: int, context: String) -> Array:
	if index >= words.size():
		return []
	var key := "%d:%s" % [index,context]
	if _memo.has(key):
		return _memo[key]
	var best: Array = []
	# Each match must consume a complete clause, and the remaining sequence
	# must also be recognized. Never search for command substrings in chatter.
	for end: int in range(mini(words.size(), index + 12), index, -1):
		var candidate := _single(" ".join(words.slice(index,end)),context)
		if candidate.is_empty():
			continue
		var rest: Array = []
		if end < words.size():
			rest = _segment(words,end,candidate.get("slot",""))
			if rest.is_empty():
				continue
		var result := [candidate] + rest
		if best.is_empty():
			best = result
		elif _signature(best) != _signature(result):
			_memo[key] = []
			return []
	_memo[key] = best
	return best


func _signature(actions: Array) -> String:
	var keys := PackedStringArray()
	for item: Dictionary in actions:
		keys.append(str(item.get("order",[])) + "/" + item.get("kind","") + "/" + item.get("action","") + "/" + item.get("arg",""))
	return ";".join(keys)


func _extract_explicit(words: PackedStringArray, context: String) -> Dictionary:
	# A more conversational transcript can contain unrelated words. Only
	# extract a clause with an explicit verb and no leftover game vocabulary.
	# Noun phrases mentioned in ordinary conversation are not commands.
	var found := {}
	if words.size() > 20:
		return {}
	for start: int in words.size():
		var marker := words[start]
		if marker not in ["поставь","построй","ставь","установи","строй","добавь","размести","вызови","дай","накрой","нанеси","примени","используй","улучши","усиль","прокачай","активируй","включи","выбери","смени","отправь","пошли","начни","запусти","начинай","покажи","закрой","открой"]:
			continue
		if _orphan(words.slice(0,start)):
			continue
		for end: int in range(mini(words.size(),start+12),start+1,-1):
			if _orphan(words.slice(end)):
				continue
			var action := _single(" ".join(words.slice(start,end)),context)
			# UI context changes and confirmations aren't extracted from chatter.
			if action.is_empty() or action.kind == "maintenance" or (action.kind == "tactic" and action.action in ["menu","restart"]):
				continue
			found[_signature([action])] = action
	return found.values()[0] if found.size() == 1 else {}


func _orphan(words: PackedStringArray) -> bool:
	# Exact vocabulary alone is not an instruction, and an orphan following
	# a valid command often means the requested compound syntax is ambiguous.
	for word: String in words:
		if _p.FORMS["river"].has(word) or _p.FORMS["port"].has(word) or word in ["волна","волну","бой","старт","приказы","навык","умение","команда","команды"] or _p.FORMS["build"].has(word) or _p.FORMS["ability"].has(word) or OBJECT_ALIASES.has(word) or ABILITY_ALIASES.has(word) or BUILD_VERBS.has(word) or TARGET_VERBS.has(word):
			return true
	return false


func _legacy_single(phrase: String) -> Dictionary:
	# Keep the original compact-command grammar for anomalous recognizer
	# spacing and its established double-typo cases. Do this only once for
	# the *entire* clause, never for a sliding substring.
	var words := phrase.split(" ",false)
	if words.size() > 8:
		return {}
	for word: String in words:
		if word in BREAKS or word in NEGATIVE or word in EXCLUSIVE:
			return {}
	var compact := phrase.replace(" ","")
	if compact.length() not in range(5,64):
		return {}
	compact = _p._canonical_order(compact,_map)
	if compact.is_empty():
		return {}
	var command: Dictionary = _p._match_order(compact,_map,_short)
	if command.is_empty():
		return {}
	return _order(command.action,command.target,command.tower_type+command.ability_name)


func _single(raw: String, context: String) -> Dictionary:
	var phrase := _clean(raw)
	var key := phrase + ":" + context
	if _single_cache.has(key):
		return _single_cache[key]
	var answer := _parse_single(phrase,context)
	_single_cache[key] = answer
	return answer


func _parse_single(phrase: String, context: String) -> Dictionary:
	if phrase.is_empty():
		return {}
	var words := phrase.split(" ",false)
	for word: String in words:
		if word in BREAKS or word in NEGATIVE or word in EXCLUSIVE:
			return {}
	var tactics: Array = _p.tactical(phrase,_map)
	if tactics.is_empty() and EXTRA_TACTICS.has(phrase):
		tactics = EXTRA_TACTICS[phrase]
	if not tactics.is_empty():
		return _tactic(tactics[0],tactics[1])
	if phrase.replace(" ","") in _p.WAVE_START or phrase in WAVES:
		return {"kind":"wave", "label":"Начать волну"}
	var repair: Dictionary = _p.maintenance(phrase,_map)
	if repair.get("action","") == "repair":
		return _maintenance(repair)
	if words.size() == 2 and words[0] in ["отправь","отправить","пошли","посылай","пошлем"] and UNIT_FORMS.has(words[1]):
		return _tactic("send",UNIT_FORMS[words[1]])
	var targeted := _target_order(words,context)
	if not targeted.is_empty():
		return targeted
	return _object_order(words)


func _target_order(words: PackedStringArray, context: String) -> Dictionary:
	var found := {}
	for end: int in range(1,mini(5,words.size())):
		var verb := " ".join(words.slice(0,end))
		var action := _lexeme(verb,TARGET_VERBS,{},true)
		if action == "":
			continue
		# Fuzzy action verbs only if the target is literal (both fields must
		# not be guessed); malformed destructive verbs are never approximated.
		var tail := words.slice(end)
		if tail.size() > 1 and tail[0] in ["башню","башне","башни","позицию"]:
			tail.remove_at(0)
		if tail.size() > 1 and tail[0] in PREPS:
			tail.remove_at(0)
		if tail.size() > 1 and tail[0] == "этой":
			tail.remove_at(0)
		var place := " ".join(tail)
		var slot := context if place in ["ее","его","ту башню","эту башню","там"] else _slot(place, TARGET_VERBS.has(verb) or _is_compact_exact(verb,TARGET_VERBS))
		if slot == "":
			continue
		var candidate: Dictionary
		if action in ["upgrade","skill"]:
			candidate = _order(action,slot,"")
		else:
			candidate = _tactic(action,slot)
		found[str([action,slot])] = candidate
	return found.values()[0] if found.size() == 1 else {}


func _object_order(original: PackedStringArray) -> Dictionary:
	var words := original.duplicate()
	var family := ""
	# Explicit command verb at the start or end.
	if words.size() > 2 and BUILD_VERBS.has(words[0]):
		family = BUILD_VERBS[words[0]]
		words.remove_at(0)
	elif words.size() > 2 and BUILD_VERBS.has(words[-1]):
		family = BUILD_VERBS[words[-1]]
		words.remove_at(words.size()-1)
	if words.size() < 2:
		return {}
	var found := {}
	# "объект на место".
	for i: int in range(1, words.size()-1):
		if words[i] in PREPS:
			_offer(found," ".join(words.slice(0,i))," ".join(words.slice(i+1)),family,true)
	# "на место (поставь) объект".
	if words[0] in PREPS:
		for i: int in range(2,words.size()):
			var f := family
			var start := i
			if BUILD_VERBS.has(words[i]) and i+1 < words.size():
				if f != "" and f != BUILD_VERBS[words[i]]:
					continue
				f = BUILD_VERBS[words[i]]
				start = i+1
			_offer(found," ".join(words.slice(start))," ".join(words.slice(1,i)),f,true)
	# With an explicit verb a preposition can be dropped, e.g.
	# "поставь зенитку мост". Bare shortcuts stay phase-limited.
	if family != "" or _short:
		var f := family if family != "" else "ability"
		for i: int in range(1,words.size()):
			_offer(found," ".join(words.slice(0,i))," ".join(words.slice(i)),f,false)
			if family != "":
				_offer(found," ".join(words.slice(i))," ".join(words.slice(0,i)),f,false)
	return found.values()[0] if found.size() == 1 else {}


func _offer(result: Dictionary, object: String, place: String, family: String, has_prep: bool) -> void:
	if object.is_empty() or place.is_empty():
		return
	var object_words := object.split(" ",false)
	if object_words.size() > 4:
		return
	var slot := _slot(place,has_prep)
	if slot == "":
		return
	var exact_slot := _slot(place,false) != ""
	var families := [family] if family != "" else ["build","ability"]
	for kind: String in families:
		var aliases := OBJECT_ALIASES if kind == "build" else ABILITY_ALIASES
		var id := _lexeme(object,_p.FORMS[kind],aliases,exact_slot)
		if id == "":
			continue
		result[str([kind,slot,id])] = _order(kind,slot,id)


func _slot(phrase: String, fuzzy: bool) -> String:
	if phrase.is_empty() or phrase.split(" ",false).size() > 2:
		return ""
	var other := "port" if _map == "river" else "river"
	if _lexeme(phrase,_p.FORMS[other],{},false) != "":
		return ""
	return _lexeme(phrase,_p.FORMS[_map],{},fuzzy)


func _is_compact_exact(value: String, dictionary: Dictionary) -> bool:
	var compact := value.replace(" ","")
	for form: String in dictionary:
		if compact == form.replace(" ",""):
			return true
	return false


func _lexeme(phrase: String, forms: Dictionary, aliases: Dictionary, fuzzy: bool) -> String:
	if forms.has(phrase):
		return forms[phrase]
	if aliases.has(phrase):
		return aliases[phrase]
	# Vosk sometimes splits compounds, e.g. "зенит ка".
	var compact := phrase.replace(" ","")
	if compact.length() < 3:
		return ""
	for form: String in forms:
		if compact == form.replace(" ",""):
			return forms[form]
	for form: String in aliases:
		if compact == form.replace(" ",""):
			return aliases[form]
	if not fuzzy or compact.length() < 4:
		return ""
	# Compare only plausible words of similar length. One edit for short
	# names, two on longer words; do not fuzz aliases recursively.
	var budget := 2 if compact.length() >= 8 else 1
	var best := budget + 1
	var winners := {}
	for form: String in forms:
		var ref := form.replace(" ","")
		if ref.length() < 4 or absi(ref.length()-compact.length()) > budget:
			continue
		var cost: int = _p._distance(compact,ref)
		if cost == 2 and _adjacent_swap(compact,ref):
			cost = 1
		if cost > budget or cost > best:
			continue
		if cost < best:
			best = cost
			winners.clear()
		winners[forms[form]] = true
	return str(winners.keys()[0]) if winners.size() == 1 else ""


func _adjacent_swap(a: String,b: String) -> bool:
	if a.length() != b.length():
		return false
	var first := -1
	for i: int in a.length():
		if a[i] == b[i]:
			continue
		if first < 0:
			first = i
		elif i != first+1 or a[first] != b[i] or a[i] != b[first]:
			return false
		else:
			return a.substr(i+1) == b.substr(i+1)
	return false


func _order(action: String, slot: String, id: String) -> Dictionary:
	return {"kind":"order","slot":slot,"order":{"action":action,"target":slot,"tower_type":id if action == "build" else "","ability_name":id if action == "ability" else ""},"label": LABELS.get(id if id != "" else action,action) + " · " + LABELS.get(slot,slot)}


func _tactic(action: String,arg: String) -> Dictionary:
	var label: String = LABELS.get(action,action)
	if action == "rival_map":
		label = "Карта ИИ" if arg != "hide" else "Своя карта"
	elif action == "orders_tab":
		label = "Приказы" if arg != "hide" else "Закрыть приказы"
	elif action == "speed":
		label += " ×" + arg
	elif arg != "":
		label += " · " + LABELS.get(arg,arg)
	return {"kind":"tactic","action":action,"arg":arg,"slot":arg if action in ["select","target","branch_power","branch_speed"] else "", "label":label}


func _maintenance(request: Dictionary) -> Dictionary:
	var label: String = LABELS.get(request.action,request.action)
	if request.slot_id != "":
		label += " · " + LABELS.get(request.slot_id,request.slot_id)
	return {"kind":"maintenance","action":request.action,"arg":request.slot_id,"slot":request.slot_id,"label":label}
