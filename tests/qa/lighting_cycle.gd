# godot --headless --path . --script res://tests/qa/lighting_cycle.gd
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const Enemy := preload("res://scripts/core/enemy.gd")
const MAP_IDS := ["river","port","canyon","tundra","marsh","forest","station","quarry","islands","ridge"]
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	root.size = Vector2i(1600,800)
	var game: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var art = game.diorama
	var none: Array[Enemy] = []
	await process_frame
	var distinct := {}
	for id: String in MAP_IDS:
		art.change_map(id)
		var lights = art.lighting
		check(lights.id == id and lights.profile.density <= lights.MAX_PARTICLES,"bounded regional weather: "+id)
		check(lights.particles.size() == lights.profile.density,"seeded particle count: "+id)
		check(lights.light_map != null and lights.light_map.get_size() == Vector2(160,90),"cached illustration filter: "+id)
		check(lights.phase_maps.size() == 3 and lights.soft_disc != null,"static twilight and shadow atlas: "+id)
		check(is_equal_approx(lights.shadow_direction.length(),1.0),"normalized matching shadow: "+id)
		check(lights.match_time == 0.0 and art.day_phase_label().begins_with("День"),"map reset: "+id)
		var key := str(art.sun.light_color) + str(art.sun.light_energy) + str(art.fill.light_color)
		distinct[key] = true
		var day_energy: float = art.sun.light_energy
		art.update_figures({},none,0.1,51.0)
		check(lights.phase_weights.x > 0.0 and lights.phase_weights.y > 0.0 and art.day_phase_label().begins_with("Сумерки"),"eased day→dusk: "+id)
		art.update_figures({},none,0.1,70.0)
		check(lights.phase_weights.y > 0.0 and lights.phase_weights.z > 0.0,"eased dusk→night: "+id)
		art.update_figures({},none,0.1,100.0)
		check(lights.phase_weights.is_equal_approx(Vector4(0,0,1,0)) and art.day_phase_label().begins_with("Ночь"),"full night: "+id)
		check(art.sun.light_energy < day_energy and art.world_light.environment.ambient_light_energy >= 0.35,"readable cool night without total darkness: "+id)
		var moon: Color = art.sun.light_color
		art.update_figures({},none,0.0,148.0)
		check(lights.match_time == 100.0 and art.sun.light_color == moon,"pause/ended freeze: "+id)
		art.update_figures({},none,0.1,148.0)
		check(lights.phase_weights.is_equal_approx(Vector4(0,0,0,1)) and art.day_phase_label().begins_with("Рассвет"),"dawn reached: "+id)
		art.update_figures({},none,0.1,180.0)
		check(lights.phase_weights.is_equal_approx(Vector4(1,0,0,0)) and absf(art.sun.light_energy-day_energy)<0.0001,"seam returns exactly to day: "+id)
		for sample: float in [0.0,41.9,42.1,59.9,60.1,85.9,86.1,124.9,125.1,147.9,148.1,164.9,165.1,179.9,180.1]:
			var w: Vector4 = lights.phase_at(sample)
			check(absf(w.x+w.y+w.z+w.w-1.0)<0.00001 and minf(minf(w.x,w.y),minf(w.z,w.w))>=0.0,"normalized blend: "+id)
			var prior: Vector4 = lights.phase_at(sample-0.01)
			check((w-prior).length()<0.004,"no sudden lighting cut: "+id)
	check(distinct.size() == MAP_IDS.size(),"all ten 3D regional profiles are distinct")
	check(not art.fill.shadow_enabled and not art.rim.shadow_enabled and not art.accent_light.shadow_enabled,"one directional shadow source, no extra shadow passes")
	# Actual main scene: create units with real PathFollow2D state, then exercise
	# cosmetic animation without altering that state or the path/HP values.
	game.chosen_map = "river"
	game.choose_mode(false)
	game.add_enemy("M")
	game.add_enemy("X")
	game.add_enemy("R")
	check(game.units.size() == 3,"actual match units")
	for e: Enemy in game.units:
		e.progress = 145.0
	game.effects_enabled = true
	art.effects_enabled = true
	art.update_figures(game.towers,game.units,0.1,20.0)
	var moth: Enemy = game.units[0]
	var moth_model: Node3D = art.figures[moth.get_instance_id()].model
	var before: Vector3 = moth_model.rotation
	var saved_progress: float = moth.progress
	var saved_hp: int = moth.hp
	art.update_figures(game.towers,game.units,0.2,20.2)
	check(not moth_model.rotation.is_equal_approx(before),"hover animation in actual scene")
	check(moth.progress == saved_progress and moth.hp == saved_hp,"cosmetic only")
	check(art.accent_light.visible,"single soft boss accent light")
	game.queue_redraw()
	await process_frame
	await process_frame
	var paused_rotation := moth_model.rotation
	art.update_figures(game.towers,game.units,0.0,30.0)
	check(moth_model.rotation.is_equal_approx(paused_rotation),"paused model animation frozen")
	art.effects_enabled = false
	art.update_figures(game.towers,game.units,0.1,100.0)
	check(not art.lighting.weather_active and not art.accent_light.visible and moth_model.rotation.is_zero_approx(),"reduced effects disables weather, accents, and motion")
	check(art.day_phase_label().begins_with("Ночь"),"day/night remains available with reduced effects")
	game.restart()
	check(art.lighting.match_time == 0.0 and art.day_phase_label().begins_with("День"),"restart restores dawnless initial daylight")
	print("Lighting cycle failures: ",failures)
	game.queue_free()
	await create_timer(.8).timeout
	quit(0 if failures == 0 else 1)
