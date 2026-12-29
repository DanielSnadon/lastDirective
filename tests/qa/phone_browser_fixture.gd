extends SceneTree
var fixture := ""
var host: Node
var duel_mode := false

func _initialize() -> void:
	call_deferred("run")

func dump() -> void:
	var phone: Node = host.coop_lan.phone
	var status := {
		"url":phone.url(),"pin":phone.pin,"connected":host.coop_lan.connected,
		"state":phone._state(),"host_waiting":host.coop_lan.host_waiting(),"game_money":host.money,
		"game_selected":host.selected,"game_towers":host.towers.keys(),"wave_active":host.wave.active
	}
	if duel_mode:
		var second: Node = host.local_duel.p2
		status.p2_money=second.money
		status.p2_selected=second.selected
		status.p2_towers=second.towers.keys()
		status.p2_wave_active=second.wave.active
		status.p2_paused=second.paused
	var f := FileAccess.open(fixture+".tmp",FileAccess.WRITE)
	f.store_string(JSON.stringify(status))
	f.close()
	DirAccess.rename_absolute(fixture+".tmp",fixture+".json")

func run() -> void:
	var directory := OS.get_environment("LD_PHONE_BROWSER_QA_DIR")
	if directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		quit(2)
		return
	fixture = directory.path_join("phone-fixture")
	root.size=Vector2i(1600,800)
	host=load("res://scenes/main.tscn").instantiate()
	root.add_child(host)
	host.set_physics_process(false)
	await process_frame
	host.open_menu_page("quick")
	host.select_map("river")
	duel_mode = OS.get_environment("LD_PHONE_DUEL_QA") == "1"
	if duel_mode:
		host.set_local_duel_mode()
	else:
		host.set_coop_mode()
	var port := int(OS.get_environment("LD_PHONE_PORT"))
	var err: Error=host.coop_lan.start_phone(port,"127.0.0.1")
	if err!=OK:
		printerr("PHONE FAIL: ",err)
		quit(2)
		return
	host.money=1000
	if duel_mode:
		host.local_duel.p2.money=1000
	host.refresh()
	dump()
	print("PHONE QA READY")
	while true:
		if FileAccess.file_exists(fixture+"-cmd.json"):
			var cmd: Variant=JSON.parse_string(FileAccess.get_file_as_string(fixture+"-cmd.json"))
			DirAccess.remove_absolute(fixture+"-cmd.json")
			match cmd.get("action"):
				"p1_build":
					host.selected=cmd.slot
					host.issue("build",cmd.get("kind","mg_nest"))
				"p1_ready":
					host.request_wave_start()
				"pause":
					host.paused=cmd.get("value",true)
					host.refresh()
				"quit":
					host.coop_lan.stop()
					host.queue_free()
					await process_frame
					quit()
					return
		dump()
		await create_timer(0.1).timeout
