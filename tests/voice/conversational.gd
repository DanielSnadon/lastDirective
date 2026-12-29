extends SceneTree
# More natural finalized game transcripts (not recorded microphone audio).
var parser := preload("res://scripts/voice/parser.gd").new()
var events: Array[String] = []
var failures := 0
var checks := 0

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
	var positive: Array = [
		["В общем, будь любезен, поставь пвошку у мостика",["build:bridge:aa_gun"]],
		["Короче, установим башню ПВО у холмика, заодно поставим пулемётную точку возле складика",["build:hill:aa_gun","build:depot:mg_nest"]],
		["На мостик поставим зениточку и сделай апгрейд ей",["build:bridge:aa_gun","upgrade:bridge:"]],
		["У мостика выставь пулемётную турель потом подними уровень этой башне",["build:bridge:mg_nest","upgrade:bridge:"]],
		["Повысь уровень башни на холме",["upgrade:hill:"]],
		["Восстанови башню около ворот",["repair:gate"]],
		["Поставь радар у склада, потом восстанови его",["build:depot:radar_tower","repair:depot"]],
		["Выбери ветку молнию у мостика",["branch_power:bridge"]],
		["Ветку на скорость на складе",["branch_speed:depot"]],
		["Выбери специализацию купола на мельнице",["branch_speed:mill"]],
		["Возьми ветку призмы на броде",["branch_power:ford"]],
		["Выбери путь полюса на высоте",["branch_speed:hill"]],
		["Выбери ветку на урон у склада",["branch_power:depot"]],
		["Покажи позицию у холма",["select:hill"]],
		["Переключись на мост",["select:bridge"]],
		["Выдели позицию возле входа",["select:gate"]],
		["Смени приоритет на броде",["target:ford"]],
		["Включи особую способность на мельнице",["skill:mill:"]],
		["Поставь зенитку на мост и включи способность там же",["build:bridge:aa_gun","skill:bridge:"]],
		["Примени умение на броде",["skill:ford:"]],
		["Активируй суперспособность на складе",["skill:depot:"]],
		["Покажи, пожалуйста, карту ИИ",["rival_map:show"]],
		["Открой карту соперника и вернись к моей карте",["rival_map:show","rival_map:hide"]],
		["Покажи поле соперника, потом переключить карту",["rival_map:show","rival_map:toggle"]],
		["Отряды",["orders_tab:show"]],
		["Список отрядов",["orders_tab:show"]],
		["Открой вкладку отрядов, потом к башням",["orders_tab:show","orders_tab:hide"]],
		["Открой отряды и вернись к управлению башнями",["orders_tab:show","orders_tab:hide"]],
		["Пусти отряд пехоты",["send:I"]],
		["Отправим бэтээр",["send:B"]],
		["Выпусти дрона",["send:D"]],
		["Отправляй танк",["send:T"]],
		["Запусти волну и ускорь игру",["wave","speed:2"]],
		["Погнали следующую",["wave"]],
		["Начнем следующий раунд",["wave"]],
		["Пора начинать волну",["wave"]],
		["Нажми старт",["wave"]],
		["Поставь игру на паузу, потом продолжай игру",["pause:","resume:"]],
		["Пауза на секунду",["pause:"]],
		["Скорость 2",["speed:2"]],
		["Скорость х2",["speed:2"]],
		["Верни обычную скорость",["speed:1"]],
		["Сделай быстрее",["speed:2"]],
		["Замедли игру",["speed:1"]],
		["Покажи справку, а потом сверни справку",["help:","close_help:"]],
		["Что говорить",["help:"]],
		["Выход в меню",["menu:"]],
		["Перезапусти бой",["restart:"]],
		["Поставь, ну, такую, радарную башню у склада",["build:depot:radar_tower"]],
		["В принципе поставь зенитную турель у мостика и ее же прокачай",["build:bridge:aa_gun","upgrade:bridge:"]],
		["Срочно размести башню снайпера у холмика",["build:hill:sniper"]],
		["Размести пулемётное укрепление у старой мельницы",["build:mill:mg_nest"]],
		["Установи электробашню у ворот",["build:gate:tesla"]],
		["Прошу создай радарную установку в депо",["build:depot:radar_tower"]],
		["Ну да, выставь пулемётчика на брод, следом прокачай его, вдобавок выбери ветку темпа там",["build:ford:mg_nest","upgrade:ford:","branch_speed:ford"]],
		["Поставь башню ПВО у мостика заодно построй радар на складе потом начни бой",["build:bridge:aa_gun","build:depot:radar_tower","wave"]],
	]
	for item: Array in positive:
		var actual := keys(parser.parse_utterance(item[0],"river"))
		check(actual == item[1],"%s: expected %s, got %s" % [item[0],item[1],actual])
	# Finalized transcripts resembling the player's reported Windows errors.
	# Every shortened/glued variant still has one exact object and one place.
	var slurred := ["пулемёт на мост","пулемёт на пост","пуле мет на пост","пулемётнамост","пулеметнапост",
		"пулемет мост","пулемет пост","поставьпулемётнапост","напостпулемёт","напостпоставьпулемет",
		"мне нужен пулемет на пост","мне бы пулемёт на мост","ну короче пожалуйста пулемёт на пост",
		"пулимет на мост","полемет на мост","пулемёт, на мосту"]
	for phrase: String in slurred:
		var accepted := parser.parse_utterance(phrase,"river")
		check(keys(accepted) == ["build:bridge:mg_nest"],"Slurred: "+phrase)
		check(parser.parse_utterance(phrase,"port").is_empty(),"Wrong map: "+phrase)
	var correction := parser.parse_utterance("пулемёт на пост","river")
	check(correction.size() == 1 and correction[0].get("correction","").contains("«пост»"),"visible location correction")
	check(keys(parser.parse_utterance("пулемёт на пост потом улучши его","river")) == ["build:bridge:mg_nest","upgrade:bridge:"],"corrected location stays local to the same instruction")
	for phrase: String in ["пост","напост","на мост","пулемёт","непулемётнамост","непоставьпулемётнамост",
		"поставьнепулемётнамост","пулемет намост и пост","пулемёт напост и брод","пулемёт у поста и у склада",
		"Мне нравится пулемёт на посту","Каньон. Все посты на связи.","Пост подготовлен.","Вид на пост",
		"Пулемёт на посту хорошо работает","я видел пулемёт на посту","я не хочу пулемёт на мост"]:
		check(parser.parse_utterance(phrase,"river",false).is_empty(),"Slurred reject: "+phrase)
		check(parser.parse_utterance(phrase,"river",true).is_empty(),"Slurred combat reject: "+phrase)
	# If the radio-captions update is present, also verify the exact lines
	# the fictional announcer can emit (both map vocabularies, both phases).
	if ResourceLoader.exists("res://scripts/audio/radio_transcripts.gd"):
		var radio_script: Script = load("res://scripts/audio/radio_transcripts.gd")
		for line: Array in radio_script.get_script_constant_map()["LINES"].values():
			for m: String in ["river","port"]:
				for c: bool in [false,true]:
					check(parser.parse_utterance(line[1],m,c).is_empty(),"Radio reject: "+line[1])
	var port_cases: Array = [
		["Выставь пвошку возле маячка",["build:beacon:aa_gun"]],
		["У причальчика поставь пулемётную точку",["build:pier:mg_nest"]],
		["Выбери ветку молнию у крепости",["branch_power:fort"]],
		["Установи радар у портового крана и улучши его",["build:crane:radar_tower","upgrade:crane:"]],
		["Почини башню у старого ангара",["repair:hangar"]],
		["Размести электробашню у докового склада",["build:dock:tesla"]],
	]
	for item: Array in port_cases:
		var actual := keys(parser.parse_utterance(item[0],"port"))
		check(actual == item[1],"%s: expected %s, got %s" % [item[0],item[1],actual])
	var negatives := [
		"Не ставь пвошку у мостика","Поставь радар на мост либо на склад","Поставь радар на мост или на брод","Поставь радар у мостика и депо",
		"Он говорил поставь пвошку у мостика","Мы обсуждали как установить башню ПВО на мосту","Предположим поставь пулемёт на мост","Как поставить радар у мостика",
		"Поставь радиолокатор возле маячка","Выбери ветку эхо у крепости","Радар на складе отлично работает",
		"На подходе новые отряды","Внимание на карте противника замечены изменения","Открой карту противника или свою карту","Карта противника выглядит интересно",
		"Отправь","Отправь два","Отправь два БТР","Пусти дрон и танк","Отряд пехоты","Включи способность",
		"Подтверди снос сейчас","Снеси мост и подтвердить снос","Восстанови неизвестное место","Восстанави мост","Поставь эту башню","Маячок","Пулемёт готов",
		"Не восстанавливай мост","Не выбирай ветку мощи на мосту","Если можно поставить башню на мост","Кто сказал поставить башню на мост",
		"Я спросила покажи карту ИИ","Пожалуйста, можешь рассказать как открыть отряды","Вышка на холме красивая","Мы говорили о пулемётной позиции",
		"Поставь катушку на мост и неизвестную башню","Закрой справку и выйди в меню","Что-то на складе сломалось","На той же позиции","Выбери ветку темпа",
		"Хорошая работа.","Ещё один этап позади.","Есть время перевести дух.","Мы на связи. Всё идёт по плану.","Новая глава истории. Запись открыта.",
		"Это учебный полигон. Здесь можно пробовать без спешки.","Зачёт получен. Хорошая работа!","Особый этап. Вся команда рядом.","Связь с командой сохранена. Последний этап.",
		"Задание выполнено. Новая запись в архиве.","Этот этап остаётся доступным. Можно попытаться снова."
	]
	for phrase: String in negatives:
		check(parser.parse_utterance(phrase,"river",false).is_empty(),"Reject: "+phrase)
		check(parser.parse_utterance(phrase,"river",true).is_empty(),"Combat reject: "+phrase)
	# Fuzz ordinary announcer-like chatter and foreign-map location mentions,
	# including terms also used by the game. No arbitrary substrings or noun
	# phrases embedded in sentences should accidentally execute.
	var prefixes := ["Сегодня","На экране","В записи","У нас","На тренировке","Вчера","В новом сообщении","В истории"]
	var subjects := ["карта","волна","пулемёт","мост","отряды","радар","склад","соперник"]
	for prefix: String in prefixes:
		for subject: String in subjects:
			var phrase := prefix+" "+subject+" выглядит необычно"
			check(parser.parse_utterance(phrase,"river",true).is_empty(),"Chatter reject: "+phrase)
	var voice := preload("res://scripts/voice/voice.gd").new()
	root.add_child(voice)
	voice.command_parsed.connect(func(c: Dictionary) -> void: events.append("speech:%s:%s:%s" % [c.action,c.target,c.tower_type+c.ability_name]))
	voice.text_command_parsed.connect(func(c: Dictionary) -> void: events.append("text:%s:%s:%s" % [c.action,c.target,c.tower_type+c.ability_name]))
	voice.tactical_requested.connect(func(a: String,b: String) -> void: events.append(a+":"+b))
	voice.maintenance_requested.connect(func(a: String,b: String) -> void: events.append(a+":"+b))
	voice.rally_called.connect(func() -> void: events.append("rally"))
	voice.last_directive_requested.connect(func() -> void: events.append("directive"))
	voice._on_map_changed("forest")
	voice._on_final(1.0,"ну поставь пвошку",voice._generation)
	check(events == ["speech:none::"] and voice.last_interpretation.begins_with("Распознал начало"),"no premature incomplete action")
	voice._on_final(1.0,"у мостика",voice._generation)
	check(events == ["speech:none::","speech:build:bridge:aa_gun"] and voice.last_interpretation.contains("двух фраз"),"literal location completes pending Vosk clause")
	events.clear()
	voice._on_final(1.0,"усиль",voice._generation)
	voice._on_final(1.0,"мост",voice._generation)
	check(events == ["speech:none::","speech:upgrade:bridge:"],"split upgrade")
	events.clear()
	voice._on_final(1.0,"поставь радар",voice._generation)
	voice._on_final(1.0,"улучши склад",voice._generation)
	check(events == ["speech:none::","speech:upgrade:depot:"],"new independent command supersedes pending")
	events.clear()
	voice._on_final(1.0,"поставь радар",voice._generation)
	voice._on_final(1.0,"мост и брод",voice._generation)
	voice._on_final(1.0,"на мост",voice._generation)
	check(events == ["speech:none::","speech:none::","speech:none::"],"ambiguous continuation cancels prefix")
	events.clear()
	voice._on_final(1.0,"поставь радар",voice._generation)
	voice._pending_until = Time.get_ticks_msec()-1
	voice._on_final(1.0,"на мост",voice._generation)
	check(events == ["speech:none::","speech:none::"],"expired prefix")
	events.clear()
	voice._on_final(1.0,"поставь радар",voice._generation)
	voice._on_map_changed("port")
	voice._on_final(1.0,"на причал",voice._generation)
	check(events == ["speech:none::","speech:none::"],"prefix discarded on map change")
	events.clear()
	voice.submit_text("поставь радар")
	voice.submit_text("на причал")
	check(events == ["text:none::","text:none::"],"text input does not hold a voice continuation")
	events.clear()
	voice._on_final(1.0,"снеси",voice._generation)
	voice._on_final(1.0,"на причал",voice._generation)
	check(events == ["speech:none::","speech:none::"],"demolition is never reassembled")
	events.clear()
	voice._on_final(1.0,"не ставь радар",voice._generation)
	voice._on_final(1.0,"на причал",voice._generation)
	check(events == ["speech:none::","speech:none::"],"negative prefix never held")
	# Both directions of a short endpoint split; no guessed object if the
	# recognizer only heard «на мост». Full new commands remain independent.
	voice._on_map_changed("river")
	events.clear()
	voice._on_final(1.0,"пулемёт",voice._generation)
	check(events == ["speech:none::"] and voice.last_interpretation.contains("Пулемёт"),"building alone asks for position")
	voice._on_final(1.0,"напост",voice._generation)
	check(events == ["speech:none::","speech:build:bridge:mg_nest"] and voice.last_interpretation.contains("из двух фраз") and voice.last_interpretation.contains("«пост»"),"clipped object and corrected glued place")
	events.clear()
	voice._on_final(1.0,"на мост",voice._generation)
	check(events == ["speech:none::"] and voice.last_interpretation.begins_with("Распознал позицию"),"position alone asks for object")
	voice._on_final(1.0,"пулемёт",voice._generation)
	check(events == ["speech:none::","speech:build:bridge:mg_nest"],"exact object closes reverse split")
	events.clear()
	voice._on_final(1.0,"напост",voice._generation)
	voice._on_final(1.0,"поставь радар",voice._generation)
	check(events == ["speech:none::","speech:none::"] and voice.last_interpretation.contains("Радар"),"new explicit request replaces position-first fragment")
	voice._on_final(1.0,"на склад",voice._generation)
	check(events == ["speech:none::","speech:none::","speech:build:depot:radar_tower"],"new explicit request gets its own position")
	events.clear()
	voice._on_final(1.0,"пулемёт",voice._generation)
	voice._on_final(1.0,"не на мост",voice._generation)
	check(events == ["speech:none::","speech:none::"],"negated second part cancels split")
	events.clear()
	voice._on_final(1.0,"пулемёт",voice._generation)
	voice._on_final(1.0,"на мост и брод",voice._generation)
	check(events == ["speech:none::","speech:none::"],"ambiguous second part cancels split")
	events.clear()
	voice._on_final(1.0,"на мост",voice._generation)
	voice._pending_until = Time.get_ticks_msec()-1
	voice._on_final(1.0,"пулемёт",voice._generation)
	check(events == ["speech:none::","speech:none::"],"expired reverse fragment")
	voice._on_map_changed("port")
	events.clear()
	voice._on_final(1.0,"напост",voice._generation)
	check(events == ["speech:none::"] and not voice.last_interpretation.begins_with("Распознал позицию"),"corrected location only exists on river family")
	voice._on_final(1.0,"пулемёт",voice._generation)
	voice._on_final(1.0,"у причала",voice._generation)
	check(events == ["speech:none::","speech:none::","speech:build:pier:mg_nest"],"literal port continuation still works")
	events.clear()
	voice._on_finale_phase_changed("buildup")
	voice._on_final(1.0,"так держать мы справимся не сдаемся",voice._generation)
	check(events == ["rally","rally","rally"],"only complete supportive phrases")
	events.clear()
	voice._on_final(1.0,"так держать сегодня хорошая погода",voice._generation)
	check(events == ["speech:none::"],"mixed unrelated support not extracted")
	events.clear()
	voice.submit_text("мы справимся")
	check(events == ["text:none::"],"text cannot create speech support")
	events.clear()
	voice._on_finale_phase_changed("last_directive")
	voice._on_final(1.0,"ну огонь на себя",voice._generation)
	check(events.is_empty(),"exact final phrase retained")
	voice._on_final(1.0,"огонь на себя",voice._generation)
	check(events == ["directive"],"exact final phrase only")
	voice.queue_free()
	await process_frame
	print("Conversational voice checks: ",checks)
	print("Conversational voice failures: ",failures)
	quit(int(failures > 0))
