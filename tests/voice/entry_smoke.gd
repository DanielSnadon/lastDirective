# godot --headless --script res://tests/voice/entry_smoke.gd -- --primitives
extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	root.size = Vector2i(1600,800)
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.select_map("river")
	game.choose_mode(false)
	await process_frame
	await process_frame
	var voice: Node = game.get_node("Voice")
	check(voice != null,"main scene contains Voice")
	if voice:
		var bridge: String = game.resolve_slot(game.map_id,"bridge")
		var mill: String = game.resolve_slot(game.map_id,"mill")
		var depot: String = game.resolve_slot(game.map_id,"depot")
		game.money = 1000
		# A finalized synthetic transcript enters the exact same handler as
		# the Windows Vosk worker; do not claim acoustic recognition here.
		voice._on_final(1.0,"на мост",voice._generation)
		check(not game.towers.has(bridge) and voice.last_interpretation.begins_with("Распознал позицию"),"incomplete heard place does not spend resources")
		voice._on_final(1.0,"пулемёт",voice._generation)
		check(game.towers.has(bridge) and game.towers[bridge].kind == "mg_nest","reported split transcript builds actual game object")
		game.reset("river")
		game.money = 1000
		voice._on_final(1.0,"пулемёт на пост",voice._generation)
		check(game.towers.has(bridge) and game.towers[bridge].kind == "mg_nest" and voice.last_interpretation.contains("«пост»"),"reported corrected transcript builds actual game object")
		game.reset("river")
		game.money = 1000
		voice._on_final(1.0,"Ну поставь элитку у моста, потом прокачай ее",voice._generation)
		check(game.towers.has(bridge),"corrected object built via live game scene")
		if game.towers.has(bridge):
			check(game.towers[bridge].kind == "aa_gun" and game.towers[bridge].profile.level == 1,"ordered second action upgraded same game object")
		check(voice.last_interpretation.contains("(2)"),"compound result feedback")
		voice.submit_text("Выбери ветку призмы на мосту")
		check(game.towers.has(bridge) and game.towers[bridge].branch == "power" and game.towers[bridge].profile.level == 2,"spoken visible branch name chooses actual path")
		voice._on_final(1.0,"Поставь пулемётную точку",voice._generation)
		check(not game.towers.has(mill) and voice.last_interpretation.begins_with("Распознал начало"),"split phrase waits for exact place in actual scene")
		voice._on_final(1.0,"у старой мельницы",voice._generation)
		check(game.towers.has(mill) and game.towers[mill].kind == "mg_nest","split phrase executed after literal place in actual scene")
		voice.submit_text("скорость х2")
		check(game.pace == 2,"visible speed shortcut")
		voice.submit_text("верни обычную скорость")
		check(game.pace == 1,"natural normal-speed request")
		var field: LineEdit = game.entry
		check(field != null,"game text input")
		if field:
			field.text_submitted.emit("На склад поставь радар и начни волну")
		check(game.towers.has(depot) and game.wave.active,"text route executes both actions in actual scene")
		voice.submit_text("не снеси мост")
		check(game.towers.has(bridge) and game.pending_sale == null,"negated maintenance blocked")
	# The local PCM queue never splices a dropped block into a new epoch.
	var queue = preload("res://scripts/voice/local_vosk.gd").new()
	queue._max_pending = 8
	var samples := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
	check(queue.submit(samples,10),"queue accepts first block")
	check(not queue.submit(samples,10) and queue._pending.is_empty(),"overflow reports drop")
	check(queue.submit(samples,11) and queue._pending.size() == 5 and queue._epoch == 11,"new epoch starts fresh")
	check(queue.submit(samples,12) and queue._pending.size() == 5 and queue._epoch == 12,"epoch replacement does not join audio")
	game.queue_free()
	await create_timer(0.5).timeout
	print("Voice entry smoke failures: ",failures)
	quit(int(failures > 0))
