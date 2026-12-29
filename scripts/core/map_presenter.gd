extends RefCounted
## Pure, local-only cartographic presentation for the fictional game.
## All positions are in the same canvas coordinate system as the native buttons.

const DossierSkin := preload("res://scripts/core/dossier_skin.gd")
const Battle := preload("res://scripts/core/battle.gd")

const PANEL := Rect2(228,162,1144,174)
const CARD_ORIGIN := Vector2(242,165)
const CARD_SIZE := Vector2(148,78)
const CARD_GAP := Vector2(9,8)
const CARD_COLUMNS := 5
const DETAIL_RECT := Rect2(1034,165,326,164)
const FIELD_RECT := Rect2(0,0,1280,720)
const NIGHT := Color("10252b")
const DARK := Color("122e35")
const TEXT := Color("f0ead8")
const DIM := Color("a6c1bd")
const GOLD := Color("e9be78")
const AQUA := Color("a7ded0")
const REPAIR := Color("ffd086")
const RUIN := Color("ee9b85")
const EDGE := Color("66867f")
const WORLD_SIZE := Vector2(1280,720)
# Each world's existing illustrated ground texture and actual route are used in
# miniature; these captions describe its fictional visual setting.
const THEMES := {
	"river":["Речная долина",Color("72a68c")],
	"port":["Причалы и доки",Color("78abb7")],
	"canyon":["Песчаные скалы",Color("d4a36f")],
	"tundra":["Северные льды",Color("bad9e3")],
	"marsh":["Камыши и топи",Color("93b7a4")],
	"forest":["Лесные тропы",Color("87ad77")],
	"station":["Забытая линия",Color("b1b8c2")],
	"quarry":["Каменистая долина",Color("c7b59a")],
	"islands":["Цепь островов",Color("83c3be")],
	"ridge":["Горные склоны",Color("a7bac9")]
}

var texture_cache: Dictionary = {}
var title_font: FontVariation

func _init() -> void:
	title_font = FontVariation.new()
	title_font.base_font = ThemeDB.fallback_font
	title_font.variation_embolden = 0.24

func card_rect(index: int) -> Rect2:
	return Rect2(CARD_ORIGIN + Vector2(index % CARD_COLUMNS, floori(index / float(CARD_COLUMNS))) * (CARD_SIZE + CARD_GAP), CARD_SIZE)

func theme_name(id: String) -> String:
	return THEMES.get(id,["Неизвестный регион",EDGE])[0]

func theme_color(id: String) -> Color:
	return THEMES.get(id,["Неизвестный регион",EDGE])[1]

func map_texture(id: String) -> Texture2D:
	if not texture_cache.has(id):
		var path := "res://assets/art/maps/%s_backdrop.png" % id
		texture_cache[id] = load(path) if ResourceLoader.exists(path) else null
	return texture_cache[id]

func waves_label(count: int) -> String:
	if count % 100 >= 11 and count % 100 <= 14:
		return "%d волн" % count
	if count % 10 == 1:
		return "%d волна" % count
	if count % 10 >= 2 and count % 10 <= 4:
		return "%d волны" % count
	return "%d волн" % count

func configure_buttons(buttons: Dictionary, maps: Dictionary, wave_limits: Dictionary, _slots: Dictionary) -> void:
	var index := 0
	for id: String in maps:
		var value: Button = buttons.get(id)
		if value:
			var rect := card_rect(index)
			value.position = rect.position
			value.size = rect.size
			value.set_meta("illustrated_map_card",true)
			# Visible captions are painted on the canvas. Native text and tooltip
			# deliberately remain for keyboard focus and accessibility.
			value.tooltip_text = "%s · %s · %s · %d маршрута · %d позиций" % [maps[id],theme_name(id),waves_label(int(wave_limits.get(id,12))),Battle.routes_for_map(id).size(),Battle.build_slots(id).size()]
		index += 1

func preview_id(buttons: Dictionary, maps: Dictionary, chosen: String) -> String:
	for id: String in maps:
		var b: Button = buttons.get(id)
		if b and b.visible and not b.disabled and b.is_hovered():
			return id
	for id: String in maps:
		var b: Button = buttons.get(id)
		if b and b.visible and not b.disabled and b.has_focus():
			return id
	return chosen if maps.has(chosen) else String(maps.keys()[0])

func text(c: CanvasItem, at: Vector2, value: String, px: int, color: Color, width := -1.0, bold := false, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font: Font = title_font if bold else ThemeDB.fallback_font
	c.draw_string(font,at,value,alignment,width,px,color)

func chamfer(rect: Rect2, d: float) -> PackedVector2Array:
	var p := rect.position
	var r := rect.end
	return PackedVector2Array([p+Vector2(d,0),Vector2(r.x-d,p.y),Vector2(r.x,p.y+d),Vector2(r.x,r.y-d),r-Vector2(d,0),Vector2(p.x+d,r.y),Vector2(p.x,r.y-d),Vector2(p.x,p.y+d)])

func panel(c: CanvasItem, rect: Rect2, fill: Color, border: Color, thickness := 1.0, corner := 5.0) -> void:
	var corners := chamfer(rect,corner)
	DossierSkin.draw_panel(c,rect,fill,"tag" if rect.size.y <= 35 else "card")
	corners.append(corners[0])
	c.draw_polyline(corners,border,thickness,true)

func diamond(center: Vector2, radius: Vector2) -> PackedVector2Array:
	return PackedVector2Array([center+Vector2(0,-radius.y),center+Vector2(radius.x,0),center+Vector2(0,radius.y),center-Vector2(radius.x,0)])

# Affine miniature: the top is an illustrated map plane, the front and right
# have a dark solid edge. Route and sites use the same normalized map projection.
func miniature_top(rect: Rect2) -> PackedVector2Array:
	var skew := clampf(rect.size.x*0.047,4,14)
	var depth := clampf(rect.size.y*0.08,4,10)
	var p := rect.position
	var r := rect.end
	return PackedVector2Array([
		p+Vector2(skew+2,1.0),Vector2(r.x-2,p.y+1),
		Vector2(r.x-2-skew,r.y-depth),Vector2(p.x+2,r.y-depth)
	])

func miniature_point(rect: Rect2, world: Vector2) -> Vector2:
	var vertices := miniature_top(rect)
	return vertices[0] + (vertices[1]-vertices[0])*(world.x/WORLD_SIZE.x) + (vertices[3]-vertices[0])*(world.y/WORLD_SIZE.y)

func draw_miniature(c: CanvasItem, id: String, rect: Rect2, routes: Array, slots: Dictionary, emphasized := false) -> void:
	var verts := miniature_top(rect)
	var thickness := clampf(rect.size.y*0.06,3,7)
	var down := Vector2(0,thickness)
	var accent := theme_color(id)
	var shadow := PackedVector2Array([verts[0]+down+Vector2(2,2),verts[1]+down+Vector2(2,2),verts[2]+down+Vector2(2,2),verts[3]+down+Vector2(2,2)])
	c.draw_colored_polygon(shadow,Color("080f14ab"))
	c.draw_colored_polygon(PackedVector2Array([verts[3],verts[2],verts[2]+down,verts[3]+down]),accent.darkened(0.61))
	c.draw_colored_polygon(PackedVector2Array([verts[1],verts[2],verts[2]+down,verts[1]+down]),accent.darkened(0.75))
	var texture := map_texture(id)
	if texture:
		var uv := PackedVector2Array([Vector2.ZERO,Vector2(1,0),Vector2.ONE,Vector2(0,1)])
		# This is a genuine textured parallelogram, not a crop of the old text list.
		var tint := Color.WHITE if emphasized else Color("c6d3c7")
		c.draw_polygon(verts,PackedColorArray([tint]),uv,texture)
	else:
		c.draw_colored_polygon(verts,accent.darkened(0.25))
	for lane: int in routes.size():
		var route_line := PackedVector2Array()
		for point: Vector2 in routes[lane]:
			route_line.append(miniature_point(rect,point))
		if route_line.size() >= 2:
			c.draw_polyline(route_line,Color("203237ec"),4.2 if emphasized else 2.8,true)
			var tint := GOLD if lane==0 else AQUA
			c.draw_polyline(route_line,tint,2.1 if emphasized else 1.3,true)
			c.draw_circle(route_line[0],3.1 if emphasized else 1.8,tint)
			c.draw_colored_polygon(diamond(route_line[-1],Vector2.ONE*(4 if emphasized else 2.4)),TEXT)
	for point: Vector2 in slots.values():
		var marker := miniature_point(rect,point)
		var d := Vector2(3.2,2.3) if emphasized else Vector2(2.0,1.6)
		var shape := diamond(marker,d)
		c.draw_colored_polygon(shape,Color("263b42"))
		shape.append(shape[0])
		c.draw_polyline(shape,accent.lightened(0.35),1.0,true)
	verts.append(verts[0])
	c.draw_polyline(verts,Color(accent,0.88),0.9,true)

func draw_map_selector(c: CanvasItem, ui: RefCounted, buttons: Dictionary, maps: Dictionary, chosen: String, _routes: Dictionary, slots: Dictionary, limits: Dictionary) -> void:
	var index := 0
	var preview := preview_id(buttons,maps,chosen)
	for id: String in maps:
		var rect := card_rect(index)
		var b: Button = buttons.get(id)
		var hover: float = ui.hover_amount(id)
		var active := id == chosen
		var focused := id == preview
		var accent := theme_color(id)
		var edge := GOLD if active else accent.lerp(GOLD,hover*0.80) if focused else Color("5b817e")
		var fill := Color("28484b") if active else Color("18363a").lightened(hover*0.12)
		panel(c,rect,fill,edge,2.0 if active else 1.0,6.0)
		var picture := Rect2(rect.position+Vector2(5,3),Vector2(rect.size.x-10,46))
		draw_miniature(c,id,picture,Battle.routes_for_map(id),slots[id],active or focused)
		c.draw_rect(Rect2(rect.position+Vector2(5,51),Vector2(3,19)),accent)
		text(c,rect.position+Vector2(11,65),String(maps[id]),15,TEXT,99.0,true)
		var tag := Rect2(rect.position+Vector2(110,52),Vector2(32,19))
		DossierSkin.draw_panel(c,tag,Color("0d252be9"),"tag")
		text(c,tag.position+Vector2(0,14),"%d в." % int(limits.get(id,12)),12,GOLD,32.0,false,HORIZONTAL_ALIGNMENT_CENTER)
		if active:
			# Non-color-only selected state.
			var a := rect.position+Vector2(12,9)
			c.draw_circle(a,7,Color("213135ef"))
			c.draw_polyline(PackedVector2Array([a+Vector2(-3,0),a+Vector2(-1,3),a+Vector2(4,-3)]),GOLD,2.0,true)
		index += 1
	var details := DETAIL_RECT
	var accent := theme_color(preview)
	panel(c,details,Color("193237"),accent,1.4,8.0)
	var selected_badge := "ВЫБРАНА" if preview == chosen else "ПРОСМОТР"
	text(c,details.position+Vector2(12,20),String(maps[preview]),18,TEXT,190.0,true)
	text(c,details.position+Vector2(215,20),selected_badge,11,GOLD if preview == chosen else AQUA,100.0,true,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_miniature(c,preview,Rect2(details.position+Vector2(9,26),Vector2(details.size.x-18,98)),Battle.routes_for_map(preview),slots[preview],true)
	c.draw_line(details.position+Vector2(12,128),details.position+Vector2(314,128),Color("7d9c9666"),1)
	text(c,details.position+Vector2(12,145),theme_name(preview),14,DIM,180.0)
	text(c,details.position+Vector2(192,145),"%d пути · %d поз." % [Battle.routes_for_map(preview).size(),Battle.build_slots(preview).size()],13,GOLD,122.0,true,HORIZONTAL_ALIGNMENT_RIGHT)
	text(c,details.position+Vector2(12,158),"%s · выберите карту" % waves_label(int(limits.get(preview,12))) if preview != chosen else "%s · карта выбрана" % waves_label(int(limits.get(preview,12))),11,Color("92b6b0"),300.0)

# Build location visuals are only indicators. Selection and construction remain
# the Battle node's existing, independently tested logical slot operations.
func slot_state(integrity: int, capacity: int) -> String:
	if integrity < 0:
		return "free"
	if integrity == 0:
		return "ruin"
	if integrity < capacity:
		return "repair"
	return "occupied"

func state_color(state: String) -> Color:
	match state:
		"ruin": return RUIN
		"repair": return REPAIR
		"occupied": return AQUA
		_: return Color("c0ddd0")

func state_caption(state: String, level: int, integrity: int, capacity: int) -> String:
	match state:
		"ruin": return "РАЗРУШЕНО"
		"repair": return "РЕМОНТ · %d%%" % roundi(clampf(float(integrity)/maxi(1,capacity),0,1)*100)
		"occupied": return "ЗАНЯТО · УР. %d" % level
		_: return "СВОБОДНО"

func pad_polygon(center: Vector2, radius: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in 6:
		var angle := TAU*float(i)/6.0
		points.append(center+Vector2(cos(angle)*radius.x,sin(angle)*radius.y))
	return points

func label_rect(center: Vector2, name: String, state_text: String) -> Rect2:
	var title_width := title_font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
	var sub_width := ThemeDB.fallback_font.get_string_size(state_text,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x
	var width := clampf(maxf(title_width,sub_width)+22.0,94,152)
	var top := center.y+22.0
	return Rect2(clampf(center.x-width/2.0,FIELD_RECT.position.x+5,FIELD_RECT.end.x-width-5),clampf(top,FIELD_RECT.position.y+2,FIELD_RECT.end.y-35),width,32)

func draw_slot(c: CanvasItem, p: Vector2, marker: Vector2, name: String, integrity: int, capacity: int, level: int, selected: bool, hovering: bool, aiming: bool, ghost: bool, clock: float, animate: bool) -> void:
	var state := slot_state(integrity,capacity)
	var color := state_color(state)
	var highlight := GOLD if selected else color.lightened(0.18) if hovering else color
	# A route point is a small distinct dot, not the build pad. An unobtrusive
	# connector shows its associated pad only while that position is highlighted.
	var route_alpha := 0.96 if aiming or selected else 0.30
	if p.distance_to(marker) > 30 and (aiming or selected):
		c.draw_dashed_line(p,marker,Color(highlight,0.36 if aiming else 0.24),1.4,8,true)
	c.draw_circle(marker,6,Color("122833a6"))
	c.draw_arc(marker,9,0,TAU,24,Color(highlight,route_alpha),1.4,true)
	c.draw_colored_polygon(diamond(marker,Vector2(3.5,3.0)),Color(highlight,route_alpha))

	# Generated art is transparent around existing models and ghost centers.
	var pad_rect := Rect2(p-Vector2(39.4,22.2),Vector2(78.8,49.2))
	c.draw_texture_rect(DossierSkin.pad_texture("occupied" if state == "free" and ghost else state),pad_rect,false)
	if selected or hovering:
		var pulse := 0.80+0.12*sin(clock*2.7) if animate and selected else 0.92
		c.draw_texture_rect(DossierSkin.pad_texture("selected"),pad_rect,false,Color(1,1,1,pulse))

	var state_text := state_caption(state,level,integrity,capacity)
	var label := label_rect(p,name,state_text)
	c.draw_line(p+Vector2(0,19),Vector2(clampf(p.x,label.position.x+8,label.end.x-8),label.position.y),Color(highlight,0.7),1.2,true)
	panel(c,label,Color("142d33ee"),highlight if selected or hovering else Color(color,0.60),1.5 if selected else 1.0,4)
	c.draw_rect(Rect2(label.position+Vector2(4,5),Vector2(3,22)),color)
	text(c,label.position+Vector2(9,13),name,15,TEXT,label.size.x-17.0,true,HORIZONTAL_ALIGNMENT_CENTER)
	text(c,label.position+Vector2(10,27),state_text,11,color,label.size.x-19.0,false,HORIZONTAL_ALIGNMENT_CENTER)
