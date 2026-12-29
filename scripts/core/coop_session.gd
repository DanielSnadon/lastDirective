extends RefCounted
## Local two-player defense. The Main/Battle instance owns all money, towers,
## waves and damage. Player 2 keeps only its own cursor and explicit intent.
## Both players call the same synchronous authoritative Battle methods;
## neither player maintains a separate balance or optimistic copy.
const P2_COLOR := Color("78dfdf")
const KEY_CONTROLS := {KEY_J:"slot_prev",KEY_L:"slot_next",KEY_I:"action_prev",KEY_K:"action_next",KEY_U:"apply",KEY_O:"ready"}
const PAD_CONTROLS := {JOY_BUTTON_DPAD_LEFT:"slot_prev",JOY_BUTTON_DPAD_RIGHT:"slot_next",JOY_BUTTON_DPAD_UP:"action_prev",JOY_BUTTON_DPAD_DOWN:"action_next",JOY_BUTTON_A:"apply",JOY_BUTTON_Y:"ready"}
var active := false
var slot_ids: Array[String] = []
var slot := ""
var action_key := ""
var ready := [false,false]
var plan_epoch := 0 # every changed/reset plan invalidates stale confirmations
var last_result := ""
var controller_device := -1

func begin(game: Node) -> void:
	active = true
	clear_ready()
	last_result = ""
	slot_ids.clear()
	for id: String in game.landmark_cells(game.map_id):
		slot_ids.append(id)
	for id: String in game.target_slots(game.map_id):
		if id not in slot_ids:
			slot_ids.append(id)
	slot = slot_ids[1] if slot_ids.size() > 1 else slot_ids[0]
	action_key = options_for(game)[0]
	var connected := Input.get_connected_joypads()
	controller_device = int(connected[0]) if not connected.is_empty() else -1

func stop() -> void:
	active = false
	slot_ids.clear()
	slot = ""
	action_key = ""
	clear_ready()
	last_result = ""
	controller_device = -1

func clear_ready() -> void:
	ready = [false,false]
	plan_epoch += 1

func ready_count() -> int:
	return int(ready[0])+int(ready[1])

func both_ready() -> bool:
	return ready_count() == 2

func can_act(game: Node) -> bool:
	return active and not game.in_menu and not game.paused and not game.ended and not game.show_help and game.phase != "last_directive"

func set_ready(game: Node, player: int, value: bool, epoch := -1) -> bool:
	if not can_act(game) or game.wave.active or game.wave.index >= game.wave.limit or game.pending_sale or player not in [1,2]:
		return false
	if epoch >= 0 and epoch != plan_epoch:
		return false
	ready[player-1] = value
	return true

func toggle_ready(game: Node, player: int) -> bool:
	if player not in [1,2]:
		return false
	return set_ready(game,player,not ready[player-1])

func invalidate_plan(game: Node) -> void:
	if active and not game.wave.active:
		clear_ready()

func move_slot(game: Node, direction: int) -> void:
	if slot_ids.is_empty():
		return
	slot = slot_ids[posmod(slot_ids.find(slot)+direction,slot_ids.size())]
	var options := options_for(game)
	action_key = options[0] if not options.is_empty() else ""
	last_result = ""

func options_for(game: Node) -> Array[String]:
	var result: Array[String] = []
	var tower: Variant = game.towers.get(slot)
	if not tower:
		if game.wave.index < game.wave.limit and game.build_slots(game.map_id).has(slot):
			for id: String in game.Tower.DATA:
				result.append("build:"+id)
	else:
		if game.wave.index < game.wave.limit:
			if tower.branch_choices_available():
				result.append_array(["branch:power","branch:speed"])
			elif tower.can_upgrade():
				result.append("upgrade")
		result.append("repair")
		if tower.profile.level >= 2:
			result.append("skill")
	for id: String in game.ABILITIES:
		result.append("ability:"+id)
	return result

func cycle_action(game: Node, direction: int) -> void:
	var options := options_for(game)
	if options.is_empty():
		return
	var current := options.find(action_key)
	action_key = options[0] if current < 0 else options[posmod(current+direction,options.size())]
	last_result = ""

func action_caption(game: Node) -> String:
	return action_caption_for(game,action_key)

func action_caption_for(game: Node, action: String) -> String:
	var type := action.get_slice(":",0)
	var key := action.get_slice(":",1)
	var tower: Variant = game.towers.get(slot)
	match type:
		"build":
			if not game.Tower.DATA.has(key):
				return "Выберите действие"
			return "%s · %d кр." % [game.NAMES[key],game.Tower.DATA[key][0]]+(" · занято" if tower else "")
		"upgrade":
			return "Усилить · %d кр." % tower.price() if tower else "Усилить · нет башни"
		"branch":
			return "%s · %d кр." % [tower.branch_name(key),tower.price()] if tower else "Ветвь · нет башни"
		"repair":
			return "Ремонт · %d кр." % (0 if game.wave.index == game.wave.limit else tower.repair_price()) if tower else "Ремонт · нет башни"
		"skill":
			return "%s · навык" % tower.skill_data()[0] if tower and tower.profile.level >= 2 else "Навык недоступен"
		"ability":
			return str(game.NAMES.get(key,"Поддержка"))
	return "Выберите действие"

func valid_intent(game: Node, intent: String) -> bool:
	if intent in ["select","upgrade","repair","skill"]:
		return true
	var fields := intent.split(":")
	if fields.size() != 2:
		return false
	match fields[0]:
		"build": return game.Tower.DATA.has(fields[1])
		"branch": return fields[1] in ["power","speed"]
		"ability": return game.ABILITIES.has(fields[1])
	return false

func apply_remote(game: Node, command: Dictionary) -> Dictionary:
	# Network transport admits only the assigned peer, but the game still
	# independently validates the exact action and position.
	if command.size() != 2 or typeof(command.get("slot")) != TYPE_STRING or typeof(command.get("action_key")) != TYPE_STRING:
		return {"accepted":false,"message":"Неверный формат команды"}
	var target: String = command.slot
	var intent: String = command.action_key
	if not can_act(game) or not slot_ids.has(target) or not valid_intent(game,intent):
		return {"accepted":false,"message":"Команда сейчас недоступна"}
	slot = target
	if intent == "select":
		var options := options_for(game)
		action_key = options[0] if not options.is_empty() else ""
		last_result = ""
		return {"accepted":true,"message":"Выбрана позиция"}
	action_key = intent
	return apply(game)

func apply(game: Node) -> Dictionary:
	if not can_act(game) or not slot_ids.has(slot) or not valid_intent(game,action_key):
		return {"accepted":false,"message":"Команда сейчас недоступна"}
	# A sale is a two-step P1 transaction; P2 must not cancel that pending
	# confirmation by changing global Battle.selected or requesting repairs.
	if game.pending_sale:
		last_result = "P1 подтверждает снос"
		return {"accepted":false,"message":last_result}
	var previous: String = game.selected
	var type := action_key.get_slice(":",0)
	var key := action_key.get_slice(":",1)
	var old_tower: Variant = game.towers.get(slot)
	var old_integrity: int = old_tower.integrity if old_tower else -1
	var old_level: int = old_tower.profile.level if old_tower else -1
	var old_recharge: float = old_tower.recharge if old_tower else -1.0
	var old_timer: float = float(game.timers.get(key,-1.0))
	var accepted := false
	match type:
		"build","upgrade","ability":
			# Preserve the explicitly selected action even when P1 has built
			# on P2's cursor since selection: authoritative validation rejects
			# that stale build instead of silently turning it into an upgrade.
			game.order({"action":type,"target":slot,"tower_type":key if type == "build" else "","ability_name":key if type == "ability" else ""})
		"branch":
			accepted = game.choose_branch(slot,key)
		"repair":
			game.maintenance("repair",slot)
		"skill":
			game.activate_skill(slot,false)
		_:
			return {"accepted":false,"message":"Действие недоступно"}
	var tower: Variant = game.towers.get(slot)
	match type:
		"build": accepted = old_tower == null and tower != null
		"upgrade": accepted = tower != null and tower.profile.level > old_level
		"ability": accepted = float(game.timers.get(key,-1.0)) > old_timer
		"repair": accepted = tower != null and tower.integrity > old_integrity
		"skill": accepted = tower != null and tower.recharge > old_recharge
	last_result = game.message
	game.selected = previous
	game.clear_preview()
	return {"accepted":accepted,"message":last_result}

func handle_input(game: Node, event: InputEvent) -> bool:
	if not active:
		return false
	var operation := ""
	if event is InputEventJoypadMotion:
		return true # P2 uses deliberate D-pad presses; don't move P1 UI focus.
	elif event is InputEventJoypadButton:
		if controller_device < 0 and event.pressed:
			controller_device = event.device
		if event.device != controller_device or not event.pressed:
			return true
		operation = str(PAD_CONTROLS.get(event.button_index,""))
		if operation.is_empty():
			return true
	elif event is InputEventKey:
		var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		operation = str(KEY_CONTROLS.get(code,""))
		if operation.is_empty() or game.entry_has_focus():
			return false
		if not event.pressed or event.echo:
			return true # one operation per physical key press
	else:
		return false
	if not can_act(game):
		return true
	match operation:
		"slot_prev": move_slot(game,-1)
		"slot_next": move_slot(game,1)
		"action_prev": cycle_action(game,-1)
		"action_next": cycle_action(game,1)
		"apply": apply(game)
		"ready": game.coop_request_ready(2)
	return true

func draw_marker(canvas: CanvasItem, at: Vector2) -> void:
	canvas.draw_arc(at,43,0,TAU,48,P2_COLOR,3.0,true)
	var badge := Rect2(at+Vector2(-20,-51),Vector2(40,23))
	canvas.draw_rect(badge,Color("102d36ee"))
	canvas.draw_rect(badge,P2_COLOR,false,1)
	canvas.draw_string(ThemeDB.fallback_font,badge.position+Vector2(7,17),"P2",HORIZONTAL_ALIGNMENT_CENTER,26,14,P2_COLOR)

func make_snapshot(game: Node) -> Dictionary:
	if not active or game.map_id.is_empty() or not game.wave:
		return {}
	var tower_state: Array[Dictionary] = []
	for id: String in game.towers:
		var t: Variant = game.towers[id]
		tower_state.append({"slot":id,"kind":t.kind,"level":t.profile.level,
			"integrity":t.integrity,"capacity":t.capacity(),"branch":t.branch,"recharge":t.recharge})
	var enemy_state: Array[Dictionary] = []
	for e: Node in game.units:
		enemy_state.append({"kind":e.kind,"x":e.position.x,"y":e.position.y,"hp":e.hp,
			"max_hp":e.max_hp,"shield":e.shield,"route_index":int(e.route_index) if "route_index" in e else 0})
	return {"map_id":game.map_id,"base_hp":game.hp,"money":game.money,
		"wave":game.wave.index,"wave_limit":game.wave.limit,"wave_active":game.wave.active,
		"paused":game.paused,"ended":game.ended,"phase":game.phase,"plan_epoch":plan_epoch,
		"ready_allowed":can_act(game) and not game.wave.active and game.wave.index < game.wave.limit and not game.pending_sale,
		"p1":{"slot":game.selected,"ready":ready[0]},
		"p2":{"slot":slot,"ready":ready[1],"action_key":action_key,"last_result":last_result},
		"towers":tower_state,"enemies":enemy_state,"cooldowns":game.timers.duplicate(true),
		"message":game.message}
