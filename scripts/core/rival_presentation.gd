extends Node
## A second, read-only view of the actual arcade rival simulation.
## Reuses the same terrain/camera, GLB artwork and lighting as the player
## while keeping all figures independent of the Battle gameplay nodes.
const Diorama := preload("diorama.gd")
const Rival := preload("rival.gd")
const Enemy := preload("enemy.gd")
const Tower := preload("tower.gd")
const Dossier := preload("dossier_skin.gd")
const WORLD := Vector2(1280,720)
const ACCENT := Color("9bc9dc")
const GOLD := Color("f5d18d")
const TEXT := Color("f0ead8")
const DIM := Color("acc2c1")
const CARD_X := 1300.0
const CARD_Y := 225.0
const CARD_SIZE := Vector2(136,77)
const CARD_GAP := Vector2(8,5)

var board: SubViewport
var map_id := ""
var figures: Dictionary = {}
var latest: Dictionary = {}
var portraits: Dictionary = {}
var full_view := false
var visible_for_orders := false

func card_rect(index: int) -> Rect2:
	return Rect2(Vector2(CARD_X,CARD_Y)+Vector2(index % 2, floori(index / 2.0))*(CARD_SIZE+CARD_GAP),CARD_SIZE)

func portrait(code: String) -> Texture2D:
	if not portraits.has(code):
		var path := "res://assets/ui/dispatch/%s.png" % code.to_lower()
		portraits[code] = load(path) if ResourceLoader.exists(path) else null
	return portraits[code]

func reset() -> void:
	map_id = ""
	latest.clear()
	visible_for_orders = false
	full_view = false
	for record: Dictionary in figures.values():
		if is_instance_valid(record.node):
			record.node.free()
		if is_instance_valid(record.shadow):
			record.shadow.free()
	figures.clear()
	if is_instance_valid(board):
		board.free()
	board = null

func ready_board(id: String) -> void:
	if not is_instance_valid(board):
		board = Diorama.new()
		board.name = "RivalDiorama"
		add_child(board)
	if map_id != id:
		map_id = id
		board.change_map(id)

func model_for(code: String, is_tower: bool) -> Node3D:
	var model: Node3D = board.instance_for("towers/mg_nest_1" if is_tower else "enemies/"+Diorama.MODELS.get(code,"infantry"))
	if model:
		return model
	# Primitives mode also reflects exactly the real snapshot state. It uses
	# the game's normal low-cost silhouettes rather than colored dots.
	var proxy: Node2D
	if is_tower:
		proxy = Tower.new("mg_nest")
	else:
		proxy = Enemy.new(code)
	model = board.primitive(proxy)
	proxy.free()
	return model

func sync_figure(row: Dictionary, tower: bool, dt: float, effects: bool) -> void:
	var uid: int = row.id
	if not figures.has(uid):
		var model := model_for(String(row.get("code","I")),tower)
		var anchor := Node3D.new()
		anchor.name = "RivalTower" if tower else "RivalUnit"
		anchor.scale = Vector3.ONE*(1.0 if tower else Enemy.VISUAL_SCALE)
		anchor.add_child(model)
		board.stage.add_child(anchor,true)
		var size_m := 0.62 if tower else 0.40*Enemy.VISUAL_SCALE
		var shadow := MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = Vector2.ONE*size_m
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_texture = board.lighting.soft_disc
		material.albedo_color = Color(0.10,0.12,0.13,0.42)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.material = material
		shadow.mesh = mesh
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		board.stage.add_child(shadow)
		figures[uid] = {"node":anchor,"model":model,"shadow":shadow,"head":model.find_child("TurretHead*",true,false),"rotors":model.find_children("Rotor*","Node3D",true,false)}
	var record: Dictionary = figures[uid]
	var logical: Vector2 = row.position * WORLD
	var anchor: Node3D = record.node
	anchor.position = board.project_ground(logical)
	var shadow: MeshInstance3D = record.shadow
	shadow.position = anchor.position + Vector3(0,.026,0)
	if tower:
		if record.head and bool(row.get("flash",false)):
			var aim: Vector2 = (row.impact-row.position)*WORLD
			record.head.rotation.y = -aim.angle()
		return
	var direction: Vector2 = row.direction * WORLD
	if direction.length_squared() > 0.00001:
		anchor.rotation.y = -direction.angle()
	if effects:
		var model: Node3D = record.model
		model.position.y = 0.025*absf(sin(float(row.progress)*90.0+uid))
		for rotor: Node3D in record.rotors:
			rotor.rotate_y(dt*16.0)

func update_view(opponent: Variant, id: String, shown: bool, full: bool, dt: float, simulation_time: float, effects: bool, render_scale := 1.0) -> void:
	visible_for_orders = shown and opponent != null
	full_view = full and visible_for_orders
	if not visible_for_orders:
		if is_instance_valid(board):
			board.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	ready_board(id)
	board.effects_enabled = effects
	board.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	if board.has_method("resize_render"):
		board.call("resize_render",render_scale if full_view else 0.50)
	latest = opponent.snapshot()
	var alive := {}
	for row: Dictionary in latest.units:
		alive[row.id] = true
		sync_figure(row,false,dt,effects)
	for row: Dictionary in latest.buildings:
		alive[row.id] = true
		sync_figure(row,true,dt,effects)
	for uid: int in figures.keys():
		if not alive.has(uid):
			figures[uid].node.free()
			figures[uid].shadow.free()
			figures.erase(uid)
	board.lighting.advance(dt,effects and not board.primitives,simulation_time)
	board.landscape.update_time(board.lighting.phase_weights)

func point_on(rect: Rect2, normalized: Vector2) -> Vector2:
	return rect.position + board.screen_point(normalized*WORLD) * (rect.size/WORLD)

func draw_map(c: CanvasItem, rect: Rect2, full := false) -> void:
	if not is_instance_valid(board) or latest.is_empty():
		return
	c.draw_rect(rect,Color("13292f"))
	# A cooler grade differentiates the sibling board without changing the map art.
	c.draw_texture_rect(board.get_texture(),rect,false,Color("d8e6ee"))
	var ratio := rect.size.x/WORLD.x
	# Labels and health meters use model centers in the shared oblique projection.
	var road: PackedVector2Array = latest.road
	var base := point_on(rect,road[-1])
	var entry := point_on(rect,road[0])
	for path: PackedVector2Array in latest.get("roads",[road]):
		c.draw_circle(point_on(rect,path[0]),6*ratio,ACCENT)
		c.draw_circle(point_on(rect,path[-1]),8*ratio,GOLD)
	if full:
		c.draw_string(ThemeDB.fallback_font,base+Vector2(-50,-13),"ШТАБ ИИ",HORIZONTAL_ALIGNMENT_LEFT,110,15,GOLD)
		c.draw_string(ThemeDB.fallback_font,entry+Vector2(-26,-13),"ВХОД",HORIZONTAL_ALIGNMENT_LEFT,70,15,ACCENT)
	for site: Vector2 in latest.sites:
		var occupied := false
		for row: Dictionary in latest.buildings:
			if row.position == site:
				occupied = true
				break
		var p := point_on(rect,site)
		if occupied:
			var tex := Dossier.pad_texture("occupied")
			c.draw_texture_rect(tex,Rect2(p-Vector2(22,13)*ratio,Vector2(44,26)*ratio),false,Color(ACCENT,0.64))
		else:
			c.draw_circle(p,maxf(1,2.4*ratio),Color(ACCENT,.55),true,-1,true)
	for row: Dictionary in latest.buildings:
		var p := point_on(rect,row.position)
		if bool(row.flash):
			var q := point_on(rect,row.impact)
			c.draw_line(p-Vector2(0,14)*ratio,q-Vector2(0,10)*ratio,Color("f2d394cc"),maxf(1,2.1*ratio),true)
	var occupied_bars: Array[Rect2] = []
	for row: Dictionary in latest.units:
		var p := point_on(rect,row.position)
		var health := clampf(float(row.health)/maxi(1,int(row.max_health)),0,1)
		if full:
			var bar := Rect2(p+Vector2(-12,-34)*Enemy.VISUAL_SCALE,Vector2(24,5)*Enemy.VISUAL_SCALE)
			# Closely spaced live squads must not make their health strips unreadable.
			var overlaps := false
			for prior: Rect2 in occupied_bars:
				if prior.grow(2).intersects(bar):
					overlaps = true
					break
			if not overlaps:
				occupied_bars.append(bar)
				c.draw_rect(bar,Color("10252b"))
				c.draw_rect(Rect2(bar.position+Vector2(1,1),Vector2((bar.size.x-2)*health,bar.size.y-2)),GOLD if row.flash > 0 else ACCENT)
				if int(row.get("shield",0)) > 0:
					c.draw_line(bar.position+Vector2(0,-2),bar.position+Vector2(bar.size.x*clampf(float(row.shield)/95.0,0.0,1.0),-2),Color("8cdce4"),1.5)
		else:
			c.draw_circle(p,(2.8*ratio+1)*Enemy.VISUAL_SCALE,Color("f5cc8d"))

func draw_card(c: CanvasItem, ui: RefCounted, b: Button, code: String, index: int, affordable: bool) -> void:
	var rect := card_rect(index)
	var hover: float = ui.hover_amount("send"+code)
	var selected := hover > 0.15 and not b.disabled
	var fill := Color("273e41").lightened(hover*0.16) if not b.disabled else Color("1d2c30")
	Dossier.draw_panel(c,rect,fill,"card")
	c.draw_rect(rect.grow(-1),GOLD if selected else Color("62827f85"),false,1.4)
	var image := portrait(code)
	if image:
		c.draw_texture_rect(image,Rect2(rect.position+Vector2(5,9),Vector2(48,48)),false,Color.WHITE if not b.disabled else Color("b0b8b8"))
	var font := ThemeDB.fallback_font
	var color := TEXT if not b.disabled else Color("b5c5c6")
	c.draw_string(font,rect.position+Vector2(56,21),Rival.NAMES[code],HORIZONTAL_ALIGNMENT_LEFT,78,13,color)
	c.draw_string(font,rect.position+Vector2(56,39),"%d кр." % Rival.COST[code],HORIZONTAL_ALIGNMENT_LEFT,78,14,GOLD if affordable else Color("e49d87"))
	c.draw_string(font,rect.position+Vector2(7,66),Rival.ROLES[code],HORIZONTAL_ALIGNMENT_CENTER,122,12,DIM)
