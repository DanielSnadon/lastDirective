# Deterministic game-coordinate parser and actual Voice-node routing.
# The board decides if a cell may be built on / targeted in a given map.
extends SceneTree

var checks := 0
var failures := 0
var events: Array[String] = []
var parser := preload("res://scripts/voice/parser.gd").new()

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func signature(items: Array) -> Array[String]:
	var result: Array[String] = []
	for a: Dictionary in items:
		if a.kind == "order":
			result.append("%s:%s:%s" % [a.order.action,a.order.target,a.order.tower_type+a.order.ability_name])
		elif a.kind in ["tactic","maintenance"]:
			result.append("%s:%s" % [a.action,a.arg])
		elif a.kind == "wave":
			result.append("wave")
	return result

func run() -> void:
	# Full board, every ASCII coordinate and canonical spoken alias.
	var spoken_columns := ["а","бэ","си","дэ","е","эф","джи","эйч","ай","джей","ка","эль","эм","эн","оу","пи"]
	var spoken_rows := ["один","два","три","четыре","пять","шесть","семь","восемь","девять"]
	for column: int in 16:
		for row: int in 9:
			var cell := "abcdefghijklmnop"[column]+str(row+1)
			var said: String = spoken_columns[column]+" "+spoken_rows[row]
			check(parser.coordinate_id(cell.to_upper()) == cell,"Canonical "+cell)
			check(parser.coordinate_id(said) == cell,"Spoken "+said)
			check(parser.coordinate_id(spoken_rows[row]+" "+spoken_columns[column]) == cell,"Reverse spoken "+said)
			check(parser.coordinate_id(str(row+1)+cell[0]) == cell,"Reverse written "+cell)
			for map: String in ["river","port","forest"]:
				var commands := parser.parse_utterance("пулемёт на "+said,map)
				check(signature(commands) == ["build:"+cell+":mg_nest"],map+" builds "+said)
				if commands.size() == 1:
					check(commands[0].label.ends_with(cell.to_upper()),"Visible coordinate "+cell)
			check(signature(parser.parse_utterance("позиция "+cell,"river")) == ["select:"+cell],"Select "+cell)
			check(signature(parser.parse_utterance("улучши "+cell,"river")) == ["upgrade:"+cell+":"],"Upgrade "+cell)
			check(signature(parser.parse_utterance("залп на "+cell,"port")) == ["ability:"+cell+":artillery"],"Target any valid cell "+cell)
	var examples := [
		["поставь радар на вэ два", ["build:b2:radar_tower"]],
		["позиция c3", ["select:c3"]],
		["клетка 6D", ["select:d6"]],
		["клетка шесть дэ", ["select:d6"]],
		["позиция девять пи", ["select:p9"]],
		["поставь радар на восемь эн", ["build:n8:radar_tower"]],
		["пулемёт на В2", ["build:b2:mg_nest"]],
		["пулемёт на х2", ["build:h2:mg_nest"]],
		["пулемёт на и3", ["build:i3:mg_nest"]],
		["пульмет на эйч семь", ["build:h7:mg_nest"]],
		["пастафьпулеметнааодин", ["build:a1:mg_nest"]],
		["нааодинпулемет", ["build:a1:mg_nest"]],
		["пулемёт на бэдва", ["build:b2:mg_nest"]],
		["пулемёт на а-1", ["build:a1:mg_nest"]],
		["поставь теслу на клетку джей пять", ["build:j5:tesla"]],
		["улучшиаодин", ["upgrade:a1:"]],
		["активируй навык на c3", ["skill:c3:"]],
		["выбери ветку мощи на f6", ["branch_power:f6"]],
		["смени приоритет на k7", ["target:k7"]],
		["почини a1", ["repair:a1"]],
		["снеси а один", ["demolish:a1"]],
		["пулемёт на a1 и прокачай его потом залп на d4", ["build:a1:mg_nest","upgrade:a1:","ability:d4:artillery"]],
		["пулемёт на а один а радар на бэ два", ["build:a1:mg_nest","build:b2:radar_tower"]],
		["пулемёт на а, один, потом радар на бэ два", ["build:a1:mg_nest","build:b2:radar_tower"]],
		["пулемёт на пост", ["build:bridge:mg_nest"]],
		["радар на склат", ["build:depot:radar_tower"]],
		["скорость х2", ["speed:2"]],
		["отправь бегуна", ["send:S"]], ["отправь тяжёлого", ["send:H"]],
		["пусти тень", ["send:C"]], ["пошли искру", ["send:R"]],
		["отправь щит", ["send:V"]], ["пусти мотылька", ["send:M"]]
	]
	for a: Array in examples:
		var actual := signature(parser.parse_utterance(a[0],"river"))
		check(actual == a[1],"Example %s: %s, expected %s" % [a[0],actual,a[1]])
	var strict := parser.parse("пулемёт на а один","river")
	check(strict.action == "build" and strict.target == "a1", "Legacy strict entry accepts coordinate")
	check(parser.tactical("позиция си три","port") == ["select","c3"],"Legacy tactic entry accepts coordinate")
	check(parser.maintenance("почини бэ два","river").get("slot_id","") == "b2","Legacy maintenance entry accepts coordinate")
	var rejected := ["пулемёт на a10","пулемёт на q2","пулемёт на о два","пулемёт на бэ","пулемёт на два",
		"пулемёт на бэ или вэ два","пулемёт на а один два","пулемёт на а один или си три","пулемёт на a1 и b2","пулемёт на a1 и z9",
		"пулемёт на a1 и бэ","пулемёт на a1 и один","пулемёт на в два","пулемёт на и два","пулемёт на и один",
		"пулемёт на A01","пулемёт на A11","пулемёт на B0","пулемёт на C10","пулемёт на a1b2","а один","a1",
		"сегодня позиция c3 выглядит хорошо","на a1","не пулемёт на а один","неулучшиаодин","пулемёт на неаодин",
		"пулемёт на a1 работает хорошо","он сказал поставь пулемёт на а один","у нас на a1 стоит пулемёт","пулемёт на бэ вэ два",
		"позиция а один второй","пулемёт на дж два","пулемёт на бэ десять","пулемёт на x9","пулемёт на а один и кью четыре",
		"пулемёт на мост и бэ десять","снеси a1 и подтверди снос","начни волну и a10","улучши q2","позиция l10","залп на a0"]
	for s: String in rejected:
		check(parser.parse_utterance(s,"river",false).is_empty(),"Reject "+s)
		check(parser.parse_utterance(s,"port",true).is_empty(),"Combat reject "+s)
	# The exact finalized audio route and typed route emit canonical IDs;
	# no need to fake a Windows microphone or pretend terrain availability.
	var voice = preload("res://scripts/voice/voice.gd").new()
	root.add_child(voice)
	voice.command_parsed.connect(func(c: Dictionary) -> void: events.append("speech:%s:%s:%s" % [c.action,c.target,c.tower_type+c.ability_name]))
	voice.text_command_parsed.connect(func(c: Dictionary) -> void: events.append("text:%s:%s:%s" % [c.action,c.target,c.tower_type+c.ability_name]))
	voice.tactical_requested.connect(func(a: String,b: String) -> void: events.append(a+":"+b))
	voice.tower_skill_requested.connect(func(s: String, spoken: bool) -> void: events.append("skill:%s:%s"%[s,spoken]))
	voice._on_map_changed("river")
	voice._on_final(1.0,"пулемёт",voice._generation)
	check(events == ["speech:none::"],"No build with missing cell")
	voice._on_final(1.0,"а один",voice._generation)
	check(events == ["speech:none::","speech:build:a1:mg_nest"],"Split object and spoken cell")
	events.clear()
	voice._on_final(1.0,"си три",voice._generation)
	check(events == ["speech:none::"] and voice.last_interpretation.contains("C3"),"Bare cell waits, shows uppercase cell")
	voice._on_final(1.0,"радар",voice._generation)
	check(events == ["speech:none::","speech:build:c3:radar_tower"],"Reverse split exact cell then object")
	events.clear()
	voice._on_final(1.0,"улучши",voice._generation)
	voice._on_final(1.0,"дэ четыре",voice._generation)
	check(events == ["speech:none::","speech:upgrade:d4:"],"Split upgrade")
	events.clear()
	voice._on_final(1.0,"залп",voice._generation)
	voice._on_final(1.0,"эль семь",voice._generation)
	check(events == ["support_selected:artillery:@selected","speech:none::"],"Bare ability applies to selected immediately; following bare cell does not fire twice")
	events.clear()
	voice._on_final(1.0,"бэ два",voice._generation)
	voice._on_final(1.0,"залп",voice._generation)
	check(events == ["speech:none::","speech:ability:b2:artillery"],"Reverse split ability target")
	events.clear()
	voice._on_final(1.0,"позиция",voice._generation)
	voice._on_final(1.0,"эйч семь",voice._generation)
	check(events == ["speech:none::","select:h7"],"Split explicit selection")
	events.clear()
	voice._on_final(1.0,"пулемёт",voice._generation)
	voice._on_final(1.0,"а десять",voice._generation)
	check(events == ["speech:none::","speech:none::"],"Invalid row never spends")
	events.clear()
	voice._on_final(1.0,"пулемёт",voice._generation)
	voice._on_final(1.0,"на не а один",voice._generation)
	check(events == ["speech:none::","speech:none::"],"Negated second part never executes")
	events.clear()
	voice._on_final(1.0,"пулемёт",voice._generation)
	voice._on_map_changed("port")
	voice._on_final(1.0,"а один",voice._generation)
	check(events == ["speech:none::","speech:none::"],"Map change discards pending object")
	voice._clear_continuation()
	events.clear()
	voice._on_final(1.0,"пулемёт",voice._generation)
	voice._pending_until = Time.get_ticks_msec()-1
	voice._on_final(1.0,"а один",voice._generation)
	check(events == ["speech:none::","speech:none::"],"Expired building fragment")
	events.clear()
	voice.submit_text("пулемёт на В2")
	voice.submit_text("выбери позицию с три")
	voice.submit_text("активируй навык на e3")
	check(events == ["text:build:b2:mg_nest","select:c3","skill:e3:false"],"Actual typed route selection, build and skill")
	voice.queue_free()
	await process_frame
	print("Coordinate checks: ",checks,", failures: ",failures)
	quit(int(failures > 0))
