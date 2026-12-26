extends Node2D

const Enemy := preload("enemy.gd")
const DATA := {
	"mg_nest":[80,12,0.25,185], "mortar":[130,65,2.4,300],
	"aa_gun":[100,24,0.4,250], "at_gun":[150,110,1.8,240],
	"radar_tower":[90,0,0,270]
}
enum State { IDLE, ACQUIRE_TARGET, ATTACK, COOLDOWN }
enum Mode { FIRST, STRONGEST, CLOSEST }

class Profile extends Resource:
	var level: int
	var power: float
	func _init(rank: int) -> void:
		level = rank
		power = [1.0,1.35,1.8,2.4][rank]

var profile := Profile.new(0)
var kind: String
var state := State.IDLE
var mode := Mode.FIRST
var cooldown := 0.0
var radius: float
var aim := Vector2.UP * 30
var modeled := false
var accent := 0.22
var muzzle := Vector2.ZERO
var flash := 0.0

func _init(id: String) -> void:
	kind = id
	radius = DATA[id][3]

func price() -> int:
	return ceili(DATA[kind][0] * [0.5,0.75,1.0,0.0][profile.level])

func upgrade() -> void:
	profile = Profile.new(profile.level + 1)
	accent = 0.22
	queue_redraw()

func priority(e: Enemy) -> int:
	if kind == "at_gun":
		return "IBT".find(e.kind)
	return int(e.air)

func better(e: Enemy, old: Enemy) -> bool:
	if not old or priority(e) != priority(old):
		return not old or priority(e) > priority(old)
	if mode == Mode.STRONGEST and e.hp != old.hp:
		return e.hp > old.hp
	if mode == Mode.CLOSEST:
		return position.distance_squared_to(e.position) < position.distance_squared_to(old.position)
	return e.progress > old.progress

func tick(dt: float, units: Array[Enemy], towers: Array, rate: float) -> void:
	if accent > 0:
		accent -= dt
		queue_redraw()
	if kind == "radar_tower":
		return
	if flash > 0:
		flash -= dt
		queue_redraw()
	if state == State.COOLDOWN:
		cooldown -= dt * rate
		if cooldown > 0.000001:
			return
		state = State.IDLE
	if units.is_empty():
		cooldown = 0.0
		return
	state = State.ACQUIRE_TARGET
	var target: Enemy
	for e: Enemy in units:
		if e.hp <= 0 or (e.air and kind != "aa_gun"):
			continue
		if position.distance_to(e.position) <= radius and better(e, target):
			target = e
	if not target:
		cooldown = 0.0
		state = State.IDLE
		return
	state = State.ATTACK
	var radar := 1.0
	for ally: Node2D in towers:
		if ally.kind == "radar_tower" and position.distance_to(ally.position) <= ally.radius:
			radar = maxf(radar, 1.2 + ally.profile.level * 0.1)
	aim = target.position - position
	flash = 0.09
	queue_redraw()
	for e: Enemy in units:
		if e != target and (kind != "mortar" or e.air or e.position.distance_to(target.position) > 90):
			continue
		var factor := 0.5 if kind == "aa_gun" and not e.air else 1.0
		var armor := 0 if kind == "at_gun" else e.armor
		e.hp -= maxi(1, roundi(DATA[kind][1] * factor * profile.power * radar - armor))
	cooldown += DATA[kind][2]
	state = State.COOLDOWN

func _draw() -> void:
	var ink := Color("243937")
	var gold := Color("ffc458")
	if flash > 0:
		var origin := muzzle if muzzle != Vector2.ZERO else aim.normalized()*minf(aim.length(),32)
		draw_line(origin, aim, gold, 2)
		draw_circle(origin,flash*95,Color("fff1a7"))
		if kind == "mortar":
			draw_arc(aim,90,0,TAU,48,gold,3)
	if accent > 0:
		draw_arc(Vector2.ZERO,32-accent*28,0,TAU,32,Color.WHITE,3)
	var axis := aim.normalized()
	if modeled:
		return
	draw_circle(Vector2.ZERO,21,ink)
	if kind == "radar_tower":
		for r: int in [7,13,19]:
			draw_arc(Vector2(0,8),r,PI,TAU,20,gold,2)
	elif kind == "aa_gun":
		for side: int in [-5,5]:
			var offset := axis.orthogonal() * side
			draw_line(offset,offset+axis*32,gold,4)
	else:
		draw_line(Vector2.ZERO,axis*(40 if kind == "at_gun" else 26),gold,{"mg_nest":4,"mortar":13,"at_gun":8}[kind])
	draw_circle(Vector2.ZERO,6,Color("d9d4b8"))
	for i: int in profile.level:
		draw_rect(Rect2(-11+i*8,13,6,4),gold)
