# Headless layout regression across window sizes. Game logic remains independent.
extends SceneTree

var failures := 0
var checks := 0
const PROFILE_FILES := ["user://ui.cfg","user://campaign.cfg","user://audio_settings.cfg"]
var original_profiles: Dictionary = {}

func preserve_profiles() -> void:
	for path: String in PROFILE_FILES:
		original_profiles[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null

func restore_profiles() -> void:
	for path: String in PROFILE_FILES:
		var contents: Variant = original_profiles.get(path)
		if contents == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var file := FileAccess.open(path,FileAccess.WRITE)
			if not file:
				check(false,"restore original "+path)
			else:
				file.store_buffer(contents)
				file.close()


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
	preserve_profiles()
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
		inspect_dialog_content(game.voice_practice_dialog,str(resolution)+" speech dialog")
		game.open_audio_settings()
		await process_frame
		check(count_dialogs(game)==1 and game.audio_dialog.visible,str(resolution)+" audio replaces speech dialog")
		check(game.audio_dialog.size.x<=resolution.x and game.audio_dialog.size.y<=resolution.y,str(resolution)+" audio dialog within window")
		inspect_dialog_content(game.audio_dialog,str(resolution)+" audio dialog")
		game.open_difficulty_menu()
		await process_frame
		check(count_dialogs(game)==1 and game.difficulty_dialog.visible,str(resolution)+" difficulty replaces audio dialog")
		check(game.difficulty_dialog.size.x<=resolution.x and game.difficulty_dialog.size.y<=resolution.y,str(resolution)+" difficulty dialog within window")
		inspect_dialog_content(game.difficulty_dialog,str(resolution)+" difficulty dialog")
		game.close_menu_dialogs()
		check(count_dialogs(game)==0,str(resolution)+" closes modal windows")
	await inspect_projected_radio_geometry(game)
	game.queue_free()
	await create_timer(0.8).timeout
	restore_profiles()
	print("Menu layout: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))

# Append to menu_layout.gd. This checks only final integrated projected-map
# and actual Radio rails; the native buttons are checked by inspect_controls.
func inspect_projected_radio_geometry(game: Node) -> void:
	var radio: Variant = game.get_node("Radio")
	var presenter: Variant = game.get_node("RadioPresentation")
	game.ui.set_reduced_motion(true)
	for font_size: int in [15,16]:
		var fixture := "Речь: "+("Щёлк, Шар, Широкая Шапка · ".repeat(7))
		var fitted: String = game.fit_ui_text(fixture,784,font_size)
		check(ThemeDB.fallback_font.get_string_size(fitted,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x <= 784.0,"long Cyrillic transcript fits measured rail")
		check(fitted.ends_with("…") and fitted.length() < fixture.length(),"long transcript visibly truncated")
	for id: String in game.MAPS:
		game.open_menu()
		game.open_menu_page("quick")
		game.set_duel(false)
		game.select_map(id)
		game.choose_mode(false)
		await process_frame
		radio._speak("res://audio/announcer/context_training_intro.ogg",radio.Priority.BRIEFING,true)
		presenter.sync_from_radio(0.1)
		check(presenter.visible,id+" actual speech has a visible radio rail")
		var radio_rects: Array = presenter.visual_rects()
		check(radio_rects.size()==2,id+" radio card + portrait")
		var labels: Array[Rect2] = []
		for slot: String in game.target_slots(id):
			var center: Vector2 = game.board_to_screen(game.active_target_slots[slot])
			# Actual grid marker dimensions from draw_grid_pad. Use the
			# occupied label (wider than a hover/selection label).
			var pad := Rect2(center-Vector2(16,9),Vector2(32,18))
			var label := Rect2(center+Vector2(-21,13),Vector2(42,18))
			for area: Rect2 in radio_rects:
				check(not area.intersects(label),id+"/"+slot+" radio overlaps position label "+str(label.intersection(area)))
				check(not area.intersects(pad),id+"/"+slot+" radio overlaps build pad")
			check(not label.intersects(Rect2(12,633,858,53)),id+"/"+slot+" mission/task rail overlaps projected label")
			check(not label.intersects(Rect2(12,690,808,48)),id+"/"+slot+" transcript rail overlaps projected label")
			for other: Rect2 in labels:
				check(not label.intersects(other),id+"/"+slot+" coordinate label overlap")
			labels.append(label)

	game.open_menu()

func inspect_dialog_content(dialog: AcceptDialog, context: String) -> void:
	var scrolls: Array[ScrollContainer] = []
	for child: Node in dialog.get_children():
		if child is ScrollContainer:
			scrolls.append(child)
	check(scrolls.size()==1,context+" has a scrollable content region")
	if scrolls.size()!=1:
		return
	var scroll: ScrollContainer = scrolls[0]
	var content := scroll.get_global_rect()
	var button := dialog.get_ok_button().get_global_rect()
	check(content.size.x>0 and content.size.y>0,context+" scroll content occupies visible space")
	check(button.size.x>0 and button.size.y>0,context+" OK occupies visible space")
	check(not content.intersects(button),context+" scroll content overlaps OK "+str(content.intersection(button)))
	var bounds := Rect2(Vector2.ZERO,Vector2(dialog.size)).grow(2.0)
	check(bounds.encloses(content),context+" scroll content exceeds window "+str(content))
	check(bounds.encloses(button),context+" confirmation exceeds window "+str(button))
