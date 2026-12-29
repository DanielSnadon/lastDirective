# godot --headless --path . --script res://tests/qa/duel_view.gd -- --primitives
extends SceneTree
const Game := preload("res://scripts/core/main.gd")
const Rival := preload("res://scripts/core/rival.gd")
var checks := 0
var failures := 0
var game: Game
var saved := {}

func _initialize() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func click(p: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = p
	motion.global_position = p
	root.push_input(motion,true)
	for held: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = p
		event.global_position = p
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = held
		root.push_input(event,true)

func press_button(key: String) -> void:
	var b: Button = game.buttons[key]
	check(b.visible and not b.disabled,"clickable "+key)
	click(b.get_global_rect().get_center())

func check_own_view(label: String) -> void:
	check(not game.rival_map_view and not game.orders_tab and game.map_draw.visible and not game.buttons.sendI.visible,label+" state")
	var slot: String = game.landmark_cells(game.map_id).back()
	if game.selected == slot:
		slot = game.landmark_cells(game.map_id).front()
	click(game.to_global(game.board_to_screen(game.active_build_slots[slot])))
	check(game.selected == slot,label+" restored actual board hit")
	check(game.buttons.mg_nest.visible,label+" restored tower button")

func f4() -> void:
	for held: bool in [true,false]:
		var e := InputEventKey.new()
		e.keycode = KEY_F4
		e.pressed = held
		root.push_input(e,true)

func configure_match(id: String) -> void:
	game.open_menu()
	game.open_menu_page("quick")
	game.select_map(id)
	game.set_duel(true)
	game.tutorial = false
	game.choose_mode(false)
	game.set_physics_process(false)
	await process_frame
	game.refresh()

func test_tab_geometry() -> void:
	var ids: Array[String] = ["orders","rival_map"]
	for code: String in Rival.NAMES:
		ids.append("send"+code)
	var bounds := Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(2)
	for i: int in ids.size():
		var a: Button = game.buttons[ids[i]]
		check(a.visible and bounds.encloses(a.get_global_rect()),"visible contained "+ids[i])
		for j: int in range(i+1,ids.size()):
			var b: Button = game.buttons[ids[j]]
			check(not a.get_global_rect().intersects(b.get_global_rect()),"separate card "+ids[i]+"/"+ids[j])

func test_navigation() -> void:
	for resolution: Vector2i in [Vector2i(1600,800),Vector2i(1920,1080),Vector2i(1024,768),Vector2i(800,600),Vector2i(3840,2160)]:
		root.size = resolution
		await process_frame
		game.resize()
		await configure_match("river")
		var hp: float = game.hp
		var money: int = game.money
		press_button("rival_map")
		check(game.rival_map_view and game.orders_tab and not game.map_draw.visible,"AI map opens "+str(resolution))
		check(game.buttons.rival_map.text=="Моя карта" and game.buttons.orders.text=="Башни","unambiguous return controls")
		test_tab_geometry()
		press_button("rival_map")
		check_own_view("Моя карта "+str(resolution))
		press_button("rival_map")
		press_button("orders")
		check_own_view("Башни "+str(resolution))
		f4()
		check(game.rival_map_view,"F4 opens "+str(resolution))
		f4()
		check_own_view("F4 "+str(resolution))
		game.tactical("rival_map","show")
		check(game.rival_map_view,"voice action opens")
		game.tactical("rival_map","hide")
		check_own_view("voice action "+str(resolution))
		game.tactical("rival_map","show")
		game.tactical("orders_tab","hide")
		check_own_view("voice tower action "+str(resolution))
		check(game.hp==hp and game.money==money and game.wave.index==0,"navigation alone changes no gameplay")
		await process_frame

func test_catalogue() -> void:
	root.size = Vector2i(1600,800)
	game.resize()
	await configure_match("port")
	var opp: Variant = game.rival
	var state: Dictionary = opp.snapshot()
	check(state.map == "port","sibling actual selected map")
	check(state.road.size() == game.ROUTES.port.size(),"route shares terrain geometry")
	check(state.roads.size()==game.routes_for_map("port").size(),"all sibling paths match arena terrain")
	var alternate_routes: Array = game.routes_for_map("port")
	for index: int in alternate_routes.size():
		for j: int in alternate_routes[index].size():
			check(state.roads[index][j].is_equal_approx(alternate_routes[index][j]/Vector2(1280,720)),"all sibling route points exact")
	for i: int in state.road.size():
		check(state.road[i].is_equal_approx(game.ROUTES.port[i]/Vector2(1280,720)),"route exact point")
	press_button("rival_map")
	var images := {}
	for code: String in Rival.NAMES:
		var b: Button = game.buttons["send"+code]
		var tex := game.rival_presentation.portrait(code)
		check(tex != null and not images.has(tex.resource_path),"distinct illustrated dispatch "+code)
		if tex:
			images[tex.resource_path] = true
		check(b.disabled and b.tooltip_text.contains(Rival.ROLES[code]),"before wave unavailable with role "+code)
		check(ThemeDB.fallback_font.get_string_size(Rival.NAMES[code],HORIZONTAL_ALIGNMENT_LEFT,-1,13).x <= 78,"caption fits "+code)
	check(images.size()==10,"ten original squad illustrations")
	game.money = 2000
	game.start_wave()
	game.refresh()
	var funds: int = game.money
	var initial: int = opp.snapshot().units.size()
	for code: String in Rival.NAMES:
		press_button("send"+code)
		funds -= int(Rival.COST[code])
		check(game.money==funds and opp.snapshot().units.back().code==code,"native card dispatch and actual debit "+code)
	check(opp.snapshot().units.size()==initial+10,"all ten simulated units arrive")
	var used_routes := {}
	for row: Dictionary in opp.snapshot().units:
		used_routes[row.route] = true
	check(used_routes.size()==state.roads.size(),"dispatch simulation uses every visible path")
	opp.tick(0.5,1)
	game.update_rival_presentation(0.01)
	state = opp.snapshot()
	var visual: Variant = game.rival_presentation
	check(is_instance_valid(visual.board) and is_instance_valid(visual.board.terrain),"actual textured 3D terrain sibling")
	check(visual.board.backdrop != null and visual.board.backdrop.resource_path.contains("port"),"correct region artwork")
	check(state.buildings.size() >= 1,"live AI building state")
	check(visual.figures.size()==state.units.size()+state.buildings.size(),"each displayed model corresponds to simulated unit or tower")
	if not visual.board.primitives:
		check(visual.board.library.has("enemies/infantry") and visual.board.library.has("enemies/moth") and visual.board.library.has("towers/mg_nest_1"),"actual textured GLB assets loaded in normal mode")
	for row: Dictionary in state.units:
		var model: Node3D = visual.figures[row.id].node
		check(model.position.is_equal_approx(visual.board.project_ground(row.position*Vector2(1280,720))),"real model position")
	check(visual.board.render_target_update_mode != SubViewport.UPDATE_DISABLED,"visible rival viewport active")
	var before: int = opp.snapshot().units.size()
	press_button("rival_map")
	check(visual.board.render_target_update_mode == SubViewport.UPDATE_DISABLED,"hidden extra viewport stops rendering")
	opp.tick(0.05,1)
	check(opp.snapshot().units.size() >= before-1,"rival simulation continues while hidden")
	press_button("rival_map")
	check(visual.latest.units.size()==opp.snapshot().units.size(),"reopened view re-syncs actual state")
	var original: int = opp.snapshot().units.size()
	game.money = 0
	game.refresh()
	for code: String in Rival.NAMES:
		var b: Button = game.buttons["send"+code]
		check(b.disabled,"unaffordable dispatch disabled "+code)
		click(b.get_global_rect().get_center())
	check(game.money == 0 and opp.snapshot().units.size() == original,"disabled cards do not send or debit")

func run() -> void:
	for path: String in ["user://ui.cfg","user://campaign.cfg","user://audio_settings.cfg"]:
		saved[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	root.size = Vector2i(1600,800)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	await test_navigation()
	await test_catalogue()
	game.queue_free()
	await create_timer(0.4).timeout
	for path: String in saved:
		if saved[path] == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			var file := FileAccess.open(path,FileAccess.WRITE)
			if file:
				file.store_buffer(saved[path])
				file.close()
	print("Duel view: ",checks," checks, failures: ",failures)
	quit(int(failures>0))
