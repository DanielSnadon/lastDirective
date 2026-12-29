# End-to-end Radio + public wave previews. It preserves any existing mixer file.
extends SceneTree

const Radio := preload("res://scripts/audio/radio.gd")
const Wave := preload("res://scripts/core/wave_manager.gd")
const AUDIO_CFG := "user://audio_settings.cfg"
class Host extends Node:
	var wave: Variant

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var existed := FileAccess.file_exists(AUDIO_CFG)
	var saved := FileAccess.get_file_as_bytes(AUDIO_CFG) if existed else PackedByteArray()
	if existed:
		DirAccess.remove_absolute(AUDIO_CFG)
	var host := Host.new()
	root.add_child(host)
	var radio := Radio.new()
	host.add_child(radio)
	assert(radio.get_audio_settings() == Radio.DEFAULT_LEVELS)
	var checked := 0
	var formations := {}
	var bosses := 0
	for map_id: String in ["river","port","canyon","tundra","marsh","forest","station","quarry","islands","ridge"]:
		host.wave = Wave.new(map_id)
		radio._on_map_changed(map_id)
		assert(radio._hq.playing and radio._battle.playing)
		assert(radio._hq.stream.loop and radio._battle.stream.loop)
		for index: int in range(1, host.wave.limit + 1):
			var composition: Dictionary = host.wave.preview_codes(index)
			var keys := composition.keys()
			keys.sort()
			var slug := ""
			for key: String in keys:
				slug += key.to_lower()
			var path := "res://audio/announcer/formation_%s.ogg" % slug
			assert(ResourceLoader.exists(path), path)
			var speech: AudioStream = load(path)
			assert(speech.get_length() > 0 and speech.get_length() <= 10)
			formations[slug] = true
			radio._on_wave_briefing(index)
			assert(radio.get_briefing_caption() == host.wave.briefing(index))
			assert(radio._voice.playing and radio._priority == Radio.Priority.BRIEFING)
			if index == 1:
				assert(radio._voice.stream.resource_path.ends_with("map_%s.ogg" % map_id))
				assert(radio._briefing_queue == [path])
			else:
				assert(radio._voice.stream.resource_path == path)
			if composition.has("X"):
				bosses += 1
				assert(radio._effects.stream.resource_path.ends_with("boss.ogg"))
			radio._on_wave_started(index)
			assert(radio._briefing_queue.is_empty() and not radio._voice.playing and radio.get_briefing_caption().is_empty())
			checked += 1
	# Actual natural finish moves from introduction to the formation without overlap.
	host.wave = Wave.new("ridge")
	radio._on_map_changed("ridge")
	radio._on_wave_briefing(1)
	await radio._voice.finished
	assert(radio._voice.playing and radio._voice.stream.resource_path.ends_with("formation_i.ogg"))
	assert(not radio._squelch.playing)
	radio._on_wave_started(1)
	await create_timer(1.7).timeout
	assert(radio._battle.volume_db > -15)
	radio._on_wave_cleared(1)
	assert(radio._effects.stream.resource_path.ends_with("wave_clear.ogg"))
	# Sliders affect independent buses, including the music-routed alarm and Radio-routed speech.
	assert(radio.set_audio_setting("voice",0))
	assert(AudioServer.is_bus_mute(AudioServer.get_bus_index("Voice")))
	assert(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")))
	assert(radio.set_audio_setting("music",37))
	assert(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")),linear_to_db(.37)))
	assert(radio.set_audio_setting("sfx",63))
	assert(radio.set_audio_setting("mute",true))
	assert(AudioServer.is_bus_mute(0))
	assert(not radio.set_audio_setting("voice","foo"))
	assert(not radio.set_audio_setting("unknown",50))
	assert(not radio.set_audio_setting("music",INF))
	assert(radio.get_audio_settings().music == 37)
	radio.queue_free()
	await process_frame
	radio = Radio.new()
	host.add_child(radio)
	assert(radio.get_audio_settings().music == 37 and radio.get_audio_settings().voice == 0)
	assert(radio.get_audio_settings().mute and AudioServer.is_bus_mute(0))
	assert(radio.set_audio_setting("mute",false) and radio.set_audio_setting("voice",100))
	assert(not AudioServer.is_bus_mute(0) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Voice")))
	radio._on_menu_opened()
	radio.preview_audio("voice")
	assert(radio._voice.playing and radio._voice.stream.resource_path.ends_with("test.ogg"))
	radio.preview_audio("voice")
	assert(radio._voice.playing)
	radio._on_map_changed("forest")
	assert(not radio._voice.playing and radio._briefing_queue.is_empty())
	# Restore the pre-test file and live mix for subsequent tests.
	for name: String in Radio.DEFAULT_LEVELS:
		radio.set_audio_setting(name,Radio.DEFAULT_LEVELS[name])
	if existed:
		var file := FileAccess.open(AUDIO_CFG,FileAccess.WRITE)
		assert(file != null)
		file.store_buffer(saved)
		file.close()
	else:
		DirAccess.remove_absolute(AUDIO_CFG)
	host.queue_free()
	await create_timer(0.5).timeout
	print("PASS campaign audio: ",checked," wave briefings, ",formations.size()," formation resources, ",bosses," bosses, mixer & cancellation")
	quit()
