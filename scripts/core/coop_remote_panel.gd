extends Window
## P2's LAN terminal is a read-only projection of the host's authoritative
## arcade game snapshot. It never advances the game or modifies shared funds.

signal closed

const Network := preload("coop_network.gd")
const Maps := preload("battle.gd")
const Towers := preload("tower.gd")
const Units := preload("enemy.gd")
const Waves := preload("wave_manager.gd")
const PAPER := Color("e4eee6")
const GOLD := Color("f1d48e")
const AQUA := Color("88dedb")

class RemoteBoard extends Control:
	signal chosen(slot: String)
	const Maps := preload("battle.gd")
	const Units := preload("enemy.gd")
	const BOARD_SIZE := Vector2(1280,720)
	const BG := Color("10252b")
	const PAPER := Color("dce6d8")
	const GOLD := Color("e6c47b")
	const AQUA := Color("74dede")
	var state: Dictionary = {}
	var routes: Array = []
	var targets: Dictionary = {}
	var legal: Dictionary = {}
	var map_id := ""

	func update_snapshot(snapshot: Dictionary) -> void:
		state = snapshot
		var next_map := str(snapshot.get("map_id",""))
		if next_map != map_id:
			map_id = next_map
			routes = Maps.routes_for_map(map_id)
			targets = Maps.target_slots(map_id)
			legal = Maps.build_slots(map_id)
		queue_redraw()

	func board_rect() -> Rect2:
		var usable := (size-Vector2(22,22)).max(Vector2.ONE)
		var factor := minf(usable.x/1280,usable.y/720)
		var dimensions := BOARD_SIZE*factor
		return Rect2((size-dimensions)*.5,dimensions)

	func point(value: Vector2) -> Vector2:
		var rect := board_rect()
		return rect.position+value/BOARD_SIZE*rect.size

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not map_id.is_empty() and board_rect().has_point(event.position):
			var logical: Vector2 = (event.position-board_rect().position)/board_rect().size*BOARD_SIZE
			# Named pads keep precedence over nearby selectable grid cells.
			for key: String in Maps.SLOTS.get(map_id,{}):
				if logical.distance_to(targets[key]) < 45:
					chosen.emit(key)
					accept_event()
					return
			var col := clampi(int(logical.x/Maps.GRID_SIZE.x),0,Maps.GRID_COLUMNS-1)
			var row := clampi(int(logical.y/Maps.GRID_SIZE.y),0,Maps.GRID_ROWS-1)
			chosen.emit("%s%d" % [String.chr(97+col),row+1])
			accept_event()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO,size),BG)
		var rect := board_rect()
		draw_rect(rect,Color("214249"))
		if map_id.is_empty() or routes.is_empty():
			draw_string(ThemeDB.fallback_font,Vector2(12,size.y*.5),"Жду карту от хоста…",HORIZONTAL_ALIGNMENT_CENTER,size.x-24,20,PAPER)
			return
		var factor := rect.size.x/BOARD_SIZE.x
		# Soft grid shading distinguishes buildable and restricted cells.
		for key: String in targets:
			if Maps.grid_cell(key).x < 0:
				continue
			var center: Vector2 = targets[key]
			var a := point(center-Maps.GRID_SIZE*.5)
			var cell_rect := Rect2(a,Maps.GRID_SIZE*factor).grow(-1)
			draw_rect(cell_rect,Color("8ac5a21a") if legal.has(key) else Color("10242b86"))
		for i: int in routes.size():
			var coords := PackedVector2Array()
			for q: Vector2 in routes[i]:
				coords.append(point(q))
			draw_polyline(coords,Color("15282f"),maxf(5,38*factor),true)
			draw_polyline(coords,Color("b8a77c") if i == 0 else Color("829ba5"),maxf(3,24*factor),true)
			draw_circle(coords[0],maxf(4,9*factor),Color("e79880"))
		for key: String in targets:
			if Maps.grid_cell(key).x < 0:
				continue
			var center: Vector2 = targets[key]
			var near_anchor := false
			for anchor: Vector2 in Maps.SLOTS[map_id].values():
				if center.distance_to(anchor) < 56:
					near_anchor = true
					break
			if not near_anchor:
				draw_string(ThemeDB.fallback_font,point(center)+Vector2(-13,4),key.to_upper(),HORIZONTAL_ALIGNMENT_CENTER,26,11,PAPER if legal.has(key) else Color("819397"))
		for key: String in Maps.SLOTS[map_id]:
			var center := point(targets[key])
			draw_circle(center,7,Color("102a32"))
			draw_arc(center,8,0,TAU,24,GOLD,1.5,true)
			draw_string(ThemeDB.fallback_font,center+Vector2(-38,22),Maps.slot_label(key),HORIZONTAL_ALIGNMENT_CENTER,76,11,GOLD)
		var tower_state: Variant = state.get("towers",[])
		if tower_state is Array:
			for t: Variant in tower_state:
				if not t is Dictionary or not targets.has(str(t.get("slot",""))):
					continue
				var center := point(targets[str(t.slot)])
				var health := clampf(float(t.get("integrity",0))/maxf(1,float(t.get("capacity",100))),0,1)
				draw_rect(Rect2(center-Vector2(7,7),Vector2(14,14)),Color("55aaa2") if health > 0 else Color("623d36"))
				draw_rect(Rect2(center-Vector2(7,10),Vector2(14*health,2)),AQUA)
				draw_string(ThemeDB.fallback_font,center+Vector2(-6,4),str(t.get("level",0)),HORIZONTAL_ALIGNMENT_CENTER,12,10,PAPER)
		var enemy_state: Variant = state.get("enemies",[])
		if enemy_state is Array:
			for e: Variant in enemy_state:
				if not e is Dictionary or not (e.get("x") is float or e.get("x") is int) or not (e.get("y") is float or e.get("y") is int):
					continue
				var logical := Vector2(float(e.x),float(e.y))
				if not logical.is_finite() or not Rect2(Vector2.ZERO,BOARD_SIZE+Vector2.ONE).has_point(logical):
					continue
				var center := point(logical)
				var boss: bool = str(e.get("kind","")) in Units.BOSSES
				draw_circle(center,7 if boss else 3.2,Color("f7c37a") if boss else Color("e47f70"))
				if boss:
					draw_arc(center,9,0,TAU,24,Color("ffcc78"),1.5,true)
		var players := [state.get("p1",{}),state.get("p2",{})]
		for i: int in players.size():
			var player: Variant = players[i]
			if player is Dictionary and targets.has(str(player.get("slot",""))):
				var center := point(targets[str(player.slot)])
				var color := GOLD if i == 0 else AQUA
				draw_arc(center,17 if i == 0 else 21,0,TAU,32,color,2.0,true)
				draw_string(ThemeDB.fallback_font,center+Vector2(-12,-20 if i == 0 else -35),"P%d" % (i+1),HORIZONTAL_ALIGNMENT_CENTER,24,12,color)
		draw_rect(rect,Color("88a5a8"),false,1.5)

var network: Network
var board: RemoteBoard
var connection_label: Label
var stats: Label
var phase_label: Label
var slot_picker: OptionButton
var action_picker: OptionButton
var apply_button: Button
var ready_button: Button
var result: Label
var detail: Label
var host_message: Label
var snapshot: Dictionary = {}
var selected_slot := ""
var _slot_map := ""
var _action_signature := ""
var _pending_sequence := -1
var _pending_slot := ""
var _pending_at := 0
var _snapshot_at := 0
var _stale := false

func _ready() -> void:
	title = "Last Directive · LAN · Игрок 2"
	min_size = Vector2i(740,540)
	size = Vector2i(1050,720)
	close_requested.connect(_request_close)
	visible = false
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left","top","right","bottom"]:
		margin.add_theme_constant_override("margin_"+side,14)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	margin.add_child(column)
	var title_row := HBoxContainer.new()
	column.add_child(title_row)
	var heading := _label("ИГРОК 2 · ТАКТИЧЕСКАЯ ПАНЕЛЬ",21,GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(heading)
	var close := _button("Отключиться")
	close.pressed.connect(_request_close)
	title_row.add_child(close)
	connection_label = _label("Жду соединения",15,AQUA)
	column.add_child(connection_label)
	stats = _label("Штаб —    Кредиты —    Волна —",19,PAPER)
	column.add_child(stats)
	phase_label = _label("Состояние синхронизируется с хостом.",15,GOLD)
	column.add_child(phase_label)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",12)
	column.add_child(body)
	board = RemoteBoard.new()
	board.custom_minimum_size = Vector2(400,270)
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	board.chosen.connect(_select_slot)
	body.add_child(board)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 280
	side.add_theme_constant_override("separation",8)
	body.add_child(side)
	side.add_child(_label("ВАША ПОЗИЦИЯ",14,AQUA))
	slot_picker = OptionButton.new()
	slot_picker.custom_minimum_size = Vector2(270,36)
	slot_picker.fit_to_longest_item = false
	slot_picker.clip_text = true
	slot_picker.item_selected.connect(func(index: int) -> void: _select_slot(str(slot_picker.get_item_metadata(index))))
	side.add_child(slot_picker)
	detail = _label("Выберите клетку на карте.",15,PAPER)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(detail)
	side.add_child(_label("ДЕЙСТВИЕ",14,AQUA))
	action_picker = OptionButton.new()
	action_picker.custom_minimum_size = Vector2(270,36)
	action_picker.fit_to_longest_item = false
	action_picker.clip_text = true
	action_picker.item_selected.connect(func(_i: int) -> void: _update_buttons())
	side.add_child(action_picker)
	apply_button = _button("Отправить приказ")
	apply_button.pressed.connect(_submit_action)
	side.add_child(apply_button)
	ready_button = _button("Готов к волне")
	ready_button.pressed.connect(_send_ready)
	side.add_child(ready_button)
	result = _label("",15,GOLD)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(result)
	host_message = _label("",14,PAPER)
	host_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host_message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(host_message)
	var note := _label("Схема отображает данные хоста. Общий бюджет и волны изменяет только хост; красные точки — противники, зелёные — башни.",13,PAPER)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(note)
	_update_buttons()

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	return label

func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 36
	button.add_theme_font_size_override("font_size",16)
	return button

func bind(service: Network) -> void:
	if network:
		network.connection_changed.disconnect(_connection)
		network.snapshot_received.disconnect(_snapshot)
		network.command_ack.disconnect(_ack)
	network = service
	network.connection_changed.connect(_connection)
	network.snapshot_received.connect(_snapshot)
	network.command_ack.connect(_ack)
	_connection(network.connected,network.status)
	if not network.last_snapshot.is_empty():
		_snapshot(network.last_snapshot)

func _request_close() -> void:
	hide()
	closed.emit()

func _connection(online: bool, text: String) -> void:
	if not is_instance_valid(connection_label):
		return
	connection_label.text = text
	connection_label.add_theme_color_override("font_color",AQUA if online else GOLD)
	if not online:
		_pending_sequence = -1
		_pending_slot = ""
		_pending_at = 0
		snapshot.clear()
		_snapshot_at = 0
		_stale = false
		selected_slot = ""
		_slot_map = ""
		_action_signature = ""
		slot_picker.clear()
		action_picker.clear()
		board.update_snapshot({})
		stats.text = "Штаб —    Кредиты —    Волна —"
		phase_label.text = "Нет актуальных данных хоста."
		result.text = ""
	_update_buttons()

func _snapshot(state: Dictionary) -> void:
	var map_id := str(state.get("map_id",""))
	if not Maps.SLOTS.has(map_id) or not state.get("p1") is Dictionary or not state.get("p2") is Dictionary or not state.get("towers") is Array or not state.get("enemies") is Array or not state.get("cooldowns",{}) is Dictionary:
		return
	_snapshot_at = Time.get_ticks_msec()
	_stale = false
	snapshot = state.duplicate(true)
	board.update_snapshot(snapshot)
	var p2: Dictionary = snapshot.get("p2",{})
	var p1: Dictionary = snapshot.get("p1",{})
	selected_slot = str(p2.get("slot",""))
	if _pending_slot == selected_slot:
		_pending_slot = ""
		if _pending_sequence < 0:
			_pending_at = 0
	stats.text = "%s   ·   Штаб %d/15   ·   Общие кредиты %d   ·   Волна %d/%d" % [Maps.NAMES.get(map_id,map_id),ceili(float(snapshot.get("base_hp",0))),int(snapshot.get("money",0)),int(snapshot.get("wave",0)),int(snapshot.get("wave_limit",0))]
	var text := "Хост на паузе" if bool(snapshot.get("paused",false)) else ("Бой завершён" if bool(snapshot.get("ended",false)) else ("Волна идёт" if bool(snapshot.get("wave_active",false)) else "Подготовка следующей волны"))
	phase_label.text = text+"    ·    P1 "+("готов" if p1.get("ready",false) else "не готов")+"    ·    P2 "+("готов" if p2.get("ready",false) else "не готов")
	if _slot_map != map_id:
		# A host restart/map change supersedes any pending cursor choice.
		_pending_sequence = -1
		_pending_slot = ""
		_pending_at = 0
		_slot_map = map_id
		slot_picker.clear()
		var slots := Maps.target_slots(map_id)
		for key: String in slots:
			var why := Maps.block_reason(map_id,key)
			slot_picker.add_item(Maps.slot_label(key)+(" · поддержка" if not why.is_empty() else ""))
			slot_picker.set_item_metadata(slot_picker.item_count-1,key)
		_action_signature = ""
	_sync_slot_picker()
	host_message.text = "Хост: "+str(snapshot.get("message","")).left(240)
	_refresh_actions()
	_update_buttons()

func _sync_slot_picker() -> void:
	for i: int in slot_picker.item_count:
		if slot_picker.get_item_metadata(i) == selected_slot:
			slot_picker.select(i)
			break

func _process(_delta: float) -> void:
	if _pending_at > 0 and Time.get_ticks_msec()-_pending_at > 4000:
		# Do not replay an uncertain order. Resume only from the latest
		# authoritative snapshot, with a clear warning to check its outcome.
		_pending_sequence = -1
		_pending_slot = ""
		_pending_at = 0
		_sync_slot_picker()
		result.text = "Подтверждение не получено. Проверьте состояние у хоста."
		_update_buttons()
	if network and network.connected and _snapshot_at > 0 and not _stale and Time.get_ticks_msec()-_snapshot_at > 4000:
		_stale = true
		phase_label.text = "Данные хоста не обновляются · жду синхронизацию"
		_update_buttons()

func _tower_at(slot: String) -> Dictionary:
	for t: Variant in snapshot.get("towers",[]):
		if t is Dictionary and t.get("slot") == slot:
			return t
	return {}

func _refresh_actions() -> void:
	var map_id := str(snapshot.get("map_id",""))
	var options: Array[Dictionary] = []
	var tower := _tower_at(selected_slot)
	var money := int(snapshot.get("money",0))
	var final_wave := int(snapshot.get("wave",0)) >= int(snapshot.get("wave_limit",0))
	var reason := Maps.block_reason(map_id,selected_slot)
	if tower.is_empty():
		detail.text = "Свободная клетка" if reason.is_empty() else reason+" · доступна поддержка"
		if reason.is_empty() and not final_wave:
			for id: String in Towers.DATA:
				var cost := int(Towers.DATA[id][0])
				options.append({"key":"build:"+id,"text":"%s · %d кр." % [Maps.NAMES.get(id,id),cost],"enabled":money >= cost})
	else:
		var kind := str(tower.get("kind",""))
		var level := clampi(int(tower.get("level",0)),0,3)
		var branch := str(tower.get("branch",""))
		var integrity := int(tower.get("integrity",0))
		var capacity := maxi(1,int(tower.get("capacity",100)))
		detail.text = "%s · ур. %d · %d/%d" % [Maps.NAMES.get(kind,kind),level,integrity,capacity]
		if Towers.DATA.has(kind):
			var cost := ceili(float(Towers.DATA[kind][0])*[.5,.75,1.0,0.0][level])
			if not final_wave and integrity > 0:
				if level == 1 and branch.is_empty():
					for path: String in ["power","speed"]:
						options.append({"key":"branch:"+path,"text":"%s · %d кр." % [Towers.PATHS[kind][path][0],cost],"enabled":money >= cost})
				elif level < 3:
					options.append({"key":"upgrade","text":"Усилить · %d кр." % cost,"enabled":money >= cost})
			var repair_cost := 0 if final_wave else ceili(float(capacity-integrity)/5.0)
			options.append({"key":"repair","text":"Ремонт · %d кр." % repair_cost,"enabled":integrity < capacity and money >= repair_cost})
			if level >= 2:
				options.append({"key":"skill","text":"Навык башни","enabled":level == 3 and integrity > 0 and bool(snapshot.get("wave_active",false)) and float(tower.get("recharge",0)) <= .001})
	var cooldowns: Dictionary = snapshot.get("cooldowns",{})
	for id: String in Network.ABILITY_IDS:
		options.append({"key":"ability:"+id,"text":Maps.NAMES.get(id,id),"enabled":float(cooldowns.get(id,0)) <= .001})
	var signature := JSON.stringify(options)
	if _action_signature == signature:
		return
	_action_signature = signature
	var previous := ""
	if action_picker.selected >= 0:
		previous = str(action_picker.get_item_metadata(action_picker.selected))
	action_picker.clear()
	var chosen := -1
	for option: Dictionary in options:
		action_picker.add_item(str(option.text))
		var index := action_picker.item_count-1
		action_picker.set_item_metadata(index,option.key)
		action_picker.set_item_disabled(index,not bool(option.enabled))
		if option.key == previous:
			chosen = index
	if chosen < 0:
		for i: int in action_picker.item_count:
			if not action_picker.is_item_disabled(i):
				chosen = i
				break
	if chosen >= 0:
		action_picker.select(chosen)

func _can_act() -> bool:
	return network != null and network.connected and not snapshot.is_empty() and not _stale and not bool(snapshot.get("paused",false)) and not bool(snapshot.get("ended",false)) and snapshot.get("phase","") != "last_directive"

func _update_buttons() -> void:
	var open := _can_act() and _pending_sequence < 0 and _pending_slot.is_empty()
	slot_picker.disabled = not open
	action_picker.disabled = not open
	apply_button.disabled = not open or action_picker.selected < 0 or action_picker.is_item_disabled(action_picker.selected)
	var p2: Dictionary = snapshot.get("p2",{})
	ready_button.text = "Отменить готовность" if bool(p2.get("ready",false)) else "Готов к волне"
	ready_button.disabled = not open or not bool(snapshot.get("ready_allowed",not bool(snapshot.get("wave_active",true))))

func _select_slot(slot: String) -> void:
	if not _can_act() or _pending_sequence >= 0 or not _pending_slot.is_empty() or slot == selected_slot:
		return
	var sequence := network.send_command({"slot":slot,"action_key":"select"})
	if sequence > 0:
		_pending_sequence = sequence
		_pending_at = Time.get_ticks_msec()
		_pending_slot = slot
		result.text = "Выбор отправлен хосту…"
	_update_buttons()

func _submit_action() -> void:
	if not _can_act() or apply_button.disabled or action_picker.selected < 0:
		return
	var action := str(action_picker.get_item_metadata(action_picker.selected))
	var sequence := network.send_command({"slot":selected_slot,"action_key":action})
	if sequence > 0:
		_pending_sequence = sequence
		_pending_at = Time.get_ticks_msec()
		result.text = "Жду подтверждения хоста…"
	_update_buttons()

func _send_ready() -> void:
	if not _can_act() or ready_button.disabled:
		return
	var p2: Dictionary = snapshot.get("p2",{})
	if network.set_ready(not bool(p2.get("ready",false)),int(snapshot.get("plan_epoch",-1))):
		result.text = "Готовность отправлена хосту."

func _ack(sequence: int, accepted: bool, message: String) -> void:
	if sequence != _pending_sequence:
		return
	_pending_sequence = -1
	if _pending_slot.is_empty() or not accepted:
		_pending_at = 0
	if not accepted:
		_pending_slot = ""
		_sync_slot_picker()
	result.text = ("✓ " if accepted else "Не принято: ")+message
	_update_buttons()
