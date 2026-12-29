# Natural finalized transcripts, not a physical microphone measurement.
extends SceneTree
const Parser := preload("res://scripts/voice/parser.gd")
const Runtime := preload("res://scripts/voice/local_vosk.gd")
const Game := preload("res://scripts/core/main.gd")
const Tower := preload("res://scripts/core/tower.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func signature(items: Array) -> Array:
	var result := []
	for a: Dictionary in items:
		if a.kind == "order":
			result.append("%s:%s:%s" % [a.order.action,a.order.target,a.order.tower_type+a.order.ability_name])
		elif a.kind == "wave":
			result.append("wave")
		else:
			result.append("%s:%s" % [a.action,a.arg])
	return result

func run() -> void:
	var p := Parser.new()
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/voice/natural_variants.json"))
	var positives := 0
	var negatives := 0
	var seen := {}
	for item: Dictionary in cases:
		check(not seen.has(item.phrase),"Unique test phrase: "+item.phrase)
		seen[item.phrase] = true
		if item.expect.is_empty():
			negatives += 1
		else:
			positives += 1
		for map: String in ["river","port","ridge"]:
			var actual := signature(p.parse_utterance(item.phrase,map,false))
			check(actual == item.expect,"%s [%s]: %s, expected %s" % [item.phrase,map,actual,item.expect])
	for phrase: String in ["держитесь друзья","мы вместе","не отступаем","держим позицию","не унывать","команда держитесь","все вместе","вперед друзья","выше нос","держимся до конца","выстоим вместе"]:
		check(p.rally_count(p.normalize(phrase)) == 1,"Exact game-only combat cheer "+phrase)
	check(p.rally_count("держимся до конца сегодня хорошая погода") == 0,"Unknown speech cannot become game rally")
	# Every additional Vosk prompt is a known literal command/cheer.
	# Lexicon verification uses the separate Python generator and the
	# actual bundled acoustic model; no Windows microphone is claimed.
	var prompts: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/voice_natural_grammar.json"))
	var grammar: Array = JSON.parse_string(FileAccess.get_file_as_string(Runtime.COMMAND_GRAMMAR))
	check(FileAccess.get_sha256(Runtime.COMMAND_GRAMMAR) == Runtime.GRAMMAR_HASH,"Vosk grammar resource hash")
	check(grammar.size() > 5500 and "[unk]" in grammar,"Expanded finite grammar with unknown branch")
	for phrase: String in prompts:
		check(phrase in grammar,"Verified prompt bundled: "+phrase)
		check(not p.parse_utterance(phrase,"river",false).is_empty() or p.rally_count(p.normalize(phrase)) > 0,"Grammar prompt recognized: "+phrase)
	# Exercise the exact entry points the user uses: real Voice node,
	# finalized speech and F2, actual Battle object and shared state.
	root.size = Vector2i(1600,800)
	var game: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.select_map("river")
	game.choose_mode(false)
	await process_frame
	var voice: Node = game.get_node("Voice")
	var slot: String = game.selected
	game.money = 10000
	var before := game.money
	voice._on_final(1.0,"разверни радиолокационную станцию на "+slot,voice._generation)
	var tower: Tower = game.towers.get(slot)
	check(tower != null and tower.kind == "radar_tower" and game.money == before-Tower.DATA.radar_tower[0],"Natural speech builds actual tower")
	if tower:
		voice.submit_text("повысь до следующего уровня "+slot)
		check(tower.profile.level == 1,"F2 literal synonym upgrades rank 1")
		before = game.money
		voice.submit_text("на "+slot+" возьми направление Купол")
		check(tower.branch == "speed" and tower.profile.level == 2 and game.money<before,"Target-first named branch changes actual rank")
		voice._on_final(1.0,"подними уровень выбранной башни",voice._generation)
		check(tower.profile.level == 3,"Selected tower synonym upgrades rank 3")
		tower.damage(20)
		voice.submit_text("проведи ремонт на "+slot)
		check(tower.integrity == tower.capacity(),"Natural repair restores actual tower")
		voice.submit_text("продай башню в клетке "+slot)
		check(game.pending_sale == tower,"Natural sale phrase requests confirmation only")
		voice.submit_text("отмени продажу")
		check(game.pending_sale == null and game.towers.has(slot),"Exact cancellation preserves tower")
		var other: String = "d6" if slot != "d6" else "b2"
		voice._on_final(1.0,"перенеси курсор на клетку "+other,voice._generation)
		check(game.selected == other,"Natural selection moves actual P1 cursor")
		voice._on_final(1.0,"включи воздушную поддержку сюда",voice._generation)
		check(game.timers.airstrike > 0 and game.impact == game.marks[other],"Selected natural support uses actual cell")
		voice.submit_text("артиллерийский залп "+slot)
		check(game.timers.artillery > 0 and game.impact == game.marks[slot],"Exact support synonym targets actual addressed cell")
	voice.submit_text("заморозь игру")
	check(game.paused,"Natural pause reaches actual match")
	voice.submit_text("разморозь игру")
	check(not game.paused,"Natural resume reaches actual match")
	voice.submit_text("начать новую волну")
	check(game.wave.active,"Natural wave command starts actual wave")
	game.queue_free()
	await create_timer(0.5).timeout
	print("Natural variants: ",positives," accepted, ",negatives," rejected; ",prompts.size()," grammar prompts; ",checks," checks, ",failures," failures")
	quit(int(failures > 0))
