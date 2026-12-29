# godot --headless --path . --script res://tests/qa/board_projection.gd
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
	var pixel: Vector2 = game.to_global(game.board_to_screen(point))
	for pressed: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = pixel
		mouse.global_position = pixel
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		root.push_input(mouse,true)

func run() -> void:
	root.size = Vector2i(1600,800)
	var game = Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.chosen_map = "river"
	game.duel = false
	game.choose_mode(false)
	await process_frame
	var art = game.diorama
	check(absf(art.camera.rotation_degrees.x+39.0)<0.001 and absf(art.camera.rotation_degrees.y-18.0)<0.001,"genuinely oblique pitch and yaw")
	check(art.camera.projection == Camera3D.PROJECTION_ORTHOGONAL,"fixed orthographic tabletop camera")
	var samples := [Vector2.ZERO,Vector2(1280,0),Vector2(1280,720),Vector2(0,720),Vector2(640,360)]
	var lo := Vector2(INF,INF)
	var hi := Vector2(-INF,-INF)
	for p: Vector2 in samples:
		var screen: Vector2 = art.screen_point(p)
		lo = lo.min(screen)
		hi = hi.max(screen)
		check(art.logical_point(screen).distance_to(p)<.1,"exact inverse "+str(p))
	check(lo.x>20 and hi.x<1260 and lo.y>78 and hi.y<650,"board stays away from HUD and bottom controls")
	var side: Vector2 = art.camera.unproject_position(Vector3(12.8,-.52,7.2))
	check(side.y > art.screen_point(Vector2(1280,720)).y+20 and side.y<710,"visible depth of cutaway sidewall")
	check(absf(art.screen_point(Vector2(1280,0)).y-art.screen_point(Vector2.ZERO).y)>65,"board long edge is diagonally inclined")
	check(absf(art.screen_point(Vector2(0,720)).x-art.screen_point(Vector2.ZERO).x)>80,"board short edge is diagonally inclined")
	check(absf(art.board_transform().determinant())>.25,"inverse transform well conditioned")
	var bounds := Rect2(lo,hi-lo)
	var min_slot_y := INF
	var max_slot_y := -INF
	var click_count := 0
	for id: String in MAP_IDS:
		game.reset(id)
		game.update_board_visuals()
		check(is_instance_valid(art.terrain) and art.terrain.has_node("CutawaySoil") and art.terrain.has_node("FoundationLip"),"solid cutaway terrain "+id)
		check(is_instance_valid(art.landscape.paths) and art.landscape.paths.get_child_count()>=3,"raised 3D road geometry "+id)
		check(art.landscape.decor_count>=8 and art.landscape.decor_count<=45 and art.landscape.props.get_child_count()<=24,"bounded 3D scenery "+id)
		var material := art.landscape.surface.mesh.surface_get_material(0) as StandardMaterial3D
		check(material and material.albedo_texture == art.backdrop,"art texture is directly UV-mapped to terrain "+id)
		var position_samples: Array = Battle.ROUTES[id].duplicate()
		position_samples.append_array(Battle.target_slots(id).values())
		for p: Vector2 in position_samples:
			var projected: Vector2 = art.camera.unproject_position(art.project_ground(p))
			check(projected.distance_to(game.board_to_screen(p))<0.1,"mesh/game projection alignment "+id+" "+str(p))
			check(game.screen_to_board(projected).distance_to(p)<.1,"mesh/game inverse "+id+" "+str(p))
		for key: String in Battle.landmark_cells(id):
			var p: Vector2 = Battle.build_slots(id)[key]
			var screen: Vector2 = game.board_to_screen(p)
			min_slot_y = minf(min_slot_y,screen.y)
			max_slot_y = maxf(max_slot_y,screen.y)
			check(bounds.has_point(screen),"projected marker visible: "+id+"/"+key)
			# Actual input event, not a direct assignment. All recommended cells of
			# each map resolve to their exact unique canonical key.
			game.selected = "__test__"
			click(game,p)
			check(game.selected == key,"real projected click: "+id+"/"+key)
			click_count += 1
		for p: Vector2 in art.landscape.prop_points:
			for marker: Vector2 in Battle.build_slots(id).values():
				check(p.distance_to(marker)>=42.99,"props clear selectable locations "+id)
			for i: int in range(Battle.ROUTES[id].size()-1):
				check(p.distance_to(Geometry2D.get_closest_point_to_segment(p,Battle.ROUTES[id][i],Battle.ROUTES[id][i+1]))>=87.99,"props clear existing route "+id)
		check(art.landscape.lamps.size()<=3,"bounded nighttime decorative lighting "+id)
		art.update_figures({},game.units,.1,100.0)
		for lamp: OmniLight3D in art.landscape.lamps:
			check(lamp.visible and lamp.light_energy>.5,"night lamp glows "+id)
		art.update_figures({},game.units,.1,180.0)
		for lamp: OmniLight3D in art.landscape.lamps:
			check(not lamp.visible and is_zero_approx(lamp.light_energy),"daylight lamp rests "+id)
		# This test's game has not built or spent anything.
		check(game.wave.index==0 and game.money==game.difficulty_profile.start_money,"camera did not change game state "+id)
	# Exercise different viewport aspect/size with a real selection and a
	# visual-only reparent, leaving tower local coordinates and resources intact.
	root.size = Vector2i(1280,720)
	await process_frame
	game.resize()
	game.reset("river")
	game.update_board_visuals()
	click(game,game.active_build_slots[game.resolve_slot("river","bridge")])
	check(game.selected==game.resolve_slot(game.map_id,"bridge"),"projected click at resized viewport")
	game.issue("build","mg_nest")
	check(game.towers.has(game.resolve_slot(game.map_id,"bridge")),"actual fictional build at projected slot")
	var tower = game.towers[game.resolve_slot(game.map_id,"bridge")]
	check(tower.position == game.active_build_slots[game.resolve_slot("river","bridge")],"logical tower position preserved after visual parenting")
	check(tower.get_parent()==game.map_draw and tower.global_position.distance_to(game.to_global(game.board_to_screen(tower.position)))<0.1,"2D cues inherit exact terrain projection")
	art.update_figures(game.towers,game.units,.1,0.0)
	var record: Dictionary = art.figures.get(tower.get_instance_id(),{})
	check(record.has("shadow") and is_instance_valid(record.shadow),"real soft contact shadow")
	check(art.camera.unproject_position(art.project_ground(tower.position)).distance_to(game.board_to_screen(tower.position))<.1,"live 3D figure position")
	game.update_board_visuals()
	game.queue_redraw()
	await process_frame
	await process_frame
	print("Projected board bounds: ",lo," .. ",hi,"; slot y ",min_slot_y," .. ",max_slot_y,"; real clicks ",click_count)
	print("Board projection checks: ",checks,", failures: ",failures)
	game.queue_free()
	await create_timer(.8).timeout
	quit(0 if failures == 0 else 1)
