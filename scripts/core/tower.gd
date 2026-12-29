extends Node2D

const Enemy := preload("enemy.gd")
var branch: String = ""
const DATA := {
	"mg_nest":[80,12,0.25,185], "mortar":[130,65,2.4,300],
	"aa_gun":[100,24,0.4,250], "at_gun":[150,110,1.8,240],
	"radar_tower":[90,0,0,270],
	"tesla":[145,32,1.05,205], "sniper":[160,125,2.1,390]
}
# Fictional, game-only specializations. The two IDs remain compatible with
# the voice/menu contract; visible names and abilities are specific to each tower.
const PATHS := {
	"mg_nest":{
		"power":["Импульс","Сила +25%","Вспышка",28,"180% по трём ближайшим игровым целям"],
		"speed":["Шквал","Темп +25%","Шквал",24,"Двойной темп на 4 с"]},
	"mortar":{
		"power":["Метеор","Сила +25%","Метеорный круг",30,"Три игровых всплеска за 0,8 с"],
		"speed":["Иней","Темп +25%","Ледяное кольцо",27,"6 наземных целей замирают на 3 с"]},
	"aa_gun":{
		"power":["Призма","Сила +25%","Звёздный луч",25,"260% по самой стойкой воздушной цели"],
		"speed":["Рой","Темп +25%","Перехват",22,"Удар по пяти ближайшим воздушным целям"]},
	"at_gun":{
		"power":["Титан","Сила +25%","Титан",28,"180% по самой стойкой тяжёлой цели"],
		"speed":["Иней","Темп +25%","Холодный след",24,"3 тяжёлые цели замирают на 3,5 с"]},
	"radar_tower":{
		"power":["Маяк","Усиливает ауру","Подсветка",35,"+20% урона по отмеченным целям на 6 с"],
		"speed":["Купол","Охват +25%","Тёплый круг",30,"Восстановление 35 прочности союзным башням в круге"]},
	"tesla":{
		"power":["Молния","Сила +25%","Разряд",26,"До 6 целей · 150% каждой"],
		"speed":["Полюс","Темп +25%","Северное сияние",24,"4 цели замирают на 2,5 с"]},
	"sniper":{
		"power":["Фокус","Сила +25%","Точный выстрел",25,"300% по самой стойкой игровой цели"],
		"speed":["Эхо","Темп +25%","Тройное эхо",24,"По 110% трём ближайшим игровым целям"]}
}
# Retained base metadata for existing tools; active skills always use skill_data().
const SKILLS := {
	"tesla":["Разряд",26,"До 6 целей · 150% каждой"],
	"sniper":["Точный выстрел",25,"300% по сильнейшей цели"],
	"mg_nest":["Шквал",24,"Двойной темп на 4 с"],
	"mortar":["Заградительный огонь",30,"Три взрыва за 0,8 с"],
	"aa_gun":["Перехват",22,"Удар по пяти дронам"],
	"at_gun":["Пробитие",28,"180% урона по бронетехнике"],
	"radar_tower":["Подсветка",35,"+20% урона по целям на 6 с"]
}
const PATH_COLORS := {"power":Color("ffc458"),"speed":Color("60dfcb")}
var skill_visual := 0.0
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
		skill_visual = 0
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

func branch_name(id := "") -> String:
	var path := branch if id.is_empty() else id
	return PATHS[kind][path][0] if PATHS[kind].has(path) else "Без специализации"

func branch_hint(id: String) -> String:
	if not PATHS[kind].has(id):
		return ""
	var data: Array = PATHS[kind][id]
	return "%s · %s\nУр. 3: %s (%d с) — %s" % [data[0],data[1],data[2],data[3],data[4]]

func skill_data() -> Array:
	if PATHS[kind].has(branch):
		var data: Array = PATHS[kind][branch]
		return [data[2],data[3],data[4]]
	return ["Выберите путь",0,"Специализация открывается на уровне 1."]

func branch_choices_available() -> bool:
	return profile.level == 1 and branch.is_empty() and integrity > 0

func can_upgrade() -> bool:
	return profile.level < 3 and integrity > 0 and (profile.level == 0 or PATHS[kind].has(branch))

func specialize(id: String) -> bool:
	if not branch_choices_available() or not PATHS[kind].has(id):
		return false
	branch = id
	if kind == "radar_tower" and branch == "speed":
		radius = DATA[kind][3] * 1.25
	upgrade()
	return true

func upgrade() -> void:
	if not can_upgrade():
		return
	profile = Profile.new(profile.level + 1)
	integrity += 25
	accent = 0.22
	queue_redraw()

func clear_skill() -> void:
	burst = 0
	recharge = 0
	shells = 0
	delay = 0
	skill_visual = 0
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
	if not branch.is_empty():
		var tint: Color = PATH_COLORS[branch]
		draw_arc(Vector2.ZERO,28,PI*0.1,PI*0.9,24,tint,3)
		if profile.level == 3:
			draw_circle(Vector2(0,31),4,tint)
		if skill_visual > 0:
			var progress := 1.0-skill_visual/0.8
			draw_arc(Vector2.ZERO,34+32*progress,0,TAU,64,Color(tint,1.0-progress),4)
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

# Abilities operate only on arbitrary game-world health/state counters.
# A protected cooldown is consumed only when an ability actually finds targets.
func activate(units: Array[Enemy], allies: Array = []) -> bool:
	if integrity <= 0 or profile.level < 3 or recharge > 0 or not PATHS[kind].has(branch):
		return false
	if kind == "radar_tower" and branch == "speed":
		var repaired := false
		for ally: Node2D in allies:
			if not is_instance_valid(ally) or ally.integrity <= 0 or ally.integrity >= ally.capacity():
				continue
			if position.distance_to(ally.position) > radius:
				continue
			ally.integrity = mini(ally.capacity(),ally.integrity+35)
			ally.accent = 0.22
			ally.queue_redraw()
			repaired = true
		if not repaired:
			return false
		return begin_skill()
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
	begin_skill()
	candidates.sort_custom(func(a: Enemy,b: Enemy) -> bool:
		return position.distance_squared_to(a.position) < position.distance_squared_to(b.position))
	var target := candidates[0]
	match kind:
		"tesla":
			if branch == "power":
				for e: Enemy in candidates:
					if better(e,target):
						target = e
				special_hit(target,1.5)
				chain(units,target,6,1.5)
			else:
				freeze_first(candidates,4,2.5)
		"sniper":
			if branch == "power":
				for e: Enemy in candidates:
					if e.hp > target.hp:
						target = e
				special_hit(target,3.0)
			else:
				hit_first(candidates,3,1.1)
		"mg_nest":
			if branch == "power":
				hit_first(candidates,3,1.8)
			else:
				burst = 4
		"mortar":
			if branch == "power":
				for e: Enemy in candidates:
					if better(e,target):
						target = e
				impact = target.position
				shells = 2
				delay = 0.4
				explode(units)
			else:
				freeze_first(candidates,6,3.0)
		"aa_gun":
			if branch == "power":
				for e: Enemy in candidates:
					if e.hp > target.hp:
						target = e
				special_hit(target,2.6)
			else:
				hit_first(candidates,5,1.0)
		"at_gun":
			if branch == "power":
				for e: Enemy in candidates:
					if e.hp > target.hp:
						target = e
				special_hit(target,1.8)
			else:
				freeze_first(candidates,3,3.5)
		"radar_tower":
			for e: Enemy in candidates:
				e.marked = 6
				e.mark_source = self
	aim = target.position-position
	queue_redraw()
	return true

func begin_skill() -> bool:
	recharge = skill_data()[1]
	skill_visual = 0.8
	queue_redraw()
	return true

func hit_first(candidates: Array[Enemy], limit: int, factor: float) -> void:
	for i: int in mini(limit,candidates.size()):
		special_hit(candidates[i],factor)

func freeze_first(candidates: Array[Enemy], limit: int, duration: float) -> void:
	for i: int in mini(limit,candidates.size()):
		var e := candidates[i]
		e.frozen = maxf(e.frozen,duration)
		e.queue_redraw()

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
	if skill_visual > 0:
		skill_visual = maxf(0,skill_visual-dt)
		queue_redraw()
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
