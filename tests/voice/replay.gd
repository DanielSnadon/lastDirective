extends SceneTree

# File playback only. Never invoke the live input initializer.
class ReplayVoice extends "../../scripts/voice/voice.gd":
	func _start_microphone() -> String:
		return ""


var voice := ReplayVoice.new()
var start_us: int
var events: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _record(key: String) -> void:
	events.append([key, (Time.get_ticks_usec() - start_us) / 1000.0])


func _command(cmd: Dictionary) -> void:
	if cmd.action != "none":
		_record("%s/%s/%s/%s" % [cmd.action, cmd.target, cmd.tower_type, cmd.ability_name])


func _run() -> void:
	root.add_child(voice)
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0] == "--self-check":
		var sample := score([[0, 100, "rally"], [110, 200, "rally"], [210, 300, "a"]],
				[["rally", 150], ["rally", 300], ["rally", 310], ["directive", 400]])
		var ok: bool = sample.hits == 2 and sample.duplicates == 1 and sample.false_events == 1 \
				and sample.misses == 1 and sample.p95_ms == 100 and sample.median_ms == 75 \
				and sample.block_voice
		print("Scoring self-check: ", ok, ". No STT data.")
		quit(0 if ok else 1)
		return
	if not FileAccess.file_exists(args[0]):
		_fail("manifest missing")
		return
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not cfg is Dictionary or not cfg.get("phase") in ["last_stand", "last_directive"] \
			or not cfg.get("marks") is Array or not cfg.get("wav") is String:
		_fail("invalid manifest")
		return
	if not ClassDB.class_exists("SpeechRecognizer") or not ResourceLoader.exists(voice.model_path):
		_fail("gdvosk or model missing")
		return
	if AudioServer.get_driver_name() == "Dummy":
		_fail("real-time audio driver required")
		return
	var wav := AudioStreamWAV.load_from_file(args[0].get_base_dir().path_join(cfg.wav))
	if not wav or wav.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		_fail("non-looping WAV required")
		return
	var duration := wav.get_length()
	var previous := 0.0
	for mark: Variant in cfg.marks:
		if not mark is Array or mark.size() != 3 or typeof(mark[0]) not in [TYPE_FLOAT, TYPE_INT] \
				or typeof(mark[1]) not in [TYPE_FLOAT, TYPE_INT] or not mark[2] is String \
				or mark[0] < previous or mark[1] <= mark[0] or mark[1] > duration * 1000.0:
			_fail("invalid or overlapping marks")
			return
		previous = mark[1]
	voice._model = load(voice.model_path)
	if not voice._model or not voice._model.is_class("VoskModel"):
		_fail("model unavailable")
		return
	voice._on_map_changed("river")
	voice._on_finale_phase_changed(cfg.phase)
	voice.command_parsed.connect(_command)
	voice.rally_called.connect(_record.bind("rally"))
	voice.last_directive_requested.connect(_record.bind("directive"))
	voice._start_capture(wav)
	start_us = Time.get_ticks_usec()
	while Time.get_ticks_usec() - start_us < (duration + 2.0) * 1000000.0:
		await process_frame
	if voice._capture.get_pushed_frames() == 0 or voice._stalled:
		_fail("capture unavailable")
		return
	var result := score(cfg.marks, events)
	if cfg.has("fast_ms"):
		if not cfg.fast_ms is Array or cfg.fast_ms.size() != 2 or typeof(cfg.fast_ms[0]) not in [TYPE_FLOAT, TYPE_INT] or typeof(cfg.fast_ms[1]) not in [TYPE_FLOAT, TYPE_INT]:
			_fail("fast_ms must contain two numbers")
			return
		var start: float = cfg.fast_ms[0]
		var end: float = cfg.fast_ms[1]
		if start < 0 or end <= start or end > duration * 1000.0:
			_fail("invalid fast interval")
			return
		var fast_marks: Array = cfg.marks.filter(func(x: Array) -> bool: return x[0] >= start and x[1] <= end)
		if fast_marks.size() != cfg.marks.size():
			_fail("use a dedicated clip with all expected phrases inside fast_ms")
			return
		result.fast_s = (end - start) / 1000.0
		result.fast_hz = fast_marks.size() / result.fast_s
		result.target_met = result.fast_hz >= 2.0 and result.hits > 0 and result.fraction >= 0.8 and result.p95_ms <= 300 and not result.block_voice
	result.merge({"godot": Engine.get_version_info().string, "driver": AudioServer.get_driver_name(),
		"device": AudioServer.output_device, "mix_hz": AudioServer.get_mix_rate(),
		"wav_hz": wav.mix_rate, "model": voice.model_path, "duration_s": duration,
		"discarded_frames": voice._capture.get_discarded_frames(), "events": events,
		"phase": cfg.phase, "rate_hz": cfg.marks.size() / duration})
	print(JSON.stringify(result))
	quit(2 if result.block_voice else 0)


func _fail(reason: String) -> void:
	printerr("No STT data: ", reason)
	quit(1)


# Longest ordered match. Consume each mark and each published event at most once.
func score(marks: Array, actual: Array) -> Dictionary:
	var n := marks.size()
	var m := actual.size()
	var dp: Array = []
	for row: int in range(n + 1):
		var cells := PackedInt32Array()
		cells.resize(m + 1)
		dp.append(cells)
	for i: int in range(n - 1, -1, -1):
		for j: int in range(m - 1, -1, -1):
			if marks[i][2] == actual[j][0] and marks[i][1] <= actual[j][1]:
				dp[i][j] = 1 + dp[i + 1][j + 1]
			else:
				dp[i][j] = maxi(dp[i + 1][j], dp[i][j + 1])
	var delays: Array[float] = []
	var missed := 0
	var last_matched := false
	var extra := 0
	var duplicates := 0
	var block := false
	var k := 0
	var last := ""
	for j: int in range(m):
		while k < n and dp[k][j] > dp[k][j + 1] and marks[k][2] != actual[j][0]:
			k += 1
			missed += 1
		if k < n and marks[k][2] == actual[j][0] and marks[k][1] <= actual[j][1] \
				and dp[k][j] == 1 + dp[k + 1][j + 1]:
			delays.append(actual[j][1] - marks[k][1])
			last = actual[j][0]
			last_matched = true
			k += 1
		else:
			if actual[j][0] == "directive":
				block = true
			if last_matched and actual[j][0] == last:
				duplicates += 1
			else:
				extra += 1
				last_matched = false
			last = actual[j][0]
	delays.sort()
	var hits := delays.size()
	return {"expected": n, "hits": hits, "fraction": float(hits) / n if n else null,
		"misses": missed + n - k, "duplicates": duplicates, "false_events": extra,
		"block_voice": block, "median_ms": (delays[(hits - 1) >> 1] + delays[hits >> 1]) / 2.0 if hits else null,
		"p95_ms": delays[ceili(0.95 * hits) - 1] if hits else null}
