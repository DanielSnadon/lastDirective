# godot --headless --script res://tests/qa/campaign.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const Campaign := preload("res://scripts/core/campaign.gd")
var game: Game
var failures := 0
var original_files: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func shadow_file(path: String) -> void:
	var present := FileAccess.file_exists(path)
	original_files[path] = {"existed":present,"bytes":FileAccess.get_file_as_bytes(path) if present else PackedByteArray()}
	if present:
		DirAccess.remove_absolute(path)

func restore_files() -> void:
	for path: String in original_files:
		var old: Dictionary = original_files[path]
		if old.existed:
			var file := FileAccess.open(path,FileAccess.WRITE)
			if file:
				file.store_buffer(old.bytes)
				file.close()
			else:
				check(false,"restore " + path)
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

func press(key: String) -> void:
	var b: Button = game.buttons[key]
	# Send the same mouse events that a user click produces.
	var point := b.get_global_rect().get_center()
	for down: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = point
		mouse.global_position = point
		mouse.pressed = down
		mouse.button_index = MOUSE_BUTTON_LEFT
		root.push_input(mouse,true)

func build_bonus_fixture(id: String) -> void:
	var mission := game.campaign.mission(id)
	var count := 0
	match mission.get("bonus",""):
		"developed","paths": count = 2
		"working": count = 3
		"master": count = 1
	if count == 0:
		return
	check(game.campaign_bonus_progress(id) == 0,"side quest is not granted on launch " + id)
	game.money = 3000
	var slots: Array = game.landmark_cells(game.map_id)
	for i: int in count:
		game.selected = slots[i]
		game.issue("build","mg_nest")
		if mission.bonus != "working":
			game.issue("upgrade","")
			game.choose_branch(slots[i],"power" if i == 0 else "speed")
			if mission.bonus == "master":
				game.issue("upgrade","")
	check(game.campaign_bonus_progress(id) == mission.goal,"actual tower-derived objective " + id)
	var first: Node = game.towers[slots[0]]
	var previous: Variant = first.integrity
	first.integrity = 0
	check(game.campaign_bonus_progress(id) == mission.goal-1,"broken tower not counted in side objective " + id)
	first.integrity = previous

func check_map_node_layout() -> void:
	var boxes: Array[Rect2] = []
	for data: Dictionary in Campaign.STORY:
		if not game.SLOTS.has(data.map):
			continue
		var b: Button = game.buttons["mission_"+data.id]
		check(b.visible,"visible campaign node " + data.id)
		var box := b.get_global_rect()
		for previous: Rect2 in boxes:
			check(not box.intersects(previous),"campaign map buttons do not overlap " + data.id)
		boxes.append(box)

func legacy_save_fixture(all_maps: Dictionary) -> void:
	# Written exactly like the old v1 ten-mission config, with no side-branch keys.
	var legacy_config := ConfigFile.new()
	legacy_config.set_value("campaign","version",1)
	legacy_config.set_value("campaign","selected","summit")
	legacy_config.set_value("campaign","training_completed",true)
	for i: int in 10:
		var id: String = Campaign.STORY[i].id
		legacy_config.set_value(id,"done",true)
		legacy_config.set_value(id,"bonus",i % 2 == 0)
		legacy_config.set_value(id,"attempts",i+2)
	check(legacy_config.save(Campaign.SAVE_PATH) == OK,"old save fixture")
	var old := Campaign.new()
	old.load_progress(all_maps)
	check(old.cleared_count(all_maps) == 10 and old.selected == "summit" and old.training_completed,"all original completions, selection and training preserved")
	for i: int in 10:
		var id: String = Campaign.STORY[i].id
		check(old.completed(id) and old.unlocked(id,all_maps) and old.bonus_earned(id) == (i%2 == 0) and old.records[id].attempts == i+2,"old mission unchanged "+id)
	check(old.unlocked("letters",all_maps) and not old.unlocked("signal",all_maps) and not old.unlocked("dawn",all_maps),"new branch opens without relocking old missions")
	old.record_result("letters",true,0,all_maps)
	check(old.completed("letters") and not old.bonus_earned("letters") and old.unlocked("signal",all_maps),"bonus optional; new step unlocked")
	old.record_result("letters",false,2,all_maps)
	check(old.completed("letters") and not old.bonus_earned("letters"),"replaying a loss preserves old completion")
	old.record_result("letters",true,2,all_maps)
	check(old.bonus_earned("letters") and old.records.letters.attempts == 3,"bonus earnable on replay")
	var again := Campaign.new()
	again.load_progress(all_maps)
	check(again.cleared_count(all_maps) == 11 and again.bonus_earned("letters") and again.records.letters.attempts == 3 and again.completed("summit"),"new branch saved alongside old progress")

func run() -> void:
	shadow_file(Campaign.SAVE_PATH)
	shadow_file("user://ui.cfg")
	root.size = Vector2i(1600,800)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.set_physics_process(false)
	check(game.menu_page == "home" and game.buttons.mhome_campaign.visible,"home")
	press("mhome_campaign")
	check(game.menu_page == "campaign" and game.buttons.mission_relay.visible,"interactive story map")
	check_map_node_layout()
	check(game.campaign.unlocked("relay",game.SLOTS),"first chapter available")
	press("mission_dock")
	check(game.campaign.selected == "dock" and game.buttons.campaign_silent.disabled,"locked mission inspect, launch disabled")
	game.choose_mode(false)
	check(game.in_menu,"locked mission guard")
	press("mission_relay")
	check(not game.buttons.campaign_silent.disabled,"available mission launch")
	press("campaign_silent")
	check(not game.in_menu and game.active_mission == "relay" and game.map_id == "river" and not game.duel_enabled,"first mission launched")
	game.finish(false)
	check(not game.campaign.completed("relay") and not game.campaign.unlocked("dock",game.SLOTS),"failed mission does not unlock")
	check(game.campaign_after.contains("Передохнём"),"friendly failure after-scene")
	game.open_menu()
	check(game.menu_page == "campaign","return to story map")
	press("campaign_silent")
	# Fixtures position the actual battle in its final window; the normal tick and
	# battle_ended signal resolve the victory. The existing smoke test covers play.
	game.wave.index = int(game.wave.get("limit")) if "limit" in game.wave else game.FINAL_WAVE
	game.wave.active = true
	game.enter_phase("last_directive")
	game.directive_pending = true
	game.tick(1.0/60)
	check(game.ended and game.campaign.completed("relay") and game.campaign.bonus_earned("relay"),"victory + optional objective recorded")
	check(game.campaign.unlocked("dock",game.SLOTS) and game.campaign.unlocked("gorge",game.SLOTS),"both branch nodes unlocked")
	check(game.campaign_after == game.campaign.mission("relay").after and game.campaign_unlocks.contains("Письмо с причала"),"victory narrative and newly opened routes")
	check(not game.campaign.unlocked("reed",game.SLOTS),"later convergence remains closed")
	game.open_menu()
	check(game.buttons.campaign_report.visible and game.campaign_report_visible,"completed mission report accessible")
	press("campaign_report")
	check(not game.campaign_report_visible,"report toggle to briefing")
	press("campaign_report")
	check(game.campaign_report_visible,"report toggle back")
	press("mission_dock")
	press("campaign_silent")
	check(game.map_id == "port" and game.duel_enabled and game.rival != null and game.active_mission == "dock","NPC duel launches the existing game mode")
	game.open_menu()
	check(not game.campaign.completed("dock") and not game.campaign.records.has("dock") and not game.duel,"abandonment does not unlock or alter quick mode")
	press("mnav_training")
	check(game.menu_page == "training" and game.buttons.river.visible and not game.buttons.defense.visible,"training page")
	press("river")
	press("training_guided")
	press("training_silent")
	check(not game.in_menu and game.practice_mode == "guided" and game.active_mission == "" and game.money == 1500,"practice entry")
	game.selected = "bridge"
	game.issue("build","mg_nest")
	game.issue("upgrade","")
	game.choose_branch("bridge","power")
	game.start_wave()
	game.update_practice()
	check(game.practice_flags.has("placed") and game.practice_flags.has("upgraded") and game.practice_flags.has("branch") and game.practice_flags.has("started"),"real practice actions")
	game.wave.pending = ""
	for enemy: Node in game.units:
		enemy.hp = 0
	game.settle()
	game.update_practice()
	check(game.practice_flags.has("cleared") and game.wave.preparation > 10000 and game.campaign.training_completed,"training completion and manual next wave")
	game.money = 4
	game.practice_refill()
	check(game.money == 1500,"practice-only refill")
	game.finish(true)
	check(game.campaign.cleared_count(game.SLOTS) == 1,"training victory never yields campaign credit")
	game.open_menu()
	press("mnav_quick")
	check(game.buttons.defense.visible and not game.buttons.mission_relay.visible,"quick page")
	press("silent")
	check(game.active_mission.is_empty() and game.practice_mode.is_empty() and game.money == 300,"ordinary quick match preserved")
	game.open_menu()
	game.queue_free()
	await process_frame
	var reloaded := Campaign.new()
	reloaded.load_progress(game.MAPS if is_instance_valid(game) else {"river":true,"port":true,"canyon":true,"tundra":true,"marsh":true})
	check(reloaded.completed("relay") and reloaded.training_completed and not reloaded.completed("dock"),"save reload")
	var all_maps := {}
	for data: Dictionary in Campaign.STORY:
		all_maps[data.map] = true
	# Integrated build: instantiate every real story map and use its actual final
	# state transition, including the three duel missions. Base five-map builds
	# still exercise all ten data-only gates below.
	if Game.SLOTS.size() == 10:
		game = load("res://scenes/main.tscn").instantiate()
		root.add_child(game)
		await process_frame
		game.set_physics_process(false)
		game.open_menu_page("campaign")
		for data: Dictionary in Campaign.STORY:
			game.select_campaign_mission(data.id)
			check(game.campaign.unlocked(data.id,game.SLOTS),"integrated gate "+data.id)
			game.choose_mode(false)
			check(game.map_id == data.map and game.duel_enabled == data.duel and game.wave.limit == data.waves,"integrated mission "+data.id)
			if data.get("side",false):
				build_bonus_fixture(data.id)
			game.wave.index = game.wave.limit
			game.wave.active = true
			game.enter_phase("last_directive")
			game.directive_pending = true
			game.tick(1.0/60)
			check(game.ended and game.campaign.completed(data.id),"integrated victory "+data.id)
			check(game.campaign_after == data.after,"mission-specific outcome "+data.id)
			if data.get("side",false):
				check(game.campaign.bonus_earned(data.id),"side objective persisted "+data.id)
			game.open_menu()
		check(game.campaign.cleared_count(game.SLOTS) == Campaign.STORY.size(),"integrated campaign finished")
		game.queue_free()
		await process_frame
	var all_story := Campaign.new()
	all_story.load_progress(all_maps)
	for data: Dictionary in Campaign.STORY:
		check(all_story.unlocked(data.id,all_maps),"story gate " + data.id)
		all_story.record_result(data.id,true,data.goal,all_maps)
	check(all_story.cleared_count(all_maps) == Campaign.STORY.size() and all_story.bonus_earned("summit") and all_story.bonus_earned("dawn"),"fourteen mission progression")
	legacy_save_fixture(all_maps)
	restore_files()
	await create_timer(0.5).timeout
	print("Campaign failures: ",failures)
	quit(int(failures > 0))
