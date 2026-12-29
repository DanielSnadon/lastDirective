extends RefCounted

signal started
signal failed
signal final(text: String, generation: int)

const RUNTIME := "res://addons/voice_win/runtime.zip"
const RUNTIME_HASH := "d6e3da46c9e8cbb8c36fad20e0adef383a0b44ba264b5e55dd0df0b7ce8b35f4"
const MODEL_HASH := "961d5ff98a17f4aa6de69864d0aa71fa5bac682301d2b5d17a3f24c5c99a46d4"
const ROOT := "user://voice-045/"
var _thread := Thread.new()
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _pending := PackedVector2Array()
var _epoch := 0
var _max_pending := 96000
var _stop := false
var pid := -1


func start(model: String, rate: int) -> Error:
	# Bounded backlog, in frames at the actual mix rate, not a fixed 48 kHz
	# assumption. The worker's protocol caps each PCM request at 262144 bytes.
	_max_pending = mini(131072, maxi(32000, rate * 2))
	return _thread.start(_run.bind(model, rate))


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


func _install(path: String, digest: String) -> bool:
	var archive := ZIPReader.new()
	if FileAccess.get_sha256(path) != digest or archive.open(path) != OK:
		return false
	for name: String in archive.get_files():
		if name.ends_with("/"):
			continue
		var dest := ROOT + name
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


func _run(model: String, rate: int) -> void:
	if not _install(model, MODEL_HASH) or not _install(RUNTIME, RUNTIME_HASH):
		failed.emit()
		return
	var base := ProjectSettings.globalize_path(ROOT)
	var proc := OS.execute_with_pipe(base.path_join("voice.exe"), [base.path_join("vosk-model-small-ru-0.22"), str(rate)])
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
				if result is Dictionary and not result.get("text", "").is_empty():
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
