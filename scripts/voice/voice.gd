extends Node

signal voice_status_changed(state: String, detail: String)
signal transcript_changed(text: String)
signal interpretation_changed(text: String)
signal command_parsed(command: Dictionary)
signal text_command_parsed(command: Dictionary)
signal tower_skill_requested(slot_id: String, from_voice: bool)
signal named_skill_requested(slot_id: String, name: String, from_voice: bool)
signal maintenance_requested(action: String, slot_id: String)
signal tactical_requested(action: String, arg: String)
signal start_wave_requested()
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
var last_interpretation := ""
var _last_discarded := 0
const CONTINUATION_MS := 2500
var _pending_prefix := ""
var _pending_kind := ""
var _pending_epoch := -1
var _pending_until := 0
var _bus := ""
var _capture: AudioEffectCapture
const LocalVosk := preload("local_vosk.gd")
const SpeechFusion := preload("speech_fusion.gd")
var _worker: LocalVosk
var _mic: AudioStreamPlayer


var _panel: VBoxContainer
var _status := ""
var _permission: ConfirmationDialog
const SETTINGS := "user://voice_input.cfg"
var _settings_file := SETTINGS
var _choice := OptionButton.new()
var _warning := Label.new()
var _preferred := ""
var _backend := "vosk"
var _active_backend := ""
var _runtime_note := ""
var _backend_choice := OptionButton.new()
var _backend_note := Label.new()
var _next_check := 0
var _session := 0
var _menu := false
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
	var config := ConfigFile.new()
	if config.load(_settings_file) == OK:
		_preferred = str(config.get_value("input", "device", ""))
		_backend = str(config.get_value("input", "backend", "vosk"))
	var form := VBoxContainer.new()
	form.custom_minimum_size.x = 480
	form.add_theme_constant_override("separation", 10)
	_permission.add_child(form)
	var question := Label.new()
	question.text = "Разрешить доступ к выбранному микрофону?"
	form.add_child(question)
	_choice.fit_to_longest_item = false
	_choice.clip_text = true
	_choice.item_selected.connect(_select_device)
	form.add_child(_choice)
	_warning.clip_text = true
	_warning.add_theme_color_override("font_color", Color("ffcb83"))
	form.add_child(_warning)
	var backend_title := Label.new()
	backend_title.text = "Локальная модель речи"
	form.add_child(backend_title)
	_backend_choice.fit_to_longest_item = false
	_backend_choice.item_selected.connect(_select_backend)
	form.add_child(_backend_choice)
	_backend_note.text = ""
	_backend_note.add_theme_font_size_override("font_size", 13)
	_backend_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(_backend_note)
	var note := Label.new()
	note.text = "Речь обрабатывается на компьютере без записи.\nF3 отключает микрофон. F2 открывает текстовый ввод."
	form.add_child(note)
	_permission.ok_button_text = "Разрешить"
	_permission.cancel_button_text = "Без микрофона"
	add_child(_permission)
	_permission.confirmed.connect(_allow_microphone)
	_permission.canceled.connect(_deny_microphone)
	_publish_initial.call_deferred()


func _select_device(index: int) -> void:
	_update_permission_button()
	_warning.visible = index < 0
	if index < 0:
		_choice.text = "Выберите микрофон"
		_choice.tooltip_text = ""
	if index >= 0:
		_choice.tooltip_text = _choice.get_item_metadata(index)


func _update_permission_button() -> void:
	_permission.get_ok_button().disabled = _choice.selected < 0 or _backend_choice.selected < 0 or _backend_choice.is_item_disabled(_backend_choice.selected)


func _select_backend(_index: int) -> void:
	_update_permission_button()


# Shared by the game settings and optional F3 device dialog. Reading or
# saving this preference never opens a microphone or creates a worker.
func _backend_available(id: String) -> bool:
	return LocalVosk.backend_available(model_path, id)


func get_backend_options() -> Array[Dictionary]:
	var vosk := _backend_available("vosk")
	var tone := _backend_available("tone")
	var classic := _backend_available("vosk_classic")
	var selected := _backend if _backend_available(_backend) else ("vosk" if vosk else ("tone" if tone else ("vosk_classic" if classic else "")))
	var unsupported := OS.get_name() != "Windows"
	var unavailable := "Требуется Windows x64" if unsupported else "Нет локальной модели или runtime.zip Vosk"
	return [
		{"id":"vosk", "label":"Vosk · игровые команды", "available":vosk, "selected":selected == "vosk", "reason":"Автовыбор классического Vosk при сбое запуска" if vosk else unavailable},
		{"id":"tone", "label":"T-one · экспериментальная", "available":tone, "selected":selected == "tone", "reason":"" if tone else ("Требуется Windows x64" if unsupported else "Не установлен локальный пакет T-one")},
		{"id":"vosk_classic", "label":"Vosk · классический", "available":classic, "selected":selected == "vosk_classic", "reason":"Одна модель без дополнительного игрового словаря" if classic else unavailable},
	]


func set_backend_preference(id: String) -> bool:
	if not _backend_available(id):
		return false
	var config := ConfigFile.new()
	config.load(_settings_file)
	config.set_value("input", "backend", id)
	if config.save(_settings_file) != OK:
		return false
	_backend = id
	if _permission and _permission.visible:
		_refresh_backends()
	return true


func _refresh_backends() -> void:
	_backend_choice.clear()
	var index := -1
	var tone := false
	for option: Dictionary in get_backend_options():
		_backend_choice.add_item(option.label if option.available else "%s · %s" % [option.label, option.reason])
		var i := _backend_choice.item_count - 1
		_backend_choice.set_item_metadata(i, option.id)
		_backend_choice.set_item_disabled(i, not option.available)
		if option.available and option.selected:
			index = i
		if option.id == "tone":
			tone = option.available
	_backend_choice.select(index)
	_backend_note.text = "Vosk: игровой словарь; если запуск не удаётся, автоматически включается классический Vosk. T-one: отдельный движок на CPU." if tone else "Vosk: игровой словарь или классический режим. T-one необязательна; игра ничего не загружает."
	_update_permission_button()


func _refresh_devices(devices: PackedStringArray, wanted: String) -> void:
	_choice.clear()
	for device: String in devices:
		_choice.add_item("По умолчанию в Windows" if device == "Default" else device)
		_choice.set_item_metadata(_choice.item_count - 1, device)
	var index := devices.find(wanted) if wanted != "" else (0 if devices.size() else -1)
	_choice.select(index)
	_warning.text = "Нет устройств ввода." if devices.is_empty() else "Выбранный микрофон недоступен. Выберите другой.\n%s" % wanted
	_select_device(index)


func _device_lost() -> void:
	_stop_voice()
	_set_status("Микрофон отключён · %s · F3 выбрать другой" % _preferred)


func _publish_initial() -> void:
	if _worker or _status != "":
		return
	if not _backend_available("vosk") and not _backend_available("tone") and not _backend_available("vosk_classic"):
		_set_status("Нет модуля или модели · F2 текст", "missing")
	elif _preferred != "" and not AudioServer.get_input_device_list().has(_preferred):
		_set_status("Микрофон отключён · %s · F3 выбрать другой" % _preferred)
	else:
		_set_status("F3 микрофон · F2 текст", "disabled")


func _on_menu_opened() -> void:
	_menu = true
	_phase = ""
	_field.clear()
	_field.release_focus()
	_on_voice_mode_requested(false)


func _on_voice_mode_requested(enabled: bool) -> void:
	if not enabled:
		_permission.hide()
		_stop_voice()
		_set_status("F3 микрофон · F2 текст", "disabled")
		_panel.hide()
		return
	if _worker or _permission.visible:
		return
	_refresh_backends()
	_refresh_devices(AudioServer.get_input_device_list(), _preferred)
	_permission.reset_size()
	_permission.popup_centered()


func _allow_microphone() -> void:
	if _worker:
		return
	if not ProjectSettings.get_setting("audio/driver/enable_input", false) \
			or AudioServer.get_input_device_list().is_empty() or AudioServer.get_driver_name() == "Dummy":
		_set_status("Нет устройства ввода · F3 повторить")
		return
	if _choice.selected < 0 or _backend_choice.selected < 0 or _backend_choice.is_item_disabled(_backend_choice.selected):
		return
	_backend = str(_backend_choice.get_item_metadata(_backend_choice.selected))
	_preferred = _choice.get_item_metadata(_choice.selected)
	if not AudioServer.get_input_device_list().has(_preferred):
		_device_lost()
		return
	_save_device()
	_allowed = true
	_start_worker(AudioStreamMicrophone.new())


func _save_device() -> bool:
	var config := ConfigFile.new()
	config.load(_settings_file)
	config.set_value("input", "device", _preferred)
	config.set_value("input", "backend", _backend)
	if config.save(_settings_file) != OK:
		push_warning("Не удалось сохранить выбор микрофона")
		return false
	return true


func _start_worker(source: AudioStream) -> void:
	_active_backend = _backend
	_runtime_note = ""
	_set_status("Загрузка модели %s…" % _backend_label(), "loading")
	_worker = LocalVosk.new()
	_worker.mode_changed.connect(_worker_mode.bind(_session), CONNECT_DEFERRED)
	_worker.started.connect(_start_capture.bind(source, _session), CONNECT_DEFERRED)
	_worker.failed.connect(_worker_failed.bind(_session), CONNECT_DEFERRED)
	_worker.final.connect(_worker_result, CONNECT_DEFERRED)
	_worker.hypotheses.connect(_worker_hypotheses, CONNECT_DEFERRED)
	if _worker.start(model_path, int(AudioServer.get_mix_rate()), _active_backend) != OK:
		_worker_failed(_session)


func _worker_mode(mode: String, note: String, session: int) -> void:
	if session != _session or not _worker:
		return
	_active_backend = mode
	_runtime_note = note


func _worker_result(text: String, epoch: int) -> void:
	_on_final(1.0, text, epoch)


func _worker_hypotheses(free: Dictionary, grammar: Dictionary, epoch: int) -> void:
	if epoch != _generation or _stalled or _menu:
		return
	# Finale is unchanged: only the unrestricted, exact phrase may act.
	if _phase == "last_directive":
		_on_final(1.0,str(free.get("text","")),epoch)
		return
	var choice := SpeechFusion.choose(free,grammar,_parser,_map,_phase in ["buildup","last_stand"])
	if choice.reason != "":
		_clear_continuation()
		transcript_changed.emit(choice.heard)
		_publish_interpretation(choice.reason)
		return
	if choice.corrected:
		transcript_changed.emit(choice.heard+" → "+choice.text)
		_dispatch(choice.text,true)
		return
	if choice.text != "":
		_on_final(1.0,choice.text,epoch)


func _worker_failed(session: int) -> void:
	if session != _session:
		return
	var failed_name := _backend_label()
	var detail := _worker.last_error if _worker and not _worker.last_error.is_empty() else "не удалось запустить локальный процесс"
	_stop_voice()
	_set_status("Ошибка %s: %s · F3 выбрать модель / F2 текст" % [failed_name,detail])


func _backend_label() -> String:
	var backend := _active_backend if _active_backend != "" else _backend
	if backend == "tone":
		return "T-one"
	return "Vosk (классический)" if backend == "vosk_classic" else "Vosk"


func _deny_microphone() -> void:
	_allowed = false
	_set_status("Доступ отклонён · F3 повторить", "denied")


func _set_status(message: String, state: String = "error") -> void:
	_status = message
	_panel.visible = not message.is_empty() or show_text_input or _field.has_focus() or not _field.text.is_empty()
	if message.is_empty():
		var note := " · игровой режим недоступен: " + _runtime_note if not _runtime_note.is_empty() else ""
		voice_status_changed.emit("ready", "Микрофон включён · %s%s" % [_backend_label(),note])
	else:
		voice_status_changed.emit(state, message)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F3 and _mic:
		get_viewport().set_input_as_handled()
		_on_voice_mode_requested(false)
	elif event.keycode == KEY_F3 and not _worker and not _permission.visible:
		get_viewport().set_input_as_handled()
		_on_voice_mode_requested(true)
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


func _start_capture(source: AudioStream, session: int) -> void:
	if session != _session:
		return
	if not _worker or (source is AudioStreamMicrophone and not _allowed):
		return
	if source is AudioStreamMicrophone:
		if not AudioServer.get_input_device_list().has(_preferred):
			_device_lost()
			return
		AudioServer.input_device = _preferred
		_next_check = Time.get_ticks_msec() + 1500
	var index := AudioServer.bus_count
	_bus = "VoiceCapture%d" % get_instance_id()
	AudioServer.add_bus()
	AudioServer.set_bus_name(index, _bus)
	AudioServer.set_bus_mute(index, true)
	_capture = AudioEffectCapture.new()
	# A slightly deeper local capture buffer avoids losing syllables on a slow frame.
	_capture.buffer_length = 0.6
	_last_discarded = 0
	AudioServer.add_bus_effect(index, _capture)
	_mic = AudioStreamPlayer.new()
	_mic.bus = _bus
	_mic.stream = source
	add_child(_mic)
	_mic.play()
	_set_status("")


func _on_map_changed(map_id: String) -> void:
	_menu = false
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
	_clear_continuation()
	if _field:
		_field.clear()
	_generation += 1
	_level = 0.0
	_publish_interpretation("")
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


func _clear_continuation() -> void:
	_pending_prefix = ""
	_pending_kind = ""
	_pending_epoch = -1
	_pending_until = 0


func _publish_interpretation(value: String) -> void:
	last_interpretation = value
	interpretation_changed.emit(value)


func _dispatch(raw: String, spoken: bool) -> void:
	if _menu:
		return
	var phrase := _parser.normalize(raw.left(451))
	# Keep the special endgame window exact and isolated. Never extract the
	# decisive phrase from unrelated speech or a compound instruction.
	if _phase == "last_directive":
		_clear_continuation()
		if raw.length() <= 450 and phrase in _parser.DIRECTIVES:
			_publish_interpretation("Распознано: финальная директива")
			last_directive_requested.emit()
		else:
			_publish_interpretation("Не распознано · нужна точная финальная фраза")
		return

	var combat := _phase in ["buildup", "last_stand"]
	if combat and spoken and raw.length() <= 450:
		var count := _parser.rally_count(phrase)
		if count > 0:
			_clear_continuation()
			_publish_interpretation("Распознано: поддержка ×%d" % count)
			for i: int in range(count):
				rally_called.emit()
			return

	var actions: Array[Dictionary] = _parser.parse_utterance(raw,_map,combat)
	# The bundled offline worker emits endpointed finals, not partial
	# hypotheses. If one complete object or place arrives alone, retain it
	# for a short window; only its exact complementary fragment can join.
	# Never guess which building the player intended from a location alone.
	var joined := false
	# A literal previously heard cell may complete an immediate selected-
	# cell shortcut in the same short continuation window. A bare ability
	# with no preceding cell still uses the currently highlighted cell.
	if spoken and actions.size() == 1 and actions[0].kind == "tactic" and actions[0].arg == "@selected" and _pending_kind == "place" and _pending_epoch == _generation and Time.get_ticks_msec() <= _pending_until:
		if actions[0].action.begins_with("support_selected:") and _parser.Coordinates.is_id(_pending_prefix):
			var combined: Array[Dictionary] = _parser.parse_utterance(raw+" "+_pending_prefix,_map,combat)
			if combined.size() == 1 and combined[0].kind == "order" and combined[0].order.action == "ability":
				actions = combined
				joined = true
	if spoken and actions.is_empty() and not _pending_prefix.is_empty() and _pending_epoch == _generation and Time.get_ticks_msec() <= _pending_until:
		var combined: Array[Dictionary] = []
		if _pending_kind == "place":
			var object := _parser.continuation_object(raw,_map)
			if object != "":
				combined = _parser.parse_utterance(object+" на "+_pending_prefix,_map,combat)
				# New non-building reverse continuation is explicit only for a
				# literal grid cell; preserve the old named-place behavior.
				if combined.size() == 1 and combined[0].kind == "order" and combined[0].order.action == "ability" and not _parser.Coordinates.is_id(_pending_prefix):
					combined.clear()
		else:
			var place := _parser.continuation_place(raw,_map,_pending_kind == "object")
			if place != "":
				combined = _parser.parse_utterance(_pending_prefix+" на "+place,_map,combat)
		if combined.size() == 1:
			actions = combined
			joined = true
	_clear_continuation()
	if actions.is_empty():
		var hint := "Не понял · назовите башню и позицию"
		if spoken:
			var prefix := _parser.incomplete_prefix(raw,_map)
			if prefix != "":
				_pending_prefix = prefix
				var object := _parser.object_label(prefix,_map)
				_pending_kind = "object" if object != "" else "action"
				hint = "Распознал начало: %s · назовите позицию" % object if object != "" else "Распознал начало · назовите позицию"
			else:
				var place := _parser.continuation_place(raw,_map,true,true)
				if place != "":
					_pending_prefix = place
					_pending_kind = "place"
					hint = "Распознал позицию: %s · назовите башню или способность" % _parser.place_label(place,_map) if _parser.Coordinates.is_id(place) else "Распознал позицию: %s · назовите башню" % _parser.place_label(place,_map)
			if _pending_prefix != "":
				_pending_epoch = _generation
				_pending_until = Time.get_ticks_msec() + CONTINUATION_MS
		_publish_interpretation(hint)
		var empty := {"action":"none","target":"","tower_type":"","ability_name":""}
		if spoken:
			command_parsed.emit(empty)
		else:
			text_command_parsed.emit(empty)
		return

	# Snapshot before callbacks. Restart, map change, entering menu or the
	# final window may invalidate the transcript partway through dispatch.
	var epoch := _generation
	var labels := PackedStringArray()
	var corrections := PackedStringArray()
	for action: Dictionary in actions:
		if epoch != _generation or _menu or _phase == "last_directive":
			break
		labels.append(action.label)
		var correction: String = action.get("correction","")
		if correction != "" and correction not in corrections:
			corrections.append(correction)
		match action.kind:
			"tactic":
				if action.action.begins_with("skill_named:"):
					named_skill_requested.emit(action.arg,action.action.trim_prefix("skill_named:"),spoken)
				else:
					tactical_requested.emit(action.action,action.arg)
			"maintenance":
				maintenance_requested.emit(action.action,action.arg)
			"wave":
				start_wave_requested.emit()
			"order":
				var command: Dictionary = action.order
				if command.action == "skill":
					tower_skill_requested.emit(command.target,spoken)
				elif not spoken:
					text_command_parsed.emit(command)
				else:
					if not _capture:
						_level = minf(1.0, _level + 0.65)
						speech_activity.emit(_level)
					command_parsed.emit(command)
	if not _menu and (epoch == _generation or not labels.is_empty()):
		var report := ("Распознано (%d): " % labels.size()) + " → ".join(labels)
		if joined:
			report += " · из двух фраз"
		if not corrections.is_empty():
			report += " · поправка: " + ", ".join(corrections)
		if _parser.skipped_fragments > 0:
			report += " · пропущено %d" % _parser.skipped_fragments
		if labels.size() < actions.size():
			report += " · остальные отменены после смены сцены"
		_publish_interpretation(report)


func _process(delta: float) -> void:
	if not _pending_prefix.is_empty() and (_pending_epoch != _generation or Time.get_ticks_msec() > _pending_until):
		var place_first := _pending_kind == "place"
		_clear_continuation()
		_publish_interpretation("Башня не названа · повторите приказ" if place_first else "Позиция не названа · повторите приказ")
	if _allowed and _mic and Time.get_ticks_msec() >= _next_check:
		_next_check = Time.get_ticks_msec() + 1000
		if not AudioServer.get_input_device_list().has(_preferred) or (_preferred != "Default" and AudioServer.input_device != _preferred):
			_device_lost()
			return
	if _capture and _worker:
		_observe_capture(_capture.get_pushed_frames(), delta)
		var lost := _capture.get_discarded_frames()
		if lost != _last_discarded:
			_last_discarded = lost
			_generation += 1
			_capture.clear_buffer()
			_publish_interpretation("Пропуск аудио · повторите приказ")
		var frames := _capture.get_buffer(_capture.get_frames_available())
		if not frames.is_empty() and _parser.vocabulary(_map) in ["river", "port"]:
			if not _worker.submit(frames, _generation):
				# A dropped PCM segment must never be joined to a new phrase.
				_generation += 1
				_capture.clear_buffer()
				_publish_interpretation("Распознавание не успело · повторите приказ")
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
	_clear_continuation()
	_session += 1
	_allowed = false
	_generation += 1
	_stalled = false
	_stalled_seconds = 0.0
	_last_frames = 0
	_level = 0.0
	speech_activity.emit(0.0)
	_capture = null
	if _mic:
		_mic.stop()
		_mic.queue_free()
		_mic = null
		var index := AudioServer.get_bus_index(_bus)
		if index > 0:
			AudioServer.remove_bus(index)
	if _worker:
		_worker.close()
		_worker = null
	_active_backend = ""
	_runtime_note = ""
