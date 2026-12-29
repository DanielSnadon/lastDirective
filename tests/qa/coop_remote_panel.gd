# godot --headless --path . --script res://tests/qa/coop_remote_panel.gd
extends SceneTree

const Network := preload("res://scripts/core/coop_network.gd")
const RemotePanel := preload("res://scripts/core/coop_remote_panel.gd")
var host: Network
var client: Network
var panel: RemotePanel
var failures := 0
var checks := 0
var state := {"map_id":"river","base_hp":15,"money":300,"wave":0,"wave_limit":12,"wave_active":false,"paused":false,"ended":false,"phase":"","plan_epoch":3,"ready_allowed":true,"p1":{"slot":"bridge","ready":false},"p2":{"slot":"a1","ready":false,"action_key":"","last_result":""},"towers":[],"enemies":[],"cooldowns":{},"message":"Хост готов"}
var guest_commands: Array[Dictionary] = []
var requested_ready := false

func _initialize() -> void:
	create_timer(15).timeout.connect(func() -> void: quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func wait_for(predicate: Callable) -> bool:
	var start := Time.get_ticks_msec()
	while not bool(predicate.call()):
		if Time.get_ticks_msec()-start > 3000:
			return false
		await create_timer(.02).timeout
	return true

func handle(command: Dictionary, sequence: int) -> void:
	guest_commands.append(command.duplicate())
	if command.action_key == "select":
		state.p2.slot = command.slot
		host.acknowledge(sequence,true,"Выбрано")
	elif command.action_key == "build:mg_nest" and state.towers.is_empty():
		state.towers.append({"slot":command.slot,"kind":"mg_nest","level":0,"integrity":100,"capacity":100,"branch":"","recharge":0})
		state.money -= 80
		host.acknowledge(sequence,true,"Построено")
	else:
		host.acknowledge(sequence,false,"Не принято")
	host.publish_snapshot(state)

func press(point: Vector2) -> void:
	var viewport: Viewport = root if panel.is_embedded() else panel
	var actual := point+Vector2(panel.position) if panel.is_embedded() else point
	var motion := InputEventMouseMotion.new()
	motion.position = actual
	motion.global_position = actual
	viewport.push_input(motion,true)
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = actual
		event.global_position = actual
		viewport.push_input(event,true)

func run() -> void:
	root.size = Vector2i(1400,850)
	host = Network.new()
	client = Network.new()
	root.add_child(host)
	root.add_child(client)
	var port := 31841
	var err := host.start_host(port,"127.0.0.1")
	for i: int in 10:
		if err == OK:
			break
		port += 1
		err = host.start_host(port,"127.0.0.1")
	check(err == OK,"real host ready")
	check(client.join_host("127.0.0.1",port) == OK,"guest joins")
	host.guest_command_received.connect(handle)
	host.guest_ready_changed.connect(func(value: bool,epoch: int) -> void:
		if epoch == state.plan_epoch:
			requested_ready = value
			state.p2.ready = value
			host.publish_snapshot(state))
	check(await wait_for(func() -> bool: return host.connected and client.connected),"handshake")
	panel = RemotePanel.new()
	root.add_child(panel)
	panel.bind(client)
	panel.popup_centered(Vector2i(1050,720))
	check(host.publish_snapshot(state),"snapshot")
	check(await wait_for(func() -> bool: return panel.selected_slot == "a1"),"remote view follows host cursor")
	check(panel.stats.text.contains("300") and panel.board.routes.size() == 2,"stats and actual map paths")
	check(not panel.apply_button.disabled and not panel.ready_button.disabled,"legal actions offered")
	await process_frame
	await process_frame
	var controls: Array[Control] = [panel.board,panel.slot_picker,panel.action_picker,panel.apply_button,panel.ready_button]
	for i: int in controls.size():
		var a: Rect2 = controls[i].get_global_rect()
		check(Rect2(Vector2.ZERO,Vector2(panel.size)).encloses(a),"panel control within viewport "+controls[i].name)
		for j: int in range(i+1,controls.size()):
			check(not a.intersects(controls[j].get_global_rect()),"panel controls do not overlap")
	var board_point: Vector2 = panel.board.get_global_rect().position + panel.board.point(Vector2(160,51.42857))
	press(board_point)
	check(await wait_for(func() -> bool: return panel.selected_slot == "b1"),"actual board click selects a named grid cell over network")
	check(guest_commands.size() == 1 and state.money == 300,"selection itself does not spend")
	var build_index := -1
	for i: int in panel.action_picker.item_count:
		if panel.action_picker.get_item_metadata(i) == "build:mg_nest":
			build_index = i
			break
	check(build_index >= 0,"tower build appears")
	if build_index >= 0:
		panel.action_picker.select(build_index)
		panel._update_buttons()
		await process_frame
		await process_frame
		check(not panel.apply_button.disabled,"actual Apply control enabled")
		press(panel.apply_button.get_global_rect().get_center())
	check(await wait_for(func() -> bool: return panel.snapshot.get("money",0) == 220),"Actual Apply mouse press sends order; host snapshot updates budget")
	check(state.towers.size() == 1 and panel.board != null,"host tower created")
	check(panel.detail.text.contains("ур.") and panel.result.text.contains("Построено"),"current tower and acknowledgement displayed")
	await process_frame
	await process_frame
	check(not panel.ready_button.disabled,"actual Ready control enabled")
	press(panel.ready_button.get_global_rect().get_center())
	check(await wait_for(func() -> bool: return requested_ready and panel.ready_button.text == "Отменить готовность"),"Actual Ready mouse press sends epoch")
	state.paused = true
	host.publish_snapshot(state)
	check(await wait_for(func() -> bool: return panel.apply_button.disabled and panel.ready_button.disabled),"host pause disables guest actions")
	client.stop()
	check(panel.apply_button.disabled and panel.snapshot.is_empty(),"disconnect clears authoritative view")
	panel.queue_free()
	host.stop()
	host.queue_free()
	client.queue_free()
	await process_frame
	print("LAN remote panel: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
