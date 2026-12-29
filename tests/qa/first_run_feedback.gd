# Regression for the reported first-run training and speech problems.
# godot --headless --script res://tests/qa/first_run_feedback.gd -- --primitives
extends SceneTree

var failures := 0
var checks := 0
const PROFILE_FILES := ["user://ui.cfg","user://campaign.cfg","user://audio_settings.cfg"]
var original_profiles: Dictionary = {}

func preserve_profiles() -> void:
	for path: String in PROFILE_FILES:
		original_profiles[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null

func restore_profiles() -> void:
	for path: String in PROFILE_FILES:
		var contents: Variant = original_profiles.get(path)
		if contents == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var file := FileAccess.open(path,FileAccess.WRITE)
			if not file:
				check(false,"restore original "+path)
			else:
				file.store_buffer(contents)
				file.close()


func _initialize() -> void:
	create_timer(60).timeout.connect(func() -> void: quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func click(point: Vector2) -> void:
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event,true)

func run() -> void:
	preserve_profiles()
	root.size = Vector2i(1600,800)
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	game.open_menu_page("training")
	game.select_map("river")
	game.choose_practice("guided")
	game.choose_mode(true)
	await process_frame
	var voice: Node = game.get_node_or_null("Voice")
	if voice:
		var consent: ConfirmationDialog = voice.get("_permission")
		if consent and consent.visible:
			consent.hide()
			consent.canceled.emit()
	game.voice_status("missing","Тест: распознавание недоступно")
	game.refresh()
	check(game.with_voice and not game.practice_mode.is_empty(),"voice-enabled training starts")
	var point: Vector2 = game.active_build_slots[game.resolve_slot("river","mill")]
	var projected: Vector2 = game.diorama.screen_point(point)
	check(game.diorama.logical_point(projected).distance_to(point)<0.1,"projected selection round trip")
	click(game.to_global(game.board_to_screen(point)))
	check(game.selected == game.resolve_slot(game.map_id,"mill"),"first-run mouse selects projected location despite unavailable microphone")
	var initial: int = game.money
	click(game.buttons.mg_nest.get_global_rect().get_center())
	check(game.towers.has(game.resolve_slot(game.map_id,"mill")) and game.money < initial,"mouse build works in voice practice")
	check(voice != null,"real voice module attached")
	if voice:
		var generation: int = voice.get("_generation")
		voice.call("_on_final",1.0,"ну пулемёт на пост пожалуйста",generation)
		check(game.towers.has(game.resolve_slot(game.map_id,"bridge")),"recognized post variant builds at bridge in actual game")
		var count: int = game.towers.size()
		voice.call("_on_final",1.0,"пулемёт",generation)
		check(game.towers.size() == count,"isolated object is not executed without location")
		voice.call("_on_final",1.0,"на брод",generation)
		check(game.towers.has(game.resolve_slot(game.map_id,"ford")),"two Vosk final segments execute exactly once")
		count = game.towers.size()
		voice.call("_on_final",1.0,"не ставь пулемёт на склад",generation)
		check(game.towers.size() == count,"negated statement ignored")
	game.refresh()
	click(game.buttons.start.get_global_rect().get_center())
	check(game.wave.active,"manual wave start remains available in voice practice")
	var elapsed: float = game.animation_time
	game._physics_process(1.0/60)
	check(game.animation_time > elapsed,"training simulation continues through microphone failure")
	game.open_menu()
	check(game.in_menu and game.practice_mode.is_empty(),"safe return from training")
	game.queue_free()
	await create_timer(0.7).timeout
	restore_profiles()
	print("First run feedback: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
