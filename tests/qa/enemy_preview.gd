# godot --headless --path . --script res://tests/qa/enemy_preview.gd
extends SceneTree

const Game := preload("res://scenes/main.tscn")
const Enemy := preload("res://scripts/core/enemy.gd")
const Tower := preload("res://scripts/core/tower.gd")
const WaveManager := preload("res://scripts/core/wave_manager.gd")
const Preview := preload("res://scripts/core/enemy_wave_preview.gd")
const Rival := preload("res://scripts/core/rival.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func verify_schedules(preview: Preview) -> void:
	var union := {}
	for id: String in WaveManager.MAP_LIMITS:
		var waves := WaveManager.new(id)
		var seen := {}
		for index: int in range(1,waves.limit+1):
			# Independently read the schedule itself, not the renderer's data.
			var expected: Array[String] = []
			for group: String in waves.groups[index-1].split(" ",false):
				var code := group[0]
				if code not in seen:
					expected.append(code)
					seen[code]=true
					union[code]=true
			var actual := preview.new_codes(waves,index)
			check(actual == expected,"exact first appearance %s wave %s" % [id,index])
			check(actual.size()<=3,"bounded first-introduction row %s/%d" % [id,index])
			for area: Rect2 in [Rect2(10,8,1258,82),Rect2(12,9,1256,82),Rect2(8,8,600,82)]:
				var reserved := 0.0 if area.size.x<1000.0 else (230.0 if area.position.x==10.0 else 300.0)
				var panel := preview.panel_rect(area,actual)
				var rects := preview.card_rects(actual,area,reserved)
				check(rects.size()==actual.size(),"one card per new code")
				check(area.encloses(panel) and panel.end.y<=91.0,"header never extends into projected map")
				for i: int in rects.size():
					check(panel.encloses(rects[i]) and rects[i].end.x<=area.end.x-reserved,"bounded card excluding day/AI info")
					check(rects[i].size.x>=85.0 and rects[i].size.y>=69.0,"minimum readable compact card")
					if i>0:
						check(not rects[i].intersects(rects[i-1]),"cards do not overlap")
		check(preview.new_codes(waves,0).is_empty() and preview.new_codes(waves,waves.limit+1).is_empty(),"out of schedule ignored")
	var hashes := {}
	for code: String in Enemy.DATA:
		check(union.has(code),"actual scheduled first introduction "+code)
		var tex := preview.portrait(code)
		check(tex != null and tex.get_width()==192 and tex.get_height()==192,"actual GLB-derived portrait "+code)
		if tex:
			var path := tex.resource_path
			var hash := FileAccess.get_sha256(path)
			check(not hash.is_empty() and not hashes.has(hash),"unique original portrait pixels "+code)
			hashes[hash]=true
	check(hashes.size()==14,"all fourteen distinct model previews")

func verify_player(game: Node) -> void:
	check(is_equal_approx(Enemy.VISUAL_SCALE,1.5),"one exact shared visual enlargement factor")
	for code: String in Enemy.DATA:
		game.add_enemy(code)
	var before: Array[Dictionary] = []
	for e: Enemy in game.units:
		before.append({"position":e.position,"hp":e.hp,"shield":e.shield,"speed":e.speed,"armor":e.armor,"reward":e.reward,"breach":e.breach,"air":e.air})
	game.diorama.update_figures(game.towers,game.units,0.0,game.animation_time)
	for i: int in game.units.size():
		var e: Enemy = game.units[i]
		var record: Dictionary = game.diorama.figures[e.get_instance_id()]
		check(record.slot.scale.is_equal_approx(Vector3.ONE*1.65),"actual 3D anchor +50 percent "+e.kind)
		var original_shadow := .65 if e.is_boss() else (.38 if e.air else .40)
		check(record.shadow.mesh.size.is_equal_approx(Vector2.ONE*original_shadow*1.5),"actual 3D contact shadow +50 percent "+e.kind)
		check(e.scale.is_equal_approx(Vector2.ONE) and record.slot.position.is_equal_approx(game.diorama.project_ground(e.position)),"simulation position/scale unchanged "+e.kind)
		var after := {"position":e.position,"hp":e.hp,"shield":e.shield,"speed":e.speed,"armor":e.armor,"reward":e.reward,"breach":e.breach,"air":e.air}
		check(after==before[i],"rendering never changes gameplay fields "+e.kind)
		check(record.key=="enemies/"+game.diorama.MODELS[e.kind],"actual separate model "+e.kind)
	# Nearby friendly model stays at its pre-release size.
	var tower := Tower.new("mg_nest")
	game.add_child(tower)
	game.diorama.sync(tower,"towers/mg_nest_0",0.0,true)
	check(game.diorama.figures[tower.get_instance_id()].slot.scale.is_equal_approx(Vector3.ONE*1.10),"friendly tower remains old visual scale")
	tower.free()

func run() -> void:
	root.size = Vector2i(3840,2160)
	var game = Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.chosen_map="river"
	game.duel=false
	game.choose_mode(false)
	await process_frame
	await process_frame
	var preview: Preview = game.enemy_wave_preview
	check(preview.portraits.has("I"),"real main draw loaded first-wave infantry preview")
	verify_schedules(preview)
	for resolution: Vector2i in [Vector2i(3840,2160),Vector2i(1600,800),Vector2i(1000,700)]:
		root.size=resolution
		await process_frame
		game.resize()
		var top: Vector2 = game.board_to_screen(Vector2.ZERO)
		check(top.y>90.0,"first-wave strip does not cover the board at "+str(resolution))
		var screen_panel := Rect2(game.to_global(Vector2(10,8)),Vector2(1258,82)*game.scale)
		check(Rect2(Vector2.ZERO,Vector2(resolution)).grow(2).encloses(screen_panel),"preview stays in physical window")
	# Jump scheduled index for the appearance check without adding any enemy.
	preview.portraits.clear()
	game.wave.index=7
	game.wave.active=false
	game.queue_redraw()
	await process_frame
	await process_frame
	check(preview.portraits.has("S") and preview.portraits.has("H") and preview.portraits.size()==2,"real main draw previews actual two new types before wave 8")
	preview.portraits.clear()
	game.start_wave()
	game.queue_redraw()
	await process_frame
	await process_frame
	check(preview.portraits.is_empty(),"active wave never renders an introduction strip")
	verify_player(game)
	game.queue_free()
	await process_frame
	# The real separate rival arena also enlarges only enemies, not towers.
	var duel = Game.instantiate()
	root.add_child(duel)
	duel.set_process(false)
	duel.set_physics_process(false)
	duel.chosen_map="river"
	duel.duel=true
	duel.choose_mode(false)
	duel.apply_duel_view(true,true)
	var opponent: Variant = duel.get("rival")
	for code: String in Rival.NAMES:
		opponent.receive(code)
	duel.update_rival_presentation(0.0)
	var state: Dictionary = opponent.snapshot()
	check(state.units.size()==Rival.NAMES.size(),"actual rival squads exist")
	for row: Dictionary in state.units:
		var visual: Dictionary = duel.rival_presentation.figures[row.id]
		check(visual.node.scale.is_equal_approx(Vector3.ONE*Enemy.VISUAL_SCALE),"rival live enemy +50 percent "+row.code)
		check(visual.shadow.mesh.size.is_equal_approx(Vector2.ONE*.6),"rival contact shadow +50 percent "+row.code)
	duel.enemy_wave_preview.portraits.clear()
	duel.queue_redraw()
	await process_frame
	await process_frame
	check(duel.enemy_wave_preview.portraits.has("I"),"full rival camera retains own first-wave introduction")
	duel.queue_free()
	await create_timer(.8).timeout
	print("Enemy scale and previews: ",checks,", failures: ",failures)
	quit(int(failures>0))
