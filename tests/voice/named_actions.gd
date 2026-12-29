# Finalized transcripts + F2 through actual scene, not microphone audio.
extends SceneTree
const Game := preload("res://scripts/core/main.gd")
const Tower := preload("res://scripts/core/tower.gd")
const Enemy := preload("res://scripts/core/enemy.gd")
const Parser := preload("res://scripts/voice/parser.gd")
const Fusion := preload("res://scripts/voice/speech_fusion.gd")
const Forms := preload("res://scripts/voice/free_speech.gd")
const Names := {"mg_nest":"пулемёт","mortar":"миномёт","aa_gun":"зенитка","at_gun":"пушка","radar_tower":"радар","tesla":"тесла","sniper":"снайпер"}
var checks := 0
var failures := 0
var accepted := 0
var used := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func hyp(phrase: String) -> Dictionary:
	var words := []
	for word: String in phrase.split(" ",false):
		words.append({"word":word,"conf":0.97})
	return {"text":phrase,"result":words}

func normalize(value: String) -> String:
	return value.to_lower().replace("ё","е")

func only(items: Array, action: String, arg: String) -> bool:
	return items.size() == 1 and items[0].kind == "tactic" and items[0].action == action and items[0].arg == arg

func run() -> void:
	var p := Parser.new()
	var docs := FileAccess.get_file_as_string("res://docs/VOICE_COMMANDS.md")
	for kind: String in Tower.PATHS:
		for path: String in Tower.PATHS[kind]:
			var data: Array = Tower.PATHS[kind][path]
			var branch: String = data[0]
			var skill: String = data[2]
			check(docs.contains(branch) and docs.contains(skill),kind+" documented")
			check(only(p.parse_utterance("выбери ветку "+branch+" на D6","river"),"branch_named:"+normalize(branch),"d6"),kind+" named branch retains actual identity")
			check(only(p.parse_utterance("выбери ветку "+branch,"river"),"branch_named:"+normalize(branch),"@selected"),kind+" selected branch")
			check(only(p.parse_utterance(skill+" на D6","river"),"skill_named:"+normalize(skill),"d6"),kind+" named skill")
			check(only(p.parse_utterance(skill,"river"),"skill_named:"+normalize(skill),"@selected"),kind+" selected skill")
	var reject := ["выбери ветку неизвестный на d6","выбери ветку призма на q8","выбери ветку призма или титан на d6",
		"выбери ветку призма на d6 и b4","не выбирай ветку призма на d6","выбери ветку темпа",
		"шквал на q8","вспышка или залп","не шквал","активируй навык неизвестный на d6","залп q9","залп d6 или b4"]
	for text: String in reject:
		check(p.parse_utterance(text,"river").is_empty(),"Reject "+text)
	check(only(p.parse_utterance("улучши выбранную башню","river"),"upgrade_selected","@selected"),"selected upgrade")
	check(only(p.parse_utterance("улучшение ветки","river"),"upgrade_selected","@selected"),"selected path upgrade")
	var normal := p.parse_utterance("улучшение ветки на D6","river")
	check(normal.size() == 1 and normal[0].order.action == "upgrade" and normal[0].order.target == "d6","ordinary path upgrade explicit")
	check(only(p.parse_utterance("улучшение ветки Призма на D6","river"),"branch_named:призма","d6"),"named path request")
	check(only(p.parse_utterance("Залп","river"),"support_selected:artillery","@selected"),"bare support")
	for text: String in ["Залп D6","Залп шесть дэ","Залп дэ шесть","D6 Залп","Залп на D6"]:
		var orders := p.parse_utterance(text,"river")
		check(orders.size() == 1 and orders[0].kind == "order" and orders[0].order.action == "ability" and orders[0].order.target == "d6" and orders[0].order.ability_name == "artillery","Grid support "+text)
	var conflict := Fusion.choose(hyp("выбери ветку призма на D6"),hyp("выбери ветку молния на D6"),p,"river",false)
	check(conflict.reason != "" and conflict.text == "","Vosk conflicting named paths rejected")
	conflict = Fusion.choose(hyp("шквал на D6"),hyp("титан на D6"),p,"river",false)
	check(conflict.reason != "" and conflict.text == "","Vosk conflicting named skills rejected")
	# Actual game: every placed tower's two branch names and two skills.
	root.size = Vector2i(1600,800)
	var game: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.select_map("river")
	game.choose_mode(false)
	await process_frame
	var voice: Node = game.get_node("Voice")
	game.command_executed.connect(func(_value: Dictionary) -> void: accepted += 1)
	game.tower_skill_used.connect(func(_slot: String,_kind: String) -> void: used += 1)
	for kind: String in Tower.DATA:
		for branch_id: String in ["power","speed"]:
			game.restart()
			game.money = 10000
			var slot: String = game.selected
			var name: String = Tower.PATHS[kind][branch_id][0]
			var skill: String = Tower.PATHS[kind][branch_id][2]
			var other_path: String = "speed" if branch_id == "power" else "power"
			var other_skill: String = Tower.PATHS[kind][other_path][2]
			var other_name: String = Tower.PATHS[kind][other_path][0]
			var label := kind+"/"+branch_id+": "
			voice.submit_text("поставь "+Names[kind]+" на "+slot)
			var tower: Tower = game.towers.get(slot)
			check(tower != null and tower.kind == kind,label+"built by actual F2 handler")
			if not tower:
				continue
			var cash := game.money
			voice._on_final(1.0,"выбери ветку "+name+" на "+slot,voice._generation)
			check(tower.profile.level == 0 and game.money == cash,label+"no branch at level 0")
			voice.submit_text("улучшение ветки на "+slot)
			check(tower.profile.level == 1,label+"first upgrade via natural phrase")
			cash = game.money
			voice.submit_text("улучшение ветки на "+slot)
			check(tower.profile.level == 1 and tower.branch.is_empty() and game.money == cash and game.message.contains("выберите"),label+"level 1 asks branch, no spending")
			var wrong_name: String = "импульс" if kind != "mg_nest" else "призма"
			voice.submit_text("выбери ветку "+wrong_name+" на "+slot)
			check(tower.branch.is_empty() and game.money == cash and game.message.contains(name),label+"foreign branch rejected, names shown")
			var cost := tower.price()
			# One branch uses explicit coordinate and speech final, the
			# other uses selected cell and typed name.
			if branch_id == "power":
				voice._on_final(1.0,"улучшение ветки "+name+" на "+slot,voice._generation)
			else:
				voice.submit_text("выбери ветку "+name)
			check(tower.profile.level == 2 and tower.branch == branch_id and game.money == cash-cost,label+"exact actual branch purchased")
			cash = game.money
			voice.submit_text("выбери ветку "+other_name+" на "+slot)
			check(tower.profile.level == 2 and tower.branch == branch_id and game.money == cash,label+"cannot switch path")
			voice._on_final(1.0,skill+" на "+slot,voice._generation)
			check(tower.recharge == 0,label+"skill unavailable before rank 3")
			cost = tower.price()
			voice.submit_text("улучши выбранную башню")
			check(tower.profile.level == 3 and game.money == cash-cost,label+"selected path upgrade to rank 3")
			voice.submit_text(skill)
			check(tower.recharge == 0,label+"skill requires active wave")
			game.start_wave()
			for e: Enemy in game.units:
				e.free()
			game.units.clear()
			if kind == "radar_tower" and branch_id == "speed":
				tower.damage(42)
			else:
				var code := "D" if kind == "aa_gun" else "T" if kind == "at_gun" else "I"
				for i: int in 7:
					game.add_enemy(code)
					var e: Enemy = game.units.back()
					e.position = tower.position + Vector2(18.0+i*12.0,0)
					e.hp = 10000+i*10
			var prior := used
			voice.submit_text(other_skill+" на "+slot)
			check(tower.recharge == 0 and used == prior and game.message.contains(skill),label+"wrong named skill rejected, actual name shown")
			if branch_id == "power":
				voice._on_final(1.0,skill+" на "+slot,voice._generation)
			else:
				voice.submit_text(skill)
			check(tower.recharge > 0 and used == prior+1,label+"actual named skill activated once")
			var before := tower.recharge
			voice.submit_text(skill)
			check(tower.recharge == before and used == prior+1,label+"cooldown not restarted")
	# Global support name shortcuts in actual game; any board cell, not a
	# selected tower, is allowed. Existing cooldown validation still applies.
	game.restart()
	game.money = 1000
	game.selected = "d6"
	var prior := accepted
	voice._on_final(1.0,"Залп",voice._generation)
	check(game.timers.artillery > 0 and game.selected == "d6" and game.impact == game.marks.d6 and accepted == prior+1,"bare global support targets highlighted D6")
	prior = accepted
	voice.submit_text("Залп b3")
	check(accepted == prior,"existing support cooldown rejects repeated action")
	voice._on_final(1.0,"Импульс пять дэ",voice._generation)
	check(game.timers.emp_flare > 0 and game.impact == game.marks.d5,"spoken reverse coordinates for support")
	voice.submit_text("Авиа удар C4")
	check(game.timers.airstrike > 0 and game.impact == game.marks.c4,"split exact aviation word targets cell")
	game.queue_free()
	await create_timer(0.5).timeout
	print("Named voice actions: ",checks," checks, ",failures," failures")
	quit(int(failures > 0))
