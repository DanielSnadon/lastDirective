extends RefCounted
## Local progress for the fictional story. Independent from quick matches and UI preferences.

const SAVE_PATH := "user://campaign.cfg"
const STORY := [
	{"id":"relay","title":"Первый сигнал","short":"Переправа","map":"river","node":Vector2(210,355),"needs":[],"duel":false,"waves":12,
	 "chapter":"I · ПЕРЕХВАЧЕННЫЙ ЭФИР","brief":"Мира ловит знакомый голос архивариуса Нины: «Не выключайте свет». Архив закрыт двадцать лет, а Нину ищут уже несколько дней.",
	 "directive":"Выиграть бой и восстановить связь.","bonus":"hp","goal":8,"task":"Сохранить не менее 8 очков штаба.",
	 "after":"Мира смеётся от облегчения: «Это не помехи. Нина оставила второй канал». В записи слышны гудок причала и колокол ущелья."},
	{"id":"dock","title":"Письмо с причала","short":"Порт","map":"port","node":Vector2(355,238),"needs":["relay"],"duel":true,"waves":12,
	 "chapter":"I · ПЕРЕХВАЧЕННЫЙ ЭФИР","brief":"Капитан Ветров хранит старую карту. Он подписал закрытие архива и до сих пор об этом жалеет. Сначала предлагает дружескую учебную дуэль.",
	 "directive":"Завершить дуэль с Ветровым.","bonus":"hp","goal":10,"task":"Сохранить не менее 10 очков штаба.",
	 "after":"Ветров протягивает карту: «Я её не потерял, я её спрятал». Под выцветшим штампом видна отметка зимней метеостанции."},
	{"id":"gorge","title":"Голоса в ущелье","short":"Каньон","map":"canyon","node":Vector2(355,490),"needs":["relay"],"duel":false,"waves":14,
	 "chapter":"I · ПЕРЕХВАЧЕННЫЙ ЭФИР","brief":"Мира узнаёт колокол посёлка, где выросла. В старой записи повторяются имена людей, которым когда-то никто не ответил.",
	 "directive":"Выиграть бой и записать сигнал.","bonus":"towers","goal":3,"task":"Закончить бой минимум с тремя постройками.",
	 "after":"Нина оставила записку: «Не ищите только меня. Найдите тех, чьи голоса пропали». Лес и переправа становятся новыми нитями расследования."},
	{"id":"snow","title":"Белый эфир","short":"Тундра","map":"tundra","node":Vector2(500,238),"needs":["dock"],"duel":false,"waves":14,
	 "chapter":"II · ДОРОГА К АРХИВУ","brief":"Метеостанция пуста, но каждый вечер передаёт сводку. Под старым термосом Мира находит записку, датированную сегодняшним числом.",
	 "directive":"Выиграть бой и открыть зимнюю дорогу.","bonus":"hp","goal":7,"task":"Сохранить не менее 7 очков штаба.",
	 "after":"Мира: «Она совсем рядом, а мы гоняемся за прошлым». Записка просит сверить имена у камышей и найти старое расписание поездов."},
	{"id":"reed","title":"Тишина в камышах","short":"Болота","map":"marsh","node":Vector2(500,365),"needs":["dock","gorge"],"duel":false,"waves":14,
	 "chapter":"II · ДОРОГА К АРХИВУ","brief":"Жители деревни рассказывают, как после большой тревоги пропали списки добровольцев. Нина не поверила объяснению и начала искать свидетелей.",
	 "directive":"Выиграть бой и собрать свидетельства.","bonus":"cash","goal":100,"task":"Сохранить 100 игровых кредитов к финалу.",
	 "after":"Лидия передаёт конверт: «Я помню всех. Не хочу, чтобы нас забыли». Внутри — адрес старой платформы и мастерской Рады."},
	{"id":"woods","title":"Станция без имени","short":"Чаща","map":"forest","node":Vector2(500,490),"needs":["gorge"],"duel":true,"waves":15,
	 "chapter":"II · ДОРОГА К АРХИВУ","brief":"Лесной смотритель Лис знаком с Ниной и бережёт её журнал. Он предлагает учебное испытание: чужое доверие нельзя получить одним приказом.",
	 "directive":"Победить в дуэли и получить журнал.","bonus":"towers","goal":3,"task":"Сохранить минимум три постройки.",
	 "after":"Лис отдаёт журнал и подмигивает: «Карта не врёт, а человек иногда ошибается». Из записей вы узнаёте дорогу к мастерской Рады."},
	{"id":"station","title":"Последний поезд","short":"Станция","map":"station","node":Vector2(645,238),"needs":["snow","reed"],"duel":false,"waves":16,
	 "chapter":"III · ПАМЯТЬ СТАНЦИИ","brief":"На платформе ждут архивные коробки. Диспетчер Артём предупреждает: охранный механизм Колосс не признаёт отмену старого приказа.",
	 "directive":"Выиграть бой и открыть архивную платформу.","bonus":"hp","goal":9,"task":"Сохранить не менее 9 очков штаба.",
	 "after":"Артём показывает выцветший ярлык: «Острова, хранитель Н.С.». Номер коробки совпадает с журналом Нины."},
	{"id":"stone","title":"Каменный голос","short":"Карьер","map":"quarry","node":Vector2(645,445),"needs":["woods","reed"],"duel":true,"waves":17,
	 "chapter":"III · ПАМЯТЬ СТАНЦИИ","brief":"Инженер Рада помогала создавать старый комплекс и хочет исправить ошибку. Ей нужно испытать восстановленную систему в игровой дуэли.",
	 "directive":"Победить в дуэли с Радой.","bonus":"cash","goal":150,"task":"Сохранить 150 игровых кредитов.",
	 "after":"Рада даёт ключ и старую фотографию Нины с Ветровым: «Мы думали, что молчание безопаснее. Ошиблись»."},
	{"id":"isles","title":"Островной архив","short":"Острова","map":"islands","node":Vector2(790,335),"needs":["station","stone"],"duel":false,"waves":18,
	 "chapter":"IV · ЧЬЯ ЭТО ИСТОРИЯ","brief":"Нина отвечает лично: она не пропала, а восстановила потерянные свидетельства. Архив должен принадлежать жителям, не тому, кто победил.",
	 "directive":"Выиграть бой и получить последний документ.","bonus":"hp","goal":10,"task":"Сохранить не менее 10 очков штаба.",
	 "after":"Нина тихо просит: «Запишите все имена. Не только тех, кто принимал решения». Последняя передача ждёт на хребте."},
	{"id":"summit","title":"Последняя директива","short":"Хребет","map":"ridge","node":Vector2(935,335),"needs":["isles"],"duel":false,"waves":20,
	 "chapter":"IV · ЧЬЯ ЭТО ИСТОРИЯ","brief":"На хребте наконец готов открытый эфир. Колосс снова появляется на пути, а Мира ждёт момент передачи. Теперь люди знают, зачем их голоса нужны.",
	 "directive":"Выиграть заключительный бой кампании.","bonus":"hp","goal":12,"task":"Завершить кампанию с 12 очками штаба.",
	 "after":"Радио впервые передаёт имена жителей. Ветров слушает молча, Нина открывает архив. Мира: «Теперь это не только наша история»."},
	# Optional branch: it never changes the prerequisites or results of the ten original missions.
	{"id":"letters","title":"Письма без адреса","short":"Переправа","node_label":"Письма","map":"river","node":Vector2(500,595),"needs":["gorge"],"duel":false,"waves":12,"side":true,
	 "chapter":"ДОП. ГЛАВА · ПИСЬМА","brief":"У переправы нашлись письма без адресов. Одно обещает встретиться весной двадцать лет назад. Мира решает вернуть их до следующего паводка.",
	 "directive":"Выиграть бой и забрать конверты.","bonus":"developed","goal":2,"task":"Сохранить две башни уровня 2 или 3.",
	 "after":"На конверте подпись Лиса. Он помнит сеть старых маяков: Нина когда-то передавала по ней письма. Одна запись могла сохраниться."},
	{"id":"signal","title":"Свет в окне","short":"Тундра","node_label":"Маяк","map":"tundra","node":Vector2(645,595),"needs":["letters","woods"],"duel":false,"waves":14,"side":true,
	 "chapter":"ДОП. ГЛАВА · ПИСЬМА","brief":"Лис вспоминает позывной «Свет в окне». Мира возвращается на зимнюю станцию: старая плёнка могла пережить много холодных ночей.",
	 "directive":"Выиграть бой и восстановить запись.","bonus":"paths","goal":2,"task":"Сохранить башни двух разных путей.",
	 "after":"На записи молодой Ветров обещал доставить письма, но после тревоги не смог. Мира: «Просто дадим ему второй шанс»."},
	{"id":"witness","title":"Вечерний совет","short":"Порт","node_label":"Совет","map":"port","node":Vector2(790,595),"needs":["signal"],"duel":true,"waves":12,"side":true,
	 "chapter":"ДОП. ГЛАВА · ПИСЬМА","brief":"Ветров готов говорить на собрании, но просит начать с последней дружеской дуэли, как раньше. После неё письма вернутся семьям.",
	 "directive":"Завершить дуэль и открыть собрание.","bonus":"working","goal":3,"task":"Сохранить три действующие башни.",
	 "after":"Ветров читает имена без оправданий. Среди писем — слова Нины ему лично: «Сохранять память не значит застревать в прошлом»."},
	{"id":"dawn","title":"Станция на рассвете","short":"Чаща","node_label":"Рассвет","map":"forest","node":Vector2(935,595),"needs":["witness","summit"],"duel":false,"waves":15,"side":true,
	 "chapter":"ЭПИЛОГ · ПИСЬМА ДОШЛИ","brief":"После открытого эфира жители соберутся у лесной станции. Остался один сбой старого комплекса. На этот раз никто не ждёт в одиночку.",
	 "directive":"Выиграть бой и завершить встречу.","bonus":"master","goal":1,"task":"Сохранить башню уровня 3 с особой способностью.",
	 "after":"Люди приносят термосы, хлеб и прочитанные письма. Артём включает чистый эфир. Мира: «Новая директива — быть рядом». Архив живёт."}
]


var records: Dictionary = {}
var selected := "relay"
var training_completed := false
var storage_error := false

func mission(id: String) -> Dictionary:
	for data: Dictionary in STORY:
		if data.id == id:
			return data
	return {}

func available(known_maps: Dictionary) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for data: Dictionary in STORY:
		if known_maps.has(data.map):
			list.append(data)
	return list

func completed(id: String) -> bool:
	return bool(records.get(id,{}).get("done",false))

func bonus_earned(id: String) -> bool:
	return bool(records.get(id,{}).get("bonus",false))

func unlocked(id: String, known_maps: Dictionary) -> bool:
	var data := mission(id)
	if data.is_empty() or not known_maps.has(data.map):
		return false
	for requirement: String in data.needs:
		# Old or minimal game builds may not contain the new maps yet.
		if known_maps.has(mission(requirement).get("map","")) and not completed(requirement):
			return false
	return true

func cleared_count(known_maps: Dictionary) -> int:
	var count := 0
	for data: Dictionary in available(known_maps):
		count += int(completed(data.id))
	return count

func missing_titles(id: String, known_maps: Dictionary) -> String:
	var titles := PackedStringArray()
	for requirement: String in mission(id).get("needs",[]):
		var data := mission(requirement)
		if known_maps.has(data.get("map","")) and not completed(requirement):
			titles.append(data.title)
	return ", ".join(titles)

func bonus_value(id: String, points: float, credits: int, buildings: int, achievements: Dictionary = {}) -> int:
	match mission(id).get("bonus",""):
		"hp": return maxi(0,floori(points))
		"cash": return maxi(0,credits)
		"towers": return maxi(0,buildings)
		"developed","paths","working","master":
			return maxi(0,int(achievements.get(mission(id).bonus,0)))
	return 0

func record_result(id: String, won: bool, value: int, known_maps: Dictionary) -> void:
	if not unlocked(id,known_maps):
		return
	var before: Dictionary = records.get(id,{})
	var attempts := mini(100000,int(before.get("attempts",0))+1)
	var objective := won and value >= int(mission(id).goal)
	records[id] = {"attempts":attempts,"done":completed(id) or won,"bonus":bonus_earned(id) or objective}
	save_progress()

func choose(id: String, known_maps: Dictionary) -> void:
	var data := mission(id)
	if not data.is_empty() and known_maps.has(data.map):
		selected = id
		save_progress()

func complete_training() -> void:
	if not training_completed:
		training_completed = true
		save_progress()

func load_progress(known_maps: Dictionary) -> void:
	records.clear()
	selected = "relay"
	training_completed = false
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	var version: Variant = config.get_value("campaign","version",1)
	if not (version is int) or version != 1:
		return
	for data: Dictionary in STORY:
		if not config.has_section(data.id):
			continue
		var done: Variant = config.get_value(data.id,"done",false)
		var bonus: Variant = config.get_value(data.id,"bonus",false)
		var attempts: Variant = config.get_value(data.id,"attempts",0)
		records[data.id] = {
			"done":done is bool and done,
			"bonus":done is bool and done and bonus is bool and bonus,
			"attempts":clampi(attempts,0,100000) if attempts is int else 0
		}
	var saved: Variant = config.get_value("campaign","selected","relay")
	if saved is String and known_maps.has(mission(saved).get("map","")):
		selected = saved
	var trained: Variant = config.get_value("campaign","training_completed",false)
	training_completed = trained is bool and trained

func save_progress() -> void:
	var config := ConfigFile.new()
	config.set_value("campaign","version",1)
	config.set_value("campaign","selected",selected)
	config.set_value("campaign","training_completed",training_completed)
	for id: String in records:
		for key: String in records[id]:
			config.set_value(id,key,records[id][key])
	# Use a sibling temporary file first so an interrupted write will not truncate progress.
	var temporary := SAVE_PATH + ".tmp"
	var error := config.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary,SAVE_PATH)
	storage_error = error != OK
	if storage_error:
		push_warning("Не удалось сохранить кампанию: %s" % error_string(error))
