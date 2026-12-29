# godot --headless --path . --script res://tests/qa/visual_assets.gd
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const Enemy := preload("res://scripts/core/enemy.gd")
const MAP_IDS := ["river","port","canyon","tundra","marsh","forest","station","quarry","islands","ridge"]
const FIGURES := {"I":"infantry","B":"apc","T":"tank","D":"drone","S":"runner","H":"heavy","C":"shade","V":"shield","R":"spark","M":"moth","X":"colossus","Y":"obelisk","Z":"raven","Q":"mirage"}
const CUSTOM := ["S","R","H","V","C","M"]
const BASE_FIGURES := ["I","B","T","D"]
const MASK_SIZE := 64
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

# Rasterize the actual imported triangle geometry, in greyscale, at the same
# oblique camera and at a right-angle facing change. The comparison cannot pass
# merely because two skins have different colours or texture bytes.
func mask_point(local: Vector3, basis: Basis, facing: float) -> Vector2:
	var turned := local.rotated(Vector3.UP,facing)
	return Vector2(32.0+turned.dot(basis.x)*40.0,42.0-turned.dot(basis.y)*40.0)

func fill_triangle(mask: PackedByteArray, a: Vector2, b: Vector2, c: Vector2) -> void:
	if absf((b-a).cross(c-a)) < .000001:
		return
	var x0 := maxi(0,floori(minf(a.x,minf(b.x,c.x))))
	var y0 := maxi(0,floori(minf(a.y,minf(b.y,c.y))))
	var x1 := mini(MASK_SIZE-1,ceili(maxf(a.x,maxf(b.x,c.x))))
	var y1 := mini(MASK_SIZE-1,ceili(maxf(a.y,maxf(b.y,c.y))))
	for y: int in range(y0,y1+1):
		for x: int in range(x0,x1+1):
			var p := Vector2(x+.5,y+.5)
			var s1 := (b-a).cross(p-a)
			var s2 := (c-b).cross(p-b)
			var s3 := (a-c).cross(p-c)
			if (s1>=0.0 and s2>=0.0 and s3>=0.0) or (s1<=0.0 and s2<=0.0 and s3<=0.0):
				mask[y*MASK_SIZE+x] = 1

func silhouette(figure: Node3D, basis: Basis, facing: float) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(MASK_SIZE*MASK_SIZE)
	var meshes := figure.find_children("*","MeshInstance3D",true,false)
	if figure is MeshInstance3D:
		meshes.push_front(figure)
	for node: MeshInstance3D in meshes:
		var tr: Transform3D = figure.global_transform.affine_inverse() * node.global_transform
		for surface: int in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var points := PackedVector2Array()
			for v: Vector3 in verts:
				points.append(mask_point(tr*v,basis,facing))
			var length := indices.size() if not indices.is_empty() else points.size()
			for i: int in range(0,length-2,3):
				var a := indices[i] if not indices.is_empty() else i
				var b := indices[i+1] if not indices.is_empty() else i+1
				var c := indices[i+2] if not indices.is_empty() else i+2
				fill_triangle(mask,points[a],points[b],points[c])
	return mask

func difference(a: PackedByteArray,b: PackedByteArray) -> float:
	var both := 0
	var either := 0
	for i: int in a.size():
		if a[i] or b[i]:
			either += 1
			if a[i] and b[i]:
				both += 1
	return 1.0-float(both)/float(either) if either>0 else 0.0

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
	var masks := {}
	var low_cost_masks := {}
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
		check(count >= 4 and (textures == count or code in BASE_FIGURES),"distinct textured surfaces: "+code)
		if code in CUSTOM:
			masks[code] = [silhouette(figure,art.camera.basis,0.0),silhouette(figure,art.camera.basis,PI/2)]
			var proxy := Enemy.new(code)
			var fallback: Node3D = art.primitive(proxy)
			art.stage.add_child(fallback)
			low_cost_masks[code] = silhouette(fallback,art.camera.basis,0.0)
			fallback.free()
			proxy.free()
		figure.free()
		if Enemy.DATA.has(code):
			var e := Enemy.new(code)
			game.ground.add_child(e)
			art.sync(e,key,0.0,false)
			check(e.modeled and art.figures[e.get_instance_id()].key == key,"live game figure: "+code)
			e.free()
	var min_difference := 1.0
	for i: int in CUSTOM.size():
		for j: int in range(i+1,CUSTOM.size()):
			if not masks.has(CUSTOM[i]) or not masks.has(CUSTOM[j]):
				continue
			for facing: int in 2:
				var d := difference(masks[CUSTOM[i]][facing],masks[CUSTOM[j]][facing])
				min_difference = minf(min_difference,d)
				check(d>=.25,"distinct greyscale silhouettes "+CUSTOM[i]+"/"+CUSTOM[j]+" at facing "+str(facing))
			check(difference(low_cost_masks[CUSTOM[i]],low_cost_masks[CUSTOM[j]])>=.15,"distinct low-cost fallback "+CUSTOM[i]+"/"+CUSTOM[j])
	print("Illustrations: ",MAP_IDS.size(),", unique models: ",materials,", silhouette minimum difference: ",min_difference,"; failures: ",failures)
	game.queue_free()
	await create_timer(.8).timeout
	quit(0 if failures == 0 else 1)
