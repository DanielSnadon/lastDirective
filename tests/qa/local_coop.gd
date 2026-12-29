# Real main.tscn, native menu/board clicks, independent keyboard/gamepad input,
# and the actual shared Battle credit ledger. No physical gamepad required.
extends SceneTree

var game: Node
var failures := 0
var checks := 0
const FILES := ["user://ui.cfg","user://campaign.cfg","user://audio_settings.cfg"]
var backups: Dictionary = {}

func _initialize() -> void:
	create_timer(70).timeout.connect(func() -> void: quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func preserve_profiles() -> void:
	for path: String in FILES:
		backups[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func restore_profiles() -> void:
	for path: String in FILES:
		var original: Variant = backups[path]
		if original == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var file := FileAccess.open(path,FileAccess.WRITE)
			if not file:
				check(false,"restore original profile "+path)
			else:
				file.store_buffer(original)
				file.close()

func press(point: Vector2) -> void:
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event,true)
	game.refresh()

func button(id: String) -> void:
	var b: Button = game.buttons[id]
	check(b.is_visible_in_tree() and not b.disabled,id+" accessible")
	if b.is_visible_in_tree() and not b.disabled:
		press(b.get_global_rect().get_center())

func click_slot(id: String) -> void:
	press(game.to_global(game.board_to_screen(game.active_target_slots[game.resolve_slot(game.map_id,id)])))
	check(game.selected == game.resolve_slot(game.map_id,id),"P1 projected cursor "+id)

func key(code: Key, echo := false) -> void:
	for down: bool in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.echo = echo
		root.push_input(event,true)
	game.refresh()

func pad(code: JoyButton, device := 0) -> void:
	for down: bool in [true,false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		event.device = device
		root.push_input(event,true)
	game.refresh()

func run() -> void:
	preserve_profiles()
	root.size = Vector2i(1600,800)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	button("mnav_quick")
	button("river")
	button("coop")
	check(game.coop_choice and not game.duel,"exclusive quick co-op mode selected")
	check(not game.buttons.voice.visible and game.buttons.silent.text == "Играть вдвоём","single clear local co-op launch")
	for size: Vector2i in [Vector2i(1600,800),Vector2i(1280,720),Vector2i(800,600)]:
		root.size = size
		await process_frame
		game.resize()
		var shown: Array[Control] = []
		for b: Button in game.buttons.values():
			if b.is_visible_in_tree():
				shown.append(b)
		for i: int in shown.size():
			var rect := shown[i].get_global_rect()
			check(Rect2(Vector2.ZERO,Vector2(size)).grow(2).encloses(rect),"co-op menu within viewport "+shown[i].text)
			for j: int in range(i+1,shown.size()):
				check(not rect.intersects(shown[j].get_global_rect()),"co-op menu overlap "+shown[i].text+" / "+shown[j].text)
	root.size = Vector2i(1600,800)
	await process_frame
	game.resize()
	button("silent")
	await process_frame
	check(game.coop.active and not game.with_voice and not game.duel_enabled and game.rival == null,"local shared defense, no opponent or required mic")
	check(game.step == -1 and game.active_mission.is_empty() and not game.practice_active(),"separate from tutorial, campaign and practice")
	check(game.selected == game.resolve_slot(game.map_id,"bridge") and game.coop.slot == game.resolve_slot(game.map_id,"mill"),"distinct initial cursors")
	var budget: int = game.money
	var cost: int = game.Tower.DATA["mg_nest"][0]
	click_slot("bridge")
	button("mg_nest")
	check(game.money == budget-cost and game.towers.has(game.resolve_slot(game.map_id,"bridge")),"P1 paid exactly once")
	var p1: String = game.selected
	key(KEY_U)
	check(game.towers.has(game.resolve_slot(game.map_id,"mill")) and game.money == budget-2*cost,"P2 paid same shared account")
	check(game.selected == p1 and game.coop.slot == game.resolve_slot(game.map_id,"mill"),"P2 action preserves independent P1 selection")
	key(KEY_K)
	check(game.coop.action_key == "upgrade","P2 can select upgrade after construction")
	var upgrade_price: int = game.towers[game.resolve_slot(game.map_id,"mill")].price()
	var old_money: int = game.money
	key(KEY_U,true)
	check(game.money == old_money,"keyboard autorepeat rejected")
	key(KEY_U)
	check(game.money == old_money-upgrade_price and game.towers[game.resolve_slot(game.map_id,"mill")].profile.level == 1,"P2 upgrades with same shared balance")
	check(game.selected == p1,"P2 upgrade preserves P1 cursor")
	key(KEY_K)
	check(game.coop.action_key in ["branch:power","branch:speed"],"P2 specialization is available")
	old_money = game.money
	var branch_price: int = game.towers[game.resolve_slot(game.map_id,"mill")].price()
	key(KEY_U)
	check(game.money == old_money-branch_price and game.towers[game.resolve_slot(game.map_id,"mill")].profile.level == 2,"P2 branch purchase validated once")
	game.restart()
	game.refresh()
	check(game.coop.active and game.coop.ready_count()==0 and game.towers.is_empty(),"restart resets shared match and readiness")
	key(KEY_J)
	check(game.coop.slot == game.selected and game.coop.action_key == "build:mg_nest","P2 has stale build intent on P1 cursor")
	budget = game.money
	button("mg_nest")
	key(KEY_U)
	check(game.money == budget-cost and game.towers.size()==1,"simultaneous same-site build cannot double-spend")
	check(game.coop.last_result.contains("занято"),"stale intent visibly rejected, not turned into upgrade")
	game.restart()
	game.refresh()
	game.money = cost
	button("mg_nest")
	key(KEY_U)
	check(game.money == 0 and game.towers.size()==1 and not game.towers.has(game.resolve_slot(game.map_id,"mill")),"second player can't overdraw shared credits")
	check(game.coop.last_result.contains("нет средств"),"insufficient balance clearly rejected")
	game.restart()
	game.refresh()
	pad(JOY_BUTTON_DPAD_RIGHT)
	check(game.coop.slot == game.resolve_slot(game.map_id,"ford"),"P2 D-pad right chooses next position")
	pad(JOY_BUTTON_DPAD_RIGHT,1)
	check(game.coop.slot == game.resolve_slot(game.map_id,"ford"),"other controller cannot duplicate P2 operation")
	pad(JOY_BUTTON_A)
	check(game.towers.has(game.resolve_slot(game.map_id,"ford")) and game.selected == game.resolve_slot(game.map_id,"bridge"),"P2 gamepad builds through actual game, independent of P1")
	key(KEY_F2)
	check(game.entry_has_focus(),"P1 text input remains usable")
	var cursor: String = game.coop.slot
	key(KEY_L)
	check(game.coop.slot == cursor,"typing in P1 input does not drive P2 cursor")
	key(KEY_F2)
	check(not game.entry_has_focus(),"P1 text entry closed")
	button("start")
	check(game.coop.ready[0] and not game.coop.ready[1] and not game.wave.active,"one P1 readiness cannot start a wave")
	button("start")
	check(game.coop.ready_count()==0,"P1 can cancel readiness")
	pad(JOY_BUTTON_Y)
	check(game.coop.ready[1] and not game.wave.active,"one P2 readiness cannot start a wave")
	# Purchase after one player marked readiness invalidates the plan.
	button("mg_nest")
	check(game.coop.ready_count()==0 and not game.wave.active,"new shared purchase invalidates earlier readiness")
	button("start")
	pad(JOY_BUTTON_Y)
	check(game.wave.active and game.wave.index==1 and game.coop.ready_count()==0,"both ready starts exactly one wave and resets confirmations")
	pad(JOY_BUTTON_Y)
	check(game.wave.active and game.coop.ready_count()==0,"cannot queue readiness mid-wave")
	for enemy: Node in game.units:
		enemy.hp = 0
	game.wave.pending = ""
	game.settle()
	check(not game.wave.active and game.wave.index==1,"actual wave settlement completed")
	game.wave.preparation = 0.01
	game.tick(0.1)
	check(not game.wave.active and game.wave.index==1,"automatic preparation cannot bypass two-player readiness")
	key(KEY_O)
	check(game.coop.ready[1] and not game.wave.active,"P2 keyboard ready for next wave")
	button("start")
	check(game.wave.active and game.wave.index==2,"next wave waits for both")
	game.open_menu()
	check(not game.coop.active and game.coop.ready_count()==0 and game.coop.slot.is_empty(),"leaving game clears local session")
	game.open_menu_page("quick")
	button("defense")
	check(not game.coop_choice and not game.duel,"regular defense exclusive again")
	button("silent")
	check(not game.coop.active and not game.duel_enabled,"single-player session")
	button("start")
	check(game.wave.active,"single-player starts directly")
	game.open_menu()
	game.open_menu_page("quick")
	button("duel")
	button("silent")
	check(not game.coop.active and game.duel_enabled and game.rival != null,"duel preserved")
	button("start")
	check(game.wave.active,"duel starts directly")
	game.open_menu()
	game.open_menu_page("quick")
	button("coop")
	game.open_menu_page("training")
	game.choose_mode(false)
	check(not game.coop.active and game.practice_active() and not game.duel_enabled,"training isolated from stored co-op mode")
	game.open_menu()
	game.queue_free()
	await create_timer(0.7).timeout
	restore_profiles()
	print("Local co-op: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
