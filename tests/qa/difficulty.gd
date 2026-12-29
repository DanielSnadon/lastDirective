# godot --headless --path . --script res://tests/qa/difficulty.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const Difficulty := preload("res://scripts/core/difficulty.gd")
const Enemy := preload("res://scripts/core/enemy.gd")
const WaveManager := preload("res://scripts/core/wave_manager.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func verify_difficulty(game: Game, id: String) -> void:
	var profile := Difficulty.profile(id)
	check(game.set_difficulty(id),"accepted: " + id)
	game.duel_enabled = true
	game.reset("ridge")
	check(game.active_difficulty_id == id and game.difficulty_id == id,"locked: " + id)
	check(game.money == int(profile.start_money) and game.hp == 15.0,"initial resources: " + id)
	check(game.rival != null and game.rival.money == int(profile.rival_money),"duel resources: " + id)
	check(game.wave.limit == 20 and game.wave.preview_codes(19).get("X",0) == 1,"same campaign content: " + id)
	var normal := WaveManager.new("ridge")
	check(is_equal_approx(game.wave.steps[0],normal.steps[0]*float(profile.spawn_spacing)),"arrival interval: " + id)
	check(is_equal_approx(game.wave.steps[-1],normal.steps[-1]),"unchanged scripted finale: " + id)
	for code: String in Enemy.DATA:
		game.add_enemy(code)
		var unit: Enemy = game.units[-1]
		var stats: Array = Enemy.DATA[code]
		check(unit.hp == roundi(float(stats[0])*float(profile.enemy_hp)) and unit.max_hp == unit.hp,"health scaling: " + id + " " + code)
		check(is_equal_approx(unit.health_fraction(),1.0),"full bar: " + id + " " + code)
		check(is_equal_approx(unit.speed,float(stats[2])*float(profile.enemy_speed)),"motion: " + id + " " + code)
		check(unit.reward == maxi(1,roundi(float(stats[4])*float(profile.reward))),"reward: " + id + " " + code)
		check(unit.shield == roundi(float(Enemy.SHIELDS.get(code,0))*float(profile.enemy_hp)),"shield: " + id + " " + code)
		if unit.hp > 2 and unit.shield == 0:
			unit.detected = true
			var damage := floori(unit.hp / 2.0)
			var expected := float(unit.hp - damage) / unit.max_hp
			unit.hit(damage)
			check(is_equal_approx(unit.health_fraction(),expected),"scaled gauge: " + id + " " + code)
	game.reset("river")
	game.start_wave()
	while not game.wave.pending.is_empty():
		game.spawn(2.0)
	var total := 0
	for unit: Enemy in game.units:
		total += unit.reward
		unit.hit(unit.hp + unit.shield + 100)
	var before := game.money
	game.settle()
	check(game.money == before + total + int(profile.wave_bonus),"wave completion and payout: " + id)
	check(is_equal_approx(game.wave.preparation,float(profile.preparation)),"preparation: " + id)

func run() -> void:
	root.size = Vector2i(1600,800)
	var game: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	check(Difficulty.IDS == ["story","standard","challenge"],"three modes")
	check(Difficulty.normalize(42) == "standard" and Difficulty.normalize("unknown") == "standard","malformed saves")
	var profile := Difficulty.profile("standard")
	profile.start_money = 9999
	check(Difficulty.profile("standard").start_money == 300,"profile copy")
	for id: String in Difficulty.IDS:
		verify_difficulty(game,id)
	check(not game.set_difficulty("invalid") and game.difficulty_id == "challenge","invalid selection rejected")
	game.reset("ridge","story")
	check(game.difficulty_id == "challenge" and game.active_difficulty_id == "story","practice override keeps player preference")
	game.add_enemy("I")
	check(game.units[-1].hp < Enemy.DATA.I[0],"story enemy")
	game.set_difficulty("standard")
	game.add_enemy("I")
	check(game.active_difficulty_id == "story" and game.units[-1].hp < Enemy.DATA.I[0],"active round does not change")
	game.reset("ridge")
	game.add_enemy("I")
	check(game.active_difficulty_id == "standard" and game.units[-1].hp == Enemy.DATA.I[0] and game.money == 300,"next start applies choice")
	game.queue_free()
	await create_timer(0.5).timeout
	print("Difficulty checks: ",checks,"; failures: ",failures)
	quit(int(failures > 0))
