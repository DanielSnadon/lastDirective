extends SubViewport

const Tower := preload("tower.gd")
const Enemy := preload("enemy.gd")
const RegionalLighting := preload("lighting.gd")
const TerrainBoard := preload("terrain_board.gd")
const Maps := preload("battle.gd")
const CAMERA_PITCH := 39.0
const CAMERA_YAW := 18.0
const CAMERA_SPAN := 9.24
const BOARD_PIXELS := Vector2(1280,720)
const MAX_RENDER_SCALE := 2.4
const MODELS := {"I":"infantry","B":"apc","T":"tank","D":"drone",
	"S":"runner","H":"heavy","C":"shade","V":"shield","R":"spark","M":"moth","X":"colossus","Y":"obelisk","Z":"raven","Q":"mirage"}
var primitives := "--primitives" in OS.get_cmdline_user_args()
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var fill := DirectionalLight3D.new()
var rim := DirectionalLight3D.new()
var world_light := WorldEnvironment.new()
var accent_light := OmniLight3D.new()
var lighting := RegionalLighting.new()
var effects_enabled := true
var inclined := false
var backdrop: Texture2D
var stage := Node3D.new()
var terrain: Node3D
var landscape := TerrainBoard.new()
var view_matrix := Transform2D.IDENTITY
var view_inverse := Transform2D.IDENTITY
var render_scale := 1.0
var shadow_material: StandardMaterial3D
var library := {}
var figures := {}

func _ready() -> void:
	size = Vector2i(BOARD_PIXELS)
	# Render directly at the window’s physical resolution rather than scaling a
	# fixed 1280x720 picture. AA smooths model silhouettes in Compatibility.
	msaa_3d = Viewport.MSAA_2X if not primitives else Viewport.MSAA_DISABLED
	transparent_bg = true
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = CAMERA_SPAN
	camera.far = 60.0
	stage.add_child(camera)
	configure_camera()
	# One stable directional shadow source, ambient sky, opposite fill and rim.
	# No shadow-casting point lights or costly post effects in Compatibility.
	world_light.environment = Environment.new()
	world_light.environment.background_mode = Environment.BG_CLEAR_COLOR
	stage.add_child(world_light)
	sun.shadow_enabled = not primitives
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 35.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 0.84
	sun.shadow_opacity = 0.65
	stage.add_child(sun)
	stage.add_child(fill)
	stage.add_child(rim)
	accent_light.omni_range = 1.6
	accent_light.omni_attenuation = 1.65
	accent_light.shadow_enabled = false
	accent_light.visible = false
	stage.add_child(accent_light)
	lighting.configure("river",sun,fill,rim,world_light.environment)

func instance_for(key: String) -> Node3D:
	if primitives:
		return null
	if not library.has(key):
		var path := "res://assets/art/%s.glb" % key
		library[key] = load(path) if ResourceLoader.exists(path) else null
	var packed: PackedScene = library[key]
	if not packed:
		return null
	return packed.instantiate() as Node3D

func change_map(id: String) -> void:
	if is_instance_valid(terrain):
		terrain.free()
	terrain = null
	configure_camera()
	lighting.configure(id,sun,fill,rim,world_light.environment)
	lighting.advance(0.0,effects_enabled and not primitives)
	accent_light.visible = false
	var path := "res://assets/art/maps/%s_backdrop.png" % id
	backdrop = load(path) if ResourceLoader.exists(path) else null
	terrain = landscape.create(id,backdrop,Maps.routes_for_map(id),Maps.build_slots(id),primitives)
	stage.add_child(terrain)
	landscape.update_time(lighting.phase_weights)

func configure_camera() -> void:
	inclined = true
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CAMERA_SPAN
	# A fixed oblique view leaves a margin for visible tabletop sidewalls,
	# top briefing and bottom radio/task UI. Every map uses the same camera.
	camera.rotation_degrees = Vector3(-CAMERA_PITCH,CAMERA_YAW,0)
	camera.position = Vector3(6.4,0,3.6) + camera.basis.z * 18.0
	camera.make_current()
	var o := world_to_screen(Vector3.ZERO)
	var x := (world_to_screen(Vector3(12.8,0,0))-o)/BOARD_PIXELS.x
	var y := (world_to_screen(Vector3(0,0,7.2))-o)/BOARD_PIXELS.y
	view_matrix = Transform2D(x,y,o)
	view_inverse = view_matrix.affine_inverse()

func resize_render(value: float) -> void:
	# Lower-resolution layouts keep the original crisp, supersampled board.
	# 4K 16:9 displays use 3072x1728 native board texels at the existing 2.4x
	# UI layout scale; cap the target to avoid giant off-screen allocations.
	render_scale = clampf(value,1.0,MAX_RENDER_SCALE)
	var target := Vector2i(roundi(BOARD_PIXELS.x*render_scale),roundi(BOARD_PIXELS.y*render_scale))
	if size != target:
		size = target
		if is_inside_tree() and camera.is_inside_tree():
			configure_camera()

func world_to_screen(point: Vector3) -> Vector2:
	# Godot's raw unproject result lives in native SubViewport pixels. All
	# board interaction and canvas art instead use stable logical pixels.
	return camera.unproject_position(point)*BOARD_PIXELS/Vector2(size)

func board_transform() -> Transform2D:
	return view_matrix

func screen_point(point: Vector2) -> Vector2:
	return view_matrix*point

func logical_point(point: Vector2) -> Vector2:
	return view_inverse*point


# Main's custom 2D draw uses these three layers. The HUD is drawn afterwards,
# so dimming and the atmospheric palette never touch controls or text.
func draw_ground_lighting(canvas: CanvasItem) -> void:
	lighting.draw_ground(canvas,0.42)

func draw_contact_shadows(canvas: CanvasItem, units: Array, shift: Vector2) -> void:
	lighting.draw_shadows(canvas,units,shift)

func draw_atmosphere(canvas: CanvasItem) -> void:
	lighting.draw_air(canvas)

func day_phase_label() -> String:
	return lighting.phase_label()


func part(parent: Node3D, size_m: Vector3, offset: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size_m
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var block := MeshInstance3D.new()
	block.mesh = mesh
	block.position = offset
	parent.add_child(block)

func primitive(unit: Node2D) -> Node3D:
	var body := Node3D.new()
	body.name = "Primitive"
	var dark := Color("253633")
	var brass := Color("ffce66")
	if unit is Tower:
		part(body,Vector3(0.48,0.12,0.48),Vector3(0,0.06,0),dark)
		var head := Node3D.new()
		head.name = "TurretHead"
		body.add_child(head)
		part(head,Vector3(0.32,0.13,0.32),Vector3(0,0.19,0),Color("83984b"))
		match unit.kind:
			"radar_tower":
				part(head,Vector3(0.09,0.12,0.53),Vector3(0,0.32,0),brass)
			"aa_gun":
				for z: float in [-0.08,0.08]:
					part(head,Vector3(0.35,0.06,0.05),Vector3(0.2,0.29,z),brass)
			_:
				var length := 0.44 if unit.kind == "at_gun" else 0.3
				var width := 0.16 if unit.kind == "mortar" else 0.07
				part(head,Vector3(length,0.09,width),Vector3(length/2,0.3,0),brass)
		for i: int in unit.profile.level:
			part(body,Vector3(0.045,0.03,0.07),Vector3(-0.09+i*0.09,0.14,0.2),brass)
	else:
		if unit.kind in ["S","H","C","V","R","M","X","Y","Z","Q"]:
			variant_primitive(body,unit.kind)
			return body
		var length: float = {"I":0.17,"B":0.32,"T":0.41,"D":0.23}.get(unit.base_kind,0.3)
		part(body,Vector3(length,0.14,0.2),Vector3(0,0.07,0),Color("c3442a"))
		if unit.base_kind in ["T","B"]:
			part(body,Vector3(length*0.76,0.04,0.17),Vector3(0,0.16,0),Color("823629"))
			for side: int in [-1,1]:
				part(body,Vector3(length*0.85,0.09,0.04),Vector3(0,0.07,side*0.11),dark)
			part(body,Vector3(0.055,0.025,0.105),Vector3(-length*0.24,0.19,0),Color("d89b66"))
		if unit.base_kind == "D":
			part(body,Vector3(0.08,0.05,0.45),Vector3(0,0.19,0),dark)
		elif unit.base_kind == "T":
			part(body,Vector3(0.32,0.1,0.09),Vector3(0.1,0.2,0),dark)
		else:
			part(body,Vector3(0.06,0.05,0.12),Vector3(length/4,0.2,0),dark)
	return body

# Lightweight fallback silhouettes for the new arcade figures. Normal rendering
# loads their individual textured GLB assets and never overrides their materials.
func variant_primitive(body: Node3D, kind: String) -> void:
	var graphite := Color("405054")
	match kind:
		"S":
			for side: int in [-1,1]:
				part(body,Vector3(.09,.24,.07),Vector3(side*.08,.12,side*.075),graphite)
				part(body,Vector3(.07,.18,.07),Vector3(-side*.045,.32,side*.15),Color("b97949"))
			part(body,Vector3(.18,.22,.21),Vector3(0,.31,0),Color("b97949"))
			part(body,Vector3(.17,.17,.17),Vector3(.03,.49,0),Color("d9b670"))
			part(body,Vector3(.10,.10,.08),Vector3(-.03,.60,0),Color("d9b670"))
			part(body,Vector3(.26,.06,.10),Vector3(-.22,.37,.06),Color("b94b32"))
		"R":
			# Spark is a low four-foot crystalline crawler, not a runner recolor.
			part(body,Vector3(.43,.16,.29),Vector3(0,.17,0),graphite)
			for side: int in [-1,1]:
				for x: float in [-.15,.12]:
					part(body,Vector3(.18,.10,.12),Vector3(x,.06,side*.22),Color("ca8d50"))
			part(body,Vector3(.19,.36,.23),Vector3(-.05,.37,0),Color("e9dc7c"))
			part(body,Vector3(.12,.12,.12),Vector3(.22,.20,0),Color("e9dc7c"))
		"H":
			# Four feet, stacked cube and shoulder plates even in low-cost mode.
			part(body,Vector3(.65,.20,.40),Vector3(0,.19,0),Color("5f6b80"))
			part(body,Vector3(.43,.19,.37),Vector3(-.055,.31,0),Color("aa9cbe"))
			for side: int in [-1,1]:
				for x: float in [-.19,.18]:
					part(body,Vector3(.28,.15,.17),Vector3(x,.08,side*.23),graphite)
				part(body,Vector3(.38,.17,.16),Vector3(-.075,.34,side*.19),Color("aa9cbe"))
			part(body,Vector3(.16,.16,.18),Vector3(-.08,.48,0),Color("f7ba77"))
		"V":
			part(body,Vector3(.43,.15,.32),Vector3(-.08,.08,0),graphite)
			part(body,Vector3(.46,.22,.34),Vector3(-.08,.20,0),Color("5b897d"))
			part(body,Vector3(.075,.57,.45),Vector3(.22,.34,0),Color("d3a85e"))
			part(body,Vector3(.06,.37,.30),Vector3(.27,.34,0),Color("5b897d"))
			part(body,Vector3(.045,.22,.17),Vector3(.31,.34,0),Color("bff7d4"))
		"C":
			part(body,Vector3(.52,.12,.16),Vector3(0,.45,0),Color("2f6d79"))
			for side: int in [-1,1]:
				part(body,Vector3(.32,.055,.085),Vector3(-.21,.45,side*.23),Color("76b5bb"))
				part(body,Vector3(.11,.055,.13),Vector3(-.06,.45,side*.14),Color("244452"))
			part(body,Vector3(.11,.055,.11),Vector3(.26,.49,0),Color("95f4ef"))
		"M":
			part(body,Vector3(.37,.13,.18),Vector3(0,.5,0),Color("4a4b64"))
			for side: int in [-1,1]:
				for x: float in [-.13,.13]:
					part(body,Vector3(.22,.085,.31),Vector3(x,.51,side*.27),Color("a9b5ca"))
					part(body,Vector3(.09,.06,.09),Vector3(x,.57,side*.35),Color("e0c3f6"))
			part(body,Vector3(.19,.15,.16),Vector3(.09,.55,0),Color("e0c3f6"))
		"Y":
			part(body,Vector3(.60,.17,.51),Vector3(0,.09,0),graphite)
			part(body,Vector3(.36,.79,.34),Vector3(0,.55,0),Color("758f9b"))
			part(body,Vector3(.10,.30,.15),Vector3(.22,.72,0),Color("72efcd"))
		"Z":
			part(body,Vector3(.54,.18,.26),Vector3(0,.70,0),Color("323f64"))
			for side: int in [-1,1]:
				part(body,Vector3(.31,.09,.44),Vector3(-.12,.70,side*.31),Color("7f83a9"))
			part(body,Vector3(.12,.08,.15),Vector3(.27,.73,0),Color("e4b7f5"))
		"Q":
			part(body,Vector3(.35,.15,.35),Vector3(0,.08,0),graphite)
			part(body,Vector3(.24,.70,.24),Vector3(0,.61,0),Color("f6bafa"))
			for side: int in [-1,1]:
				part(body,Vector3(.13,.39,.13),Vector3(0,.58,side*.34),Color("ad83bf"))
		"X":
			for side: int in [-1,1]:
				part(body,Vector3(.27,.34,.21),Vector3(0,.17,side*.20),graphite)
				part(body,Vector3(.22,.37,.22),Vector3(.03,.57,side*.37),Color("a4866c"))
			part(body,Vector3(.45,.36,.48),Vector3(0,.56,0),Color("c3a97b"))
			part(body,Vector3(.23,.18,.25),Vector3(.03,.86,0),Color("b89a77"))
			part(body,Vector3(.07,.09,.16),Vector3(.24,.62,0),Color("f6b66b"))


func forget(id: int) -> void:
	if not figures.has(id):
		return
	if is_instance_valid(figures[id].slot):
		figures[id].slot.free()
	if is_instance_valid(figures[id].shadow):
		figures[id].shadow.free()
	figures.erase(id)

func project_ground(point: Vector2) -> Vector3:
	# Positions remain in the original 1280x720 logical coordinate system;
	# the camera's affine matrix handles presentation separately.
	return Vector3(point.x/100.0,0,point.y/100.0)

func contact_shadow(unit: Node2D) -> MeshInstance3D:
	if not shadow_material:
		shadow_material = StandardMaterial3D.new()
		shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shadow_material.albedo_texture = lighting.soft_disc
		shadow_material.albedo_color = Color(0.10,0.13,0.13,0.37)
		shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var size_m := 0.62 if unit is Tower else Enemy.VISUAL_SCALE*(0.65 if unit.kind in ["X","Y","Z","Q"] else (0.38 if unit.air else 0.40))
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE*size_m
	mesh.material = shadow_material
	var shadow := MeshInstance3D.new()
	shadow.name = "SoftContact"
	shadow.mesh = mesh
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(shadow)
	return shadow

# All barrels point along local +X. Cache the leading face in head space.
func muzzle_point(head: Node3D) -> Vector3:
	var tip := Vector3.ZERO
	for mesh: MeshInstance3D in head.find_children("*","MeshInstance3D",true,false):
		var bounds: AABB = (head.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		if bounds.end.x > tip.x:
			tip = bounds.get_center()
			tip.x = bounds.end.x
	return tip

func sync(unit: Node2D, key: String, angle: float, turret: bool) -> void:
	var id := unit.get_instance_id()
	if not figures.has(id):
		var anchor := Node3D.new()
		anchor.name = "VisualSlot"
		stage.add_child(anchor,true)
		anchor.scale = Vector3.ONE*1.10*(Enemy.VISUAL_SCALE if unit is Enemy else 1.0)
		figures[id] = {"slot":anchor, "key":"", "model":null, "head":null,
			"shadow":contact_shadow(unit), "pose_phase":float(id % 19) * 0.31}
		unit.tree_exiting.connect(forget.bind(id), CONNECT_ONE_SHOT)
	var record: Dictionary = figures[id]
	var slot: Node3D = record.slot
	if record.key != key:
		if record.model:
			record.model.free()
		var model := instance_for(key)
		if not model:
			model = primitive(unit)
		slot.add_child(model)
		record.key = key
		record.model = model
		record.rotors = model.find_children("Rotor*", "Node3D", true, false)
		record.head = model.find_child("TurretHead*",true,false)
		if not record.head:
			record.head = model.find_child("Head",true,false)
		if turret and record.head and model.name != "Primitive":
			record.tip = muzzle_point(record.head)
		else:
			record.tip = Vector3.ZERO
		unit.modeled = true
		unit.queue_redraw()
	slot.visible = not turret or unit.integrity > 0
	slot.position = project_ground(unit.position)
	# The soft contact patch sits on the real road/terrain under the figure.
	record.shadow.position = slot.position + Vector3(0,.026,0)
	record.shadow.visible = slot.visible
	if turret and inclined:
		var t := unit as Tower
		var progress := clampf(1.0-t.accent/0.22,0,1)
		slot.position.y = 0.33 * absf(cos(progress*PI*1.5)) * (1-progress) if effects_enabled else 0.0
	if turret and record.head:
		record.head.rotation.y = -angle
		var gun := unit as Tower
		gun.muzzle = Vector2.ZERO
		if record.tip != Vector3.ZERO:
			gun.muzzle = logical_point(world_to_screen(record.head.to_global(record.tip))) - gun.position
	elif not turret:
		slot.rotation.y = -angle

func animate_enemy(e: Enemy, record: Dictionary, dt: float, enabled: bool) -> void:
	var model: Node3D = record.model
	if not enabled:
		model.position.y = 0.0
		model.rotation.x = 0.0
		model.rotation.z = 0.0
		return
	if dt <= 0.0 or e.frozen > 0.0:
		return
	# Subtle, cosmetic movement only. The authoritative PathFollow2D position,
	# hit circles and health never move. Reuse models; no per-frame allocation.
	var phase: float = e.progress / (11.0 if e.base_kind == "I" else 18.0) + record.pose_phase
	if e.air:
		var drift: float = lighting.clock * (3.0 if e.kind == "M" else 2.4) + record.pose_phase
		model.position.y = 0.032*sin(drift)
		model.rotation.x = 0.095*sin(drift*0.71) if e.kind == "M" else 0.041*sin(drift)
		model.rotation.z = 0.055*cos(drift*0.83)
	elif e.kind in ["X","Y","Q"]:
		model.position.y = 0.034*absf(sin(phase*0.54))
		model.rotation.x = 0.045*sin(phase*0.54)
		model.rotation.z = 0.024*cos(phase*0.54)
	elif e.base_kind == "I":
		model.position.y = 0.028*absf(sin(phase*2.0))
		model.rotation.x = 0.042*sin(phase)
		model.rotation.z = 0.040*cos(phase)
	else:
		model.position.y = 0.012*absf(sin(phase*1.6))
		model.rotation.x = 0.022*sin(phase)
		model.rotation.z = 0.026*sin(phase*0.65)

func update_figures(towers: Dictionary, units: Array[Enemy], dt := 0.0, simulation_time := -1.0) -> void:
	var dynamic_enabled := effects_enabled and not primitives
	lighting.advance(dt,dynamic_enabled,simulation_time)
	landscape.update_time(lighting.phase_weights)
	var spotlight: Node2D = null
	var strength := 0.0
	for t: Tower in towers.values():
		sync(t,"towers/%s_%d" % [t.kind,0 if t.kind in ["sniper","tesla"] else t.profile.level],t.aim.angle(),true)
		if dynamic_enabled and t.integrity > 0 and t.accent > strength:
			spotlight = t
			strength = t.accent
	for e: Enemy in units:
		sync(e,"enemies/" + MODELS.get(e.kind,MODELS.get(e.base_kind,"infantry")),e.facing,false)
		var record: Dictionary = figures[e.get_instance_id()]
		animate_enemy(e,record,dt,dynamic_enabled)
		if dynamic_enabled and not spotlight and e.kind in ["X","Y","Z","Q"]:
			spotlight = e
		if not dynamic_enabled or dt <= 0 or e.frozen > 0 or e.base_kind == "I":
			continue
		for rotor: Node3D in record.rotors:
			rotor.rotate_y(dt * 30.0)
		if record.head:
			# Track the headquarters independently of the hull at path corners.
			var head: Node3D = record.head
			var direction: Vector3 = project_ground(Vector2(1280,540)) - record.slot.position
			if direction.length_squared() > 0.001:
				var yaw: float = -atan2(direction.z,direction.x) - record.slot.rotation.y
				head.rotation.y = rotate_toward(head.rotation.y,yaw,dt*2.5)
	accent_light.visible = dynamic_enabled and is_instance_valid(spotlight)
	if accent_light.visible:
		accent_light.position = project_ground(spotlight.position) + Vector3(0,0.68,0)
		if spotlight is Tower:
			accent_light.light_color = Color("ffda98")
			accent_light.light_energy = clampf(strength / 0.22,0.0,1.0)*0.43
		else:
			accent_light.light_color = Color("ffae70")
			accent_light.light_energy = 0.19+0.08*sin(lighting.clock*2.1)
