# godot --headless --script res://scripts/core/smoke.gd
extends SceneTree

const Game := preload("main.gd")
var game: Game
var confirmations := 0
var failures := 0

func _initialize() -> void:
	create_timer(90).timeout.connect(func() -> void: quit(2))
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func press(point: Vector2) -> void:
	for down: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = point
		mouse.global_position = point
		mouse.pressed = down
		mouse.button_index = MOUSE_BUTTON_LEFT
		root.push_input(mouse,true)

func click(slot: int, key: String) -> void:
	var point: Vector2 = game.active_build_slots[game.landmark_cells(game.map_id)[slot]]
	press(game.to_global(game.board_to_screen(point)))
	game.refresh()
	var button: Button = game.buttons[key]
	press(button.get_global_rect().get_center())

func advance(seconds: int) -> void:
	for frame: int in seconds*60:
		game.tick(1.0/60)
		if game.ended:
			break

func run() -> void:
	root.size = Vector2i(1600,800)
	game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	check(game.in_menu and game.paused,"menu")
	game.choose_mode(false)
	check(game.map_id == "river" and game.diorama.primitives,"river / --primitives")
	await process_frame
	await process_frame
	var inputs := game.find_children("*","LineEdit",true,false)
	if not inputs.is_empty():
		var field: LineEdit = inputs[0]
		field.emit_signal("text_submitted","Пулемёт на мост")
		check(game.towers.has(game.resolve_slot(game.map_id,"bridge")),"text fallback")
		print("Text input: ",game.towers.has(game.resolve_slot(game.map_id,"bridge")))
		game.restart()
	game.command_executed.connect(func(_c: Dictionary) -> void: confirmations += 1)
	click(0,"mg_nest")
	check(game.towers.has(game.resolve_slot(game.map_id,"bridge")),"mouse build")
	if not game.towers.has(game.resolve_slot(game.map_id,"bridge")):
		quit(1)
		return
	var tower: Node = game.towers[game.resolve_slot(game.map_id,"bridge")]
	game.diorama.update_figures(game.towers,game.units)
	var visual: Dictionary = game.diorama.figures[tower.get_instance_id()]
	var slot: Node3D = visual.slot
	check(visual.model.name == "Primitive" and visual.head.name == "TurretHead","primitive head")
	game.issue("upgrade","")
	check(game.choose_branch("bridge","speed"),"specialization purchase")
	for i: int in 2:
		game.issue("upgrade","")
	game.diorama.update_figures(game.towers,game.units)
	check(game.money == 40 and confirmations == 4 and game.towers[game.resolve_slot(game.map_id,"bridge")] == tower,"upgrade cap")
	check(slot == visual.slot and visual.key == "towers/mg_nest_3","stable VisualSlot")
	click(0,"start")
	advance(1)
	check(game.wave.index == 1 and game.wave.active,"mouse wave start")
	game.restart()
	click(0,"airstrike")
	game.issue("ability","airstrike")
	check(confirmations == 5 and game.timers.airstrike == 24,"shared cooldown")
	game.toggle_pause()
	game.tick(6)
	check(game.timers.airstrike == 24,"pause")
	game.toggle_pause()
	game.tick(24)
	check(game.timers.airstrike == 0,"cooldown elapsed")
	game.restart()
	game.start_wave()
	advance(130)
	check(game.hp == 0 and game.money == 360,"breach and defeat")
	check_maintenance()
	check_skills()
	for win: bool in [true,false]:
		finale(win)
	game.queue_free()
	await create_timer(0.5).timeout
	print("Failures: ",failures)
	quit(int(failures > 0))

func finale(win: bool) -> void:
	game.restart()
	# Isolate the last wave with a funded defensive line.
	game.money = 3000
	for i: int in 6:
		click(i,["mortar","aa_gun","at_gun","aa_gun","at_gun","aa_gun"][i])
		game.issue("upgrade","")
		var t: Node = game.towers[game.selected]
		var path: String = "speed" if t.kind in ["mg_nest","aa_gun"] else "power"
		check(game.choose_branch(game.selected,path),"select specialization")
		game.issue("upgrade","")
	var budget := game.money
	var phases: Array[String] = []
	var capture := func(phase: String) -> void: phases.append(phase)
	game.finale_phase_changed.connect(capture)
	game.wave.index = game.FINAL_WAVE - 1
	click(0,"start")
	game.diorama.update_figures(game.towers,game.units)
	check(game.phase == "buildup" and game.spawned == 1,"first spawn")
	game.request_directive()
	var command := {"action":"build","target":"bridge","tower_type":"mg_nest","ability_name":""}
	var previous := confirmations
	game._on_text_command_parsed(command)
	check(game.heat.value == 0,"text gives no heat")
	for i: int in 5:
		game.command_received(command)
	check(game.heat.value == 100 and game.urgent and confirmations == previous,"voice repeats")
	advance(5)
	check(is_equal_approx(game.heat.value,70) and not game.urgent,"cooling")
	game.rally()
	check(is_equal_approx(game.heat.value,90),"rally")
	advance(26)
	check(game.phase == "last_stand" and game.spawned == 39,"spawn 39")
	advance(29)
	check(game.phase == "last_directive" and game.spawned == 76,"spawn 76")
	game.toggle_pause()
	game.request_directive()
	advance(2)
	check(game.phase_time < 0.001 and not game.directive_pending,"paused directive")
	game.toggle_pause()
	advance(11)
	check(not game.ended and game.hp > 0,"window still open")
	if win:
		game.refresh()
		press(game.buttons.directive.get_global_rect().get_center())
	advance(1)
	var expected := "victory" if win else "defeat"
	check(phases == ["buildup","last_stand","last_directive",expected],"phase order")
	check(game.ended and game.money == budget and game.hp > 0,"single outcome with frozen credits")
	if win:
		check(game.units.is_empty(),"victory clears path")
	else:
		check(game.outcome == "Приказ не получен","12s timeout")
	print("river ",phases," HP=",game.hp," credits=",game.money)
	game.finale_phase_changed.disconnect(capture)

func check_skills() -> void:
	game.restart()
	game.money = 5000
	for i: int in 6:
		click(i,game.Tower.DATA.keys()[i%5])
		game.issue("upgrade","")
		var t: Node = game.towers[game.selected]
		var path: String = "speed" if t.kind in ["mg_nest","aa_gun"] else "power"
		check(game.choose_branch(game.selected,path),"select specialization")
		game.issue("upgrade","")
	game.start_wave()
	game.units[0].progress = 180
	var first: Node = game.towers[game.resolve_slot(game.map_id,"bridge")]
	game.activate_skill("bridge",false)
	check(first.burst == 4 and first.recharge == 24 and game.towers[game.resolve_slot(game.map_id,"gate")].recharge == 0,"independent bursts")
	game.activate_skill("ford",false)
	check(game.towers[game.resolve_slot(game.map_id,"ford")].recharge == 0,"no air target")
	for i: int in 6:
		var drone := game.Enemy.new("D")
		game.air.add_child(drone)
		drone.progress = 620+i
		game.units.append(drone)
	var ordered := game.units.slice(1)
	var aa: Node = game.towers[game.resolve_slot(game.map_id,"ford")]
	ordered.sort_custom(func(a: Node,b: Node) -> bool: return aa.position.distance_squared_to(a.position)<aa.position.distance_squared_to(b.position))
	game.activate_skill("ford",false)
	check(ordered.slice(0,5).all(func(e: Node) -> bool: return e.hp<90) and ordered[5].hp==90,"five nearest")
	var tank := game.Enemy.new("T")
	game.ground.add_child(tank)
	game.units.append(tank)
	tank.progress = 500
	game.activate_skill("mill",false)
	var initial := tank.hp
	game.towers[game.resolve_slot(game.map_id,"mill")].advance_skill(0.8,game.units)
	check(tank.hp == 650-3*(650-initial) and initial < 650,"mortar sequence")
	tank.progress = 960
	game.activate_skill("depot",false)
	check(tank.marked == 6,"radar")
	game.activate_skill("hill",false)
	check(not is_instance_valid(tank),"piercing round")
	game.finish(false)
	check(first.recharge == 0 and first.burst == 0,"skill cleanup")
	game.open_menu()
	game.choose_mode(false)

func check_maintenance() -> void:
	game.restart()
	click(0,"mg_nest")
	game.issue("upgrade","")
	var t: Node = game.towers[game.resolve_slot(game.map_id,"bridge")]
	game.start_wave()
	var e := game.units[0]
	e.progress = 180
	e.frozen = 0.1
	game.tick(0.05)
	check(t.integrity == 125,"frozen attacker")
	game.tick(0.1)
	game.tick(0.01)
	game.tick(0.01)
	check(t.integrity == 123,"one hit")
	t.damage(123)
	var credits := game.money
	game.maintenance("repair","bridge")
	game.maintenance("repair","bridge")
	check(t.integrity == 125 and game.money == credits-25,"restore once")
	game.maintenance("demolish","bridge")
	game.tick(5.1)
	game.maintenance("confirm","")
	check(game.towers.has(game.resolve_slot(game.map_id,"bridge")),"sale expired")
	game.maintenance("demolish","bridge")
	game.maintenance("confirm","")
	game.maintenance("confirm","")
	check(not game.towers.has(game.resolve_slot(game.map_id,"bridge")) and game.money == credits+15,"one refund")
	game.restart()
	click(0,"mg_nest")
	game.wave.index = game.FINAL_WAVE - 1
	game.start_wave()
	var gun: Node = game.towers[game.resolve_slot(game.map_id,"bridge")]
	gun.damage(20)
	game.maintenance("repair","bridge")
	gun.damage(10)
	game.maintenance("repair","bridge")
	check(gun.integrity == 90 and game.money == 220,"free repair cooldown")
	game.restart()
