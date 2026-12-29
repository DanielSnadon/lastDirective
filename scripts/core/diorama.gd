extends SubViewport

const Tower := preload("tower.gd")
const Enemy := preload("enemy.gd")
const MODELS := {"I":"infantry","B":"apc","T":"tank","D":"drone",
	"S":"runner","H":"heavy","C":"shade","V":"shield","R":"spark","M":"moth","X":"colossus"}
var primitives := "--primitives" in OS.get_cmdline_user_args()
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var fill := DirectionalLight3D.new()
var effects_enabled := true
var inclined := false
var backdrop: Texture2D
var stage := Node3D.new()
var terrain: Node3D
var library := {}
var figures := {}

func _ready() -> void:
	size = Vector2i(1280,720)
	transparent_bg = true
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 7.2
	camera.position = Vector3(6.4,12,3.6)
	camera.rotation.x = -PI/2
	stage.add_child(camera)
	sun.rotation_degrees = Vector3(-58,45,0)
	sun.shadow_enabled = true
	stage.add_child(sun)
	fill.rotation_degrees = Vector3(-35,-135,0)
	fill.light_energy = 0.55
	stage.add_child(fill)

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
	terrain = null # flat, hand-illustrated backgrounds instead of terrain GLBs
	inclined = true
	camera.rotation.x = -deg_to_rad(40)
	camera.position = Vector3(6.4,0,3.6) + camera.basis.z * 14
	sun.rotation_degrees = Vector3(-68,-135,0)
	sun.light_color = Color("ffe0b0")
	sun.light_energy = 0.88
	fill.rotation_degrees = Vector3(-35,35,0)
	fill.light_color = Color("b6d4ff")
	fill.light_energy = 0.32
	var path := "res://assets/art/maps/%s_backdrop.png" % id
	backdrop = load(path) if ResourceLoader.exists(path) else null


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
		if unit.kind in ["S","H","C","V","R","M","X"]:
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
		"S", "R":
			var shade := Color("d2a165") if kind == "S" else Color("5b9ba0")
			for side: int in [-1,1]:
				part(body,Vector3(.09,.15,.07),Vector3(side*.06,.075,side*.075),graphite)
				part(body,Vector3(.07,.17,.07),Vector3(-side*.045,.24,side*.13),shade)
			part(body,Vector3(.18,.18,.19),Vector3(0,.23,0),shade)
			part(body,Vector3(.15,.16,.17),Vector3(.02,.40,0),Color("e8cda3"))
			if kind == "R":
				part(body,Vector3(.11,.20,.16),Vector3(-.14,.28,0),Color("efd17b"))
			else:
				part(body,Vector3(.16,.06,.10),Vector3(-.16,.33,.06),Color("ca6b42"))
		"H", "V":
			var coat := Color("9486b2") if kind == "H" else Color("d5b568")
			part(body,Vector3(.61,.14,.35),Vector3(0,.08,0),graphite)
			part(body,Vector3(.45,.17,.32),Vector3(0,.23,0),coat)
			if kind == "H":
				for side: int in [-1,1]:
					for x: float in [-.20,.0,.20]:
						part(body,Vector3(.14,.11,.08),Vector3(x,.08,side*.21),graphite)
				part(body,Vector3(.21,.10,.27),Vector3(-.13,.37,0),Color("d9caac"))
			else:
				part(body,Vector3(.06,.32,.49),Vector3(.29,.26,0),Color("77a18c"))
				part(body,Vector3(.12,.10,.12),Vector3(.02,.35,0),Color("eddb99"))
		"C", "M":
			var coat := Color("67b7b7") if kind == "C" else Color("b7abd9")
			part(body,Vector3(.32,.08,.15),Vector3(0,.42,0),graphite)
			if kind == "C":
				for side: int in [-1,1]:
					part(body,Vector3(.21,.05,.22),Vector3(-.14,.42,side*.17),coat)
			else:
				for side: int in [-1,1]:
					for x: float in [-.09,.12]:
						part(body,Vector3(.14,.07,.17),Vector3(x,.43,side*.23),coat)
			part(body,Vector3(.12,.07,.10),Vector3(.08,.47,0),Color("d9f3dd"))
		"X":
			for side: int in [-1,1]:
				part(body,Vector3(.27,.34,.21),Vector3(0,.17,side*.20),graphite)
				part(body,Vector3(.22,.37,.22),Vector3(.03,.57,side*.37),Color("a4866c"))
			part(body,Vector3(.45,.36,.48),Vector3(0,.56,0),Color("c3a97b"))
			part(body,Vector3(.23,.18,.25),Vector3(.03,.86,0),Color("b89a77"))
			part(body,Vector3(.07,.09,.16),Vector3(.24,.62,0),Color("f6b66b"))


func forget(id: int) -> void:
	figures[id].slot.free()
	figures.erase(id)

func project_ground(point: Vector2) -> Vector3:
	var depth := sin(deg_to_rad(40)) if inclined else 1.0
	return Vector3(point.x/100,0,3.6+(point.y-360)/(100*depth))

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
		figures[id] = {"slot":anchor, "key":"", "model":null, "head":null}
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
	if inclined:
		angle = atan2(sin(angle)/sin(deg_to_rad(40)),cos(angle))
	if turret and inclined:
		var t := unit as Tower
		var progress := clampf(1.0-t.accent/0.22,0,1)
		slot.position.y = 0.33 * absf(cos(progress*PI*1.5)) * (1-progress) if effects_enabled else 0.0
	if turret and record.head:
		record.head.rotation.y = -angle
		var gun := unit as Tower
		gun.muzzle = Vector2.ZERO
		if record.tip != Vector3.ZERO:
			gun.muzzle = camera.unproject_position(record.head.to_global(record.tip)) - gun.position
	elif not turret:
		slot.rotation.y = -angle

func update_figures(towers: Dictionary, units: Array[Enemy], dt := 0.0) -> void:
	for t: Tower in towers.values():
		sync(t,"towers/%s_%d" % [t.kind,0 if t.kind in ["sniper","tesla"] else t.profile.level],t.aim.angle(),true)
	for e: Enemy in units:
		sync(e,"enemies/" + MODELS.get(e.kind,MODELS.get(e.base_kind,"infantry")),e.facing,false)
		if dt <= 0 or e.frozen > 0 or e.base_kind == "I":
			continue
		var record: Dictionary = figures[e.get_instance_id()]
		for rotor: Node3D in record.rotors:
			rotor.rotate_y(dt * 30.0)
		if record.head:
			# Track the headquarters independently of the hull at path corners.
			var head: Node3D = record.head
			var direction: Vector3 = project_ground(Vector2(1280,540)) - record.slot.position
			if direction.length_squared() > 0.001:
				var yaw: float = -atan2(direction.z,direction.x) - record.slot.rotation.y
				head.rotation.y = rotate_toward(head.rotation.y,yaw,dt*2.5)
