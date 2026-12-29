# Run in a separate test profile:
# godot --headless --script res://tests/qa/eye_ui.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
var failures := 0

func _initialize() -> void:
	create_timer(60).timeout.connect(func() -> void: quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	root.size = Vector2i(1600,800)
	var backup := {}
	for path: String in ["user://ui.cfg","user://audio_settings.cfg","user://campaign.cfg"]:
		backup[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	var game: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	game.select_map("river")
	game.set_duel(true)
	game.choose_mode(false)
	await process_frame
	game.refresh()
	check(game.opponent_available(),"duel has live opponent")
	check(game.buttons.orders.visible and game.buttons.rival_map.visible,"two separate duel tabs")
	var funds: int = game.money
	game.buttons.rival_map.pressed.emit()
	check(game.rival_map_view and game.orders_tab,"full opponent map opens")
	check(not game.buttons.mg_nest.visible and game.buttons.sendI.visible,"only order sidebar exposed")
	game.buttons.rival_map.pressed.emit()
	check(not game.rival_map_view and not game.orders_tab and game.buttons.mg_nest.visible,"own map and tower input restored")
	game.buttons.orders.pressed.emit()
	check(game.orders_tab and not game.rival_map_view,"separate orders sidebar on own map")
	game.buttons.orders.pressed.emit()
	check(not game.orders_tab and game.buttons.mg_nest.visible,"own sidebar restored")
	check(game.money == funds and game.wave.index == 0,"view navigation changes no gameplay")
	var event := InputEventKey.new()
	event.keycode = KEY_F4
	event.pressed = true
	root.push_input(event,true)
	check(game.rival_map_view,"F4 shortcut")
	game.tactical("rival_map","hide")
	check(not game.rival_map_view,"voice-style view action")
	game.tactical("orders_tab","hide")
	check(not game.orders_tab,"voice-style own sidebar action")
	game.remember_phrase("проверочный текст")
	game.remember_interpretation("Распознано · 2 команды")
	check(game.voice_interpretation.contains("2 команды"),"recognition feedback")
	game.toggle_pause()
	game.refresh()
	check(game.buttons.audio_pause.visible,"audio settings from pause")
	game.open_audio_settings()
	await process_frame
	check(is_instance_valid(game.audio_dialog) and game.audio_dialog.visible,"audio modal opens")
	var voice_module := game.get_node_or_null("Voice")
	var backend_selector := game.audio_dialog.find_child("speech_backend",true,false) as OptionButton
	check(voice_module != null and backend_selector != null,"speech backend selector in settings")
	if voice_module and backend_selector:
		var options: Array = voice_module.call("get_backend_options")
		check(backend_selector.item_count==options.size() and options.size()==3 and options.map(func(item: Dictionary) -> String: return str(item.id))==["vosk","tone","vosk_classic"],"Game Vosk, T-one and classic fallback shown")
		for index: int in options.size():
			var info: Dictionary = options[index]
			check(str(backend_selector.get_item_metadata(index))==info.id and backend_selector.is_item_disabled(index)==(not bool(info.available)),"backend availability reflected")
		check(voice_module.get("_worker")==null and not voice_module.get("_permission").visible,"settings never opens or starts microphone")
	var radio := game.get_node_or_null("Radio")
	var slider := game.audio_dialog.find_child("music",true,false) as HSlider
	check(radio != null and slider != null,"music setting control")
	if radio and slider:
		slider.value = 34
		check(is_equal_approx(float(radio.call("get_audio_settings").get("music",-1)),34.0),"music slider applies to mixer")
		var mute := game.audio_dialog.find_child("mute",true,false) as CheckButton
		check(mute != null,"mute control")
		if mute:
			mute.button_pressed = true
			check(bool(radio.call("get_audio_settings").get("mute",false)),"mute value applied")
	game.close_audio_settings()
	check(not game.audio_dialog.visible,"audio dialog closes")
	game.open_menu()
	check(game.in_menu and not game.rival_map_view and not game.orders_tab,"opponent view reset in menu")
	game.open_menu_page("training")
	check(game.buttons.training_voicecheck.visible,"training speech check entry")
	game.buttons.training_voicecheck.pressed.emit()
	await process_frame
	check(is_instance_valid(game.voice_practice_dialog) and game.voice_practice_dialog.visible,"speech check modal opens")
	var recognized := game.practice_check_phrase("ну поставь элитку на мост и прокачай ее, потом начни волну","river")
	check(recognized.contains("1.") and recognized.contains("2.") and recognized.contains("3."),"three ordered interpretation labels")
	check(game.practice_check_phrase("ракетка","river").begins_with("Не распознано"),"isolated noise rejected")
	check(game.in_menu and game.wave.index == 0 and game.money == funds,"speech practice never executes commands")
	game.close_audio_settings()
	game.queue_free()
	await create_timer(0.6).timeout
	for path: String in backup:
		var old: Variant = backup[path]
		if old == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var file := FileAccess.open(path,FileAccess.WRITE)
			if not file:
				check(false,"restore test profile "+path)
			else:
				file.store_buffer(old)
				file.close()
	print("Eye UI failures: ", failures)
	quit(int(failures > 0))
