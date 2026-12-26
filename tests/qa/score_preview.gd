extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var radio := preload("res://scripts/audio/radio.gd").new()
	root.add_child(radio)
	var output := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, output)
	var index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, "VoiceCaptureQA")
	AudioServer.set_bus_mute(index, true)
	var capture := AudioEffectCapture.new()
	AudioServer.add_bus_effect(index, capture)
	output.set_recording_active(true)
	radio._on_map_changed("river")
	await create_timer(3.0).timeout
	radio._on_wave_started(1)
	await create_timer(1.7).timeout
	assert(radio._battle.volume_db > -15)
	radio._on_command_executed({"action":"build","tower_type":"mg_nest","target":"bridge","ability_name":""})
	await create_timer(0.25).timeout
	assert(radio._battle.volume_db < -21)
	await create_timer(2.0).timeout
	radio._on_finale_started()
	await create_timer(2.0).timeout
	assert(radio._battle.volume_db > -12)
	assert(AudioServer.get_bus_send(AudioServer.get_bus_index("Radio")) == &"Voice")
	assert(AudioServer.get_bus_send(AudioServer.get_bus_index("Voice")) == &"Master")
	assert(AudioServer.get_bus_send(AudioServer.get_bus_index("Music")) == &"Master")
	for frame: Vector2 in capture.get_buffer(capture.get_frames_available()):
		assert(frame == Vector2.ZERO)
	output.set_recording_active(false)
	var recording := output.get_recording()
	assert(recording.get_length() > 8.0)
	var err := recording.save_to_wav("res://transition.wav")
	assert(err == OK)
	radio._on_battle_ended()
	assert(not radio._battle.playing and not radio._hq.playing)
	print("PASS transition")
	radio.queue_free()
	await create_timer(0.4).timeout
	quit()
