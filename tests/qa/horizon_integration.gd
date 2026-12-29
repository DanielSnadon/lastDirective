# Run in a disposable profile:
# godot --headless --script res://tests/qa/horizon_integration.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const OLD_IDS := ["relay","dock","gorge","snow","reed","woods","station","stone","isles","summit"]
const NEW_IDS := ["letters","signal","witness","dawn"]
const FILES := ["user://ui.cfg","user://campaign.cfg","user://audio_settings.cfg"]
var game: Game
var originals: Dictionary = {}
var checks := 0
var failures := 0

func _initialize() -> void:
	create_timer(75).timeout.connect(func() -> void:
		push_error("Horizon integration timed out")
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

func write_legacy_profile() -> void:
	# A complete version-1 campaign file from the original 10-mission build;
	# deliberately omit both new preferences (difficulty and reduced motion).
	var campaign := ConfigFile.new()
	campaign.set_value("campaign","version",1)
	campaign.set_value("campaign","selected","summit")
	campaign.set_value("campaign","training_completed",true)
	for i: int in OLD_IDS.size():
		var id: String = OLD_IDS[i]
		campaign.set_value(id,"done",true)
		campaign.set_value(id,"bonus",i%2 == 0)
		campaign.set_value(id,"attempts",i+2)
	check(campaign.save("user://campaign.cfg") == OK,"legacy campaign fixture")
	var ui := ConfigFile.new()
	ui.set_value("ui","map","river")
	ui.set_value("ui","tutorial",false)
	ui.set_value("ui","duel",false)
	check(ui.save("user://ui.cfg") == OK,"legacy UI fixture")

func menu() -> Game:
	var next: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(next)
	next.set_physics_process(false)
	next.set_process(false)
	return next

func click(key: String) -> void:
	if not game.buttons.has(key):
		check(false,"missing button "+key)
		return
	var button: Button = game.buttons[key]
	check(button.is_visible_in_tree() and not button.disabled,"clickable "+key)
	if not button.is_visible_in_tree() or button.disabled:
		return
	# Mouse hit-testing instead of direct method calls, so transitions, real
	# visibility, button geometry and active signal connections are exercised.
	var point := button.get_global_rect().get_center()
	for down: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = point
		mouse.global_position = point
		mouse.pressed = down
		mouse.button_index = MOUSE_BUTTON_LEFT
		root.push_input(mouse,true)

func old_progress_intact() -> void:
	for i: int in OLD_IDS.size():
		var id: String = OLD_IDS[i]
		check(game.campaign.completed(id),"legacy completion "+id)
		check(game.campaign.bonus_earned(id) == (i%2 == 0),"legacy bonus "+id)
		check(int(game.campaign.records.get(id,{}).get("attempts",0)) == i+2,"legacy attempts "+id)
	check(game.campaign.training_completed,"legacy training remains complete")

func step_match(seconds: int) -> void:
	# No active wave: exercise normal simulation + presentation callbacks with
	# bounded one-second steps, without manufacturing combat results.
	for _i: int in seconds:
		game._physics_process(1.0)
		game._process(1.0/60)

func phase_at(index: int, expected: String) -> void:
	var weights: Vector4 = game.diorama.lighting.phase_weights
	check(weights[index] > 0.9,"dominant "+expected+" at "+str(game.animation_time))
	check(absf(weights.x + weights.y + weights.z + weights.w - 1.0) < 0.001,"normalized light blend")
	check(game.diorama.day_phase_label().contains(expected),"day-phase label "+expected)

func run() -> void:
	backup_files()
	write_legacy_profile()
	root.size = Vector2i(1600,800)
	game = menu()
	await process_frame
	await process_frame
	var release_version := String(ProjectSettings.get_setting("application/config/version",""))
	var version_parts := release_version.split(".")
	check(version_parts.size() == 3 and version_parts[0].is_valid_int() and version_parts[1].is_valid_int() and version_parts[2].is_valid_int(),"version metadata (exact release consistency checked by tools/version.py)")
	check(game.in_menu and game.menu_page == "home","starts on home")
	check(game.campaign.cleared_count(game.SLOTS) == OLD_IDS.size(),"legacy total is not inflated")
	check(game.campaign.available(game.SLOTS).size() == OLD_IDS.size()+NEW_IDS.size(),"extended campaign")
	old_progress_intact()
	check(game.campaign.selected == "summit","legacy selected mission restored")
	for id: String in NEW_IDS:
		check(not game.campaign.completed(id),"new branch begins incomplete "+id)

	check(game.difficulty_id == "standard","legacy preferences get standard")
	check(not game.ui.reduced_motion,"legacy preferences keep animations")
	var home_rect: Rect2 = game.buttons.mhome_campaign.get_global_rect()
	game._process(0.1)
	check(home_rect.is_equal_approx(game.buttons.mhome_campaign.get_global_rect()),"animated home hitbox unchanged")
	click("mhome_campaign")
	check(game.menu_page == "campaign","interactive home card navigates")
	check(game.campaign.unlocked("letters",game.SLOTS),"new optional branch unlocked by old progress")
	check(not game.campaign.unlocked("dawn",game.SLOTS),"new ending not automatically unlocked")
	click("mnav_difficulty")
	await process_frame
	check(is_instance_valid(game.difficulty_dialog) and game.difficulty_dialog.visible,"difficulty picker opens")
	check(game.difficulty_controls.size() == 3,"three difficulty choices")
	if game.difficulty_controls.has("challenge"):
		game.difficulty_controls["challenge"].pressed.emit()
	check(game.difficulty_id == "challenge","select challenge before game")
	game.difficulty_dialog.hide()

	click("mnav_motion")
	check(game.ui.reduced_motion,"reduced motion switch applied")
	var clock: float = game.ui.clock
	game._process(0.1)
	check(is_equal_approx(clock,game.ui.clock),"ambient animation clock freezes")
	click("mnav_training")
	check(game.menu_page == "training" and game.ui.transition_alpha() >= 0.99,"reduced motion page transition completes immediately")
	check(not game.buttons.mnav_difficulty.visible,"practice uses separate difficulty")
	click("training_voicecheck")
	await process_frame
	var phrase := game.voice_practice_dialog.find_child("phrase",true,false) as LineEdit
	var result := game.voice_practice_dialog.find_child("interpretation",true,false) as Label
	var budget: int = game.money
	var initial_wave: int = game.wave.index
	var before: Dictionary = game.campaign.records.duplicate(true)
	check(phrase != null and result != null,"speech preview has field and result")
	if phrase and result:
		phrase.text = "ну поставь элитку на мост и прокачай ее, потом начни волну"
		phrase.text_submitted.emit(phrase.text)
		check(result.text.contains("1.") and result.text.contains("2.") and result.text.contains("3."),"actual speech preview includes three actions")
		phrase.text = "ракетка"
		phrase.text_submitted.emit(phrase.text)
		check(result.text.begins_with("Не распознано"),"isolated noise remains safe")
	check(game.in_menu and game.money == budget and game.wave.index == initial_wave,"preview executes nothing")
	check(game.campaign.records == before and game.difficulty_id == "challenge","preview changes neither progress nor preference")
	game.close_audio_settings()

	click("mnav_sound")
	await process_frame
	var radio := game.get_node_or_null("Radio")
	var slider := game.audio_dialog.find_child("music",true,false) as HSlider
	var mute := game.audio_dialog.find_child("mute",true,false) as CheckButton
	check(radio and slider and mute,"audio modal controls")
	if radio and slider and mute:
		slider.value = 37
		mute.button_pressed = true
		check(is_equal_approx(float(radio.call("get_audio_settings").get("music",-1)),37.0),"mixer music applied")
		check(bool(radio.call("get_audio_settings").get("mute",false)),"mixer mute applied")
	game.close_audio_settings()

	click("river")
	click("training_guided")
	click("training_silent")
	check(not game.in_menu and game.practice_mode == "guided","training starts through actual controls")
	check(game.active_difficulty_id == "story" and game.difficulty_id == "challenge","practice overrides active difficulty only")
	check(game.money == 1500,"practice budget retained")
	check(game.animation_time == 0.0,"match simulation starts at zero")
	game._process(1.0/60)
	check(not game.diorama.effects_enabled,"reduced motion reaches visual engine")
	phase_at(0,"День")
	step_match(60)
	phase_at(1,"Сумерки")
	step_match(40)
	phase_at(2,"Ночь")
	var sim_before: float = game.animation_time
	var light_before: float = game.diorama.lighting.match_time
	game.toggle_pause()
	step_match(10)
	check(is_equal_approx(sim_before,game.animation_time),"pause freezes simulation")
	check(is_equal_approx(light_before,game.diorama.lighting.match_time),"pause freezes lighting")
	phase_at(2,"Ночь")
	game.toggle_pause()
	step_match(48)
	phase_at(3,"Рассвет")
	step_match(27)
	phase_at(0,"День")
	step_match(6)
	phase_at(0,"День") # wrapped into the next cycle
	check(game.wave.index == 0 and not game.wave.active,"lighting does not start a wave")
	game.restart()
	game._process(1.0/60)
	check(game.animation_time == 0 and is_equal_approx(game.diorama.lighting.match_time,0.0),"restart resets time of day")
	phase_at(0,"День")
	check(game.active_difficulty_id == "story" and game.difficulty_id == "challenge","training restart stays isolated")
	game.open_menu()
	check(game.campaign.records == before,"practice and restart do not write campaign")

	click("mnav_campaign")
	click("mission_letters")
	check(game.campaign.selected == "letters" and not game.buttons.campaign_silent.disabled,"new side mission selectable")
	click("campaign_silent")
	check(game.active_mission == "letters" and game.active_difficulty_id == "challenge","campaign uses selected difficulty")
	check(game.money == 250,"challenge starting budget applies")
	game.finish(false)
	check(not game.campaign.completed("letters"),"loss does not mark new mission complete")
	check(int(game.campaign.records.get("letters",{}).get("attempts",0)) == 1,"new mission attempt recorded")
	game.open_menu()
	game.queue_free()
	await create_timer(0.6).timeout

	game = menu()
	await process_frame
	check(game.difficulty_id == "challenge","difficulty persisted across scene recreation")
	check(game.ui.reduced_motion,"reduced motion persisted across scene recreation")
	old_progress_intact()
	check(not game.campaign.completed("letters") and int(game.campaign.records.get("letters",{}).get("attempts",0)) == 1,"new progress and old save round-trip")
	radio = game.get_node_or_null("Radio")
	check(radio != null,"radio recreated")
	if radio:
		var audio: Dictionary = radio.call("get_audio_settings")
		check(is_equal_approx(float(audio.get("music",-1)),37.0) and bool(audio.get("mute",false)),"audio settings persisted independently")
	game.queue_free()
	await create_timer(0.6).timeout
	restore_files()
	print("Horizon integration: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
