extends Node

signal command_parsed(command: Dictionary)
signal text_command_parsed(command: Dictionary)
signal speech_activity(level: float)

# Both names refer to the same event.
var command_received: Signal:
	get:
		return command_parsed

@export_file("*.vosk") var model_path := "res://addons/vosk-model-small-ru-0.22.vosk"
@export var show_text_input := false

var _parser := preload("parser.gd").new()
var _map := ""
var _generation := 0
var _level := 0.0
var _bus := ""
var _capture: AudioEffectCapture
var _model: Resource
var _recognizer: Node
var _mic: AudioStreamPlayer
var _mouse_hint: Label


func _ready() -> void:
	var status := _start_microphone()
	if not status.is_empty() or show_text_input:
		var layer := CanvasLayer.new()
		add_child(layer)
		var panel := VBoxContainer.new()
		layer.add_child(panel)
		panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		if not status.is_empty():
			var reason := Label.new()
			reason.text = status
			panel.add_child(reason)
		_mouse_hint = Label.new()
		_mouse_hint.text = "Текстовые приказы не подключены. Управляйте мышью."
		panel.add_child(_mouse_hint)
		_update_mouse_hint.call_deferred()
		var field := LineEdit.new()
		field.placeholder_text = "Приказ + Enter"
		field.custom_minimum_size.x = 420
		panel.add_child(field)
		field.text_submitted.connect(submit_text)
		field.text_submitted.connect(func(_text: String) -> void: field.clear())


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
	var index := AudioServer.bus_count
	_bus = "VoiceCapture%d" % get_instance_id()
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, _bus)
	AudioServer.set_bus_mute(index, true)
	_capture = AudioEffectCapture.new()
	AudioServer.add_bus_effect(index, _capture)
	_mic = AudioStreamPlayer.new()
	_mic.bus = _bus
	_mic.stream = AudioStreamMicrophone.new()
	add_child(_mic)
	_mic.play()
	_reset_recognizer()
	return ""


func _on_map_changed(map_id: String) -> void:
	_map = map_id
	_update_mouse_hint()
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
	if generation != _generation:
		return
	var command := _parser.parse(phrase, _map)
	if command.action != "none":
		_level = minf(1.0, _level + 0.65)
		speech_activity.emit(_level)
	command_parsed.emit(command)


func submit_text(phrase: String) -> void:
	_update_mouse_hint()
	text_command_parsed.emit(_parser.parse(phrase, _map))


func _process(delta: float) -> void:
	if _level > 0.0:
		_level = move_toward(_level, 0.0, delta / 1.8)
		speech_activity.emit(_level)


func _exit_tree() -> void:
	if _mic:
		_mic.stop()
		var index := AudioServer.get_bus_index(_bus)
		if index > 0:
			AudioServer.remove_bus(index)
