# godot --headless --audio-driver Dummy --script res://tests/qa/maintenance.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const VoiceModule := preload("res://scripts/voice/voice.gd")
const BUILD := "Пулемёт на мост"
const REMOVE := "Снеси мост"
const CONFIRM := "Подтверждаю снос"

var game: Game
var failures := 0


func _initialize() -> void:
	create_timer(30).timeout.connect(finish.bind(2))
	run.call_deferred()


func finish(code: int) -> void:
	if not is_instance_valid(game) or game.is_queued_for_deletion():
		return
	game.queue_free()
	await create_timer(0.5).timeout
	quit(code)


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("%s (money=%d, towers=%s)" % [label, game.money, game.towers.keys()])


func run() -> void:
	root.size = Vector2i(1600, 800)
	game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.choose_mode(false)
	await process_frame
	await process_frame
	check(not game.in_menu and game.map_id == "river", "mouse mode on river")
	var voice := game.get_node_or_null("Voice") as VoiceModule
	check(voice != null, "Voice missing")
	if voice == null:
		await finish(1)
		return

	var initial := game.money
	var cost: int = Game.Tower.DATA["mg_nest"][0]
	voice.submit_text(BUILD)
	var tower: Node = game.towers.get(game.resolve_slot(game.map_id,"bridge"))
	check(tower != null and game.money == initial - cost, "build on bridge")
	if tower == null:
		await finish(1)
		return
	var original_id := tower.get_instance_id()
	var paid := game.money
	for phrase: String in [REMOVE, "Отмена", CONFIRM, REMOVE]:
		voice.submit_text(phrase)
		check(is_instance_valid(tower) and game.towers.get(game.resolve_slot(game.map_id,"bridge")) == tower and game.money == paid,
			"tower and balance must survive: " + phrase)

	voice.submit_text(CONFIRM)
	check(not game.towers.has(game.resolve_slot(game.map_id,"bridge")), "confirmed removal")
	var balance := game.money
	voice.submit_text(CONFIRM)
	check(not game.towers.has(game.resolve_slot(game.map_id,"bridge")) and game.money == balance, "duplicate confirmation")
	voice.submit_text(BUILD)
	var rebuilt: Node = game.towers.get(game.resolve_slot(game.map_id,"bridge"))
	check(rebuilt != null and rebuilt.get_instance_id() != original_id and game.money == balance - cost,
		"rebuild on bridge")
	voice.submit_text(CONFIRM)
	check(game.towers.get(game.resolve_slot(game.map_id,"bridge")) == rebuilt and game.money == balance - cost, "stale confirmation")
	print("Maintenance failures: ", failures)
	await finish(int(failures > 0))
