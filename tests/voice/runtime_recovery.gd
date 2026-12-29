# Linux fake process tests (no Windows microphone and no downloads).
extends SceneTree

const Runtime = preload("res://scripts/voice/local_vosk.gd")
var failures := 0
var checks := 0

class FakeRuntime extends "res://scripts/voice/local_vosk.gd":
	var scenario := ""
	func _startup_timeout_ms() -> int:
		return 250
	func _worker_command(_model: String, _rate: int, backend: String) -> Dictionary:
		var mode := ""
		if backend == "vosk":
			mode = scenario
		elif backend == "tone":
			mode = "tone"
		else:
			mode = "fail" if scenario == "both_fail" else "classic"
		if scenario == "both_fail" and backend == "vosk":
			mode = "fail"
		if scenario == "hash_fail" and backend == "vosk":
			last_error = "grammar.json"
			return {}
		return {"exe":"/usr/bin/python3","args":["-u",ProjectSettings.globalize_path("res://tests/voice/fake_local_worker.py"),mode]}


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func wait_for(predicate: Callable, cap_ms := 3000) -> bool:
	var limit := Time.get_ticks_msec() + cap_ms
	while Time.get_ticks_msec() < limit and not predicate.call():
		await process_frame
	return bool(predicate.call())


func exercise(scenario: String, backend: String, expected: String) -> void:
	var runtime := FakeRuntime.new()
	runtime.scenario = scenario
	var events := {"mode":"","note":"","ready":0,"failed":0,"finals":[],"paired":[]}
	runtime.mode_changed.connect(func(mode: String,note: String): events.mode = mode; events.note = note, CONNECT_DEFERRED)
	runtime.started.connect(func(): events.ready += 1, CONNECT_DEFERRED)
	runtime.failed.connect(func(): events.failed += 1, CONNECT_DEFERRED)
	runtime.final.connect(func(t: String,e: int): events.finals.append([t,e]), CONNECT_DEFERRED)
	runtime.hypotheses.connect(func(f: Dictionary,g: Dictionary,e: int): events.paired.append([f.text,g.text,e]), CONNECT_DEFERRED)
	check(runtime.start("",16000,backend) == OK, "start " + scenario)
	check(await wait_for(func(): return events.ready > 0 or events.failed > 0), "worker responded " + scenario)
	if expected == "":
		check(events.ready == 0 and events.failed == 1 and not runtime.last_error.is_empty(),"both failure has diagnostic")
	else:
		check(events.mode == expected and events.ready == 1 and events.failed == 0, "effective backend " + scenario)
		check((not events.note.is_empty()) == (backend == "vosk" and expected == "vosk_classic"),"fallback diagnostic " + scenario)
		check(events.finals.is_empty() and events.paired.is_empty(),"no probe transcript " + scenario)
		var frames := PackedVector2Array([Vector2(0.1,0.1)])
		check(runtime.submit(frames,23),"submit " + scenario)
		check(await wait_for(func(): return events.finals.size() + events.paired.size() > 0),"audio reply " + scenario)
		if expected == "vosk":
			check(events.paired == [["test","test",23]] and events.finals.is_empty(),"dual hypothesis protocol")
		else:
			check(events.finals == [["test",23]] and events.paired.is_empty(),"single hypothesis protocol")
	runtime.close()
	check(runtime.pid == -1, "no child left " + scenario)
	check(not runtime.submit(PackedVector2Array([Vector2.ZERO]),999),"closed worker refuses audio " + scenario)


func run() -> void:
	if OS.get_name() == "Linux" and FileAccess.file_exists("/usr/bin/python3"):
		await exercise("dual","vosk","vosk")
		await exercise("fail","vosk","vosk_classic")
		await exercise("probe_fail","vosk","vosk_classic")
		await exercise("hash_fail","vosk","vosk_classic")
		await exercise("hang","vosk","vosk_classic")
		await exercise("both_fail","vosk","")
		await exercise("classic","vosk_classic","vosk_classic")
		await exercise("tone","tone","tone")
		var malformed := FakeRuntime.new()
		malformed.scenario = "malformed"
		var broken := {"ready":0,"failed":0,"commands":0}
		malformed.started.connect(func(): broken.ready += 1, CONNECT_DEFERRED)
		malformed.failed.connect(func(): broken.failed += 1, CONNECT_DEFERRED)
		malformed.hypotheses.connect(func(_f: Dictionary,_g: Dictionary,_e: int): broken.commands += 1, CONNECT_DEFERRED)
		check(malformed.start("",16000,"vosk") == OK and await wait_for(func():return broken.ready == 1),"malformed stream initially ready")
		check(malformed.submit(PackedVector2Array([Vector2.ZERO]),3),"send to malformed stream")
		check(await wait_for(func(): return broken.failed == 1),"malformed stream reported failure")
		check(broken.commands == 0 and malformed.last_error.contains("формат"),"malformed stream no action")
		malformed.close()
		check(malformed.pid == -1,"malformed stream retired process")
		var canceled := FakeRuntime.new()
		canceled.scenario = "hang"
		var events := {"ready":0,"failed":0}
		canceled.started.connect(func(): events.ready += 1, CONNECT_DEFERRED)
		canceled.failed.connect(func(): events.failed += 1, CONNECT_DEFERRED)
		check(canceled.start("",16000,"vosk") == OK,"cancel during startup")
		await create_timer(0.1).timeout
		var before := Time.get_ticks_msec()
		canceled.close()
		await process_frame
		check(Time.get_ticks_msec() - before < 2000 and canceled.pid == -1,"cancel unblocks process immediately")
		check(events.ready == 0 and events.failed == 0,"cancel no deferred action/error")
	else:
		print("Local runtime fixture requires Linux and Python3; skipped real IPC test.")
	print("Local runtime recovery: %d checks, %d failures" % [checks,failures])
	quit(int(failures > 0))
