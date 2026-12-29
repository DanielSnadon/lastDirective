extends Node

signal briefing_changed(text: String)
## Emitted only for a real speech stream, not for queued narration.
signal speech_changed(info: Dictionary)
const Transcripts := preload("res://scripts/audio/radio_transcripts.gd")
var _speech_info: Dictionary = {}
const SETTINGS_PATH := "user://audio_settings.cfg"
const DEFAULT_LEVELS := {"master":100.0,"music":100.0,"voice":100.0,"sfx":100.0,"mute":false,"soundtrack":"horizon"}
const SOUNDTRACKS := {
	"horizon":{"label":"Смена караула · оригинал","description":"Строгий оркестровый марш, 116 BPM.","directory":"res://audio/score/"},
	"iron":{"label":"Стальной горизонт","description":"Ритмичный гибридный саундтрек с медью и струнными, 128 BPM.","directory":"res://audio/score/iron/"},
	"north":{"label":"Северный дозор","description":"Суровая кинематографическая инструментальная тема, 104 BPM.","directory":"res://audio/score/north/"}
}
const BOSS_CODES := ["X","Y","Z","Q"]
const WAVE_NOTICE_COUNT := 6
const WAVE_INTRO_PREFIX := "res://audio/announcer/wave_"
const LEVEL_BUSES := {"master":"Master","music":"Music","voice":"Voice","sfx":"SFX"}
var _audio_settings: Dictionary = DEFAULT_LEVELS.duplicate()
var _briefing_caption := ""
var _briefing_queue: Array[String] = []
var _briefing_index := 0
var _last_clear_index := 0
var _context_seen: Dictionary = {}
var _previewing := false
const CONTEXT_CUES := ["progress_1","progress_2","progress_3","progress_4","story_intro",
	"training_intro","training_done","boss","final","story_victory","retry"]

const MAP_ROTATION := ["river","port","canyon","tundra","marsh","forest","station","quarry","islands","ridge"]
const TOWERS := ["mg_nest", "mortar", "aa_gun", "at_gun", "radar_tower", "tesla", "sniper"]
const ABILITIES := ["airstrike", "artillery", "emp_flare"]

enum Priority { IDLE, BRIEFING, REPLY, PHASE, OUTCOME }

var _priority := Priority.IDLE
var _map_id := "river"
var _urgent := false
var _phase := ""
var _ended := false
var _ending: Tween
var _squelch := AudioStreamPlayer.new()
var _carrier := AudioStreamPlayer.new()
var _radio_open := AudioStreamPlayer.new()
var _skill := AudioStreamPlayer.new()
var _effects := AudioStreamPlayer.new()
@export_range(-60.0, 0.0) var music_db: float = -14.0:
	set(value):
		music_db = value
		_mix_score()

var _hq := AudioStreamPlayer.new()
var _battle := AudioStreamPlayer.new()
var _menu_mode := false
var _soundtrack_id := "horizon"
var _audition := AudioStreamPlayer.new()
var _hq_match_source: AudioStreamOggVorbis
var _menu_source: AudioStreamOggVorbis
var _fade: Tween
var _blend := 0.0
var _boost := 0.0
var _attenuation := 0.0
var _voice := AudioStreamPlayer.new()
var _alarm := AudioStreamPlayer.new()
var _pending := ""
var _next_b: Dictionary = {}
var _rise: Tween
var _duck: Tween
var _ducked := false


func _ready() -> void:
	for bus: String in ["Voice", "SFX", "Music", "Radio", "Comms", "FinaleAlarm"]:
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
		AudioServer.set_bus_send(index, "Voice" if bus in ["Radio","Comms"] else "Master")
		if bus == "FinaleAlarm":
			AudioServer.set_bus_send(index, &"Music")
		elif bus in ["Radio","Comms"]:
			# Briefing and story speech receive the lighter transmission,
			# short operator replies the narrower radio band. Keep consonants.
			var high := AudioEffectHighPassFilter.new()
			high.cutoff_hz = 300.0 if bus == "Radio" else 185.0
			var low := AudioEffectLowPassFilter.new()
			low.cutoff_hz = 3400.0 if bus == "Radio" else 4600.0
			var compression := AudioEffectCompressor.new()
			compression.threshold = -23.0
			compression.ratio = 3.0 if bus == "Radio" else 2.2
			compression.gain = 1.5
			AudioServer.add_bus_effect(index, high)
			AudioServer.add_bus_effect(index, low)
			AudioServer.add_bus_effect(index, compression)
		elif bus == "SFX":
			var duck := AudioEffectCompressor.new()
			duck.sidechain = &"Voice"
			duck.threshold = -26.0
			duck.ratio = 5.0
			AudioServer.add_bus_effect(index, duck)
	_voice.bus = &"Radio"
	_voice.finished.connect(_on_voice_finished)
	# These three short communication textures follow the speech mixer.
	_squelch.bus = &"Voice"
	_squelch.volume_db = -19.0
	_squelch.stream = preload("res://audio/dispatch/squelch.ogg")
	add_child(_squelch)
	_carrier.bus = &"Comms"
	_carrier.volume_db = -22.5
	_carrier.stream = _loop_source(preload("res://audio/dispatch/radio_carrier.ogg"))
	add_child(_carrier)
	_radio_open.bus = &"Comms"
	_radio_open.volume_db = -17.5
	_radio_open.stream = preload("res://audio/dispatch/radio_open.ogg")
	add_child(_radio_open)
	add_child(_voice)
	_alarm.bus = &"FinaleAlarm"
	var loop := preload("res://audio/finale.ogg").duplicate() as AudioStreamOggVorbis
	loop.loop = true
	_alarm.stream = loop
	add_child(_alarm)
	_effects.bus = &"SFX"
	add_child(_effects)
	_skill.bus = &"SFX"
	add_child(_skill)
	_prepare_layer(_hq, preload("res://audio/score/hq.ogg"))
	_hq_match_source = _hq.stream as AudioStreamOggVorbis
	_menu_source = _loop_source(preload("res://audio/score/menu.ogg"))
	_prepare_layer(_battle, preload("res://audio/score/battle.ogg"))
	_audition.bus = &"Music"
	_audition.process_mode = Node.PROCESS_MODE_ALWAYS
	_audition.finished.connect(stop_music_preview)
	add_child(_audition)
	_load_audio_settings()


func get_audio_settings() -> Dictionary:
	return _audio_settings.duplicate()


func get_soundtrack_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for id: String in SOUNDTRACKS:
		var available := _soundtrack_exists(id)
		options.append({"id":id,"label":SOUNDTRACKS[id].label,"description":SOUNDTRACKS[id].description,
			"available":available,"selected":id == _soundtrack_id})
	return options


func _soundtrack_exists(id: String) -> bool:
	if not SOUNDTRACKS.has(id):
		return false
	for kind: String in ["menu","hq","battle"]:
		if not ResourceLoader.exists(SOUNDTRACKS[id].directory+kind+".ogg","AudioStreamOggVorbis"):
			return false
	return true


func _install_score(id: String) -> bool:
	if id == _soundtrack_id:
		return true
	if not _soundtrack_exists(id):
		return false
	var directory: String = SOUNDTRACKS[id].directory
	# Load all three together before replacing active music. No partly installed pack.
	var menu: AudioStreamOggVorbis = load(directory+"menu.ogg") as AudioStreamOggVorbis
	var hq: AudioStreamOggVorbis = load(directory+"hq.ogg") as AudioStreamOggVorbis
	var battle: AudioStreamOggVorbis = load(directory+"battle.ogg") as AudioStreamOggVorbis
	if not menu or not hq or not battle or absf(hq.get_length()-battle.get_length()) > .001:
		return false
	stop_music_preview()
	var restart_hq := _hq.playing
	var restart_battle := _battle.playing
	_hq.stop()
	_battle.stop()
	_menu_source = _loop_source(menu)
	_hq_match_source = _loop_source(hq)
	_hq.stream = _menu_source if _menu_mode else _hq_match_source
	_battle.stream = _loop_source(battle)
	_soundtrack_id = id
	# Preserve mixer blend, duck, phase and finale; only the selected score
	# starts from its beginning, with both field layers synchronized.
	if restart_hq:
		_hq.play()
	if restart_battle:
		_battle.play()
	_mix_score()
	return true


func _load_audio_settings() -> void:
	var cfg := ConfigFile.new()
	_audio_settings = DEFAULT_LEVELS.duplicate()
	if cfg.load(SETTINGS_PATH) == OK:
		for key: String in DEFAULT_LEVELS:
			var value: Variant = cfg.get_value("mix", key, DEFAULT_LEVELS[key])
			if key == "mute":
				if value is bool:
					_audio_settings[key] = value
			elif key == "soundtrack":
				if value is String and _install_score(value):
					_audio_settings[key] = value
			elif (value is float or value is int) and is_finite(float(value)):
				_audio_settings[key] = clampf(float(value), 0.0, 100.0)
	_apply_audio_settings()


func set_audio_setting(key: String, value: Variant) -> bool:
	if not DEFAULT_LEVELS.has(key):
		return false
	if key == "mute":
		if not value is bool:
			return false
		_audio_settings[key] = value
	elif key == "soundtrack":
		if not value is String or not _install_score(value):
			return false
		_audio_settings[key] = value
	else:
		if (not value is float and not value is int) or not is_finite(float(value)):
			return false
		_audio_settings[key] = clampf(float(value), 0.0, 100.0)
	_apply_audio_settings()
	var cfg := ConfigFile.new()
	for name: String in DEFAULT_LEVELS:
		cfg.set_value("mix", name, _audio_settings[name])
	var result := cfg.save(SETTINGS_PATH)
	if result != OK:
		push_warning("Не удалось сохранить настройки звука: %s" % error_string(result))
	return result == OK


func _apply_audio_settings() -> void:
	for key: String in LEVEL_BUSES:
		var bus := AudioServer.get_bus_index(LEVEL_BUSES[key])
		if bus < 0:
			continue
		var percent: float = _audio_settings[key]
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.0001,percent / 100.0)))
		AudioServer.set_bus_mute(bus, percent <= 0.0 or (key == "master" and _audio_settings.mute))
	if is_node_ready():
		if _audio_settings.music <= 0.0 or _audio_settings.master <= 0.0 or _audio_settings.mute:
			stop_music_preview()
		if not _can_speak():
			# Turning speech off must not leave a half-finished phrase to resume later.
			_drop_voice()
		else:
			_duck_alarm((not _ended and _voice.playing) or _phase == "last_directive")


func _can_speak() -> bool:
	return _audio_settings.voice > 0.0 and _audio_settings.master > 0.0 and not _audio_settings.mute


func _drop_voice() -> void:
	_voice.stop()
	_clear_speech()
	_squelch.stop()
	_previewing = false
	_priority = Priority.IDLE
	_pending = ""
	_briefing_queue.clear()
	_duck_alarm(false)


func preview_audio(kind: String) -> void:
	# One channel for narration/feedback, even when testing sound preferences.
	match kind:
		"voice":
			if not _can_speak() or _previewing:
				return
			var controller := get_parent()
			var settings_pause := _ended or (controller and "paused" in controller and bool(controller.get("paused")))
			if not _voice.playing or (settings_pause and _priority < Priority.PHASE):
				_drop_voice()
				_speak("res://audio/announcer/test.ogg", Priority.REPLY, true)
				_previewing = _voice.playing
		"sfx":
			_effect(preload("res://audio/dispatch/preview.ogg"))
		"music":
			preview_music("menu")


func preview_music(kind: String = "menu") -> bool:
	if kind not in ["menu","hq","battle"] or _audio_settings.music <= 0.0 or _audio_settings.master <= 0.0 or _audio_settings.mute:
		return false
	# A menu theme can simply restart its normal playback. Other selections
	# use a separate audition player, not an extra gameplay layer.
	if _menu_mode and kind == "menu":
		stop_music_preview()
		_hq.play(0.0)
		return true
	var source: AudioStreamOggVorbis = _menu_source if kind == "menu" else (_hq_match_source if kind == "hq" else _battle.stream as AudioStreamOggVorbis)
	stop_music_preview()
	var clip := source.duplicate() as AudioStreamOggVorbis
	clip.loop = false
	_audition.stream = clip
	_audition.play(0.0)
	_mix_score()
	return _audition.playing


func stop_music_preview() -> void:
	if _audition.playing:
		_audition.stop()
	_mix_score()


func get_briefing_caption() -> String:
	return _briefing_caption


func _set_caption(value: String) -> void:
	if value != _briefing_caption:
		_briefing_caption = value
		briefing_changed.emit(value)


## Actual audio-driven portrait/caption snapshot. Never includes queued clips.
func get_speech_state() -> Dictionary:
	if not _voice.playing or _speech_info.is_empty() or not _can_speak():
		return {}
	var info := _speech_info.duplicate()
	info.position = clampf(_voice.get_playback_position(),0.0,float(info.seconds))
	return info


func _publish_speech(path: String) -> void:
	var line: Array = Transcripts.LINES.get(path,["commander",""])
	var id: String = line[0]
	_speech_info = {
		"speaker_id":id, "speaker":Transcripts.SPEAKERS.get(id,"Радиосвязь"),
		"text":str(line[1]), "path":path, "seconds":_voice.stream.get_length()
	}
	speech_changed.emit(get_speech_state())


func _clear_speech() -> void:
	var had_line := not _speech_info.is_empty()
	_speech_info = {}
	_carrier.stop()
	_radio_open.stop()
	if had_line:
		speech_changed.emit({})


func _loop_source(source: AudioStreamOggVorbis) -> AudioStreamOggVorbis:
	var loop := source.duplicate() as AudioStreamOggVorbis
	loop.loop = true
	return loop


func _prepare_layer(player: AudioStreamPlayer, source: AudioStreamOggVorbis) -> void:
	player.bus = &"Music"
	player.stream = _loop_source(source)
	add_child(player)


func _mix_score() -> void:
	if not is_node_ready():
		return
	var gain := 0.0 if music_db <= -60.0 else db_to_linear(music_db + _attenuation + _boost)
	var field_gain := 0.0 if _audition.playing else gain
	_hq.volume_db = linear_to_db(maxf(0.00001, field_gain * cos(_blend * PI / 2.0)))
	_battle.volume_db = linear_to_db(maxf(0.00001, field_gain * sin(_blend * PI / 2.0)))
	var audition_gain := 0.0 if music_db <= -60.0 else db_to_linear(music_db+_attenuation)
	_audition.volume_db = linear_to_db(maxf(0.00001,audition_gain))
	var alarm_bus := AudioServer.get_bus_index(&"FinaleAlarm")
	if alarm_bus >= 0:
		AudioServer.set_bus_mute(alarm_bus,_audition.playing)


func _crossfade(target: float, boost: float = 0.0) -> void:
	if _ended:
		return
	if _fade:
		_fade.kill()
	_fade = create_tween().set_ignore_time_scale(true)
	_fade.tween_method(_set_mix.bind(_blend, target, _boost, boost), 0.0, 1.0, 1.5)


func _set_mix(t: float, start: float, target: float, initial_db: float, end_db: float) -> void:
	_blend = lerpf(start, target, t)
	_boost = lerpf(initial_db, end_db, t)
	_mix_score()


func _on_menu_opened() -> void:
	if _ended and _menu_mode and _hq.playing:
		stop_music_preview()
		# Don't restart the score while navigating the menu, but do cancel
		# an unfinished preview when the menu is explicitly reopened.
		if _voice.playing:
			_drop_voice()
		return
	_stop_all()
	_ended = true
	_menu_mode = true
	_hq.stream = _menu_source
	_hq.process_mode = Node.PROCESS_MODE_ALWAYS
	_mix_score()
	_hq.play()


func _on_tower_skill_ready(slot_id: String) -> void:
	if not _ended and not slot_id.is_empty():
		_skill.stream = preload("res://audio/dispatch/skill_ready.wav")
		_skill.play()


func _on_tower_skill_used(slot_id: String, _tower_type: String) -> void:
	if not _ended and not slot_id.is_empty():
		_skill.stream = preload("res://audio/dispatch/skill_used.wav")
		_skill.play()


func _on_map_changed(map_id: String) -> void:
	_stop_all()
	_hq.stream = _hq_match_source
	_hq.process_mode = Node.PROCESS_MODE_INHERIT
	_map_id = map_id
	_ended = false
	_mix_score()
	_hq.play()
	_battle.play()


func _context_path(cue: String) -> String:
	if not CONTEXT_CUES.has(cue):
		return ""
	var path := "res://audio/announcer/context_%s.ogg" % cue
	return path if ResourceLoader.exists(path) else ""


func _append_context(cue: String, budget: float = 8.5) -> void:
	# Essential composition always precedes commentary; don't use the whole
	# preparation period for voice, even for long/modded enemy lists.
	var path := _context_path(cue)
	if path.is_empty():
		return
	if _clip_seconds(_briefing_queue) + _clip_seconds([path]) <= budget:
		_briefing_queue.append(path)


func _clip_seconds(paths: Array) -> float:
	var seconds := 0.0
	for clip: String in paths:
		if ResourceLoader.exists(clip):
			var stream := load(clip) as AudioStream
			if stream:
				seconds += stream.get_length()
	return seconds


func _wave_intro(index: int, is_boss: bool, is_final: bool) -> String:
	# A map-independent voice pool rotates without repeating on consecutive
	# ordinary waves. Different maps start at different points in the pool.
	var offset := maxi(0,MAP_ROTATION.find(_map_id))
	if is_final:
		return WAVE_INTRO_PREFIX + "final.ogg"
	if is_boss:
		return WAVE_INTRO_PREFIX + "special_%d.ogg" % (1+(index+offset)%2)
	return WAVE_INTRO_PREFIX + "notice_%d.ogg" % (1+(index+offset)%WAVE_NOTICE_COUNT)


func announce_context(cue: String) -> bool:
	# The tutorial completion callback may occur while the composition is
	# already being announced. Queue once, never interrupt it or the finale.
	if cue != "training_done" or _ended or _phase in ["last_stand","last_directive","victory","defeat"] or not _can_speak():
		return false
	if _context_seen.has(cue):
		return false
	var path := _context_path(cue)
	if path.is_empty():
		return false
	_context_seen[cue] = true
	if _voice.playing:
		_briefing_queue.append(path)
	else:
		_speak(path, Priority.BRIEFING, true)
	return true


func _on_wave_briefing(index: int) -> void:
	if _ended or index < 1 or index == _briefing_index:
		return
	_crossfade(0.0)
	_briefing_index = index
	_briefing_queue.clear()
	# Every fresh match (including practice, duel and cooperative play) gets
	# one real opening from the commander. This is independent of whether the
	# wave provider already has a composition, and never needs a second intro.
	if index == 1:
		var intro := "res://audio/announcer/map_%s.ogg" % _map_id
		if not ResourceLoader.exists(intro):
			intro = _context_path("progress_4")
		if not intro.is_empty():
			_briefing_queue.append(intro)
	var controller := get_parent()
	var wave: Variant = controller.get("wave") if controller and "wave" in controller else null
	if wave and wave.has_method("preview_codes"):
		var preview: Dictionary = wave.preview_codes(index)
		if preview.is_empty():
			if index == 1 and _can_speak() and not _voice.playing:
				_play_briefing()
			else:
				_briefing_queue.clear()
			return
		if wave.has_method("briefing"):
			_set_caption(wave.briefing(index))
		var codes: Array = preview.keys()
		codes.sort()
		var slug := ""
		for code: Variant in codes:
			slug += str(code).to_lower()
		var boss := false
		for code: String in BOSS_CODES:
			boss = boss or preview.has(code)
		var essential: Array[String] = []
		var formation := "res://audio/announcer/formation_%s.ogg" % slug
		if ResourceLoader.exists(formation):
			essential.append(formation)
		else:
			# Fallback for newly modded combinations: announce every known
			# enemy type independently. Never claim an unknown name aloud.
			essential.append("res://audio/announcer/incoming.ogg")
			for code: String in BOSS_CODES:
				if codes.has(code):
					codes.erase(code)
					codes.push_front(code)
			for code: Variant in codes:
				var path := "res://audio/announcer/enemy_%s.ogg" % str(code).to_lower()
				if ResourceLoader.exists(path):
					essential.append(path)
		var final_wave: bool = "limit" in wave and index == wave.limit
		# First wave has its own map introduction. Later waves get a
		# short varied lead-in unless the actual preparation clock is too
		# short (e.g. 2x speed). The real composition always takes priority.
		var budget := 7.4
		if index == 1:
			budget = 8.5
		elif "preparation" in wave and float(wave.preparation) > 0.0:
			var rate := maxf(1.0,float(controller.get("pace"))) if controller and "pace" in controller else 1.0
			budget = minf(8.5,float(wave.preparation)/rate-0.1)
		if index > 1:
			var prelude := _wave_intro(index,boss,final_wave)
			if ResourceLoader.exists(prelude) and _clip_seconds(essential)+_clip_seconds([prelude]) <= budget:
				_briefing_queue.append(prelude)
		_briefing_queue.append_array(essential)
		if boss:
			_effect(preload("res://audio/dispatch/boss.ogg"))
		elif index == 1:
			if controller and "practice_mode" in controller and not str(controller.get("practice_mode")).is_empty():
				_append_context("training_intro",budget)
			elif controller and "active_mission" in controller and not str(controller.get("active_mission")).is_empty():
				_append_context("story_intro",budget)
		elif final_wave:
			_append_context("final",budget)
		elif _last_clear_index == index - 1 and index % 3 == 0:
			var variant := 1 + (floori(index / 3.0) - 1 + MAP_ROTATION.find(_map_id) + 10) % 4
			_append_context("progress_%d" % variant,budget)
		if not _can_speak():
			_briefing_queue.clear()
		elif _priority == Priority.IDLE and not _voice.playing:
			_play_briefing()
		return
	# Legacy maps and isolated Radio tests retain the fallback cues.
	if _priority != Priority.IDLE or index > 12:
		return
	if index == 1 and not _briefing_queue.is_empty():
		_play_briefing()
		return
	_dispatch("brief_" + ("river" if index == 1 else str(mini(index,8))), Priority.BRIEFING)


func _play_briefing() -> void:
	while not _ended and not _briefing_queue.is_empty():
		var path: String = _briefing_queue.pop_front()
		if ResourceLoader.exists(path):
			_speak(path, Priority.BRIEFING, true)
			return
	_play_pending()


func _on_wave_started(_index: int) -> void:
	stop_music_preview()
	_crossfade(1.0)
	_briefing_queue.clear()
	_set_caption("")
	if _priority == Priority.BRIEFING or _previewing:
		_voice.stop()
		_clear_speech()
		_previewing = false
		_play_pending()


func _on_wave_cleared(index: int) -> void:
	if not _ended:
		_last_clear_index = index
		_effect(preload("res://audio/dispatch/wave_clear.ogg"))


func _on_urgent_changed(active: bool) -> void:
	_urgent = active and not _ended and _phase != "last_directive"


func _on_finale_phase_changed(phase: String) -> void:
	if _ended or phase == _phase or _phase in ["victory", "defeat"]:
		return
	_phase = phase
	if phase in ["victory", "defeat"]:
		_pending = ""
		_briefing_queue.clear()
		_set_caption("")
	elif phase in ["last_stand", "last_directive"]:
		_briefing_queue.clear()
		_set_caption("")
		_pending = ""
		if phase == "last_directive":
			_urgent = false
		_dispatch(phase, Priority.PHASE)


func _dispatch(cue: String, priority: Priority) -> void:
	_speak("res://audio/dispatch/%s.ogg" % cue, priority, cue == "last_directive")


func _speak(path: String, priority: Priority, clean: bool = false) -> void:
	if not _can_speak():
		_drop_voice()
		return
	if not ResourceLoader.exists(path):
		return
	var river_path := "res://audio/river/" + path.get_file()
	if _map_id == "river" and ResourceLoader.exists(river_path):
		path = river_path
	var stream := load(path) as AudioStream
	if not stream:
		return
	var transmitting := not _speech_info.is_empty()
	_previewing = false
	_squelch.stop()
	_voice.stop()
	_priority = priority
	_voice.bus = &"Comms" if clean else &"Radio"
	_voice.stream = stream
	if not _ended:
		_duck_alarm(true)
	_voice.play()
	if _voice.playing:
		if not _carrier.playing:
			_carrier.play()
		if not transmitting:
			_radio_open.play()
		_publish_speech(path)
	else:
		_clear_speech()


func _effect(sound: AudioStream) -> void:
	_effects.stream = sound
	_effects.play()


func _on_command_executed(command: Dictionary) -> void:
	if _ended or _phase in ["victory", "defeat"]:
		return
	for field: String in ["action", "target", "tower_type", "ability_name"]:
		if not command.get(field) is String:
			return
	if command.target.strip_edges().is_empty():
		return
	match command.action:
		"build":
			if command.tower_type not in TOWERS or command.ability_name != "":
				return
			_effect(preload("res://audio/dispatch/piece.ogg"))
			_pending = command.tower_type
		"ability":
			if command.ability_name not in ABILITIES or command.tower_type != "":
				return
			_pending = ("urgent_" if _urgent else "") + command.ability_name
		"upgrade":
			if command.tower_type != "" or command.ability_name != "":
				return
			_pending = "upgrade"
		_:
			return
	# The announcement matters more than a routine reply while preparing.
	# Keep the latest acknowledgement only; it cannot cut off the enemy
	# names. The construction SFX remains immediate.
	if not _voice.playing:
		if not _briefing_queue.is_empty():
			_play_briefing()
		else:
			_play_pending()


func _on_voice_finished() -> void:
	# A stale completion during a replacement must not cut off the new clip.
	if _voice.playing:
		return
	_previewing = false
	# One voice at a time; don't put a radio click between briefing fragments.
	if not _ended and not _briefing_queue.is_empty():
		_play_briefing()
		return
	if not _ended and _pending.is_empty() and _voice.bus == &"Radio":
		_squelch.play()
	if _pending.is_empty() or _ended:
		_clear_speech()
	_play_pending()


func _play_pending() -> void:
	_priority = Priority.IDLE
	if _ended:
		_clear_speech()
		return
	if _pending.is_empty():
		if not _voice.playing:
			_clear_speech()
		_duck_alarm(_phase == "last_directive")
		return
	var key := _pending
	_pending = ""
	if key.begins_with("urgent_"):
		_dispatch(key, Priority.REPLY)
		return
	var second: bool = _next_b.get(key, false)
	var path := "res://audio/radio/%s_%s.ogg" % [key, "b" if second else "a"]
	_speak(path, Priority.REPLY)
	_next_b[key] = not second


func _duck_alarm(active: bool) -> void:
	active = active and _can_speak()
	if active == _ducked:
		return
	_ducked = active
	if _duck:
		_duck.kill()
	var index := AudioServer.get_bus_index(&"FinaleAlarm")
	var current := AudioServer.get_bus_volume_db(index)
	_duck = create_tween().set_ignore_time_scale(true)
	_duck.tween_method(_set_alarm_gain, current, -8.0 if active else 0.0, 0.05 if active else 0.3)


func _set_alarm_gain(db: float) -> void:
	_attenuation = db
	_mix_score()
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"FinaleAlarm"), db)


func _on_finale_started() -> void:
	if _ended or _alarm.playing:
		return
	_crossfade(1.0, 3.0)
	_alarm.volume_db = -36.0
	_alarm.play()
	_rise = create_tween()
	_rise.tween_property(_alarm, "volume_db", -10.0, 15.0)


func _on_battle_ended() -> void:
	if _ended:
		return
	var controller := get_parent()
	# Human-versus-human matches are decided by both boards together.
	# Finishing one board is not victory/defeat for the match, and the
	# single-player outcome recordings would misstate a draw or P2 win.
	if controller and "local_duel" in controller and controller.local_duel.active:
		if controller.local_duel.result.is_empty():
			return
		_ended = true
		_stop_all()
		_effect(preload("res://audio/dispatch/stamp.ogg"))
		return
	_ended = true
	var real_end := controller and "ended" in controller and bool(controller.get("ended"))
	var result := str(controller.get("outcome")) if real_end and "outcome" in controller else ""
	var victory := _phase == "victory" or (real_end and result == "ДИРЕКТИВА ВЫПОЛНЕНА")
	var defeat := _phase == "defeat" or (real_end and not victory and not result.is_empty())
	var story := controller and "active_mission" in controller and not str(controller.get("active_mission")).is_empty()
	if story and "campaign" in controller and controller.get("campaign") and controller.get("campaign").get("storage_error"):
		story = false
	_stop_all()
	if victory:
		_ending = create_tween()
		_ending.tween_interval(0.4)
		_ending.tween_callback(_effect.bind(preload("res://audio/dispatch/stamp.ogg")))
		_ending.tween_interval(0.25)
		if story:
			_ending.tween_callback(_speak.bind(_context_path("story_victory"), Priority.OUTCOME, true))
		else:
			_ending.tween_callback(_dispatch.bind("victory", Priority.OUTCOME))
	else:
		_effect(preload("res://audio/dispatch/cutoff.ogg"))
		if defeat:
			_ending = create_tween()
			_ending.tween_interval(0.35)
			_ending.tween_callback(_speak.bind(_context_path("retry"), Priority.OUTCOME, true))


func _stop_all() -> void:
	stop_music_preview()
	if _fade:
		_fade.kill()
	_hq.stop()
	_battle.stop()
	_menu_mode = false
	_blend = 0.0
	_boost = 0.0
	if _ending:
		_ending.kill()
	_squelch.stop()
	_skill.stop()
	_effects.stop()
	_priority = Priority.IDLE
	_phase = ""
	_urgent = false
	_pending = ""
	_briefing_queue.clear()
	_briefing_index = 0
	_last_clear_index = 0
	_context_seen.clear()
	_previewing = false
	_set_caption("")
	_next_b.clear()
	_voice.stop()
	_clear_speech()
	if _rise:
		_rise.kill()
	_alarm.stop()
	if _duck:
		_duck.kill()
	_ducked = false
	_set_alarm_gain(0.0)
