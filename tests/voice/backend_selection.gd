# Headless check; Windows microphone is never opened. Optional pack extraction
# is tested only if it was explicitly built into this checkout first.
extends SceneTree

var failures := 0
const Runtime := preload("res://scripts/voice/local_vosk.gd")

class AvailableVoice extends "res://scripts/voice/voice.gd":
	var models := {"vosk":true, "tone":true, "vosk_classic":true}
	func _backend_available(id: String) -> bool:
		return models.get(id,false)

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var voice = preload("res://scripts/voice/voice.gd").new()
	root.add_child(voice)
	voice._refresh_backends()
	check(voice._backend_choice.item_count == 3, "all three local model choices are visible")
	check(voice._backend_choice.get_item_metadata(0) == "vosk", "Vosk remains standard")
	check(voice._backend_choice.get_item_metadata(1) == "tone", "T-one is selectable when package exists")
	check(voice._backend_choice.get_item_metadata(2) == "vosk_classic", "classic bundled Vosk is selectable")
	if OS.get_name() != "Windows":
		check(voice._backend_choice.selected == -1, "no pretend Windows backend in headless Linux")
		check(not Runtime.backend_available(voice.model_path, "vosk"), "unsupported platform status")
	check(not Runtime.backend_available(voice.model_path, "unknown"), "unknown backend refused")
	var runtime := Runtime.new()
	check(runtime.start("", 48000, "unknown") == ERR_INVALID_PARAMETER, "invalid backend fails before thread")
	if FileAccess.file_exists(Runtime.TONE_PACK):
		check(FileAccess.get_sha256(Runtime.TONE_PACK) == Runtime.TONE_HASH, "pinned optional pack SHA-256")
		check(not runtime._install(Runtime.TONE_PACK, "bad", "user://voice-tone-test-invalid/"), "modified package rejected before extraction")
		check(runtime._install(Runtime.TONE_PACK, Runtime.TONE_HASH, "user://voice-tone-test/"), "portable package installs from verified local archive")
		check(FileAccess.get_sha256("user://voice-tone-test/model/model.onnx") == "5ded080e2a6c86ecc11bcb0902d77524eb3e8b0844cb0c0754347f5aafb4dabc", "actual extracted model checksum")
		check(FileAccess.file_exists("user://voice-tone-test/python.exe"), "portable Windows executable extracted")
		check(FileAccess.file_exists("user://voice-tone-test/sherpa_onnx/lib/onnxruntime.dll"), "offline native runtime extracted")
	else:
		check(voice._backend_choice.is_item_disabled(1), "absent optional pack disabled")
	var fake := AvailableVoice.new()
	fake._settings_file = "user://voice-backend-selection-test.cfg"
	DirAccess.remove_absolute(fake._settings_file)
	var cfg := ConfigFile.new()
	cfg.set_value("input","device","keep-me")
	cfg.save(fake._settings_file)
	root.add_child(fake)
	var choices := fake.get_backend_options()
	check(choices.size() == 3 and choices[0].selected and not choices[1].selected and not choices[2].selected,"Vosk is default")
	check(fake.set_backend_preference("tone"), "settings can select available T-one")
	choices = fake.get_backend_options()
	check(choices[1].selected and not choices[0].selected,"settings selection is immediately readable")
	check(fake._worker == null and fake._mic == null and not fake._allowed,"preference never starts capture")
	check(cfg.load(fake._settings_file) == OK and cfg.get_value("input","backend") == "tone" and cfg.get_value("input","device") == "keep-me", "backend is stored without rewriting microphone choice")
	fake._active_backend = "tone"
	check(fake.set_backend_preference("vosk") and fake._backend_label() == "T-one", "running model remains unchanged until next session")
	fake._active_backend = ""
	check(fake._backend_label() == "Vosk", "next session uses preference")
	fake.models.tone = false
	check(not fake.set_backend_preference("tone") and not fake.set_backend_preference("random"), "unavailable and unknown backend refused")
	fake._backend = "tone"
	check(fake.get_backend_options()[0].selected, "missing stored optional pack falls back to Vosk")
	check(fake.set_backend_preference("vosk_classic"),"classic Vosk preference saved")
	check(fake.get_backend_options()[2].selected and fake._backend_label() == "Vosk (классический)","classic Vosk effective label")
	fake.models["vosk"] = false
	fake._backend = "vosk"
	check(fake.get_backend_options()[2].selected,"fallback choice when command worker is absent")
	fake.queue_free()
	DirAccess.remove_absolute(fake._settings_file)
	voice.queue_free()
	await process_frame
	print("Optional backend failures: ", failures)
	quit(int(failures > 0))
