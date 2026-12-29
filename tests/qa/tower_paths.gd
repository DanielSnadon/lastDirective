# godot --headless --script res://tests/qa/tower_paths.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const Tower := preload("res://scripts/core/tower.gd")
const Enemy := preload("res://scripts/core/enemy.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func empty_units(game: Game) -> void:
	for e: Enemy in game.units:
		e.free()
	game.units.clear()

func targets(game: Game,tower: Tower,code: String) -> Array[Enemy]:
	var result: Array[Enemy] = []
	for i: int in 7:
		game.add_enemy(code)
		var e: Enemy = game.units.back()
		e.position = tower.position + Vector2(18.0 + i*12.0,0)
		e.hp = 10000 + i*10 # large test-only fictional health counters
		result.append(e)
	return result

func damaged(items: Array[Enemy]) -> int:
	var n := 0
	for i: int in items.size():
		if items[i].hp < 10000 + i*10:
			n += 1
	return n

func frozen(items: Array[Enemy]) -> int:
	var n := 0
	for e: Enemy in items:
		if e.frozen > 0:
			n += 1
	return n

func run() -> void:
	root.size = Vector2i(1600,800)
	var game: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.choose_mode(false)
	for kind: String in Tower.DATA:
		for path: String in ["power","speed"]:
			game.restart()
			game.money = 10000
			var label := kind+"/"+path+": "
			var slot: String = game.selected
			game.refresh()
			game.buttons[kind].pressed.emit()
			var t: Tower = game.towers.get(slot)
			check(t != null,label+"base tower")
			if not t:
				continue
			check(t.profile.level == 0 and t.can_upgrade(),label+"level 0")
			check(not game.choose_branch(slot,path),label+"specialization locked on level 0")
			var cash := game.money
			var cost := t.price()
			game.refresh()
			game.buttons.upgrade.pressed.emit()
			check(t.profile.level == 1 and game.money == cash-cost,label+"first paid upgrade")
			check(t.branch_choices_available() and not t.can_upgrade(),label+"must pick a path")
			game.refresh()
			check(game.buttons.power.visible and game.buttons.speed_branch.visible and game.buttons.upgrade.disabled,label+"branch menu")
			check(game.buttons.power.text != game.buttons.speed_branch.text,label+"branch captions")
			check(t.branch_hint("power") != t.branch_hint("speed"),label+"branch tips")
			cash = game.money
			game.issue("upgrade","")
			check(t.profile.level == 1 and game.money == cash,label+"ordinary upgrade cannot bypass choice")
			game.money = 0
			check(not game.choose_branch(slot,path) and t.branch.is_empty(),label+"no credits")
			game.money = cash
			check(not game.choose_branch(slot,"unknown"),label+"invalid path")
			cost = t.price()
			game.refresh()
			game.buttons["power" if path == "power" else "speed_branch"].pressed.emit()
			check(t.branch == path and t.profile.level == 2 and game.money == cash-cost,label+"one paid specialization")
			check(t.can_upgrade() and not t.branch_choices_available(),label+"path chosen")
			cash = game.money
			check(not game.choose_branch(slot,"speed" if path == "power" else "power"),label+"no switching paths")
			check(game.money == cash,label+"no duplicate purchase")
			check(not t.activate(game.units),label+"skill locked before level 3")
			game.refresh()
			check(game.buttons.skill.visible and game.buttons.skill.disabled,label+"ability preview")
			cost = t.price()
			game.buttons.upgrade.pressed.emit()
			check(t.profile.level == 3 and not t.can_upgrade() and game.money == cash-cost,label+"complete specialization")
			check(t.capacity() == 175 and t.integrity == 175,label+"same integrity caps")
			check(t.skill_data()[0] in t.branch_hint(path),label+"final ability metadata")
			game.start_wave()
			empty_units(game)
			game.activate_skill(slot,false)
			check(t.recharge == 0,label+"no eligible target means no cooldown")
			if kind == "radar_tower" and path == "speed":
				t.damage(42)
				game.refresh()
				game.buttons.skill.pressed.emit()
				check(t.integrity == 168,label+"restores missing integrity")
			else:
				var code := "D" if kind == "aa_gun" else ("T" if kind == "at_gun" else "I")
				var items := targets(game,t,code)
				game.refresh()
				check(game.buttons.skill.visible and not game.buttons.skill.disabled,label+"enabled ability button")
				check(game.buttons.skill.text.begins_with(t.skill_data()[0]),label+"active path caption")
				game.buttons.skill.pressed.emit()
				match kind:
					"mg_nest":
						check(damaged(items) == 3 if path == "power" else t.burst == 4,label+"branch effect")
					"mortar":
						if path == "power":
							check(t.shells == 2 and damaged(items) > 0,label+"scheduled pulses")
							t.advance_skill(0.8,game.units)
							check(t.shells == 0,label+"scheduled pulses finish")
						else:
							check(frozen(items) == 6,label+"time ring")
					"aa_gun":
						check(damaged(items) == (1 if path == "power" else 5),label+"distinct effect")
					"at_gun":
						check(damaged(items) == 1 if path == "power" else frozen(items) == 3,label+"distinct effect")
					"radar_tower":
						check(items[0].marked == 6 and items[6].marked == 6,label+"marks")
					"tesla":
						check(damaged(items) == 6 if path == "power" else frozen(items) == 4,label+"distinct effect")
					"sniper":
						check(damaged(items) == (1 if path == "power" else 3),label+"distinct effect")
			check(t.recharge > 0 and t.recharge <= t.skill_data()[1],label+"paid activation cooldown")
			var old_recharge := t.recharge
			game.activate_skill(slot,false)
			check(t.recharge == old_recharge,label+"cooldown not restarted")
			t.advance_skill(old_recharge,game.units)
			check(t.recharge == 0,label+"ability ready")
			game.activate_skill(slot,false)
			game.finish(false)
			check(t.recharge == 0 and t.burst == 0 and t.shells == 0 and t.skill_visual == 0,label+"end clears effects")
	game.queue_free()
	await create_timer(0.5).timeout
	print("Tower paths: ",checks," checks, ",failures," failures")
	quit(int(failures > 0))
