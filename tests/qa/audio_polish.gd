# Actual main.tscn integration: friendly cues, no echoed commands, mute and cancellation.
extends SceneTree

const Radio := preload("res://scripts/audio/radio.gd")
const Parser := preload("res://scripts/voice/parser.gd")
const Transcripts := preload("res://scripts/audio/radio_transcripts.gd")
const Scene := preload("res://scenes/main.tscn")
const FILES := ["user://audio_settings.cfg","user://campaign.cfg","user://ui.cfg"]
const PHRASES := ["Хорошая работа.","Ещё один этап позади.","Есть время перевести дух.",
	"Мы на связи. Всё идёт по плану.","Новая глава истории. Запись открыта.",
	"Это учебный полигон. Здесь можно пробовать без спешки.","Зачёт получен. Хорошая работа!",
	"Особый этап. Вся команда рядом.","Связь с командой сохранена. Последний этап.",
	"Задание выполнено. Новая запись в архиве.","Этот этап остаётся доступным. Можно попытаться снова."]
var backup := {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for path: String in FILES:
		if FileAccess.file_exists(path):
			backup[path] = FileAccess.get_file_as_bytes(path)
			DirAccess.remove_absolute(path)
	var parser := Parser.new()
	for i: int in Radio.CONTEXT_CUES.size():
		var path := "res://audio/announcer/context_%s.ogg" % Radio.CONTEXT_CUES[i]
		var stream: AudioStream = load(path)
		assert(stream and stream.get_length() > .2 and stream.get_length() <= 5.0, path)
		# Even the exact speech text must not be interpreted as a game instruction.
		assert(parser.parse_utterance(PHRASES[i],"river",true).is_empty(), PHRASES[i])
	for path: String in Transcripts.LINES:
		if path.contains("/wave_") or path in ["res://audio/announcer/formation_bcqrsv.ogg","res://audio/announcer/formation_bdhrsy.ogg","res://audio/announcer/formation_dimtvz.ogg"]:
			var speech: AudioStream = load(path)
			assert(speech and speech.get_length() > .2)
			assert(parser.parse_utterance(Transcripts.LINES[path][1],"river",true).is_empty(),path+" echo guard")
	var game: Variant = Scene.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	var radio: Variant = game.get_node("Radio")
	game.open_menu_page("campaign")
	game.choose_mode(false)
	assert(game.active_mission == "relay")
	assert(radio._voice.playing and radio._voice.stream.resource_path.ends_with("map_river.ogg"))
	assert(radio._briefing_queue.back().ends_with("context_story_intro.ogg"))
	var initial_queue: Array = radio._briefing_queue.duplicate()
	# Actual tower construction during preparation must NOT interrupt the
	# commander or delete the upcoming list of enemies.
	var first_cell: String = game.active_build_slots.keys()[0]
	var second_cell: String = game.active_build_slots.keys()[1]
	game.order({"action":"build","target":first_cell,"tower_type":"mg_nest","ability_name":""})
	assert(game.towers.has(first_cell))
	assert(radio._voice.stream.resource_path.ends_with("map_river.ogg") and radio._briefing_queue == initial_queue)
	game.order({"action":"build","target":second_cell,"tower_type":"mortar","ability_name":""})
	assert(game.towers.has(second_cell) and radio._pending == "mortar")
	assert(radio._briefing_queue == initial_queue)
	await radio._voice.finished
	assert(radio._voice.playing and radio._voice.stream.resource_path.contains("formation_") and radio._pending == "mortar")
	var queued_after_formation: Array = radio._briefing_queue.duplicate()
	game.wave_briefing.emit(1)
	radio._on_voice_finished() # A stale completion during a replacement is harmless.
	assert(radio._briefing_queue == queued_after_formation and radio._voice.playing)
	# On manual wave start, obsolete briefings are dropped; the single last
	# routine acknowledgment can finish, never restarting a stale briefing.
	game.start_wave()
	assert(radio._briefing_queue.is_empty() and radio._voice.stream.resource_path.ends_with("mortar_a.ogg"))
	await radio._voice.finished
	assert(not radio._voice.playing)
	game.wave_cleared.emit(2)
	game.wave_briefing.emit(3)
	assert(radio._voice.stream.resource_path.contains("wave_notice_"))
	assert(radio._briefing_queue.size() == 2 and radio._briefing_queue[0].contains("formation_") and radio._briefing_queue[1].contains("context_progress_"))
	# Speech mute must immediately cancel current and queued speech, while
	# retaining the visual composition and leaving music audible.
	var caption: String = radio.get_briefing_caption()
	assert(radio.set_audio_setting("voice",0))
	assert(not radio._voice.playing and radio._briefing_queue.is_empty() and radio.get_briefing_caption() == caption)
	await create_timer(.4).timeout
	assert(is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("FinaleAlarm"))))
	assert(radio.set_audio_setting("voice",100) and not radio._voice.playing)
	game.wave_briefing.emit(4)
	assert(radio._voice.playing)
	game.paused = true
	radio.preview_audio("voice")
	assert(radio._previewing and radio._voice.stream.resource_path.ends_with("test.ogg"))
	radio.preview_audio("voice")
	assert(radio._previewing)
	game.wave_started.emit(4)
	assert(not radio._previewing and not radio._voice.playing)
	game.paused = false
	# A real early loss used to play only the cutoff. It now gets an encouraging
	# retry line; an immediate menu transition cancels the delayed/channel audio.
	game.finish(false)
	await create_timer(.5).timeout
	assert(radio._voice.playing and radio._voice.stream.resource_path.ends_with("context_retry.ogg"))
	game.open_menu()
	assert(not radio._voice.playing and radio._hq.playing)
	game.open_menu_page("training")
	game.choose_mode(false)
	assert(not game.practice_mode.is_empty())
	assert(radio._briefing_queue.back().ends_with("context_training_intro.ogg"))
	assert(radio.announce_context("training_done"))
	assert(radio._briefing_queue.back().ends_with("context_training_done.ogg"))
	assert(not radio.announce_context("training_done") and not radio.announce_context("untrusted_path"))
	game.start_wave()
	assert(radio._briefing_queue.is_empty() and not radio._voice.playing)
	game.finish(false)
	game.restart()
	await create_timer(.5).timeout
	assert(not radio._ended and not radio._voice.stream.resource_path.ends_with("context_retry.ogg"))
	game.open_menu()
	game.open_menu_page("campaign")
	game.choose_mode(false)
	game.finish(true)
	await create_timer(.8).timeout
	assert(radio._voice.playing and radio._voice.stream.resource_path.ends_with("context_story_victory.ogg"))
	game.open_menu()
	assert(not radio._voice.playing and radio._hq.playing and not radio._battle.playing)
	game.queue_free()
	await create_timer(.5).timeout
	for path: String in FILES:
		if backup.has(path):
			var file := FileAccess.open(path,FileAccess.WRITE)
			assert(file != null)
			file.store_buffer(backup[path])
			file.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("PASS audio polish: 11 context and 12 new briefing neural clips, parser echo guards, uninterrupted prep narration, actual campaign/training, mute, preview, early loss, restart and win")
	quit()
