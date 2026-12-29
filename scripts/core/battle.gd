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
const ABILITIES := {"airstrike":[150,240,24],"artillery":[210,180,18],"emp_flare":[190,0,16]}
var map_id := ""
var ground := Path2D.new()
var air := Path2D.new()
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
		if value != selected:
			cancel_sale()
		selected = value
var message := ""
var mic := 0.0
var effect := 0.0
var impact := Vector2.ZERO
var blast := 0.0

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
	if duel_enabled and ResourceLoader.exists("res://scripts/core/rival.gd"):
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
	ground.curve = Curve2D.new()
	for point: Vector2 in ROUTES[id]:
		ground.curve.add_point(point)
	air.curve = ground.curve
	for slot: String in SLOTS[id]:
		marks[slot] = ground.curve.get_closest_point(SLOTS[id][slot])
	selected = SLOTS[id].keys()[0]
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
	if wave.index == wave.limit:
		enter_phase("victory" if won else "defeat")
		finale_ended.emit(won)
	battle_ended.emit()

func start_wave() -> void:
	if map_id.is_empty() or ended or paused or wave.active or wave.index >= wave.limit:
		return
	wave.start()
	if wave.index == wave.limit:
		cancel_sale()
	wave_started.emit(wave.index)
	if wave.index == wave.limit:
		finale_started.emit()
	spawn(0)

func add_enemy(code: String) -> void:
	var e := Enemy.new(code)
	e.configure_difficulty(difficulty_profile.enemy_hp,difficulty_profile.enemy_speed,difficulty_profile.reward)
	(air if e.air else ground).add_child(e)
	units.append(e)

func spawn(dt: float) -> void:
	var code := wave.spawn(dt)
	if code != "":
		add_enemy(code)
		if wave.index == wave.limit:
			spawned += 1
			match spawned:
				1: enter_phase("buildup")
				39: enter_phase("last_stand")
				76: enter_phase("last_directive")

func settle() -> void:
	for i: int in range(units.size()-1,-1,-1):
		var e := units[i]
		if e.hp <= 0:
			if wave.index < wave.limit:
				money += e.reward
			units.remove_at(i)
			e.free()
	if wave.index < wave.limit and wave.active and units.is_empty() and wave.pending.is_empty():
		wave.active = false
		money += int(difficulty_profile.wave_bonus)
		wave.preparation = float(difficulty_profile.preparation)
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
			if incoming in ["I","B","D","T"]:
				add_enemy(incoming)
		spawn(dt)
		update_detection()
	elif wave.index > 0:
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
	if not SLOTS[map_id].has(c.target):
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
	message = "%s · %s — %s" % [NAMES[selected],NAMES[key],reason if reason else "принято"]
	if reason.is_empty():
		command_executed.emit(c.duplicate())
		settle()
	queue_redraw()

func execute(c: Dictionary) -> String:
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
			tower.position = SLOTS[map_id][selected]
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

func activate_skill(slot_id: String, from_voice: bool) -> void:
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
		message = "%s · %s" % [NAMES[slot_id],t.skill_data()[0]]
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
	if not action in ["repair","demolish"] or not SLOTS[map_id].has(slot_id):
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

func choose_branch(slot_id: String, branch_id: String) -> bool:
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
	message = "%s · %s — уровень %d" % [NAMES[slot_id],t.branch_name(),t.profile.level]
	command_executed.emit({"action":"upgrade","target":slot_id,"tower_type":"","ability_name":""})
	queue_redraw()
	return true

func send_unit(code: String) -> bool:
	if not duel_enabled or rival == null or paused or ended or not wave.active or wave.index >= wave.limit:
		message = "Отправка недоступна"
		return false
	if code not in ["I","B","D","T"] or not rival.COST.has(code):
		return false
	var cost: int = rival.COST[code]
	if money < cost:
		message = "Не хватает кредитов"
		return false
	money -= cost
	rival.receive(code)
	message = "Отряд отправлен · " + code
	return true
