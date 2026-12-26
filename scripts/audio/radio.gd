extends Node

const TOWERS := ["mg_nest", "mortar", "aa_gun", "at_gun", "radar_tower"]
const ABILITIES := ["airstrike", "artillery", "emp_flare"]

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
	_voice.finished.connect(_play_pending)
	add_child(_voice)
	_alarm.bus = &"FinaleAlarm"
	var loop := preload("res://audio/finale.ogg").duplicate() as AudioStreamOggVorbis
	loop.loop = true
	_alarm.stream = loop
	add_child(_alarm)


func _on_command_executed(command: Dictionary) -> void:
	for field: String in ["action", "target", "tower_type", "ability_name"]:
		if not command.get(field) is String:
			return
	if command.target.strip_edges().is_empty():
		return
	match command.action:
		"build":
			if command.tower_type not in TOWERS or command.ability_name != "":
				return
			_pending = command.tower_type
		"ability":
			if command.ability_name not in ABILITIES or command.tower_type != "":
				return
			_pending = command.ability_name
		"upgrade":
			if command.tower_type != "" or command.ability_name != "":
				return
			_pending = "upgrade"
		_:
			return
	if not _voice.playing:
		_play_pending()


func _play_pending() -> void:
	if _pending.is_empty():
		_duck_alarm(false)
		return
	_duck_alarm(true)
	var key := _pending
	_pending = ""
	var second: bool = _next_b.get(key, false)
	var path := "res://audio/radio/%s_%s.ogg" % [key, "b" if second else "a"]
	_voice.stream = load(path) as AudioStream
	_voice.play()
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
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"FinaleAlarm"), db)


func _on_finale_started() -> void:
	if _alarm.playing:
		return
	_alarm.volume_db = -36.0
	_alarm.play()
	_rise = create_tween()
	_rise.tween_property(_alarm, "volume_db", -10.0, 15.0)


func _on_battle_ended() -> void:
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
