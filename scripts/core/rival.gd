extends RefCounted

const COST := {"I": 20, "B": 45, "D": 35, "T": 75}
# Health, travel time, breach damage, bounty.
const STATS := {
	"I": [60, 16.0, 1, 4], "B": [220, 13.0, 2, 9],
	"D": [90, 9.0, 1, 6], "T": [650, 26.0, 4, 18],
}
const ROAD := [Vector2(0, 0.2), Vector2(0.65, 0.2), Vector2(0.65, 0.5),
	Vector2(0.28, 0.5), Vector2(0.28, 0.83), Vector2(1, 0.83)]
const SITES := [Vector2(0.48, 0.36), Vector2(0.45, 0.67), Vector2(0.8, 0.66),
	Vector2(0.17, 0.35), Vector2(0.77, 0.31)]
const BUILD := 85
const RANGE_SQ := 0.29 * 0.29

class Squad:
	var code: String
	var health: int
	var distance := 0.0
	var position: Vector2
	var flash := 0.0

class Gun:
	var position: Vector2
	var cooldown := 0.0
	var impact: Vector2

var limit := 12
var hp := 15.0
var money := 130
var _path := Curve2D.new()
var _units: Array[Squad] = []
var _guns: Array[Gun] = []
var _wave := 0
var _remaining := 0
var _spawn := 0.0
var _send := 0.0
var _income := 0.0
var _build := 0.0


func _init() -> void:
	reset()


func reset(wave_limit := 12) -> void:
	limit = maxi(1,wave_limit)
	hp = 15.0
	money = 130
	_units.clear()
	_guns.clear()
	_path.clear_points()
	_path.bake_interval = 0.01
	for point: Vector2 in ROAD:
		_path.add_point(point)
	_wave = 0
	_remaining = 0
	_spawn = 0.0
	_send = 6.0
	_income = 0.0
	_build = 0.0


func receive(code: String) -> void:
	if not COST.has(code) or hp <= 0.0:
		return
	var unit := Squad.new()
	unit.code = code
	unit.health = STATS[code][0]
	unit.position = ROAD[0]
	_units.append(unit)


func tick(dt: float, wave: int) -> String:
	if dt <= 0.0 or wave < 1 or hp <= 0.0:
		return ""
	if wave != _wave:
		_wave = wave
		_remaining = 3 + wave
		_spawn = 0.0
	var sent := ""
	while dt > 0.0 and hp > 0.0:
		var step := minf(dt, 0.05)
		dt -= step
		_advance(step)
		if sent.is_empty() and hp > 0.0:
			sent = _decide()
	return sent


func _advance(dt: float) -> void:
	_send -= dt
	_build -= dt
	_income += dt
	if _income >= 1.0:
		_income -= 1.0
		money += 3
	_spawn -= dt
	if _remaining > 0 and _spawn <= 0.0:
		var code := "I"
		if _wave >= 6 and _remaining % 7 == 0:
			code = "T"
		elif _wave >= 3 and _remaining % 4 == 0:
			code = "D"
		elif _wave >= 2 and _remaining % 3 == 0:
			code = "B"
		receive(code)
		_remaining -= 1
		_spawn += 1.6
	var length := _path.get_baked_length()
	for i: int in range(_units.size() - 1, -1, -1):
		var unit := _units[i]
		var stats: Array = STATS[unit.code]
		unit.flash = maxf(0.0, unit.flash - dt)
		unit.distance += length * dt / float(stats[1])
		if unit.distance >= length:
			hp = maxf(0.0, hp - float(stats[2]))
			_units.remove_at(i)
		else:
			unit.position = _path.sample_baked(unit.distance)
	for gun: Gun in _guns:
		gun.cooldown -= dt
		if gun.cooldown <= 0.0:
			_fire(gun)


func _fire(gun: Gun) -> void:
	var target: Squad
	for unit: Squad in _units:
		if gun.position.distance_squared_to(unit.position) <= RANGE_SQ:
			if target == null or unit.distance > target.distance:
				target = unit
	if target == null:
		return
	gun.cooldown = 0.55
	gun.impact = target.position
	target.health -= 24
	target.flash = 0.14
	if target.health <= 0:
		money += int(STATS[target.code][3])
		_units.erase(target)


func _decide() -> String:
	var load_hp := 0
	var critical := false
	for unit: Squad in _units:
		load_hp += unit.health
		if unit.distance > _path.get_baked_length() * 0.65:
			critical = true
	var danger := critical or load_hp > 180 * _guns.size()
	var desired := mini(SITES.size(), 1 + floori(_wave / 3.0))
	if _guns.size() < SITES.size() and (danger or _guns.size() < desired):
		if money >= BUILD and _build <= 0.0:
			var gun := Gun.new()
			gun.position = SITES[_guns.size()]
			_guns.append(gun)
			money -= BUILD
			_build = 2.0
		return ""
	if _wave >= limit or _send > 0.0 or critical:
		return ""
	var code := "I"
	if _wave >= 6 and money >= COST.T:
		code = "T"
	elif _wave >= 3 and money >= COST.D and money < COST.B:
		code = "D"
	elif _wave >= 2 and money >= COST.B:
		code = "B"
	if money < COST[code]:
		return ""
	money -= int(COST[code])
	_send = 9.0
	return code


# Read-only game-state snapshot for the full opposing-map screen.
func snapshot() -> Dictionary:
	var units: Array[Dictionary] = []
	var buildings: Array[Dictionary] = []
	var length := _path.get_baked_length()
	for unit: Squad in _units:
		units.append({"code":unit.code,"health":unit.health,"position":unit.position,
			"progress":clampf(unit.distance / maxf(length,0.001),0,1)})
	for gun: Gun in _guns:
		buildings.append({"position":gun.position})
	return {"hp":hp,"money":money,"wave":_wave,"remaining":_remaining,
		"units":units,"buildings":buildings,"road":PackedVector2Array(ROAD)}

func draw(canvas: CanvasItem, rect: Rect2) -> void:
	var scale_px := minf(rect.size.x, rect.size.y)
	if scale_px <= 0.0:
		return
	var r := scale_px * 0.04
	var area := rect.grow(-2.0 * r)
	var points := PackedVector2Array()
	for point: Vector2 in ROAD:
		points.append(area.position + area.size * point)
	canvas.draw_rect(rect, Color("182c30"))
	canvas.draw_polyline(points, Color("857b63"), r * 1.6)
	var base := points[points.size() - 1]
	canvas.draw_rect(Rect2(base - Vector2.ONE * r * 1.5, Vector2.ONE * r * 3.0),
		Color("83e1ce") if hp > 0 else Color("94403b"))
	for gun: Gun in _guns:
		var pos := area.position + area.size * gun.position
		canvas.draw_rect(Rect2(pos - Vector2.ONE * r, Vector2.ONE * r * 2.0), Color("65c9f1"))
		if gun.cooldown > 0.41:
			var impact := area.position + area.size * gun.impact
			canvas.draw_line(pos, impact, Color("ffe587"), r * 0.45)
			canvas.draw_circle(impact, r * 1.4, Color("fff3bc"))
	for unit: Squad in _units:
		var radius := r * (1.2 if unit.code in ["B", "T"] else 0.8)
		canvas.draw_circle(area.position + area.size * unit.position, radius,
			Color.WHITE if unit.flash > 0 else Color("ff765c"))
