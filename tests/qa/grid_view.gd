# godot --headless --path . --script res://tests/qa/grid_view.gd -- --primitives
extends SceneTree

const Game := preload("res://scenes/main.tscn")
const Battle := preload("res://scripts/core/battle.gd")
const MAP_IDS := ["river","port","canyon","tundra","marsh","forest","station","quarry","islands","ridge"]
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func click(game: Node2D, point: Vector2) -> void:
	var pixel := game.to_global(game.board_to_screen(point))
	var motion := InputEventMouseMotion.new()
	motion.position = pixel
	motion.global_position = pixel
	root.push_input(motion,true)
	for pressed: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = pixel
		mouse.global_position = pixel
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		root.push_input(mouse,true)

func run() -> void:
	root.size = Vector2i(3840,2160)
	var game = Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.chosen_map = "river"
	game.duel = false
	game.choose_mode(false)
	await process_frame
	var art = game.diorama
	var logical: Vector2 = game.board_to_screen(Vector2(640,360))
	var actual_clicks := 0
	for resolution: Vector2i in [Vector2i(3840,2160),Vector2i(1600,800),Vector2i(1000,700)]:
		root.size = resolution
		await process_frame
		game.resize()
		var factor := minf(float(resolution.x)/1600.0,float(resolution.y)/800.0)
		var native_size := Vector2i(roundi(1280.0*maxf(1.0,factor)),roundi(720.0*maxf(1.0,factor)))
		check(art.size==native_size,"native 3D framebuffer %s: %s vs %s" % [resolution,art.size,native_size])
		check(root.oversampling_override>=maxf(1.0,factor)-.01,"native glyph oversampling %s" % resolution)
		check(game.board_to_screen(Vector2(640,360)).distance_to(logical)<.1,"unchanged logical board centre %s" % resolution)
		for id in MAP_IDS:
			game.reset(id)
			game.update_board_visuals()
			var routes := Battle.routes_for_map(id)
			var targets := Battle.target_slots(id)
			var legal := Battle.build_slots(id)
			check(art.landscape.paths.get_child_count()>=3,"three continuous raised layers "+id)
			for layer: String in ["RoadBevel","RoadEdge","RoadSurface"]:
				var mesh: ArrayMesh = art.landscape.paths.get_node(layer).mesh
				var expected := 0
				for route: Array in routes:
					expected += (route.size()-1)*6 + route.size()*18*3
				check(mesh.surface_get_array_len(0)==expected,"every path in shared layer "+id+layer)
			for slot: String in targets:
				var p: Vector2 = targets[slot]
				var board: Vector2 = game.board_to_screen(p)
				var actual: Vector2 = art.world_to_screen(art.project_ground(p))
				check(board.distance_to(actual)<.1,"native mesh alignment "+id+slot)
				check(game.screen_to_board(board).distance_to(p)<.1,"inverse grid projection "+id+slot)
				check(game.board_slot_at(board)==slot,"exact hit cell or named legacy "+id+slot)
				# Every target is a real click at 4K; representative clicks also
				# cover smaller native layout. No direct writes to selected.
				if resolution.x==3840 or slot in ["a1","p9","c3","d6","m2"]:
					click(game,p)
					actual_clicks += 1
					check(game.selected==slot,"native projected click %s %s %s" % [resolution,id,slot])
					if not game.towers.has(slot):
						check(game.buttons.mg_nest.disabled == not legal.has(slot),"blocked vs buildable button "+id+slot)
			for b: Button in game.buttons.values():
				if b.visible:
					check(Rect2(Vector2.ZERO,Vector2(resolution)).grow(2).encloses(b.get_global_rect()),"visible button bounds "+b.text)
			var free_cell := ""
			var blocked_cell := ""
			for slot: String in targets:
				if slot.length() == 2:
					if legal.has(slot) and free_cell.is_empty(): free_cell = slot
					if not legal.has(slot) and blocked_cell.is_empty(): blocked_cell = slot
			check(not free_cell.is_empty() and not blocked_cell.is_empty(),"legal and blocked cells "+id)
			if free_cell.is_empty() or blocked_cell.is_empty(): continue
			click(game,targets[blocked_cell])
			check(game.buttons.mg_nest.disabled,"blocked placement disabled "+id)
			var before: int = game.money
			game.issue("build","mg_nest")
			check(game.money==before and not game.towers.has(blocked_cell),"blocked click never constructs "+id)
			click(game,targets[free_cell])
			game.issue("build","mg_nest")
			check(game.towers.has(free_cell),"actual fictional build via grid click "+id)
			if game.towers.has(free_cell):
				var tower = game.towers[free_cell]
				check(tower.position==targets[free_cell],"unchanged simulation position "+id)
				check(tower.global_position.distance_to(game.to_global(game.board_to_screen(tower.position)))<.1,"2D effect alignment "+id)
			game.queue_redraw()
			await process_frame
	print("Grid view checks: ",checks,", actual input events: ",actual_clicks,", failures: ",failures)
	game.queue_free()
	await create_timer(.8).timeout
	quit(0 if failures == 0 else 1)
