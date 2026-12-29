# godot --headless --script res://tests/qa/map_previews.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const Presenter := preload("res://scripts/core/map_presenter.gd")
const Campaign := preload("res://scripts/core/campaign.gd")
const SETTINGS := "user://ui.cfg"
var checks := 0
var failures := 0
var game: Game
var saved: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func protect(path: String) -> void:
	var existed := FileAccess.file_exists(path)
	saved[path] = [existed,FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()]
	if existed:
		DirAccess.remove_absolute(path)

func restore_preferences() -> void:
	for path: String in saved:
		if saved[path][0]:
			var file := FileAccess.open(path,FileAccess.WRITE)
			if file:
				file.store_buffer(saved[path][1])
				file.close()
			else:
				check(false,"restore " + path)
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func move_mouse(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion,true)

func press(point: Vector2) -> void:
	move_mouse(point)
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)

func check_menu_controls(page: String, window_size: Vector2i) -> void:
	game.open_menu_page(page)
	await process_frame
	var visible: Array[String] = []
	for key: String in game.buttons:
		var b: Button = game.buttons[key]
		if b.visible:
			var r := b.get_global_rect()
			check(Rect2(Vector2.ZERO,Vector2(window_size)).grow(1.0).encloses(r),"%s %s visible inside viewport at %s" % [page,key,window_size])
			visible.append(key)
	for i: int in visible.size():
		var a: Button = game.buttons[visible[i]]
		for j: int in range(i+1,visible.size()):
			var b: Button = game.buttons[visible[j]]
			check(not a.get_global_rect().grow(-0.2).intersects(b.get_global_rect().grow(-0.2)),"%s %s/%s nonoverlap at %s" % [page,visible[i],visible[j],window_size])

func check_text_and_assets() -> void:
	var p: Presenter = game.map_presenter
	var textures := {}
	var index := 0
	var selected_region := p.DETAIL_RECT
	for id: String in game.MAPS:
		var b: Button = game.buttons[id]
		var rect := p.card_rect(index)
		check(b.position.is_equal_approx(rect.position) and b.size.is_equal_approx(rect.size),"native card geometry "+id)
		check(p.PANEL.encloses(rect) and not selected_region.intersects(rect),"card and large preview separate "+id)
		check(b.text == game.MAPS[id] and b.has_meta("illustrated_map_card") and b.tooltip_text.contains(p.theme_name(id)),"native label and detail "+id)
		check(b.focus_mode == Control.FOCUS_ALL and b.mouse_filter == Control.MOUSE_FILTER_STOP,"accessible card "+id)
		var texture := p.map_texture(id)
		check(texture != null and texture.get_size().x > 500 and not textures.has(texture.resource_path),"distinct illustrated background "+id)
		if texture:
			textures[texture.resource_path] = true
		check(p.title_font.get_string_size(game.MAPS[id],HORIZONTAL_ALIGNMENT_LEFT,-1,15).x <= 99.0,"map card title fits "+id)
		check(ThemeDB.fallback_font.get_string_size("%d в." % game.WaveManager.MAP_LIMITS[id],HORIZONTAL_ALIGNMENT_LEFT,-1,12).x <= 32.0,"wave number fits "+id)
		check(p.title_font.get_string_size(game.MAPS[id],HORIZONTAL_ALIGNMENT_LEFT,-1,18).x <= 190.0,"large preview title fits "+id)
		check(ThemeDB.fallback_font.get_string_size(p.theme_name(id),HORIZONTAL_ALIGNMENT_LEFT,-1,14).x <= 180.0,"large preview region fits "+id)
		check(p.title_font.get_string_size("%s  ·  %d поз." % [p.waves_label(game.WaveManager.MAP_LIMITS[id]),game.SLOTS[id].size()],HORIZONTAL_ALIGNMENT_LEFT,-1,13).x <= 122.0,"large preview count fits "+id)
		for point: Vector2 in game.SLOTS[id].values():
			check(rect.has_point(p.miniature_point(rect,point)),"miniature slot projection "+id)
		for point: Vector2 in game.ROUTES[id]:
			check(rect.has_point(p.miniature_point(rect,point)),"miniature route projection "+id)
		index += 1
	check(textures.size() == 10,"all ten textures distinct")
	check(p.PANEL.encloses(selected_region),"large preview inside map selector")
	check(p.waves_label(12) == "12 волн" and p.waves_label(21) == "21 волна" and p.waves_label(22) == "22 волны","correct numeral grammar")

func check_cards(page: String, window_size: Vector2i) -> void:
	game.open_menu_page(page)
	await process_frame
	var ids: Array = game.MAPS.keys()
	for id: String in ids:
		var b: Button = game.buttons[id]
		# Click the illustrated area, not the caption. Real native button input.
		var r := b.get_global_rect()
		press(r.position + r.size * Vector2(0.45,0.26))
		check(game.chosen_map == id and b.button_pressed,"%s %s clicked at %s" % [page,id,window_size])
	# Previewing a different image does not change the selected map.
	var other: Button = game.buttons[ids[0]]
	var previous := game.chosen_map
	move_mouse(other.get_global_rect().get_center())
	await process_frame
	check(game.map_presenter.preview_id(game.buttons,game.MAPS,game.chosen_map) == ids[0] and game.chosen_map == previous,"%s hover is preview-only at %s" % [page,window_size])
	# Native keyboard focus exposes an additional preview pathway.
	move_mouse(Vector2(3,3))
	other.grab_focus()
	await process_frame
	check(game.map_presenter.preview_id(game.buttons,game.MAPS,game.chosen_map) == ids[0] and game.chosen_map == previous,"%s focus is preview-only" % page)

func check_slots() -> void:
	var p: Presenter = game.map_presenter
	check(p.slot_state(-1,0) == "free" and p.slot_state(100,100) == "occupied" and p.slot_state(40,100) == "repair" and p.slot_state(0,100) == "ruin","all four distinct states")
	check(p.state_caption("free",0,-1,0) == "СВОБОДНО","free text")
	check(p.state_caption("occupied",2,100,100).contains("УР. 2"),"occupied and level text")
	check(p.state_caption("repair",2,40,100).contains("40%"),"repair text")
	check(p.state_caption("ruin",3,0,100).contains("РАЗРУШЕНО"),"ruin text")
	for id: String in game.MAPS:
		game.open_menu()
		game.open_menu_page("quick")
		game.select_map(id)
		game.choose_mode(false)
		await process_frame
		var labels: Array[Rect2] = []
		for slot: String in game.SLOTS[id]:
			var logical: Vector2 = game.SLOTS[id][slot]
			var screen := game.map_ui_point(logical)
			var r := p.label_rect(screen,game.NAMES[slot],p.state_caption("repair",2,40,100))
			check(p.FIELD_RECT.encloses(r),"slot name inside scene "+id+"/"+slot)
			for other: Rect2 in labels:
				check(not r.intersects(other),"slot names don't overlap "+id+"/"+slot)
			labels.append(r)
			press(game.to_global(screen))
			check(game.selected == slot,"projected pad remains selectable "+id+"/"+slot)
		await process_frame
		check(game.towers.is_empty(),"selection has no gameplay side effects "+id)

func run() -> void:
	protect(SETTINGS)
	protect(Campaign.SAVE_PATH)
	root.size = Vector2i(1600,800)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	game.open_menu_page("quick")
	await process_frame
	check_text_and_assets()
	for size_px: Vector2i in [Vector2i(1600,800),Vector2i(1280,720),Vector2i(1024,768),Vector2i(800,600)]:
		root.size = size_px
		await process_frame
		await process_frame
		for page: String in ["quick","training","campaign"]:
			await check_menu_controls(page,size_px)
		await check_cards("quick",size_px)
		await check_cards("training",size_px)
	root.size = Vector2i(1600,800)
	await process_frame
	await check_slots()
	game.queue_free()
	await process_frame
	restore_preferences()
	await create_timer(0.3).timeout
	print("Map previews: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
