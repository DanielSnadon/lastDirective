extends SceneTree
# Real Main scene, two independent real battles, not AI or mock counters.
const LocalDuel = preload("res://scripts/core/local_duel.gd")
var checks := 0
var failures := 0
var host: Node

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func choose() -> void:
	host.open_menu()
	host.open_menu_page("quick")
	host.select_map("river")
	host.set_local_duel_mode()
	host.choose_mode(false)
	host.set_physics_process(false)

func simulate_clear(board: Node) -> void:
	# Deterministically set the enemy HP to zero, then use Battle's real
	# settlement; no fake wave counters or direct end result assignments.
	for e: Node in board.units:
		e.hp = 0
	board.wave.pending = ""
	board.settle()

func click_at(pos: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = pos
	host._unhandled_input(event)

func run() -> void:
	root.size = Vector2i(1600,800)
	host = load("res://scenes/main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	choose()
	var duel: Variant = host.local_duel
	check(duel.active and host.competitive_mode and not host.coop.active and not host.duel_enabled and host.rival == null,"local duel choice starts two-player mode not AI/coop")
	var p2: Node = duel.p2
	check(is_instance_valid(p2) and p2 != host and p2.rival == null and p2.competitive_mode,"second actual Battle, no AI")
	check(host.map_id == p2.map_id and host.money == p2.money and host.hp == p2.hp and host.active_difficulty_id == p2.active_difficulty_id and host.wave.groups == p2.wave.groups and host.wave.steps == p2.wave.steps,"equal map/difficulty/cash/hp/waves")
	check(is_instance_valid(duel.renderer) and duel.renderer != host.diorama,"two actual independent 3D views")
	var selected: String = host.active_build_slots.keys()[0]
	var other: String = host.active_build_slots.keys()[1]
	var initial: int = host.money
	click_at(host.to_global(duel.p1_point(host,host.active_build_slots[selected])))
	check(host.selected == selected,"P1 projected click selects correct grid")
	click_at(host.to_global(LocalDuel.P2_RECT.position+LocalDuel.P2_RECT.size/2))
	check(host.selected == selected,"P2 map cannot select P1 grid")
	check(duel.apply_remote(host,{"slot":selected,"action_key":"build:mg_nest"}).accepted,"P2 places actual tower")
	check(p2.towers.has(selected) and not host.towers.has(selected) and p2.money < initial and host.money == initial,"P2 tower and budget independent")
	host.issue("build","mg_nest")
	check(host.towers.has(selected) and p2.towers.has(selected) and host.money == p2.money and host.towers[selected] != p2.towers[selected],"same coordinate genuinely separate towers")
	var previous_mode: int = host.towers[selected].mode
	host.change_mode()
	host.maintenance("demolish",selected)
	check(host.towers[selected].mode == previous_mode and not host.pending_sale,"P1 cannot use unavailable P2 actions")
	var p2_cash: int = p2.money
	check(not duel.apply_remote(host,{"slot":selected,"action_key":"build:mg_nest"}).accepted and p2.money == p2_cash,"P2 duplicate build refused")
	check(not duel.apply_remote(host,{"slot":"z9","action_key":"build:mg_nest"}).accepted and p2.money == p2_cash,"invalid coordinate refused")
	host.request_wave_start()
	check(duel.ready[0] and not duel.ready[1] and not host.wave.active and not p2.wave.active,"one ready cannot start wave")
	host.start_wave()
	check(not host.wave.active and not p2.wave.active,"direct start cannot bypass ready barrier")
	var epoch: int = duel.plan_epoch
	check(duel.apply_remote(host,{"slot":other,"action_key":"select"}).accepted,"P2 selects independent cursor")
	check(host.selected == selected and duel.ready[0] and duel.plan_epoch == epoch,"P2 selection does not invalidate P1 readiness")
	check(not duel.set_ready(host,2,true,epoch-1),"stale plan epoch rejected")
	check(duel.set_ready(host,2,true,epoch),"P2 ready accepted")
	check(host.wave.active and p2.wave.active and host.wave.index == 1 and p2.wave.index == 1 and duel.round_open,"same first wave starts")
	check(host.units.size() == p2.units.size() and host.wave.pending == p2.wave.pending,"same scheduled spawns")
	check(not duel.set_ready(host,2,true),"no readiness during active round")
	simulate_clear(host)
	check(host.wave.active == false and p2.wave.active and duel.round_open,"P1 clear waits for P2")
	check(not duel.set_ready(host,1,true),"P1 cannot advance alone")
	simulate_clear(p2)
	duel.tick_after_p1(host,0)
	check(not duel.round_open and duel.can_ready(host) and host.wave.index == p2.wave.index and result_empty(duel),"next wave barrier reopens only after both clear")
	host.request_wave_start()
	check(duel.set_ready(host,2,true),"second round ready")
	check(host.wave.index == 2 and p2.wave.index == 2 and host.wave.active and p2.wave.active,"second identical round")
	# Simulate actual breach on both in same physics step.
	host.hp = 1.0
	p2.hp = 1.0
	for board: Node in [host,p2]:
		var unit: Node = board.units[0]
		unit.progress_ratio = 0.99999
		unit.breach = 2
	# Remove towers from both boards so they cannot stop the imminent breach.
	for board: Node in [host,p2]:
		for tower: Node in board.towers.values():
			tower.free()
		board.towers.clear()
	host._physics_process(0.1)
	check(host.hp <= 0 and p2.hp <= 0 and duel.result == "НИЧЬЯ","simultaneous breaches score tie after both ticks")
	# Test asymmetric final completion using real final wave state.
	host.restart()
	p2 = duel.p2
	for board: Node in [host,p2]:
		board.wave.index = board.wave.limit - 1
	host.request_wave_start()
	duel.set_ready(host,2,true)
	check(host.wave.index == host.wave.limit and p2.wave.index == p2.wave.limit and host.phase == "" and p2.phase == "","competitive final is ordinary wave, no solo directive")
	# Actual first board clears but second continues. Pause even when P1 ended.
	simulate_clear(host)
	duel.tick_after_p1(host,0)
	check(host.ended and not p2.ended and duel.result.is_empty() and duel.can_act(host),"P2 remains playable after P1 clears final")
	host.toggle_pause()
	check(host.paused and p2.paused,"pause works after P1 finishes")
	host.toggle_pause()
	check(not host.paused and not p2.paused,"resume works after P1 finishes")
	host.hp = 14
	p2.hp = 10
	simulate_clear(p2)
	duel.tick_after_p1(host,0)
	check(duel.result == "ПОБЕДИЛ P1" and host.ended and p2.ended,"both final clear score HP")
	host.open_menu()
	check(not duel.active and not host.competitive_mode and not is_instance_valid(duel.p2) and not is_instance_valid(duel.renderer),"menu disposes second battle and viewport")
	host.open_menu_page("quick")
	host.set_duel(false)
	host.choose_mode(false)
	check(not duel.active and not host.competitive_mode and not host.coop.active,"ordinary solo preserved")
	host.open_menu()
	host.queue_free()
	await create_timer(0.7).timeout
	print("Local head-to-head duel: ",checks," checks, failures: ",failures)
	quit(int(failures > 0))

func result_empty(duel: Variant) -> bool:
	return duel.result.is_empty()
