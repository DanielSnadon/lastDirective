extends "battle.gd"

const INK := Color("233834")
const PAPER := Color("e6d9b4")
const GOLD := Color("ffd481")
var buttons := {}
var hud := Control.new()

func _ready() -> void:
	add_child(ground)
	add_child(air)
	add_child(hud)
	hud.z_index = 5
	get_viewport().size_changed.connect(resize)
	resize()
	button("river","Переправа",12,8,157,reset.bind("river"))
	button("port","Порт",176,8,110,reset.bind("port"))
	button("pause","Пауза",965,8,140,toggle_pause)
	button("restart","Заново",1113,8,155,restart)
	button("start","Начать",1300,12,280,start_wave)
	var y := 130
	for key: String in Tower.DATA:
		button(key,"%s    ·    %d" % [NAMES[key],Tower.DATA[key][0]],1300,y,280,issue.bind("build",key))
		y += 46
	button("upgrade","",1300,366,280,issue.bind("upgrade",""))
	button("mode","",1300,412,280,change_mode)
	y = 504
	for key: String in ABILITIES:
		button(key,"",1300,y,280,issue.bind("ability",key))
		y += 46
	attach("Voice","res://scripts/voice/voice.gd")
	attach("Radio","res://scripts/audio/radio.gd")
	reset("river")
	refresh()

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
	if module.has_signal("command_parsed"):
		module.connect("command_parsed", command_received)
	elif module.has_signal("command_received"):
		module.connect("command_received", command_received)
	if module.has_signal("text_command_parsed"):
		module.connect("text_command_parsed", _on_text_command_parsed)
	if module.has_signal("speech_activity"):
		module.connect("speech_activity",speech_activity)
	for event: String in ["map_changed", "battle_ended", "command_executed", "finale_started"]:
		for prefix: String in ["_on_","on_",""]:
			if module.has_method(prefix+event):
				var handler := Callable(module,prefix+event)
				if not is_connected(event,handler):
					connect(event,handler)
				break

func _on_text_command_parsed(command: Dictionary) -> void:
	order(command, false)

func resize() -> void:
	var space := get_viewport_rect().size
	scale = Vector2.ONE * minf(space.x/1600,space.y/800)
	position = (space - Vector2(1600,800)*scale)/2 + Vector2(0,55)*scale

func button(key: String, caption: String, x: int, y: int, width: int, action: Callable) -> void:
	var b := Button.new()
	b.position = Vector2(x,y-55)
	b.size = Vector2(width,39)
	b.text = caption
	b.add_theme_font_size_override("font_size",18)
	b.add_theme_color_override("font_color",PAPER)
	for style: String in ["normal","hover","pressed","disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("385149") if style == "normal" else Color("826239")
		if style == "disabled":
			box.bg_color = INK
		b.add_theme_stylebox_override(style,box)
	b.pressed.connect(action)
	hud.add_child(b)
	buttons[key] = b

func toggle_pause() -> void:
	if not ended:
		paused = not paused

func restart() -> void:
	reset(map_id)

func change_mode() -> void:
	var t: Tower = towers.get(selected)
	if t and not paused and not ended:
		t.mode = (t.mode + 1) % 3

func issue(action: String, key: String) -> void:
	order({"action":action,"target":selected,"tower_type":key if action=="build" else "",
		"ability_name":key if action=="ability" else ""})

func _unhandled_input(event: InputEvent) -> void:
	if paused or ended or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	for slot: String in SLOTS[map_id]:
		if to_local(event.position).distance_to(SLOTS[map_id][slot]) <= 49:
			selected = slot
			return

func _physics_process(dt: float) -> void:
	tick(dt)

func _process(_dt: float) -> void:
	refresh()
	queue_redraw()

func refresh() -> void:
	var t: Tower = towers.get(selected)
	buttons.pause.text = "Продолжить" if paused else "Пауза"
	buttons.start.disabled = ended or paused or wave.active
	buttons.start.text = "Волна %d / 8" % wave.index if wave.active or ended else "Начать волну %d" % (wave.index+1)
	for key: String in Tower.DATA:
		buttons[key].disabled = paused or ended or t != null
	buttons.upgrade.disabled = paused or ended or not t or t.profile.level == 3
	buttons.upgrade.text = "Усилить" if not t else ("Максимум" if t.profile.level == 3 else "Усилить    ·    %d" % t.price())
	buttons.mode.disabled = paused or ended or not t or t.kind == "radar_tower"
	buttons.mode.text = "Цель" if buttons.mode.disabled else "Цель · " + ["Первый","Сильнейший","Ближайший"][t.mode]
	for key: String in timers:
		buttons[key].disabled = paused or ended or timers[key] > 0.000001
		buttons[key].text = NAMES[key] + ("    ·    %d с" % ceili(timers[key]) if timers[key] > 0.000001 else "    ·    готов")

func note(x: float,y: float,s: String,size_px := 20,color := INK,width := -1) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,size_px,color)

func _draw() -> void:
	if map_id.is_empty():
		return
	draw_rect(Rect2(0,-55,1600,800),INK)
	draw_rect(Rect2(0,0,1280,720),PAPER)
	var water := Color("82afad")
	if map_id == "river":
		var bend := PackedVector2Array()
		for y: int in range(0,721,8):
			bend.append(Vector2(830+110*sin(y/108.0),y))
		draw_polyline(bend,water,110,true)
	else:
		draw_rect(Rect2(0,0,340,350),water)
		for y: int in [50,160,270]:
			draw_rect(Rect2(120,y,225,48),PAPER)
	for x: int in range(0,1280,40):
		draw_line(Vector2(x,0),Vector2(x,720),Color(INK,0.09))
	for y: int in range(0,720,40):
		draw_line(Vector2(0,y),Vector2(1280,y),Color(INK,0.09))
	var road := PackedVector2Array(ROUTES[map_id])
	draw_polyline(road,Color("947957"),44)
	draw_polyline(road,Color("c4ab80"),36)
	for i: int in road.size()-1:
		draw_dashed_line(road[i],road[i+1],INK,2,14)
	note(1200,506,"ШТАБ")
	var t: Tower = towers.get(selected)
	if t:
		draw_arc(t.position,t.radius,0,TAU,96,Color(INK,0.45),2)
	for slot: String in marks:
		var p: Vector2 = SLOTS[map_id][slot]
		var marker: Vector2 = marks[slot]
		var color := Color("b34627") if selected == slot else INK
		draw_arc(marker,13,0,TAU,32,color,3)
		draw_circle(marker,4,color)
		var hex := PackedVector2Array()
		for i: int in 6:
			hex.append(p+Vector2.RIGHT.rotated(i*PI/3)*36)
		draw_colored_polygon(hex,GOLD if selected == slot else PAPER)
		hex.append(hex[0])
		draw_polyline(hex,color,4,true)
		var suffix := " · %d" % towers[slot].profile.level if towers.has(slot) else ""
		note(p.x-85,p.y+54,NAMES[slot]+suffix,18,INK,170)
	if effect > 0:
		draw_circle(impact,blast,Color(1,0.45,0,effect))
		draw_arc(impact,blast,0,TAU,72,Color("ae4328"),4)
	note(310,-20,"ШТАБ  %d / 15      КРЕДИТЫ  %d      ВОЛНА  %d / 8" % [hp,money,wave.index],21,GOLD)
	note(1300,35,NAMES[selected],24,GOLD)
	note(1300,61,"%s · ур. %d" % [NAMES[t.kind],t.profile.level] if t else "Свободная позиция",18,PAPER)
	note(1300,437,"ПОДДЕРЖКА",17,GOLD)
	note(1300,617,"Приказ",17,GOLD)
	note(1290,645,message,15,PAPER,300)
	note(1300,687,"Микрофон  %d%%" % roundi(mic*100) if has_node("Voice") else "Управление мышью",16,PAPER)
	if not wave.active and wave.index > 0 and not ended:
		var warning: String = {2:"ДРОНЫ",4:"БРОНЯ",7:"ДЕРЖАТЬ СТРОЙ"}.get(wave.index,"Подготовка")
		note(20,696,"%s   ·   %d с" % [warning,ceili(wave.preparation)],22)
	if wave.index == 8 and not ended:
		note(20,690,"ДЕРЖАТЬ СТРОЙ   %d   +%d%%" % [heat.value,roundi((heat.bonus()-1)*100)],20)
		draw_rect(Rect2(380,674,400,18),INK)
		draw_rect(Rect2(380,674,heat.value*4,18),Color("bf522a"))
		for n: int in [25,50,75]:
			draw_rect(Rect2(380+n*4,674,3,18),GOLD if heat.value>=n else PAPER)
			note(370+n*4,712,str(n),15)
	if paused or ended:
		draw_rect(Rect2(435,310,410,80),INK)
		note(435,361,"ПАУЗА" if paused else ("ПОБЕДА" if hp else "ПОРАЖЕНИЕ"),32,GOLD,410)
