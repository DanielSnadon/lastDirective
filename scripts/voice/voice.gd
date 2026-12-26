extends Node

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
var _model: Resource
var _recognizer: Node
var _mic: AudioStreamPlayer
var _mouse_hint: Label


var _panel: VBoxContainer
var _reason: Label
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
	_reason = Label.new()
	_panel.add_child(_reason)
	_mouse_hint = Label.new()
	_mouse_hint.text = "Текстовые приказы не подключены. Управляйте мышью."
	_panel.add_child(_mouse_hint)
	_update_mouse_hint.call_deferred()
	_field = LineEdit.new()
	_field.placeholder_text = "Приказ + Enter"
	_field.custom_minimum_size.x = 420
	_panel.add_child(_field)
	_field.text_submitted.connect(submit_text)
	_field.text_submitted.connect(func(_text: String) -> void: _field.clear())
	_set_status(_start_microphone())


func _set_status(message: String) -> void:
	_reason.text = message
	_reason.visible = not message.is_empty()
	_panel.visible = _reason.visible or show_text_input or _field.has_focus() or not _field.text.is_empty()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		get_viewport().set_input_as_handled()
		if _field.has_focus():
			_field.release_focus()
			_set_status(_reason.text)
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
				_reset_recognizer()


func _update_mouse_hint() -> void:
	if _mouse_hint:
		_mouse_hint.visible = text_command_parsed.get_connections().is_empty()


func _start_microphone() -> String:
	if not ClassDB.class_exists("SpeechRecognizer"):
		return "Модуль gdvosk не установлен."
	if not ResourceLoader.exists(model_path):
		return "Модель распознавания не найдена."
	if not ProjectSettings.get_setting("audio/driver/enable_input", false) \
			or AudioServer.get_input_device_list().is_empty() or AudioServer.get_driver_name() == "Dummy":
		return "Микрофон недоступен. "
	_model = load(model_path)
	if not _model or not _model.is_class("VoskModel"):
		return "Модель недоступна. "
	return _start_capture(AudioStreamMicrophone.new())


func _start_capture(source: AudioStream) -> String:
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
	_reset_recognizer()
	_mic.play()
	return ""


func _on_map_changed(map_id: String) -> void:
	_map = map_id
	_update_mouse_hint()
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
		_reset_recognizer()


func _reset_recognizer() -> void:
	if _recognizer:
		_recognizer.set_process(false)
		_recognizer.queue_free()
		_recognizer = null
	_capture.clear_buffer()
	if _map not in ["river", "port"]:
		return
	_recognizer = ClassDB.instantiate("SpeechRecognizer") as Node
	_recognizer.set("recording_bus_name", _bus)
	_recognizer.set("vosk_model", _model)
	_recognizer.connect("result", _on_final.bind(_generation))
	add_child(_recognizer)


func _on_final(_confidence: float, phrase: String, generation: int) -> void:
	if generation != _generation or _stalled:
		return
	_dispatch(phrase, true)


func submit_text(phrase: String) -> void:
	_update_mouse_hint()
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
	if command.action != "none":
		_level = minf(1.0, _level + 0.65)
		speech_activity.emit(_level)
	command_parsed.emit(command)


func _process(delta: float) -> void:
	if _capture and _recognizer:
		_observe_capture(_capture.get_pushed_frames(), delta)
	if _level > 0.0:
		_level = move_toward(_level, 0.0, delta / 1.8)
		speech_activity.emit(_level)


func _exit_tree() -> void:
	if _mic:
		_mic.stop()
		var index := AudioServer.get_bus_index(_bus)
		if index > 0:
			AudioServer.remove_bus(index)
