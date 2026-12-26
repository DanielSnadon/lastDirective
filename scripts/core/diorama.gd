extends SubViewport

const Tower := preload("tower.gd")
const Enemy := preload("enemy.gd")
const MODELS := {"I":"infantry","B":"apc","T":"tank","D":"drone"}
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
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 7.2
	camera.position = Vector3(6.4,12,3.6)
	camera.rotation.x = -PI/2
	stage.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58,45,0)
	sun.shadow_enabled = true
	stage.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35,-135,0)
	fill.light_energy = 0.55
	stage.add_child(fill)

func instance_for(key: String) -> Node3D:
	if not library.has(key):
		var path := "res://assets/art/%s.glb" % key
		library[key] = load(path) if ResourceLoader.exists(path) else null
	var packed: PackedScene = library[key]
	if not packed:
		return null
	var model := packed.instantiate() as Node3D
	stage.add_child(model)
	return model

func change_map(id: String) -> void:
	if terrain:
		terrain.free()
	terrain = instance_for("maps/" + id)

func forget(id: int) -> void:
	var record: Dictionary = figures[id]
	if record.model:
		record.model.free()
	figures.erase(id)

func sync(unit: Node2D, key: String, angle: float, turret: bool) -> void:
	var id := unit.get_instance_id()
	var first := not figures.has(id)
	if first:
		unit.tree_exiting.connect(forget.bind(id), CONNECT_ONE_SHOT)
	if first or figures[id].key != key:
		if not first:
			forget(id)
		var model := instance_for(key)
		var head := model.find_child("Head",true,false) as Node3D if model else null
		figures[id] = {"key":key, "model":model, "head":head}
		unit.modeled = model != null
		unit.queue_redraw()
	var record: Dictionary = figures[id]
	var body: Node3D = record.model
	if body:
		body.position = Vector3(unit.position.x/100,0,unit.position.y/100)
		if turret and record.head:
			record.head.rotation.y = -angle
		elif not turret:
			body.rotation.y = -angle

func update_figures(towers: Dictionary, units: Array[Enemy]) -> void:
	for t: Tower in towers.values():
		sync(t,"towers/%s_%d" % [t.kind,t.profile.level],t.aim.angle(),true)
	for e: Enemy in units:
		sync(e,"enemies/" + MODELS[e.kind],e.facing,false)
