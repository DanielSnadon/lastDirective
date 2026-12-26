extends SceneTree

var parser := preload("../../scripts/voice/parser.gd").new()
var received: Array[Dictionary] = []
var failures := 0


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
	var voice := preload("../../scripts/voice/voice.gd").new()
	root.add_child(voice)
	voice.command_received.connect(func(cmd: Dictionary) -> void: received.append(cmd))
	var field := voice.get_child(0).get_child(0) as LineEdit
	field.text_submitted.emit("усиль мост")
	check(received == [empty], "before map")
	voice._on_map_changed("river")
	voice._on_final(1, "усиль мост", 1)
	voice._on_final(1, "усиль мост", 1)
	check(received.size() == 3 and voice._level == 1, "repeats")
	voice._process(2)
	check(voice._level == 0, "decay")
	voice._on_map_changed("port")
	voice._on_final(1, "усиль форт", 1)
	voice._on_final(1, "усиль форт", 2)
	check(received.size() == 4 and received.back().target == "fort", "map reset")
	print("Voice failures: ", failures)
	quit(int(failures > 0))

