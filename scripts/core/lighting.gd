# Original, purely visual regional art direction for the 2D illustrations and
# transparent 3D figures. No gameplay values, collisions, or timing depend on it.
extends RefCounted

# sun / fill / rim / ambient / ground shade, light energies, sun pitch & yaw,
# cast length, atmosphere kind and artistic density. Ten intentionally distinct
# skies keep the illustrations readable without repainting the original PNGs.
const REGIONS := {
	"river": ["ffe0ae","9dbfd5","fff1c5","acbaab","274c45",1.06,0.43,0.24,0.50,56.0,-135.0,1.22,"pollen",32],
	"port": ["d7e6df","8eafbe","e4f6e8","a8c6c6","345b66",0.84,0.55,0.27,0.61,64.0,-120.0,0.92,"salt",24],
	"canyon": ["ffbd79","aa9ac6","ffd6a4","b5a3a1","5a354b",1.23,0.41,0.28,0.48,33.0,-105.0,1.76,"dust",40],
	"tundra": ["e6f4ff","8baed9","d7efff","b1c8df","344e78",0.85,0.59,0.30,0.66,47.0,-145.0,1.10,"snow",48],
	"marsh": ["decd91","79b5a2","c4e7b6","92b5a2","2c564d",0.75,0.54,0.22,0.58,38.0,-115.0,1.36,"mist",16],
	"forest": ["ffe6ac","80b6a8","f8df98","90a69a","244c40",1.05,0.44,0.31,0.50,51.0,-142.0,1.42,"pollen",42],
	"station": ["ffcb85","91adc9","ffe3bd","aaaebd","424c63",0.95,0.54,0.32,0.54,31.0,-92.0,1.79,"dust",26],
	"quarry": ["fff0ca","a6becb","ffdeb2","bbbdb4","50565c",1.18,0.42,0.20,0.57,72.0,-132.0,0.88,"dust",43],
	"islands": ["fff1ce","83d2d0","e8fff4","a9d2cd","28606c",1.02,0.52,0.28,0.63,59.0,-160.0,1.05,"salt",31],
	"ridge": ["e9d8e6","8fa9dc","d2ecff","aebbd2","424b71",0.80,0.54,0.32,0.59,36.0,-118.0,1.65,"snow",36],
}
const FIELD := Rect2(0,0,1280,720)
const MAX_PARTICLES := 48
const CYCLE_SECONDS := 180.0
# Eight eased keyframes: bright day, amber sunset, readable moonlight,
# sunrise and back to the original daylight. The seam closes exactly.
const PHASE_KEYS := [[0.0,0],[42.0,0],[60.0,1],[86.0,2],[125.0,2],[148.0,3],[165.0,0],[180.0,0]]
const PHASE_VECTORS := [Vector4(1,0,0,0),Vector4(0,1,0,0),Vector4(0,0,1,0),Vector4(0,0,0,1)]
var profile: Dictionary = {}
var id := "river"
var clock := 0.0
var shadow_direction := Vector2(0.7,0.5).normalized()
var light_map: ImageTexture
var soft_disc: ImageTexture
var light_maps := {}
var particles: Array[Vector4] = []
var weather_active := true
var match_time := 0.0
var phase_weights := Vector4(1,0,0,0)
var last_light_update := -1.0
var phase_maps: Array[ImageTexture] = []
var key_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var rim_light: DirectionalLight3D
var sky_environment: Environment

func configure(region: String, key: DirectionalLight3D, fill: DirectionalLight3D, rim: DirectionalLight3D, environment: Environment) -> void:
	id = region if REGIONS.has(region) else "river"
	var values: Array = REGIONS[id]
	profile = {"sun":Color(values[0]),"fill":Color(values[1]),"rim":Color(values[2]),"ambient":Color(values[3]),"shade":Color(values[4]),
		"sun_energy":float(values[5]),"fill_energy":float(values[6]),"rim_energy":float(values[7]),"ambient_energy":float(values[8]),
		"height":float(values[9]),"bearing":float(values[10]),"cast":float(values[11]),"weather":str(values[12]),"density":int(values[13])}
	clock = 0.0
	match_time = 0.0
	last_light_update = -1.0
	phase_weights = Vector4(1,0,0,0)
	key_light = key
	fill_light = fill
	rim_light = rim
	sky_environment = environment
	key.rotation_degrees = Vector3(-profile.height,profile.bearing,0)
	key.light_color = profile.sun
	key.light_energy = profile.sun_energy
	fill.rotation_degrees = Vector3(-42,profile.bearing+155,0)
	fill.light_color = profile.fill
	fill.light_energy = profile.fill_energy
	rim.rotation_degrees = Vector3(-24,profile.bearing-103,0)
	rim.light_color = profile.rim
	rim.light_energy = profile.rim_energy
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = profile.ambient
	environment.ambient_light_energy = profile.ambient_energy
	environment.ambient_light_sky_contribution = 0.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# Logical ground is now projected through the camera's oblique matrix.
	# The grading atlas follows the light in actual ground coordinates.
	shadow_direction = Vector2(-key.basis.z.x,-key.basis.z.z).normalized()
	if shadow_direction.is_zero_approx():
		shadow_direction = Vector2(0.7,0.5).normalized()
	if not soft_disc:
		soft_disc = make_soft_disc()
	if phase_maps.is_empty():
		phase_maps.assign([make_phase_map(Color("bc704d"),Color("f9b779"),0.22),
			make_phase_map(Color("172b55"),Color("7797bc"),0.46),
			make_phase_map(Color("7779aa"),Color("f2b980"),0.18)])
	if not light_maps.has(id):
		light_maps[id] = make_light_map()
	light_map = light_maps[id]
	particles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(id.hash())
	for i: int in mini(MAX_PARTICLES,profile.density):
		particles.append(Vector4(rng.randf(),rng.randf(),rng.randf_range(0.60,1.50),rng.randf_range(0,TAU)))
	apply_match_time(0.0)

func make_soft_disc() -> ImageTexture:
	var img := Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	for y: int in 64:
		for x: int in 64:
			var p := Vector2((x-31.5)/31.5,(y-31.5)/31.5)
			var a := pow(maxf(0.0,1.0-p.length_squared()),2.25)
			img.set_pixel(x,y,Color(1,1,1,a))
	return ImageTexture.create_from_image(img)

func make_light_map() -> ImageTexture:
	# Small, cached gradient atlas: bilinear soft lighting for illustration and
	# roads, matching cast direction, with a lightly darker corner vignette.
	var img := Image.create_empty(160,90,false,Image.FORMAT_RGBA8)
	for y: int in 90:
		for x: int in 160:
			var p := Vector2(x/159.0-0.5,y/89.0-0.5)
			var slope := p.dot(-shadow_direction)
			var sunlit := smoothstep(-0.15,0.60,slope)
			var corner := pow(clampf(p.length()*1.41,0,1),2.6)
			var broad := 0.42 + 0.58 * exp(-pow(slope-0.45,2)*4.0)
			var shade_color: Color = profile.shade
			var sun_color: Color = profile.sun
			var dark := Color(shade_color,0.06+0.12*corner+0.055*(1.0-sunlit))
			var gold := Color(sun_color,0.095*sunlit*broad)
			img.set_pixel(x,y,dark.blend(gold))
	return ImageTexture.create_from_image(img)

func make_phase_map(shade: Color, glow: Color, strength: float) -> ImageTexture:
	# Three small immutable sky filters shared by all maps. Smooth alpha
	# transitions modulate them; no image recreation or shader pipeline changes.
	var img := Image.create_empty(160,90,false,Image.FORMAT_RGBA8)
	for y: int in 90:
		for x: int in 160:
			var p := Vector2(x/159.0-0.5,y/89.0-0.5)
			var edge := clampf(p.length()*1.41,0.0,1.0)
			var horizon := exp(-pow(p.y+0.20,2.0)*9.0)
			var top := smoothstep(-0.49,0.49,-p.y)
			var tint := shade.lerp(glow,horizon*top*0.38)
			img.set_pixel(x,y,Color(tint,strength*(0.78+0.22*edge)))
	return ImageTexture.create_from_image(img)

func phase_at(seconds: float) -> Vector4:
	var t := fposmod(maxf(0,seconds),CYCLE_SECONDS)
	for i: int in range(PHASE_KEYS.size()-1):
		var a: Array = PHASE_KEYS[i]
		var b: Array = PHASE_KEYS[i+1]
		if t < float(b[0]):
			var w := smoothstep(float(a[0]),float(b[0]),t)
			var start: Vector4 = PHASE_VECTORS[int(a[1])]
			return start.lerp(PHASE_VECTORS[int(b[1])],w)
	return Vector4(1,0,0,0)

func phase_color(base: Color, dusk: Color, night: Color, dawn: Color, amount := 1.0) -> Color:
	var w := phase_weights
	return base*w.x + base.lerp(dusk,amount)*w.y + base.lerp(night,amount)*w.z + base.lerp(dawn,amount)*w.w

func apply_match_time(seconds: float) -> void:
	match_time = maxf(0.0,seconds)
	last_light_update = match_time
	phase_weights = phase_at(match_time)
	var w := phase_weights
	# The overhead directional key transitions to a lower evening sun, blue
	# moonlight, and sunrise. Preserve regional palette and enough soft fill to
	# keep painted figures, terrain, and paths safely visible even at night.
	key_light.rotation_degrees.x = -float(profile.height)*(w.x+0.68*w.y+0.86*w.z+0.73*w.w)
	key_light.light_color = phase_color(profile.sun,Color("ffc489"),Color("aecbff"),Color("ffd4a5"),0.78)
	key_light.light_energy = float(profile.sun_energy)*(w.x+0.81*w.y+0.41*w.z+0.80*w.w)
	fill_light.light_color = phase_color(profile.fill,Color("bb9bc6"),Color("83aada"),Color("aabcdc"),0.65)
	fill_light.light_energy = float(profile.fill_energy)*(w.x+0.98*w.y+0.86*w.z+0.94*w.w)
	rim_light.light_color = phase_color(profile.rim,Color("ffcdb1"),Color("c8e0ff"),Color("ffdfbe"),0.70)
	rim_light.light_energy = float(profile.rim_energy)*(w.x+1.24*w.y+1.44*w.z+1.23*w.w)
	sky_environment.ambient_light_color = phase_color(profile.ambient,Color("b8aebd"),Color("94accd"),Color("c3c0d0"),0.72)
	sky_environment.ambient_light_energy = float(profile.ambient_energy)*(w.x+0.96*w.y+0.80*w.z+0.94*w.w)
	var direction := Vector2(-key_light.basis.z.x,-key_light.basis.z.z)
	if not direction.is_zero_approx():
		shadow_direction = direction.normalized()

func phase_label() -> String:
	var t := fposmod(match_time,CYCLE_SECONDS)
	var label := "День"
	if t >= 42.0 and t < 86.0:
		label = "Сумерки"
	elif t >= 86.0 and t < 125.0:
		label = "Ночь"
	elif t >= 125.0 and t < 165.0:
		label = "Рассвет"
	# Fictional clock starts at 09:00 and advances once per simulation cycle.
	var minutes := (9*60+int(floor(t*1440.0/CYCLE_SECONDS)))%1440
	return "%s · %02d:%02d" % [label,int(minutes/60.0),minutes%60]

func advance(dt: float, enabled: bool, sim_time := -1.0) -> void:
	weather_active = enabled
	if dt <= 0.0:
		return
	if enabled:
		clock = fmod(clock + dt,3600.0)
	# Lighting takes authoritative simulation time when supplied by Gameplay;
	# a positive delta fallback supports direct diorama preview/testing.
	var next_time := maxf(0.0,sim_time) if sim_time >= 0.0 else match_time + dt
	match_time = next_time
	# Only update 3D light properties ~10 Hz. A simulation reset, skipped time,
	# or crossing the cycle seam still lands exactly on the corresponding sky.
	if absf(match_time-last_light_update) >= 0.095 or match_time < last_light_update:
		apply_match_time(match_time)

func draw_ground(canvas: CanvasItem, amount := 1.0) -> void:
	if light_map:
		canvas.draw_texture_rect(light_map,FIELD,false,Color(1,1,1,amount))
	# Color filters dim only the world, not menus or labels. Drawing all three
	# weighted maps makes transitions continuous, including dawn/day seam.
	for i: int in phase_maps.size():
		var weight: float = phase_weights[i+1]
		if weight > 0.004:
			canvas.draw_texture_rect(phase_maps[i],FIELD,false,Color(1,1,1,weight*amount))
	if not weather_active or not soft_disc:
		return
	# Slow drifting broad sunlight patches or reflected cloud shadows. Bounded
	# inside the field so HUD, dialogue and map markers remain perfectly legible.
	var weather: String = profile.weather
	var tint: Color = profile.sun if weather in ["pollen","salt","dust"] else profile.fill
	var strength := (0.052 if weather == "pollen" else 0.036)*(1.0-0.55*phase_weights.z)*amount
	for i: int in 3:
		var center := Vector2(250.0+i*370.0+sin(clock*0.075+i*2.7)*50.0,220.0+cos(clock*0.11+i*2.2)*95.0+i*46.0)
		var spread := Vector2(370.0,235.0)
		canvas.draw_texture_rect(soft_disc,Rect2(center-spread/2.0,spread),false,Color(tint,strength))

func draw_shadows(canvas: CanvasItem, units: Array, shift: Vector2) -> void:
	if not soft_disc:
		return
	var angle := shadow_direction.angle()
	var cast_scale: float = profile.cast*(phase_weights.x+1.24*phase_weights.y+0.94*phase_weights.z+1.20*phase_weights.w)
	var color: Color = profile.shade.darkened(0.40).lerp(Color("273a62"),phase_weights.z*0.78)
	for unit: Node2D in units:
		var is_tower: bool = "profile" in unit
		if is_tower and unit.integrity <= 0:
			continue
		var boss: bool = not is_tower and unit.kind == "X"
		var floating: bool = not is_tower and unit.air
		var radius := 30.0 if is_tower else (31.0 if boss else (17.0 if floating else (19.0 if unit.base_kind in ["B","T"] else 12.0)))
		var height := 1.0 if not floating else 1.58
		if boss:
			height *= 1.33
		var offset := shadow_direction * radius*cast_scale*height*0.48
		var center: Vector2 = unit.position+shift
		if is_tower and phase_weights.z > 0.01:
			# Safe decorative pools of warm light at midnight, never revealing
			# additional game data or modifying tower behaviour.
			canvas.draw_set_transform(center,0)
			var pool := Vector2(radius*2.0,radius*1.35)
			canvas.draw_texture_rect(soft_disc,Rect2(-pool,pool*2.0),false,Color(1.0,0.82,0.48,0.13*phase_weights.z))
		# Long penumbra cast away from the same 3D source; compact, soft contact
		# patch directly beneath the figure prevents the cardboard-cutout look.
		canvas.draw_set_transform(center+offset,angle)
		var spread := Vector2(radius*(1.0+cast_scale*0.68)*height,radius*0.66)
		canvas.draw_texture_rect(soft_disc,Rect2(-spread,spread*2.0),false,Color(color,0.37 if floating else 0.44))
		if not floating:
			canvas.draw_set_transform(center+Vector2(1,2),0)
			var contact := Vector2(radius*0.82,radius*0.48)
			canvas.draw_texture_rect(soft_disc,Rect2(-contact,contact*2.0),false,Color(color,0.66 if is_tower else 0.57))
	canvas.draw_set_transform(shift)

func draw_air(canvas: CanvasItem) -> void:
	if not weather_active or not soft_disc:
		return
	var weather: String = profile.weather
	if weather in ["mist","snow","salt"]:
		var tint: Color = profile.ambient.lightened(0.30)
		for j: int in (3 if weather == "mist" else 2):
			var center := Vector2(390.0+420.0*j+sin(clock*0.087+j*2.3)*100.0,170.0+j*150.0+cos(clock*0.052+j)*25.0)
			var size_px := Vector2(530,82) if weather=="mist" else Vector2(420,65)
			canvas.draw_texture_rect(soft_disc,Rect2(center-size_px/2.0,size_px),false,Color(tint,0.12 if weather == "mist" else 0.058))
	for particle: Vector4 in particles:
		var speed := particle.z
		var phase := particle.w
		var x := 10.0+fposmod(particle.x*1260.0+clock*(12.0 if weather=="dust" else 5.5)*speed + sin(clock*0.42+phase)*7.0,1260.0)
		var fall := 15.0 if weather=="snow" else (2.8 if weather=="dust" else -3.2)
		var y := 10.0+fposmod(particle.y*700.0+clock*fall*speed+cos(clock*0.36+phase)*3.5,700.0)
		var p := Vector2(x,y)
		var opacity := 0.45 + 0.55*pow(sin(clock*.7+phase),2.0)
		match weather:
			"snow":
				canvas.draw_circle(p,0.65+0.68*speed,Color(0.91,0.97,1.0,0.33*opacity),true,-1.0,true)
			"dust":
				canvas.draw_line(p,p+Vector2(3.0*speed,-0.5),Color(profile.sun,0.15*opacity),1.0,true)
			"pollen":
				canvas.draw_circle(p,0.75+0.35*speed,Color(profile.sun,0.26*opacity),true,-1.0,true)
			"salt":
				canvas.draw_line(p,p+Vector2(2.0*speed,0),Color(profile.rim,0.20*opacity),1.0,true)
			_:
				canvas.draw_circle(p,0.8,Color(profile.ambient,0.14*opacity))
