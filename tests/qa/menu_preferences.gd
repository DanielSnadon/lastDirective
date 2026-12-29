# godot --headless --script res://tests/qa/menu_preferences.gd -- --primitives
extends SceneTree

const SETTINGS := "user://ui.cfg"
const Game := preload("res://scripts/core/main.gd")
var failures := 0

func _initialize() -> void:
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
	var existed := FileAccess.file_exists(SETTINGS)
	var original := FileAccess.get_file_as_bytes(SETTINGS) if existed else PackedByteArray()
	if existed:
		DirAccess.remove_absolute(SETTINGS)
	var game := menu()
	check(game.in_menu and game.chosen_map == "river" and game.tutorial and not game.duel,"fresh defaults")
	game.buttons["port"].pressed.emit()
	game.buttons["duel"].pressed.emit()
	game.buttons["learn"].pressed.emit()
	check(game.chosen_map == "port" and game.duel and not game.tutorial,"menu controls")
	game.queue_free()
	await process_frame
	game = menu()
	check(game.chosen_map == "port" and game.duel and not game.tutorial,"preferences loaded after reopening")
	check(game.buttons["port"].button_pressed and game.buttons["duel"].button_pressed and not game.buttons["learn"].button_pressed,"selection restored")
	game.buttons["learn"].pressed.emit()
	game.buttons["defense"].pressed.emit()
	game.select_map("unknown")
	check(game.chosen_map == "port" and game.tutorial and not game.duel,"invalid map ignored")
	game.queue_free()
	await process_frame
	game = menu()
	check(game.chosen_map == "port" and game.tutorial and not game.duel,"changes persisted both ways")
	game.finish_tutorial()
	game.queue_free()
	await process_frame
	game = menu()
	check(not game.tutorial,"completion persisted")
	game.queue_free()
	await process_frame
	var config := ConfigFile.new()
	config.set_value("ui","map",123)
	config.set_value("ui","tutorial","wrong type")
	config.set_value("ui","duel",45)
	check(config.save(SETTINGS) == OK,"invalid test fixture")
	game = menu()
	check(game.chosen_map == "river" and game.tutorial and not game.duel,"malformed settings use safe defaults")
	game.queue_free()
	await process_frame
	if existed:
		var file := FileAccess.open(SETTINGS,FileAccess.WRITE)
		if file:
			file.store_buffer(original)
			file.close()
		else:
			check(false,"restore original settings")
	else:
		DirAccess.remove_absolute(SETTINGS)
	await create_timer(0.5).timeout
	print("Menu preferences failures: ",failures)
	quit(int(failures > 0))
