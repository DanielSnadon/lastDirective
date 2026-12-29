extends "battle.gd"

const INK := Color("233834")
const PAPER := Color("e6d9b4")
const GOLD := Color("ffd481")
@export var effects_enabled := true
var in_menu := true
var with_voice := false
var skill_icons := {}
var voice_state := "absent"
var voice_detail := ""
var transcript := ""
var entry: LineEdit
var shake := Vector2.ZERO
var overlay := Node2D.new()
var diorama := preload("diorama.gd").new()
var rest_position := Vector2.ZERO
var pulse_angle := 0.0
var buttons := {}
var hud := Control.new()

const MAPS := {"river":"Переправа","port":"Порт","canyon":"Каньон","tundra":"Тундра","marsh":"Болота"}
const TROOPS := {"I":"Пехота","B":"БТР","D":"Дрон","T":"Танк"}
const SETTINGS := "user://ui.cfg"
var preferences := ConfigFile.new()
var chosen_map := "river"
var duel := false
var orders_tab := false
var show_help := false
var tutorial := true
var step := -1
var pace := 1
var icons := {}
var ghost: Node3D
var ghost_kind := ""
var ghost_slot := ""
var shots: Array[Dictionary] = []
var phrase_until := 0

func _ready() -> void:
	add_child(diorama)
	add_child(ground)
	add_child(air)
	add_child(overlay)
	overlay.z_index = 4
	overlay.draw.connect(draw_overlay)
	map_changed.connect(load_background)
	add_child(hud)
	hud.z_index = 5
	get_viewport().size_changed.connect(resize)
	resize()
	load_menu_preferences()
	var x := 281
	for id: String in MAPS:
		button(id,MAPS[id],x,290,198,select_map.bind(id))
		buttons[id].disabled = not SLOTS.has(id)
		x += 210
	button("defense","Оборона",420,365,365,set_duel.bind(false))
	button("duel","Дуэль с ИИ",815,365,365,set_duel.bind(true))
	buttons.duel.disabled = not has_method("send_unit")
	button("learn","Обучение",620,578,360,toggle_tutorial)
	button("skip","Пропустить",1050,752,213,finish_tutorial)
	button("speed","×1",605,8,90,tactical.bind("speed",""))
	button("help","?",701,8,48,func() -> void: show_help = not show_help)
	button("pause","Пауза",963,8,160,toggle_pause)
	button("restart","Заново",1130,8,138,restart)
	button("start","Начать",1300,8,280,start_wave)
	button("power","Мощь · 0",1300,335,136,pick_branch.bind("branch_power"))
	button("speed_branch","Темп · 0",1444,335,136,pick_branch.bind("branch_speed"))
	button("orders","Штаб ИИ",1300,748,280,toggle_orders)
	var y := 318
	for code: String in TROOPS:
		button("send"+code,"",1300,y,280,tactical.bind("send",code))
		y += 52
	y = 130
	for key: String in Tower.DATA:
		button(key,"%s    ·    %d" % [NAMES[key],Tower.DATA[key][0]],1300,y,280,issue.bind("build",key))
		var choice: Button = buttons[key]
		choice.mouse_entered.connect(preview.bind(key))
		choice.focus_entered.connect(preview.bind(key))
		choice.mouse_exited.connect(clear_preview)
		choice.focus_exited.connect(clear_preview)
		y += 45
	button("repair","Ремонт",1300,190,280,func() -> void: maintenance("repair",selected))
	button("demolish","Снести",1300,236,280,func() -> void: maintenance("demolish",selected))
	button("confirm","Подтвердить",1300,282,155,maintenance.bind("confirm",""))
	button("cancel","Отмена",1462,282,118,maintenance.bind("cancel",""))
	button("upgrade","",1300,380,280,issue.bind("upgrade",""))
	button("mode","",1300,425,280,change_mode)
	y = 503
	for key: String in ABILITIES:
		button(key,"",1300,y,280,issue.bind("ability",key))
		y += 46
	button("directive","Огонь по своим координатам",435,414,410,request_directive)
	button("voice","Играть с голосом",420,464,365,choose_mode.bind(true))
	button("silent","Играть без голоса",815,464,365,choose_mode.bind(false))
	for key: String in ["voice","silent"]:
		var b: Button = buttons[key]
		b.size.y = 68
		b.add_theme_font_size_override("font_size",25)
		for state: String in ["normal","hover","pressed"]:
			var style := b.get_theme_stylebox(state) as StyleBoxFlat
			style.set_border_width_all(2)
			style.border_color = GOLD
			style.set_corner_radius_all(8)
	button("menu","Вернуться в меню",480,470,320,open_menu)
	button("support","Поддержать · Пробел",755,8,202,rally)
	buttons.support.add_theme_font_size_override("font_size",16)
	button("skill","Навык",1300,699,280,func() -> void: activate_skill(selected,false))
	buttons.skill.add_theme_font_size_override("font_size",15)
	button("retry","Повторить",12,8,142,choose_mode.bind(true))
	button("offline","Без голоса",161,8,140,choose_mode.bind(false))
	for key: String in Tower.SKILLS:
		var path := "res://assets/ui/skills/%s.svg" % key
		if ResourceLoader.exists(path):
			skill_icons[key] = load(path)
	buttons.skill.add_theme_constant_override("icon_max_width",32)
	button("exit","Меню",12,8,126,open_menu)
	for id: String in ["coin","heart","wave","speed","repair","demolish"]:
		var path := "res://assets/ui/hud/%s.svg" % id
		if ResourceLoader.exists(path):
			icons[id] = load(path)
			if buttons.has(id):
				buttons[id].icon = icons[id]
				buttons[id].add_theme_constant_override("icon_max_width",24)
	if has_signal("enemy_shot"):
		connect("enemy_shot",enemy_trace)
	finale_started.connect(normal_speed)
	attach("Voice","res://scripts/voice/voice.gd")
	attach("Radio","res://scripts/audio/radio.gd")
	diorama.change_map("river")
	build_thumbnails()
	open_menu()

func load_menu_preferences() -> void:
	preferences.load(SETTINGS)
	var stored_map: Variant = preferences.get_value("ui","map","river")
	chosen_map = stored_map if stored_map is String and MAPS.has(stored_map) and SLOTS.has(stored_map) else "river"
	var stored_tutorial: Variant = preferences.get_value("ui","tutorial",true)
	tutorial = stored_tutorial if stored_tutorial is bool else true
	var stored_duel: Variant = preferences.get_value("ui","duel",false)
	duel = stored_duel is bool and stored_duel and has_method("send_unit")

func save_menu_preferences() -> void:
	preferences.set_value("ui","map",chosen_map)
	preferences.set_value("ui","tutorial",tutorial)
	preferences.set_value("ui","duel",duel)
	var error := preferences.save(SETTINGS)
	if error != OK:
		push_warning("Не удалось сохранить настройки меню: %s" % error_string(error))

func select_map(id: String) -> void:
	if not MAPS.has(id) or not SLOTS.has(id):
		return
	chosen_map = id
	save_menu_preferences()
	refresh()

func set_duel(value: bool) -> void:
	duel = value and has_method("send_unit")
	save_menu_preferences()
	refresh()

func toggle_tutorial() -> void:
	tutorial = not tutorial
	save_menu_preferences()
	refresh()

func finish_tutorial() -> void:
	step = -1
	tutorial = false
	save_menu_preferences()

func normal_speed() -> void:
	pace = 1

func open_menu() -> void:
	clear_preview()
	show_help = false
	orders_tab = false
	step = -1
	if diorama.is_inside_tree() and not diorama.backdrop:
		diorama.change_map("river")
	cancel_sale()
	if not in_menu and not ended:
		battle_ended.emit()
	clear_skills()
	in_menu = true
	paused = true
	with_voice = false
	if entry:
		entry.release_focus()
	voice_mode_requested.emit(false)
	if has_node("Voice"):
		get_node("Voice").set_process_input(false)
	menu_opened.emit()
	ground.hide()
	air.hide()
	for t: Tower in towers.values():
		t.hide()
	overlay.hide()
	refresh()
	queue_redraw()

func choose_mode(enabled: bool) -> void:
	var fresh := in_menu
	in_menu = false
	with_voice = enabled
	if fresh:
		map_id = ""
		if "duel_enabled" in self:
			set("duel_enabled",duel)
		begin_match(chosen_map)
		transcript = ""
		ground.show()
		air.show()
		overlay.show()
	if has_node("Voice"):
		get_node("Voice").set_process_input(false)
	voice_mode_requested.emit(enabled)
	refresh()

func draw_menu() -> void:
	var frame := Rect2(0,-55,1600,800)
	draw_rect(frame,INK)
	if diorama.backdrop:
		draw_texture_rect(diorama.backdrop,Rect2(0,-105,1600,900),false)
	draw_rect(frame,Color("10271f66"))
	draw_rect(Rect2(230,42,1140,596),Color("102923f5"))
	draw_rect(Rect2(242,54,1116,572),Color("e9c57c99"),false,2)
	note(230,132,"Последняя директива",56,PAPER,1140)
	note(230,182,"Удержите штаб 12 волн и отдайте последний приказ",23,GOLD,1140)
	note(230,390,"УПРАВЛЕНИЕ",17,GOLD,1140)
	note(230,598,"В бою откройте справку кнопкой «?» или скажите «Помощь»",18,PAPER,1140)

func attach(label: String, path: String) -> void:
	var module := get_node_or_null(label)
	if not module and ResourceLoader.exists(path):
		var script := load(path) as Script
		if script and script.can_instantiate():
			module = script.new()
			module.name = label
			add_child(module)
	if not module:
		return
	if label == "Voice":
		setup_voice(module)
		if module.has_signal("tactical_requested") and not module.is_connected("tactical_requested",tactical):
			module.connect("tactical_requested",tactical)
		if module.has_signal("maintenance_requested"):
			module.connect("maintenance_requested",maintenance)
		if module.has_signal("tower_skill_requested"):
			module.connect("tower_skill_requested",activate_skill)
	if module.has_signal("command_parsed"):
		module.connect("command_parsed", command_received)
	elif module.has_signal("command_received"):
		module.connect("command_received", command_received)
	if module.has_signal("text_command_parsed"):
		module.connect("text_command_parsed", _on_text_command_parsed)
	if label == "Voice" and module.has_signal("start_wave_requested"):
		if not module.is_connected("start_wave_requested", start_wave):
			module.connect("start_wave_requested", start_wave)
	if module.has_signal("rally_called"):
		module.connect("rally_called", rally)
	if module.has_signal("last_directive_requested"):
		module.connect("last_directive_requested", request_directive)
	if module.has_signal("speech_activity"):
		module.connect("speech_activity",speech_activity)
	for event: String in ["menu_opened","voice_mode_requested","tower_skill_ready","tower_skill_used","map_changed", "battle_ended", "command_executed", "finale_started",
		"wave_briefing", "wave_started", "finale_phase_changed", "heat_changed", "urgent_changed", "finale_ended"]:
		for prefix: String in ["_on_","on_",""]:
			if module.has_method(prefix+event):
				var handler := Callable(module,prefix+event)
				if not is_connected(event,handler):
					connect(event,handler)
				break

func setup_voice(module: Node) -> void:
	voice_state = "starting"
	if module.has_signal("voice_status_changed"):
		module.connect("voice_status_changed", voice_status)
	if module.has_signal("transcript_changed"):
		module.connect("transcript_changed", remember_phrase)
	# Older Voice owns a bottom-left panel. Keep its submit signal and F2 focus.
	var fields := module.find_children("*","LineEdit",true,false)
	if not fields.is_empty():
		entry = fields[0]
		var panel := entry.get_parent()
		if not module.has_signal("voice_status_changed"):
			var labels := panel.find_children("*","Label",true,false)
			if not labels.is_empty():
				var reason: Label = labels[0]
				voice_status("ready" if reason.text.is_empty() else "unavailable",reason.text)
				for label: Label in labels:
					label.modulate.a = 0
					label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.reparent(hud,false)
		entry.show()
	elif module.has_method("submit_text"):
		entry = LineEdit.new()
		hud.add_child(entry)
		entry.text_submitted.connect(Callable(module,"submit_text"))
		entry.text_submitted.connect(func(_value: String) -> void: entry.clear())
	if entry:
		entry.tooltip_text = voice_detail
		entry.custom_minimum_size = Vector2.ZERO
		entry.position = Vector2(835,698)
		entry.size = Vector2(427,39)
		entry.placeholder_text = "F2 · Текстовый приказ  ·  Enter"
		entry.text_submitted.connect(func(_value: String) -> void: entry.hide())

func voice_status(state: String, detail: String) -> void:
	voice_state = state.to_lower()
	voice_detail = detail
	if with_voice and voice_state == "ready" and not wave.active:
		message = "Скажите «Пулемёт на %s»" % goal()
	if entry:
		entry.tooltip_text = detail

func draw_voice() -> void:
	var status := "Голос недоступен"
	match voice_state:
		"disabled": status = "F3 · Микрофон"
		"missing": status = "Нет Vosk или модели"
		"error":
			status = voice_detail.get_slice(" · ",0)
			if status.is_empty():
				status = "Ошибка микрофона"
			elif status.length() > 19:
				status = "Нет аудиоданных" if status.begins_with("Нет аудиоданных") else "Ошибка микрофона"
		"absent": status = "Нет модуля Voice"
		"denied","permission_denied","refused": status = "Доступ запрещён"
		"ready","listening","idle","silent","active","speaking":
			status = "Речь" if mic > 0.02 or voice_state == "speaking" else "Тишина"
		"starting","loading": status = "Подключение…"
		"permission","permission_required": status = "Запрос доступа"
	if with_voice:
		note(448 if voice_failed() else 12,-20,status.left(16),14,GOLD)
		if Time.get_ticks_msec() < phrase_until:
			draw_rect(Rect2(330,643 if step >= 0 else 681,620,37),INK)
			note(330,669 if step >= 0 else 707,transcript.left(48),18,PAPER,620)

func remember_phrase(value: String) -> void:
	transcript = value
	phrase_until = Time.get_ticks_msec()+3200

func _on_text_command_parsed(command: Dictionary) -> void:
	order(command, false)

func resize() -> void:
	var space := get_viewport_rect().size
	scale = Vector2.ONE * minf(space.x/1600,space.y/800)
	rest_position = (space - Vector2(1600,800)*scale)/2 + Vector2(0,55)*scale
	position = rest_position

func button(key: String, caption: String, x: int, y: int, width: int, action: Callable) -> void:
	var b := Button.new()
	b.position = Vector2(x,y-55)
	b.size = Vector2(width,39)
	b.text = caption
	b.add_theme_font_size_override("font_size",18)
	b.add_theme_color_override("font_color",PAPER)
	for style: String in ["normal","hover","pressed","disabled"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(11)
		box.border_width_bottom = 3
		box.border_color = Color("122d27")
		box.bg_color = Color("395a50")
		if key in ["start","skill","repair","voice","silent"]:
			box.bg_color = Color("986021")
		if key in ["demolish","confirm"]:
			box.bg_color = Color("873f30")
		if style == "hover":
			box.bg_color = box.bg_color.lightened(0.13)
		elif style == "pressed":
			box.bg_color = box.bg_color.darkened(0.17)
		if style == "disabled":
			box.bg_color = INK
		b.add_theme_stylebox_override(style,box)
	b.toggle_mode = key in MAPS or key in ["defense","duel","learn"]
	if b.toggle_mode:
		var active := b.get_theme_stylebox("pressed") as StyleBoxFlat
		active.bg_color = Color("845420")
		active.border_color = GOLD
		active.set_border_width_all(2)
		b.add_theme_stylebox_override("hover_pressed",active)
	b.pressed.connect(action)
	hud.add_child(b)
	buttons[key] = b

func toggle_pause() -> void:
	if not ended:
		cancel_sale()
		paused = not paused

func restart() -> void:
	begin_match(map_id)

func begin_match(id: String) -> void:
	normal_speed()
	shots.clear()
	clear_preview()
	show_help = false
	orders_tab = false
	step = 0 if tutorial else -1
	reset(id)
	if step == 0:
		selected = lesson_slot()

func change_mode() -> void:
	var t: Tower = towers.get(selected)
	if t and not paused and not ended:
		t.mode = (t.mode + 1) % 3

func issue(action: String, key: String) -> void:
	clear_preview()
	order({"action":action,"target":selected,"tower_type":key if action=="build" else "",
		"ability_name":key if action=="ability" else ""})

func _input(event: InputEvent) -> void:
	if in_menu or not event is InputEventKey:
		return
	if with_voice:
		if event.keycode == KEY_F3 and event.pressed and not event.echo:
			voice_mode_requested.emit(voice_failed())
		if event.keycode in [KEY_F2,KEY_F3,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and event.pressed:
		clear_preview()
		show_help = false
		if entry:
			entry.hide()
		return
	if entry and event.keycode == KEY_F2 and event.pressed and not event.echo:
		if entry.has_focus():
			entry.hide()
		else:
			entry.show()
			entry.grab_focus()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_SPACE and not with_voice and accepts_heat() and not paused:
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			rally()
		return
	if phase != "last_directive":
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		request_directive()

func _unhandled_input(event: InputEvent) -> void:
	if in_menu or with_voice or show_help or orders_tab:
		return
	if event is InputEventMouseButton and event.pressed:
		clear_preview()
	if paused or ended or phase == "last_directive" or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	for slot: String in SLOTS[map_id]:
		if to_local(event.position).distance_to(SLOTS[map_id][slot]) <= 49:
			selected = slot
			return

func _physics_process(dt: float) -> void:
	if in_menu or (voice_failed() and not ended):
		return
	tick(dt)
	if pace == 2 and not paused and not ended:
		# Battle.tick also decrements the confirmation window. Offset the extra tick.
		if pending_sale:
			sale_time += dt
		tick(dt)

func _process(dt: float) -> void:
	if in_menu:
		return
	if not paused:
		pulse_angle = fmod(pulse_angle + dt * TAU * (0.5 + heat.value / 100), TAU)
	position = rest_position
	if effects_enabled and map_id == "river" and strike in ["airstrike", "artillery"] and effect > 0.33 and not ended:
		shake = Vector2.from_angle(effect * 190) * 3
	else:
		shake = Vector2.ZERO
	diorama.effects_enabled = effects_enabled
	diorama.update_figures(towers,units,0.0 if paused or ended or voice_failed() else dt*pace)
	if ghost and (ghost_slot != selected or towers.has(selected) or paused or ended or show_help or orders_tab or wave.index >= 12):
		clear_preview()
	for shot: Dictionary in shots.duplicate():
		if not paused:
			shot.life -= dt
		if shot.life <= 0:
			shots.erase(shot)
	update_lesson()
	refresh()
	overlay.queue_redraw()
	queue_redraw()

func voice_failed() -> bool:
	return with_voice and voice_state in ["absent","disabled","denied","missing","error","refused","permission_denied"]

func refresh() -> void:
	var failed := voice_failed()
	for key: String in buttons:
		var b: Button = buttons[key]
		var menu_key := key in MAPS or key in ["voice","silent","learn","defense","duel"]
		var accessible := in_menu or not with_voice or key in ["exit","menu","offline","retry"]
		b.mouse_filter = Control.MOUSE_FILTER_STOP if accessible else Control.MOUSE_FILTER_IGNORE
		b.focus_mode = Control.FOCUS_ALL if accessible else Control.FOCUS_NONE
		if menu_key:
			b.visible = in_menu
			if b.toggle_mode:
				b.set_pressed_no_signal(key == chosen_map or (key == "defense" and not duel) or (key == "duel" and duel) or (key == "learn" and tutorial))
		elif in_menu:
			b.hide()
		else:
			b.visible = not orders_tab or b.position.x < 1280
	if entry and (with_voice or in_menu):
		entry.hide()
	if in_menu:
		buttons.learn.text = "Обучение · " + ("включено" if tutorial else "выключено")
		return
	buttons.retry.visible = failed
	buttons.offline.visible = failed
	buttons.exit.visible = failed
	buttons.exit.position = Vector2(310,-47)
	buttons.menu.visible = (paused or ended) and not show_help
	buttons.support.visible = not with_voice and accepts_heat() and not paused
	buttons.speed.text = "×%d" % pace
	buttons.speed.disabled = wave.index >= 12 or ended
	buttons.help.text = "×" if show_help else "?"
	buttons.skip.visible = (not entry or not entry.visible) and step >= 0 and not show_help and not with_voice and not paused and not ended
	var t: Tower = towers.get(selected)
	var locked := paused or ended or phase == "last_directive"
	for id: String in ["repair","demolish","upgrade","mode"]:
		buttons[id].visible = t != null and not orders_tab
	for id: String in ["power","speed_branch"]:
		buttons[id].visible = t != null and not orders_tab and t.profile.level >= 1 and t.get("branch") == ""
		buttons[id].disabled = locked or not t or t.integrity <= 0
	buttons.speed_branch.text = "Охват · 0" if t and t.kind == "radar_tower" else "Темп · 0"
	buttons.confirm.visible = pending_sale != null and not orders_tab
	buttons.cancel.visible = buttons.confirm.visible
	buttons.orders.visible = duel
	if duel and get("rival") != null:
		var ai: Variant = get("rival")
		buttons.orders.text = ("К позиции" if orders_tab else "Приказы") + " · ИИ %d/15" % ceili(ai.hp)
	var opponent: Variant = get("rival") if duel else null
	for code: String in TROOPS:
		var send: Button = buttons["send"+code]
		send.visible = orders_tab and opponent != null
		if send.visible:
			var cost: int = opponent.COST[code]
			send.text = "%s   ·   %d" % [TROOPS[code],cost]
			send.disabled = locked or not wave.active or wave.index >= 12 or money < cost
	if t:
		var price := "%d кр." % t.repair_price() if wave.index < 12 else "бесплатно"
		if t.repair_wait > 0.000001:
			price = "%d с" % ceili(t.repair_wait)
		buttons.repair.text = ("Восстановить" if t.integrity == 0 else "Ремонт") + " · " + price
		buttons.repair.disabled = locked or t.integrity == t.capacity() or t.repair_wait > 0.000001
		buttons.demolish.disabled = locked or wave.index == 12 or pending_sale != null
		buttons.demolish.text = "Снос закрыт" if wave.index == 12 else "Снести · +%d кр." % t.refund()
		if pending_sale:
			buttons.demolish.text = "Снести %s? · %d с" % [NAMES[selected],ceili(sale_time)]
	buttons.skill.visible = not orders_tab and t != null and t.integrity > 0 and t.profile.level >= 2
	if buttons.skill.visible:
		var data: Array = Tower.SKILLS[t.kind]
		var status := "готов" if t.recharge <= 0 else "%d с" % ceili(t.recharge)
		buttons.skill.text = "%s · %s" % [data[0],"ур. 3" if t.profile.level == 2 else status]
		buttons.skill.tooltip_text = data[2]
		buttons.skill.icon = skill_icons.get(t.kind)
		buttons.skill.disabled = not wave.active or t.recharge > 0 or paused or ended or phase == "last_directive" or t.profile.level < 3
	buttons.directive.visible = not show_help and not with_voice and phase == "last_directive" and not paused
	buttons.pause.text = "Продолжить" if paused else "Пауза"
	buttons.start.disabled = ended or paused or wave.active
	buttons.start.text = "Волна %d / 12" % wave.index if wave.active or ended else "Начать волну %d" % (wave.index+1)
	for key: String in Tower.DATA:
		buttons[key].visible = not t and not orders_tab
		buttons[key].disabled = paused or ended or wave.index == 12 or t != null
	buttons.upgrade.disabled = wave.index == 12 or paused or ended or not t or t.integrity == 0 or t.profile.level == 3
	buttons.upgrade.text = "Усилить" if not t else ("Максимум" if t.profile.level == 3 else "Усилить    ·    %d" % t.price())
	buttons.mode.disabled = phase == "last_directive" or paused or ended or not t or t.kind == "radar_tower"
	buttons.mode.text = "Цель" if buttons.mode.disabled else "Цель · " + ["Первый","Сильнейший","Ближайший"][t.mode]
	for key: String in timers:
		buttons[key].visible = not orders_tab
		buttons[key].disabled = phase == "last_directive" or paused or ended or timers[key] > 0.000001
		buttons[key].text = NAMES[key] + ("    ·    %d с" % ceili(timers[key]) if timers[key] > 0.000001 else "    ·    готов")

func note(x: float,y: float,s: String,size_px := 20,color := INK,width := -1) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,size_px,color)

func load_background(id: String) -> void:
	diorama.change_map(id)
	pulse_angle = 0

func _draw() -> void:
	if in_menu:
		draw_menu()
		return
	if map_id.is_empty():
		return
	draw_rect(Rect2(0,-55,1600,800),INK)
	draw_set_transform(shake)
	if not diorama.terrain:
		if diorama.backdrop:
			draw_texture_rect(diorama.backdrop,Rect2(0,0,1280,720),false)
		else:
			draw_landscape()
		draw_road()
	for unit: Node2D in towers.values()+units:
		var radius := 31 if unit is Tower else 13
		draw_set_transform(unit.position+shake+Vector2(3,3),0,Vector2(1,0.56))
		draw_circle(Vector2.ZERO,radius,Color(INK,0.35))
	draw_set_transform(shake)
	draw_texture(diorama.get_texture(),Vector2.ZERO)
	draw_set_transform(Vector2.ZERO)
	draw_board()
	draw_voice()

func draw_landscape() -> void:
	draw_rect(Rect2(0,0,1280,720),PAPER)
	var water := Color("82afad")
	if map_id == "river":
		draw_rect(Rect2(0,0,1280,720),Color("93ad70"))
		var bend := PackedVector2Array()
		for x: int in range(-80,1361,8):
			bend.append(Vector2(x,360+34*sin((x-600)/131.0)))
		draw_polyline(bend,Color("73875b"),172,true)
		draw_polyline(bend,Color("c7b984"),148,true)
		draw_polyline(bend,Color("377e82"),130,true)
		draw_polyline(bend,Color("408f90"),110,true)
	else:
		draw_rect(Rect2(0,0,340,350),water)
		for y: int in [50,160,270]:
			draw_rect(Rect2(120,y,225,48),PAPER)
	for x: int in range(0,1280,40):
		draw_line(Vector2(x,0),Vector2(x,720),Color(INK,0.09))
	for y: int in range(0,720,40):
		draw_line(Vector2(0,y),Vector2(1280,y),Color(INK,0.09))

var soil: Array[PackedVector2Array] = []

func prepare_soil(road: PackedVector2Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 418
	for layer: int in 4:
		var strokes := PackedVector2Array()
		for i: int in road.size()-1:
			var axis := road[i].direction_to(road[i+1])
			var length := int(road[i].distance_to(road[i+1]))
			for j: int in length:
				var offset := rng.randf_range(-27,27)
				var width := rng.randf_range(1,6)
				if layer < 2:
					offset = (30 if layer == 0 else 26) * (-1 if j%2 else 1)
					offset += rng.randf_range(-2,2)
					width = rng.randf_range(3,10)
				var p := road[i]+axis*j+axis.orthogonal()*offset
				if (absf(p.x-600)<27 and p.y>154 and p.y<566) and i != 1 and layer<2:
					continue
				if i == 1 and (p.y<207 or p.y>513) and layer<2:
					continue
				strokes.append(p)
				strokes.append(p+axis*minf(width,length-j))
		soil.append(strokes)

func aiming() -> bool:
	for key: String in ABILITIES:
		if buttons[key].is_hovered() and not buttons[key].disabled:
			return true
	return false

func draw_road() -> void:
	var road := PackedVector2Array(ROUTES[map_id])
	draw_polyline(road,Color("88623d"),64)
	draw_polyline(road,Color("bd915b"),56)
	draw_polyline(road,Color("c89f6d"),45)
	if map_id == "river":
		if soil.is_empty():
			prepare_soil(road)
		draw_multiline(soil[0],Color("86633fc0"),6)
		draw_multiline(soil[1],Color("bd915bca"),6)
		draw_multiline(soil[2],Color("71472832"),1.8)
		draw_multiline(soil[3],Color("ffe7ac38"),1.4)
	var guide := Color(INK,0.83 if aiming() else 0.26)
	for i: int in road.size()-1:
		draw_dashed_line(road[i],road[i+1],guide,2,14)

	if map_id == "river":
		for spread: int in 7:
			draw_rect(Rect2(569,304,76,120).grow(spread),Color("101c18",0.10))
		draw_rect(Rect2(562,295,76,120),Color("67442e"))
		for i: int in 10:
			draw_rect(Rect2(565,296+i*12,70,10),Color("d9a361") if i%2 else Color("c59258"))
			for j: int in 4:
				draw_line(Vector2(569+(i*7+j*19)%39,298+i*12+j*2),Vector2(611+(i*9+j*5)%17,298+i*12+j*2),Color("623b243b"),1)
		draw_rect(Rect2(568,295,5,120),Color("361f1555"))
		for x: int in [562,632]:
			draw_rect(Rect2(x,295,6,120),Color("825531"))
			for y: int in range(295,416,38):
				draw_rect(Rect2(x-2,y,10,9),Color("f1c280"))

func draw_board() -> void:
	var road := PackedVector2Array(ROUTES[map_id])
	if not wave.active and not ended:
		for x: int in [52,112,172,232]:
			var p: Vector2 = road[0] + road[0].direction_to(road[1])*x
			draw_polyline(PackedVector2Array([p+Vector2(-12,-11),p,p+Vector2(-12,11)]),Color("b12f22"),5,true)
	var base: Vector2 = road[-1] + Vector2(-92,-60)
	draw_rect(Rect2(base,Vector2(92,34)),INK)
	note(base.x+12,base.y+25,"ШТАБ",20,GOLD)
	var t: Tower = towers.get(selected)
	if not with_voice:
		note(12,-20,MAPS[map_id] + " · F2",16,GOLD)
	if ghost:
		var point: Vector2 = SLOTS[map_id][ghost_slot]
		draw_arc(point,Tower.DATA[ghost_kind][3],0,TAU,100,GOLD,3)
	if t:
		draw_arc(t.position,t.radius,0,TAU,96,Color(INK,0.45),2)
	for slot: String in marks:
		var p: Vector2 = SLOTS[map_id][slot]
		var marker: Vector2 = marks[slot]
		var color := Color("b34627") if selected == slot else INK
		var target_color := Color(color,1.0 if aiming() else 0.46)
		draw_arc(marker,13,0,TAU,32,target_color,2)
		draw_circle(marker,4,target_color)
		var hex := PackedVector2Array()
		for i: int in 6:
			hex.append(p+Vector2.RIGHT.rotated(i*PI/3)*36)
		if not towers.has(slot) or not towers[slot].modeled:
			if not ghost or ghost_slot != slot:
				draw_colored_polygon(hex,Color(GOLD,0.82) if selected == slot else Color(PAPER,0.48))
		hex.append(hex[0])
		draw_polyline(hex,color,4,true)
		var suffix := " · %d" % towers[slot].profile.level if towers.has(slot) else ""
		var title: String = NAMES[slot]+suffix
		var w := ThemeDB.fallback_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+18
		draw_rect(Rect2(p.x-w/2,p.y+32,w,27),INK)
		note(p.x-85,p.y+53,title,18,PAPER,170)
	for key: String in ABILITIES:
		if buttons[key].is_hovered() and not buttons[key].disabled:
			var center: Vector2 = marks[selected]
			draw_arc(center, ABILITIES[key][0], 0, TAU, 96, Color("c53626"), 3)
			for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
				draw_line(center-axis*25,center+axis*25,Color("c53626"),3)
	if effect > 0 and not ended:
		if strike != "emp_flare":
			var origin := Vector2(1200, 504)
			for i: int in range(0, 48, 2):
				var a := i / 48.0
				var b := (i+1) / 48.0
				draw_line(origin.lerp(impact,a)+Vector2.UP*460*a*(1-a),
					origin.lerp(impact,b)+Vector2.UP*460*b*(1-b),Color("ca3928"),4)
		draw_circle(impact,blast,Color(1,0.45,0,effect))
		draw_arc(impact,blast,0,TAU,72,Color("ae4328"),4)
	draw_rect(Rect2(1280,0,320,720),INK)
	draw_status(t)
	if not wave.active and wave.index > 0 and not ended:
		var warning: String = {2:"ДРОНЫ",4:"БРОНЯ",11:"Последняя закупка"}.get(wave.index,"Подготовка")
		note(20,36,"%s   ·   %d с" % [warning,ceili(wave.preparation)],22)
	if accepts_heat():
		var label := "СРОЧНАЯ ДИРЕКТИВА" if urgent else "ДЕРЖАТЬ СТРОЙ"
		draw_rect(Rect2(0,0,1280,48),INK)
		note(15,31,"%s   ·   %d" % [label,heat.value],19,GOLD)
		note(585,31,"Темп стрельбы  %d%%" % roundi(100*overheat()*heat.fire_rate()),17,PAPER)
		draw_rect(Rect2(310,8,240,12),Color("566761"))
		draw_rect(Rect2(310,8,heat.value*2.4,12),Color("cd542f"))
		for n: int in [25,50,75]:
			draw_rect(Rect2(310+n*2.4,8,3,12),GOLD if heat.value>=n else PAPER)
			note(300+n*2.4,39,str(n),15,PAPER)
		if phase == "last_stand" and with_voice:
			note(808,31,"Поддержите расчёты голосом · «Держись!»",18,GOLD)

func banner(y: float, caption: String, color: Color) -> void:
	overlay.draw_rect(Rect2(310,y,660,66),INK)
	overlay.draw_rect(Rect2(315,y+5,650,56),color,false,2)
	overlay.draw_string(ThemeDB.fallback_font,Vector2(310,y+42),caption,HORIZONTAL_ALIGNMENT_CENTER,660,25,color)

func draw_enemy_health() -> void:
	var occupied: Array[Rect2] = []
	for enemy: Enemy in units:
		var fraction := enemy.health_fraction()
		if fraction >= 1.0 or fraction <= 0.0:
			continue
		for lift: int in [0, 9, 18]:
			var bar := Rect2(enemy.position + Vector2(-13,-31-lift), Vector2(26,5))
			var blocked := false
			for other: Rect2 in occupied:
				if other.intersects(bar):
					blocked = true
					break
			if blocked:
				continue
			occupied.append(bar.grow(3))
			overlay.draw_rect(bar, Color("30261f"))
			overlay.draw_rect(Rect2(bar.position+Vector2.ONE,Vector2(maxf(1,24*fraction),3)),GOLD)
			break

func draw_overlay() -> void:
	draw_enemy_health()
	draw_traces()
	if not show_help:
		draw_guidance()
	var field := Rect2(0,0,1280,720)
	if phase in ["buildup","last_stand","last_directive"]:
		var pulse := sin(pulse_angle) if effects_enabled else 0.0
		var light := GOLD if phase == "buildup" else Color("ee3722")
		overlay.draw_rect(field,Color(light,0.08+0.03*pulse))
		var closing := phase == "last_directive"
		for i: int in 20:
			var alpha := (1.0-i/20.0) * (0.65 if closing else 0.18)
			overlay.draw_rect(field.grow(-3-i*6),Color(INK,alpha),false,6)
		if effects_enabled:
			var noise := Color(INK,0.08*(1-heat.value/100))
			var span := 100.0 - 70.0*minf(phase_time,1) if closing else 120.0
			for i: int in 90:
				var y := fmod(i*113.0+animation_time*66,720)
				var length := span*(0.6+0.4*sin(i+animation_time*7))
				for side: int in [0,1]:
					overlay.draw_rect(Rect2((1280-length)*side,y,length,2),noise)
	if show_help:
		draw_guidance()
		return
	if paused:
		banner(312,"ПАУЗА",PAPER)
	elif phase == "last_directive":
		banner(280,"ОТДАТЬ ПОСЛЕДНИЙ ПРИКАЗ · %d" % ceili(12-phase_time),GOLD)
	elif ended:
		if hp <= 0 or phase == "defeat":
			overlay.draw_rect(field,Color(INK,0.76*minf(1,phase_time*2) if effects_enabled else 0.76))
			if not effects_enabled or fmod(phase_time,1) < 0.5:
				overlay.draw_circle(Vector2(1552,680),9,Color("ef472c"))
			banner(312,outcome,PAPER)
		elif phase_time >= 0.4:
			banner(312,outcome,GOLD)

func pick_branch(action: String) -> void:
	tactical(action,selected)

func toggle_orders() -> void:
	orders_tab = not orders_tab
	cancel_sale()
	clear_preview()

func tactical(action: String, arg: String) -> void:
	if in_menu:
		return
	match action:
		"menu":
			open_menu()
		"restart":
			restart()
		"pause","resume":
			if paused == (action == "resume"):
				toggle_pause()
		"help","close_help":
			if action == "close_help" and not show_help and step >= 0:
				finish_tutorial()
			show_help = action == "help"
		"speed":
			if wave.index < 12 and not ended:
				pace = (3-pace) if arg.is_empty() else (2 if arg == "2" else 1)
		"send":
			if duel and not paused and not ended and arg in TROOPS and has_method("send_unit"):
				orders_tab = true
				call("send_unit",arg)
		"select","target","branch_power","branch_speed":
			if paused or ended or not SLOTS[map_id].has(arg):
				return
			orders_tab = false
			selected = arg
			if action == "target":
				change_mode()
			elif action.begins_with("branch_") and has_method("choose_branch"):
				call("choose_branch",arg,action.trim_prefix("branch_"))

func clear_preview() -> void:
	if ghost:
		ghost.free()
	ghost = null
	ghost_slot = ""
	ghost_kind = ""

func preview(kind: String) -> void:
	clear_preview()
	if in_menu or with_voice or paused or ended or orders_tab or show_help or wave.index >= 12 or towers.has(selected):
		return
	ghost = diorama.instance_for("towers/%s_0" % kind)
	if ghost:
		ghost_slot = selected
		ghost_kind = kind
		diorama.stage.add_child(ghost)
		ghost.position = diorama.project_ground(SLOTS[map_id][selected])

# Render each shop icon once in an isolated world, without creating a Battle tower.
func build_thumbnails() -> void:
	for kind: String in Tower.DATA:
		var model := diorama.instance_for("towers/%s_0" % kind)
		if not model:
			continue
		var view := SubViewport.new()
		view.size = Vector2i(96,96)
		view.own_world_3d = true
		view.transparent_bg = true
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(view)
		view.add_child(model)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 1.08
		view.add_child(camera)
		camera.position = Vector3(1,2,3)
		camera.look_at(Vector3(0,0.22,0))
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-54,-30,0)
		view.add_child(key)
		var b: Button = buttons[kind]
		b.icon = view.get_texture()
		b.add_theme_constant_override("icon_max_width",36)

func goal() -> String:
	return "причал" if map_id == "port" else "мост"

func lesson_slot() -> String:
	return "pier" if map_id == "port" else "bridge"

func update_lesson() -> void:
	if step < 0:
		return
	var tower: Tower = towers.get(lesson_slot())
	if ended or wave.index >= 12 or (tower and tower.profile.level > 0 and wave.index > 0):
		finish_tutorial()
	elif not tower:
		step = 0
	elif wave.index == 0:
		step = 1
	else:
		step = 2

func draw_guidance() -> void:
	if show_help:
		var place := goal()
		var lines := PackedStringArray([
			"Выбери " + place + "   /   Пулемёт на " + place,
			"Начать волну   /   Усиль " + place + "   /   Активируй " + place,
			"Мощность на " + place + "   /   Скорострельность на " + place,
			"Подлатай " + place + "   /   Снеси " + place + " → Подтверждаю снос",
			"Ускорь   /   Обычная скорость   /   Пауза   /   Продолжить",
			"Начать заново   /   Вернуться в меню"
		])
		if duel:
			lines.append("Отправь пехоту   /   Пошли БТР   /   Отправь дрон   /   Пошли танк")
		if accepts_heat():
			lines.append("Держись!" if with_voice else "Поддержать · Пробел")
		if phase == "last_directive":
			lines.append("Огонь по своим координатам")
		var panel := Rect2(190,83,900,520)
		overlay.draw_rect(panel,INK)
		overlay.draw_rect(panel,GOLD,false,2)
		guide_text(130,"Приказы · " + MAPS[map_id],GOLD)
		for i: int in lines.size():
			guide_text(183+i*42,lines[i],PAPER)
		guide_text(573,"Закрыть помощь" if with_voice else "F2 · Текстовый приказ     Esc · Закрыть помощь",GOLD)
		return
	if step < 0 or paused or ended or orders_tab or (entry and entry.visible):
		return
	var phrases := ["Пулемёт на "+goal(),"Начать волну","Усиль "+goal()]
	var point: Vector2 = SLOTS[map_id][lesson_slot()]
	if step != 1:
		overlay.draw_arc(point,44,0,TAU,48,GOLD,4)
	var b: Button = buttons[["mg_nest","start","upgrade"][step]]
	if b.visible and (step == 1 or selected == lesson_slot()):
		overlay.draw_rect(Rect2(b.position,b.size).grow(2),GOLD,false,3)
	overlay.draw_rect(Rect2(12,694,765,48),INK)
	var skip := "    ·    «Понятно» для пропуска" if with_voice else ""
	overlay.draw_string(ThemeDB.fallback_font,Vector2(32,726),"%d / 3    %s%s" % [step+1,phrases[step],skip],HORIZONTAL_ALIGNMENT_LEFT,735,20,GOLD)

func guide_text(y: int, caption: String, tint: Color) -> void:
	overlay.draw_string(ThemeDB.fallback_font,Vector2(190,y),caption,HORIZONTAL_ALIGNMENT_CENTER,900,21,tint)

func enemy_trace(origin: Vector2, target: Vector2) -> void:
	shots.append({"origin":origin,"target":target,"life":0.26})

func draw_traces() -> void:
	for shot: Dictionary in shots:
		var a: Vector2 = shot.origin
		var b: Vector2 = shot.target
		var progress := 1.0-float(shot.life)/0.26
		var red := Color("ff4937")
		if progress < 0.5:
			var tip := a.lerp(b,progress*2)
			overlay.draw_line(a,tip,Color("601e20"),6)
			overlay.draw_line(a,tip,red,3)
		else:
			overlay.draw_arc(b,37,0,TAU,48,Color(red,2-2*progress),5)
			if not orders_tab and b.distance_to(SLOTS[map_id][selected]) < 2:
				overlay.draw_rect(Rect2(1298,113,284,14),red,false,3)

func draw_status(t: Tower) -> void:
	if not buttons.retry.visible:
		var left := 148
		for id: String in ["heart","coin","wave"]:
			var values := {"heart":"%d / 15" % ceili(hp),"coin":str(money),"wave":"%d / 12" % wave.index}
			if icons.has(id):
				draw_texture_rect(icons[id],Rect2(left,-41,26,26),false)
			else:
				note(left,-21,{"heart":"♥","coin":"₽","wave":"№"}[id],19,GOLD)
			note(left+33,-20,values[id],20,PAPER)
			left += 145
	if duel and get("rival") != null:
		var opponent: Variant = get("rival")
		if orders_tab:
			note(1300,36,"Штаб ИИ · %d / 15" % ceili(opponent.hp),23,GOLD)
			opponent.draw(self,Rect2(1300,58,280,164))
			note(1300,249,"Отправить отряд",18,PAPER)
			note(1300,510,"Выбери " + goal() + " · к обороне",16,GOLD)
			note(1290,590,message,15,PAPER,300)
			return
	note(1300,32,NAMES[selected],23,GOLD)
	var detail := "Свободная позиция"
	if ghost:
		detail = "%d кр. · радиус %d" % [Tower.DATA[ghost_kind][0],Tower.DATA[ghost_kind][3]]
	if t:
		detail = "%s · ур. %d" % [NAMES[t.kind],t.profile.level]
		var branch: Variant = t.get("branch")
		if branch in ["power","speed"]:
			detail += " · " + ("Мощь" if branch == "power" else ("Охват" if t.kind == "radar_tower" else "Темп"))
		note(1300,100,"РУИНА" if t.integrity == 0 else "ПРОЧНОСТЬ",16,GOLD)
		note(1460,100,"%d / %d" % [t.integrity,t.capacity()],18,PAPER,120)
		draw_rect(Rect2(1300,115,280,10),Color("142b25"))
		draw_rect(Rect2(1300,115,280.0*t.integrity/t.capacity(),10),Color("84c69e"))
		if t.kind == "radar_tower" and t.integrity > 0 and not pending_sale:
			note(1290,270,"Аура урона и обнаружение · %d" % t.radius,15,GOLD,300)
		if t.profile.level >= 2:
			note(1290,634,Tower.SKILLS[t.kind][2],15,GOLD,300)
	note(1300,60,detail,17,PAPER)
	note(1300,438,"ПОДДЕРЖКА",17,GOLD)
	note(1290,606,message,15,PAPER,300)
