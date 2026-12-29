# End-to-end radio portrait checks with actual main.tscn and AudioStreamPlayer.
extends SceneTree

const Scene := preload("res://scenes/main.tscn")
const Presenter := preload("res://scripts/core/radio_presentation.gd")
const Transcripts := preload("res://scripts/audio/radio_transcripts.gd")
const FILES := ["user://ui.cfg","user://campaign.cfg","user://audio_settings.cfg"]
var checks := 0
var failures := 0
var backup := {}

func _initialize() -> void:
	create_timer(70.0).timeout.connect(func() -> void: quit(2))
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func global_rect(node: Node2D, area: Rect2) -> Rect2:
	var transform := node.get_global_transform()
	var a := transform*area.position
	var b := transform*area.end
	return Rect2(a,b-a).abs()

func controls_do_not_overlap(game: Variant, presenter: Node2D, label: String) -> void:
	for area: Rect2 in presenter.visual_rects():
		var global := global_rect(presenter,area)
		for key: String in game.buttons:
			var button: Button = game.buttons[key]
			if button.visible and global.intersects(button.get_global_rect()):
				check(false,label+" intersects "+key)
		if is_instance_valid(game.entry) and game.entry.visible:
			check(not global.intersects(game.entry.get_global_rect()),label+" F2")
		var task := global_rect(game,Rect2(12,633,858,53))
		var transcript := global_rect(game,Rect2(12,690,808,48))
		check(not global.intersects(task),label+" task rail")
		check(not global.intersects(transcript),label+" transcript rail")
	check(true,label+" no visible controls overlapping")

func _run() -> void:
	for path: String in FILES:
		if FileAccess.file_exists(path):
			backup[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	root.size = Vector2i(1600,800)
	var game: Variant = Scene.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.ui.set_reduced_motion(true)
	var radio: Variant = game.get_node("Radio")
	var presenter: Variant = game.get_node("RadioPresentation")
	check(not presenter.visible and presenter.get_display_state().is_empty(),"silent menu contains no portrait")
	game.open_menu_page("training")
	game.choose_mode(false)
	presenter.sync_from_radio(0.1)
	check(radio._voice.playing,"actual initial transmission")
	check(presenter.visible and presenter.get_display_state().speaker_id == "commander","map briefing commander portrait")
	check(presenter.get_display_state().text == radio.get_speech_state().text,"synchronized exact audio caption")
	check(presenter.get_display_state().path == radio.get_speech_state().path,"synchronized actual path")
	check(not presenter.caption_lines().is_empty(),"briefing text wraps")

	# Existing scenario, objective and input overlays are independent of the
	# portrait rail at common screen sizes. Native controls remain usable.
	for size: Vector2i in [Vector2i(1600,800),Vector2i(1280,720),Vector2i(1920,1080),Vector2i(960,540)]:
		root.size = size
		await process_frame
		game.resize()
		presenter.sync_from_radio(0.1)
		controls_do_not_overlap(game,presenter,str(size))
	check(not presenter is Control,"portrait is not an input-consuming Control")
	# Check the actual shipped transcript manifest in both portrait sizes,
	# using the same real Godot font measurement as the renderer.
	var count := 0
	for path: String in Transcripts.LINES:
		var pair: Array = Transcripts.LINES[path]
		check(Presenter.PORTRAIT_TEXTURES.has(pair[0]),"known portrait for "+path)
		for compact: bool in [false,true]:
			presenter._small_portrait = compact
			var lines: PackedStringArray = presenter._wrap(str(pair[1]),13)
			check(lines.size() <= 3,"complete caption fits "+path)
		count += 1
	presenter._small_portrait = false
	presenter._prepare_caption()
	check(count >= 50,"all actual radio transcripts exercised")

	game.paused = true
	presenter.sync_from_radio(0.0)
	check(not presenter.visible,"pause hides live portrait to clear modal")
	game.paused = false
	game.show_help = true
	presenter.sync_from_radio(0.0)
	check(presenter.visible,"non-modal help preserves live portrait")
	game.show_help = false
	presenter.sync_from_radio(0.0)
	check(presenter.visible,"still-active speech returns after help")

	# Force a different actual queued line through Radio. Never synthesize UI
	# state or show the face of a merely scheduled (not playing) speaker.
	radio._speak("res://audio/announcer/context_training_intro.ogg",radio.Priority.BRIEFING,true)
	presenter.sync_from_radio(0.1)
	check(presenter.visible and presenter.get_display_state().speaker_id == "instructor","training narrator portrait")
	radio._speak("res://audio/radio/mg_nest_a.ogg",radio.Priority.REPLY)
	presenter.sync_from_radio(0.1)
	check(presenter.visible and presenter.get_display_state().speaker_id == "operator","reply replaces face immediately")
	check(presenter.get_display_state().path == radio.get_speech_state().path,"map-substituted audio path exact")
	game.open_audio_settings()
	presenter.sync_from_radio(0.0)
	check(not presenter.visible,"exclusive audio settings suppress portrait")
	game.audio_dialog.hide()
	presenter.sync_from_radio(0.0)
	check(presenter.visible,"actual speech visible again after settings")
	check(radio.set_audio_setting("voice",0),"mute saves")
	check(not presenter.visible and presenter.get_display_state().is_empty(),"mute immediately hides, not just faces")
	check(radio.set_audio_setting("voice",100),"unmute saves")
	presenter.sync_from_radio(0.0)
	check(not presenter.visible,"unmute does not revive stale face")

	radio._briefing_queue.clear()
	radio._pending = ""
	radio._speak("res://audio/announcer/context_progress_1.ogg",radio.Priority.BRIEFING,true)
	presenter.sync_from_radio(0.1)
	check(presenter.visible and presenter._entrance == 1.0,"reduced animation snaps appearance")
	var seconds := float(radio.get_speech_state().seconds)
	await create_timer(seconds+0.5).timeout
	presenter.sync_from_radio(0)
	check(radio.get_speech_state().is_empty() and not presenter.visible,"natural clip completion removes portrait")
	radio._speak("res://audio/announcer/context_training_intro.ogg",radio.Priority.BRIEFING,true)
	presenter.sync_from_radio(0)
	check(presenter.visible,"another valid actual line visible")
	game.open_menu()
	presenter.sync_from_radio(0)
	check(not presenter.visible and presenter.get_display_state().is_empty(),"menu transition removes portrait")
	radio.preview_audio("voice")
	presenter.sync_from_radio(0.1)
	check(not presenter.visible,"menu volume preview has no commander portrait")
	game.open_menu_page("campaign")
	game.choose_mode(false)
	game.finish(true)
	await create_timer(0.9).timeout
	presenter.sync_from_radio(0.1)
	check(presenter.visible and radio.get_speech_state().path.ends_with("context_story_victory.ogg"),"actual victory narration visible below report")
	controls_do_not_overlap(game,presenter,"story report")
	game.open_menu()
	presenter.sync_from_radio(0)
	check(not presenter.visible,"return to menu after outcome clears")
	check(presenter.get_display_state().is_empty(),"no stale portrait after story victory")
	game.queue_free()
	await create_timer(0.3).timeout
	for path: String in FILES:
		if backup.has(path):
			var file := FileAccess.open(path,FileAccess.WRITE)
			if file:
				file.store_buffer(backup[path])
				file.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("Radio presentation: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
