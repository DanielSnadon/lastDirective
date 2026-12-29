extends RefCounted

signal started
signal failed
signal mode_changed(mode: String, note: String)
signal final(text: String, generation: int)
signal hypotheses(free: Dictionary, grammar: Dictionary, generation: int)

const RUNTIME := "res://addons/voice_win/runtime.zip"
const RUNTIME_HASH := "d6e3da46c9e8cbb8c36fad20e0adef383a0b44ba264b5e55dd0df0b7ce8b35f4"
const MODEL_HASH := "961d5ff98a17f4aa6de69864d0aa71fa5bac682301d2b5d17a3f24c5c99a46d4"
const ROOT := "user://voice-045/"
const COMMAND_EXE := "res://addons/voice_win/voice_commands.exe"
const COMMAND_HASH := "fec2019fbc77bd4cc5dec4f0a3d40a96195fad9506bf332c44e95ebe63745107"
const COMMAND_GRAMMAR := "res://addons/voice_win/grammar.json"
const GRAMMAR_HASH := "14a15f63f562b46b13ac6190b6621e31690846411bd0af6e018ca2c053a1b4da"
const TONE_PACK := "res://addons/voice_tone/pack.zip"
const TONE_WORKER := "res://addons/voice_tone/worker.py"
const TONE_ROOT := "user://voice-tone-204/"
const TONE_HASH := "b6202f0914357c78f94e1227a34d70141c760f2ac3eda9f20a6994ebd7ea9321"
const STARTUP_TIMEOUT_MS := 30000
const REPLY_TIMEOUT_MS := 10000
const PROBE_EPOCH := 0x7fffffff
var _thread := Thread.new()
var _watch := Thread.new()
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _pending := PackedVector2Array()
var _epoch := 0
var _max_pending := 96000
var _stop := false
var _finished := false
var _deadline := 0
var _timed_out := false
var pid := -1
var _stderr: FileAccess
var last_error := ""


func start(model: String, rate: int, backend := "vosk") -> Error:
	# Bounded backlog, in frames at the actual mix rate, not a fixed 48 kHz
	# assumption. The worker's protocol caps each PCM request at 262144 bytes.
	_max_pending = mini(131072, maxi(32000, rate * 2))
	if backend not in ["vosk", "vosk_classic", "tone"] or rate < 8000 or rate > 192000:
		return ERR_INVALID_PARAMETER
	var err := _watch.start(_watchdog)
	if err != OK:
		return err
	err = _thread.start(_run.bind(model, rate, backend))
	if err != OK:
		_lock.lock()
		_finished = true
		_lock.unlock()
		_watch.wait_to_finish()
	return err


func submit(samples: PackedVector2Array, epoch: int) -> bool:
	_lock.lock()
	if _stop or _finished:
		_lock.unlock()
		return false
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
	if _watch.is_started():
		_watch.wait_to_finish()


# A blocking pipe can hang when a local model crashes or never replies.
# Keep the IPC protocol identical, but a small watchdog bounds a blocked
# read/write and interrupts it on cancel. Never replay a request after failure.
func _watchdog() -> void:
	while true:
		_lock.lock()
		var done := _finished
		if pid > 0 and _deadline > 0 and (_stop or Time.get_ticks_msec() >= _deadline):
			_timed_out = not _stop
			_deadline = 0
			if OS.is_process_running(pid):
				OS.kill(pid)
			pid = -1
		_lock.unlock()
		if done:
			return
		OS.delay_msec(20)


func _cancelled() -> bool:
	_lock.lock()
	var value := _stop
	_lock.unlock()
	return value


func _startup_timeout_ms() -> int:
	return STARTUP_TIMEOUT_MS


func _begin_io(timeout_ms: int) -> void:
	_lock.lock()
	_timed_out = false
	_deadline = Time.get_ticks_msec() + timeout_ms
	_lock.unlock()


func _end_io() -> bool:
	_lock.lock()
	var timed_out := _timed_out
	_deadline = 0
	_lock.unlock()
	return timed_out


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
			archive.close()
			return false
		var out := FileAccess.open(dest, FileAccess.WRITE)
		if not out:
			archive.close()
			return false
		out.store_buffer(data)
		out.close()
		if FileAccess.get_sha256(dest) != expected:
			archive.close()
			return false
	archive.close()
	return true


static func backend_available(model: String, backend: String) -> bool:
	if OS.get_name() != "Windows":
		return false
	if backend == "tone":
		return FileAccess.file_exists(TONE_PACK) and FileAccess.file_exists(TONE_WORKER)
	if backend in ["vosk", "vosk_classic"]:
		# Automatic mode remains available even if the optional dual worker
		# was not copied correctly: verified classic Vosk is already bundled.
		return FileAccess.file_exists(RUNTIME) and FileAccess.file_exists(model)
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
		last_error = "Не найдены локальные файлы модели или неподдерживаемая ОС"
		return {}
	if backend == "tone":
		if not _install(TONE_PACK, TONE_HASH, TONE_ROOT):
			last_error = "Не удалось проверить/распаковать пакет T-one"
			return {}
		# Source belongs to the project, not the immutable third-party pack.
		# Copy into the verified runtime folder (also works in exported PCK).
		var worker_bytes := FileAccess.get_file_as_bytes(TONE_WORKER)
		var worker := FileAccess.open(TONE_ROOT + "worker.py", FileAccess.WRITE)
		if worker_bytes.is_empty() or not worker:
			last_error = "Не удалось записать локальный worker.py"
			return {}
		worker.store_buffer(worker_bytes)
		worker.close()
		var tone_base := ProjectSettings.globalize_path(TONE_ROOT)
		return {"exe": tone_base.path_join("python.exe"), "args": ["-B", "-u", tone_base.path_join("worker.py"), tone_base.path_join("model"), str(rate)]}
	if not _install(model, MODEL_HASH):
		last_error = "Не удалось проверить/распаковать архив модели Vosk"
		return {}
	if not _install(RUNTIME, RUNTIME_HASH):
		last_error = "Не удалось проверить/распаковать runtime.zip Vosk"
		return {}
	var base := ProjectSettings.globalize_path(ROOT)
	var model_dir := base.path_join("vosk-model-small-ru-0.22")
	if backend == "vosk_classic":
		return {"exe": base.path_join("voice.exe"), "args": [model_dir, str(rate)]}
	if not _copy_verified(COMMAND_EXE,ROOT+"voice_commands.exe",COMMAND_HASH):
		last_error = "Не удалось проверить/скопировать voice_commands.exe"
		return {}
	if not _copy_verified(COMMAND_GRAMMAR,ROOT+"grammar.json",GRAMMAR_HASH):
		last_error = "Не удалось проверить/скопировать grammar.json"
		return {}
	return {"exe": base.path_join("voice_commands.exe"), "args": [model_dir, str(rate), base.path_join("grammar.json")]}


func _launch(launch: Dictionary) -> Dictionary:
	return OS.execute_with_pipe(str(launch.exe), PackedStringArray(launch.args))


func _process_running() -> bool:
	_lock.lock()
	var alive := pid > 0 and OS.is_process_running(pid)
	if not alive:
		pid = -1
	_lock.unlock()
	return alive


func _finish_process(pipe: FileAccess) -> void:
	# Read/write timeout and process retirement are serialized with watchdog.
	pipe.close()
	if _stderr:
		_stderr.close()
		_stderr = null
	for attempt: int in 100:
		if not _process_running():
			break
		OS.delay_msec(10)
	_lock.lock()
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
	pid = -1
	_deadline = 0
	_lock.unlock()


func _send_pcm(pipe: FileAccess, data: PackedByteArray, epoch: int, timeout := REPLY_TIMEOUT_MS) -> Dictionary:
	_begin_io(timeout)
	pipe.store_32(data.size())
	pipe.store_32(epoch)
	pipe.store_buffer(data)
	var line := pipe.get_line()
	var timed_out := _end_io()
	if timed_out:
		return {"ok":false, "reason":"Истекло время ответа модели"}
	if pipe.get_error() != OK or not _process_running():
		return {"ok":false, "reason":"Процесс распознавания завершился или потерял связь"}
	return {"ok":true, "line":line}


func _open_checked(model: String, rate: int, backend: String) -> FileAccess:
	var launch := _worker_command(model, rate, backend)
	if launch.is_empty() or _cancelled():
		return null
	var proc := _launch(launch)
	if proc.is_empty():
		last_error = "Не удалось запустить локальный процесс " + str(launch.exe).get_file()
		return null
	_lock.lock()
	pid = proc.pid
	_lock.unlock()
	var pipe: FileAccess = proc.stdio
	_stderr = proc.get("stderr")
	_begin_io(_startup_timeout_ms())
	var greeting := pipe.get_line().strip_edges()
	var timed_out := _end_io()
	if timed_out or greeting != "ready" or not _process_running():
		last_error = "Истекло время запуска модели" if timed_out else "Процесс не подтвердил готовность (проверьте DLL/доступ к EXE)"
		_finish_process(pipe)
		return null
	if backend != "tone" and not _cancelled():
		# The dual worker advertises ready before creating its recognizers.
		# Exercise their first PCM frame using synthetic, disposable silence.
		# Use a different epoch so real audio starts with fresh decoder state.
		var silence := PackedByteArray()
		silence.resize(maxi(2, int(rate * 0.1) * 2))
		var probe := _send_pcm(pipe,silence,PROBE_EPOCH,_startup_timeout_ms())
		if not probe.ok or not str(probe.get("line","")).strip_edges().is_empty():
			last_error = "Не прошёл стартовый тест распознавания: " + str(probe.get("reason","неожиданный ответ"))
			_finish_process(pipe)
			return null
	if _cancelled():
		_finish_process(pipe)
		return null
	return pipe


func _run(model: String, rate: int, backend: String) -> void:
	_run_impl(model,rate,backend)
	_lock.lock()
	_finished = true
	_lock.unlock()


func _run_impl(model: String, rate: int, backend: String) -> void:
	var actual := backend
	var fallback_note := ""
	var pipe := _open_checked(model,rate,backend)
	if not pipe and backend == "vosk" and not _cancelled():
		fallback_note = last_error
		actual = "vosk_classic"
		pipe = _open_checked(model,rate,actual)
		if not pipe:
			last_error = "Игровой Vosk: %s. Классический Vosk: %s" % [fallback_note,last_error]
	if not pipe:
		if not _cancelled():
			failed.emit()
		return
	last_error = ""
	mode_changed.emit(actual,fallback_note)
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
			# Bound even the shutdown write: a dead worker cannot hang F3.
			_begin_io(REPLY_TIMEOUT_MS)
			pipe.store_32(0)
			_end_io()
			break
		if frames.is_empty():
			continue
		var data := PackedByteArray()
		data.resize(frames.size() * 2)
		for i: int in frames.size():
			data.encode_s16(i * 2, clampi(int(frames[i].x * 32767), -32768, 32767))
		var reply := _send_pcm(pipe,data,epoch)
		if _cancelled():
			break
		if not reply.ok:
			last_error = str(reply.reason)
			failed.emit()
			break
		var line: String = reply.line
		if line.is_empty():
			continue
		var decoder := JSON.new()
		var valid_json := decoder.parse(line) == OK
		var result: Variant = decoder.data if valid_json else null
		if actual == "vosk" and result is Dictionary and result.get("free") is Dictionary and result.get("grammar") is Dictionary and result.free.get("text") is String and result.grammar.get("text") is String:
			if not result.free.text.is_empty() or not result.grammar.text.is_empty():
				hypotheses.emit(result.free,result.grammar,epoch)
		elif actual in ["tone", "vosk_classic"] and result is Dictionary and result.get("text") is String:
			if not result.text.is_empty():
				final.emit(result.text, epoch)
		else:
			last_error = "Неверный формат локального ответа"
			failed.emit()
			break
	_finish_process(pipe)
