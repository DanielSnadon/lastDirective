# Run in a disposable profile:
# godot --headless --script res://tests/qa/practice_hybrid.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const FILES := ["user://ui.cfg","user://campaign.cfg","user://audio_settings.cfg"]
var game: Game
var originals: Dictionary = {}
var checks := 0
var failures := 0

func _initialize() -> void:
	create_timer(75).timeout.connect(func() -> void:
		push_error("Practice hybrid timed out")
		restore_files()
		quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func backup_files() -> void:
	for path: String in FILES:
		var present := FileAccess.file_exists(path)
		originals[path] = FileAccess.get_file_as_bytes(path) if present else null
		if present:
			DirAccess.remove_absolute(path)

func restore_files() -> void:
	for path: String in originals:
		var data: Variant = originals[path]
		if data == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var file := FileAccess.open(path,FileAccess.WRITE)
			if not file:
				check(false,"restore original "+path)
			else:
				file.store_buffer(data)
				file.close()
	originals.clear()

func click_point(point: Vector2) -> void:
	for down: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = point
		mouse.global_position = point
		mouse.pressed = down
		mouse.button_index = MOUSE_BUTTON_LEFT
		root.push_input(mouse,true)
	game.refresh()

func click(key: String) -> void:
	if not game.buttons.has(key):
		check(false,"missing button "+key)
		return
	var button: Button = game.buttons[key]
	var enabled := button.is_visible_in_tree() and not button.disabled and button.mouse_filter == Control.MOUSE_FILTER_STOP
	check(enabled,"interactive "+key)
	if enabled:
		click_point(button.get_global_rect().get_center())

func slot(key: String) -> void:
	var local: Vector2 = game.active_target_slots[game.resolve_slot(game.map_id,key)]
	if game.has_method("board_to_screen"):
		local = game.call("board_to_screen",local)
	click_point(game.to_global(local))
	check(game.selected == game.resolve_slot(game.map_id,key),"board click selected "+key)

func key(code: Key) -> void:
	for down: bool in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event,true)
	game.refresh()

func non_overlapping_controls(context: String) -> void:
	var visible: Array[Control] = []
	for b: Button in game.buttons.values():
		if b.is_visible_in_tree():
			visible.append(b)
	if game.entry and game.entry.is_visible_in_tree():
		visible.append(game.entry)
	for i: int in visible.size():
		var a: Rect2 = visible[i].get_global_rect()
		check(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(a),context+" within viewport: "+visible[i].name)
		for j: int in range(i+1,visible.size()):
			var b: Rect2 = visible[j].get_global_rect()
			check(not a.intersects(b),context+" overlap: "+str(visible[i].get("text"))+" / "+str(visible[j].get("text")))

func deny_mic() -> void:
	var voice := game.get_node_or_null("Voice")
	check(voice != null,"voice module available")
	if voice:
		var permission: ConfirmationDialog = voice.get("_permission")
		check(permission != null and permission.visible,"real microphone permission dialog displayed")
		if permission:
			permission.hide()
			permission.canceled.emit()
	game.refresh()
	check(game.voice_failed(),"microphone denial recorded")

func run() -> void:
	backup_files()
	root.size = Vector2i(1600,800)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	await process_frame
	await process_frame
	var before: Dictionary = game.campaign.records.duplicate(true)
	check(not game.campaign.training_completed,"fresh profile")
	click("mhome_training")
	click("river")
	click("training_guided")
	click("training_voice")
	await process_frame
	check(not game.in_menu and game.practice_active(),"guided practice started")
	check(game.with_voice and not game.voice_only(),"optional mic, hybrid input")
	deny_mic()
	check(game.money == 1500,"practice budget retained on denial")
	check(game.selected == game.resolve_slot(game.map_id,"bridge"),"initial actionable slot selected")
	check(not game.buttons.retry.visible and not game.buttons.offline.visible,"no forced microphone fallback screen")
	check(game.practice_step_key() == "placed","first action highlighted")
	non_overlapping_controls("guided, mic denied")
	key(KEY_F3)
	await process_frame
	deny_mic()
	check(game.selected == game.resolve_slot(game.map_id,"bridge") and game.money == 1500,"retry doesn't reset")
	slot("mill")
	click("practice_focus")
	check(game.practice_target_slot() == game.selected,"focus selects requested target")
	slot("bridge")
	click("mg_nest")
	check(game.towers.has(game.resolve_slot(game.map_id,"bridge")) and game.practice_flags.has("placed"),"manual placement after MIC denial")
	check(game.practice_step_key() == "upgraded","next guided action")
	click("upgrade")
	check(game.practice_flags.has("upgraded"),"normal upgrade counted")
	click("power")
	check(game.practice_flags.has("branch"),"choose a branch with a normal button")
	check(game.towers[game.resolve_slot(game.map_id,"bridge")].profile.level >= 2,"real tower upgraded and specialized")
	non_overlapping_controls("specialized")
	# F2 enters the real LineEdit, Enter invokes its normal submission signal.
	key(KEY_F2)
	check(game.entry.visible and game.entry.has_focus(),"F2 works in optional mic mode")
	check(not game.buttons.practice_refill.visible,"entry and refill mutually exclusive")
	non_overlapping_controls("text entry")
	game.entry.text = "Пулемёт на мельницу"
	key(KEY_ENTER)
	check(game.towers.has(game.resolve_slot(game.map_id,"mill")),"typed command executed")
	check(not game.entry.visible and game.transcript_source == "Текст","text feedback distinguished from microphone")
	check(game.practice_step_key() == "started","wave step")
	click("start")
	check(game.wave.active and game.practice_flags.has("started"),"actual wave started")
	var previous_clock: float = game.animation_time
	game._physics_process(1.0/60)
	check(game.animation_time > previous_clock,"actual physics still advances after mic failure")
	for i: int in 7200:
		if not game.wave.active or game.ended:
			break
		game._physics_process(1.0/60)
	game.refresh()
	check(game.practice_flags.has("cleared"),"actual first wave cleared")
	check(game.practice_flags.size() == 5 and game.practice_reward_shown,"all guided milestones completed")
	check(game.campaign.training_completed and game.campaign.records == before,"practice completion only; no campaign record")
	check(game.wave.preparation > 10000 and not game.wave.active,"manual practice doesn't auto-launch next wave")
	game._physics_process(30.0)
	check(game.wave.index == 1 and not game.wave.active,"wait without auto-launch")
	click("practice_refill")
	check(game.money >= 1500,"budget refilled")
	click("pause")
	var paused_at: float = game.animation_time
	game._physics_process(1.0)
	check(game.paused and game.animation_time == paused_at,"manual pause")
	non_overlapping_controls("paused")
	click("pause")
	check(not game.paused,"resume")
	click("restart")
	check(game.practice_flags.is_empty() and not game.practice_reward_shown and game.towers.is_empty(),"restart resets training")
	check(game.with_voice and game.voice_failed(),"restart doesn't force new permission")
	click("mg_nest")
	click("demolish")
	click("confirm")
	check(game.towers.is_empty() and game.practice_step_key() == "upgraded","sold tower leaves placement milestone")
	check(game.practice_action_key() == "placed" and game.practice_step_hint().contains("Пулемёт"),"guidance offers real recovery after sale")
	click("practice_exit")
	check(game.in_menu and game.campaign.records == before,"exit returns without campaign progress")
	# Smaller viewport exercises actual coordinate transforms for a different map.
	root.size = Vector2i(1000,700)
	game.resize()
	click("mnav_training")
	click("port")
	click("training_free")
	click("training_silent")
	check(game.practice_mode == "free" and not game.with_voice,"free manual practice started")
	check(not game.buttons.practice_focus.visible,"free play doesn't highlight prescribed steps")
	slot("pier")
	click("mg_nest")
	check(game.towers.has(game.resolve_slot(game.map_id,"pier")),"manual placement on resized viewport")
	click("practice_text")
	check(game.entry.visible,"mouse activates text entry")
	non_overlapping_controls("free at 1000x700")
	key(KEY_ESCAPE)
	game.refresh()
	check(not game.entry.visible,"Esc dismisses text field")
	click("practice_exit")
	check(game.campaign.records == before,"free training has no campaign record")
	# Preserve regular voice-only mode and recovery.
	click("mnav_quick")
	click("river")
	click("voice")
	await process_frame
	deny_mic()
	check(game.voice_only(),"regular voice-only battle unchanged")
	check(game.buttons.offline.visible and game.buttons.mg_nest.mouse_filter == Control.MOUSE_FILTER_IGNORE,"regular voice fallback remains")
	click("offline")
	check(not game.with_voice and game.buttons.mg_nest.mouse_filter == Control.MOUSE_FILTER_STOP,"manual recovery still possible")
	game.open_menu()
	game.queue_free()
	await create_timer(0.6).timeout
	restore_files()
	print("Practice hybrid: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
