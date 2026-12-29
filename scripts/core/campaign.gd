extends RefCounted
## Local progress for the fictional story. Independent from quick matches and UI preferences.

const SAVE_PATH := "user://campaign.cfg"
const STORY := [
	{"id":"relay","title":"Первый сигнал","short":"Переправа","map":"river","node":Vector2(221,380),"needs":[],"duel":false,"waves":12,
	 "chapter":"I · СЕВЕРНЫЙ АРХИВ","brief":"Из старого штаба передают обрывок сообщения: архивариус исчез, а за переправой горят огни. Принять первый вызов и восстановить связь.",
	 "directive":"Выиграть бой и восстановить связь.","bonus":"hp","goal":8,"task":"Сохранить не менее 8 очков штаба."},
	{"id":"dock","title":"Письмо с причала","short":"Порт","map":"port","node":Vector2(380,268),"needs":["relay"],"duel":true,"waves":12,
	 "chapter":"I · СЕВЕРНЫЙ АРХИВ","brief":"Капитан Ветров нашёл пакет с печатью архива. Он предлагает игровую дуэль: победитель получит единственную копию карты.",
	 "directive":"Завершить дуэль с Ветровым.","bonus":"hp","goal":10,"task":"Сохранить не менее 10 очков штаба."},
	{"id":"gorge","title":"Голоса в ущелье","short":"Каньон","map":"canyon","node":Vector2(380,482),"needs":["relay"],"duel":false,"waves":14,
	 "chapter":"I · СЕВЕРНЫЙ АРХИВ","brief":"Связистка Мира различает в помехах знакомые голоса. Открывается второй маршрут, ведущий к заброшенному посёлку.",
	 "directive":"Выиграть бой и записать сигнал.","bonus":"towers","goal":3,"task":"Закончить бой минимум с тремя постройками."},
	{"id":"snow","title":"Белый эфир","short":"Тундра","map":"tundra","node":Vector2(555,203),"needs":["dock"],"duel":false,"waves":14,
	 "chapter":"II · ЗАТЕРЯННЫЙ ПУТЬ","brief":"Снег стёр все следы. Метеостанция передаёт последнюю сводку, а на полях найденной карты возникает новая отметка.",
	 "directive":"Выиграть бой и открыть зимнюю дорогу.","bonus":"hp","goal":7,"task":"Сохранить не менее 7 очков штаба."},
	{"id":"reed","title":"Тишина в камышах","short":"Болота","map":"marsh","node":Vector2(555,380),"needs":["dock","gorge"],"duel":false,"waves":14,
	 "chapter":"II · ЗАТЕРЯННЫЙ ПУТЬ","brief":"Две половины послания совпали. За камышами виден свет старой деревни. Её жители знают, почему архив закрыли.",
	 "directive":"Выиграть бой и собрать свидетельства.","bonus":"cash","goal":100,"task":"Сохранить 100 игровых кредитов к финалу."},
	{"id":"woods","title":"Станция без имени","short":"Чаща","map":"forest","node":Vector2(555,556),"needs":["gorge"],"duel":true,"waves":15,
	 "chapter":"II · ЗАТЕРЯННЫЙ ПУТЬ","brief":"Лесной смотритель Лис не верит переданной записи. Он согласен открыть журнал, если команда завершит его игровое испытание.",
	 "directive":"Победить в дуэли и получить журнал.","bonus":"towers","goal":3,"task":"Сохранить минимум три постройки."},
	{"id":"station","title":"Последний поезд","short":"Станция","map":"station","node":Vector2(725,268),"needs":["snow","reed"],"duel":false,"waves":16,
	 "chapter":"III · НЕИЗВЕСТНЫЙ СОСТАВ","brief":"Расписание ведёт к платформе, которой нет на обычных картах. Диспетчер предупреждает о необычном игровом противнике — Колоссе.",
	 "directive":"Выиграть бой и открыть архивную платформу.","bonus":"hp","goal":9,"task":"Сохранить не менее 9 очков штаба."},
	{"id":"stone","title":"Каменный голос","short":"Карьер","map":"quarry","node":Vector2(725,482),"needs":["woods","reed"],"duel":true,"waves":17,
	 "chapter":"III · НЕИЗВЕСТНЫЙ СОСТАВ","brief":"Инженер Рада узнала печать на журнале. Её игровой испытательный комплекс скрывает ещё одну отметку Колосса.",
	 "directive":"Победить в дуэли с Радой.","bonus":"cash","goal":150,"task":"Сохранить 150 игровых кредитов."},
	{"id":"isles","title":"Островной архив","short":"Острова","map":"islands","node":Vector2(890,305),"needs":["station","stone"],"duel":false,"waves":18,
	 "chapter":"IV · АРХИВ ОТКРЫТ","brief":"Все записи наконец-то сошлись. На островах обнаружен архив, а его хранитель просит передать последний документ на хребет.",
	 "directive":"Выиграть бой и получить последний документ.","bonus":"hp","goal":10,"task":"Сохранить не менее 10 очков штаба."},
	{"id":"summit","title":"Последняя директива","short":"Хребет","map":"ridge","node":Vector2(890,485),"needs":["isles"],"duel":false,"waves":20,
	 "chapter":"IV · АРХИВ ОТКРЫТ","brief":"Завеса помех рассеивается. Колосс снова появляется в игре, а Мира ждёт финальной передачи. Теперь исход истории зависит от вас.",
	 "directive":"Выиграть заключительный бой кампании.","bonus":"hp","goal":12,"task":"Завершить кампанию с 12 очками штаба."}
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

func bonus_value(id: String, points: float, credits: int, buildings: int) -> int:
	match mission(id).get("bonus",""):
		"hp": return maxi(0,floori(points))
		"cash": return maxi(0,credits)
		"towers": return maxi(0,buildings)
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
