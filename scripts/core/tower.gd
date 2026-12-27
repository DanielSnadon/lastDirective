extends Node2D

const Enemy := preload("enemy.gd")
var branch: String = ""
const DATA := {
	"mg_nest":[80,12,0.25,185], "mortar":[130,65,2.4,300],
	"aa_gun":[100,24,0.4,250], "at_gun":[150,110,1.8,240],
	"radar_tower":[90,0,0,270],
	"tesla":[145,32,1.05,205], "sniper":[160,125,2.1,390]
}
const SKILLS := {
	"tesla":["Разряд",26,"До 6 целей · 150% каждой"],
	"sniper":["Точный выстрел",25,"300% по сильнейшей цели"],
	"mg_nest":["Шквал",24,"Двойной темп на 4 с"],
	"mortar":["Заградительный огонь",30,"Три взрыва за 0,8 с"],
	"aa_gun":["Перехват",22,"Удар по пяти дронам"],
	"at_gun":["Пробитие",28,"180% урона по бронетехнике"],
	"radar_tower":["Подсветка",35,"+20% урона по целям на 6 с"]
}
var recharge := 0.0
var burst := 0.0
var shells := 0
var delay := 0.0
var impact := Vector2.ZERO

enum State { IDLE, ACQUIRE_TARGET, ATTACK, COOLDOWN }
enum Mode { FIRST, STRONGEST, CLOSEST }

class Profile extends Resource:
	var level: int
	var power: float
	func _init(rank: int) -> void:
		level = rank
		power = [1.0,1.35,1.8,2.4][rank]

var integrity := 100
var repair_wait := 0.0

func capacity() -> int:
	return 100 + 25 * profile.level

func repair_price() -> int:
	return ceili((capacity() - integrity) / 5.0)

func refund() -> int:
	return 0 if integrity == 0 else int(DATA[kind][0] * 0.5)

func damage(amount: int) -> void:
	integrity = maxi(0, integrity - amount)
	if integrity == 0:
		burst = 0
		shells = 0
		flash = 0
	queue_redraw()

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
	integrity += 25
	accent = 0.22
	queue_redraw()

func priority(e: Enemy) -> int:
	if kind == "at_gun":
		return "IBT".find(e.base_kind)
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
		cooldown -= dt * rate * (1.25 if branch == "speed" else 1.0)
		if cooldown > 0.000001:
			return
		state = State.IDLE
	if units.is_empty():
		cooldown = 0.0
		return
	state = State.ACQUIRE_TARGET
	var target: Enemy
	for e: Enemy in units:
		if e.hp <= 0 or (e.air and kind not in ["aa_gun","tesla","sniper"]):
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
		if ally.integrity > 0 and ally.kind == "radar_tower" and position.distance_to(ally.position) <= ally.radius:
			radar = maxf(radar, 1.2 + ally.profile.level * 0.1 + (0.15 if ally.branch == "power" else 0.0))
	aim = target.position - position
	flash = 0.09
	queue_redraw()
	for e: Enemy in units:
		if e != target and (kind != "mortar" or e.air or e.position.distance_to(target.position) > 90):
			continue
		var factor := 0.5 if kind == "aa_gun" and not e.air else 1.0
		var armor := 0 if kind == "at_gun" else e.armor
		deal(e,factor*radar,armor)
	if kind == "tesla":
		chain(units,target,3,radar*0.65)
	cooldown += DATA[kind][2]
	state = State.COOLDOWN

func _draw() -> void:
	if integrity == 0:
		draw_circle(Vector2.ZERO,25,Color("422e23"))
		for sign_x: int in [-1,1]:
			draw_line(Vector2(-11*sign_x,-11),Vector2(11*sign_x,11),Color("ff995e"),5)
		return
	if integrity < capacity():
		draw_rect(Rect2(-24,22,48,6),Color("182a27"))
		draw_rect(Rect2(-23,23,46.0*integrity/capacity(),4),Color("ffc468"))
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
		draw_line(Vector2.ZERO,axis*(40 if kind == "at_gun" else 26),gold,{"mg_nest":4,"mortar":13,"at_gun":8,"tesla":9,"sniper":3}[kind])
	draw_circle(Vector2.ZERO,6,Color("d9d4b8"))
	for i: int in profile.level:
		draw_rect(Rect2(-11+i*8,13,6,4),gold)

func activate(units: Array[Enemy]) -> bool:
	var candidates: Array[Enemy] = []
	for e: Enemy in units:
		if e.hp <= 0 or position.distance_to(e.position) > radius:
			continue
		if kind == "aa_gun" and not e.air:
			continue
		if kind in ["mg_nest","mortar"] and e.air:
			continue
		if kind == "at_gun" and e.base_kind not in ["T","B"]:
			continue
		candidates.append(e)
	if candidates.is_empty():
		return false
	recharge = SKILLS[kind][1]
	var target := candidates[0]
	match kind:
		"tesla":
			for e: Enemy in candidates:
				if better(e,target):
					target = e
			special_hit(target,1.5)
			chain(units,target,6,1.5)
		"sniper":
			for e: Enemy in candidates:
				if e.hp > target.hp:
					target = e
			special_hit(target,3.0)
		"mg_nest": burst = 4
		"mortar":
			for e: Enemy in candidates:
				if better(e,target):
					target = e
			impact = target.position
			shells = 2
			delay = 0.4
			explode(units)
		"aa_gun":
			candidates.sort_custom(func(a: Enemy,b: Enemy) -> bool:
				return position.distance_squared_to(a.position) < position.distance_squared_to(b.position))
			for i: int in mini(5,candidates.size()):
				special_hit(candidates[i],1.0)
		"at_gun":
			for e: Enemy in candidates:
				if e.hp > target.hp:
					target = e
			special_hit(target,1.8)
		"radar_tower":
			for e: Enemy in candidates:
				e.marked = 6
				e.mark_source = self
	return true

func special_hit(e: Enemy, factor: float) -> void:
	var armor := 0 if kind == "at_gun" else e.armor
	deal(e,factor,armor)

func deal(e: Enemy, factor: float, armor: int) -> void:
	var power := profile.power * (1.25 if branch == "power" else 1.0)
	e.hit(maxi(1,roundi(DATA[kind][1]*power*factor*(1.2 if e.marked > 0 else 1.0)-armor)))

func chain(units: Array[Enemy], first: Enemy, limit: int, factor: float) -> void:
	var visited: Array[Enemy] = [first]
	var current := first
	while visited.size() < limit:
		var nearest: Enemy
		var distance := 125.0
		for e: Enemy in units:
			if e.hp <= 0 or e in visited or position.distance_to(e.position) > radius:
				continue
			var d := current.position.distance_to(e.position)
			if d <= distance:
				distance = d
				nearest = e
		if not nearest:
			break
		visited.append(nearest)
		special_hit(nearest,factor)
		current = nearest

func explode(units: Array[Enemy]) -> void:
	aim = impact-position
	flash = 0.09
	queue_redraw()
	for e: Enemy in units:
		if not e.air and e.position.distance_to(impact) <= 90 and e.position.distance_to(position) <= radius:
			special_hit(e,0.5)

func advance_skill(dt: float, units: Array[Enemy]) -> void:
	recharge = maxf(0,recharge-dt)
	if recharge < 0.000001:
		recharge = 0
	burst = maxf(0,burst-dt)
	if shells > 0:
		delay -= dt
		while shells > 0 and delay <= 0.000001:
			explode(units)
			shells -= 1
			delay += 0.4
