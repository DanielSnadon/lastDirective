# Actual main scene, menu selection, synchronized alternative layers, intro in
# each mode, persisted default and safe fallback of a future unknown pack.
extends SceneTree

const Scene := preload("res://scenes/main.tscn")
const Radio := preload("res://scripts/audio/radio.gd")
const Transcripts := preload("res://scripts/audio/radio_transcripts.gd")
const FILES := ["user://ui.cfg","user://campaign.cfg","user://audio_settings.cfg"]
var backup := {}
var failures := 0
var checks := 0

func _initialize() -> void:
	create_timer(50.0).timeout.connect(func() -> void: quit(2))
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func clip_duration(id: String, kind: String) -> float:
	var path: String = Radio.SOUNDTRACKS[id].directory+kind+".ogg"
	var clip := load(path) as AudioStreamOggVorbis
	check(clip != null and clip.get_length() > 40 and clip.get_length() < 60, id+" "+kind+" actual decoded track")
	check(FileAccess.get_file_as_bytes(path).size() < 700000,id+" "+kind+" compact")
	return clip.get_length() if clip else 0.0

func assert_intro(game: Variant, label: String) -> void:
	var radio: Variant = game.get_node("Radio")
	var presenter: Variant = game.get_node("RadioPresentation")
	presenter.sync_from_radio(.05)
	var info: Dictionary = radio.get_speech_state()
	var expected := "res://audio/announcer/map_%s.ogg" % game.map_id
	if not ResourceLoader.exists(expected):
		expected = "res://audio/announcer/context_progress_4.ogg"
	check(not info.is_empty() and info.get("path") == expected and info.get("speaker_id") == "commander", label+" actual commander clip")
	check(presenter.visible and presenter.get_display_state().get("path") == info.get("path"),label+" visible actual commander portrait")
	var queued: Array = radio._briefing_queue.duplicate()
	game.wave_briefing.emit(1)
	check(radio._briefing_queue == queued and radio.get_speech_state().get("path") == expected,label+" no second opening")

func restore() -> void:
	for path: String in FILES:
		if backup.has(path):
			var file := FileAccess.open(path,FileAccess.WRITE)
			if file:
				file.store_buffer(backup[path])
				file.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func _run() -> void:
	for path: String in FILES:
		if FileAccess.file_exists(path):
			backup[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.size = Vector2i(1280,720)
	var game: Variant = Scene.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	var radio: Variant = game.get_node("Radio")
	check(radio.get_audio_settings().soundtrack == "horizon" and radio._menu_mode,"old default maintained")
	var menu_durations := {}
	for id: String in Radio.SOUNDTRACKS:
		var menu := clip_duration(id,"menu")
		var hq := clip_duration(id,"hq")
		var battle := clip_duration(id,"battle")
		check(absf(hq-battle)<.001 and absf(menu-hq)<.001,id+" synchronized stems")
		menu_durations[id] = menu
	check(menu_durations.size()==3 and menu_durations.iron!=menu_durations.north,"three distinct packs")
	check(not radio.set_audio_setting("soundtrack",123) and not radio.set_audio_setting("soundtrack","missing"),"reject invalid pack")
	game.open_audio_settings()
	await process_frame
	var selector: OptionButton = game.audio_dialog.find_child("soundtrack",true,false)
	check(selector != null and selector.item_count == 3 and selector.get_item_metadata(selector.selected)=="horizon","visible real options")
	selector.select(1)
	selector.item_selected.emit(1)
	check(radio.get_audio_settings().soundtrack=="iron" and radio._hq.playing and absf(radio._hq.stream.get_length()-menu_durations.iron)<.001,"select alternative immediately")
	var preview: Button = game.audio_dialog.find_child("preview_score_battle",true,false)
	preview.pressed.emit()
	check(radio._audition.playing and not radio._audition.stream.loop and radio._hq.volume_db < -80.0,"battle audition isolated from normal menu score")
	check(absf(radio._audition.stream.get_length()-menu_durations.iron)<.001,"actual chosen pack plays")
	game.audio_dialog.find_child("stop_score_preview",true,false).pressed.emit()
	check(not radio._audition.playing and radio._hq.playing and radio._hq.volume_db > -50.0,"restore normal menu music")
	game.audio_dialog.find_child("preview_score_hq",true,false).pressed.emit()
	check(radio._audition.playing,"HQ audition")
	game.close_audio_settings()
	check(not radio._audition.playing,"close settings cancels audition")
	check(radio.set_audio_setting("soundtrack","north"),"persist alternative")
	game.open_menu_page("quick")
	game.set_duel(false)
	game.choose_mode(false)
	assert_intro(game,"quick defense")
	check(radio._hq.stream.loop and radio._battle.stream.loop and radio._battle.playing and absf(radio._battle.stream.get_length()-menu_durations.north)<.001,"chosen pack used in gameplay")
	game.restart()
	assert_intro(game,"restart")
	game.open_menu()
	game.open_menu_page("quick")
	game.set_duel(true)
	game.choose_mode(false)
	assert_intro(game,"AI duel")
	game.open_menu()
	game.open_menu_page("campaign")
	game.choose_mode(false)
	assert_intro(game,"story campaign")
	game.open_menu()
	game.open_menu_page("training")
	game.choose_mode(false)
	assert_intro(game,"training")
	game.start_wave()
	await create_timer(1.7).timeout
	check(radio._battle.volume_db > -20.0,"selected score crossfade during actual wave")
	game.paused = true
	game.open_audio_settings()
	await process_frame
	check(radio.preview_music("menu") and radio._audition.playing and radio._battle.volume_db < -80.0,"actual paused-match audition")
	game.close_audio_settings()
	check(not radio._audition.playing and radio._battle.volume_db > -20.0,"close pause settings restores gameplay mix")
	game.open_menu()
	if game.has_method("set_coop_mode"):
		game.open_menu_page("quick")
		game.set_coop_mode()
		game.choose_mode(false)
		check(game.coop.active,"local cooperative mode active")
		assert_intro(game,"local cooperative start")
		game.open_menu()
	check(radio._hq.playing and radio._menu_mode and not radio._battle.playing,"return selected menu music")
	check(radio.preview_music("battle") and AudioServer.is_bus_mute(AudioServer.get_bus_index("FinaleAlarm")),"audition also mutes music-routed alarm")
	check(radio.set_audio_setting("music",0) and not radio._audition.playing and not AudioServer.is_bus_mute(AudioServer.get_bus_index("FinaleAlarm")),"mute stops audition and restores alarm route")
	check(not radio.preview_music("battle") and radio.set_audio_setting("music",100),"muted preview rejected")
	check(not radio.preview_music("invalid"),"invalid preview kind")
	game.queue_free()
	await process_frame
	# New scene loads the player's preference without a fresh selection.
	game = Scene.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	radio = game.get_node("Radio")
	check(radio.get_audio_settings().soundtrack=="north" and absf(radio._hq.stream.get_length()-menu_durations.north)<.001,"saved choice after new scene")
	check(radio.set_audio_setting("soundtrack","horizon"),"select original again")
	check(absf(radio._hq.stream.get_length()-menu_durations.horizon)<.001,"original play")
	game.queue_free()
	await process_frame
	var cfg := ConfigFile.new()
	cfg.set_value("mix","soundtrack","unavailable_future_pack")
	cfg.save("user://audio_settings.cfg")
	game = Scene.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	radio = game.get_node("Radio")
	check(radio.get_audio_settings().soundtrack=="horizon","invalid saved choice safely falls back")
	game.queue_free()
	await create_timer(.4).timeout
	restore()
	print("Soundtrack and all-mode intro: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
