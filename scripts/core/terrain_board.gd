extends RefCounted
## Pure scene art: a textured tabletop landscape and low-poly regional props.
## Route and placement points are supplied by the existing fictional game map;
## this never changes path geometry, selection radius, or combat state.

const WIDTH := 12.8
const DEPTH := 7.2
const CENTRE := Vector3(WIDTH/2,0,DEPTH/2)
const THICKNESS := 0.49
const STYLE := {
	"river": {"earth":"65513b","stone":"8b7b60","road":"bba078","green":"476747","trees":30,"props":"rural"},
	"port": {"earth":"525c5b","stone":"87998e","road":"b6b9a2","green":"526f62","trees":10,"props":"harbour"},
	"canyon": {"earth":"9c6544","stone":"d09965","road":"d7b490","green":"9a8759","trees":2,"props":"canyon"},
	"tundra": {"earth":"778998","stone":"d0dbe0","road":"c7c6bb","green":"607f81","trees":16,"props":"winter"},
	"marsh": {"earth":"3e5b4b","stone":"7f8b58","road":"b6ac79","green":"416c57","trees":18,"props":"rural"},
	"forest": {"earth":"4d6040","stone":"8b8b65","road":"baa47d","green":"315b3c","trees":36,"props":"forest"},
	"station": {"earth":"6c6460","stone":"9c9b8c","road":"bcada0","green":"58755c","trees":12,"props":"station"},
	"quarry": {"earth":"6d655a","stone":"bbb09b","road":"b8ae98","green":"6e8265","trees":4,"props":"quarry"},
	"islands": {"earth":"536a55","stone":"b0a988","road":"c9b68c","green":"3a765a","trees":23,"props":"islands"},
	"ridge": {"earth":"687587","stone":"a6bbc9","road":"b7c0bf","green":"5c7773","trees":13,"props":"winter"},
}
var terrain: Node3D
var surface: MeshInstance3D
var paths: Node3D
var props: Node3D
var lamps: Array[OmniLight3D] = []
var bulbs: Array[StandardMaterial3D] = []
var prop_points: Array[Vector2] = []
var decor_count := 0
var batches := {}
var meshes := {}
static var surface_grain: Texture2D

func world(point: Vector2, height := 0.0) -> Vector3:
	return Vector3(point.x/100.0,height,point.y/100.0)

func opaque(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	material.metallic = 0.0
	return material

func box(parent: Node3D, label: String, dimensions: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.name = label
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = opaque(color)
	model.mesh = mesh
	model.position = pos
	parent.add_child(model)
	return model

func ground_grain() -> Texture2D:
	# Reusable fine material detail, rendered at native resolution on the
	# existing illustration without magnifying or replacing its pixels.
	# Tiny neutral variations retain the map's original palette at 4K.
	if not surface_grain:
		var image := Image.create_empty(128,128,false,Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 79121
		for y: int in 128:
			for x: int in 128:
				var value := rng.randf_range(.94,1.0)
				image.set_pixel(x,y,Color(value,value,value,1))
		image.generate_mipmaps()
		surface_grain = ImageTexture.create_from_image(image)
	return surface_grain

func make_surface(texture: Texture2D, fallback_color: Color) -> MeshInstance3D:
	# Explicit UVs keep art, board corners and unchanged gameplay coordinates
	# oriented the same way regardless of engine/import platform.
	var positions := PackedVector3Array([Vector3(0,0,0), Vector3(WIDTH,0,0), Vector3(WIDTH,0,DEPTH), Vector3(0,0,DEPTH)])
	var normals := PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
	var uvs := PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)])
	var indices := PackedInt32Array([0,1,2,0,2,3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat := opaque(Color.WHITE if texture else fallback_color)
	mat.albedo_texture = texture
	# The top is intentionally two-sided: the board is viewed from a camera
	# above the ground; no accidental back-face cancellation on Compatibility.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.detail_enabled = true
	mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	mat.detail_albedo = ground_grain()
	mat.uv2_scale = Vector3(24,14,1)
	mesh.surface_set_material(0,mat)
	var result := MeshInstance3D.new()
	result.name = "PaintedGround"
	result.mesh = mesh
	return result

func road_layer(route: Array, diameter: float, y: float, color: Color, label: String) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for i: int in range(route.size()-1):
		var a: Vector2 = route[i]
		var b: Vector2 = route[i+1]
		var side := (b-a).normalized().orthogonal()*diameter*50.0
		# Clamp only decorative mesh vertices to board extents. Gameplay route
		# endpoints and curves remain exactly as before.
		var q := [a+side,a-side,b-side,b+side]
		var ix := [0,1,2,0,2,3]
		for idx: int in ix:
			var v: Vector2 = q[idx]
			vertices.append(world(Vector2(clampf(v.x,0,1280),clampf(v.y,0,720)),y))
			normals.append(Vector3.UP)
	# Rounded bevel-like corners hide discontinuities at successive segments.
	for p: Vector2 in route:
		for i: int in 18:
			var a := p+Vector2.RIGHT.rotated(TAU*i/18.0)*diameter*50.0
			var b := p+Vector2.RIGHT.rotated(TAU*(i+1)/18.0)*diameter*50.0
			for v: Vector2 in [p,a,b]:
				vertices.append(world(Vector2(clampf(v.x,0,1280),clampf(v.y,0,720)),y))
				normals.append(Vector3.UP)
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat := opaque(color)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,mat)
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	paths.add_child(instance)

func instantiate_meshes() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.033
	trunk.bottom_radius = 0.049
	trunk.height = 0.33
	trunk.radial_segments = 5
	meshes["trunk"] = trunk
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.18
	cone.height = 0.38
	cone.radial_segments = 6
	meshes["cone"] = cone
	var rock := SphereMesh.new()
	rock.radius = 0.25
	rock.height = 0.45
	rock.radial_segments = 6
	rock.rings = 3
	meshes["rock"] = rock
	var cabin := BoxMesh.new()
	cabin.size = Vector3(0.55,0.34,0.42)
	meshes["cabin"] = cabin
	var roof := PrismMesh.new()
	roof.size = Vector3(0.61,0.22,0.48)
	meshes["roof"] = roof
	var pack := BoxMesh.new()
	pack.size = Vector3(0.44,0.20,0.24)
	meshes["pack"] = pack
	var strip := BoxMesh.new()
	strip.size = Vector3(0.037,0.011,0.16)
	meshes["strip"] = strip

func append_prop(name: String, pos: Vector3, scale_value: Vector3, yaw: float, color: Color) -> void:
	if not batches.has(name):
		batches[name] = []
	var basis := Basis(Vector3.UP,yaw).scaled(scale_value)
	batches[name].append([Transform3D(basis,pos),color])

func flush_props() -> void:
	# Static repeated geometry is grouped by mesh/material. Regional detail
	# does not create hundreds of individually rendered objects per frame.
	for key: String in batches.keys():
		var transforms: Array = batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[key]
		mm.instance_count = transforms.size()
		for i: int in transforms.size():
			mm.set_instance_transform(i,transforms[i][0])
			mm.set_instance_color(i,transforms[i][1])
		var material := opaque(Color.WHITE)
		material.vertex_color_use_as_albedo = true
		var m := MultiMeshInstance3D.new()
		m.name = "Batch_"+key
		m.multimesh = mm
		m.material_override = material
		props.add_child(m)

func safe_point(p: Vector2, routes: Array, slots: Dictionary, spacing := 53.0) -> bool:
	for route: Array in routes:
		for i: int in range(route.size()-1):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,route[i],route[i+1])) < 88.0:
				return false
	for key: String in slots:
		var marker: Vector2 = slots[key]
		# Grid centres are more numerous than named pads. Leave enough visual
		# clearance around both; scenery can live in corners of a legal cell.
		var radius := 79.0 if key.length() != 2 else 43.0
		if p.distance_to(marker) < radius:
			return false
	for other: Vector2 in prop_points:
		if p.distance_to(other) < spacing:
			return false
	return true

func water_at(image: Image, p: Vector2) -> bool:
	if not image or image.is_empty():
		return false
	var x := clampi(int(p.x/1280.0*image.get_width()),0,image.get_width()-1)
	var y := clampi(int(p.y/720.0*image.get_height()),0,image.get_height()-1)
	var c := image.get_pixel(x,y)
	# Existing illustrated blue/teal ponds stay clear of tree trunks.
	return c.b > c.r*1.12 and c.g > c.r*1.13

func pine(p: Vector2, factor: float, green: Color, snowy: bool, yaw: float) -> void:
	var at := world(p)
	append_prop("trunk",at+Vector3(0,0.165*factor,0),Vector3.ONE*factor,yaw,Color("65503b"))
	append_prop("cone",at+Vector3(0,.35*factor,0),Vector3.ONE*factor,yaw,green.darkened(0.12))
	append_prop("cone",at+Vector3(0,.53*factor,0),Vector3.ONE*factor*0.78,yaw+.25,green.lightened(0.06))
	if snowy:
		append_prop("cone",at+Vector3(0,.66*factor,0),Vector3.ONE*factor*.49,yaw+.25,Color("d4e4e6"))

func boulder(p: Vector2, factor: float, stone: Color, yaw: float) -> void:
	var at := world(p)
	append_prop("rock",at+Vector3(0,.11*factor,0),Vector3(1,.80,.79)*factor,yaw,stone)
	append_prop("rock",at+Vector3(.13*factor,.04*factor,-.11*factor),Vector3(0.61,0.46,0.70)*factor,yaw+.61,stone.darkened(.13))

func cottage(p: Vector2, factor: float, hue: Color, yaw: float) -> void:
	var at := world(p)
	append_prop("cabin",at+Vector3(0,.17*factor,0),Vector3.ONE*factor,yaw,hue)
	append_prop("roof",at+Vector3(0,.43*factor,0),Vector3.ONE*factor,yaw,Color("815e50"))
	append_prop("pack",at+Vector3(.1*factor,.1*factor,.27*factor),Vector3.ONE*factor*.6,yaw,Color("a58e68"))

func add_lamp(p: Vector2) -> void:
	var at := world(p)
	box(props,"LanternPole",Vector3(.045,.36,.045),at+Vector3(0,.18,0),Color("596a63"))
	box(props,"LanternFoot",Vector3(.11,.055,.11),at+Vector3(0,.028,0),Color("68776b"))
	var glow := box(props,"AmberLantern",Vector3(.095,.095,.095),at+Vector3(0,.40,0),Color("ebcc82"))
	var mat := glow.mesh.surface_get_material(0) as StandardMaterial3D
	# Primitive mesh material may not yet be a surface resource on first use.
	if not mat:
		mat = opaque(Color("ebcc82"))
		glow.material_override = mat
	mat.emission_enabled = true
	mat.emission = Color("ffc47b")
	mat.emission_energy_multiplier = 0.0
	bulbs.append(mat)
	var light := OmniLight3D.new()
	light.name = "LanternGlow"
	light.position = at+Vector3(0,.45,0)
	light.light_color = Color("ffc884")
	light.light_energy = 0.0
	light.omni_range = 1.7
	light.omni_attenuation = 1.7
	light.shadow_enabled = false
	props.add_child(light)
	lamps.append(light)

func make_bridge() -> void:
	# Familiar wooden crossing is now true geometry, with visible rails and
	# low deck. No playable route or height changes are introduced.
	for i: int in 10:
		var z := 3.03 + float(i)*.12
		box(paths,"Plank",Vector3(.71,.035,.115),Vector3(6,.029,z),Color("c3935f") if i%2 else Color("ad8051"))
	for side: int in [-1,1]:
		var x := 6.0+float(side)*.35
		box(paths,"BridgeRail",Vector3(.035,.07,1.20),Vector3(x,.119,3.57),Color("76523a"))
		for i: int in 4:
			box(paths,"BridgePost",Vector3(.058,.17,.058),Vector3(x,.088,3.04+float(i)*.35),Color("946c48"))

func create(region: String, texture: Texture2D, routes: Array, slots: Dictionary, low := false) -> Node3D:
	var profile: Dictionary = STYLE.get(region,STYLE["river"])
	var earth := Color(profile.earth)
	var stone := Color(profile.stone)
	var road := Color(profile.road)
	var green := Color(profile.green)
	terrain = Node3D.new()
	terrain.name = "RegionalDiorama"
	lamps.clear()
	bulbs.clear()
	prop_points.clear()
	batches.clear()
	meshes.clear()
	decor_count = 0
	# Substantial solid sidewalls and a slim foundation lip make the whole
	# landscape read as a three-dimensional tabletop, not a screen-filling
	# image. The top plane lies exactly at world y=0.
	box(terrain,"CutawaySoil",Vector3(WIDTH,THICKNESS,DEPTH),CENTRE+Vector3(0,-THICKNESS*.50,0),earth.darkened(.18))
	box(terrain,"UpperStratum",Vector3(WIDTH+.012,.108,DEPTH+.012),CENTRE+Vector3(0,-.055,0),earth.lightened(.14))
	box(terrain,"FoundationLip",Vector3(WIDTH+.11,.12,DEPTH+.11),CENTRE+Vector3(0,-THICKNESS-.052,0),earth.darkened(.36))
	surface = make_surface(texture,green.lightened(.32))
	# Keep all decorative meshes above this true surface by a tiny epsilon.
	surface.position.y = .001
	terrain.add_child(surface)
	paths = Node3D.new()
	paths.name = "RaisedRoads"
	terrain.add_child(paths)
	# Separate meshes for every supplied lane. Primary road retains the
	# original colour; the secondary lanes are slightly cooler and narrower.
	for lane: int in routes.size():
		var route: Array = routes[lane]
		var hue := road if lane==0 else road.lerp(Color("9da6a1"),.34)
		var width := 1.0 if lane==0 else .90
		road_layer(route,.64*width,.008+lane*.0004,hue.darkened(.38),"RoadBevel%d" % lane)
		road_layer(route,.54*width,.014+lane*.0004,hue.darkened(.11),"RoadEdge%d" % lane)
		road_layer(route,.44*width,.020+lane*.0004,hue,"RoadSurface%d" % lane)
	if region == "river":
		make_bridge()
	props = Node3D.new()
	props.name = "RegionalDecor"
	terrain.add_child(props)
	instantiate_meshes()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(region.hash())+911
	var wanted := int(profile.trees)
	var style: String = profile.props
	var count := (12 if low else 25) + (0 if style in ["canyon","quarry"] else int(wanted*.16))
	var image := texture.get_image() if texture else null
	var added := 0
	for i: int in 400:
		if added >= count:
			break
		var p := Vector2(rng.randf_range(42,1238),rng.randf_range(34,686))
		if not safe_point(p,routes,slots) or water_at(image,p):
			continue
		var factor := rng.randf_range(.66,1.22)
		var yaw := rng.randf_range(0,TAU)
		prop_points.append(p)
		added += 1
		var tree_chance := clampf(float(wanted)/30.0,.04,.86)
		var roll := rng.randf()
		if style in ["harbour","station"] and roll < .25:
			append_prop("pack",world(p,.10*factor),Vector3.ONE*factor,yaw,Color("939c87").lerp(Color("ac7f57"),rng.randf()))
			append_prop("pack",world(p,.29*factor),Vector3.ONE*factor*.84,yaw,Color("778c8a"))
		elif style in ["rural","forest","islands","station"] and roll > .87 and p.x > 100 and p.x < 1180:
			cottage(p,factor,stone.lerp(Color("d0c0a0"),.35),yaw)
		elif roll < tree_chance:
			pine(p,factor,green.lerp(green.lightened(.20),rng.randf()),style == "winter",yaw)
		else:
			boulder(p,factor*(1.35 if style in ["canyon","quarry","winter"] else .78),stone.lerp(stone.darkened(.15),rng.randf()),yaw)
	decor_count = added
	# Painted lane accents as shared tiny geometry on all paths; no gameplay
	# geometry is duplicated or approximated here.
	for route: Array in routes:
		for i: int in range(route.size()-1):
			var a: Vector2 = route[i]
			var b: Vector2 = route[i+1]
			var heading := a.direction_to(b)
			var length := a.distance_to(b)
			for j: int in range(22,int(length)-15,30):
				var p := a+heading*float(j)
				if p.x<12 or p.x>1268 or p.y<12 or p.y>708 or (region=="river" and p.x>565 and p.x<635 and p.y>295 and p.y<415):
					continue
				append_prop("strip",world(p,.029),Vector3.ONE,-heading.angle()+PI/2,road.darkened(.3))
	flush_props()
	# Two or three tiny lanterns at non-interactive scenic positions. Their
	# warm, non-shadow-casting glow grows during the visual night transition.
	for p: Vector2 in [Vector2(48,75),Vector2(1230,690),Vector2(1200,55),Vector2(69,655),Vector2(1110,345)]:
		if lamps.size() >= (2 if low else 3):
			break
		if safe_point(p,routes,slots,37.0) and not water_at(image,p):
			add_lamp(p)
	return terrain

func update_time(weights: Vector4) -> void:
	var glow := clampf(weights.z+weights.y*.38+weights.w*.32,0,1)
	for light: OmniLight3D in lamps:
		light.visible = glow > .005
		light.light_energy = .66 * glow
	for bulb: StandardMaterial3D in bulbs:
		bulb.emission_energy_multiplier = .70 * glow
