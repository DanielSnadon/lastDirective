# godot --headless --path . --script res://tests/qa/multiroute_grid.gd -- --primitives
extends SceneTree

const Battle := preload("res://scripts/core/battle.gd")
const Game := preload("res://scripts/core/main.gd")
const Enemy := preload("res://scripts/core/enemy.gd")
const WaveManager := preload("res://scripts/core/wave_manager.gd")
const THREE_ROUTES := ["forest","station","quarry","marsh","islands","ridge"]
const LOOP_MAPS := ["quarry","islands","ridge"]
var checks := 0
var failures := 0
var game: Game

func _initialize() -> void:
	create_timer(75).timeout.connect(func() -> void:
		push_error("Multiroute/grid test timed out")
		quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func catalog() -> void:
	check(Battle.grid_cell("A1").is_equal_approx(Vector2(1280.0/24,720.0/14)),"uppercase coordinate origin")
	check(Battle.grid_cell("l7").is_equal_approx(Vector2(1280.0*11.5/12,720.0*6.5/7)),"last cell center")
	check(Battle.grid_cell("m7").x < 0 and Battle.grid_cell("a8").x < 0 and Battle.grid_cell("a01").x < 0,"invalid cell boundaries")
	check(Battle.slot_label("a1") == "A1" and Battle.slot_label("L7") == "L7" and Battle.slot_label("bridge") == "Мост","labels")
	check(Battle.build_slots("missing").is_empty() and Battle.routes_for_map("missing").is_empty(),"invalid map")
	for id: String in Battle.ROUTES:
		var routes: Array = Battle.routes_for_map(id)
		var anchors: Dictionary = Battle.SLOTS[id]
		var legal: Dictionary = Battle.build_slots(id)
		var targets: Dictionary = Battle.target_slots(id)
		check(routes.size() == (3 if id in THREE_ROUTES else 2),id+" number of routes")
		check(routes[0] == Battle.ROUTES[id],id+" original route preserved")
		check(targets.size() == 90,id+" six anchors plus 84 cells")
		check(legal.size() >= 20 and legal.size() < targets.size(),id+" meaningful legal placements")
		var starts := {}
		var repeated := false
		for route: Array in routes:
			check(route.size() >= 4 and route[-1] == routes[0][-1],id+" merge into original exit")
			var start: Vector2 = route[0]
			check(start.x == 0 or start.y == 0 or start.y == 720,id+" entry on board edge")
			check(not starts.has(start),id+" distinct starts")
			starts[start] = true
			var vertices := {}
			for i: int in route.size():
				var p: Vector2 = route[i]
				check(Rect2(Vector2.ZERO,Vector2(1281,721)).has_point(p),id+" route bounds")
				if i > 0:
					check(p.distance_to(route[i-1]) > 0,id+" nondegenerate step")
				repeated = repeated or vertices.has(p)
				vertices[p] = true
		check(repeated == (id in LOOP_MAPS),id+" intentional finite wrap")
		for slot: String in anchors:
			check(legal.get(slot) == anchors[slot],id+" named slot retained "+slot)
			check(Battle.distance_to_routes(anchors[slot],routes) >= 55,id+" no route over named pad "+slot)
		for slot: String in targets:
			if anchors.has(slot):
				continue
			var center: Vector2 = targets[slot]
			check(center.is_equal_approx(Battle.grid_cell(slot)),id+" exact grid center "+slot)
			if legal.has(slot):
				check(Battle.block_reason(id,slot).is_empty(),id+" legal reason")
				check(Battle.distance_to_routes(center,routes) >= Battle.GRID_ROUTE_CLEARANCE-.01,id+" legal road clearance")
				for anchor: Vector2 in anchors.values():
					check(center.distance_to(anchor) >= Battle.GRID_ANCHOR_CLEARANCE-.01,id+" legal anchor clearance")
				check(slot not in Battle.GRID_OBSTACLES[id],id+" legal obstacle clearance")
			else:
				check(not Battle.block_reason(id,slot).is_empty(),id+" blocked explanation")
		legal.clear()
		routes[0].clear()
		check(Battle.build_slots(id).size() >= 20 and not Battle.routes_for_map(id)[0].is_empty(),id+" cache safe from callers")
		var wave := WaveManager.new(id)
		var bosses := {}
		for n: int in range(1,wave.limit):
			for code: String in wave.preview_codes(n):
				if code in Enemy.BOSSES:
					bosses[code] = true
		check(not bosses.is_empty() and (bosses.has("Y") or bosses.has("Z") or bosses.has("Q")),id+" new boss encounter")
		check(wave.preview_codes(wave.limit).values().reduce(func(a: int,b: int) -> int: return a+b,0) == 76,id+" final cadence preserved")
		if wave.limit >= 15:
			check(wave.preview_codes(wave.limit-1).get("X",0) == 1,id+" original Colossus retained")

func dispatch_wave(id: String, wave_index: int, expected_routes: int) -> void:
	game.reset(id,"story")
	# Select the scheduled wave through its actual start/spawn methods.
	game.wave.index = wave_index-1
	game.start_wave()
	while not game.wave.pending.is_empty():
		game.spawn(2.0)
	var distribution := {}
	for enemy: Enemy in game.units:
		var idx := enemy.route_index
		distribution[idx] = distribution.get(idx,0)+1
		var path: Path2D = (game.air_routes if enemy.air else game.ground_routes)[idx]
		check(enemy.get_parent() == path,id+" actual route parent")
		check(enemy.position.is_equal_approx(path.curve.get_point_position(0)),id+" true entry position")
		check(not enemy.loop,id+" finite PathFollow")
		if idx > 0:
			check(path.get_parent() == (game.air if enemy.air else game.ground),id+" projected render inheritance")
	check(distribution.size() == expected_routes,id+" actual entrance distribution wave "+str(wave_index))
	check(game.units.size() == game.wave.preview_codes(wave_index).values().reduce(func(a: int,b: int) -> int: return a+b,0),id+" actual count matches preview")

func command(action: String, target: String, kind := "") -> void:
	game.order({"action":action,"target":target,"tower_type":kind if action == "build" else "","ability_name":kind if action == "ability" else ""})

func grid_commands(id: String) -> void:
	game.reset(id,"story")
	game.money = 3000
	var legal := game.active_build_slots
	var target := game.active_target_slots
	var cell := ""
	var blocked := ""
	for key: String in target:
		if Battle.grid_cell(key).x < 0:
			continue
		if cell.is_empty() and legal.has(key):
			cell = key
		elif blocked.is_empty() and not legal.has(key):
			blocked = key
		check(game.marks[key] == target[key],id+" support target exact "+key)
	check(not cell.is_empty() and not blocked.is_empty(),id+" cells testable")
	var prior := game.money
	command("build",blocked,"mg_nest")
	check(game.towers.is_empty() and game.money == prior,id+" blocked build consumes nothing")
	command("build",cell.to_upper(),"mg_nest")
	check(game.towers.has(cell) and game.towers[cell].position == target[cell],id+" uppercase input builds exact cell")
	if not game.towers.has(cell):
		return
	prior = game.money
	command("build",cell,"mg_nest")
	check(game.towers.size() == 1 and game.money == prior,id+" no stacking")
	command("upgrade",cell)
	check(game.towers[cell].profile.level == 1,id+" grid upgrade")
	check(game.choose_branch(cell,"power"),id+" grid branch")
	game.towers[cell].damage(25)
	game.maintenance("repair",cell)
	check(game.towers[cell].integrity == game.towers[cell].capacity(),id+" grid repair")
	command("ability",blocked,"artillery")
	check(game.impact.is_equal_approx(target[blocked]) and game.timers.artillery > 0,id+" legal support even on non-buildable cell")
	game.maintenance("demolish",cell)
	game.maintenance("confirm","")
	check(game.towers.is_empty(),id+" grid sale")

func bosses() -> void:
	game.reset("ridge","standard")
	check(Enemy.BOSSES.size() == 4 and Enemy.DATA.size() == 14,"four distinct legendary units")
	for code: String in Enemy.BOSSES:
		game.add_enemy(code,2)
		var enemy: Enemy = game.units[-1]
		check(enemy.is_boss() and enemy.shield > 0 and enemy.route_index == 2,"real boss instance "+code)
		check(WaveManager.NAMES.has(code),"boss briefing name "+code)
	var obelisk: Enemy = game.units[1]
	var start := obelisk.progress
	obelisk.move(0.1)
	var shielded := obelisk.progress-start
	obelisk.hit(obelisk.shield)
	start = obelisk.progress
	obelisk.move(0.1)
	check(obelisk.progress-start > shielded,"Obelisk changes movement after shield break")
	var raven: Enemy = game.units[2]
	check(raven.air and raven.get_parent() == game.air_routes[2],"air boss uses alternate air layer")
	var mirage: Enemy = game.units[3]
	mirage.hit(mirage.shield + ceili(mirage.max_hp*.55))
	check(mirage.hp > 0 and mirage.shield_regenerated and mirage.shield > 0,"Mirage reforms shield once")
	mirage.hit(mirage.shield)
	check(mirage.shield == 0,"Mirage cannot endlessly re-form shield")
	mirage.hit(mirage.hp+100)
	check(mirage.hp <= 0 and mirage.shield == 0,"Mirage never revives")
	for id: String in LOOP_MAPS:
		game.reset(id,"story")
		game.add_enemy("I",2)
		var looping: Enemy = game.units[0]
		var prior := 0.0
		for i: int in 140:
			looping.move(1.0)
			check(looping.progress >= prior,id+" no backwards/wrapping progress")
			prior = looping.progress
			if looping.progress_ratio >= 1:
				break
		check(looping.progress_ratio >= 1,id+" loop finishes instead of trapping enemy")
		check(looping.position.is_equal_approx(Battle.routes_for_map(id)[2][-1]),id+" loop reaches actual exit")

func run() -> void:
	catalog()
	root.size = Vector2i(1600,800)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	# Exercise real game objects under deterministic manual ticks.
	game.set_physics_process(false)
	game.set_process(false)
	game.hide()
	await process_frame
	await process_frame
	for id: String in Battle.ROUTES:
		var active_count := 3 if id in THREE_ROUTES else 2
		dispatch_wave(id,1,1 if id == "river" else active_count)
		dispatch_wave(id,3,active_count)
		grid_commands(id)
	bosses()
	game.queue_free()
	await create_timer(0.5).timeout
	print("Multiroute + grid: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))
