# godot --headless --script res://tests/qa/difficulty_ui.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
var failures := 0

func _initialize() -> void:
	create_timer(60).timeout.connect(func() -> void: quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func menu() -> Game:
	var game: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	return game

func run() -> void:
	root.size = Vector2i(1600,800)
	var path := "user://ui.cfg"
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	if existed:
		DirAccess.remove_absolute(path)
	var game := menu()
	await process_frame
	game.set_physics_process(false)
	check(game.difficulty_id == "standard","default preserves standard")
	game.open_menu_page("quick")
	check(game.buttons.mnav_difficulty.visible,"quick difficulty visible")
	game.buttons.mnav_difficulty.pressed.emit()
	await process_frame
	check(is_instance_valid(game.difficulty_dialog) and game.difficulty_dialog.visible,"picker opens")
	check(game.difficulty_controls.size() == 3,"three difficulties")
	game.difficulty_controls["challenge"].pressed.emit()
	check(game.difficulty_id == "challenge","button selects challenge")
	check(game.buttons.mnav_difficulty.text.contains(game.Difficulty.label("challenge")),"menu shows current difficulty")
	game.difficulty_dialog.hide()
	game.select_map("river")
	game.set_duel(false)
	game.choose_mode(false)
	check(game.active_difficulty_id == "challenge","selected level applies at match reset")
	var credits: int = game.money
	game.restart()
	check(game.active_difficulty_id == "challenge" and game.money == credits,"restart keeps difficulty")
	game.open_menu()
	game.open_menu_page("training")
	check(not game.buttons.mnav_difficulty.visible,"practice has fixed forgiving level")
	game.choose_mode(false)
	check(game.active_difficulty_id == "story" and game.difficulty_id == "challenge","training override does not overwrite preference")
	game.open_menu()
	game.queue_free()
	await create_timer(0.5).timeout
	game = menu()
	check(game.difficulty_id == "challenge","difficulty persists")
	game.open_menu_page("campaign")
	check(game.buttons.mnav_difficulty.visible,"campaign difficulty visible")
	game.choose_difficulty("story")
	check(game.difficulty_id == "story","campaign selector can change level")
	game.queue_free()
	await create_timer(0.5).timeout
	if existed:
		var file := FileAccess.open(path,FileAccess.WRITE)
		if file:
			file.store_buffer(backup)
			file.close()
		else:
			check(false,"restore original settings")
	else:
		DirAccess.remove_absolute(path)
	print("Difficulty UI failures: ", failures)
	quit(int(failures > 0))
