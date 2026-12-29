# Actual game scene, native Control events, projection, and co-op interactions.
extends SceneTree
const Sheet := preload("res://scripts/core/command_sheet.gd")
const Game := preload("res://scripts/core/main.gd")
var checks:=0
var failures:=0
var game: Game
func _initialize() -> void:
	create_timer(45).timeout.connect(func()->void:quit(2))
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func motion(point: Vector2, held:=false) -> void:
	var mouse:=InputEventMouseMotion.new()
	mouse.position=point
	mouse.global_position=point
	mouse.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(mouse,true)
func press(point: Vector2, held: bool) -> void:
	var mouse:=InputEventMouseButton.new()
	mouse.position=point
	mouse.global_position=point
	mouse.pressed=held
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(mouse,true)
func click(point: Vector2) -> void:
	motion(point)
	press(point,true)
	press(point,false)
func key(code: Key, unicode:=0) -> void:
	for down: bool in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.unicode=unicode
		event.pressed=down
		root.push_input(event,true)
func drag(start: Vector2, finish: Vector2) -> void:
	motion(start)
	press(start,true)
	motion(finish,true)
	press(finish,false)
func visible_inside() -> bool:
	return Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(1).encloses(game.help_sheet.get_global_rect())
func launch(coop:=false) -> void:
	game.open_menu()
	game.open_menu_page("quick")
	game.select_map("river")
	if coop:
		game.set_coop_mode()
	else:
		game.set_duel(false)
	game.choose_mode(false)
	game.set_physics_process(false)
	await process_frame
	game.refresh()
func run() -> void:
	root.size=Vector2i(1600,800)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await launch()
	var sheet:=game.help_sheet
	check(not sheet.visible and not game.show_help and game.buttons.help.visible,"small help button, no default modal")
	check(game.buttons.help.get_global_rect().size.x<=48 and game.buttons.help.position.x>1200,"help sits at upper playfield corner")
	click(game.buttons.help.get_global_rect().get_center())
	await process_frame
	await process_frame
	check(sheet.visible and game.show_help and not game.paused and not game.menu_dialog_open(),"click opens nonmodal sheet")
	check(visible_inside(),"default sheet inside viewport")
	# Fixture parser doubles as regression for export fallback and real doc rows.
	var parsed:=Sheet.parse_markdown("# Команды\n- **Выбрать** `A1`\n## Ветки\n- Усиль башню\n- Мощь\n")
	check(parsed.size()==2 and parsed[0].rows[0]=="•  Выбрать A1" and parsed[1].rows.size()==2,"Markdown is displayed as plain heading/list")
	if FileAccess.file_exists(Sheet.DOCUMENT):
		check(sheet.loaded_document and sheet.sections.size()>=4 and sheet.filtered_count>=12,"actual complete Markdown resource loaded, not fallback")
	else:
		check(not sheet.loaded_document and sheet.filtered_count>=4,"fallback visible if documentation absent")
	var all_count:=sheet.filtered_count
	sheet.search.grab_focus()
	sheet.search.text="пауза"
	sheet.search.text_changed.emit("пауза")
	await process_frame
	check(sheet.filtered_count>0 and sheet.filtered_count<all_count,"search filters matching rows")
	sheet.search.text="несуществующее слово zxxyqw"
	sheet.search.text_changed.emit(sheet.search.text)
	await process_frame
	check(sheet.filtered_count==0 and sheet.summary.text.contains("Ничего"),"search no results feedback")
	sheet.search.text=""
	sheet.search.text_changed.emit("")
	await process_frame
	check(sheet.filtered_count==all_count,"clear search restores all sections")
	# A long real document is scrollable without outside click leakage.
	# In an isolated checkout without the companion voice commit, use a
	# generated list fixture and restore the packaged document immediately.
	if not sheet.loaded_document:
		var long_doc := "## Справочник\n"
		for n: int in 60:
			long_doc += "- Команда %d: короткая строка для прокрутки.\n" % n
		sheet.sections=Sheet.parse_markdown(long_doc)
		sheet._rebuild_document()
		sheet._filter("")
	await process_frame
	await process_frame
	var bar:=sheet.scroll.get_v_scroll_bar()
	check(bar.max_value>bar.page and sheet.get_global_rect().size.y<600,"scrollable list remains bounded instead of expanding panel")
	var wheel:=InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed=true
	wheel.position=sheet.scroll.get_global_rect().get_center()
	wheel.global_position=wheel.position
	root.push_input(wheel,true)
	var wheel_release:=wheel.duplicate() as InputEventMouseButton
	wheel_release.pressed=false
	root.push_input(wheel_release,true)
	await process_frame
	check(sheet.scroll.scroll_vertical>0,"real wheel scroll advances list")
	if not sheet.loaded_document:
		sheet.load_document()
		sheet._filter("")

	sheet.search.release_focus()
	# Drag via actual title GUI input. The pointer travels outside the sheet;
	# release must never select a board square behind it.
	var selected_before:=game.selected
	var old_position:=sheet.position
	var grip:=sheet.handle.get_global_rect().position+Vector2(45,12)
	drag(grip,grip+Vector2(-320,80))
	await process_frame
	check(sheet.position.distance_to(old_position)>200 and visible_inside(),"title drag moves sheet")
	check(game.selected==selected_before,"drag does not leak board input")
	# Aggressive drag off screen clamps the entire panel, keeping close visible.
	grip=sheet.handle.get_global_rect().position+Vector2(45,12)
	drag(grip,Vector2(-3000,-3000))
	await process_frame
	check(visible_inside() and sheet.position.x>=Sheet.BOUNDS.position.x,"drag cannot lose close or title offscreen")
	# Move to right side to expose legal map cells and click one for real.
	grip=sheet.handle.get_global_rect().position+Vector2(45,12)
	drag(grip,Vector2(1530,180))
	await process_frame
	var available:=""
	for cell: String in game.active_build_slots:
		var projected:=game.to_global(game.board_to_screen(game.active_build_slots[cell]))
		if not sheet.get_global_rect().has_point(projected):
			available=cell
			break
	check(not available.is_empty(),"distinct visible map cell outside sheet")
	if not available.is_empty():
		click(game.to_global(game.board_to_screen(game.active_build_slots[available])))
		check(game.selected==available and sheet.visible,"outside click still selects actual cell")
	# Place on the left to expose actual sidebar, then build while the guide
	# remains visible: the sheet must not suspend the ordinary game.
	grip=sheet.handle.get_global_rect().position+Vector2(45,12)
	drag(grip,Vector2(200,120))
	await process_frame
	click(game.buttons.mg_nest.get_global_rect().get_center())
	check(game.towers.has(available) and sheet.visible,"real construction works while sheet is open")
	# Close with X, F1, Escape, repeated ? button, and spoken help event.
	click(sheet.close_button.get_global_rect().get_center())
	check(not sheet.visible and not game.show_help,"X closes without pause")
	key(KEY_F1)
	check(sheet.visible,"F1 opens")
	key(KEY_ESCAPE)
	check(not sheet.visible,"Escape closes without affecting game")
	click(game.buttons.help.get_global_rect().get_center())
	click(game.buttons.help.get_global_rect().get_center())
	check(not sheet.visible,"? toggles")
	game.tactical("help","")
	check(sheet.visible,"voice tactical help opens")
	game.tactical("close_help","")
	check(not sheet.visible,"voice tactical close help")
	# Simulate voice-only UI state without opening a microphone in headless.
	game.with_voice=true
	game.refresh()
	check(game.buttons.help.mouse_filter==Control.MOUSE_FILTER_STOP,"help remains clickable in voice-only mode")
	click(game.buttons.help.get_global_rect().get_center())
	check(sheet.visible,"voice-only mode opens same sheet with mouse")
	key(KEY_ESCAPE)
	game.with_voice=false
	game.refresh()
	# Test actual resizing while floating at an extreme location.
	for resolution: Vector2i in [Vector2i(800,600),Vector2i(1280,720),Vector2i(3840,2160)]:
		root.size=resolution
		await process_frame
		game.resize()
		key(KEY_F1)
		await process_frame
		check(sheet.visible and visible_inside(),"sheet contained at "+str(resolution))
		key(KEY_ESCAPE)
	root.size=Vector2i(1600,800)
	await process_frame
	# Local co-op must still accept P2 actions while guide is open. Search
	# input captures keyboard controls while focused.
	await launch(true)
	check(game.coop.active,"real local coop")
	key(KEY_F1)
	var p2:=game.coop.slot
	check(sheet.visible and game.coop.can_act(game),"open help does not suspend P2")
	sheet.search.grab_focus()
	key(KEY_L,108)
	check(game.coop.slot==p2,"typing search does not drive P2 cursor")
	sheet.search.release_focus()
	key(KEY_L)
	check(game.coop.slot!=p2 and sheet.visible,"P2 can act while help visible")
	game.open_menu()
	check(not sheet.visible,"main menu closes sheet")
	game.queue_free()
	await create_timer(.5).timeout
	print("Command sheet: ",checks," checks, failures: ",failures)
	quit(int(failures>0))
