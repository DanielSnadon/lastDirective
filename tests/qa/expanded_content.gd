# godot --headless --path . --script res://tests/qa/expanded_content.gd -- --primitives
extends SceneTree

const Battle := preload("res://scripts/core/battle.gd")
const Enemy := preload("res://scripts/core/enemy.gd")
const WaveManager := preload("res://scripts/core/wave_manager.gd")
const Rival := preload("res://scripts/core/rival.gd")
var failures := 0
var waves_checked := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func verify_catalog() -> void:
	check(Battle.ROUTES.size() == 10 and Battle.SLOTS.size() == 10,"ten playable maps")
	check(Enemy.DATA.size() == 14,"fourteen enemy classes")
	for id: String in WaveManager.MAP_LIMITS:
		var route: Array = Battle.ROUTES[id]
		var slots: Dictionary = Battle.SLOTS[id]
		check(slots.size() == 6 and route.size() >= 4,"route and six slots: " + id)
		var points := Curve2D.new()
		for position: Vector2 in route:
			points.add_point(position)
			check(Rect2(Vector2.ZERO,Vector2(1281,721)).has_point(position),"route bounds: " + id)
		for position: Vector2 in slots.values():
			check(Rect2(Vector2(50,50),Vector2(1180,620)).has_point(position),"slot bounds: " + id)
			check(points.get_closest_point(position).distance_to(position) >= 55,"slot away from road: " + id)
		var wave := WaveManager.new(id)
		check(wave.limit == WaveManager.MAP_LIMITS[id],"limit: " + id)
		check(wave.groups.size() == wave.limit and wave.steps.size() == wave.limit,"compositions: " + id)
		check(wave.preview_codes(0).is_empty() and wave.preview_codes(wave.limit+1).is_empty(),"invalid preview")
		for n: int in range(1,wave.limit+1):
			var preview := wave.preview_codes(n)
			check(not preview.is_empty() and not wave.briefing(n).is_empty(),"preview: %s %d" % [id,n])
			var total := 0
			for code: String in preview:
				check(Enemy.DATA.has(code),"known enemy: " + code)
				total += int(preview[code])
			wave.start()
			check(wave.index == n and wave.pending.length() == total,"start: %s %d" % [id,n])
			var actual := {}
			for i: int in total:
				var code := wave.spawn(2.0)
				actual[code] = actual.get(code,0) + 1
			check(actual == preview and wave.pending.is_empty(),"spawns match preview: %s %d" % [id,n])
			check(wave.spawn(2.0).is_empty(),"no extra spawn")
			wave.active = false
			waves_checked += 1
		wave.start()
		check(wave.index == wave.limit and not wave.active,"cannot exceed limit")
		check(wave.preview_codes(wave.limit).values().reduce(func(a: int,b: int) -> int: return a+b,0) == 76,"classic finale: " + id)
		if id in ["forest","station","quarry","islands","ridge"]:
			check(wave.preview_codes(wave.limit-1).get("X",0) == 1,"boss precedes finale: " + id)

func run() -> void:
	verify_catalog()
	root.size = Vector2i(1600,800)
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	for id: String in WaveManager.MAP_LIMITS:
		game.reset(id)
		check(game.map_id == id and game.wave.limit == WaveManager.MAP_LIMITS[id],"scene reset: " + id)
		check(game.ground.curve.point_count == Battle.ROUTES[id].size(),"scene path: " + id)
		game.start_wave()
		check(game.wave.index == 1 and game.units.size() == 1,"first actual wave: " + id)
		for code: String in Enemy.DATA:
			game.add_enemy(code)
			var enemy: Enemy = game.units[-1]
			check(enemy.base_kind in ["I","B","D","T"] and enemy.hp > 0,"valid class: " + code)
			check(enemy.get_parent() == (game.air if enemy.air else game.ground),"path layer: " + code)
	game.reset("ridge")
	game.wave.index = game.wave.limit - 2
	game.start_wave()
	check(game.phase == "" and game.wave.index == 19,"ordinary long-map penultimate wave")
	while not game.wave.pending.is_empty():
		game.spawn(2.0)
	var guardian: Enemy
	for enemy: Enemy in game.units:
		if enemy.kind == "X":
			guardian = enemy
			break
	check(guardian != null and guardian.shield > 0,"actual boss spawned")
	if guardian:
		var before := guardian.hp
		guardian.hit(50)
		check(guardian.hp == before and guardian.shield < guardian.shield_max,"shield consumes game damage")
		guardian.hit(guardian.shield + 100)
		check(guardian.shield == 0 and guardian.hp == before - 100,"damage carries through shield")
		for enemy: Enemy in game.units:
			enemy.hit(enemy.hp + enemy.shield + 1000)
		var money: int = game.money
		game.settle()
		check(game.money >= money + 120 and game.units.is_empty() and not game.wave.active,"boss reward and advance")
	game.start_wave()
	check(game.wave.index == game.wave.limit and game.phase == "buildup","dynamic finale starts")
	while not game.wave.pending.is_empty():
		game.spawn(2.0)
	check(game.spawned == 76 and game.phase == "last_directive","long-map finale reaches directive")
	game.request_directive()
	game.tick(0.01)
	check(game.ended and game.phase == "victory","long-map completion")
	game.queue_free()
	await process_frame
	var rival := Rival.new()
	rival.reset(20)
	rival.receive("I")
	rival.tick(0.1,13)
	var state := rival.snapshot()
	check(rival.limit == 20 and state.wave == 13 and state.units.size() >= 1,"duel extended wave snapshot")
	check(state.road.size() >= 4 and state.hp == rival.hp,"duel full-view data")
	state.units.clear()
	check(not rival.snapshot().units.is_empty(),"snapshot independent from state")
	await create_timer(0.5).timeout
	print("Expanded content: ",waves_checked," waves across ten maps; failures: ",failures)
	quit(int(failures > 0))
