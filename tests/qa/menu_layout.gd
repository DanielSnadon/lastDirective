# Headless layout regression across window sizes. Game logic remains independent.
extends SceneTree

var failures := 0
var checks := 0

func _initialize() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func inspect_controls(game: Node, context: String) -> void:
	var visible: Array[Dictionary] = []
	for key: String in game.buttons:
		var b: Button = game.buttons[key]
		if b.is_visible_in_tree():
			visible.append({"key":key,"rect":b.get_global_rect()})
	if is_instance_valid(game.entry) and game.entry.is_visible_in_tree():
		visible.append({"key":"text_entry","rect":game.entry.get_global_rect()})
	var bounds := Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(2.0)
	for i: int in visible.size():
		var a: Dictionary = visible[i]
		var ar: Rect2 = a.rect
		check(bounds.encloses(ar),context+": "+a.key+" outside window "+str(ar))
		for j: int in range(i+1,visible.size()):
			var b: Dictionary = visible[j]
			var overlap: Rect2 = ar.intersection(b.rect)
			check(overlap.size.x<=1.5 or overlap.size.y<=1.5,context+": "+a.key+" overlaps "+b.key+" "+str(overlap))

func count_dialogs(game: Node) -> int:
	var count := 0
	for dialog: Window in [game.audio_dialog,game.voice_practice_dialog,game.difficulty_dialog]:
		count += int(is_instance_valid(dialog) and dialog.visible)
	return count

func run() -> void:
	root.size = Vector2i(1600,800)
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	var wide := "Речь: "+"Шщ".repeat(90)
	for font_size: int in [15,16]:
		var fitted: String = game.fit_ui_text(wide,784,font_size)
		check(ThemeDB.fallback_font.get_string_size(fitted,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x<=784 and fitted.ends_with("…"),"wide transcript fitted to separate rail")
	for resolution: Vector2i in [Vector2i(1600,800),Vector2i(1920,1080),Vector2i(1280,720),Vector2i(1024,768),Vector2i(800,600)]:
		root.size = resolution
		await process_frame
		game.resize()
		for page: String in ["home","quick","campaign","training"]:
			game.open_menu_page(page)
			game.refresh()
			await process_frame
			inspect_controls(game,str(resolution)+" "+page)
		game.open_menu_page("quick")
		game.set_duel(true)
		game.select_map("river")
		game.choose_mode(false)
		await process_frame
		game.refresh()
		inspect_controls(game,str(resolution)+" defense/duel")
		game.issue("build","mg_nest")
		game.refresh()
		inspect_controls(game,str(resolution)+" occupied position")
		game.set_orders_view(true)
		game.refresh()
		inspect_controls(game,str(resolution)+" order sidebar")
		game.set_rival_view(true)
		game.refresh()
		inspect_controls(game,str(resolution)+" rival view")
		game.set_orders_view(false)
		game.toggle_pause()
		game.refresh()
		inspect_controls(game,str(resolution)+" pause")
		game.open_menu()
		game.open_menu_page("training")
		game.choose_practice("guided")
		game.choose_mode(true)
		await process_frame
		game.voice_status("missing","Тест")
		game.refresh()
		inspect_controls(game,str(resolution)+" hybrid practice")
		game.open_menu()
		game.open_menu_page("training")
		game.open_voice_practice()
		await process_frame
		check(count_dialogs(game)==1 and game.voice_practice_dialog.visible,str(resolution)+" speech dialog")
		check(game.voice_practice_dialog.size.x<=resolution.x and game.voice_practice_dialog.size.y<=resolution.y,str(resolution)+" speech dialog within window")
		game.open_audio_settings()
		await process_frame
		check(count_dialogs(game)==1 and game.audio_dialog.visible,str(resolution)+" audio replaces speech dialog")
		check(game.audio_dialog.size.x<=resolution.x and game.audio_dialog.size.y<=resolution.y,str(resolution)+" audio dialog within window")
		game.open_difficulty_menu()
		await process_frame
		check(count_dialogs(game)==1 and game.difficulty_dialog.visible,str(resolution)+" difficulty replaces audio dialog")
		check(game.difficulty_dialog.size.x<=resolution.x and game.difficulty_dialog.size.y<=resolution.y,str(resolution)+" difficulty dialog within window")
		game.close_menu_dialogs()
		check(count_dialogs(game)==0,str(resolution)+" closes modal windows")
	game.queue_free()
	await create_timer(0.8).timeout
	print("Menu layout: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
