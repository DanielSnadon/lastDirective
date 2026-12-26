extends Node

signal voice_status_changed(state: String, detail: String)
signal transcript_changed(text: String)
signal command_parsed(command: Dictionary)
signal text_command_parsed(command: Dictionary)
signal rally_called()
signal last_directive_requested()
signal speech_activity(level: float)

# Both names refer to the same event.
var command_received: Signal:
	get:
		return command_parsed

@export_file("*.vosk") var model_path := "res://addons/vosk-model-small-ru-0.22.vosk"
@export var show_text_input := false

var _parser := preload("parser.gd").new()
var _map := ""
var _phase := ""
var _field: LineEdit
var _generation := 0
var _level := 0.0
var _bus := ""
var _capture: AudioEffectCapture
const LocalVosk := preload("local_vosk.gd")
var _worker: LocalVosk
var _mic: AudioStreamPlayer


var _panel: VBoxContainer
var _status := ""
var _permission: ConfirmationDialog
var _allowed := false
var _last_frames := 0
var _stalled_seconds := 0.0
var _stalled := false


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_panel = VBoxContainer.new()
	layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_field = LineEdit.new()
	_field.placeholder_text = "Приказ + Enter"
	_field.custom_minimum_size.x = 420
	_panel.add_child(_field)
	_field.text_submitted.connect(submit_text)
	_field.text_submitted.connect(func(_text: String) -> void: _field.clear())
	_panel.visible = show_text_input
	_permission = ConfirmationDialog.new()
	_permission.title = "Голосовые приказы"
	_permission.dialog_text = "Разрешить доступ к микрофону до выхода из игры?\nРечь обрабатывается локально без сохранения и отправки."
	_permission.ok_button_text = "Разрешить"
	_permission.cancel_button_text = "Без микрофона"
	add_child(_permission)
	_permission.confirmed.connect(_allow_microphone)
	_permission.canceled.connect(_deny_microphone)
	_publish_initial.call_deferred()


func _publish_initial() -> void:
	if _worker or _status != "":
		return
	if OS.get_name() != "Windows" or not FileAccess.file_exists(LocalVosk.RUNTIME) or not FileAccess.file_exists(model_path):
		_set_status("Нет модуля или модели · F2 текст", "missing")
	else:
		_set_status("F3 микрофон · F2 текст", "disabled")


func _allow_microphone() -> void:
	if _worker:
		return
	if not ProjectSettings.get_setting("audio/driver/enable_input", false) \
			or AudioServer.get_input_device_list().is_empty() or AudioServer.get_driver_name() == "Dummy":
		_set_status("Нет устройства ввода · F3 повторить")
		return
	_allowed = true
	_start_worker(AudioStreamMicrophone.new())


func _start_worker(source: AudioStream) -> void:
	_set_status("Загрузка модели…", "loading")
	_worker = LocalVosk.new()
	_worker.started.connect(_start_capture.bind(source), CONNECT_DEFERRED)
	_worker.failed.connect(_worker_failed, CONNECT_DEFERRED)
	_worker.final.connect(_worker_result, CONNECT_DEFERRED)
	if _worker.start(model_path, int(AudioServer.get_mix_rate())) != OK:
		_worker_failed()


func _worker_result(text: String, epoch: int) -> void:
	_on_final(1.0, text, epoch)


func _worker_failed() -> void:
	_stop_voice()
	_set_status("Ошибка Vosk · F3 повторить")


func _deny_microphone() -> void:
	_allowed = false
	_set_status("Доступ отклонён · F3 повторить", "denied")


func _set_status(message: String, state: String = "error") -> void:
	_status = message
	_panel.visible = not message.is_empty() or show_text_input or _field.has_focus() or not _field.text.is_empty()
	if message.is_empty():
		voice_status_changed.emit("ready", "Микрофон включён")
	else:
		voice_status_changed.emit(state, message)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F3 and _mic:
		get_viewport().set_input_as_handled()
		_stop_voice()
		_set_status("F3 микрофон · F2 текст", "disabled")
	elif event.keycode == KEY_F3 and not _worker and not _permission.visible:
		get_viewport().set_input_as_handled()
		_permission.popup_centered()
	elif event.keycode == KEY_F2:
		get_viewport().set_input_as_handled()
		if _field.has_focus():
			_field.release_focus()
			_panel.visible = not _status.is_empty() or show_text_input or not _field.text.is_empty()
		else:
			_panel.show()
			_field.grab_focus()


func _observe_capture(frames: int, delta: float) -> void:
	# A silent room still produces frames. Never use loudness to detect a stall.
	if frames != _last_frames:
		_last_frames = frames
		_stalled_seconds = 0.0
		if _stalled:
			_stalled = false
			_set_status("")
	elif not _stalled:
		_stalled_seconds += delta
		if _stalled_seconds >= 2.0:
			_stalled = true
			_set_status("Нет аудиоданных. Проверьте микрофон.")
			# Retire unfinished speech without erasing a typed order.
			_generation += 1
			if _capture:
				_capture.clear_buffer()


func _start_capture(source: AudioStream) -> void:
	if not _worker or (source is AudioStreamMicrophone and not _allowed):
		return
	var index := AudioServer.bus_count
	_bus = "VoiceCapture%d" % get_instance_id()
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, _bus)
	AudioServer.set_bus_mute(index, true)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.3
	AudioServer.add_bus_effect(index, _capture)
	_mic = AudioStreamPlayer.new()
	_mic.bus = _bus
	_mic.stream = source
	add_child(_mic)
	_mic.play()
	_set_status("")


func _on_map_changed(map_id: String) -> void:
	_map = map_id
	_on_battle_ended()


func _on_battle_ended() -> void:
	_phase = ""
	_clear_input()


func _on_finale_phase_changed(phase: String) -> void:
	if _phase == phase:
		return
	var reset_input := phase == "last_directive" or _phase == "last_directive"
	_phase = phase
	if reset_input:
		_clear_input()


func _clear_input() -> void:
	if _field:
		_field.clear()
	_generation += 1
	_level = 0.0
	speech_activity.emit(0.0)
	if _capture:
		_capture.clear_buffer()


func _on_final(_confidence: float, phrase: String, generation: int) -> void:
	if generation != _generation or _stalled:
		return
	transcript_changed.emit(phrase)
	_dispatch(phrase, true)


func submit_text(phrase: String) -> void:
	_dispatch(phrase, false)


func _dispatch(raw: String, spoken: bool) -> void:
	var phrase := _parser.normalize(raw)
	if _phase == "last_directive":
		if phrase in _parser.DIRECTIVES:
			last_directive_requested.emit()
		return

	var combat := _phase in ["buildup", "last_stand"]
	if combat and spoken:
		var count := _parser.rally_count(phrase)
		if count > 0:
			for i: int in range(count):
				rally_called.emit()
			return

	var command := _parser.parse_normalized(phrase, _map, combat)
	if not spoken:
		text_command_parsed.emit(command)
		return
	if not _capture and command.action != "none":
		_level = minf(1.0, _level + 0.65)
		speech_activity.emit(_level)
	command_parsed.emit(command)


func _process(delta: float) -> void:
	if _capture and _worker:
		_observe_capture(_capture.get_pushed_frames(), delta)
		var frames := _capture.get_buffer(_capture.get_frames_available())
		if not frames.is_empty() and _map == "river":
			_worker.submit(frames, _generation)
		var peak := 0.0
		for sample: Vector2 in frames:
			peak = maxf(peak, absf(sample.x))
		_level = maxf(_level, clampf((peak - 0.01) * 4.0, 0.0, 1.0))
	if _level > 0.0:
		_level = move_toward(_level, 0.0, delta / 1.8)
		speech_activity.emit(_level)


func _exit_tree() -> void:
	_stop_voice()


func _stop_voice() -> void:
	_allowed = false
	_generation += 1
	_stalled = false
	_stalled_seconds = 0.0
	_last_frames = 0
	_level = 0.0
	speech_activity.emit(0.0)
	if _worker:
		_worker.close()
		_worker = null
	_capture = null
	if _mic:
		_mic.stop()
		_mic.queue_free()
		_mic = null
		var index := AudioServer.get_bus_index(_bus)
		if index > 0:
			AudioServer.remove_bus(index)
