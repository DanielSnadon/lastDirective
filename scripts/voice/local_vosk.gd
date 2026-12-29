extends RefCounted

signal started
signal failed
signal final(text: String, generation: int)
signal hypotheses(free: Dictionary, grammar: Dictionary, generation: int)

const RUNTIME := "res://addons/voice_win/runtime.zip"
const RUNTIME_HASH := "d6e3da46c9e8cbb8c36fad20e0adef383a0b44ba264b5e55dd0df0b7ce8b35f4"
const MODEL_HASH := "961d5ff98a17f4aa6de69864d0aa71fa5bac682301d2b5d17a3f24c5c99a46d4"
const ROOT := "user://voice-045/"
const COMMAND_EXE := "res://addons/voice_win/voice_commands.exe"
const COMMAND_HASH := "fec2019fbc77bd4cc5dec4f0a3d40a96195fad9506bf332c44e95ebe63745107"
const COMMAND_GRAMMAR := "res://addons/voice_win/grammar.json"
const GRAMMAR_HASH := "2dd75b0251a1aee0253a0af2a5351d5a801c49f17d714a0e2c96fd9f69a6b864"
const TONE_PACK := "res://addons/voice_tone/pack.zip"
const TONE_WORKER := "res://addons/voice_tone/worker.py"
const TONE_ROOT := "user://voice-tone-204/"
const TONE_HASH := "b6202f0914357c78f94e1227a34d70141c760f2ac3eda9f20a6994ebd7ea9321"
var _thread := Thread.new()
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _pending := PackedVector2Array()
var _epoch := 0
var _max_pending := 96000
var _stop := false
var pid := -1


func start(model: String, rate: int, backend := "vosk") -> Error:
	# Bounded backlog, in frames at the actual mix rate, not a fixed 48 kHz
	# assumption. The worker's protocol caps each PCM request at 262144 bytes.
	_max_pending = mini(131072, maxi(32000, rate * 2))
	if backend not in ["vosk", "tone"]:
		return ERR_INVALID_PARAMETER
	return _thread.start(_run.bind(model, rate, backend))


func submit(samples: PackedVector2Array, epoch: int) -> bool:
	_lock.lock()
	var wake := _pending.is_empty()
	if epoch != _epoch:
		_pending.clear()
	if _pending.size() + samples.size() > _max_pending:
		_pending.clear()
		_lock.unlock()
		return false
	_epoch = epoch
	_pending.append_array(samples)
	_lock.unlock()
	if wake:
		_wake.post()
	return true


func close() -> void:
	_lock.lock()
	_stop = true
	_lock.unlock()
	_wake.post()
	if _thread.is_started():
		_thread.wait_to_finish()


func _install(path: String, digest: String, target_root := ROOT) -> bool:
	var archive := ZIPReader.new()
	if FileAccess.get_sha256(path) != digest or archive.open(path) != OK:
		return false
	for name: String in archive.get_files():
		if name.ends_with("/"):
			continue
		if name.is_absolute_path() or name.contains("\\") or ".." in name.split("/", false):
			archive.close()
			return false
		var dest := target_root + name
		var data := archive.read_file(name)
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(data)
		var expected := hash.finish().hex_encode()
		if FileAccess.file_exists(dest) and FileAccess.get_sha256(dest) == expected:
			continue
		if DirAccess.make_dir_recursive_absolute(dest.get_base_dir()) != OK:
			return false
		var out := FileAccess.open(dest, FileAccess.WRITE)
		if not out:
			return false
		out.store_buffer(data)
		out.close()
		if FileAccess.get_sha256(dest) != expected:
			return false
	archive.close()
	return true


static func backend_available(model: String, backend: String) -> bool:
	if OS.get_name() != "Windows":
		return false
	if backend == "tone":
		return FileAccess.file_exists(TONE_PACK) and FileAccess.file_exists(TONE_WORKER)
	if backend == "vosk":
		return FileAccess.file_exists(RUNTIME) and FileAccess.file_exists(model) and FileAccess.file_exists(COMMAND_EXE) and FileAccess.file_exists(COMMAND_GRAMMAR)
	return false


# Verified project files are separate from the unchanged third-party DLL ZIP.
# Refuse tampered files rather than reusing a stale executable/grammar.
func _copy_verified(src: String, dst: String, digest: String) -> bool:
	if FileAccess.get_sha256(src) != digest:
		return false
	if FileAccess.file_exists(dst) and FileAccess.get_sha256(dst) == digest:
		return true
	var data := FileAccess.get_file_as_bytes(src)
	var out := FileAccess.open(dst, FileAccess.WRITE)
	if data.is_empty() or not out:
		return false
	out.store_buffer(data)
	out.close()
	return FileAccess.get_sha256(dst) == digest


func _worker_command(model: String, rate: int, backend: String) -> Dictionary:
	if not backend_available(model, backend):
		return {}
	if backend == "tone":
		if not _install(TONE_PACK, TONE_HASH, TONE_ROOT):
			return {}
		# Source belongs to the project, not the immutable third-party pack.
		# Copy into the verified runtime folder (also works in exported PCK).
		var worker_bytes := FileAccess.get_file_as_bytes(TONE_WORKER)
		var worker := FileAccess.open(TONE_ROOT + "worker.py", FileAccess.WRITE)
		if worker_bytes.is_empty() or not worker:
			return {}
		worker.store_buffer(worker_bytes)
		worker.close()
		var tone_base := ProjectSettings.globalize_path(TONE_ROOT)
		return {"exe": tone_base.path_join("python.exe"), "args": ["-B", "-u", tone_base.path_join("worker.py"), tone_base.path_join("model"), str(rate)]}
	if not _install(model, MODEL_HASH) or not _install(RUNTIME, RUNTIME_HASH):
		return {}
	if not _copy_verified(COMMAND_EXE,ROOT+"voice_commands.exe",COMMAND_HASH) or not _copy_verified(COMMAND_GRAMMAR,ROOT+"grammar.json",GRAMMAR_HASH):
		return {}
	var base := ProjectSettings.globalize_path(ROOT)
	return {"exe": base.path_join("voice_commands.exe"), "args": [base.path_join("vosk-model-small-ru-0.22"), str(rate), base.path_join("grammar.json")]}


func _run(model: String, rate: int, backend: String) -> void:
	var launch := _worker_command(model, rate, backend)
	if launch.is_empty():
		failed.emit()
		return
	var proc := OS.execute_with_pipe(str(launch.exe), PackedStringArray(launch.args))
	if proc.is_empty():
		failed.emit()
		return
	pid = proc.pid
	var pipe: FileAccess = proc.stdio
	if pipe.get_line() == "ready":
		started.emit()
		while true:
			_wake.wait()
			_lock.lock()
			var done := _stop
			var frames := _pending
			_pending = PackedVector2Array()
			var epoch := _epoch
			_lock.unlock()
			if done:
				pipe.store_32(0)
				break
			if frames.is_empty():
				continue
			var data := PackedByteArray()
			data.resize(frames.size() * 2)
			for i: int in frames.size():
				data.encode_s16(i * 2, clampi(int(frames[i].x * 32767), -32768, 32767))
			pipe.store_32(data.size())
			pipe.store_32(epoch)
			pipe.store_buffer(data)
			var line := pipe.get_line()
			if pipe.get_error() != OK:
				failed.emit()
				break
			if not line.is_empty():
				var result: Variant = JSON.parse_string(line)
				if result is Dictionary and result.get("free") is Dictionary and result.get("grammar") is Dictionary:
					if not result.free.get("text","").is_empty() or not result.grammar.get("text","").is_empty():
						hypotheses.emit(result.free,result.grammar,epoch)
				elif backend == "tone" and result is Dictionary and not result.get("text", "").is_empty():
					final.emit(result.text, epoch)
	else:
		failed.emit()
	pipe.close()
	for attempt: int in 100:
		if not OS.is_process_running(pid):
			return
		OS.delay_msec(10)
	if OS.is_process_running(pid):
		OS.kill(pid)
