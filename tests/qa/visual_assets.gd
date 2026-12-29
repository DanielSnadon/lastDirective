# godot --headless --path . --script res://tests/qa/visual_assets.gd
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const Enemy := preload("res://scripts/core/enemy.gd")
const MAP_IDS := ["river","port","canyon","tundra","marsh","forest","station","quarry","islands","ridge"]
const FIGURES := {"S":"runner","H":"heavy","C":"shade","V":"shield","R":"spark","M":"moth","X":"colossus","Y":"obelisk","Z":"raven","Q":"mirage"}
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	root.size = Vector2i(1600,800)
	var game: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	var art = game.diorama
	await process_frame
	check(art.transparent_bg and art.size.x >= 1280 and art.size.y >= 720,"transparent figure overlay")
	for id: String in MAP_IDS:
		art.change_map(id)
		check(is_instance_valid(art.terrain) and art.inclined,"true oblique terrain: "+id)
		check(is_instance_valid(art.landscape.surface) and art.landscape.surface.mesh.get_surface_count() == 1,"painted terrain mesh: "+id)
		check(art.landscape.decor_count > 0 and art.landscape.props.get_child_count() > 0,"regional 3D scenery: "+id)
		check(art.backdrop != null,"missing illustration: "+id)
		if art.backdrop:
			check(is_equal_approx(float(art.backdrop.get_width()) / art.backdrop.get_height(),16.0/9.0),"illustration aspect: "+id)
		for point: Vector2 in [Vector2(45,50),Vector2(600,180),Vector2(1200,650)]:
			var projected: Vector2 = art.camera.unproject_position(art.project_ground(point))
			check(projected.distance_to(art.screen_point(point)) < 0.1,"3D figure/board alignment: "+id)
			check(art.logical_point(projected).distance_to(point) < 0.1,"inverse game coordinates: "+id)
	var materials := {}
	for code: String in FIGURES:
		var key: String = "enemies/" + FIGURES[code]
		var path := "res://assets/art/" + key + ".glb"
		check(ResourceLoader.exists(path),"figure resource: "+code)
		check(art.MODELS.get(code) == FIGURES[code],"unique model mapping: "+code)
		var figure: Node3D = art.instance_for(key)
		check(is_instance_valid(figure),"imported figure: "+code)
		if not is_instance_valid(figure):
			continue
		art.stage.add_child(figure)
		var meshes := figure.find_children("*","MeshInstance3D",true,false)
		if figure is MeshInstance3D:
			meshes.push_front(figure)
		check(not meshes.is_empty(),"figure has geometry: "+code)
		var count := 0
		var textures := 0
		for node: MeshInstance3D in meshes:
			check(node.material_override == null,"no recolor overlay: "+code)
			for surface: int in node.mesh.get_surface_count():
				count += 1
				var mat := node.mesh.surface_get_material(surface) as StandardMaterial3D
				if mat and mat.albedo_texture:
					textures += 1
		materials[code] = [count,textures]
		check(count >= 4 and textures == count,"distinct textured surfaces: "+code)
		figure.free()
		if Enemy.DATA.has(code):
			var e := Enemy.new(code)
			game.ground.add_child(e)
			art.sync(e,key,0.0,false)
			check(e.modeled and art.figures[e.get_instance_id()].key == key,"live game figure: "+code)
			e.free()
	print("Illustrations: ",MAP_IDS.size(),", unique textured models: ",materials,"; failures: ",failures)
	game.queue_free()
	await create_timer(.8).timeout
	quit(0 if failures == 0 else 1)
