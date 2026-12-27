extends Node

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
var _skill := AudioStreamPlayer.new()
var _effects := AudioStreamPlayer.new()
@export_range(-60.0, 0.0) var music_db: float = -14.0:
	set(value):
		music_db = value
		_mix_score()

var _hq := AudioStreamPlayer.new()
var _battle := AudioStreamPlayer.new()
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
	for bus: String in ["Voice", "SFX", "Music", "Radio", "FinaleAlarm"]:
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
		AudioServer.set_bus_send(index, "Voice" if bus == "Radio" else "Master")
		if bus == "FinaleAlarm":
			AudioServer.set_bus_send(index, &"Music")
		elif bus == "Radio":
			var high := AudioEffectHighPassFilter.new()
			high.cutoff_hz = 300.0
			var low := AudioEffectLowPassFilter.new()
			low.cutoff_hz = 3400.0
			AudioServer.add_bus_effect(index, high)
			AudioServer.add_bus_effect(index, low)
		elif bus == "SFX":
			var duck := AudioEffectCompressor.new()
			duck.sidechain = &"Voice"
			duck.threshold = -26.0
			duck.ratio = 5.0
			AudioServer.add_bus_effect(index, duck)
	_voice.bus = &"Radio"
	_voice.finished.connect(_on_voice_finished)
	_squelch.bus = &"SFX"
	_squelch.volume_db = -19.0
	_squelch.stream = preload("res://audio/dispatch/squelch.ogg")
	add_child(_squelch)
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
	_prepare_layer(_battle, preload("res://audio/score/battle.ogg"))


func _prepare_layer(player: AudioStreamPlayer, source: AudioStreamOggVorbis) -> void:
	var loop := source.duplicate() as AudioStreamOggVorbis
	loop.loop = true
	player.bus = &"Music"
	player.stream = loop
	add_child(player)


func _mix_score() -> void:
	if not is_node_ready():
		return
	var gain := 0.0 if music_db <= -60.0 else db_to_linear(music_db + _attenuation + _boost)
	_hq.volume_db = linear_to_db(maxf(0.00001, gain * cos(_blend * PI / 2.0)))
	_battle.volume_db = linear_to_db(maxf(0.00001, gain * sin(_blend * PI / 2.0)))


func _crossfade(target: float, boost: float = 0.0) -> void:
	if _ended or _map_id != "river":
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
	if _ended and _hq.playing:
		return
	_stop_all()
	_ended = true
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
	_hq.process_mode = Node.PROCESS_MODE_INHERIT
	_map_id = map_id
	_ended = false
	if map_id == "river":
		_mix_score()
		_hq.play()
		_battle.play()


func _on_wave_briefing(index: int) -> void:
	_crossfade(0.0)
	if _ended or _priority != Priority.IDLE or index < 1 or index > 12:
		return
	if (index >= 8 and index <= 11) or (index == 1 and _map_id not in ["river", "port"]):
		_effect(preload("res://audio/dispatch/skill_ready.wav"))
		return
	_dispatch("brief_" + (_map_id if index == 1 else str(8 if index == 12 else index)), Priority.BRIEFING)


func _on_wave_started(_index: int) -> void:
	_crossfade(1.0)
	if _priority == Priority.BRIEFING:
		_voice.stop()
		_play_pending()


func _on_urgent_changed(active: bool) -> void:
	_urgent = active and not _ended and _phase != "last_directive"


func _on_finale_phase_changed(phase: String) -> void:
	if _ended or phase == _phase or _phase in ["victory", "defeat"]:
		return
	_phase = phase
	if phase in ["victory", "defeat"]:
		_pending = ""
	elif phase in ["last_stand", "last_directive"]:
		if phase == "last_directive":
			_pending = ""
			_urgent = false
		_dispatch(phase, Priority.PHASE)


func _dispatch(cue: String, priority: Priority) -> void:
	_speak("res://audio/dispatch/%s.ogg" % cue, priority, cue == "last_directive")


func _speak(path: String, priority: Priority, clean: bool = false) -> void:
	_squelch.stop()
	_voice.stop()
	_priority = priority
	_voice.bus = &"Voice" if clean else &"Radio"
	var river_path := "res://audio/river/" + path.get_file()
	if _map_id == "river" and ResourceLoader.exists(river_path):
		path = river_path
	_voice.stream = load(path) as AudioStream
	if not _ended:
		_duck_alarm(true)
	_voice.play()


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
	if not _voice.playing or _priority == Priority.BRIEFING:
		_play_pending()


func _on_voice_finished() -> void:
	# Only a natural end closes the channel. Interruptions and queued replies stay quiet.
	if not _ended and _pending.is_empty() and _voice.bus == &"Radio":
		_squelch.play()
	_play_pending()


func _play_pending() -> void:
	_priority = Priority.IDLE
	if _ended:
		return
	if _pending.is_empty():
		_duck_alarm(_phase == "last_directive")
		return
	var key := _pending
	_pending = ""
	if key in ["tesla", "sniper"]:
		_speak("res://audio/radio/mortar_b.ogg", Priority.REPLY) # Расчёт на месте!
		return
	if key.begins_with("urgent_"):
		_dispatch(key, Priority.REPLY)
		return
	var second: bool = _next_b.get(key, false)
	var path := "res://audio/radio/%s_%s.ogg" % [key, "b" if second else "a"]
	_speak(path, Priority.REPLY)
	_next_b[key] = not second


func _duck_alarm(active: bool) -> void:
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
	_ended = true
	var victory := _phase == "victory"
	_stop_all()
	if victory:
		_ending = create_tween()
		_ending.tween_interval(0.4)
		_ending.tween_callback(_effect.bind(preload("res://audio/dispatch/stamp.ogg")))
		_ending.tween_interval(0.25)
		_ending.tween_callback(_dispatch.bind("victory", Priority.OUTCOME))
	else:
		_effect(preload("res://audio/dispatch/cutoff.ogg"))


func _stop_all() -> void:
	if _fade:
		_fade.kill()
	_hq.stop()
	_battle.stop()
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
	_next_b.clear()
	_voice.stop()
	if _rise:
		_rise.kill()
	_alarm.stop()
	if _duck:
		_duck.kill()
	_ducked = false
	_set_alarm_gain(0.0)
