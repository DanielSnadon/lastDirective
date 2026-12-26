extends SceneTree

const KEYS := ["mg_nest", "mortar", "aa_gun", "at_gun", "radar_tower", "upgrade",
	"airstrike", "artillery", "emp_flare", "upgrade", "mg_nest", "at_gun",
	"upgrade", "artillery", "emp_flare"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var radio := preload("res://scripts/audio/radio.gd").new()
	root.add_child(radio)
	var orders: Array[Dictionary] = []
	for line: String in FileAccess.get_file_as_string("res://tests/qa/orders.jsonl").split("\n", false):
		orders.append(JSON.parse_string(line))
	for bad: Dictionary in [{}, orders[15], {"action": "шум"}, {"action": "upgrade", "target": null}]:
		radio._on_command_executed(bad)
		assert(not radio._voice.playing and radio._pending == "")
	var seen: Dictionary = {}
	for pass_index: int in range(2):
		for i: int in KEYS.size():
			var key: String = KEYS[i]
			radio._on_command_executed(orders[i])
			var suffix := "b" if seen.get(key, false) else "a"
			assert(radio._voice.playing)
			assert(radio._voice.stream.resource_path.ends_with(key + "_" + suffix + ".ogg"))
			assert(radio._voice.stream.get_length() > 0 and radio._voice.stream.get_length() <= 2)
			seen[key] = suffix == "a"
			radio._voice.stop()
	radio._on_battle_ended()
	radio._on_map_changed("river")
	for i: int in [0, 1, 2, 15]:
		radio._on_command_executed(orders[i])
	assert(radio._pending == "aa_gun")
	assert(radio._voice.stream.resource_path.ends_with("mg_nest_a.ogg"))
	await radio._voice.finished
	assert(not radio._squelch.playing)
	assert(radio._voice.stream.resource_path.ends_with("aa_gun_a.ogg"))
	radio._on_command_executed(orders[1])
	radio._on_finale_started()
	await create_timer(0.2).timeout
	assert(radio._alarm.playing and radio._alarm.volume_db > -36)
	var alarm_bus := AudioServer.get_bus_index(&"FinaleAlarm")
	assert(is_equal_approx(AudioServer.get_bus_volume_db(alarm_bus), -8.0))
	radio._on_battle_ended()
	assert(is_zero_approx(AudioServer.get_bus_volume_db(alarm_bus)))
	assert(not radio._alarm.playing and not radio._voice.playing and radio._pending == "")
	radio._on_command_executed(orders[1])
	assert(not radio._voice.playing)
	radio._on_map_changed("river")
	radio._on_command_executed(orders[1])
	assert(radio._voice.stream.resource_path.ends_with("mortar_a.ogg"))
	await radio._voice.finished
	assert(radio._squelch.playing)
	radio._on_finale_phase_changed("last_directive")
	assert(not radio._squelch.playing)
	await radio._voice.finished
	assert(not radio._squelch.playing)
	radio._on_battle_ended()
	radio._on_menu_opened()
	radio._on_menu_opened()
	assert(radio._hq.playing and not radio._battle.playing and not radio._effects.playing)
	radio._on_tower_skill_ready("bridge")
	assert(not radio._skill.playing)
	radio._on_map_changed("river")
	radio._on_tower_skill_ready("bridge")
	assert(radio._skill.playing and radio._skill.stream.resource_path.ends_with("skill_ready.wav"))
	radio._on_tower_skill_used("bridge", "mg_nest")
	assert(radio._skill.playing and radio._skill.stream.resource_path.ends_with("skill_used.wav"))
	radio._on_menu_opened()
	assert(not radio._skill.playing and not radio._battle.playing)
	radio.queue_free()
	await create_timer(0.35).timeout
	print("PASS radio")
	quit()
