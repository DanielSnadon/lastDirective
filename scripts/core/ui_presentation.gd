extends RefCounted
## Pure presentation. No gameplay state, hitbox animation, or background input capture.

const DossierSkin := preload("res://scripts/core/dossier_skin.gd")

const DEEP := Color("102026")
const NIGHT := Color("182c32")
const SURFACE := Color("243c40")
const EDGE := Color("59706d")
const TEXT := Color("f0ead8")
const DIM := Color("a9bcba")
const GOLD := Color("e9be78")
const AQUA := Color("9cd7c8")
const RED := Color("e79783")
const HOME_KEYS := ["campaign","quick","training"]
const CARD_MAPS := ["river","quarry","forest"]
const HOME_ORIGIN := Vector2(150,260)
const CARD_SIZE := Vector2(422,310)
const CARD_STRIDE := 439.0
const TRANSITION_SECONDS := 0.27

var reduced_motion := false
var clock := 0.0
var page_key := ""
var transition := 1.0
var buttons_state: Dictionary = {}
var textures: Dictionary = {}
var stats: Dictionary = {}
var stat_glow: Dictionary = {}
var integrity_key := ""
var integrity_fill := 1.0
var integrity_goal := 1.0
var bold: FontVariation

func _init() -> void:
	bold = FontVariation.new()
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.28

func set_reduced_motion(value: bool) -> void:
	reduced_motion = value
	if value:
		transition = 1.0
		integrity_fill = integrity_goal
		stat_glow.clear()

func box(fill: Color, outline: Color, radius := 6, border := 1, shadow := false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_border_width_all(border)
	style.border_color = outline
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(4)
	style.content_margin_left = 8
	style.content_margin_right = 8
	if shadow:
		style.shadow_color = Color("09121466")
		style.shadow_size = 3
		style.shadow_offset = Vector2(0,2)
	return style

func configure_home_cards(buttons: Dictionary) -> void:
	# Continue to use the original button and action, but make the entire card
	# clickable. Its native text remains the accessible name; the canvas draws
	# the visible CTA in the lower part to keep a single focus stop per card.
	for i: int in HOME_KEYS.size():
		var key: String = "mhome_"+HOME_KEYS[i]
		var b: Button = buttons.get(key)
		if not b:
			continue
		b.position = HOME_ORIGIN+Vector2(CARD_STRIDE*i,0)
		b.size = CARD_SIZE

func button_colors(key: String) -> Array:
	if key in ["voice","campaign_voice","training_voice","start","skill","directive","power"]:
		return [Color("785532"),GOLD,Color("f7ead1")]
	if key in ["demolish","confirm","restart"]:
		return [Color("573c38"),RED,Color("f7ddd2")]
	if key in ["speed_branch","silent","campaign_silent","training_silent","repair"]:
		return [Color("28514d"),AQUA,TEXT]
	if key.begins_with("mnav_"):
		return [Color("203439"),EDGE,TEXT]
	if key.begins_with("mission_"):
		return [Color("253c3c"),AQUA,TEXT]
	return [Color("30484a"),Color("76938e"),TEXT]

func register_button(key: String, b: Button) -> void:
	var colors: Array = button_colors(key)
	var fill: Color = colors[0]
	var border: Color = colors[1]
	var foreground: Color = colors[2]
	var card := key.begins_with("mhome_") or b.has_meta("illustrated_map_card") or b.has_meta("illustrated_duel_card")
	var base: StyleBox = StyleBoxEmpty.new() if card else DossierSkin.button_style(DossierSkin.NORMAL,DossierSkin.panel_tint(fill))
	# Native hit targets use one local nine-sliced art style for interactive
	# states. Their margins never change; advance() changes the material only.
	for state: String in ["normal","hover","pressed","hover_pressed"]:
		b.add_theme_stylebox_override(state,base)
	var disabled: StyleBox = StyleBoxEmpty.new() if card else DossierSkin.button_style(DossierSkin.DISABLED)
	b.add_theme_stylebox_override("disabled",disabled)
	var focus := DossierSkin.button_style(DossierSkin.FOCUS)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus",focus)
	var caption := Color.TRANSPARENT if card else foreground
	for state: String in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
		b.add_theme_color_override(state,caption)
	b.add_theme_color_override("font_disabled_color",Color.TRANSPARENT if card else Color("84999a"))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	buttons_state[key] = {"button":b,"base":base,"fill":fill,"border":border,"hover":0.0,"press":0.0,"card":card}

func register_buttons(buttons: Dictionary) -> void:
	for key: String in buttons:
		if not buttons_state.has(key) or not is_instance_valid(buttons_state[key].button) or buttons_state[key].button != buttons[key]:
			register_button(key,buttons[key])

func transition_alpha() -> float:
	var t := clampf(transition,0,1)
	return t*t*(3.0-2.0*t)

func hover_amount(key: String) -> float:
	return float(buttons_state.get(key,{}).get("hover",0.0))

func press_amount(key: String) -> float:
	return float(buttons_state.get(key,{}).get("press",0.0))

func advance(dt: float, buttons: Dictionary, in_menu: bool, page: String) -> void:
	var delta := clampf(dt,0,0.10)
	if not reduced_motion:
		clock = fmod(clock+delta,10000.0)
	var next := "menu/"+page if in_menu else "match"
	if next != page_key:
		transition = 1.0 if page_key.is_empty() or reduced_motion else 0.0
		page_key = next
		stats.clear()
		stat_glow.clear()
		integrity_key = ""
	transition = 1.0 if reduced_motion else move_toward(transition,1.0,delta/TRANSITION_SECONDS)
	register_buttons(buttons)
	var blend := 1.0 if reduced_motion else 1.0-exp(-17.0*delta)
	for key: String in buttons:
		var b: Button = buttons[key]
		var record: Dictionary = buttons_state[key]
		var hover_goal := 1.0 if b.visible and not b.disabled and (b.is_hovered() or b.has_focus()) else 0.0
		var press_goal := 1.0 if b.visible and b.button_pressed else 0.0
		var old_hover: float = record.hover
		var old_press: float = record.press
		record.hover = lerpf(old_hover,hover_goal,blend)
		record.press = lerpf(old_press,press_goal,blend)
		if absf(record.hover-hover_goal) < 0.002:
			record.hover = hover_goal
		if absf(record.press-press_goal) < 0.002:
			record.press = press_goal
		var alpha := 1.0
		if in_menu and not key.begins_with("mnav_") and not record.card:
			alpha = 0.35+0.65*transition_alpha()
		if not is_equal_approx(b.self_modulate.a,alpha):
			b.self_modulate.a = alpha
		if record.card:
			continue
		if is_equal_approx(old_hover,record.hover) and is_equal_approx(old_press,record.press):
			continue
		var base: StyleBoxTexture = record.base
		var fill: Color = record.fill
		var outline: Color = record.border
		var active := GOLD if b.toggle_mode else outline
		fill = fill.lerp(Color("5a6050"),record.press*0.52 if b.toggle_mode else 0.0)
		fill = fill.lightened(record.hover*0.12).darkened(record.press*0.10 if not b.toggle_mode else 0.0)
		outline = outline.lerp(active,record.press).lerp(Color("f3d9a6"),record.hover*0.48)
		base.texture = DossierSkin.button_texture(record.hover,record.press)
		base.modulate_color = DossierSkin.panel_tint(fill).lerp(outline.lightened(0.45),record.hover*0.10)
		# Slice and content margins remain fixed at every interaction state.
	for key: String in stat_glow:
		stat_glow[key] = 0.0 if reduced_motion else move_toward(float(stat_glow[key]),0.0,delta*1.7)
	integrity_fill = integrity_goal if reduced_motion else lerpf(integrity_fill,integrity_goal,blend)

func update_stats(health: int, credits: int, wave: int, tower_id: String, integrity: float) -> void:
	var values := {"heart":health,"coin":credits,"wave":wave}
	for key: String in values:
		if stats.has(key) and stats[key] != values[key] and not reduced_motion:
			stat_glow[key] = 1.0
		stats[key] = values[key]
	integrity_goal = clampf(integrity,0,1)
	if tower_id != integrity_key or reduced_motion:
		integrity_fill = integrity_goal
		integrity_key = tower_id

func title(c: CanvasItem, at: Vector2, value: String, px: int, color: Color, width := -1.0, strong := false) -> void:
	var font: Font = bold if strong else ThemeDB.fallback_font
	c.draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,width,px,color)

func wrapped(c: CanvasItem, at: Vector2, value: String, px: int, color: Color, width: float, max_lines := 3) -> void:
	var line := ""
	var n := 0
	for word: String in value.split(" ",false):
		var next := word if line.is_empty() else line+" "+word
		if not line.is_empty() and ThemeDB.fallback_font.get_string_size(next,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > width:
			title(c,at+Vector2(0,n*(px+7)),line,px,color,width)
			n += 1
			if n >= max_lines:
				return
			line = word
		else:
			line = next
	if n < max_lines and not line.is_empty():
		title(c,at+Vector2(0,n*(px+7)),line,px,color,width)

func cover(c: CanvasItem, image: Texture2D, dst: Rect2, tint := Color.WHITE) -> void:
	if not image or dst.size.x <= 0 or dst.size.y <= 0:
		return
	var src_size := image.get_size()
	if src_size.x <= 0 or src_size.y <= 0:
		return
	var aspect := dst.size.x/dst.size.y
	var crop := Vector2(minf(src_size.x,src_size.y*aspect),minf(src_size.y,src_size.x/aspect))
	c.draw_texture_rect_region(image,dst,Rect2((src_size-crop)/2,crop),tint)

func map_image(id: String) -> Texture2D:
	if not textures.has(id):
		var path := "res://assets/art/maps/%s_backdrop.png" % id
		textures[id] = load(path) if ResourceLoader.exists(path) else null
	return textures[id]

func chamfer(rect: Rect2, corner: float) -> PackedVector2Array:
	var x := rect.position.x
	var y := rect.position.y
	var r := rect.end.x
	var b := rect.end.y
	return PackedVector2Array([Vector2(x+corner,y),Vector2(r-corner,y),Vector2(r,y+corner),Vector2(r,b-corner),Vector2(r-corner,b),Vector2(x+corner,b),Vector2(x,b-corner),Vector2(x,y+corner)])

func panel(c: CanvasItem, rect: Rect2, fill: Color, border: Color, corner := 8.0) -> void:
	var points := chamfer(rect,corner)
	var variant := "tag" if rect.size.y <= 46 else "card" if rect.size.y <= 320 else "panel"
	DossierSkin.draw_panel(c,rect,fill,variant)
	points.append(points[0])
	c.draw_polyline(points,border,1.5,true)

func fade_gradient(c: CanvasItem, area: Rect2, start: Color, finish: Color, steps := 12) -> void:
	for i: int in steps:
		var h := area.size.y/steps
		c.draw_rect(Rect2(area.position+Vector2(0,i*h),Vector2(area.size.x,h+0.5)),start.lerp(finish,float(i)/(steps-1)))

func draw_menu_frame(c: CanvasItem, backdrop: Texture2D, page: String, version: String) -> void:
	var frame := Rect2(0,-55,1600,800)
	c.draw_rect(frame,DEEP)
	var art := map_image("river") if not backdrop else backdrop
	cover(c,art,frame,Color("809b98"))
	c.draw_rect(frame,Color("0c1a21a8"))
	fade_gradient(c,frame,Color("0a141c66"),Color("0a141cdd"))
	for i: int in 18:
		var x := 38.0+fmod(i*173.0,1508.0)
		var y := -40.0+fmod(i*123.7+clock*(5.0+float(i%3)),760.0)
		if x > 105 and x < 1493:
			continue
		var light := 0.13+0.08*sin(i*2.7+clock*0.8)
		c.draw_circle(Vector2(x,y),1.2+0.35*(i%3),Color(GOLD,light))
	var shell := Rect2(110,-12,1380,730)
	panel(c,shell,Color("162a30ef"),Color("b8a47a9a"),14)
	panel(c,shell.grow(-6),Color(0,0,0,0),Color("8aa2a13b"),10)
	DossierSkin.draw_panel(c,Rect2(123,44,1354,61),Color("101f25cc"),"tag")
	c.draw_line(Vector2(148,106),Vector2(1450,106),Color("769a9688"),1,true)
	c.draw_rect(Rect2(150,104,72,3),GOLD)
	# Original abstract archive mark: diamond, signal dot and ring (not a flag).
	var center := Vector2(171,16)
	var shape := PackedVector2Array([center+Vector2(0,-20),center+Vector2(20,0),center+Vector2(0,20),center+Vector2(-20,0),center+Vector2(0,-20)])
	c.draw_polyline(shape,GOLD,2,true)
	c.draw_circle(center,5,AQUA)
	var glow := 0.6+0.35*sin(clock*1.6)
	c.draw_arc(center,10,0,TAU,32,Color(AQUA,glow),1.5,true)
	title(c,Vector2(207,18),"LAST DIRECTIVE",30,TEXT,-1,true)
	title(c,Vector2(207,38),"ПОСЛЕДНЯЯ ДИРЕКТИВА  /  АРХИВ СВЯЗНОГО",13,DIM)
	title(c,Vector2(1024,15),"v"+version+"  ·  HORIZON",19,GOLD,226,true)
	var sections := {"home":"ГЛАВНАЯ","quick":"БЫСТРЫЙ БОЙ","campaign":"КАМПАНИЯ","training":"ПОЛИГОН"}
	title(c,Vector2(1024,38),sections.get(page,"АРХИВ"),13,DIM,220)
	c.draw_line(Vector2(150,682),Vector2(1452,682),Color("5c7e8055"),1,true)
	title(c,Vector2(150,704),"LOCAL ARCHIVE    /    LD–09",12,DIM)
	title(c,Vector2(1200,704),"УПРАВЛЕНИЕ: МЫШЬ · ГОЛОС",12,DIM,250)

func draw_home(c: CanvasItem, done: int, total: int, trained: bool, buttons: Dictionary) -> void:
	title(c,Vector2(150,143),"СИГНАЛ ПОЛУЧЕН    /    ЗАПИСЬ 09",14,AQUA,-1,true)
	title(c,Vector2(150,190),"На другой стороне ещё ждут ответа.",39,TEXT,-1,true)
	title(c,Vector2(150,224),"Соберите историю по обрывкам эфира. Откройте архив. Отдайте последнюю директиву.",18,DIM,1015)
	var signal_box := Rect2(1118,124,332,112)
	panel(c,signal_box,Color("20383be8"),Color("7e999180"),7)
	title(c,signal_box.position+Vector2(15,22),"АРХИВ · СВЯЗЬ УСТАНОВЛЕНА",13,AQUA,305,true)
	var data := PackedVector2Array()
	for i: int in 48:
		var height := 7.0*sin(i*0.48+clock*2.0)+3.0*sin(i*2.1-clock)
		data.append(signal_box.position+Vector2(16.0+i*6.35,48.0+height))
	c.draw_polyline(data,Color("9cd7c89a"),1.8,true)
	title(c,signal_box.position+Vector2(15,94),"%02d / %02d   ·   МИССИЙ В АРХИВЕ" % [done,total],15,GOLD,305)
	var cards := [
		["Кампания","Четыре главы и ветка писем. Восстановите цепочку событий и откройте архив.", "%02d / %02d  ·  МИССИИ" % [done,total]],
		["Быстрый бой","Любая доступная карта, отдельная оборона или дуэль. Без сюжетных ограничений.","СВОБОДНЫЙ РЕЖИМ"],
		["Полигон","Безопасная практика с подсказками и свободным бюджетом.", "ЗАЧЁТ ПОЛУЧЕН" if trained else "ТРЕНИРОВКА"]
	]
	for i: int in cards.size():
		var key: String = "mhome_"+HOME_KEYS[i]
		var rect := Rect2(HOME_ORIGIN+Vector2(i*CARD_STRIDE,0),CARD_SIZE)
		var x := rect.position.x
		var skill := hover_amount(key)
		var pressed := press_amount(key)
		var highlight := EDGE.lerp(GOLD,skill)
		panel(c,rect.grow(3),Color("0d191e99"),Color(EDGE,0.3+skill*0.3),9)
		panel(c,rect,Color("233b3f").lightened(skill*0.065),highlight,8)
		var image_rect := Rect2(x+7,267,408,108)
		cover(c,map_image(CARD_MAPS[i]),image_rect,Color("b5c2b9").lightened(skill*0.15))
		fade_gradient(c,image_rect,Color("101b2060"),Color("112126c5"),8)
		var badge := Rect2(x+17,276,260,25)
		DossierSkin.draw_panel(c,badge,Color("12282ed9"),"tag")
		title(c,badge.position+Vector2(10,18),cards[i][2],13,AQUA,242,true)
		var mark := Rect2(x+382,278,23,23)
		c.draw_rect(mark,Color("101f24be"))
		title(c,mark.position+Vector2(4,17),"0%d" % (i+1),12,GOLD,20,true)
		title(c,Vector2(x+20,410),cards[i][0],28,TEXT,382,true)
		wrapped(c,Vector2(x+20,442),cards[i][1],18,DIM,382,3)
		var cta := Rect2(x+17,514,388,39)
		panel(c,cta,Color("365450").lerp(Color("74563a"),skill).darkened(pressed*0.12),GOLD if skill > 0.3 else Color("83aaa0"),5)
		var b: Button = buttons.get(key)
		title(c,cta.position+Vector2(15,26),b.text if b else "Открыть",18,TEXT,326,true)
		var tail := cta.position+Vector2(351+skill*4,20)
		c.draw_line(tail,tail+Vector2(18,0),GOLD,2,true)
		c.draw_polyline(PackedVector2Array([tail+Vector2(11,-6),tail+Vector2(18,0),tail+Vector2(11,6)]),GOLD,2,true)
	var progress := clampf(float(done)/maxi(1,total),0,1)
	title(c,Vector2(150,613),"АРХИВНАЯ ЛИНИЯ",13,DIM,-1,true)
	c.draw_rect(Rect2(150,627,1300,5),Color("466163"))
	c.draw_rect(Rect2(150,627,1300*progress,5),GOLD)
	for i: int in total+1:
		c.draw_circle(Vector2(150+1300*float(i)/maxi(1,total),629),3.2,GOLD if i <= done else EDGE)
	title(c,Vector2(150,660),"%d из %d миссий восстановлено" % [done,total],16,TEXT)
	title(c,Vector2(1030,660),"ПОЛИГОН ПРОЙДЕН" if trained else "ОТКРОЙТЕ ПОЛИГОН ДЛЯ ТРЕНИРОВКИ",13,AQUA,420)

func draw_mode_chrome(c: CanvasItem) -> void:
	panel(c,Rect2(228,162,1144,174),Color("18303488"),Color("73918a50"),8)
	c.draw_line(Vector2(230,371),Vector2(1370,371),Color("72968d44"),1,true)

func draw_menu_transition(c: CanvasItem) -> void:
	if transition < 1:
		c.draw_rect(Rect2(123,108,1354,568),Color(DEEP,0.56*(1.0-transition_alpha())))

func draw_match_frame(c: CanvasItem) -> void:
	c.draw_rect(Rect2(0,-55,1600,800),DEEP)
	DossierSkin.draw_panel(c,Rect2(0,-55,1600,55),Color("304a4c"),"tag")
	c.draw_rect(Rect2(0,-1,1600,1),Color("9eb3a4aa"))

func draw_side_panel(c: CanvasItem) -> void:
	var rect := Rect2(1280,0,320,720)
	c.draw_rect(rect,NIGHT)
	DossierSkin.draw_panel(c,rect,Color("293f42"),"panel")
	c.draw_rect(Rect2(1280,0,3,720),Color("ab9967"))
	c.draw_line(Vector2(1291,71),Vector2(1588,71),Color("77948e66"),1,true)
	c.draw_line(Vector2(1291,659),Vector2(1588,659),Color("77948e66"),1,true)

func draw_stat_plate(c: CanvasItem, id: String, left: int) -> void:
	var glow := float(stat_glow.get(id,0.0))
	var accent := AQUA if id == "heart" else GOLD
	var rect := Rect2(left-8,-49,137,43)
	panel(c,rect,Color("182a2e").lerp(Color("526d62"),glow*0.32),EDGE.lerp(accent,glow),5)
	c.draw_rect(Rect2(rect.position.x+7,rect.end.y-4,rect.size.x-14,2),Color(accent,0.2+0.65*glow))

func draw_match_transition(c: CanvasItem) -> void:
	if transition < 1:
		c.draw_rect(Rect2(0,0,1280,720),Color(DEEP,0.28*(1.0-transition_alpha())))
