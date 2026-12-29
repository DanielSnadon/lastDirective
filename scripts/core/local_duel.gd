extends RefCounted
## Competitive two-player arcade mode. P1 is the existing Main/Battle;
## P2 is a separate real Battle, not an AI/approximate rival simulation.
## Both share only a deterministic round barrier and map/difficulty choice.
const Battle := preload("battle.gd")
const Diorama := preload("diorama.gd")
const Controls := preload("coop_session.gd")
const P1_RECT := Rect2(9,115,625,351.5625)
const P2_RECT := Rect2(644,115,625,351.5625)
const WORLD := Vector2(1280,720)
const P1_COLOR := Color("f5cd79")
const P2_COLOR := Color("86e1de")
const TEXT := Color("ecf2e7")
const DIM := Color("abc6bd")

class SecondBoard extends "battle.gd":
	var in_menu := false
	func _ready() -> void:
		add_child(ground)
		add_child(air)
	func clear_preview() -> void:
		pass

var active := false
var p2: SecondBoard
var renderer: SubViewport
var inputs := Controls.new()
var ready: Array = [false,false]
var plan_epoch := 0
var result := ""
var round_open := false

func begin(game: Node) -> void:
	stop()
	active = true
	p2 = SecondBoard.new()
	p2.name = "HumanPlayer2"
	p2.competitive_mode = true
	game.add_child(p2)
	p2.hide()
	p2.reset(game.map_id,game.active_difficulty_id)
	inputs.begin(p2)
	p2.selected = inputs.slot
	renderer = Diorama.new()
	renderer.name = "Player2Diorama"
	game.add_child(renderer)
	renderer.change_map(game.map_id)
	resize(game.scale.x)
	clear_ready()

func stop() -> void:
	active = false
	if is_instance_valid(p2):
		p2.free()
	p2 = null
	if is_instance_valid(renderer):
		renderer.free()
	renderer = null
	inputs.stop()
	result = ""
	round_open = false
	clear_ready()

func resize(scale_factor: float) -> void:
	if is_instance_valid(renderer):
		renderer.resize_render(scale_factor * P2_RECT.size.x / WORLD.x)

func clear_ready() -> void:
	ready = [false,false]
	plan_epoch += 1

func invalidate_plan(player: int) -> void:
	# Economy is independent. A purchase only revokes the acting player's
	# readiness, never the other participant's committed plan.
	if active and not round_open and result.is_empty() and player in [1,2]:
		ready[player-1] = false
		plan_epoch += 1

func can_act(game: Node) -> bool:
	return active and is_instance_valid(p2) and result.is_empty() and not game.in_menu and not game.paused and not p2.paused and not p2.ended

func can_ready(game: Node) -> bool:
	return can_act(game) and not game.ended and not game.wave.active and not p2.wave.active and not round_open and not game.pending_sale and not p2.pending_sale and game.wave.index < game.wave.limit and p2.wave.index == game.wave.index and not game.coop_lan.host_waiting()

func set_ready(game: Node, player: int, value: bool, epoch := -1) -> bool:
	if not can_ready(game) or player not in [1,2] or (epoch >= 0 and epoch != plan_epoch):
		return false
	ready[player-1] = value
	if ready[0] and ready[1]:
		game._start_local_duel_wave()
	return true

func both_ready() -> bool:
	return ready[0] and ready[1]

func mark_started() -> void:
	round_open = true
	clear_ready()

func apply_remote(game: Node, command: Dictionary) -> Dictionary:
	if not can_act(game):
		return {"accepted":false,"message":"Сейчас недоступно"}
	var answer := inputs.apply_remote(p2,command)
	if answer.accepted and command.get("action_key","") != "select":
		invalidate_plan(2)
	p2.selected = inputs.slot
	return answer

func handle_input(game: Node, event: InputEvent) -> bool:
	if not active:
		return false
	var operation := ""
	if event is InputEventJoypadMotion:
		return true
	elif event is InputEventJoypadButton:
		if inputs.controller_device < 0 and event.pressed:
			inputs.controller_device = event.device
		if event.device != inputs.controller_device or not event.pressed:
			return true
		operation = str(Controls.PAD_CONTROLS.get(event.button_index,""))
		if operation.is_empty():
			return true
	elif event is InputEventKey:
		var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		operation = str(Controls.KEY_CONTROLS.get(code,""))
		if operation.is_empty() or game.entry_has_focus():
			return false
		if not event.pressed or event.echo:
			return true
	else:
		return false
	# Once a phone owns P2, keyboard/gamepad P2 commands cannot interfere.
	if game.coop_lan.is_network_host() or not can_act(game):
		return true
	match operation:
		"slot_prev": inputs.move_slot(p2,-1)
		"slot_next": inputs.move_slot(p2,1)
		"action_prev": inputs.cycle_action(p2,-1)
		"action_next": inputs.cycle_action(p2,1)
		"apply":
			if inputs.apply(p2).accepted:
				invalidate_plan(2)
		"ready": set_ready(game,2,not ready[1])
	p2.selected = inputs.slot
	return true

func tick_after_p1(game: Node, dt: float) -> void:
	# Called after P1's tick for the same fixed delta. Do not evaluate a
	# loss before stepping P2: two breaches on one frame can be a draw.
	if not active or not is_instance_valid(p2) or not result.is_empty():
		return
	p2.paused = game.paused
	p2.tick(dt)
	if game.hp <= 0 or p2.hp <= 0:
		if game.hp <= 0 and p2.hp <= 0:
			finish(game,"НИЧЬЯ")
		elif game.hp <= 0:
			finish(game,"ПОБЕДИЛ P2")
		else:
			finish(game,"ПОБЕДИЛ P1")
		return
	if game.ended and p2.ended:
		# Both cleared the same final formation. HP is primary score; use
		# unspent earned credits as tie-breaker, then declare a true draw.
		if not is_equal_approx(game.hp,p2.hp):
			finish(game,"ПОБЕДИЛ P1" if game.hp > p2.hp else "ПОБЕДИЛ P2")
		elif game.money != p2.money:
			finish(game,"ПОБЕДИЛ P1" if game.money > p2.money else "ПОБЕДИЛ P2")
		else:
			finish(game,"НИЧЬЯ")
		return
	if round_open and not game.wave.active and not p2.wave.active and not game.ended and not p2.ended:
		round_open = false
		clear_ready()
		game.wave_cleared.emit(game.wave.index)
		game.wave_briefing.emit(game.wave.index+1)

func finish(game: Node, title: String) -> void:
	if not result.is_empty():
		return
	result = title
	round_open = false
	clear_ready()
	game.finish(title != "ПОБЕДИЛ P2")
	p2.finish(title != "ПОБЕДИЛ P1")
	game.outcome = title
	game.message = title
	p2.message = title
	game.battle_ended.emit()

func update_visuals(game: Node, dt: float) -> void:
	if not active or not is_instance_valid(renderer) or not is_instance_valid(p2):
		return
	renderer.effects_enabled = game.motion_effects_active()
	renderer.update_figures(p2.towers,p2.units,0.0 if p2.paused or p2.ended else dt,p2.animation_time)

func make_snapshot(game: Node) -> Dictionary:
	if not active or not is_instance_valid(p2):
		return {}
	var snapshot := inputs.make_snapshot(p2)
	if snapshot.is_empty():
		return {}
	snapshot.mode = "duel"
	snapshot.map_name = game.MAPS.get(p2.map_id,p2.map_id)
	snapshot.plan_epoch = plan_epoch
	snapshot.can_act = can_act(game)
	snapshot.ready_allowed = can_ready(game)
	snapshot.paused = game.paused
	snapshot.ended = not result.is_empty() or p2.ended
	snapshot.result = result
	snapshot.p1 = {"slot":game.selected,"ready":ready[0]}
	snapshot.p2.ready = ready[1]
	snapshot.opponent = {"base_hp":game.hp,"money":game.money,"wave":game.wave.index,"wave_active":game.wave.active,
		"ended":game.ended,"slot":game.selected,"ready":ready[0]}
	snapshot.cells = []
	for cell: String in p2.active_target_slots:
		snapshot.cells.append({"id":cell,"build":p2.active_build_slots.has(cell),"reason":p2.block_reason(p2.map_id,cell)})
	snapshot.actions = []
	for action: String in inputs.options_for(p2):
		snapshot.actions.append({"id":action,"label":inputs.action_caption_for(p2,action)})
	return snapshot

func screen_to_p1(game: Node, point: Vector2) -> Vector2:
	if not P1_RECT.has_point(point):
		return Vector2(-1,-1)
	return game.diorama.logical_point((point-P1_RECT.position)*WORLD/P1_RECT.size)

func p1_point(game: Node, logical: Vector2) -> Vector2:
	return P1_RECT.position + game.diorama.screen_point(logical)*P1_RECT.size/WORLD

func _point(view: SubViewport, rect: Rect2, logical: Vector2) -> Vector2:
	return rect.position + view.screen_point(logical)*rect.size/WORLD

func _text(c: CanvasItem, at: Vector2, value: String, size: int, tint: Color, width := -1) -> void:
	c.draw_string(ThemeDB.fallback_font,at,value,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,size,tint)

func _draw_side(c: CanvasItem, view: SubViewport, board: Node, rect: Rect2, cursor: String, tint: Color, heading: String) -> void:
	c.draw_rect(Rect2(rect.position-Vector2(3,57),Vector2(rect.size.x+6,rect.size.y+60)),Color("243d3c"))
	c.draw_rect(Rect2(rect.position-Vector2(3,57),Vector2(rect.size.x+6,rect.size.y+60)),tint,false,2)
	_text(c,rect.position+Vector2(10,-31),heading,23,tint)
	_text(c,rect.position+Vector2(10,-10),"Штаб %d/15  ·  %d кр.  ·  Волна %d/%d" % [ceili(board.hp),board.money,board.wave.index,board.wave.limit],18,TEXT)
	c.draw_texture_rect(view.get_texture(),rect,false)
	# Sparse cell centres only; no crowded labels on every grid cell.
	for cell: String in board.active_build_slots:
		var point := _point(view,rect,board.active_build_slots[cell])
		c.draw_circle(point,1.8,Color(tint,.48),true,-1,true)
	for t: Node in board.towers.values():
		var p := _point(view,rect,t.position)
		c.draw_arc(p,8.0,0,TAU,20,tint,1.3,true)
		var bar := Rect2(p+Vector2(-12,10),Vector2(24,3))
		c.draw_rect(bar,Color("233436"))
		c.draw_rect(Rect2(bar.position,Vector2(bar.size.x*float(t.integrity)/t.capacity(),3)),tint)
	for e: Node in board.units:
		if e.health_fraction() >= 1:
			continue
		var p := _point(view,rect,e.position)
		var bar := Rect2(p-Vector2(9,17),Vector2(18,3))
		c.draw_rect(bar,Color("2d3031"))
		c.draw_rect(Rect2(bar.position,Vector2(bar.size.x*clampf(e.health_fraction(),0,1),3)),Color("e8ae7b"))
	if board.active_target_slots.has(cursor):
		var p := _point(view,rect,board.active_target_slots[cursor])
		c.draw_arc(p,12,0,TAU,32,tint,2.4,true)
		var badge := Rect2(p-Vector2(19,30),Vector2(38,18))
		c.draw_rect(badge,Color("102d36ee"))
		_text(c,badge.position+Vector2(0,14),cursor.to_upper(),13,tint,38)
	# Upright coordinate labels on both projections.
	for col: int in Battle.GRID_COLUMNS:
		var p := _point(view,rect,Vector2((col+.5)*Battle.GRID_SIZE.x,0))
		_text(c,p+Vector2(-5,-4),String.chr(65+col),11,DIM,10)
	for row: int in Battle.GRID_ROWS:
		var p := _point(view,rect,Vector2(0,(row+.5)*Battle.GRID_SIZE.y))
		_text(c,p+Vector2(-12,4),str(row+1),11,DIM,12)

func draw(game: Node) -> void:
	if not active or not is_instance_valid(renderer):
		return
	_draw_side(game,game.diorama,game,P1_RECT,game.selected,P1_COLOR,"P1 · ВАША КАРТА")
	_draw_side(game,renderer,p2,P2_RECT,inputs.slot,P2_COLOR,"P2 · КАРТА СОПЕРНИКА")
	var title := result if not result.is_empty() else ("ПАУЗА" if game.paused else ("ВОЛНА ИДЁТ" if round_open else "ПОДГОТОВКА · ОДИНАКОВЫЕ ВОЛНЫ"))
	_text(game,Vector2(5,28),title,25,TEXT,1265)
	_text(game,Vector2(15,495),"P1 · %s · %s" % ["готов" if ready[0] else "ожидает",game.slot_label(game.selected)],19,P1_COLOR)
	_text(game,Vector2(650,495),"P2 · %s · %s" % ["готов" if ready[1] else "ожидает",p2.slot_label(inputs.slot)],19,P2_COLOR)
	var left_note: String = game.message
	var right_note: String = inputs.last_result if not inputs.last_result.is_empty() else p2.message
	_text(game,Vector2(15,520),game.fit_ui_text(left_note,600,15),15,TEXT)
	_text(game,Vector2(650,520),game.fit_ui_text(right_note,600,15),15,TEXT)
	_text(game,Vector2(15,553),"P1: мышь / F2 / голос F3 · волна по готовности",16,DIM)
	_text(game,Vector2(650,550),game.fit_ui_text(inputs.action_caption(p2),610,17),17,P2_COLOR)
	if game.coop_lan.is_network_host():
		_text(game,Vector2(650,576),game.fit_ui_text(game.coop_lan.host_status(),610,17),17,P2_COLOR)
	else:
		_text(game,Vector2(650,576),"J/L · клетка | I/K · действие | U · выполнить | O · готов",16,DIM)
	_text(game,Vector2(15,620),"Победа: соперник потерял штаб. При финальной ничьей — очки штаба, потом кредиты.",17,TEXT)
	_text(game,Vector2(15,598),"Снос и смена приоритета одинаково отключены для обоих.",15,DIM)
	if not round_open and result.is_empty():
		var upcoming: int = mini(game.wave.index+1,game.wave.limit)
		# Both sides have the same schedule: show one authoritative upcoming
		# formation plus first-appearance portraits. Leave the radio card's
		# reserved right-hand rectangle (starts at x878) entirely clear.
		var preview: Variant = game.get("enemy_wave_preview")
		if preview:
			preview.draw(game,game.wave,Rect2(15,634,850,82),"Следующая волна %d · оба игрока" % upcoming)
		else:
			_text(game,Vector2(15,647),game.fit_ui_text("Следующая волна %d: %s" % [upcoming,game.wave.briefing(upcoming)],850,15),15,DIM)
	if not result.is_empty():
		_text(game,Vector2(15,680),"P1: %d HP / %d кр.   •   P2: %d HP / %d кр." % [ceili(game.hp),game.money,ceili(p2.hp),p2.money],20,TEXT,1248)
