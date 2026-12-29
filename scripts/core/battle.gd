extends Node2D

signal enemy_shot(origin: Vector2, target: Vector2)
signal menu_opened()
const FINAL_WAVE := 12
const Difficulty := preload("difficulty.gd")
# Difficulty selection is persisted by the UI. The active copy is fixed until
# the next reset, including when leaving or restarting a practice session.
var difficulty_id := "standard"
var active_difficulty_id := "standard"
var difficulty_profile: Dictionary = Difficulty.profile("standard")
var duel_enabled := false
# Same ordinary game waves on both independent PvP boards; cinematic
# directives, heat, autonomous preparation countdown and AI are solo-only.
var competitive_mode := false
var rival: Variant = null
signal voice_mode_requested(enabled: bool)
signal tower_skill_ready(slot_id: String)
signal tower_skill_used(slot_id: String, tower_type: String)
signal finale_phase_changed(phase: String)
signal wave_briefing(index: int)
signal heat_changed(value: float)
signal urgent_changed(active: bool)
signal map_changed(map_id: String)
signal command_executed(command: Dictionary)
signal battle_ended()
signal wave_started(index: int)
signal wave_cleared(index: int)
signal finale_started()
signal finale_ended(victory: bool)

const Enemy := preload("enemy.gd")
const Tower := preload("tower.gd")
const WaveManager := preload("wave_manager.gd")
const Heat := preload("heat.gd")
const ROUTES := {
	"forest":[Vector2(0,540),Vector2(290,540),Vector2(290,180),Vector2(690,180),Vector2(690,330),Vector2(1020,330),Vector2(1020,540),Vector2(1280,540)],
	"station":[Vector2(0,330),Vector2(240,330),Vector2(240,120),Vector2(800,120),Vector2(800,570),Vector2(1280,570)],
	"quarry":[Vector2(0,130),Vector2(1000,130),Vector2(1000,310),Vector2(420,310),Vector2(420,550),Vector2(1280,550)],
	"islands":[Vector2(0,435),Vector2(230,435),Vector2(230,240),Vector2(490,240),Vector2(490,490),Vector2(780,490),Vector2(780,170),Vector2(1100,170),Vector2(1100,490),Vector2(1280,490)],
	"ridge":[Vector2(0,170),Vector2(200,170),Vector2(200,300),Vector2(470,300),Vector2(470,155),Vector2(900,155),Vector2(900,490),Vector2(1280,490)],
	"canyon":[Vector2(0,160),Vector2(840,160),Vector2(840,340),Vector2(330,340),Vector2(330,540),Vector2(1280,540)],
	"tundra":[Vector2(0,200),Vector2(1060,200),Vector2(1060,540),Vector2(1280,540)],
	"marsh":[Vector2(0,370),Vector2(220,370),Vector2(220,180),Vector2(510,180),Vector2(510,470),Vector2(800,470),Vector2(800,240),Vector2(1050,240),Vector2(1050,540),Vector2(1280,540)],
	"river":[Vector2(0,180),Vector2(600,180),Vector2(600,540),Vector2(1280,540)],
	"port":[Vector2(0,540),Vector2(380,540),Vector2(380,180),Vector2(910,180),Vector2(910,540),Vector2(1280,540)]
}
# Additional finite arcade routes. Each starts at a distinct board edge and
# merges into the map's original exit; repeated vertices make one loop, not an
# endless PathFollow loop. The original ROUTES constant stays available.
const SIDE_ROUTES := {
	"river":[
		[Vector2(170,720), Vector2(170,570), Vector2(380,570), Vector2(380,340), Vector2(600,340), Vector2(600,540), Vector2(1280,540)]
	],
	"port":[
		[Vector2(130,0), Vector2(130,180), Vector2(380,180), Vector2(910,180), Vector2(910,540), Vector2(1280,540)]
	],
	"canyon":[
		[Vector2(470,0), Vector2(470,65), Vector2(70,65), Vector2(70,160), Vector2(840,160), Vector2(840,340), Vector2(330,340), Vector2(330,540), Vector2(1280,540)]
	],
	"tundra":[
		[Vector2(100,720), Vector2(100,420), Vector2(290,420), Vector2(290,540), Vector2(760,540), Vector2(760,200), Vector2(1060,200), Vector2(1060,540), Vector2(1280,540)]
	],
	"forest":[
		[Vector2(90,0), Vector2(90,65), Vector2(690,65), Vector2(690,180), Vector2(690,330), Vector2(1020,330), Vector2(1020,540), Vector2(1280,540)],
		[Vector2(70,720), Vector2(70,660), Vector2(400,660), Vector2(400,540), Vector2(290,540), Vector2(290,180), Vector2(690,180), Vector2(690,330), Vector2(1020,330), Vector2(1020,540), Vector2(1280,540)]
	],
	"station":[
		[Vector2(90,0), Vector2(90,120), Vector2(240,120), Vector2(800,120), Vector2(800,570), Vector2(1280,570)],
		[Vector2(60,720), Vector2(60,630), Vector2(560,630), Vector2(560,310), Vector2(800,310), Vector2(800,570), Vector2(1280,570)]
	],
	"quarry":[
		[Vector2(470,0), Vector2(470,130), Vector2(1000,130), Vector2(1000,310), Vector2(420,310), Vector2(420,550), Vector2(1280,550)],
		[Vector2(60,720), Vector2(60,585), Vector2(360,585), Vector2(360,690), Vector2(60,690), Vector2(60,585), Vector2(420,585), Vector2(420,550), Vector2(1280,550)]
	],
	"marsh":[
		[Vector2(60,0), Vector2(60,60), Vector2(220,60), Vector2(220,180), Vector2(510,180), Vector2(510,470), Vector2(800,470), Vector2(800,240), Vector2(1050,240), Vector2(1050,540), Vector2(1280,540)],
		[Vector2(330,720), Vector2(330,625), Vector2(630,625), Vector2(630,540), Vector2(800,540), Vector2(800,470), Vector2(800,240), Vector2(1050,240), Vector2(1050,540), Vector2(1280,540)]
	],
	"islands":[
		[Vector2(60,0), Vector2(60,90), Vector2(490,90), Vector2(490,240), Vector2(490,490), Vector2(780,490), Vector2(780,170), Vector2(1100,170), Vector2(1100,490), Vector2(1280,490)],
		[Vector2(620,720), Vector2(620,660), Vector2(870,660), Vector2(870,560), Vector2(620,560), Vector2(620,660), Vector2(780,660), Vector2(780,490), Vector2(780,170), Vector2(1100,170), Vector2(1100,490), Vector2(1280,490)]
	],
	"ridge":[
		[Vector2(230,0), Vector2(230,65), Vector2(550,65), Vector2(550,155), Vector2(900,155), Vector2(900,490), Vector2(1280,490)],
		[Vector2(200,720), Vector2(200,630), Vector2(520,630), Vector2(520,470), Vector2(200,470), Vector2(200,630), Vector2(650,630), Vector2(650,490), Vector2(900,490), Vector2(1280,490)]
	],
}
const SLOTS := {
	"forest":{"bridge":Vector2(120,440),"mill":Vector2(380,450),"ford":Vector2(510,265),"hill":Vector2(800,240),"depot":Vector2(925,410),"gate":Vector2(1160,630)},
	"station":{"bridge":Vector2(130,220),"mill":Vector2(360,210),"ford":Vector2(590,210),"hill":Vector2(710,400),"depot":Vector2(920,490),"gate":Vector2(1170,650)},
	"quarry":{"bridge":Vector2(170,220),"mill":Vector2(590,220),"ford":Vector2(890,220),"hill":Vector2(320,430),"depot":Vector2(680,460),"gate":Vector2(1100,640)},
	"islands":{"bridge":Vector2(125,345),"mill":Vector2(365,315),"ford":Vector2(380,560),"hill":Vector2(665,405),"depot":Vector2(875,260),"gate":Vector2(1190,395)},
	"ridge":{"bridge":Vector2(110,260),"mill":Vector2(300,230),"ford":Vector2(560,240),"hill":Vector2(790,240),"depot":Vector2(1020,400),"gate":Vector2(1170,580)},
	"canyon":{"bridge":Vector2(165,250),"mill":Vector2(490,245),"ford":Vector2(940,245),
		"hill":Vector2(220,450),"depot":Vector2(650,435),"gate":Vector2(1100,630)},
	"tundra":{"bridge":Vector2(135,300),"mill":Vector2(360,100),"ford":Vector2(590,300),
		"hill":Vector2(845,100),"depot":Vector2(960,410),"gate":Vector2(1130,630)},
	"marsh":{"bridge":Vector2(110,275),"mill":Vector2(365,270),"ford":Vector2(410,415),
		"hill":Vector2(675,375),"depot":Vector2(922,340),"gate":Vector2(1150,440)},
	"river":{"bridge":Vector2(180,270),"mill":Vector2(410,90),"ford":Vector2(690,230),
		"hill":Vector2(510,460),"depot":Vector2(830,450),"gate":Vector2(1100,630)},
	"port":{"pier":Vector2(200,450),"hangar":Vector2(470,400),"beacon":Vector2(520,90),
		"crane":Vector2(790,270),"dock":Vector2(1000,350),"fort":Vector2(1130,630)}
}
const NAMES := {
	"forest":"Чаща","station":"Станция","quarry":"Карьер","islands":"Острова","ridge":"Хребет",
	"river":"Переправа","port":"Порт","canyon":"Каньон","tundra":"Тундра","marsh":"Болота",
	"tesla":"Тесла","sniper":"Снайпер",
	"bridge":"Мост","mill":"Мельница","ford":"Брод","hill":"Высота","depot":"Склад","gate":"Ворота",
	"pier":"Причал","hangar":"Ангар","beacon":"Маяк","crane":"Кран","dock":"Док","fort":"Форт",
	"mg_nest":"Пулемёт","mortar":"Миномёт","aa_gun":"Зенитка","at_gun":"Пушка","radar_tower":"Радар",
	"airstrike":"Авиаудар","artillery":"Залп","emp_flare":"Импульс","upgrade":"Усиление"
}
# Authored non-buildable regions: water/ice, cliffs and fixed buildings.
# One canonical placement grid across all game modes. The old named sites
# remain purely orientation coordinates and aliases to legal cells.
const GRID_COLUMNS := 16
const GRID_ROWS := 9
const GRID_SIZE := Vector2(1280.0/GRID_COLUMNS,720.0/GRID_ROWS)
const GRID_ROAD_RADIUS := 32.0 # outer bevel of the 64px road
# Obstacle authoring is stored in the original coarse map regions, not the
# current tile IDs, so it remains stable when the visible grid is refined.
const OBSTACLE_REGION_SIZE := Vector2(1280.0/12.0,720.0/7.0)
const GRID_OBSTACLES := {
	"forest":["k1", "j2", "k2", "e7", "f7", "h1", "i1", "j1", "l1"],
	"station":["j1", "j2", "k1", "e4", "f4", "a6", "b6", "c6", "d6", "e6"],
	"quarry":["b6", "c6", "a7", "b7", "c7", "k1", "l1"],
	"islands":["a1", "b1", "c1", "e1", "f1", "g1", "k1", "l1", "a2", "f2", "g2", "l2", "f3", "k3", "e4", "i4", "j4", "i5", "j5", "g6", "h6", "i6", "j6", "a7", "b7", "c7", "g7", "h7", "i7", "j7", "k7", "l7", "b2"],
	"ridge":["a1", "b1", "c1", "d1", "e1", "g1", "i1", "j1", "k1", "l1", "l2", "f5", "e6", "f6", "g6", "a7", "l7"],
	"canyon":["f1", "g1", "h1", "i1", "j1", "k1", "l1", "a7", "b7"],
	"tundra":["c1", "k1", "l2", "l3", "g4", "l4", "a5", "b5", "d5", "e5", "f5", "b6", "e6", "g6", "h6", "b7", "l7", "a1", "b1"],
	"marsh":["a1", "b1", "f1", "g1", "j1", "k1", "l1", "k2", "f3", "f4", "a6", "b6", "g6", "h6", "i6", "a7", "b7", "g7", "l7", "a2", "b2"],
	"river":["l1", "l2", "a4", "b4", "c4", "f4", "g4", "i4", "j4", "k4", "l4", "a6", "a7", "k1"],
	"port":["a1", "b1", "c1", "a2", "b2", "a3", "b3", "c3", "a4", "k1", "k2", "l2", "f4", "g4", "b4", "c4"],
}
static var _grid_targets: Dictionary = {}
static var _grid_builds: Dictionary = {}
static var _grid_reasons: Dictionary = {}
static var _landmark_aliases: Dictionary = {}
const ABILITIES := {"airstrike":[150,240,24],"artillery":[210,180,18],"emp_flare":[190,0,16]}
var map_id := ""
var ground := Path2D.new()
var air := Path2D.new()
# Index zero is the original road and air path. Extra paths inherit their
# parent layers' visibility and transform, but use independent logical curves.
var ground_routes: Array[Path2D] = []
var air_routes: Array[Path2D] = []
var wave_route_spawned := 0
var rival_route_spawned := 0
var active_build_slots: Dictionary = {}
var active_target_slots: Dictionary = {}
var units: Array[Enemy] = []
var towers := {}
var marks := {}
var timers := {}
var wave := WaveManager.new()
var heat := Heat.new()
var hp := 15.0
var phase := ""
var urgent := false
var phase_time := 0.0
var spawned := 0
var directive_pending := false
var outcome := ""
var strike := ""
var animation_time := 0.0
var money := 300
var paused := false
var ended := false
var pending_sale: Tower
var sale_time := 0.0
var selected := "":
	set(value):
		if not map_id.is_empty():
			value = resolve_slot(map_id,value)
		if value != selected:
			cancel_sale()
		selected = value
var message := ""
var mic := 0.0
var effect := 0.0
var impact := Vector2.ZERO
var blast := 0.0

static func routes_for_map(id: String) -> Array:
	if not ROUTES.has(id):
		return []
	var result: Array = [ROUTES[id]]
	result.append_array(SIDE_ROUTES.get(id,[]))
	# Constants cannot be mutated by callers; returning independent arrays
	# keeps previews and tests from accidentally modifying map data.
	return result.duplicate(true)

static func grid_cell(id: String) -> Vector2:
	var key := id.to_lower()
	if key.length() != 2:
		return Vector2(-1,-1)
	var column := key.unicode_at(0)-97
	var row := key.unicode_at(1)-49
	if column < 0 or column >= GRID_COLUMNS or row < 0 or row >= GRID_ROWS:
		return Vector2(-1,-1)
	return Vector2(column+.5,row+.5)*GRID_SIZE

static func slot_label(id: String) -> String:
	var key := id.to_lower()
	return String(NAMES[key]) if NAMES.has(key) else (key.to_upper() if grid_cell(key).x >= 0 else id)

# Every route is authored as orthogonal segments. The exact distance from
# the whole square (not just its centre) to a segment determines whether the
# visible road, including its rounded bevel at a corner, overlaps the tile.
static func distance_from_cell_to_routes(center: Vector2, routes: Array) -> float:
	var cell_min := center-GRID_SIZE*.5
	var cell_max := center+GRID_SIZE*.5
	var best := INF
	for route: Array in routes:
		for i: int in range(route.size()-1):
			var a: Vector2 = route[i]
			var b: Vector2 = route[i+1]
			var lo := a.min(b)
			var hi := a.max(b)
			var dx := maxf(0,maxf(cell_min.x-hi.x,lo.x-cell_max.x))
			var dy := maxf(0,maxf(cell_min.y-hi.y,lo.y-cell_max.y))
			best = minf(best,Vector2(dx,dy).length())
	return best

static func obstacle_region(center: Vector2) -> String:
	return String.chr(97+clampi(floori(center.x/OBSTACLE_REGION_SIZE.x),0,11))+str(clampi(floori(center.y/OBSTACLE_REGION_SIZE.y),0,6)+1)

static func _prepare_grid(id: String) -> void:
	if _grid_targets.has(id):
		return
	var targets: Dictionary = {}
	var builds: Dictionary = {}
	var reasons: Dictionary = {}
	var routes := routes_for_map(id)
	if not routes.is_empty():
		for row: int in GRID_ROWS:
			for col: int in GRID_COLUMNS:
				var key := "%s%d" % [String.chr(97+col),row+1]
				var p := grid_cell(key)
				targets[key] = p
				var reason := ""
				if distance_from_cell_to_routes(p,routes) <= GRID_ROAD_RADIUS:
					reason = "На дороге"
				elif obstacle_region(p) in GRID_OBSTACLES.get(id,[]):
					reason = "Зона препятствия"
				if reason.is_empty():
					builds[key] = p
				else:
					reasons[key] = reason
	# Compatibility for old tutorial/narrative and typed landmark commands:
	# each old name points into the same cell dictionary, never a second pad.
	var aliases := {}
	var assigned := {}
	for name: String in SLOTS.get(id,{}):
		var landmark: Vector2 = SLOTS[id][name]
		var best := INF
		var nearest := ""
		for key: String in builds:
			var d: float = landmark.distance_squared_to(builds[key])
			if d < best and not assigned.has(key):
				best = d
				nearest = key
		if not nearest.is_empty():
			aliases[name] = nearest
			assigned[nearest] = true
	_grid_targets[id] = targets
	_grid_builds[id] = builds
	_grid_reasons[id] = reasons
	_landmark_aliases[id] = aliases

static func resolve_slot(id: String, slot: String) -> String:
	_prepare_grid(id)
	var key := slot.to_lower()
	return _landmark_aliases[id].get(key,key)

static func landmark_cells(id: String) -> Array:
	_prepare_grid(id)
	return _landmark_aliases[id].values()

static func point_to_cell(point: Vector2) -> String:
	if not Rect2(Vector2.ZERO,Vector2(1280,720)).has_point(point):
		return ""
	return String.chr(97+floori(point.x/GRID_SIZE.x))+str(floori(point.y/GRID_SIZE.y)+1)

static func distance_to_routes(point: Vector2, routes: Array) -> float:
	var answer := INF
	for route: Array in routes:
		for i: int in range(route.size()-1):
			answer = minf(answer,point.distance_to(Geometry2D.get_closest_point_to_segment(point,route[i],route[i+1])))
	return answer

static func target_slots(id: String) -> Dictionary:
	_prepare_grid(id)
	return _grid_targets[id].duplicate()

static func build_slots(id: String) -> Dictionary:
	_prepare_grid(id)
	return _grid_builds[id].duplicate()

static func block_reason(id: String, cell: String) -> String:
	_prepare_grid(id)
	var key := cell.to_lower()
	if not _grid_targets[id].has(key):
		return "Нет такой клетки"
	return _grid_reasons[id].get(key,"")

func setup_route_layers(id: String) -> void:
	for path: Path2D in ground_routes + air_routes:
		if path != ground and path != air and is_instance_valid(path):
			path.free()
	ground_routes = [ground]
	air_routes = [air]
	var routes := routes_for_map(id)
	for index: int in routes.size():
		var curve := Curve2D.new()
		for p: Vector2 in routes[index]:
			curve.add_point(p)
		if index == 0:
			ground.curve = curve
			air.curve = curve
		else:
			var land := Path2D.new()
			land.name = "GroundRoute%d" % (index+1)
			land.curve = curve
			ground.add_child(land)
			ground_routes.append(land)
			var sky := Path2D.new()
			sky.name = "AirRoute%d" % (index+1)
			sky.curve = curve
			air.add_child(sky)
			air_routes.append(sky)
	wave_route_spawned = 0
	rival_route_spawned = 0

func wave_routes_count(wave_index: int) -> int:
	# The original beginner tutorial and iconic river finale retain their
	# original flow. Other maps expose alternate entrances right from wave 1.
	if map_id == "river" and (wave_index <= 2 or wave_index == wave.limit):
		return 1
	return maxi(1,ground_routes.size())

func next_wave_route() -> int:
	var count := wave_routes_count(wave.index)
	var route := (wave_route_spawned + maxi(wave.index-1,0)) % count
	wave_route_spawned += 1
	return route

func next_rival_route() -> int:
	var route := rival_route_spawned % wave_routes_count(wave.index)
	rival_route_spawned += 1
	return route

func _init() -> void:
	menu_opened.connect(_leave_duel)

func _leave_duel() -> void:
	rival = null
	duel_enabled = false

func set_difficulty(id: Variant) -> bool:
	if not Difficulty.valid(id):
		return false
	difficulty_id = String(id)
	return true

func reset(id: String, difficulty_override := "") -> void:
	if not ROUTES.has(id) or not SLOTS.has(id):
		return
	var next_difficulty := Difficulty.normalize(difficulty_id if difficulty_override.is_empty() else difficulty_override)
	var next_profile := Difficulty.profile(next_difficulty)
	rival = null
	if duel_enabled and not competitive_mode and ResourceLoader.exists("res://scripts/core/rival.gd"):
		var script := load("res://scripts/core/rival.gd") as Script
		rival = script.new()
		rival.reset(WaveManager.MAP_LIMITS.get(id, FINAL_WAVE))
		rival.money = int(next_profile.rival_money)
	elif duel_enabled:
		duel_enabled = false
	cancel_sale()
	if map_id != "" and not ended:
		battle_ended.emit()
	for node: Node in units + towers.values():
		node.free()
	units.clear()
	towers.clear()
	marks.clear()
	map_id = id
	setup_route_layers(id)
	active_build_slots = build_slots(id)
	active_target_slots = target_slots(id)
	marks = active_target_slots.duplicate()
	selected = resolve_slot(id,SLOTS[id].keys()[0])
	for key: String in ABILITIES:
		timers[key] = 0.0
	active_difficulty_id = next_difficulty
	difficulty_profile = next_profile
	wave = WaveManager.new(id,float(difficulty_profile.spawn_spacing))
	heat = Heat.new()
	hp = 15.0
	phase = ""
	phase_time = 0
	animation_time = 0
	spawned = 0
	directive_pending = false
	outcome = ""
	strike = ""
	set_urgent(false)
	heat_changed.emit(0)
	money = int(difficulty_profile.start_money)
	ended = false
	paused = false
	effect = 0
	message = "Выберите позицию и орудие"
	map_changed.emit(id)
	wave_briefing.emit(1)
	queue_redraw()

func set_urgent(active: bool) -> void:
	if active != urgent:
		urgent = active
		urgent_changed.emit(active)

func enter_phase(next: String) -> void:
	phase = next
	phase_time = 0.0
	if not accepts_heat():
		set_urgent(false)
	finale_phase_changed.emit(phase)

func accepts_heat() -> bool:
	return phase in ["buildup", "last_stand"]

func rally() -> void:
	if paused or ended or not accepts_heat():
		return
	heat.pulse()
	heat_changed.emit(heat.value)
	set_urgent(heat.value >= 75)

func request_directive() -> void:
	if not paused and not ended and phase == "last_directive" and phase_time < 12:
		# Resolve after breaches and the deadline in the same physics tick.
		directive_pending = true

func overheat() -> float:
	match phase:
		"buildup": return lerpf(1.0, 0.85, minf(1, phase_time / 30.4))
		"last_stand": return lerpf(0.85, 0.7, minf(1, phase_time / 29.6))
		"last_directive": return 0.7
	return 1.0

func finish(won: bool) -> void:
	if ended:
		return
	cancel_sale()
	ended = true
	clear_skills()
	wave.active = false
	directive_pending = false
	outcome = "ДИРЕКТИВА ВЫПОЛНЕНА" if won else ("Штаб потерян" if hp <= 0 else "Приказ не получен")
	if won:
		for e: Enemy in units:
			e.free()
		units.clear()
	# A competitive board may finish before the other board. The actual
	# duel outcome owns presentation/radio, not the intermediate board.
	if competitive_mode:
		return
	if wave.index == wave.limit:
		enter_phase("victory" if won else "defeat")
		finale_ended.emit(won)
	battle_ended.emit()

func start_wave() -> void:
	if map_id.is_empty() or ended or paused or wave.active or wave.index >= wave.limit:
		return
	wave.start()
	wave_route_spawned = 0
	if wave.index == wave.limit:
		cancel_sale()
	wave_started.emit(wave.index)
	if wave.index == wave.limit and not competitive_mode:
		finale_started.emit()
	spawn(0)

func add_enemy(code: String, route_index := 0) -> void:
	if not Enemy.DATA.has(code) or ground_routes.is_empty():
		return
	var e := Enemy.new(code)
	e.configure_difficulty(difficulty_profile.enemy_hp,difficulty_profile.enemy_speed,difficulty_profile.reward)
	e.route_index = clampi(route_index,0,ground_routes.size()-1)
	(air_routes if e.air else ground_routes)[e.route_index].add_child(e)
	units.append(e)

func spawn(dt: float) -> void:
	var code := wave.spawn(dt)
	if code != "":
		add_enemy(code,next_wave_route())
		if wave.index == wave.limit and not competitive_mode:
			spawned += 1
			match spawned:
				1: enter_phase("buildup")
				39: enter_phase("last_stand")
				76: enter_phase("last_directive")

func settle() -> void:
	for i: int in range(units.size()-1,-1,-1):
		var e := units[i]
		if e.hp <= 0:
			if wave.index < wave.limit or competitive_mode:
				money += e.reward
			units.remove_at(i)
			e.free()
	if (wave.index < wave.limit or competitive_mode) and wave.active and units.is_empty() and wave.pending.is_empty():
		wave.active = false
		money += int(difficulty_profile.wave_bonus)
		wave.preparation = float(difficulty_profile.preparation)
		if competitive_mode:
			if wave.index == wave.limit:
				finish(true)
		else:
			wave_cleared.emit(wave.index)
			wave_briefing.emit(wave.index + 1)

func tick(dt: float) -> void:
	if paused:
		return
	animation_time += dt
	phase_time += dt
	if ended:
		return
	effect -= dt
	if pending_sale:
		sale_time -= dt
		if sale_time <= 0.000001:
			cancel_sale()
			message = "Время подтверждения истекло"
	if accepts_heat():
		var previous := heat.value
		heat.advance(dt)
		if previous != heat.value:
			heat_changed.emit(heat.value)
			set_urgent(heat.value >= 75)
	var elapsed := dt * heat.recovery()
	for key: String in timers:
		timers[key] = maxf(0, timers[key] - elapsed)
	if wave.active:
		for i: int in range(units.size()-1,-1,-1):
			var e := units[i]
			e.marked = maxf(0,e.marked-dt)
			if not e.attacked and e.frozen <= 0:
				attack_nearest(e)
			e.move(dt)
			if e.progress_ratio >= 1:
				hp = maxf(0, hp - e.breach * heat.breach_factor())
				units.remove_at(i)
				e.free()
				if hp == 0:
					finish(false)
					return
		if phase == "last_directive":
			if phase_time >= 12.0 - 0.000001:
				finish(false)
				return
			if directive_pending:
				finish(true)
				return
		if duel_enabled and rival != null and wave.index < wave.limit:
			var incoming: String = rival.tick(dt,wave.index)
			if rival.hp <= 0:
				finish(true)
				return
			if Enemy.DATA.has(incoming) and incoming not in Enemy.BOSSES:
				add_enemy(incoming,next_rival_route())
		spawn(dt)
		update_detection()
	elif wave.index > 0 and not competitive_mode:
		wave.preparation -= dt
		if wave.preparation <= 0.000001:
			start_wave()
	var allies := towers.values()
	for tower: Tower in allies:
		tower.repair_wait = maxf(0,tower.repair_wait-dt)
		if tower.integrity == 0:
			continue
		var speed := overheat() * heat.fire_rate()
		if wave.active:
			if tower.burst > 0:
				speed *= 2
			var before := tower.recharge
			tower.advance_skill(dt,units)
			if before > 0 and tower.recharge == 0 and towers.get(selected) == tower and phase != "last_directive":
				tower_skill_ready.emit(selected)
		tower.tick(dt,units,allies,speed)
	settle()

func valid(c: Dictionary) -> bool:
	if c.size() != 4:
		return false
	for key: String in ["action","target","tower_type","ability_name"]:
		if typeof(c.get(key)) != TYPE_STRING:
			return false
	if not active_target_slots.has(c.target):
		return false
	if c.action != "ability" and not active_build_slots.has(c.target):
		return false
	match c.action:
		"build": return Tower.DATA.has(c.tower_type) and c.ability_name == ""
		"upgrade": return c.tower_type == "" and c.ability_name == ""
		"ability": return c.tower_type == "" and ABILITIES.has(c.ability_name)
	return false

func command_received(c: Dictionary) -> void:
	order(c,true)

func speech_activity(level: float) -> void:
	mic = clampf(level,0,1)

func order(c: Dictionary, voice := false) -> void:
	if c.get("target") is String:
		c = c.duplicate()
		c.target = resolve_slot(map_id,c.target)
	if ended or paused or phase == "last_directive" or map_id == "" or c.get("action") == "none":
		return
	if not valid(c):
		message = "Приказ отклонён"
		return
	if voice:
		rally()
	selected = c.target
	var key: String = c.tower_type + c.ability_name if c.action != "upgrade" else "upgrade"
	var reason := execute(c)
	message = "%s · %s — %s" % [slot_label(selected),NAMES[key],reason if reason else "принято"]
	if reason.is_empty():
		command_executed.emit(c.duplicate())
		settle()
	queue_redraw()

func execute(c: Dictionary) -> String:
	if not valid(c) or selected != c.target:
		return "недоступная позиция"
	update_detection()
	var tower: Tower = towers.get(selected)
	if wave.index == wave.limit and c.action != "ability":
		return "закупка закрыта"
	match c.action:
		"build":
			if tower:
				return "занято"
			var cost: int = Tower.DATA[c.tower_type][0]
			if money < cost:
				return "нет средств"
			money -= cost
			tower = Tower.new(c.tower_type)
			tower.position = active_build_slots[selected]
			towers[selected] = tower
			add_child(tower)
		"upgrade":
			if not tower:
				return "нет башни"
			if tower.integrity == 0:
				return "сначала ремонт"
			if tower.profile.level == 3:
				return "максимум"
			if not tower.can_upgrade():
				return "выберите один из двух путей"
			if money < tower.price():
				return "нет средств"
			money -= tower.price()
			tower.upgrade()
			if tower.profile.level == 3:
				tower_skill_ready.emit(selected)
		"ability":
			var id: String = c.ability_name
			if timers[id] > 0.000001:
				return "перезарядка"
			var data: Array = ABILITIES[id]
			timers[id] = data[2]
			strike = id
			effect = 0.45
			impact = marks[selected]
			blast = data[0]
			for e: Enemy in units:
				if impact.distance_to(e.position) > blast:
					continue
				if id == "emp_flare":
					if e.base_kind != "I":
						e.frozen = 5
				elif id == "airstrike" or not e.air:
					e.hit(data[1])
	return ""

func clear_skills() -> void:
	for t: Tower in towers.values():
		t.clear_skill()
	for e: Enemy in units:
		e.marked = 0

func activate_named_skill(slot_id: String, skill_name: String, from_voice: bool) -> void:
	if map_id.is_empty() or pending_sale:
		message = "Навык недоступен"
		return
	slot_id = selected if slot_id == "@selected" else resolve_slot(map_id,slot_id)
	var tower: Tower = towers.get(slot_id)
	if not tower:
		message = "Нет башни на указанной клетке"
		return
	if not Tower.PATHS[tower.kind].has(tower.branch):
		message = "Сначала выберите ветку"
		return
	var actual: String = tower.skill_data()[0]
	if actual.to_lower().replace("ё","е") != skill_name.strip_edges().to_lower().replace("ё","е"):
		message = "У этой башни навык «%s»" % actual
		return
	# Existing authoritative skill path checks level, wave, cooldown,
	# integrity and whether the skill has a valid in-game effect.
	activate_skill(slot_id,from_voice)

func activate_skill(slot_id: String, from_voice: bool) -> void:
	slot_id = resolve_slot(map_id,slot_id)
	update_detection()
	var t: Tower = towers.get(slot_id)
	if paused or ended or not wave.active or phase == "last_directive":
		message = "Нужна активная волна"
	elif not t:
		message = "На позиции нет орудия"
	elif t.integrity == 0:
		message = "Сначала восстановите позицию"
	elif t.profile.level < 3:
		message = "Требуется уровень 3"
	elif t.recharge > 0:
		message = "Перезарядка · %d с" % ceili(t.recharge)
	elif not t.activate(units,towers.values()):
		message = "Нет повреждённых союзников" if t.kind == "radar_tower" and t.branch == "speed" else "Нет подходящей цели"
	else:
		if from_voice:
			rally()
		message = "%s · %s" % [slot_label(slot_id),t.skill_data()[0]]
		tower_skill_used.emit(slot_id,t.kind)
		settle()

func attack_nearest(enemy: Enemy) -> void:
	var nearest: Tower
	var distance := 135.0
	for t: Tower in towers.values():
		var d := enemy.position.distance_to(t.position)
		if t.integrity > 0 and d <= distance:
			nearest = t
			distance = d
	if nearest:
		enemy.attacked = true
		nearest.damage(maxi(1,roundi(Enemy.CONTACT_DAMAGE[enemy.kind] * float(difficulty_profile.enemy_contact))))
		enemy_shot.emit(enemy.position,nearest.position)

func cancel_sale() -> void:
	pending_sale = null
	sale_time = 0

func maintenance(action: String, slot_id: String) -> void:
	if competitive_mode and action in ["demolish","confirm","cancel"]:
		message = "В дуэли снос отключён для обоих"
		return
	slot_id = resolve_slot(map_id,slot_id)
	if paused or ended or phase == "last_directive" or map_id.is_empty():
		return
	if action in ["cancel","confirm"]:
		if slot_id != "" or not pending_sale:
			return
		var target := pending_sale
		cancel_sale()
		if action == "cancel":
			message = "Снос отменён"
		elif wave.index < wave.limit and towers.get(selected) == target:
			money += target.refund()
			towers.erase(selected)
			target.free()
			message = "Позиция освобождена"
		return
	if not action in ["repair","demolish"] or not active_build_slots.has(slot_id):
		return
	selected = slot_id
	var t: Tower = towers.get(selected)
	if not t:
		message = "Позиция пуста"
	elif action == "demolish":
		if wave.index == wave.limit:
			message = "В финале снос закрыт"
		elif not pending_sale:
			pending_sale = t
			sale_time = 5.0
			message = "Подтвердите снос"
	else:
		cancel_sale()
		var cost := 0 if wave.index == wave.limit else t.repair_price()
		if t.integrity == t.capacity():
			message = "Ремонт не требуется"
		elif t.repair_wait > 0.000001:
			message = "Ремонт ещё не готов"
		elif money < cost:
			message = "Не хватает кредитов"
		else:
			money -= cost
			t.integrity = t.capacity()
			t.repair_wait = 12.0 if wave.index == wave.limit else 0.0
			t.queue_redraw()
			message = "Позиция восстановлена"

func update_detection() -> void:
	for e: Enemy in units:
		if e.marked > 0 and (not is_instance_valid(e.mark_source) or e.mark_source.integrity == 0):
			e.marked = 0
		if e.kind != "C":
			continue
		e.detected = false
		for t: Tower in towers.values():
			if t.kind == "radar_tower" and t.integrity > 0 and t.position.distance_to(e.position) <= t.radius:
				e.detected = true
				break

# A literal spoken/UI branch name is meaningful only on the placed tower.
# Resolve against its actual two paths, never across other tower kinds.
func choose_named_branch(slot_id: String, branch_name: String) -> bool:
	if map_id.is_empty() or pending_sale:
		message = "Специализация недоступна"
		return false
	slot_id = resolve_slot(map_id,slot_id)
	var tower: Tower = towers.get(slot_id)
	if not tower:
		message = "Позиция пуста · выберите башню"
		return false
	var normalized := branch_name.strip_edges().to_lower().replace("ё","е")
	var matches: Array[String] = []
	for path: String in Tower.PATHS[tower.kind]:
		var visible := tower.branch_name(path).to_lower().replace("ё","е")
		if visible == normalized:
			matches.append(path)
	if matches.size() != 1:
		message = "%s: доступны «%s» или «%s»" % [slot_label(slot_id),tower.branch_name("power"),tower.branch_name("speed")]
		return false
	return choose_branch(slot_id,matches[0])

func choose_branch(slot_id: String, branch_id: String) -> bool:
	slot_id = resolve_slot(map_id,slot_id)
	var t: Tower = towers.get(slot_id)
	if paused or ended or wave.index >= wave.limit or not t or t.integrity == 0:
		message = "Специализация недоступна"
		return false
	if not t.branch_choices_available() or branch_id not in ["power","speed"]:
		message = "Выбор одного пути доступен на уровне 1"
		return false
	var cost := t.price()
	if money < cost:
		message = "Не хватает кредитов"
		return false
	if not t.specialize(branch_id):
		return false
	money -= cost
	update_detection()
	message = "%s · %s — уровень %d" % [slot_label(slot_id),t.branch_name(),t.profile.level]
	command_executed.emit({"action":"upgrade","target":slot_id,"tower_type":"","ability_name":""})
	queue_redraw()
	return true

func send_unit(code: String) -> bool:
	if not duel_enabled or rival == null or paused or ended or not wave.active or wave.index >= wave.limit:
		message = "Отправка недоступна"
		return false
	if not Enemy.DATA.has(code) or not rival.COST.has(code):
		return false
	var cost: int = rival.COST[code]
	if money < cost:
		message = "Не хватает кредитов"
		return false
	money -= cost
	rival.receive(code)
	message = "Отряд отправлен · " + String(rival.NAMES.get(code,code))
	return true
