extends SceneTree

var parser := preload("res://scripts/voice/parser.gd").new()
var events: Array[String] = []
var failures := 0
var checks := 0
var started := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func keys(items: Array) -> Array:
	var result := []
	for item: Dictionary in items:
		match item.kind:
			"order":
				var c: Dictionary = item.order
				result.append("%s:%s:%s" % [c.action,c.target,c.tower_type+c.ability_name])
			"tactic","maintenance":
				result.append("%s:%s" % [item.action,item.arg])
			"wave":
				result.append("wave")
	return result

func run() -> void:
	var cases: Array = [
		["ну давай поставь элитку у моста, пожалуйста",["build:bridge:aa_gun"]],
		["короче поставь ракетку на брод",["build:ford:aa_gun"]],
		["зенит ка на мост",["build:bridge:aa_gun"]],
		["поставь зеникта на мост",["build:bridge:aa_gun"]],
		["пулемет на мост зенитку у брода",["build:bridge:mg_nest","build:ford:aa_gun"]],
		["пулемет на мосд",["build:bridge:mg_nest"]],
		["ПуЛЕ МЁТНА МО СТ",["build:bridge:mg_nest"]],
		["залб на бродд",["ability:ford:artillery"]],
		["поставь полемет на склад",["build:depot:mg_nest"]],
		["у моста поставь пулемёт",["build:bridge:mg_nest"]],
		["на склад радар поставь",["build:depot:radar_tower"]],
		["построй зенитку мост",["build:bridge:aa_gun"]],
		["размести башню тесла рядом с мельницей",["build:mill:tesla"]],
		["построй радар возле склада, потом улучши башню на мосту",["build:depot:radar_tower","upgrade:bridge:"]],
		["ну поставь элитку на мост и прокачай ее, потом начни волну",["build:bridge:aa_gun","upgrade:bridge:","wave"]],
		["зенитка на мост и на брод миномет",["build:bridge:aa_gun","build:ford:mortar"]],
		["поставь радар на склад улучши мост начни волну",["build:depot:radar_tower","upgrade:bridge:","wave"]],
		["поставь радар на склад, поставь пулемет на мост, следующая волна",["build:depot:radar_tower","build:bridge:mg_nest","wave"]],
		["начни волну и ускорь",["wave","speed:2"]],
		["слушай подожди секундочку поставь зенитку на мост пожалуйста",["build:bridge:aa_gun"]],
		["я тут задумался, поставь зенитку на мост, какая-то странная музыка",["build:bridge:aa_gun"]],
		["сегодня хороший день поставь радар на склад у меня отличное настроение",["build:depot:radar_tower"]],
		["покажи карту противника, потом покажи мою карту",["rival_map:show","rival_map:hide"]],
		["открой вкладку приказов и закрой приказы",["orders_tab:show","orders_tab:hide"]],
		["выбери ветку мощности на мосту",["branch_power:bridge"]],
		["путь эхо на мост",["branch_named:эхо:bridge"]],
		["поставь на брод ракетку",["build:ford:aa_gun"]],
		["включи навык на мельнице",["skill:mill:"]],
		["приблизься к воротам",[]],
		["не ставь ракетку на мост",[]],
		["не надо ставить зенитку на мост и на склад радар",[]],
		["я сказала поставь зенитку на мост",[]],
		["например радар на мост",[]],
		["а можно ли зенитку на мост",[]],
		["поставь пулемет на мост или на брод",[]],
		["поставь радар на мост и брод",[]],
		["поставь радар и зенитку на мост",[]],
		["поставь зенитку на форт",[]],
		["поставь что-нибудь на мост",[]],
		["у моста гуляют дети",[]],
		["на мост",[]],
		["ракетка",[]],
		["снеси мост затем подтверждаю снос",[]],
		["подтверждаю снос сейчас",[]],
		["поставь пулемет на мост и снеси склад",[]],
		["снеси мост",["demolish:bridge"]],
		["подтверждаю снос",["confirm:"]],
		["почини мост",["repair:bridge"]],
		["огонь на себя",[]],
		["поставь радар на склад, выйти в меню",[]],
		["шум шум шум э",[]],
	]
	for item: Array in cases:
		var actual := keys(parser.parse_utterance(item[0],"river"))
		check(actual == item[1],"%s: expected %s, got %s" % [item[0],item[1],actual])
	for id: String in ["canyon","tundra","marsh","forest","station","quarry","islands","ridge"]:
		check(keys(parser.parse_utterance("поставь ракетку у моста",id)) == ["build:bridge:aa_gun"],"map "+id)
	check(keys(parser.parse_utterance("ну давай поставь элитку у причала и улучши ее","port")) == ["build:pier:aa_gun","upgrade:pier:"],"port aliases")
	check(keys(parser.parse_utterance("пулемет на мост","port")).is_empty(),"foreign place port")
	check(keys(parser.parse_utterance("поставь зенитку на мост","unknown")).is_empty(),"unknown map")
	check(keys(parser.parse_utterance("импульс маяк","port",true)) == ["ability:beacon:emp_flare"],"only phase shortcut")
	check(keys(parser.parse_utterance("импульс маяк","port")).is_empty(),"no early shortcut")
	# Route the finalized transcript through the same actual Voice Node used
	# by the GUI. No fake microphone availability or actual Windows input.
	var voice := preload("res://scripts/voice/voice.gd").new()
	root.add_child(voice)
	voice.command_parsed.connect(func(c: Dictionary) -> void: events.append("speech:%s:%s:%s" % [c.action,c.target,c.tower_type+c.ability_name]))
	voice.text_command_parsed.connect(func(c: Dictionary) -> void: events.append("text:%s:%s:%s" % [c.action,c.target,c.tower_type+c.ability_name]))
	voice.start_wave_requested.connect(func() -> void: events.append("wave"))
	voice.tactical_requested.connect(func(a: String,b: String) -> void: events.append(a+":"+b))
	voice.maintenance_requested.connect(func(a: String,b: String) -> void: events.append(a+":"+b))
	voice.last_directive_requested.connect(func() -> void: events.append("directive"))
	voice._on_map_changed("forest")
	voice._on_final(1.0,"ну поставь элитку на мост и прокачай ее потом начни волну",voice._generation)
	check(events == ["speech:build:bridge:aa_gun","speech:upgrade:bridge:","wave"],"actual speech ordered")
	check(voice.last_interpretation.contains("(3)") and voice.last_interpretation.contains("Зенитка"),"recognized correction feedback")
	events.clear()
	voice.submit_text("карта противника и моя карта")
	check(events == ["rival_map:show","rival_map:hide"],"actual UI view")
	events.clear()
	voice._on_final(1.0,"не ставь элитку на мост",voice._generation)
	check(events == ["speech:none::"] and voice.last_interpretation.begins_with("Не понял"),"reject feedback")
	events.clear()
	voice._on_final(1.0,"поставь радар на склад",voice._generation-1)
	check(events.is_empty(),"stale epoch rejected")
	voice._on_finale_phase_changed("last_directive")
	voice.submit_text("поставь радар на склад потом огонь на себя")
	check(events.is_empty(),"final window exclusive")
	voice.submit_text("огонь на себя")
	check(events == ["directive"],"final exact")
	voice._on_finale_phase_changed("")
	events.clear()
	var reset_after := func(_c: Dictionary) -> void: voice._on_map_changed("port")
	voice.command_parsed.connect(reset_after)
	voice._on_final(1.0,"поставь зенитку на мост и улучши ее",voice._generation)
	check(events == ["speech:build:bridge:aa_gun"],"epoch change stops remainder")
	voice.command_parsed.disconnect(reset_after)
	voice.queue_free()
	await process_frame
	# Bounded unrelated input, common typo samples and multiple commands.
	var began := Time.get_ticks_usec()
	for i: int in range(50):
		parser.parse_utterance("ну поставь ракетку у моста и улучши ее потом начни волну","forest")
		parser.parse_utterance("обычный разговор погода солнце и цветы вообще где-то все хорошо","river")
		parser.parse_utterance("поставь радар на склад усиль мост начни волну","river")
	var elapsed := (Time.get_ticks_usec()-began)/1000.0
	print("Free speech checks: ",checks,", failures: ",failures,", 150 transcripts ms: ",elapsed)
	quit(int(failures > 0))
