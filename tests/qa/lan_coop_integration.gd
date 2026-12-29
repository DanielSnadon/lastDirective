# Two live Last Directive main scenes and actual UDP ENet loopback transport.
# No external network or physical devices. Guest receives snapshots rather
# than simulating a second autonomous game.
extends SceneTree

var failures := 0
var checks := 0
var host: Node
var guest: Node
var acknowledgements := {}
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
		var contents: Variant = backups[path]
		if contents == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var file := FileAccess.open(path,FileAccess.WRITE)
			if not file:
				check(false,"restore "+path)
			else:
				file.store_buffer(contents)
				file.close()

func until(predicate: Callable, timeout := 5.0) -> bool:
	var start := Time.get_ticks_msec()
	while not bool(predicate.call()) and Time.get_ticks_msec()-start < int(timeout*1000):
		await create_timer(0.025).timeout
	return bool(predicate.call())

func submit(slot_id: String, intent: String) -> int:
	var seq: int = guest.coop_lan.network.send_command({"slot":slot_id,"action_key":intent})
	check(seq > 0,"guest submits "+intent+" on "+slot_id)
	if seq > 0:
		check(await until(func() -> bool: return acknowledgements.has(seq)),"host acknowledges "+intent+" #"+str(seq))
	return seq

func accepted(seq: int) -> bool:
	return bool(acknowledgements.get(seq,{}).get("accepted",false))

func sync_amount() -> bool:
	return int(guest.coop_lan.network.last_snapshot.get("money",-1)) == host.money

func panel_press(point: Vector2) -> void:
	var window: Window = guest.coop_lan.panel
	var viewport: Viewport = root if window.is_embedded() else window
	var real := point+Vector2(window.position) if window.is_embedded() else point
	var motion := InputEventMouseMotion.new()
	motion.position = real
	motion.global_position = real
	viewport.push_input(motion,true)
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = real
		event.global_position = real
		viewport.push_input(event,true)

func panel_select(slot_id: String) -> void:
	var board: Control = guest.coop_lan.panel.board
	var logical: Vector2 = host.target_slots(host.map_id)[slot_id]
	panel_press(board.get_global_rect().position+board.point(logical))

func panel_button(control: Button) -> void:
	check(control.is_visible_in_tree() and not control.disabled,"guest control is accessible: "+control.text)
	if control.is_visible_in_tree() and not control.disabled:
		panel_press(control.get_global_rect().get_center())


func run() -> void:
	preserve_profiles()
	root.size = Vector2i(1600,800)
	var scene: PackedScene = load("res://scenes/main.tscn")
	host = scene.instantiate()
	root.add_child(host)
	host.set_physics_process(false)
	await process_frame
	guest = scene.instantiate()
	root.add_child(guest)
	guest.set_physics_process(false)
	await process_frame
	check(host.coop_lan.available() and guest.coop_lan.available(),"actual transport and remote panel loaded")
	host.open_menu_page("quick")
	host.select_map("river")
	host.set_coop_mode()
	guest.open_menu_page("quick")
	guest.set_coop_mode()
	# Exercise the real lobby window, not a synthetic network-only entry point.
	host.coop_lan.open()
	await process_frame
	check(host.coop_lan.lobby.visible and host.menu_dialog_open(),"host LAN lobby visible and exclusive")
	host.close_menu_dialogs()
	var port := 34000+int(Time.get_ticks_msec()%15000)
	check(host.coop_lan.start_host(port,"127.0.0.1") == OK,"real host observes IPv4 loopback bind")
	check(host.coop.active and host.coop_lan.host_waiting() and host.buttons.start.disabled,"host cannot start without guest")
	guest.coop_lan.open()
	await process_frame
	check(guest.coop_lan.lobby.visible,"guest LAN lobby visible")
	check(guest.coop_lan.join_host("127.0.0.1",port) == OK,"real guest connects")
	guest.coop_lan.network.command_ack.connect(func(sequence: int, ok: bool, message: String) -> void:
		acknowledgements[sequence] = {"accepted":ok,"message":message})
	check(await until(func() -> bool:
		return host.coop_lan.connected and guest.coop_lan.connected and not guest.coop_lan.network.last_snapshot.is_empty()),"both ENet endpoints connected and initial authoritative snapshot arrived")
	check(guest.in_menu and guest.coop_lan.panel.visible and guest.menu_dialog_open() and not guest.coop.active and guest.towers.is_empty(),"guest has separate panel, not local simulation")
	check(guest.coop_lan.network.last_snapshot.get("map_id") == "river" and sync_amount(),"guest reflects actual map and shared budget")
	var first_epoch: int = int(guest.coop_lan.network.last_snapshot.get("plan_epoch",-1))
	var mg_cost: int = host.Tower.DATA["mg_nest"][0]
	var initial: int = host.money
	host.selected = "bridge"
	host.issue("build","mg_nest")
	check(host.money == initial-mg_cost,"host P1 buys actual tower")
	check(await until(sync_amount),"guest sees shared balance after P1 purchase")
	guest.coop_lan.network.set_ready(true,first_epoch)
	await create_timer(0.25).timeout
	check(not host.coop.ready[1],"stale plan readiness rejected after P1 changes budget")
	var panel: Window = guest.coop_lan.panel
	check(await until(func() -> bool: return panel.snapshot.get("map_id","")=="river"),"actual tactical panel renders authoritative snapshot")
	check(panel.stats.text.contains(str(host.money)) and panel.slot_picker.item_count == host.target_slots(host.map_id).size(),"panel shows real economy and all map cells")
	# The initial P2 selection is mill. Click another coordinate cell first,
	# then click mill through the actual tactical Control hit-test.
	panel_select(host.resolve_slot(host.map_id,"ford"))
	check(await until(func() -> bool: return host.coop.slot==host.resolve_slot(host.map_id,"ford") and panel.selected_slot==host.resolve_slot(host.map_id,"ford")),"guest board click selects a real coordinate cell")
	panel_select(host.resolve_slot(host.map_id,"mill"))
	check(await until(func() -> bool: return host.coop.slot==host.resolve_slot(host.map_id,"mill") and panel.selected_slot==host.resolve_slot(host.map_id,"mill")),"guest board click changes independent P2 cursor")
	check(host.selected == host.resolve_slot(host.map_id,"bridge"),"guest cursor leaves host P1 unchanged")
	check(panel.action_picker.selected >= 0 and panel.action_picker.get_item_metadata(panel.action_picker.selected)=="build:mg_nest","guest action picker presents legal first purchase")
	panel_button(panel.apply_button)
	check(await until(func() -> bool: return host.towers.has(host.resolve_slot(host.map_id,"mill")) and panel.snapshot.get("towers",[]).size()==2),"actual guest Apply button builds host tower")
	check(host.money == initial-2*mg_cost,"remote P2 purchase executed by authoritative host")
	var seq: int
	check(await until(sync_amount),"remote purchase confirmed in actual guest snapshot")
	var prior: int = host.money
	seq = await submit(host.resolve_slot(host.map_id,"mill"),"build:mg_nest")
	check(not accepted(seq) and host.money == prior and host.towers[host.resolve_slot(host.map_id,"mill")].profile.level == 0,"duplicate/stale occupied build cannot double-spend or upgrade")
	check(guest.coop_lan.network.last_snapshot.get("towers",[]).size()==2,"guest sees both confirmed towers")
	var grid := ""
	for id: String in host.build_slots(host.map_id):
		if not host.towers.has(id):
			grid = id
			break
	check(not grid.is_empty(),"map supplies legal coordinate-grid build slots")
	if not grid.is_empty():
		var before_grid: int = host.money
		panel_select(grid)
		check(await until(func() -> bool: return panel.selected_slot==grid and host.coop.slot==grid),"guest board picks legal coordinate cell")
		check(panel.action_picker.selected >= 0 and panel.action_picker.get_item_metadata(panel.action_picker.selected)=="build:mg_nest","guest coordinate build action is valid")
		panel_button(panel.apply_button)
		check(await until(func() -> bool: return host.towers.has(grid) and panel.snapshot.get("towers",[]).size()==3),"guest builds coordinate cell on actual host")
		check(host.money==before_grid-mg_cost,"coordinate purchase deducted only by host")
	var blocked := ""
	for id: String in host.target_slots(host.map_id):
		if not host.build_slots(host.map_id).has(id):
			blocked = id
			break
	check(not blocked.is_empty(),"restricted coordinate exists")
	if not blocked.is_empty():
		var before_blocked: int = host.money
		seq = await submit(blocked,"build:mg_nest")
		check(not accepted(seq) and host.money==before_blocked and not host.towers.has(blocked),"host rejects forged construction in restricted cell")

	# The remote player does not share the host keyboard's P2 command route.
	var p2_before: String = host.coop.slot
	var event := InputEventKey.new()
	event.keycode = KEY_L
	event.pressed = true
	host._input(event)
	check(host.coop.slot==p2_before,"local keyboard cannot impersonate assigned LAN guest")
	host.request_wave_start()
	check(host.coop.ready[0] and not host.coop.ready[1] and not host.wave.active,"P1 alone cannot start LAN wave")
	check(await until(func() -> bool: return bool(guest.coop_lan.network.last_snapshot.get("p1",{}).get("ready",false))),"guest sees host readiness")
	check(await until(func() -> bool: return not panel.ready_button.disabled and bool(panel.snapshot.get("p1",{}).get("ready",false))),"guest panel enables readiness for current epoch")
	panel_button(panel.ready_button)
	check(await until(func() -> bool: return host.wave.active and host.wave.index==1),"actual guest Ready button starts host wave")
	check(await until(func() -> bool:
		var state: Dictionary = guest.coop_lan.network.last_snapshot
		return bool(state.get("wave_active",false)) and int(state.get("wave",0))==1 and not state.get("enemies",[]).is_empty()),"guest sees real enemy state from active host wave")
	check(host.coop.ready_count()==0,"LAN readiness cleared after start")
	guest.coop_lan.stop()
	check(await until(func() -> bool: return not host.coop_lan.connected),"host detects guest disconnect")
	check(host.paused and host.coop.ready_count()==0,"active host battle pauses on guest loss")
	check(guest.coop_lan.join_host("127.0.0.1",port)==OK,"guest can reconnect to same host")
	check(await until(func() -> bool:
		return host.coop_lan.connected and guest.coop_lan.connected and not guest.coop_lan.network.last_snapshot.is_empty()),"new handshake and state arrive")
	check(guest.coop_lan.network.last_snapshot.get("wave",0)==1 and bool(guest.coop_lan.network.last_snapshot.get("paused",false)),"reconnected guest receives current state, not a new game")
	host.open_menu()
	check(await until(func() -> bool: return not guest.coop_lan.connected),"returning to menu cleanly disconnects host")
	check(not host.coop.active and host.coop_lan.mode.is_empty(),"host menu has no running multiplayer session")
	guest.coop_lan.stop()
	host.queue_free()
	guest.queue_free()
	await create_timer(.7).timeout
	restore_profiles()
	print("LAN co-op integration: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
