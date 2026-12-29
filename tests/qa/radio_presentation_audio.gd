# Speech portraits are driven by actual audio, not a guessed duration.
extends SceneTree

const Radio := preload("res://scripts/audio/radio.gd")
const Transcripts := preload("res://scripts/audio/radio_transcripts.gd")
const Scene := preload("res://scenes/main.tscn")
const FILES := ["user://audio_settings.cfg", "user://campaign.cfg", "user://ui.cfg"]

var backup := {}
var changes: Array[Dictionary] = []
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	for path: String in FILES:
		if FileAccess.file_exists(path):
			backup[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	var durations: Array[float] = []
	for kind: String in ["menu", "hq", "battle"]:
		var path := "res://audio/score/%s.ogg" % kind
		var track := load(path) as AudioStreamOggVorbis
		check(track != null, path+" must decode")
		if track:
			durations.append(track.get_length())
			check(track.get_length() > 45.0 and track.get_length() < 60.0, path+" loop length")
		check(FileAccess.get_file_as_bytes(path).size() < 700000, path+" compact")
	check(durations.size() == 3 and absf(durations[1]-durations[2]) < .001, "HQ/battle sync")
	var clips := 0
	for path: String in Transcripts.LINES:
		var data: Array = Transcripts.LINES[path]
		var clip := load(path) as AudioStream
		check(clip != null and clip.get_length() > 0, path+" actual original speech resource")
		check(data.size() == 2 and Transcripts.SPEAKERS.has(data[0]) and not str(data[1]).is_empty(), path+" exact caption")
		clips += 1

	var game: Variant = Scene.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	var radio: Variant = game.get_node("Radio")
	radio.speech_changed.connect(func(info: Dictionary) -> void: changes.append(info.duplicate()))
	var radio_bus := AudioServer.get_bus_index("Radio")
	var comms_bus := AudioServer.get_bus_index("Comms")
	check(radio_bus >= 0 and comms_bus >= 0, "radio filter buses")
	for bus: int in [radio_bus,comms_bus]:
		check(AudioServer.get_bus_send(bus) == &"Voice", "radio mixer route")
		check(AudioServer.get_bus_effect_count(bus) == 3, "high-pass + low-pass + compressor")
		check(AudioServer.get_bus_effect(bus,0) is AudioEffectHighPassFilter, "high-pass")
		check(AudioServer.get_bus_effect(bus,1) is AudioEffectLowPassFilter, "low-pass")
		check(AudioServer.get_bus_effect(bus,2) is AudioEffectCompressor, "compressor")

	check(radio._menu_mode and radio._hq.playing and radio._hq.stream == radio._menu_source, "main menu uses separate dedicated score")
	check(not radio._battle.playing and radio.get_speech_state().is_empty(), "menu has no active commander")
	game.open_menu()
	check(radio._hq.playing and radio._hq.stream.loop and radio._menu_mode, "repeat menu keeps music")
	game.open_menu_page("training")
	game.choose_mode(false)
	check(not radio._menu_mode and radio._hq.stream == radio._hq_match_source and radio._hq.playing and radio._battle.playing, "HQ and battle score loaded")
	check(radio._hq.stream.loop and radio._battle.stream.loop, "battle layers loop")
	var state: Dictionary = radio.get_speech_state()
	check(state.get("speaker_id") == "commander" and state.get("text") == Transcripts.LINES[state.path][1], "actual map introduction")
	check(state.get("path","").ends_with("map_river.ogg") and state.seconds > 0, "actual active stream metadata")
	check(radio._carrier.playing and radio._carrier.stream.loop and radio._voice.bus == &"Comms", "briefing filtered, light carrier")
	state.text = "changed by a consumer"
	check(radio.get_speech_state().text != state.text, "returned snapshot cannot mutate actual state")
	await create_timer(.2).timeout
	state = radio.get_speech_state()
	check(not state.is_empty() and state.position >= 0.0 and state.position <= state.seconds, "actual playback position")
	# Natural turn from map introduction to the formation. No empty portrait
	# event or click between the two briefing fragments.
	var before := changes.size()
	await radio._voice.finished
	state = radio.get_speech_state()
	check(state.get("path","").contains("formation_") and state.get("speaker_id") == "commander", "natural next speech")
	check(changes.size() == before + 1 and not changes.back().is_empty(), "no blank between briefing fragments")
	check(not radio._radio_open.playing and radio._carrier.playing, "no relay click mid-briefing")
	game.start_wave()
	check(radio.get_speech_state().is_empty() and not radio._carrier.playing and not radio._radio_open.playing, "wave start cancels portrait/static")
	check(changes.back().is_empty(), "empty state emitted on cancellation")
	check(radio.announce_context("training_done"), "training completion context")
	state = radio.get_speech_state()
	check(state.get("speaker_id") == "instructor" and state.get("text") == "Зачёт получен. Хорошая работа!", "instructor portrait")
	check(radio.set_audio_setting("voice",0.0) and radio.get_speech_state().is_empty() and not radio._carrier.playing, "mute cancels voice/portrait/carrier")
	check(radio.set_audio_setting("voice",100.0) and radio.get_speech_state().is_empty(), "unmute does not resume a stale line")

	# Actual game confirmation uses operator role and narrow-band treatment.
	radio._on_command_executed({"action":"build","target":"bridge","tower_type":"mg_nest","ability_name":""})
	state = radio.get_speech_state()
	check(state.get("speaker_id") == "operator" and state.get("text") == "Пулемёт готов.", "real confirmation caption")
	check(radio._voice.bus == &"Radio" and radio._carrier.playing, "narrow radio sound")
	await radio._voice.finished
	check(radio.get_speech_state().is_empty() and not radio._carrier.playing, "natural finish hides")
	check(changes.back().is_empty(), "empty state natural finish")
	game.open_menu()
	check(radio._menu_mode and radio._hq.stream == radio._menu_source and radio.get_speech_state().is_empty(), "back to menu, no stale portrait")
	radio.preview_audio("voice")
	check(radio.get_speech_state().get("speaker_id") == "operator", "settings voice preview role")
	game.open_menu()
	check(radio.get_speech_state().is_empty() and not radio._carrier.playing and radio._hq.playing, "reopen menu cancels preview, continues score")
	game.queue_free()
	await create_timer(.45).timeout
	for path: String in FILES:
		if backup.has(path):
			var file := FileAccess.open(path,FileAccess.WRITE)
			if file:
				file.store_buffer(backup[path])
				file.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if failures == 0:
		print("PASS radio presentation audio: ",clips," actual captions; three loops, mixer, role/clip spans, mute, cancellation and natural transitions")
	else:
		print("Radio presentation audio failures: ",failures)
	quit(int(failures > 0))
