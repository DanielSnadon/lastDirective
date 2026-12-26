extends SceneTree

var _radio := preload("res://scripts/audio/radio.gd").new()
var _start: int


func _initialize() -> void:
	_run.call_deferred()


func _at(second: int, label: String) -> void:
	var remaining := second - (Time.get_ticks_msec() - _start) / 1000.0
	if remaining > 0.0:
		await create_timer(remaining).timeout
	print("%.3f s  %s" % [(Time.get_ticks_msec() - _start) / 1000.0, label])


func _run() -> void:
	root.add_child(_radio)
	_radio.music_db = -60.0
	_radio._on_map_changed("river")
	_start = Time.get_ticks_msec()
	print("Audio driver: ", AudioServer.get_driver_name())
	for wave: int in [1, 2, 3]:
		await _at(4 * (wave - 1), "Radio only, briefing %d" % wave)
		_radio._on_wave_briefing(wave)
	await _at(12, "Alarm ramp")
	_radio._on_finale_started()
	for wave: int in [6, 7, 8]:
		await _at(27 + 4 * (wave - 6), "Alarm + radio, briefing %d" % wave)
		_radio._on_wave_briefing(wave)
	await _at(39, "End of playback")
	_radio._on_battle_ended()
	_radio._on_map_changed("river")
	_radio.queue_free()
	await create_timer(0.35).timeout
	quit()
