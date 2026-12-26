extends SceneTree

var parser := preload("../../scripts/voice/parser.gd").new()
var received: Array[Dictionary] = []
var failures := 0
var texts: Array[Dictionary] = []
var starts := 0
var rallies := 0
var directives := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var count := 0
	var slots := {}
	var actions := {}
	for line: String in FileAccess.get_file_as_string("res://docs/commands.md").split("\n"):
		var row := line.strip_edges().split(" | ")
		if row.size() != 3:
			continue
		if row[0].is_valid_int():
			count += 1
			var map_id := "port" if count >= 7 and count <= 12 else "river"
			check(parser.parse(row[1], map_id) == JSON.parse_string(row[2].trim_prefix("`").trim_suffix("`")), line)
		elif row[0] in ["build", "ability", "upgrade"]:
			for word: String in row[2].split(", "):
				actions[word] = [row[0], row[1]]
		elif row[0].get_slice(" · ", row[0].count(" · ")) in ["river", "port"]:
			for slot: String in row[2].split(", "):
				slots[slot] = [row[0].split(" · ")[-1], row[1]]
	check(count == 16 and slots.size() == 29 and actions.size() == 20, "contract size")
	for slot: String in slots:
		for word: String in actions:
			var action: String = actions[word][0]
			var phrase := word.to_upper() + ("... " if action == "upgrade" else ",  НА\t") + slot + "!"
			check(parser.parse(phrase, slots[slot][0]) == {
				"action": action, "target": slots[slot][1],
				"tower_type": actions[word][1] if action == "build" else "",
				"ability_name": actions[word][1] if action == "ability" else ""}, phrase)
	var empty := {"action":"none", "target":"", "tower_type":"", "ability_name":""}
	for bad: String in ["", "  ", "шшш", "усиль форт", "залп на мост усиль брод", "радар мост", "усиль на мост"]:
		check(parser.parse(bad, "river") == empty, bad)
	check(parser.parse("усиль мост", "unknown") == empty, "unknown")
	check(parser.parse("пулемет на мост", "river").tower_type == "mg_nest", "е")
	for pair: Array in [
		["Авиа удар на мост", "авиаудар на мост"],
		["Зенит ка на брод", "зенитка на брод"],
		["ПуЛЕ МЁТНА МО СТ", "пулемет на мост"],
		["залб на брод", "залп на брод"],
		["залб на бродд", "залп на брод"],
		["усиль мелницу", "усиль мельницу"],
	]:
		check(parser.parse(pair[0], "river") == parser.parse(pair[1], "river"), pair[0])
	for bad: String in ["захх на бродд", "пла на мельницу", "шшш на мельничку", "пулеметное гнездо на форт", "авиаудар мост", "залп наоборот", "залп на шум", "усиль мост усиль мост"]:
		check(parser.parse(bad, "river") == empty, bad)
	check(parser.parse("авиа удар мост", "river", true).ability_name == "airstrike", "short")
	var voice := preload("../../scripts/voice/voice.gd").new()
	voice.show_text_input = true
	voice.model_path = "res://tests/voice/no-model.vosk"
	root.add_child(voice)
	voice.command_parsed.connect(func(cmd: Dictionary) -> void: received.append(cmd))
	voice.text_command_parsed.connect(func(cmd: Dictionary) -> void: texts.append(cmd))
	voice.start_wave_requested.connect(func() -> void: starts += 1)
	voice.rally_called.connect(func() -> void: rallies += 1)
	voice.last_directive_requested.connect(func() -> void: directives += 1)
	var field := voice.find_children("*", "LineEdit", true, false).front() as LineEdit
	field.text_submitted.emit("усиль мост")
	check(texts == [empty] and received.is_empty(), "before map")
	voice._on_map_changed("river")
	for phrase: String in ["Начать волну", "Запустить волну", "Следующая волна", "Начать бой", "Старт!"]:
		voice.submit_text(phrase)
		voice._on_final(1, phrase, 1)
	check(starts == 10 and texts.size() == 1 and received.is_empty() and voice._level == 0, "wave start only")
	voice._on_final(1, "усиль мост", 1)
	voice._on_final(1, "усиль мост", 1)
	check(received.size() == 2 and voice._level == 1, "repeats")
	voice._process(2)
	check(voice._level == 0, "decay")
	voice._on_map_changed("port")
	voice._on_final(1, "усиль форт", 1)
	voice._on_final(1, "усиль форт", 2)
	check(received.size() == 3 and received.back().target == "fort", "map reset")
	voice.submit_text("Импульс маяк")
	check(texts.back() == empty, "early shortcut")
	voice._on_finale_phase_changed("buildup")
	voice.submit_text("Импульс маяк")
	check(texts.back() == parser.parse("Импульс на маяк", "port"), "text shortcut")
	voice.submit_text("Огонь!")
	check(texts.back() == empty and rallies == 0, "text rally")
	voice._on_finale_phase_changed("last_stand")
	voice._on_final(0, "Огонь, огонь, держать! Не сдаваться! Держись!", 2)
	check(rallies == 5 and received.size() == 3, "rally sequence")
	voice._on_final(1, "Огонь шум", 2)
	check(rallies == 5 and received.back() == empty, "mixed rally")
	voice._on_final(1, "Залп кран", 2)
	check(received.back() == parser.parse("Залп на кран", "port"), "speech shortcut")
	voice._on_finale_phase_changed("last_directive")
	voice._on_final(1, "Вызываю огонь на себя", 2)
	voice.submit_text("Залп на кран")
	voice.submit_text("Огонь по своим координатам сейчас")
	voice.submit_text("Огонь по своим координатамм")
	voice._on_final(1, "Старт", 3)
	check(starts == 10, "block wave in directive")
	check(directives == 0, "stale or inexact")
	voice._on_final(0, "ОГОНЬ по своим координатам!", 3)
	field.text_submitted.emit("Вызываю огонь на себя")
	check(directives == 2 and rallies == 5 and received.size() == 5 and texts.size() == 4, "directive routing")
	voice._on_battle_ended()
	voice.submit_text("Вызываю огонь на себя")
	check(directives == 2 and texts.size() == 5 and texts.back() == empty, "battle reset")
	voice.show_text_input = false
	voice._set_status("")
	voice._observe_capture(100, 0.1)
	voice._observe_capture(101, 2.1)
	check(not field.is_visible_in_tree(), "frames still flowing")
	voice._observe_capture(101, 2.1)
	check(field.is_visible_in_tree(), "capture stalled")
	field.text = "усиль форт"
	voice._observe_capture(102, 0.1)
	check(field.is_visible_in_tree() and field.text == "усиль форт", "preserve draft")
	voice._on_final(1, "усиль форт", 4)
	check(received.size() == 5, "old speech after stall")
	voice._on_final(1, "усиль форт", 5)
	check(received.size() == 6, "speech resumed")
	var skills: Array = []
	voice.tower_skill_requested.connect(func(slot: String, spoken: bool) -> void: skills.append([slot, spoken]))
	voice._on_menu_opened()
	voice._on_voice_mode_requested(true)
	check(voice._permission.visible and not voice._allowed and not voice._worker, "explicit permission")
	voice._on_voice_mode_requested(false)
	check(not voice._permission.visible and not voice._worker and not voice._mic, "silent mode")
	voice._on_map_changed("river")
	var epoch: int = voice._generation
	voice.submit_text("Активируй мост")
	voice._on_final(1, "Спец режим НА брод!", epoch)
	voice.submit_text("АКТИ ВИРУЙ переправу")
	voice._on_final(1, "спецрежым на мельницу", epoch)
	check(skills == [["bridge", false], ["ford", true], ["bridge", false], ["mill", true]], "skill source and slot")
	check(voice._level == 0 and texts.size() == 5 and received.size() == 6, "skill has no ordinary event")
	voice.submit_text("Активируй форт")
	check(texts.back() == empty and skills.size() == 4, "foreign skill")
	voice._on_finale_phase_changed("last_directive")
	voice.submit_text("Активируй мост")
	voice._on_menu_opened()
	voice._on_final(1, "Активируй мост", epoch)
	check(skills.size() == 4 and not voice._allowed, "menu reset")
	voice._on_voice_mode_requested(true)
	voice._permission.canceled.emit()
	voice._on_menu_opened()
	check(not voice._worker and not voice._permission.visible, "return after denial")
	var requests: Array = []
	voice.maintenance_requested.connect(func(action: String, slot: String) -> void: requests.append([action, slot]))
	voice.submit_text("Снеси мост")
	voice._on_map_changed("river")
	check(requests.is_empty(), "menu blocks maintenance")
	var ordinary := texts.size() + received.size()
	for case_data: Array in [
		["Почини мост", "repair", "bridge"],
		["Ремонт мельницу", "repair", "mill"], ["Отремонтируй отмель", "repair", "ford"],
		["Снеси мост", "demolish", "bridge"], ["Снести базу", "demolish", "depot"],
		["ДЕМОНТИРУЙ   въезд!", "demolish", "gate"],
		["Подтверждаю снос.", "confirm", ""], ["Отмена", "cancel", ""],
	]:
		requests.clear()
		voice.submit_text(case_data[0])
		voice._on_final(1, case_data[0], voice._generation)
		var expected := case_data.slice(1)
		check(requests == [expected, expected], case_data[0])
	check(texts.size() + received.size() == ordinary and voice._level == 0, "maintenance separate")
	requests.clear()
	for unsafe: String in ["не снеси мост", "снеси", "снеси форт", "снеси мос", "снести мосты",
			"снези мост", "сне си мост", "снесимост", "снеси мост и брод", "демонтируй мосг",
			"подтверждаю сно", "подтверждаюснос", "не подтверждаю снос", "подтверждаю снос моста",
			"снеси мост подтверждаю снос", "подтверждаю", "отмена сноса"]:
		voice.submit_text(unsafe)
		voice._on_final(1, unsafe, voice._generation)
	voice._on_final(1, "Снеси мост", voice._generation - 1)
	voice._on_finale_phase_changed("last_directive")
	voice.submit_text("Подтверждаю снос")
	voice._on_final(1, "Снеси мост", voice._generation)
	check(requests.is_empty(), "reject unsafe, stale or final-window maintenance")
	print("Voice failures: ", failures)
	quit(int(failures > 0))
