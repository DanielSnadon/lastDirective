# Optional localhost-only web browser fixture for UI automation:
# LD_PHONE_PORT=26841 godot --headless --path . --script res://tests/qa/phone_fixture.gd -- --primitives
extends SceneTree
var game: Node
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	root.size=Vector2i(1600,800)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.open_menu_page("quick")
	game.select_map("river")
	game.set_coop_mode()
	var port:=int(OS.get_environment("LD_PHONE_PORT"))
	if port<=0:
		port=26841
	if game.coop_lan.start_phone(port,"127.0.0.1")!=OK:
		push_error("Fixture bind failed")
		quit(2)
		return
	print("PHONE_FIXTURE http://127.0.0.1:",port,"/ PIN=",game.coop_lan.phone.pin)
	create_timer(180).timeout.connect(func() -> void: quit(0))
