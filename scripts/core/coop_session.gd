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
var last_result := ""
var controller_device := -1

func begin(game: Node) -> void:
	active = true
	ready = [false,false]
	last_result = ""
	slot_ids.clear()
	for id: String in game.target_slots(game.map_id):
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

func ready_count() -> int:
	return int(ready[0])+int(ready[1])

func both_ready() -> bool:
	return ready_count() == 2

func can_act(game: Node) -> bool:
	return active and not game.in_menu and not game.paused and not game.ended and not game.show_help and game.phase != "last_directive"

func toggle_ready(game: Node, player: int) -> bool:
	if not can_act(game) or game.wave.active or game.wave.index >= game.wave.limit or game.pending_sale or player not in [1,2]:
		return false
	ready[player-1] = not ready[player-1]
	return true

func invalidate_plan(game: Node) -> void:
	if active and not game.wave.active and ready_count() > 0:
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
	var type := action_key.get_slice(":",0)
	var key := action_key.get_slice(":",1)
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

func apply(game: Node) -> void:
	if not can_act(game) or not slot_ids.has(slot):
		return
	# A sale is a two-step P1 transaction; P2 must not cancel that pending
	# confirmation by changing global Battle.selected or requesting repairs.
	if game.pending_sale:
		last_result = "P1 подтверждает снос"
		return
	var previous: String = game.selected
	var type := action_key.get_slice(":",0)
	var key := action_key.get_slice(":",1)
	var before: int = game.money
	var old_tower: Variant = game.towers.get(slot)
	var old_integrity: int = old_tower.integrity if old_tower else -1
	match type:
		"build","upgrade","ability":
			# Preserve the explicitly selected action even when P1 has built
			# on P2's cursor since selection: authoritative validation rejects
			# that stale build instead of silently turning it into an upgrade.
			game.order({"action":type,"target":slot,"tower_type":key if type == "build" else "","ability_name":key if type == "ability" else ""})
		"branch":
			game.choose_branch(slot,key)
		"repair":
			game.maintenance("repair",slot)
		"skill":
			game.activate_skill(slot,false)
		_:
			return
	var tower: Variant = game.towers.get(slot)
	if before != game.money or (tower and tower.integrity != old_integrity):
		invalidate_plan(game)
	last_result = game.message
	game.selected = previous
	game.clear_preview()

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
