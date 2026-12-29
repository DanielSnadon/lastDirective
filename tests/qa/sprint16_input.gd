# Cross-module regression for the user's reported "клетка 6D" issue.
# This exercises finalized STT routing, not acoustic recognition.
extends SceneTree

const Battle := preload("res://scripts/core/battle.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	root.size = Vector2i(1600,800)
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	await process_frame
	game.in_menu = false
	game.tutorial = false
	game.begin_match("river")
	var voice = game.get_node("Voice")
	game.money = 5000
	check(game.active_target_slots.size() == 144,"one grid, 144 targets")
	check(game.active_target_slots.has("d6") and not game.active_target_slots.has("bridge"),"coordinates only")
	for utterance: String in ["клетка 6D","клетка D6","клетка шесть дэ","клетка дэ шесть"]:
		game.selected = "a1"
		voice._on_final(1.0,utterance,voice._generation)
		check(game.selected == "d6","same selected cell: " + utterance)
	var legal: String = game.active_build_slots.keys()[0]
	var blocked := ""
	for cell: String in game.active_target_slots:
		if Battle.distance_to_routes(Battle.grid_cell(cell),Battle.routes_for_map("river")) < 10.0:
			blocked = cell
			break
	check(not blocked.is_empty() and not game.active_build_slots.has(blocked),"road center cannot be built on")
	var money: int = game.money
	voice.submit_text("пулемёт на " + blocked)
	check(game.towers.is_empty() and game.money == money,"text route cannot place on road")
	voice._on_final(1.0,"пулемёт на " + blocked,voice._generation)
	check(game.towers.is_empty() and game.money == money,"final speech route cannot place on road")
	voice.submit_text("пулемёт на " + legal.substr(1) + legal[0])
	check(game.towers.has(legal) and game.money < money,"reverse address builds on legal cell")
	money = game.money
	voice.submit_text("пулемёт на " + legal)
	check(game.towers.size() == 1 and game.money == money,"normal and reverse form cannot double-build")
	voice._on_final(1.0,"клетка 6Q",voice._generation)
	check(game.towers.size() == 1 and game.money == money,"unknown coordinate does not purchase")
	game.open_menu()
	game.queue_free()
	await create_timer(0.7).timeout
	print("Sprint 16 input-grid checks: ",checks,", failures: ",failures)
	quit(int(failures > 0))
