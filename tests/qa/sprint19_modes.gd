# End-to-end mode isolation and radio continuity after entering/leaving two-player
# matches. Run under the isolated profile used by tools/run_horizon_qa.py.
extends SceneTree

var game: Node
var radio: Node
var checks := 0
var failures := 0
var preserved := {}
const PROFILE_FILES := ["user://ui.cfg","user://campaign.cfg","user://audio_settings.cfg"]
const RESOLUTIONS := [Vector2i(1600,800),Vector2i(800,600),Vector2i(3840,2160)]

func _initialize() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func preserve_profiles() -> void:
	for path: String in PROFILE_FILES:
		preserved[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func restore_profiles() -> void:
	for path: String in PROFILE_FILES:
		var contents: Variant = preserved[path]
		if contents == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var file := FileAccess.open(path,FileAccess.WRITE)
			check(file != null,"restore "+path)
			if file:
				file.store_buffer(contents)
				file.close()

func press(id: String) -> void:
	var b: Button = game.buttons.get(id)
	check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"accessible "+id)
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:
		return
	var position := b.get_global_rect().get_center()
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = position
		event.global_position = position
		root.push_input(event,true)
	game.refresh()

func inspect_buttons(label: String) -> void:
	var visible: Array[Control] = []
	for b: Button in game.buttons.values():
		if b.is_visible_in_tree():
			visible.append(b)
	var bounds := Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(2.0)
	for i: int in visible.size():
		var a := visible[i].get_global_rect()
		check(bounds.encloses(a),label+" outside: "+visible[i].text)
		for j: int in range(i+1,visible.size()):
			var r := a.intersection(visible[j].get_global_rect())
			check(r.size.x <= 1.5 or r.size.y <= 1.5,label+" overlap: "+visible[i].text+" / "+visible[j].text)

func quick(id: String, map_id: String) -> void:
	game.open_menu()
	game.open_menu_page("quick")
	game.select_map(map_id)
	press(id)
	press("silent")
	await process_frame
	game.set_physics_process(false)
	game.refresh()

func check_map_intro(map_id: String, label: String) -> void:
	var state: Dictionary = radio.get_speech_state()
	check(state.get("path","").ends_with("map_%s.ogg"%map_id),label+" fresh actual map clip")
	check(state.get("speaker_id")=="commander",label+" one commander")
	check(radio.get_briefing_caption()==game.wave.briefing(1),label+" preview/radio same wave schedule")
	var before: Array = radio._briefing_queue.duplicate()
	game.wave_briefing.emit(1)
	check(radio._briefing_queue==before,label+" second wave signal cannot duplicate opening")

func check_menu_reset(label: String) -> void:
	check(game.in_menu and game.paused and not game.coop.active,label+" no cooperative match left")
	check(game.coop_lan.mode.is_empty() and not game.coop_lan.connected,label+" network state cleared")
	check(not game.show_help and not game.help_sheet.visible,label+" floating reference closed")
	check(not game.local_duel.active and not is_instance_valid(game.local_duel.p2) and not is_instance_valid(game.local_duel.renderer),label+" second arena freed")
	check(not game.competitive_mode,label+" normal simulation restored")
	check(radio.get_speech_state().is_empty() and radio._briefing_queue.is_empty(),label+" stale commander queue cleared")
	check(radio._menu_mode and radio._hq.playing and not radio._battle.playing,label+" only menu score remains")

func assert_pvp_mode() -> void:
	check(game.local_duel.active and game.competitive_mode and not game.coop.active and not game.duel_enabled and game.rival==null,"human duel only")
	check(is_instance_valid(game.local_duel.p2) and is_instance_valid(game.local_duel.renderer),"independent second battle and viewport")
	if not is_instance_valid(game.local_duel.p2):
		return
	check(game.local_duel.p2.wave.groups == game.wave.groups,"both real boards use same schedule")

func check_competitive_radio_barrier() -> void:
	await quick("local_duel","river")
	assert_pvp_mode()
	var p2: Node = game.local_duel.p2
	if not is_instance_valid(p2):
		return
	# The first board clears a round early. Its upcoming wave must not
	# interrupt the shared radio while the second board is still fighting.
	game.local_duel.set_ready(game,1,true)
	game.local_duel.set_ready(game,2,true)
	check(game.wave.active and p2.wave.active,"duel synchronized round start")
	for e: Node in game.units:
		e.hp = 0
	game.wave.pending=""
	game.settle()
	check(not game.wave.active and p2.wave.active,"P1 clear, P2 still fighting")
	check(radio.get_briefing_caption().is_empty(),"no premature next-wave radio")
	for e: Node in p2.units:
		e.hp=0
	p2.wave.pending=""
	p2.settle()
	game.local_duel.tick_after_p1(game,.01)
	check(radio.get_briefing_caption()==game.wave.briefing(2),"both clear, shared next-wave caption")
	check(radio.get_speech_state().get("path","").contains("wave_") or radio.get_speech_state().get("path","").contains("formation_"),"one actual radio cue for next wave")
	var queue: Array = radio._briefing_queue.duplicate()
	game.wave_briefing.emit(2)
	check(radio._briefing_queue==queue,"duplicate shared event ignored")
	game.open_menu()
	check_menu_reset("round barrier exit")

	# Both boards must reach the final result before any outcome treatment.
	await quick("local_duel","port")
	p2=game.local_duel.p2
	game.wave_started.emit(game.wave.limit)
	game.wave.index=game.wave.limit
	p2.wave.index=p2.wave.limit
	game.wave.active=true
	p2.wave.active=true
	game.wave.pending=""
	p2.wave.pending=""
	game.local_duel.round_open=true
	game.settle()
	check(game.ended and not p2.ended,"P1 cleared final first")
	check(game.local_duel.result.is_empty() and not radio._ended and radio._hq.playing and radio._battle.playing,"no premature solo victory")
	# Explicitly exercise the receiver against a stale premature event as well.
	radio._on_battle_ended()
	check(not radio._ended and radio._battle.playing,"intermediate end signal cannot stop shared radio")
	p2.hp=14.0
	p2.settle()
	game.local_duel.tick_after_p1(game,.01)
	check(not game.local_duel.result.is_empty() and radio._ended,"radio ends only on final shared score")
	await create_timer(.8).timeout
	check(radio.get_speech_state().is_empty() and radio._briefing_queue.is_empty() and not radio._hq.playing and not radio._battle.playing,"competitive outcome no false victory/retry narration")
	game.open_menu()
	check_menu_reset("terminal PvP exit")

func check_boss_preview_and_radio() -> void:
	var Preview = load("res://scripts/core/enemy_wave_preview.gd")
	check(Preview != null,"actual model-derived wave preview helper")
	if not Preview:
		return
	var helper = Preview.new()
	var cases := {"river":[10,"Y"],"port":[10,"Z"],"canyon":[10,"Q"],"forest":[14,"X"]}
	for id: String in cases:
		await quick("defense",id)
		var upcoming: int = cases[id][0]
		var code: String = cases[id][1]
		# Use the actual scheduled wave, skipping only the fixture's preceding
		# gameplay. The signal follows the normal Battle.settle() contract.
		game.wave_started.emit(1)
		game.wave.index = upcoming-1
		game.wave.preparation = 7.5
		game.wave.active = false
		game.wave_briefing.emit(upcoming)
		game.refresh()
		await process_frame
		var counts: Dictionary = game.wave.preview_codes(upcoming)
		check(counts.has(code),id+" actual boss scheduled")
		check(code in helper.new_codes(game.wave,upcoming),id+" first boss appears as new model")
		var portrait: Texture2D = helper.portrait(code)
		check(portrait != null and not portrait.resource_path.is_empty(),id+" boss preview actual image")
		check(radio.get_briefing_caption()==game.wave.briefing(upcoming),id+" exact caption equals wave preview")
		var codes: Array = counts.keys()
		codes.sort()
		var recording := "res://audio/announcer/formation_%s.ogg" % "".join(codes).to_lower()
		var active_path: String = radio.get_speech_state().get("path","")
		check(active_path==recording or recording in radio._briefing_queue,id+" radio says the same scheduled boss formation")
		check(radio.Transcripts.LINES.has(recording) and radio.Transcripts.LINES[recording][1].contains(game.wave.NAMES[code]),id+" named boss transcript")
		# The temporary preview is cancelled by match start and exit; it cannot
		# leak into the next freshly selected map.
		game.wave_started.emit(upcoming)
		check(radio.get_briefing_caption().is_empty() and radio._briefing_queue.is_empty(),id+" start cancels old briefing")
		game.open_menu()
		check_menu_reset(id+" boss fixture exit")

func run() -> void:
	preserve_profiles()
	root.size = RESOLUTIONS[0]
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	radio = game.get_node("Radio")
	game.tutorial = false
	for resolution: Vector2i in RESOLUTIONS:
		root.size = resolution
		await process_frame
		game.resize()
		await quick("local_duel","ridge")
		assert_pvp_mode()
		check_map_intro("ridge","human duel")
		inspect_buttons(str(resolution)+" human duel")
		press("help")
		check(game.show_help and game.help_sheet.visible,"duel nonmodal reference opens")
		game.open_menu()
		check_menu_reset("human duel exit")
		await quick("duel","river")
		check(game.duel_enabled and game.rival != null and not game.coop.active,"AI duel only "+str(resolution))
		check_map_intro("river","AI duel")
		inspect_buttons(str(resolution)+" AI duel board")
		game.set_rival_view(true)
		game.refresh()
		inspect_buttons(str(resolution)+" AI rival view")
		game.open_menu()
		check_menu_reset("AI duel exit")
		await quick("coop","port")
		check(game.coop.active and not game.duel_enabled and game.rival==null,"cooperative defense only")
		check_map_intro("port","cooperative")
		inspect_buttons(str(resolution)+" co-op")
		press("help")
		check(game.show_help and game.help_sheet.visible,"reference opens during match")
		check(not radio.get_speech_state().is_empty(),"nonmodal guide does not cut commander")
		game.open_menu()
		check_menu_reset("co-op exit")
		game.open_menu_page("training")
		game.choose_practice("guided")
		game.choose_mode(false)
		await process_frame
		game.set_physics_process(false)
		game.refresh()
		check(not game.duel_enabled and not game.coop.active and game.practice_active(),"training isolated")
		check_map_intro(game.map_id,"training")
		inspect_buttons(str(resolution)+" guided practice")
		game.open_menu()
		check_menu_reset("training exit")
	await check_competitive_radio_barrier()
	await check_boss_preview_and_radio()
	game.open_menu_page("campaign")
	game.choose_mode(false)
	await process_frame
	game.set_physics_process(false)
	check(not game.coop.active and not game.active_mission.is_empty(),"campaign independent session")
	check_map_intro(game.map_id,"campaign")
	game.open_menu()
	check_menu_reset("campaign exit")
	game.queue_free()
	await create_timer(.8).timeout
	restore_profiles()
	print("Sprint19 mode isolation: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
