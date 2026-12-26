# godot --headless --script res://scripts/core/smoke.gd
extends SceneTree

const Game := preload("main.gd")
var game: Game
var confirmations := 0
var failures := 0

func _initialize() -> void:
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
	var point: Vector2 = game.SLOTS[game.map_id].values()[slot]
	press(game.to_global(point))
	game.refresh()
	var button: Button = game.buttons[key]
	press(button.get_global_rect().get_center())

func run() -> void:
	game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.command_executed.connect(func(_c: Dictionary) -> void: confirmations += 1)
	click(0,"mg_nest")
	var tower: Node = game.towers.bridge
	for i: int in 4:
		game.issue("upgrade","")
	check(game.money == 40 and confirmations == 4 and game.towers.bridge == tower,"upgrade cap")
	game.wave.index = 7
	game.start_wave()
	var command := {"action":"build","target":"bridge","tower_type":"mg_nest","ability_name":""}
	for i: int in 4:
		command.tower_type = game.Tower.DATA.keys()[i]
		game.command_received(command)
		game.command_received(command)
		check(game.heat.value == 15+20*i,"heat")
		game.tick(1)
	game.tick(2)
	check(game.heat.value == 75 and confirmations == 4,"refusal")
	game.tick(1)
	check(game.heat.value == 67,"cooling")
	var repeat_heat := game.Heat.new()
	repeat_heat.credit(command)
	repeat_heat.advance(1)
	repeat_heat.credit(command)
	check(repeat_heat.value == 15,"repeat at 1s")
	repeat_heat.advance(3)
	repeat_heat.credit(command)
	check(repeat_heat.value == 22,"repeat at 4s")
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
	for i: int in 8000:
		game.tick(1.0/60)
		if game.ended:
			break
	check(game.hp == 0 and game.money == 360,"breach and defeat")
	for id: String in ["river","port"]:
		game.reset(id)
		click(0,"mortar")
		click(1,"aa_gun")
		click(0,"start")
		var plan := [[2,"at_gun"],[1,"upgrade"],[0,"upgrade"],[2,"upgrade"],[3,"aa_gun"],
			[2,"upgrade"],[0,"upgrade"],[1,"upgrade"],[2,"upgrade"],[0,"upgrade"],[1,"upgrade"],
			[3,"upgrade"],[3,"upgrade"],[3,"upgrade"],[4,"at_gun"],[4,"upgrade"],[4,"upgrade"],[4,"upgrade"]]
		for frame: int in 40000:
			game.tick(1.0/60)
			if game.ended:
				break
			if frame % 60 == 0 and not plan.is_empty():
				var before := game.money
				click(plan[0][0],plan[0][1])
				if game.money < before:
					plan.pop_front()
		print(id," wave=",game.wave.index," HP=",game.hp," credits=",game.money)
		check(game.ended and game.hp > 0 and game.wave.index == 8,id)
	print("Failures: ",failures)
	quit(int(failures > 0))
