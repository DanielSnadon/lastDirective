extends "battle.gd"

const INK := Color("233834")
const PAPER := Color("e6d9b4")
const GOLD := Color("ffd481")
@export var effects_enabled := true
var in_menu := true
var with_voice := false
var skill_icons := {}
var voice_state := "absent"
var voice_detail := ""
var transcript := ""
var transcript_source := "Речь"
var entry: LineEdit
var shake := Vector2.ZERO
var overlay := Node2D.new()
var map_draw := Node2D.new() # visual coordinate space only; simulation stays logical
var diorama := preload("diorama.gd").new()
const EnemyWavePreview := preload("enemy_wave_preview.gd")
var enemy_wave_preview := EnemyWavePreview.new()
var rest_position := Vector2.ZERO
var pulse_angle := 0.0
var buttons := {}
var hud := Control.new()
const UIPresentation := preload("ui_presentation.gd")
var ui := UIPresentation.new()
const RadioPresentation := preload("radio_presentation.gd")
var radio_presentation := RadioPresentation.new()
const MapPresenter := preload("map_presenter.gd")
const DossierSkin := preload("dossier_skin.gd")
var map_presenter := MapPresenter.new()
const RivalModel := preload("rival.gd")
const RivalPresentation := preload("rival_presentation.gd")
var rival_presentation := RivalPresentation.new()

const MAPS := {"river":"Переправа","port":"Порт","canyon":"Каньон","tundra":"Тундра","marsh":"Болота",
	"forest":"Чаща","station":"Станция","quarry":"Карьер","islands":"Острова","ridge":"Хребет"}
const TROOPS := RivalModel.NAMES
const SETTINGS := "user://ui.cfg"
var preferences := ConfigFile.new()
var chosen_map := "river"
var duel := false
const CoopSession := preload("coop_session.gd")
var coop := CoopSession.new()
const CoopLanController := preload("coop_lan_controller.gd")
var coop_lan := CoopLanController.new()
var coop_choice := false
const LocalDuel := preload("local_duel.gd")
var local_duel := LocalDuel.new()
var local_duel_choice := false
var orders_tab := false
var rival_map_view := false
var audio_dialog: AcceptDialog
var difficulty_dialog: AcceptDialog
var difficulty_controls := {}
var voice_practice_dialog: AcceptDialog
var voice_interpretation := ""
const HelpSheet := preload("command_sheet.gd")
var help_sheet := HelpSheet.new()
var show_help := false:
	set(value):
		show_help=value
		if is_instance_valid(help_sheet) and help_sheet.is_inside_tree():
			help_sheet.exhibit(value,help_mode_hint())
var tutorial := true
var step := -1
var pace := 1
var icons := {}
var ghost: Node3D
var ghost_kind := ""
var ghost_slot := ""
var shots: Array[Dictionary] = []
var phrase_until := 0
const Campaign := preload("campaign.gd")
var campaign := Campaign.new()
var menu_page := "home"
var active_mission := ""
var practice_mode := ""
var practice_choice := "guided"
var practice_flags: Dictionary = {}
var practice_reward_shown := false
const PRACTICE_STEPS := ["placed","upgraded","branch","started","cleared"]
var campaign_recorded := false
var return_duel := false
var campaign_result := ""
var campaign_after := ""
var campaign_unlocks := ""
var campaign_report_visible := false

func _ready() -> void:
	add_child(diorama)
	add_child(rival_presentation)
	add_child(map_draw)
	map_draw.name = "ProjectedBoardEffects"
	map_draw.add_child(ground)
	map_draw.add_child(air)
	command_executed.connect(adopt_render_nodes)
	add_child(overlay)
	overlay.z_index = 4
	overlay.draw.connect(draw_overlay)
	map_changed.connect(load_background)
	add_child(hud)
	hud.z_index = 5
	get_viewport().size_changed.connect(resize)
	resize()
	load_menu_preferences()
	campaign.load_progress(SLOTS)
	var index := 0
	for id: String in MAPS:
		button(id,MAPS[id],244+(index%4)*282,230+floori(index/4.0)*49,270,select_map.bind(id))
		buttons[id].disabled = not SLOTS.has(id)
		index += 1
	button("defense","Оборона",230,427,270,set_duel.bind(false))
	button("duel","Дуэль с ИИ",520,427,270,set_duel.bind(true))
	button("coop","Кооператив · 2",810,427,270,set_coop_mode)
	button("local_duel","Дуэль · P1 / P2",1100,427,270,set_local_duel_mode)
	buttons.local_duel.tooltip_text = "Два настоящих игрока · две независимые карты и кассы · одинаковые волны"
	buttons.coop.tooltip_text = "Два локальных игрока · одна карта и общий бюджет"
	buttons.duel.disabled = not has_method("send_unit")
	button("learn","Обучение",620,483,360,toggle_tutorial)
	create_campaign_menu_buttons()
	button("mnav_motion","Анимации · вкл.",1268,61,188,toggle_reduced_motion)
	buttons.mnav_motion.add_theme_font_size_override("font_size",15)
	buttons.mnav_motion.tooltip_text = "Уменьшить движение интерфейса и декоративные переходы"
	buttons.mnav_motion.text = "Анимации · выкл." if ui.reduced_motion else "Анимации · вкл."
	button("skip","Пропустить",1050,752,213,finish_tutorial)
	button("speed","×1",605,8,90,tactical.bind("speed",""))
	button("help","?",1224,8,44,toggle_help)
	buttons.help.tooltip_text = "Голосовые команды · перетаскиваемый справочник · F1"
	button("pause","Пауза",963,8,160,toggle_pause)
	button("restart","Заново",1130,8,84,restart)
	buttons.restart.add_theme_font_size_override("font_size",15)
	buttons.restart.tooltip_text = "Начать матч заново"
	button("start","Начать",1300,8,280,request_wave_start)
	button("power","Мощь · 0",1300,335,136,pick_branch.bind("branch_power"))
	button("speed_branch","Темп · 0",1444,335,136,pick_branch.bind("branch_speed"))
	for key: String in ["power","speed_branch"]:
		buttons[key].add_theme_font_size_override("font_size",14)
		buttons[key].clip_text = true
	button("orders","Отряды",1300,748,135,toggle_orders)
	button("rival_map","Карта ИИ",1444,748,136,toggle_rival_map)
	var dispatch_index := 0
	for code: String in TROOPS:
		var card := rival_presentation.card_rect(dispatch_index)
		button("send"+code,TROOPS[code],int(card.position.x),int(card.position.y)+55,int(card.size.x),tactical.bind("send",code))
		var send: Button = buttons["send"+code]
		send.position = card.position
		send.size = card.size
		send.set_meta("illustrated_duel_card",true)
		send.clip_text = true
		send.add_theme_font_size_override("font_size",13)
		dispatch_index += 1
	var y := 130
	for key: String in Tower.DATA:
		button(key,"%s    ·    %d" % [NAMES[key],Tower.DATA[key][0]],1300,y,280,issue.bind("build",key))
		var choice: Button = buttons[key]
		choice.mouse_entered.connect(preview.bind(key))
		choice.focus_entered.connect(preview.bind(key))
		choice.mouse_exited.connect(clear_preview)
		choice.focus_exited.connect(clear_preview)
		y += 45
	button("repair","Ремонт",1300,190,280,func() -> void: maintenance("repair",selected))
	button("demolish","Снести",1300,236,280,func() -> void: maintenance("demolish",selected))
	button("confirm","Подтвердить",1300,282,155,maintenance.bind("confirm",""))
	button("cancel","Отмена",1462,282,118,maintenance.bind("cancel",""))
	button("upgrade","",1300,380,280,issue.bind("upgrade",""))
	button("mode","",1300,425,280,change_mode)
	y = 503
	for key: String in ABILITIES:
		button(key,"",1300,y,280,issue.bind("ability",key))
		y += 46
	button("directive","Огонь по своим координатам",435,414,410,request_directive)
	button("voice","Играть с голосом",420,570,365,choose_mode.bind(true))
	button("silent","Играть без голоса",815,570,365,choose_mode.bind(false))
	button("coop_lan","Сеть · LAN / Телефон",420,570,365,coop_lan.open)
	for key: String in ["voice","silent","coop_lan"]:
		var b: Button = buttons[key]
		b.size.y = 68
		b.add_theme_font_size_override("font_size",25)
		for state: String in ["normal","hover","pressed"]:
			var style := b.get_theme_stylebox(state) as StyleBoxFlat
			style.set_border_width_all(2)
			style.border_color = GOLD
			style.set_corner_radius_all(8)
	button("menu","Вернуться в меню",480,470,320,open_menu)
	button("audio_pause","Звук и голос",815,470,320,open_audio_settings)
	button("support","Поддержать · Пробел",755,8,202,rally)
	buttons.support.add_theme_font_size_override("font_size",16)
	button("skill","Навык",1300,699,280,func() -> void: activate_skill(selected,false))
	buttons.skill.add_theme_font_size_override("font_size",15)
	button("retry","Повторить",12,8,142,choose_mode.bind(true))
	button("offline","Без голоса",161,8,140,choose_mode.bind(false))
	for key: String in Tower.SKILLS:
		var path := "res://assets/ui/skills/%s.svg" % key
		if ResourceLoader.exists(path):
			skill_icons[key] = load(path)
	buttons.skill.add_theme_constant_override("icon_max_width",32)
	button("exit","Меню",12,8,126,open_menu)
	for id: String in ["coin","heart","wave","speed","repair","demolish"]:
		var path := "res://assets/ui/field_dossier/icon_%s.png" % id
		if ResourceLoader.exists(path):
			icons[id] = load(path)
			if buttons.has(id):
				buttons[id].icon = icons[id]
				buttons[id].add_theme_constant_override("icon_max_width",24)
	if has_signal("enemy_shot"):
		connect("enemy_shot",enemy_trace)
	finale_started.connect(normal_speed)
	battle_ended.connect(record_campaign_result)
	wave_cleared.connect(practice_wave_cleared)
	command_executed.connect(practice_action_done)
	command_executed.connect(func(_cmd: Dictionary) -> void:
		coop.invalidate_plan(self)
		local_duel.invalidate_plan(1))
	wave_cleared.connect(func(_index: int) -> void: coop.clear_ready())
	wave_started.connect(practice_wave_started)
	attach("Voice","res://scripts/voice/voice.gd")
	attach("Radio","res://scripts/audio/radio.gd")
	coop_lan.name = "CoopLanController"
	add_child(coop_lan)
	coop_lan.bind(self)
	radio_presentation.name = "RadioPresentation"
	add_child(radio_presentation)
	radio_presentation.bind_source(get_node_or_null("Radio"),self)
	diorama.change_map("river")
	build_thumbnails()
	ui.configure_home_cards(buttons)
	map_presenter.configure_buttons(buttons,MAPS,WaveManager.MAP_LIMITS,SLOTS)
	ui.register_buttons(buttons)
	hud.add_child(help_sheet)
	help_sheet.closed.connect(func() -> void: show_help = false)
	open_menu()

func load_menu_preferences() -> void:
	preferences.load(SETTINGS)
	var stored_map: Variant = preferences.get_value("ui","map","river")
	chosen_map = stored_map if stored_map is String and MAPS.has(stored_map) and SLOTS.has(stored_map) else "river"
	var stored_tutorial: Variant = preferences.get_value("ui","tutorial",true)
	tutorial = stored_tutorial if stored_tutorial is bool else true
	var stored_duel: Variant = preferences.get_value("ui","duel",false)
	duel = stored_duel is bool and stored_duel and has_method("send_unit")
	var stored_coop: Variant = preferences.get_value("ui","coop",false)
	coop_choice = stored_coop is bool and stored_coop
	if coop_choice:
		duel = false
	var stored_difficulty: Variant = preferences.get_value("ui","difficulty","standard")
	set_difficulty(Difficulty.normalize(stored_difficulty if stored_difficulty is String else "standard"))
	var stored_motion: Variant = preferences.get_value("ui","reduced_motion",false)
	ui.set_reduced_motion(stored_motion if stored_motion is bool else false)

func save_menu_preferences() -> void:
	preferences.set_value("ui","map",chosen_map)
	preferences.set_value("ui","tutorial",tutorial)
	preferences.set_value("ui","difficulty",difficulty_id)
	preferences.set_value("ui","reduced_motion",ui.reduced_motion)
	preferences.set_value("ui","duel",return_duel if not active_mission.is_empty() or not practice_mode.is_empty() else duel)
	preferences.set_value("ui","coop",coop_choice)
	var error := preferences.save(SETTINGS)
	if error != OK:
		push_warning("Не удалось сохранить настройки меню: %s" % error_string(error))

func select_map(id: String) -> void:
	if not MAPS.has(id) or not SLOTS.has(id):
		return
	chosen_map = id
	save_menu_preferences()
	refresh()

func set_duel(value: bool) -> void:
	local_duel_choice = false
	coop_choice = false
	duel = value and has_method("send_unit")
	save_menu_preferences()
	refresh()

func set_coop_mode() -> void:
	if not in_menu or menu_page != "quick":
		return
	local_duel_choice = false
	coop_choice = true
	duel = false
	save_menu_preferences()
	refresh()

func set_local_duel_mode() -> void:
	if not in_menu or menu_page != "quick":
		return
	local_duel_choice = true
	coop_choice = false
	duel = false
	save_menu_preferences()
	refresh()

func toggle_tutorial() -> void:
	tutorial = not tutorial
	save_menu_preferences()
	refresh()

func toggle_reduced_motion() -> void:
	ui.set_reduced_motion(not ui.reduced_motion)
	buttons.mnav_motion.text = "Анимации · выкл." if ui.reduced_motion else "Анимации · вкл."
	save_menu_preferences()
	ui.advance(0.0,buttons,in_menu,menu_page)
	queue_redraw()

func finish_tutorial() -> void:
	step = -1
	tutorial = false
	save_menu_preferences()

func motion_effects_active() -> bool:
	return effects_enabled and not ui.reduced_motion

func normal_speed() -> void:
	pace = 1

func open_menu() -> void:
	coop_lan.stop()
	coop.stop()
	local_duel.stop()
	competitive_mode = false
	resize()
	close_audio_settings()
	if is_instance_valid(difficulty_dialog):
		difficulty_dialog.hide()
	rival_map_view = false
	rival_presentation.reset()
	if not in_menu and (not active_mission.is_empty() or not practice_mode.is_empty()):
		duel = return_duel
	if not active_mission.is_empty() and campaign.completed(active_mission):
		campaign_report_visible = true
	active_mission = ""
	practice_mode = ""
	campaign_result = ""
	campaign_after = ""
	campaign_unlocks = ""
	clear_preview()
	show_help = false
	orders_tab = false
	step = -1
	if diorama.is_inside_tree() and not diorama.backdrop:
		diorama.change_map("river")
	cancel_sale()
	if not in_menu and not ended:
		battle_ended.emit()
	clear_skills()
	in_menu = true
	paused = true
	with_voice = false
	if entry:
		entry.release_focus()
	voice_mode_requested.emit(false)
	if has_node("Voice"):
		get_node("Voice").set_process_input(false)
	menu_opened.emit()
	ground.hide()
	air.hide()
	for t: Tower in towers.values():
		t.hide()
	overlay.hide()
	refresh()
	queue_redraw()

func choose_mode(enabled: bool) -> void:
	var fresh := in_menu
	var starting_map := chosen_map
	if fresh:
		active_mission = ""
		practice_mode = ""
		return_duel = duel
		coop.active = menu_page == "quick" and coop_choice
		local_duel.active = menu_page == "quick" and local_duel_choice
		competitive_mode = local_duel.active
		if coop.active or local_duel.active:
			duel = false
		if menu_page == "campaign":
			var id := campaign.selected
			if not campaign.unlocked(id,SLOTS):
				return
			var data := campaign.mission(id)
			if bool(data.duel) and not has_method("send_unit"):
				return
			active_mission = id
			starting_map = data.map
			duel = data.duel
		elif menu_page == "training":
			practice_mode = practice_choice
			duel = false
		if not SLOTS.has(starting_map):
			starting_map = "river"
	in_menu = false
	with_voice = enabled and not coop.active
	if fresh:
		map_id = ""
		if "duel_enabled" in self:
			set("duel_enabled",duel)
		begin_match(starting_map)
		transcript = ""
		ground.show()
		air.show()
		overlay.show()
	if has_node("Voice"):
		get_node("Voice").set_process_input(false)
	voice_mode_requested.emit(with_voice)
	refresh()

# Campaign menu and local training are independent of match simulation.
func create_campaign_menu_buttons() -> void:
	button("mnav_home","Главная",158,112,208,open_menu_page.bind("home"))
	button("mnav_campaign","Кампания",380,112,208,open_menu_page.bind("campaign"))
	button("mnav_quick","Быстрый бой",602,112,208,open_menu_page.bind("quick"))
	button("mnav_training","Полигон",824,112,208,open_menu_page.bind("training"))
	button("mnav_sound","Звук и голос",1046,112,208,func() -> void:
		if has_method("open_audio_settings"):
			call("open_audio_settings"))
	button("mnav_difficulty","Сложность",1268,112,188,open_difficulty_menu)
	buttons.mnav_difficulty.add_theme_font_size_override("font_size",16)
	button("mhome_campaign","Открыть архив",160,570,402,open_menu_page.bind("campaign"))
	button("mhome_quick","Выбрать карту",599,570,402,open_menu_page.bind("quick"))
	button("mhome_training","Начать тренировку",1038,570,402,open_menu_page.bind("training"))
	for data: Dictionary in Campaign.STORY:
		var point: Vector2 = data.node
		var id: String = data.id
		button("mission_"+id,data.get("node_label",data.short),int(point.x)-66,int(point.y)+30,132,select_campaign_mission.bind(id))
		var b: Button = buttons["mission_"+id]
		b.size.y = 50
		b.toggle_mode = true
		var active := b.get_theme_stylebox("pressed") as StyleBoxFlat
		active.bg_color = Color("845420")
		active.border_color = GOLD
		active.set_border_width_all(2)
		b.add_theme_stylebox_override("hover_pressed",active)
		b.add_theme_font_size_override("font_size",14)
	button("campaign_report","Прочитать итог",1060,575,386,toggle_campaign_report)
	button("campaign_voice","Играть с голосом",1060,625,386,choose_mode.bind(true))
	button("campaign_silent","Играть без голоса",1060,672,386,choose_mode.bind(false))
	button("training_guided","Пошаговое обучение",420,427,365,choose_practice.bind("guided"))
	button("training_free","Свободный полигон",815,427,365,choose_practice.bind("free"))
	button("training_voice","Голос + мышь",420,570,365,choose_mode.bind(true))
	button("training_silent","Мышь + текст",815,570,365,choose_mode.bind(false))
	button("training_voicecheck","Проверить фразу",620,620,360,open_voice_practice)
	button("practice_text","Текст · F2",1300,748,135,toggle_practice_text)
	button("practice_mic","Микр. · F3",1444,748,136,toggle_practice_voice)
	button("practice_exit","В меню",12,8,126,open_menu)
	button("practice_focus","Показать шаг",755,8,202,practice_focus_step)
	button("practice_refill","Пополнить до 1500",1008,752,252,practice_refill)
	for key: String in ["practice_text","practice_mic","practice_exit","practice_focus","practice_refill"]:
		buttons[key].add_theme_font_size_override("font_size",16)
	for key: String in ["training_guided","training_free","mnav_home","mnav_campaign","mnav_quick","mnav_training"]:
		buttons[key].toggle_mode = true
		var active := buttons[key].get_theme_stylebox("pressed") as StyleBoxFlat
		active.bg_color = Color("845420")
		active.border_color = GOLD
		active.set_border_width_all(2)
		buttons[key].add_theme_stylebox_override("hover_pressed",active)

func open_menu_page(page: String) -> void:
	if not in_menu or menu_dialog_open() or page not in ["home","quick","campaign","training"]:
		return
	menu_page = page
	refresh()
	queue_redraw()

func select_campaign_mission(id: String) -> void:
	if in_menu and menu_page == "campaign":
		campaign.choose(id,SLOTS)
		campaign_report_visible = campaign.completed(id)
		refresh()
		queue_redraw()

func toggle_campaign_report() -> void:
	if in_menu and menu_page == "campaign" and campaign.completed(campaign.selected):
		campaign_report_visible = not campaign_report_visible
		refresh()
		queue_redraw()

func choose_practice(mode: String) -> void:
	if in_menu and menu_page == "training" and mode in ["guided","free"]:
		practice_choice = mode
		refresh()
		queue_redraw()

func campaign_menu_button(key: String) -> bool:
	return key.begins_with("mnav_") or key.begins_with("mhome_") or key.begins_with("mission_") or key.begins_with("campaign_") or key.begins_with("training_")

func refresh_campaign_menu() -> void:
	var quick := menu_page == "quick"
	var training := menu_page == "training"
	var story := menu_page == "campaign"
	for key: String in MAPS:
		buttons[key].visible = quick or training
		buttons[key].set_pressed_no_signal(key == chosen_map)
	for key: String in ["defense","duel","coop","local_duel","learn","voice","silent","coop_lan"]:
		buttons[key].visible = quick
	var two_players := coop_choice or local_duel_choice
	buttons.learn.visible = quick and not two_players
	buttons.voice.visible = quick and not two_players
	buttons.coop_lan.visible = quick and two_players and coop_lan.available()
	buttons.coop_lan.text = "Телефон · P2" if local_duel_choice else "Сеть · LAN / Телефон"
	buttons.silent.text = "Играть вдвоём" if two_players and quick else "Играть без голоса"
	buttons.silent.position.x = 620 if two_players and quick and not coop_lan.available() else 815
	for key: String in ["home","campaign","quick","training"]:
		var nav: Button = buttons["mnav_"+key]
		nav.show()
		nav.set_pressed_no_signal(menu_page == key)
	buttons.mnav_sound.visible = has_method("open_audio_settings")
	buttons.mnav_difficulty.visible = quick or story
	buttons.mnav_difficulty.text = "Сложность: "+Difficulty.label(difficulty_id)
	buttons.mnav_difficulty.tooltip_text = Difficulty.summary(difficulty_id)
	for key: String in ["campaign","quick","training"]:
		buttons["mhome_"+key].visible = menu_page == "home"
	for data: Dictionary in Campaign.STORY:
		var id: String = data.id
		var b: Button = buttons["mission_"+id]
		var open := campaign.unlocked(id,SLOTS)
		b.visible = story and SLOTS.has(data.map)
		b.disabled = false # Locked missions can be inspected, just not launched.
		b.set_pressed_no_signal(campaign.selected == id)
		b.modulate = Color.WHITE if open or campaign.selected == id else Color(0.65,0.68,0.63)
		var flag := "★ " if campaign.bonus_earned(id) else ("✓ " if campaign.completed(id) else ("• " if open else "— "))
		b.text = flag + data.get("node_label",data.short)
		b.tooltip_text = data.title if open else "Сначала: " + campaign.missing_titles(id,SLOTS)
	buttons.campaign_report.visible = story and campaign.completed(campaign.selected)
	buttons.campaign_report.text = "Вернуться к брифингу" if campaign_report_visible else "Прочитать итог"
	for key: String in ["campaign_voice","campaign_silent"]:
		buttons[key].visible = story
		buttons[key].disabled = not campaign.unlocked(campaign.selected,SLOTS)
	for key: String in ["training_guided","training_free","training_voice","training_silent"]:
		buttons[key].visible = training
	buttons.training_voicecheck.visible = training
	buttons.training_guided.set_pressed_no_signal(practice_choice == "guided")
	buttons.training_free.set_pressed_no_signal(practice_choice == "free")
	buttons.learn.text = "Обучение · " + ("включено" if tutorial else "выключено")

func menu_wrap(x: float, y: float, text: String, width: float, font_size: int, color: Color) -> float:
	var line := ""
	for word: String in text.split(" ",false):
		var candidate := word if line.is_empty() else line+" "+word
		if not line.is_empty() and ThemeDB.fallback_font.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > width:
			note(x,y,line,font_size,color)
			y += font_size+7
			line = word
		else:
			line = candidate
	if not line.is_empty():
		note(x,y,line,font_size,color)
		y += font_size+7
	return y

func draw_menu() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version","dev"))
	ui.draw_menu_frame(self,diorama.backdrop,menu_page,version)
	match menu_page:
		"campaign":
			draw_campaign_map()
		"quick":
			ui.draw_mode_chrome(self)
			note(230,150,"ВЫБЕРИТЕ КАРТУ",24,GOLD,1140)
			map_presenter.draw_map_selector(self,ui,buttons,MAPS,chosen_map,ROUTES,SLOTS,WaveManager.MAP_LIMITS)
			note(230,358,"РЕЖИМ ИГРЫ",17,PAPER,1140)
			var caption := "ДВА ИГРОКА · ДВЕ КАРТЫ И НЕЗАВИСИМЫЕ КАССЫ" if local_duel_choice else ("ДВА ИГРОКА · ОБЩАЯ КАРТА И БЮДЖЕТ" if coop_choice else "СПОСОБ УПРАВЛЕНИЯ")
			note(230,502,caption,17,GOLD,1140)
			if coop_choice or local_duel_choice:
				note(230,530,"P1: мышь / F2 / голос F3 · P2: телефон или геймпад / J/L, I/K, U, O" if local_duel_choice else "P1: мышь / F2 · P2: геймпад (крестовина, A, Y) или J/L, I/K, U, O",18,PAPER,1140)
			var footer := "Одинаковые волны · выживайте дольше соперника · оба подтверждают готовность" if local_duel_choice else (("Локально, LAN (Hamachi) или телефон · волны после готовности обоих" if coop_lan.available() else "Локально, на одном экране · волны после готовности обоих") if coop_choice else "Сыграйте отдельно от сюжета. Прогресс кампании не меняется.")
			note(230,655,footer,18,PAPER,1140)
		"training":
			ui.draw_mode_chrome(self)
			note(230,150,"ПОЛИГОН · ВЫБЕРИТЕ КАРТУ",24,GOLD,1140)
			map_presenter.draw_map_selector(self,ui,buttons,MAPS,chosen_map,ROUTES,SLOTS,WaveManager.MAP_LIMITS)
			note(230,358,"ПРАКТИЧЕСКИЕ ЗАДАЧИ ИЛИ СВОБОДНЫЙ РЕЖИМ",17,PAPER,1140)
			note(230,454,"1500 кредитов · пять простых шагов · волны по кнопке",19,PAPER,1140)
			note(230,489,"Мышь и F2 работают всегда; микрофон необязателен.",18,GOLD,1140)
			note(230,655,("✓ Учебный зачёт пройден · " if campaign.training_completed else "")+"Победы полигона не меняют сюжет.",18,PAPER,1140)
		_:
			ui.draw_home(self,campaign.cleared_count(SLOTS),campaign.available(SLOTS).size(),campaign.training_completed,buttons)
	ui.draw_menu_transition(self)

func draw_campaign_map() -> void:
	var graph := Rect2(138,125,872,540)
	draw_rect(graph,Color("566b57"))
	draw_rect(graph,Color("e9c57c99"),false,2)
	# Illustrated stylized contour map, not a model or a representation of a real place.
	for i: int in 18:
		var contour := PackedVector2Array()
		for j: int in 36:
			var x := graph.position.x+j*graph.size.x/35
			var y := graph.position.y+30+i*28+10*sin(j*0.52+i)+7*cos(j*0.22-i*0.5)
			contour.append(Vector2(x,clampf(y,graph.position.y+2,graph.end.y-2)))
		draw_polyline(contour,Color("d4d1aa20"),1.5,true)
	draw_colored_polygon(PackedVector2Array([Vector2(139,550),Vector2(230,480),Vector2(300,505),Vector2(419,630),Vector2(530,600),Vector2(610,665),Vector2(139,665)]),Color("487f7f55"))
	draw_colored_polygon(PackedVector2Array([Vector2(709,126),Vector2(757,188),Vector2(800,171),Vector2(850,220),Vector2(936,148),Vector2(1010,194),Vector2(1009,126)]),Color("b8baa05c"))
	draw_line(Vector2(160,640),Vector2(984,640),Color("e7ce8c70"),1,true)
	note(154,154,"ПУТЬ АРХИВА",18,GOLD)
	var done := campaign.cleared_count(SLOTS)
	var total := campaign.available(SLOTS).size()
	note(606,154,"%d / %d · ПРОЙДЕНО" % [done,total],17,GOLD,380)
	for data: Dictionary in campaign.available(SLOTS):
		var point: Vector2 = data.node
		for requirement: String in data.needs:
			var prev := campaign.mission(requirement)
			if not SLOTS.has(prev.get("map","")):
				continue
			var start: Vector2 = prev.node
			var side: bool = data.get("side",false)
			var color := (Color("a7dbdf") if campaign.completed(requirement) else Color("355e65")) if side else (GOLD if campaign.completed(requirement) else Color("273e36"))
			var turn := (start.x+point.x)/2
			draw_polyline(PackedVector2Array([start,Vector2(turn,start.y),Vector2(turn,point.y),point]),color,4 if side else 5,true)
	for data: Dictionary in campaign.available(SLOTS):
		var point: Vector2 = data.node
		draw_circle(point,33,Color("213a32"))
		var node_color := Color("a7dbdf") if data.get("side",false) else GOLD
		draw_arc(point,33,0,TAU,48,node_color if campaign.unlocked(data.id,SLOTS) else Color("798674"),2,true)
	note(156,655,"★ бонус  ·  ✓ пройдено  ·  — закрыто  ·  голубая ветка: письма",15,PAPER)
	var info := Rect2(1030,125,438,540)
	draw_rect(info,Color("1c362f"))
	draw_rect(info,Color("deb97d99"),false,2)
	var data := campaign.mission(campaign.selected)
	var color := GOLD if campaign.unlocked(campaign.selected,SLOTS) else Color("9ba69b")
	note(1050,158,data.get("chapter","АРХИВ"),15,color)
	var title_y := menu_wrap(1050,190,data.get("title",""),398,24,PAPER)
	var mode := "ДУЭЛЬ" if data.get("duel",false) else "ОБОРОНА"
	note(1050,title_y+5,"%s  ·  %s волн  ·  %s" % [data.get("short",""),data.get("waves",""),mode],16,GOLD)
	var y := title_y+34
	if campaign.completed(campaign.selected) and campaign_report_visible:
		note(1050,y,"ПОСЛЕ МИССИИ",15,GOLD)
		y = menu_wrap(1050,y+27,data.get("after",""),398,17,PAPER)+12
		note(1050,y,"ДИРЕКТИВА ВЫПОЛНЕНА",15,GOLD)
		y += 28
	else:
		y = menu_wrap(1050,y,data.get("brief",""),398,17,PAPER)+5
		note(1050,y,"ДИРЕКТИВА",15,GOLD)
		y = menu_wrap(1050,y+23,data.get("directive",""),398,17,PAPER)+5
	note(1050,y,"ДОПОЛНИТЕЛЬНАЯ ЗАДАЧА",15,GOLD)
	y = menu_wrap(1050,y+23,data.get("task",""),398,16,PAPER)+5
	var status := "Доступно"
	if campaign.completed(campaign.selected):
		status = "Миссия пройдена · " + ("★ бонус" if campaign.bonus_earned(campaign.selected) else "бонус ещё доступен")
	elif not campaign.unlocked(campaign.selected,SLOTS):
		status = "Закрыто: " + campaign.missing_titles(campaign.selected,SLOTS)
	menu_wrap(1050,y+4,status,398,16,color)
	if campaign.storage_error:
		note(1050,677,"Сохранение недоступно · проверьте папку игры",12,GOLD)
func attach(label: String, path: String) -> void:
	var module := get_node_or_null(label)
	if not module and ResourceLoader.exists(path):
		var script := load(path) as Script
		if script and script.can_instantiate():
			module = script.new()
			module.name = label
			add_child(module)
	if not module:
		return
	if label == "Voice":
		setup_voice(module)
		if module.has_signal("tactical_requested") and not module.is_connected("tactical_requested",tactical):
			module.connect("tactical_requested",tactical)
		if module.has_signal("maintenance_requested"):
			module.connect("maintenance_requested",maintenance)
		if module.has_signal("tower_skill_requested"):
			module.connect("tower_skill_requested",activate_skill)
		if module.has_signal("named_skill_requested"):
			module.connect("named_skill_requested",activate_named_skill)
	if module.has_signal("command_parsed"):
		module.connect("command_parsed", command_received)
	elif module.has_signal("command_received"):
		module.connect("command_received", command_received)
	if module.has_signal("text_command_parsed"):
		module.connect("text_command_parsed", _on_text_command_parsed)
	if label == "Voice" and module.has_signal("start_wave_requested"):
		if not module.is_connected("start_wave_requested", request_wave_start):
			module.connect("start_wave_requested", request_wave_start)
	if module.has_signal("rally_called"):
		module.connect("rally_called", rally)
	if module.has_signal("last_directive_requested"):
		module.connect("last_directive_requested", request_directive)
	if module.has_signal("speech_activity"):
		module.connect("speech_activity",speech_activity)
	for event: String in ["menu_opened","voice_mode_requested","tower_skill_ready","tower_skill_used","map_changed", "battle_ended", "command_executed", "finale_started",
		"wave_briefing", "wave_started", "wave_cleared", "finale_phase_changed", "heat_changed", "urgent_changed", "finale_ended"]:
		for prefix: String in ["_on_","on_",""]:
			if module.has_method(prefix+event):
				var handler := Callable(module,prefix+event)
				if not is_connected(event,handler):
					connect(event,handler)
				break

func setup_voice(module: Node) -> void:
	voice_state = "starting"
	if module.has_signal("voice_status_changed"):
		module.connect("voice_status_changed", voice_status)
	if module.has_signal("transcript_changed"):
		module.connect("transcript_changed", remember_phrase)
	if module.has_signal("interpretation_changed"):
		module.connect("interpretation_changed", remember_interpretation)
	# Older Voice owns a bottom-left panel. Keep its submit signal and F2 focus.
	var fields := module.find_children("*","LineEdit",true,false)
	if not fields.is_empty():
		entry = fields[0]
		var panel := entry.get_parent()
		if not module.has_signal("voice_status_changed"):
			var labels := panel.find_children("*","Label",true,false)
			if not labels.is_empty():
				var reason: Label = labels[0]
				voice_status("ready" if reason.text.is_empty() else "unavailable",reason.text)
				for label: Label in labels:
					label.modulate.a = 0
					label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.reparent(hud,false)
		entry.show()
	elif module.has_method("submit_text"):
		entry = LineEdit.new()
		hud.add_child(entry)
		entry.text_submitted.connect(Callable(module,"submit_text"))
		entry.text_submitted.connect(func(_value: String) -> void: entry.clear())
	if entry:
		entry.tooltip_text = voice_detail
		entry.custom_minimum_size = Vector2.ZERO
		entry.position = Vector2(835,698)
		entry.size = Vector2(427,39)
		entry.placeholder_text = "F2 · Текстовый приказ  ·  Enter"
		entry.text_submitted.connect(func(value: String) -> void:
			if practice_active():
				transcript = value
				transcript_source = "Текст"
				phrase_until = Time.get_ticks_msec()+4500
			entry.release_focus()
			entry.hide())

func voice_status(state: String, detail: String) -> void:
	voice_state = state.to_lower()
	voice_detail = detail
	if voice_only() and voice_state == "ready" and not wave.active:
		message = "Скажите «Пулемёт на %s»" % goal()
	if entry:
		entry.tooltip_text = detail

func draw_voice() -> void:
	var status := "Голос недоступен"
	match voice_state:
		"disabled": status = "F3 · Микрофон"
		"missing": status = "Нет Vosk или модели"
		"error":
			status = voice_detail.get_slice(" · ",0)
			if status.is_empty():
				status = "Ошибка микрофона"
			elif status.length() > 19:
				status = "Нет аудиоданных" if status.begins_with("Нет аудиоданных") else "Ошибка микрофона"
		"absent": status = "Нет модуля Voice"
		"denied","permission_denied","refused": status = "Доступ запрещён"
		"ready","listening","idle","silent","active","speaking":
			status = "Речь" if mic > 0.02 or voice_state == "speaking" else "Тишина"
		"starting","loading": status = "Подключение…"
		"permission","permission_required": status = "Запрос доступа"
	if voice_only():
		note(448 if voice_failed() else 12,-20,status.left(16),14,GOLD)
	if voice_transcript_visible():
		# Fixed lower-left interface rail. It never covers mission/practice
		# feedback, radio, text input or map slots.
		var panel := Rect2(12,690,808,48)
		draw_rect(panel,Color("102923ed"))
		draw_rect(panel,GOLD,false,1)
		var raw := transcript_source+": "+transcript if not transcript.is_empty() else "Команда · текстовый ввод"
		draw_string(ThemeDB.fallback_font,Vector2(24,710),fit_ui_text(raw,784,16),HORIZONTAL_ALIGNMENT_LEFT,784,16,PAPER)
		var result := voice_interpretation if not voice_interpretation.is_empty() else "Распознаю…"
		if not message.is_empty() and not voice_interpretation.is_empty():
			result += " · " + message
		draw_string(ThemeDB.fallback_font,Vector2(24,730),fit_ui_text(result,784,15),HORIZONTAL_ALIGNMENT_LEFT,784,15,GOLD)

func fit_ui_text(value: String, max_width: float, font_size: int) -> String:
	var font := ThemeDB.fallback_font
	if font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x <= max_width:
		return value
	var low := 0
	var high := value.length()
	while low < high:
		var middle := floori((low+high+1)/2.0)
		if font.get_string_size(value.left(middle)+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x <= max_width:
			low = middle
		else:
			high = middle-1
	return value.left(low)+"…"

func voice_transcript_visible() -> bool:
	return (with_voice or not practice_mode.is_empty()) and Time.get_ticks_msec() < phrase_until and not menu_dialog_open()

func remember_phrase(value: String) -> void:
	transcript = value
	transcript_source = "Речь"
	voice_interpretation = ""
	phrase_until = Time.get_ticks_msec()+4500

func remember_interpretation(value: String) -> void:
	voice_interpretation = value
	phrase_until = Time.get_ticks_msec()+4500

func _on_text_command_parsed(command: Dictionary) -> void:
	order(command, false)

func practice_check_phrase(raw: String, map: String) -> String:
	var script := load("res://scripts/voice/parser.gd") as Script
	if not script or not script.can_instantiate():
		return "Распознаватель недоступен."
	var parser: Variant = script.new()
	if not parser.has_method("parse_utterance"):
		return "Новый распознаватель недоступен."
	var actions: Array[Dictionary] = parser.parse_utterance(raw,map,false)
	if actions.is_empty():
		return "Не распознано · уточните действие и клетку."
	var lines := PackedStringArray()
	for index: int in actions.size():
		var item := actions[index]
		var slot: String = item.get("slot","")
		var canonical := resolve_slot(map,slot)
		var alias_hint := " · клетка " + slot_label(canonical) if canonical!=slot and not slot.is_empty() else ""
		lines.append("%d. %s%s" % [index+1,item.get("label","Команда"),alias_hint])
	if parser.skipped_fragments > 0:
		lines.append("Пропущено фрагментов: %d" % parser.skipped_fragments)
	return "\n".join(lines)

func menu_dialog_open() -> bool:
	if coop_lan.modal_open():
		return true
	for dialog: Window in [audio_dialog,voice_practice_dialog,difficulty_dialog]:
		if is_instance_valid(dialog) and dialog.visible:
			return true
	return false

func close_menu_dialogs() -> void:
	show_help = false
	coop_lan.hide_lobby()
	for dialog: Window in [audio_dialog,voice_practice_dialog,difficulty_dialog]:
		if is_instance_valid(dialog):
			dialog.hide()

func bounded_dialog_size(preferred: Vector2i) -> Vector2i:
	var viewport := get_viewport_rect().size
	return Vector2i(maxi(320,mini(preferred.x, floori(viewport.x)-30)),maxi(260,mini(preferred.y,floori(viewport.y)-36)))

func configure_dialog(dialog: AcceptDialog, title: String, ok_text: String, preferred: Vector2i) -> VBoxContainer:
	dialog.title = title
	dialog.ok_button_text = ok_text
	dialog.transient = true
	dialog.exclusive = true
	# Same image-based skin for native dialogs, without baking any input text.
	var theme := Theme.new()
	theme.set_stylebox("panel","AcceptDialog",DossierSkin.button_style(DossierSkin.PANEL))
	for kind: String in ["Button","OptionButton"]:
		for state: String in ["normal","hover","pressed","disabled","focus"]:
			var texture: Texture2D = {"normal":DossierSkin.NORMAL,"hover":DossierSkin.HOVER,"pressed":DossierSkin.PRESSED,"disabled":DossierSkin.DISABLED,"focus":DossierSkin.FOCUS}[state]
			theme.set_stylebox(state,kind,DossierSkin.button_style(texture))
	theme.set_color("font_color","Label",PAPER)
	dialog.theme = theme
	var bounds := bounded_dialog_size(preferred)
	dialog.min_size = Vector2i(mini(bounds.x,320),mini(bounds.y,220))
	add_child(dialog)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dialog.add_child(scroll)
	var panel := VBoxContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_constant_override("separation",10)
	scroll.add_child(panel)
	return panel

func open_voice_practice() -> void:
	close_menu_dialogs()
	if is_instance_valid(voice_practice_dialog):
		voice_practice_dialog.queue_free()
	voice_practice_dialog = AcceptDialog.new()
	var panel := configure_dialog(voice_practice_dialog,"Полигон речи","Закрыть",Vector2i(700,380))
	var guide := Label.new()
	guide.text = "Введите фразу так, как её услышал распознаватель. Здесь проверяется только понимание текста, команды не выполняются."
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(guide)
	var map := OptionButton.new()
	var ids: Array = MAPS.keys()
	for id: String in ids:
		map.add_item(MAPS[id])
	map.select(maxi(0,ids.find(chosen_map)))
	panel.add_child(map)
	var field := LineEdit.new()
	field.name = "phrase"
	field.max_length = 450
	field.placeholder_text = "Фраза или несколько связанных команд"
	panel.add_child(field)
	var verify := Button.new()
	verify.text = "Разобрать фразу"
	panel.add_child(verify)
	var output := Label.new()
	output.name = "interpretation"
	output.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	output.custom_minimum_size.y = 165
	output.text = "Результат появится здесь."
	panel.add_child(output)
	var analyze := func() -> void: output.text = practice_check_phrase(field.text,ids[map.selected])
	verify.pressed.connect(analyze)
	field.text_submitted.connect(func(_value: String) -> void: analyze.call())
	voice_practice_dialog.popup_centered(bounded_dialog_size(Vector2i(700,380)))
	field.grab_focus()

func choose_difficulty(id: String) -> void:
	if not in_menu or not set_difficulty(id):
		return
	save_menu_preferences()
	for key: String in difficulty_controls:
		var control: Button = difficulty_controls[key]
		if is_instance_valid(control):
			control.set_pressed_no_signal(key == difficulty_id)
	refresh()
	queue_redraw()

func open_difficulty_menu() -> void:
	if not in_menu:
		return
	close_menu_dialogs()
	if is_instance_valid(difficulty_dialog):
		difficulty_dialog.queue_free()
	difficulty_dialog = AcceptDialog.new()
	difficulty_controls.clear()
	var vbox := configure_dialog(difficulty_dialog,"Выберите сложность","Готово",Vector2i(640,395))
	var hint_label := Label.new()
	hint_label.text = "Выбор действует в следующем бою. Сюжет и открытия доступны на всех уровнях сложности."
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(hint_label)
	var group := ButtonGroup.new()
	for id: String in Difficulty.IDS:
		var choice := Button.new()
		choice.name = "difficulty_"+id
		choice.text = Difficulty.label(id)
		choice.toggle_mode = true
		choice.button_group = group
		choice.custom_minimum_size.y = 40
		choice.button_pressed = id == difficulty_id
		choice.pressed.connect(choose_difficulty.bind(id))
		vbox.add_child(choice)
		difficulty_controls[id] = choice
		var desc := Label.new()
		desc.text = Difficulty.summary(id)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(desc)
	difficulty_dialog.popup_centered(bounded_dialog_size(Vector2i(640,395)))

func close_audio_settings() -> void:
	close_menu_dialogs()

func open_audio_settings() -> void:
	close_menu_dialogs()
	if is_instance_valid(audio_dialog):
		audio_dialog.queue_free()
	audio_dialog = AcceptDialog.new()
	var panel := configure_dialog(audio_dialog,"Настройки звука и голоса","Готово",Vector2i(580,610))
	append_voice_backend_settings(panel)
	var radio := get_node_or_null("Radio")
	if not radio or not radio.has_method("get_audio_settings"):
		var unavailable := Label.new()
		unavailable.text = "Модуль звука недоступен."
		panel.add_child(unavailable)
	else:
		var settings: Dictionary = radio.call("get_audio_settings")
		append_soundtrack_settings(panel,radio)
		if radio.has_method("stop_music_preview"):
			audio_dialog.visibility_changed.connect(func() -> void:
				if not audio_dialog.visible and is_instance_valid(radio):
					radio.call("stop_music_preview"))
		var names := {"master":"Общая громкость","music":"Музыка","voice":"Диктор и радио","sfx":"Звуки игры"}
		for key: String in names:
			var row := HBoxContainer.new()
			panel.add_child(row)
			var label := Label.new()
			label.text = names[key]
			label.custom_minimum_size.x = 195
			row.add_child(label)
			var slider := HSlider.new()
			slider.name = key
			slider.min_value = 0
			slider.max_value = 100
			slider.step = 1
			slider.value = float(settings.get(key,100))
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(slider)
			var pct := Label.new()
			pct.custom_minimum_size.x = 52
			pct.text = "%d%%" % roundi(slider.value)
			row.add_child(pct)
			slider.value_changed.connect(func(value: float) -> void:
				pct.text = "%d%%" % roundi(value)
				radio.call("set_audio_setting",key,value))
			if key not in ["master","music"] and radio.has_method("preview_audio"):
				var preview_button := Button.new()
				preview_button.text = "▶"
				preview_button.tooltip_text = "Прослушать"
				preview_button.pressed.connect(func() -> void: radio.call("preview_audio",key))
				row.add_child(preview_button)
		var mute := CheckButton.new()
		mute.name = "mute"
		mute.text = "Отключить звук"
		mute.button_pressed = bool(settings.get("mute",false))
		panel.add_child(mute)
		mute.toggled.connect(func(value: bool) -> void: radio.call("set_audio_setting","mute",value))
		var description := Label.new()
		description.text = "Изменения применяются сразу и сохраняются автоматически."
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		panel.add_child(description)
	audio_dialog.popup_centered(bounded_dialog_size(Vector2i(580,610)))

func append_soundtrack_settings(panel: VBoxContainer, radio: Node) -> void:
	if not radio.has_method("get_soundtrack_options") or not radio.has_method("preview_music"):
		return
	panel.add_child(HSeparator.new())
	var title := Label.new()
	title.text = "Саундтрек"
	title.add_theme_color_override("font_color",GOLD)
	panel.add_child(title)
	var selector := OptionButton.new()
	selector.name = "soundtrack"
	selector.fit_to_longest_item = false
	panel.add_child(selector)
	var description := Label.new()
	description.name = "soundtrack_description"
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(description)
	var options: Array = radio.call("get_soundtrack_options")
	for info: Dictionary in options:
		var index := selector.item_count
		var available := bool(info.get("available",false))
		selector.add_item(str(info.label)+("" if available else " · недоступен"))
		selector.set_item_metadata(index,str(info.id))
		selector.set_item_disabled(index,not available)
		selector.get_popup().set_item_tooltip(index,str(info.description))
		if bool(info.get("selected",false)):
			selector.select(index)
			description.text = str(info.description)
	var label := Label.new()
	label.text = "Прослушать тему выбранного набора:"
	panel.add_child(label)
	var previews := HBoxContainer.new()
	panel.add_child(previews)
	for key: String in ["menu","hq","battle"]:
		var preview := Button.new()
		preview.name = "preview_score_"+key
		preview.text = {"menu":"Меню ▶","hq":"Штаб ▶","battle":"Бой ▶"}[key]
		preview.tooltip_text = "Прослушать выбранную тему"
		preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview.pressed.connect(func() -> void: radio.call("preview_music",key))
		previews.add_child(preview)
	var restore := Button.new()
	restore.name = "stop_score_preview"
	restore.text = "Вернуть"
	restore.tooltip_text = "Завершить прослушивание и вернуть обычную музыку игры"
	restore.pressed.connect(func() -> void: radio.call("stop_music_preview"))
	previews.add_child(restore)
	selector.item_selected.connect(func(index: int) -> void:
		var id := str(selector.get_item_metadata(index))
		var saved: bool = radio.call("set_audio_setting","soundtrack",id)
		for info: Dictionary in radio.call("get_soundtrack_options"):
			if bool(info.get("selected",false)):
				for i: int in selector.item_count:
					if selector.get_item_metadata(i) == info.id:
						selector.select(i)
				description.text = str(info.description) if saved else "Не удалось сохранить выбор. "+str(info.description))
	panel.add_child(HSeparator.new())


func append_voice_backend_settings(panel: VBoxContainer) -> void:
	var module := get_node_or_null("Voice")
	if not module or not module.has_method("get_backend_options") or not module.has_method("set_backend_preference"):
		return
	var separator := HSeparator.new()
	panel.add_child(separator)
	var title := Label.new()
	title.text = "Локальное распознавание речи"
	title.add_theme_color_override("font_color",GOLD)
	panel.add_child(title)
	var selector := OptionButton.new()
	selector.name = "speech_backend"
	selector.fit_to_longest_item = false
	panel.add_child(selector)
	var hint_label := Label.new()
	hint_label.name = "speech_backend_hint"
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(hint_label)
	var options: Array = module.call("get_backend_options")
	for info: Dictionary in options:
		var index := selector.item_count
		var available := bool(info.get("available",false))
		selector.add_item(str(info.get("label",info.get("id","Модель")))+("" if available else " · недоступна"))
		selector.set_item_metadata(index,str(info.get("id","")))
		selector.set_item_disabled(index,not available)
		selector.get_popup().set_item_tooltip(index,str(info.get("reason","")))
		if bool(info.get("selected",false)):
			selector.select(index)
			hint_label.text = str(info.get("reason",""))
	var tip := Label.new()
	tip.text = "Выбор сохранится и применится при следующем включении F3. Игра не скачивает модели и не запускает микрофон из настроек."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(tip)
	selector.item_selected.connect(func(index: int) -> void:
		var id := str(selector.get_item_metadata(index))
		if bool(module.call("set_backend_preference",id)):
			hint_label.text = "Сохранено. Модель будет выбрана при следующем запуске микрофона."
		else:
			hint_label.text = "Модель недоступна. Сохранён предыдущий выбор."
			for row: Dictionary in module.call("get_backend_options"):
				if bool(row.get("selected",false)):
					for i: int in selector.item_count:
						if selector.get_item_metadata(i) == row.get("id"):
							selector.select(i))

func resize() -> void:
	var space := get_viewport_rect().size
	scale = Vector2.ONE * minf(space.x/1600,space.y/800)
	rest_position = (space - Vector2(1600,800)*scale)/2 + Vector2(0,55)*scale
	position = rest_position
	diorama.resize_render(scale.x * LocalDuel.P1_RECT.size.x/1280.0 if local_duel.active else scale.x)
	local_duel.resize(scale.x)
	if "oversampling_override" in get_viewport():
		get_viewport().set("oversampling_override",maxf(1.0,scale.x))
	if is_instance_valid(map_draw):
		update_board_visuals()
	if is_instance_valid(help_sheet) and help_sheet.is_inside_tree():
		help_sheet.clamp_to_canvas()
	queue_redraw()

func button(key: String, caption: String, x: int, y: int, width: int, action: Callable) -> void:
	var b := Button.new()
	b.position = Vector2(x,y-55)
	b.size = Vector2(width,39)
	b.text = caption
	b.add_theme_font_size_override("font_size",18)
	b.add_theme_color_override("font_color",PAPER)
	for style: String in ["normal","hover","pressed","disabled"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(11)
		box.border_width_bottom = 3
		box.border_color = Color("122d27")
		box.bg_color = Color("395a50")
		if key in ["start","skill","repair","voice","silent"]:
			box.bg_color = Color("986021")
		if key in ["demolish","confirm"]:
			box.bg_color = Color("873f30")
		if style == "hover":
			box.bg_color = box.bg_color.lightened(0.13)
		elif style == "pressed":
			box.bg_color = box.bg_color.darkened(0.17)
		if style == "disabled":
			box.bg_color = INK
		b.add_theme_stylebox_override(style,box)
	b.toggle_mode = key in MAPS or key in ["defense","duel","coop","local_duel","learn"]
	if b.toggle_mode:
		var active := b.get_theme_stylebox("pressed") as StyleBoxFlat
		active.bg_color = Color("845420")
		active.border_color = GOLD
		active.set_border_width_all(2)
		b.add_theme_stylebox_override("hover_pressed",active)
	b.pressed.connect(action)
	hud.add_child(b)
	buttons[key] = b

func toggle_pause() -> void:
	if local_duel.active:
		if not local_duel.result.is_empty():
			return
		if paused and coop_lan.host_waiting():
			message = "Дождитесь подключения P2"
			return
		cancel_sale()
		paused = not paused
		if is_instance_valid(local_duel.p2):
			local_duel.p2.paused = paused
		return
	if not ended:
		cancel_sale()
		paused = not paused

func restart() -> void:
	begin_match(map_id)

func begin_match(id: String) -> void:
	rival_map_view = false
	voice_interpretation = ""
	normal_speed()
	shots.clear()
	clear_preview()
	show_help = false
	orders_tab = false
	step = 0 if tutorial and not coop.active and not local_duel.active else -1
	competitive_mode = local_duel.active
	reset(id,"story" if not practice_mode.is_empty() else "")
	rival_presentation.reset()
	if get("rival") != null:
		var sites := {}
		for coordinate: String in landmark_cells(id):
			sites[coordinate] = active_build_slots[coordinate]
		for coordinate: String in active_build_slots:
			sites[coordinate] = active_build_slots[coordinate]
		get("rival").configure_board(id,ROUTES[id],sites,routes_for_map(id))
	if coop.active:
		coop.begin(self)
		message = "Два игрока · общий бюджет · оба должны быть готовы"
	if local_duel.active:
		local_duel.begin(self)
		message = "Две равные карты · подтвердите готовность"
		resize()
	campaign_recorded = false
	campaign_result = ""
	campaign_after = ""
	campaign_unlocks = ""
	practice_flags.clear()
	practice_reward_shown = false
	transcript = ""
	phrase_until = 0
	if not practice_mode.is_empty():
		step = -1
		money = 1500
		selected = lesson_slot()
		message = "Клетка «%s» выбрана · клик по карте или кнопке справа" % slot_label(selected)
	elif step == 0:
		selected = lesson_slot()

# Battle.tick may call start_wave when preparation expires. In a cooperative
# match it is a gate, never an implicit player acknowledgement.
func start_wave() -> void:
	if local_duel.active:
		if local_duel.both_ready():
			_start_local_duel_wave()
		return
	if coop.active and not coop.both_ready():
		if wave and not wave.active and wave.index > 0:
			wave.preparation = maxf(wave.preparation,1.0)
		return
	var before: int = wave.index if wave else -1
	super.start_wave()
	if coop.active and wave and wave.index > before:
		coop.clear_ready()

func _start_local_duel_wave() -> void:
	if not local_duel.can_ready(self) or not local_duel.both_ready():
		return
	super.start_wave()
	local_duel.p2.start_wave()
	local_duel.mark_started()

func local_duel_set_network_ready(value: bool, epoch: int) -> bool:
	if not coop_lan.is_network_host() or not coop_lan.connected or not local_duel.active:
		return false
	var accepted := local_duel.set_ready(self,2,value,epoch)
	refresh()
	queue_redraw()
	return accepted

func request_wave_start() -> void:
	if local_duel.active:
		local_duel.set_ready(self,1,not local_duel.ready[0])
		refresh()
		queue_redraw()
		return
	if coop.active:
		coop_request_ready(1)
	else:
		start_wave()

func coop_request_ready(player: int) -> void:
	if coop_lan.host_waiting() or (coop_lan.is_network_host() and player == 2):
		return
	if not coop.toggle_ready(self,player):
		return
	message = "P%d · %s" % [player,"готов" if coop.ready[player-1] else "готовность отменена"]
	if coop.both_ready():
		start_wave()
	refresh()
	queue_redraw()

func coop_set_network_ready(value: bool, epoch: int) -> bool:
	if not coop_lan.is_network_host() or not coop_lan.connected or not coop.set_ready(self,2,value,epoch):
		return false
	message = "P2 · %s" % ["готов" if value else "готовность отменена"]
	if coop.both_ready():
		start_wave()
	refresh()
	queue_redraw()
	return true

func maintenance(action: String, slot_id: String) -> void:
	slot_id = resolve_slot(map_id,slot_id)
	var before: int = money
	var count := towers.size()
	var tower: Tower = towers.get(slot_id)
	var integrity := tower.integrity if tower else -1
	super.maintenance(action,slot_id)
	if before != money or count != towers.size() or (is_instance_valid(tower) and integrity != tower.integrity):
		if coop.active:
			coop.invalidate_plan(self)
		local_duel.invalidate_plan(1)

func change_mode() -> void:
	if local_duel.active:
		message = "В дуэли выбор приоритета отключён для обоих"
		return
	var t: Tower = towers.get(selected)
	if t and not paused and not ended:
		t.mode = (t.mode + 1) % 3
		coop.invalidate_plan(self)
		local_duel.invalidate_plan(1)

func issue(action: String, key: String) -> void:
	clear_preview()
	order({"action":action,"target":selected,"tower_type":key if action=="build" else "",
		"ability_name":key if action=="ability" else ""})

func _input(event: InputEvent) -> void:
	if menu_dialog_open():
		return
	if not in_menu and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and show_help:
			show_help = false
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F1 or (not entry_has_focus() and event.unicode == 63):
			toggle_help()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and help_sheet.owns_keyboard():
		return
	if coop_lan.mode == "phone" and not coop_lan.connected and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6 and not entry_has_focus():
		coop_lan.reset_phone_pairing()
		get_viewport().set_input_as_handled()
		return
	if local_duel.active and local_duel.handle_input(self,event):
		get_viewport().set_input_as_handled()
		refresh()
		queue_redraw()
		return
	if coop.active and not coop_lan.is_network_host() and coop.handle_input(self,event):
		get_viewport().set_input_as_handled()
		refresh()
		queue_redraw()
		return
	if not event is InputEventKey:
		return
	if in_menu:
		if event.keycode == KEY_ESCAPE and event.pressed and not event.echo and menu_page != "home":
			open_menu_page("home")
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_F4 and event.pressed and not event.echo:
		toggle_rival_map()
		get_viewport().set_input_as_handled()
		return
	if (practice_active() or local_duel.active) and event.keycode == KEY_F3 and event.pressed and not event.echo:
		toggle_practice_voice()
		get_viewport().set_input_as_handled()
		return
	if voice_only():
		if event.keycode == KEY_F3 and event.pressed and not event.echo:
			voice_mode_requested.emit(voice_failed())
		if event.keycode in [KEY_F2,KEY_F3,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE and event.pressed:
		clear_preview()
		show_help = false
		if entry:
			entry.release_focus()
			entry.hide()
		return
	if entry and event.keycode == KEY_F2 and event.pressed and not event.echo:
		toggle_practice_text()
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_SPACE and not voice_only() and accepts_heat() and not paused:
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			rally()
		return
	if phase != "last_directive":
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		request_directive()

func _unhandled_input(event: InputEvent) -> void:
	if in_menu or voice_only() or orders_tab or rival_map_view:
		return
	if event is InputEventMouseButton and event.pressed:
		clear_preview()
	if paused or ended or phase == "last_directive" or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var slot := board_slot_at(to_local(event.position))
	if not slot.is_empty():
		selected = slot
		message = "Выбрано: " + slot_label(slot)
		if not build_slots(map_id).has(slot):
			message += " · " + block_reason(map_id,slot) + " · только поддержка"
		refresh()
		queue_redraw()

func _physics_process(dt: float) -> void:
	if in_menu or (voice_only() and voice_failed() and not ended):
		return
	if local_duel.active:
		if local_duel.result.is_empty():
			# Both independent battles receive the exact same fixed step before
			# scoring either, including simultaneous HQ losses.
			tick(dt)
			local_duel.tick_after_p1(self,dt)
		return
	tick(dt)
	if pace == 2 and not paused and not ended:
		# Battle.tick also decrements the confirmation window. Offset the extra tick.
		if pending_sale:
			sale_time += dt
		tick(dt)

func _process(dt: float) -> void:
	if in_menu:
		map_draw.hide()
		ui.advance(dt,buttons,true,menu_page)
		queue_redraw()
		return
	if rival_map_view and (ended or phase == "last_directive" or not opponent_available()):
		rival_map_view = false
		orders_tab = false
	if not paused:
		pulse_angle = fmod(pulse_angle + dt * TAU * (0.5 + heat.value / 100), TAU)
	position = rest_position
	if motion_effects_active() and map_id == "river" and strike in ["airstrike", "artillery"] and effect > 0.33 and not ended:
		shake = Vector2.from_angle(effect * 190) * 3
	else:
		shake = Vector2.ZERO
	update_board_visuals()
	update_rival_presentation(dt)
	local_duel.update_visuals(self,dt)
	diorama.effects_enabled = motion_effects_active()
	diorama.update_figures(towers,units,0.0 if paused or ended or (voice_only() and voice_failed()) else dt*pace,animation_time)
	if ghost and (ghost_slot != selected or towers.has(selected) or paused or ended or orders_tab or wave.index >= wave.limit):
		clear_preview()
	for shot: Dictionary in shots.duplicate():
		if not paused:
			shot.life -= dt
		if shot.life <= 0:
			shots.erase(shot)
	update_lesson()
	update_practice()
	refresh()
	ui.advance(dt,buttons,false,menu_page)
	var current: Tower = towers.get(selected)
	ui.update_stats(ceili(hp),money,wave.index,selected if current else "",float(current.integrity)/current.capacity() if current else 1.0)
	overlay.queue_redraw()
	queue_redraw()

func voice_failed() -> bool:
	return with_voice and voice_state in ["absent","disabled","denied","missing","error","refused","permission_denied"]

func practice_active() -> bool:
	return not in_menu and not practice_mode.is_empty()

# A microphone is optional in either practice mode. Regular voice-only matches
# keep their dedicated control mode and fallback buttons.
func voice_only() -> bool:
	return with_voice and not practice_active() and not local_duel.active

func toggle_practice_voice() -> void:
	if not practice_active() and not local_duel.active:
		return
	choose_mode(not with_voice or voice_failed())

func toggle_practice_text() -> void:
	if not entry or in_menu or voice_only():
		return
	if entry.visible and entry.has_focus():
		entry.release_focus()
		entry.hide()
	else:
		entry.show()
		entry.grab_focus()
	refresh()

func refresh() -> void:
	var failed := voice_only() and voice_failed()
	for key: String in buttons:
		var b: Button = buttons[key]
		var menu_key := key in MAPS or key in ["voice","silent","learn","defense","duel","coop","local_duel","coop_lan"] or campaign_menu_button(key)
		var accessible := in_menu or not voice_only() or key in ["exit","menu","audio_pause","offline","retry","orders","rival_map","practice_refill","help"]
		b.mouse_filter = Control.MOUSE_FILTER_STOP if accessible else Control.MOUSE_FILTER_IGNORE
		b.focus_mode = Control.FOCUS_ALL if accessible else Control.FOCUS_NONE
		if menu_key:
			b.visible = in_menu
			if b.toggle_mode:
				b.set_pressed_no_signal(key == chosen_map or (key == "defense" and not duel and not coop_choice and not local_duel_choice) or (key == "duel" and duel and not coop_choice and not local_duel_choice) or (key == "coop" and coop_choice) or (key == "local_duel" and local_duel_choice) or (key == "learn" and tutorial))
		elif in_menu:
			b.hide()
		else:
			b.visible = not orders_tab or b.position.x < 1280
	if entry and (voice_only() or in_menu):
		entry.release_focus()
		entry.hide()
	for key: String in ["practice_text","practice_mic","practice_exit","practice_focus","practice_refill"]:
		buttons[key].visible = practice_active()
	if in_menu:
		refresh_campaign_menu()
		queue_redraw()
		return
	buttons.practice_text.disabled = not is_instance_valid(entry)
	buttons.practice_mic.disabled = not has_node("Voice")
	buttons.practice_text.tooltip_text = "Текстовый приказ работает даже с включённым микрофоном"
	buttons.practice_mic.text = "Микр. · F3" if not with_voice else ("Повтор · F3" if voice_failed() else "Выкл. · F3")
	buttons.practice_mic.tooltip_text = voice_detail if not voice_detail.is_empty() else "Необязательно: можно продолжать щёлкать мышью"
	buttons.practice_focus.visible = practice_active() and practice_mode == "guided" and not paused and not ended and not accepts_heat() and not practice_step_key().is_empty()
	buttons.practice_refill.visible = practice_active() and not ended and not paused and (not entry or not entry.visible)
	buttons.retry.visible = failed
	buttons.offline.visible = failed
	buttons.exit.visible = failed
	buttons.exit.position = Vector2(310,-47)
	buttons.menu.visible = (paused or ended) and (not local_duel.active or paused or not local_duel.result.is_empty())
	buttons.audio_pause.visible = paused and not ended
	buttons.support.visible = not voice_only() and accepts_heat() and not paused
	buttons.speed.text = "×%d" % pace
	buttons.speed.disabled = wave.index >= wave.limit or ended or local_duel.active
	buttons.help.text = "?"
	buttons.help.tooltip_text = "Закрыть справочник · Esc / F1" if show_help else "Голосовые команды · перетаскиваемый справочник · F1"
	buttons.skip.visible = (not entry or not entry.visible) and step >= 0 and not with_voice and not paused and not ended
	var t: Tower = towers.get(selected)
	var locked := paused or ended or phase == "last_directive"
	for id: String in ["repair","demolish","upgrade","mode"]:
		buttons[id].visible = t != null and not orders_tab and (not local_duel.active or id not in ["demolish","mode"])
	for id: String in ["power","speed_branch"]:
		buttons[id].visible = t != null and not orders_tab and t.branch_choices_available()
		buttons[id].disabled = locked or not t or wave.index == wave.limit or not t.branch_choices_available() or money < t.price()
		if t:
			var path := "power" if id == "power" else "speed"
			buttons[id].text = "%s · %d" % [t.branch_name(path),t.price()]
			buttons[id].tooltip_text = t.branch_hint(path) + "\nСкажите: «Выбери ветку %s на %s»" % [t.branch_name(path),slot_label(selected)]
	buttons.confirm.visible = pending_sale != null and not orders_tab
	buttons.cancel.visible = buttons.confirm.visible
	buttons.orders.visible = opponent_available()
	buttons.rival_map.visible = opponent_available()
	buttons.orders.text = "Башни" if orders_tab else "Отряды"
	buttons.rival_map.text = "Моя карта" if rival_map_view else "Карта ИИ"
	buttons.rival_map.tooltip_text = "Вернуться к своей карте и башням · F4" if rival_map_view else "Посмотреть арену ИИ · F4"
	buttons.orders.tooltip_text = "Вернуться к своей карте и башням" if orders_tab else "Открыть список игровых отрядов"
	buttons.orders.disabled = ended or phase == "last_directive"
	buttons.rival_map.disabled = ended or phase == "last_directive"
	var opponent: Variant = get("rival") if duel else null
	for code: String in TROOPS:
		var send: Button = buttons["send"+code]
		send.visible = orders_tab and opponent != null
		if send.visible:
			var cost: int = opponent.COST[code]
			send.text = "%s · %d кр." % [TROOPS[code],cost]
			send.disabled = locked or not wave.active or wave.index >= wave.limit or money < cost
			var why := "Во время волны" if not wave.active else "Не хватает кредитов" if money < cost else "Отправить отряд"
			send.tooltip_text = "%s · %s · %d кр.\n%s" % [TROOPS[code],RivalModel.ROLES[code],cost,why]
	if t:
		var price := "%d кр." % t.repair_price() if wave.index < wave.limit else "бесплатно"
		if t.repair_wait > 0.000001:
			price = "%d с" % ceili(t.repair_wait)
		buttons.repair.text = ("Восстановить" if t.integrity == 0 else "Ремонт") + " · " + price
		buttons.repair.disabled = locked or t.integrity == t.capacity() or t.repair_wait > 0.000001
		buttons.demolish.disabled = locked or wave.index == wave.limit or pending_sale != null
		buttons.demolish.text = "Снос закрыт" if wave.index == wave.limit else "Снести · +%d кр." % t.refund()
		if pending_sale:
			buttons.demolish.text = "Снести %s? · %d с" % [slot_label(selected),ceili(sale_time)]
	buttons.skill.visible = not orders_tab and t != null and t.integrity > 0 and t.profile.level >= 2
	if buttons.skill.visible:
		var data: Array = t.skill_data()
		var status := "готов" if t.recharge <= 0 else "%d с" % ceili(t.recharge)
		buttons.skill.text = "%s · %s" % [data[0],"ур. 3" if t.profile.level == 2 else status]
		buttons.skill.tooltip_text = data[2]
		buttons.skill.icon = skill_icons.get(t.kind)
		buttons.skill.disabled = not wave.active or t.recharge > 0 or paused or ended or phase == "last_directive" or t.profile.level < 3
	buttons.directive.visible = not voice_only() and phase == "last_directive" and not paused
	buttons.pause.text = "Продолжить" if paused else "Пауза"
	buttons.start.disabled = ended or paused or wave.active
	buttons.start.text = "Волна %d / %d" % [wave.index,wave.limit] if wave.active or ended else "Начать волну %d" % (wave.index+1)
	if coop.active and not wave.active and not ended:
		buttons.start.text = "Ожидание P2" if coop_lan.host_waiting() else ("P1: готов ✓" if coop.ready[0] else "P1: готовность")
		buttons.start.disabled = locked or wave.index >= wave.limit or pending_sale != null or coop_lan.host_waiting()
		buttons.start.tooltip_text = "Волна начинается после готовности обоих; нажмите повторно для отмены"
	else:
		buttons.start.tooltip_text = ""
	if local_duel.active:
		buttons.start.text = "Ожидание P2" if coop_lan.host_waiting() else ("P1 готов ✓" if local_duel.ready[0] else ("Волна %d / %d" % [wave.index,wave.limit] if local_duel.round_open else "P1: готовность"))
		buttons.start.disabled = not local_duel.can_ready(self)
		buttons.start.tooltip_text = "Одинаковая волна начинается только после готовности обоих"
	for key: String in Tower.DATA:
		buttons[key].visible = not t and not orders_tab
		buttons[key].disabled = paused or ended or wave.index == wave.limit or t != null or not build_slots(map_id).has(selected) or (practice_active() and money < int(Tower.DATA[key][0]))
	buttons.upgrade.disabled = wave.index == wave.limit or paused or ended or not t or not t.can_upgrade() or money < t.price()
	buttons.upgrade.text = "Усилить" if not t else ("Максимум" if t.profile.level == 3 else ("Выберите путь ↑" if t.branch_choices_available() else "Усилить    ·    %d" % t.price()))
	buttons.mode.disabled = phase == "last_directive" or paused or ended or not t or t.kind == "radar_tower"
	buttons.mode.text = "Цель" if buttons.mode.disabled else "Цель · " + ["Первый","Сильнейший","Ближайший"][t.mode]
	for key: String in timers:
		buttons[key].visible = not orders_tab
		buttons[key].disabled = phase == "last_directive" or paused or ended or timers[key] > 0.000001
		buttons[key].text = NAMES[key] + ("    ·    %d с" % ceili(timers[key]) if timers[key] > 0.000001 else "    ·    готов")

func note(x: float,y: float,s: String,size_px := 20,color := INK,width := -1) -> void:
	draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,size_px,color)

func board_slot_at(local_screen_point: Vector2) -> String:
	if not SLOTS.has(map_id):
		return ""
	if local_duel.active:
		return point_to_cell(local_duel.screen_to_p1(self,local_screen_point))
	return point_to_cell(screen_to_board(local_screen_point))

func board_view_transform() -> Transform2D:
	var projected: Transform2D = diorama.board_transform()
	projected.origin += shake
	if local_duel.active:
		var factor := LocalDuel.P1_RECT.size/Vector2(1280,720)
		projected = Transform2D(Vector2(factor.x,0),Vector2(0,factor.y),LocalDuel.P1_RECT.position)*projected
	return projected

func board_to_screen(point: Vector2) -> Vector2:
	# Coordinates local to Main (before the viewport resize transform).
	return board_view_transform()*point

func screen_to_board(point: Vector2) -> Vector2:
	return board_view_transform().affine_inverse()*point

func adopt_render_nodes(_command: Dictionary = {}) -> void:
	# Tower logic uses its original local position. Keeping that transform
	# while changing only the visual parent projects its existing 2D cues;
	# no range, route, coordinates or simulation values are altered.
	for t: Tower in towers.values():
		if t.get_parent() != map_draw:
			t.reparent(map_draw,false)

func update_board_visuals() -> void:
	map_draw.transform = board_view_transform()
	map_draw.visible = not in_menu and not rival_map_view and not local_duel.active
	adopt_render_nodes()

func load_background(id: String) -> void:
	shake = Vector2.ZERO
	diorama.change_map(id)
	update_board_visuals()
	pulse_angle = 0

func _draw() -> void:
	if in_menu:
		draw_menu()
		return
	if map_id.is_empty():
		return
	ui.draw_match_frame(self)
	if local_duel.active:
		local_duel.draw(self)
		ui.draw_side_panel(self)
		draw_status(towers.get(selected))
		draw_voice()
		ui.draw_match_transition(self)
		return
	if rival_map_view and opponent_available():
		draw_rival_map()
		draw_voice()
		ui.draw_match_transition(self)
		return
	# Actual textured terrain, road meshes, sidewalls and figures share the
	# same Camera3D. A small projected grade/atmosphere layer adds sky color;
	# physical and contact shadows are already in the 3D image.
	if not is_instance_valid(diorama.terrain):
		draw_set_transform_matrix(board_view_transform())
		if diorama.backdrop:
			draw_texture_rect(diorama.backdrop,Rect2(0,0,1280,720),false)
		else:
			draw_landscape()
		draw_road()
	draw_set_transform(shake)
	draw_texture_rect(diorama.get_texture(),Rect2(0,0,1280,720),false)
	draw_set_transform_matrix(board_view_transform())
	diorama.draw_ground_lighting(self)
	diorama.draw_atmosphere(self)
	draw_set_transform(Vector2.ZERO)
	draw_board()
	draw_voice()
	ui.draw_match_transition(self)

func draw_landscape() -> void:
	draw_rect(Rect2(0,0,1280,720),PAPER)
	var water := Color("82afad")
	if map_id == "river":
		draw_rect(Rect2(0,0,1280,720),Color("93ad70"))
		var bend := PackedVector2Array()
		for x: int in range(-80,1361,8):
			bend.append(Vector2(x,360+34*sin((x-600)/131.0)))
		draw_polyline(bend,Color("73875b"),172,true)
		draw_polyline(bend,Color("c7b984"),148,true)
		draw_polyline(bend,Color("377e82"),130,true)
		draw_polyline(bend,Color("408f90"),110,true)
	else:
		draw_rect(Rect2(0,0,340,350),water)
		for y: int in [50,160,270]:
			draw_rect(Rect2(120,y,225,48),PAPER)
	for x: int in range(0,1280,40):
		draw_line(Vector2(x,0),Vector2(x,720),Color(INK,0.09))
	for y: int in range(0,720,40):
		draw_line(Vector2(0,y),Vector2(1280,y),Color(INK,0.09))

var soil: Array[PackedVector2Array] = []

func prepare_soil(road: PackedVector2Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 418
	for layer: int in 4:
		var strokes := PackedVector2Array()
		for i: int in road.size()-1:
			var axis := road[i].direction_to(road[i+1])
			var length := int(road[i].distance_to(road[i+1]))
			for j: int in length:
				var offset := rng.randf_range(-27,27)
				var width := rng.randf_range(1,6)
				if layer < 2:
					offset = (30 if layer == 0 else 26) * (-1 if j%2 else 1)
					offset += rng.randf_range(-2,2)
					width = rng.randf_range(3,10)
				var p := road[i]+axis*j+axis.orthogonal()*offset
				if (absf(p.x-600)<27 and p.y>154 and p.y<566) and i != 1 and layer<2:
					continue
				if i == 1 and (p.y<207 or p.y>513) and layer<2:
					continue
				strokes.append(p)
				strokes.append(p+axis*minf(width,length-j))
		soil.append(strokes)

func aiming() -> bool:
	for key: String in ABILITIES:
		if buttons[key].is_hovered() and not buttons[key].disabled:
			return true
	return false

func draw_road() -> void:
	var road := PackedVector2Array(ROUTES[map_id])
	draw_polyline(road,Color("88623d"),64)
	draw_polyline(road,Color("bd915b"),56)
	draw_polyline(road,Color("c89f6d"),45)
	if map_id == "river":
		if soil.is_empty():
			prepare_soil(road)
		draw_multiline(soil[0],Color("86633fc0"),6)
		draw_multiline(soil[1],Color("bd915bca"),6)
		draw_multiline(soil[2],Color("71472832"),1.8)
		draw_multiline(soil[3],Color("ffe7ac38"),1.4)
	var guide := Color(INK,0.83 if aiming() else 0.26)
	for i: int in road.size()-1:
		draw_dashed_line(road[i],road[i+1],guide,2,14)

	if map_id == "river":
		for spread: int in 7:
			draw_rect(Rect2(569,304,76,120).grow(spread),Color("101c18",0.10))
		draw_rect(Rect2(562,295,76,120),Color("67442e"))
		for i: int in 10:
			draw_rect(Rect2(565,296+i*12,70,10),Color("d9a361") if i%2 else Color("c59258"))
			for j: int in 4:
				draw_line(Vector2(569+(i*7+j*19)%39,298+i*12+j*2),Vector2(611+(i*9+j*5)%17,298+i*12+j*2),Color("623b243b"),1)
		draw_rect(Rect2(568,295,5,120),Color("361f1555"))
		for x: int in [562,632]:
			draw_rect(Rect2(x,295,6,120),Color("825531"))
			for y: int in range(295,416,38):
				draw_rect(Rect2(x-2,y,10,9),Color("f1c280"))

# The view module may project the complete arena. Keep control labels upright
# at its actual projected centers; the logical simulation stays unchanged.
func map_ui_point(point: Vector2) -> Vector2:
	return call("board_to_screen",point) if has_method("board_to_screen") else point

func draw_chessboard() -> void:
	# Leave each road visually uninterrupted: only construction terrain
	# gets the grid, except for an explicit hovered/selected road target.
	var extent := GRID_SIZE
	var legal := build_slots(map_id)
	var pointer := board_slot_at(get_local_mouse_position())
	for r: int in GRID_ROWS:
		for col: int in GRID_COLUMNS:
			var slot := String.chr(97+col)+str(r+1)
			var rect := Rect2(Vector2(col,r)*extent,extent)
			if legal.has(slot):
				draw_rect(rect,Color(0.06,0.13,0.10,.075 if (col+r)%2 == 0 else .015))
				draw_rect(rect,Color("d0e4d35c"),false,.8,true)
			elif block_reason(map_id,slot) != "На дороге":
				draw_rect(rect,Color(0.09,0.10,0.11,.12))
				var center := rect.get_center()
				draw_line(center-Vector2(6,6),center+Vector2(6,6),Color("dcb3a36a"),1.1,true)
				draw_line(center+Vector2(-6,6),center+Vector2(6,-6),Color("dcb3a36a"),1.1,true)
			if slot == selected or slot == pointer:
				var tint := Color("e6c97b") if legal.has(slot) else Color("f3a18d")
				draw_rect(rect.grow(-1.6),Color(tint,.21 if slot==selected else .075))
				draw_rect(rect.grow(-1.6),Color(tint,.94 if slot==selected else .72),false,2.4 if slot==selected else 1.4)

func draw_grid_axes() -> void:
	# Upright, sparse axis labels hug the edge rather than fill all cells.
	for col: int in GRID_COLUMNS:
		var p := board_to_screen(Vector2((col+.5)*GRID_SIZE.x,0))
		draw_rect(Rect2(p-Vector2(9,17),Vector2(18,16)),Color("142c31dd"))
		note(p.x-9,p.y-4,String.chr(65+col),12,PAPER,18)
	for r: int in GRID_ROWS:
		var p := board_to_screen(Vector2(0,(r+.5)*GRID_SIZE.y))
		draw_rect(Rect2(p-Vector2(20,8),Vector2(18,16)),Color("142c31dd"))
		note(p.x-20,p.y+4,str(r+1),12,PAPER,18)

func draw_grid_pad(p: Vector2, slot: String, installed: Tower, active: bool) -> void:
	var legal := build_slots(map_id).has(slot)
	var color := Color("a7d8c2") if legal else Color("eca38b")
	if installed:
		color = Color("e9a38e") if installed.integrity==0 else Color("e8bd7d") if installed.integrity<installed.capacity() else Color("acdcd1")
	var border := GOLD if active and legal else color
	var hex := PackedVector2Array()
	for i: int in 6:
		var a := TAU*i/6.0
		hex.append(p+Vector2(cos(a)*16,sin(a)*9))
	if not installed:
		draw_colored_polygon(hex,Color("153036bc"))
	hex.append(hex[0])
	draw_polyline(hex,Color(border,1.0 if active else .72),2,true)
	if not installed:
		if legal:
			draw_line(p-Vector2(4,0),p+Vector2(4,0),border,2,true)
			draw_line(p-Vector2(0,4),p+Vector2(0,4),border,2,true)
		else:
			draw_line(p-Vector2(4,4),p+Vector2(4,4),border,2,true)
			draw_line(p-Vector2(4,-4),p+Vector2(4,-4),border,2,true)
	var caption := slot_label(slot) + (" · %d" % installed.profile.level if installed else "")
	var width := 42 if installed else 32
	var label := Rect2(p+Vector2(-width*.5,13),Vector2(width,18))
	draw_rect(label,Color("142b31da"))
	draw_rect(label,Color(border,.76),false,1)
	note(label.position.x,label.position.y+13,caption,12,PAPER,width)

func draw_board() -> void:
	var routes := routes_for_map(map_id)
	var road := PackedVector2Array(routes[0])
	draw_set_transform_matrix(board_view_transform())
	draw_chessboard()
	if not wave.active and not ended:
		for lane: Array in routes:
			var heading: Vector2 = lane[0].direction_to(lane[1])
			var perpendicular := heading.orthogonal()
			for x: int in [52,112,172]:
				var p: Vector2 = lane[0]+heading*x
				draw_polyline(PackedVector2Array([p-heading*12-perpendicular*11,p,p-heading*12+perpendicular*11]),Color("b12f22"),4,true)
	# Labels and pads are screen-aligned, while range/route outlines lie on
	# the exact projected ground plane and remain consistent with hit tests.
	draw_set_transform(Vector2.ZERO)
	var base: Vector2 = board_to_screen(road[-1]+Vector2(-92,-60))
	draw_rect(Rect2(base,Vector2(92,34)),INK)
	note(base.x+12,base.y+25,"ШТАБ",20,GOLD)
	var t: Tower = towers.get(selected)
	if not with_voice and not practice_active():
		note(12,-20,("P1 · F2" if coop.active else MAPS[map_id] + " · F2"),16,GOLD)
	draw_set_transform_matrix(board_view_transform())
	if ghost and build_slots(map_id).has(ghost_slot):
		var point: Vector2 = build_slots(map_id)[ghost_slot]
		draw_arc(point,Tower.DATA[ghost_kind][3],0,TAU,100,GOLD,3,true)
	if t:
		draw_arc(t.position,t.radius,0,TAU,96,Color(INK,0.45),2,true)
	draw_set_transform(Vector2.ZERO)
	var pointer := board_slot_at(get_local_mouse_position())
	var all_targets := target_slots(map_id)
	var legal := build_slots(map_id)
	# Only occupied or active coordinate cells draw pad details. The current
	# status card is at the side of the screen; no dense label collisions.
	for slot: String in all_targets:
		var p := board_to_screen(all_targets[slot])
		var installed: Tower = towers.get(slot)
		if installed:
			draw_grid_pad(p,slot,installed,pointer==slot or selected==slot)
		elif selected == slot or pointer == slot:
			draw_grid_pad(p,slot,null,true)
		elif legal.has(slot):
			# Buildable coordinate centres are subtle, small and unobtrusive.
			draw_circle(p,2.4,Color("c3e6d19c"),true,-1,true)
	draw_grid_axes()
	if coop.active and all_targets.has(coop.slot):
		coop.draw_marker(self,board_to_screen(all_targets[coop.slot]))
	draw_set_transform_matrix(board_view_transform())
	for key: String in ABILITIES:
		if buttons[key].is_hovered() and not buttons[key].disabled:
			var center: Vector2 = marks.get(selected,target_slots(map_id).get(selected,Vector2.ZERO))
			draw_arc(center, ABILITIES[key][0], 0, TAU, 96, Color("c53626"), 3)
			for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
				draw_line(center-axis*25,center+axis*25,Color("c53626"),3)
	if effect > 0 and not ended:
		if strike != "emp_flare":
			var origin := Vector2(1200, 504)
			for i: int in range(0, 48, 2):
				var a := i / 48.0
				var b := (i+1) / 48.0
				draw_line(origin.lerp(impact,a)+Vector2.UP*460*a*(1-a),
					origin.lerp(impact,b)+Vector2.UP*460*b*(1-b),Color("ca3928"),4)
		draw_circle(impact,blast,Color(1,0.45,0,effect))
		draw_arc(impact,blast,0,TAU,72,Color("ae4328"),4)
	draw_set_transform(Vector2.ZERO)
	ui.draw_side_panel(self)
	draw_status(t)
	if not wave.active and not ended and wave.index < wave.limit:
		var upcoming := wave.index+1
		var counts := wave.preview_codes(upcoming)
		var title := "ВОЛНА %d / %d" % [upcoming,wave.limit]
		if counts.has("X"):
			title += "  ·  БОСС: КОЛОСС"
		if coop.active:
			title += "  ·  ГОТОВЫ %d / 2" % coop.ready_count()
		elif not practice_mode.is_empty():
			title += "  ·  ПОЛИГОН · запуск по кнопке"
		elif wave.preparation > 0:
			title += "  ·  Подготовка %d с" % ceili(wave.preparation)
		# First introductions are visible immediately, with actual model portraits.
		# The 82px maximum header ends above the topmost projected board point.
		enemy_wave_preview.draw(self,wave,Rect2(10,8,1258,82),title,230.0)
	elif wave.active and not ended and not accepts_heat():
		for enemy: Enemy in units:
			if enemy.kind == "X":
				draw_rect(Rect2(296,8,688,52),INK)
				note(296,29,"КОЛОСС  ·  %d%%" % roundi(clampf(enemy.health_fraction(),0,1)*100),18,GOLD,688)
				draw_rect(Rect2(316,39,648,10),Color("566761"))
				draw_rect(Rect2(316,39,648*clampf(enemy.health_fraction(),0,1),10),Color("f6ae66"))
				break
	if accepts_heat():
		var label := "СРОЧНАЯ ДИРЕКТИВА" if urgent else "ДЕРЖАТЬ СТРОЙ"
		draw_rect(Rect2(0,0,1280,48),INK)
		note(15,31,"%s   ·   %d" % [label,heat.value],19,GOLD)
		note(585,31,"Темп стрельбы  %d%%" % roundi(100*overheat()*heat.fire_rate()),17,PAPER)
		draw_rect(Rect2(310,8,240,12),Color("566761"))
		draw_rect(Rect2(310,8,heat.value*2.4,12),Color("cd542f"))
		for n: int in [25,50,75]:
			draw_rect(Rect2(310+n*2.4,8,3,12),GOLD if heat.value>=n else PAPER)
			note(300+n*2.4,39,str(n),15,PAPER)
		if phase == "last_stand" and with_voice:
			note(808,31,"Поддержите расчёты голосом · «Держись!»",18,GOLD)
	if not accepts_heat():
		draw_rect(Rect2(1045,11,220,32),Color("102923dc"))
		draw_rect(Rect2(1045,11,220,32),Color("d9b67799"),false,1)
		note(1045,32,diorama.day_phase_label(),16,GOLD,220)

func banner(y: float, caption: String, color: Color) -> void:
	overlay.draw_rect(Rect2(310,y,660,66),INK)
	overlay.draw_rect(Rect2(315,y+5,650,56),color,false,2)
	overlay.draw_string(ThemeDB.fallback_font,Vector2(310,y+42),caption,HORIZONTAL_ALIGNMENT_CENTER,660,25,color)

func draw_enemy_health() -> void:
	var occupied: Array[Rect2] = []
	for enemy: Enemy in units:
		var fraction := enemy.health_fraction()
		if fraction >= 1.0 or fraction <= 0.0:
			continue
		for lift: int in [0, 9, 18]:
			var bar := Rect2(board_to_screen(enemy.position) + Vector2(-13,(-62 if enemy.kind in ["X","Y","Z","Q"] else -31)-lift)*Enemy.VISUAL_SCALE, Vector2(26,5)*Enemy.VISUAL_SCALE)
			var blocked := false
			for other: Rect2 in occupied:
				if other.intersects(bar):
					blocked = true
					break
			if blocked:
				continue
			occupied.append(bar.grow(3))
			overlay.draw_rect(bar, Color("30261f"))
			overlay.draw_rect(Rect2(bar.position+Vector2.ONE,Vector2(maxf(1,24*fraction),3)),GOLD)
			break

func draw_overlay() -> void:
	if local_duel.active:
		return
	if not rival_map_view:
		draw_enemy_health()
		draw_traces()
		draw_task_panel()
		draw_guidance()
	var field := Rect2(0,0,1280,720)
	if phase in ["buildup","last_stand","last_directive"]:
		var pulse := sin(pulse_angle) if motion_effects_active() else 0.0
		var light := GOLD if phase == "buildup" else Color("ee3722")
		overlay.draw_rect(field,Color(light,0.08+0.03*pulse))
		var closing := phase == "last_directive"
		for i: int in 20:
			var alpha := (1.0-i/20.0) * (0.65 if closing else 0.18)
			overlay.draw_rect(field.grow(-3-i*6),Color(INK,alpha),false,6)
		if motion_effects_active():
			var noise := Color(INK,0.08*(1-heat.value/100))
			var span := 100.0 - 70.0*minf(phase_time,1) if closing else 120.0
			for i: int in 90:
				var y := fmod(i*113.0+animation_time*66,720)
				var length := span*(0.6+0.4*sin(i+animation_time*7))
				for side: int in [0,1]:
					overlay.draw_rect(Rect2((1280-length)*side,y,length,2),noise)
	if paused:
		banner(312,"ПАУЗА",PAPER)
	elif phase == "last_directive":
		banner(280,"ОТДАТЬ ПОСЛЕДНИЙ ПРИКАЗ · %d" % ceili(12-phase_time),GOLD)
	elif ended:
		if hp <= 0 or phase == "defeat":
			overlay.draw_rect(field,Color(INK,0.76*minf(1,phase_time*2) if motion_effects_active() else 0.76))
			if not motion_effects_active() or fmod(phase_time,1) < 0.5:
				overlay.draw_circle(Vector2(1552,680),9,Color("ef472c"))
			banner(312,outcome,PAPER)
		elif phase_time >= 0.4:
			banner(312,outcome,GOLD)
		if campaign_recorded and not active_mission.is_empty() and not campaign_after.is_empty():
			draw_campaign_after_scene()

func pick_branch(action: String) -> void:
	tactical(action,selected)

func opponent_available() -> bool:
	return not in_menu and duel and get("rival") != null

func entry_has_focus() -> bool:
	return (is_instance_valid(entry) and entry.has_focus()) or (is_instance_valid(help_sheet) and help_sheet.owns_keyboard())

func help_mode_hint() -> String:
	if coop.active:
		if coop_lan.mode == "phone":
			return "P1 — мышь/F2; P2 — браузер телефона. Оба подтверждают готовность. F6 — новый PIN при потере связи."
		if coop_lan.is_network_host():
			return "P1 — мышь/F2; P2 — тактическая LAN-панель. Оба подтверждают готовность."
		return "P1 — мышь/F2. P2: J/L — клетка, I/K — действие, U — выполнить, O — готовность (крестовина, A, Y на геймпаде)."
	if practice_active():
		return "Полигон: проверяйте команды в игре, микрофон включается F3."
	return "Клетки A1–P9 · F2 — текстовый приказ, если доступен."

func toggle_help() -> void:
	if in_menu or menu_dialog_open():
		return
	show_help = not show_help
	refresh()
	queue_redraw()

func toggle_orders() -> void:
	set_orders_view(not orders_tab)

# A single transition owns both the displayed arena and the sidebar.
# Closing either tab restores actual own-board mouse/keyboard interactions.
func set_orders_view(value: bool) -> void:
	if not opponent_available() or (value and (ended or phase == "last_directive")):
		return
	apply_duel_view(value,rival_map_view and value)

func toggle_rival_map() -> void:
	set_rival_view(not rival_map_view)

func set_rival_view(value: bool) -> void:
	if not opponent_available() or (value and (ended or phase == "last_directive")):
		return
	apply_duel_view(value,value)

func apply_duel_view(orders: bool, viewing_rival: bool) -> void:
	orders_tab = orders
	rival_map_view = viewing_rival and orders
	cancel_sale()
	clear_preview()
	update_board_visuals()
	update_rival_presentation(0.0)
	refresh()
	queue_redraw()

func update_rival_presentation(dt: float) -> void:
	rival_presentation.update_view(get("rival"),map_id,opponent_available() and orders_tab,
		rival_map_view,0.0 if paused or ended else dt*pace,animation_time,
		motion_effects_active(),scale.x)

func draw_rival_map() -> void:
	var opponent: Variant = get("rival")
	draw_rect(Rect2(0,0,1280,720),Color("182c30"))
	rival_presentation.draw_map(self,Rect2(0,0,1280,720),true)
	if not ended and not wave.active and wave.index < wave.limit and not enemy_wave_preview.new_codes(wave,wave.index+1).is_empty():
		# The alternate camera doesn't hide your next scheduled first introductions.
		var title := "ВАША ВОЛНА %d / %d · АРЕНА ИИ" % [wave.index+1,wave.limit]
		enemy_wave_preview.draw(self,wave,Rect2(12,9,1256,82),title,300.0)
		note(968,34,"Штаб ИИ %d/15 · %d кр." % [ceili(opponent.hp),opponent.money],17,PAPER,280)
		note(968,55,"F4 / Моя карта — вернуться",14,PAPER,280)
	else:
		DossierSkin.draw_panel(self,Rect2(12,9,1256,57),Color("172e37"),"card")
		note(28,33,"АРЕНА ИИ · "+MAPS.get(map_id,map_id).to_upper(),24,GOLD)
		note(28,54,"Обе стороны продолжают играть",15,PAPER)
		note(740,34,"Штаб %d/15   ·   %d кр." % [ceili(opponent.hp),opponent.money],20,PAPER,505)
		note(745,54,"F4 / Моя карта — вернуться к башням",15,PAPER,490)
	DossierSkin.draw_panel(self,Rect2(20,651,1238,40),Color("193337"),"tag")
	note(38,677,"Реальные позиции ИИ и отправленные отряды · "+str(opponent.snapshot().units.size())+" на маршруте",17,PAPER)
	ui.draw_side_panel(self)
	draw_status(null)

func tactical(action: String, arg: String) -> void:
	if in_menu:
		return
	# Name-bearing voice choices cannot be converted to a generic path
	# before we know which fictional game tower occupies this cell.
	if action.begins_with("branch_named:") or action == "upgrade_selected" or action.begins_with("support_selected:"):
		if paused or ended or phase == "last_directive":
			return
		var cell := selected if arg == "@selected" else resolve_slot(map_id,arg)
		if not active_target_slots.has(cell):
			message = "Выберите клетку с башней"
			queue_redraw()
			return
		if orders_tab or rival_map_view:
			apply_duel_view(false,false)
		selected = cell
		if action == "upgrade_selected":
			issue("upgrade","")
		elif action.begins_with("support_selected:"):
			issue("ability",action.trim_prefix("support_selected:"))
		else:
			choose_named_branch(cell,action.trim_prefix("branch_named:"))
		refresh()
		queue_redraw()
		return
	match action:
		"menu":
			open_menu()
		"restart":
			restart()
		"pause","resume":
			if paused == (action == "resume"):
				toggle_pause()
		"help","close_help":
			if action == "close_help" and not show_help and step >= 0:
				finish_tutorial()
			show_help = action == "help" and not menu_dialog_open()
		"speed":
			if wave.index < wave.limit and not ended and not local_duel.active:
				pace = (3-pace) if arg.is_empty() else (2 if arg == "2" else 1)
		"rival_map":
			set_rival_view(not rival_map_view if arg == "toggle" or arg.is_empty() else arg == "show")
		"orders_tab":
			set_orders_view(not orders_tab if arg == "toggle" or arg.is_empty() else arg == "show")
		"send":
			if duel and not paused and not ended and arg in TROOPS and has_method("send_unit"):
				if not orders_tab:
					apply_duel_view(true,false)
				call("send_unit",arg)
		"select","target","branch_power","branch_speed":
			arg = resolve_slot(map_id,arg)
			if paused or ended or not target_slots(map_id).has(arg):
				return
			if orders_tab or rival_map_view:
				apply_duel_view(false,false)
			selected = arg
			if action == "target":
				change_mode()
			elif action.begins_with("branch_") and has_method("choose_branch"):
				call("choose_branch",arg,action.trim_prefix("branch_"))

func clear_preview() -> void:
	if ghost:
		ghost.free()
	ghost = null
	ghost_slot = ""
	ghost_kind = ""

func preview(kind: String) -> void:
	clear_preview()
	if in_menu or voice_only() or paused or ended or orders_tab or wave.index >= wave.limit or towers.has(selected) or not build_slots(map_id).has(selected):
		return
	ghost = diorama.instance_for("towers/%s_0" % kind)
	if ghost:
		ghost_slot = selected
		ghost_kind = kind
		diorama.stage.add_child(ghost)
		ghost.position = diorama.project_ground(build_slots(map_id)[selected])

# Render each shop icon once in an isolated world, without creating a Battle tower.
func build_thumbnails() -> void:
	for kind: String in Tower.DATA:
		var model := diorama.instance_for("towers/%s_0" % kind)
		if not model:
			continue
		var view := SubViewport.new()
		view.size = Vector2i(96,96)
		view.own_world_3d = true
		view.transparent_bg = true
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(view)
		view.add_child(model)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 1.08
		view.add_child(camera)
		camera.position = Vector3(1,2,3)
		camera.look_at(Vector3(0,0.22,0))
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-54,-30,0)
		view.add_child(key)
		var b: Button = buttons[kind]
		b.icon = view.get_texture()
		b.add_theme_constant_override("icon_max_width",36)

func goal() -> String:
	return "клетку " + slot_label(lesson_slot())

func lesson_slot() -> String:
	return resolve_slot(map_id,"pier" if map_id == "port" else "bridge")

func update_lesson() -> void:
	if step < 0:
		return
	var tower: Tower = towers.get(lesson_slot())
	if ended or wave.index >= wave.limit or (tower and tower.profile.level > 0 and wave.index > 0):
		finish_tutorial()
	elif not tower:
		step = 0
	elif wave.index == 0:
		step = 1
	else:
		step = 2

func draw_guidance() -> void:
	if step < 0 or paused or ended or orders_tab or (entry and entry.visible):
		return
	var phrases := ["Пулемёт на "+goal(),"Начать волну","Усиль "+goal()]
	var point: Vector2 = active_target_slots[lesson_slot()]
	if step != 1:
		overlay.draw_set_transform_matrix(board_view_transform())
		overlay.draw_arc(point,44,0,TAU,48,GOLD,4)
		overlay.draw_set_transform(Vector2.ZERO)
	var b: Button = buttons[["mg_nest","start","upgrade"][step]]
	if b.visible and (step == 1 or selected == lesson_slot()):
		overlay.draw_rect(Rect2(b.position,b.size).grow(2),GOLD,false,3)
	if voice_transcript_visible():
		return
	overlay.draw_rect(Rect2(12,694,765,48),INK)
	var skip := "    ·    «Понятно» для пропуска" if with_voice else ""
	overlay.draw_string(ThemeDB.fallback_font,Vector2(32,726),"%d / 3    %s%s" % [step+1,phrases[step],skip],HORIZONTAL_ALIGNMENT_LEFT,735,20,GOLD)

func guide_text(y: int, caption: String, tint: Color) -> void:
	overlay.draw_string(ThemeDB.fallback_font,Vector2(190,y),caption,HORIZONTAL_ALIGNMENT_CENTER,900,21,tint)

func enemy_trace(origin: Vector2, target: Vector2) -> void:
	shots.append({"origin":origin,"target":target,"life":0.26})

func draw_traces() -> void:
	for shot: Dictionary in shots:
		var a: Vector2 = board_to_screen(shot.origin)
		var b: Vector2 = board_to_screen(shot.target)
		var progress := 1.0-float(shot.life)/0.26
		var red := Color("ff4937")
		if progress < 0.5:
			var tip := a.lerp(b,progress*2)
			overlay.draw_line(a,tip,Color("601e20"),6)
			overlay.draw_line(a,tip,red,3)
		else:
			overlay.draw_arc(b,37,0,TAU,48,Color(red,2-2*progress),5)
			if not orders_tab and Vector2(shot.target).distance_to(target_slots(map_id).get(selected,Vector2(-1,-1))) < 2:
				overlay.draw_rect(Rect2(1298,113,284,14),red,false,3)

func draw_status(t: Tower) -> void:
	if not buttons.retry.visible:
		var left := 148
		for id: String in ["heart","coin","wave"]:
			var values := {"heart":"%d / 15" % ceili(hp),"coin":str(money),"wave":"%d / %d" % [wave.index,wave.limit]}
			ui.draw_stat_plate(self,id,left)
			if icons.has(id):
				draw_texture_rect(icons[id],Rect2(left,-41,26,26),false)
			else:
				note(left,-21,{"heart":"♥","coin":"₽","wave":"№"}[id],19,GOLD)
			note(left+33,-20,values[id],20,PAPER)
			left += 145
	if duel and get("rival") != null:
		var opponent: Variant = get("rival")
		if orders_tab:
			note(1300,32,"Штаб ИИ · %d / 15" % ceili(opponent.hp),23,GOLD)
			if not rival_map_view:
				rival_presentation.draw_map(self,Rect2(1300,45,280,157.5))
			else:
				DossierSkin.draw_panel(self,Rect2(1300,45,280,147),Color("263e44"),"card")
				note(1310,76,"АРЕНА ОТКРЫТА",19,PAPER)
				note(1310,106,"%d кредитов у ИИ" % opponent.money,17,PAPER)
				note(1310,137,"%d отрядов · %d башен" % [opponent.snapshot().units.size(),opponent.snapshot().buildings.size()],15,PAPER)
				note(1310,174,"F4 — назад к своей карте",15,GOLD)
			note(1300,219,"ОТРЯДЫ · %d КР." % money,17,GOLD)
			var dispatch_index := 0
			for code: String in TROOPS:
				rival_presentation.draw_card(self,ui,buttons["send"+code],code,dispatch_index,money >= int(opponent.COST[code]))
				dispatch_index += 1
			note(1300,648,"Во время активной волны",14,PAPER)
			note(1300,681,message,14,PAPER,280)
			return
	note(1300,32,("P1 · " if coop.active or local_duel.active else "")+slot_label(selected),23,GOLD)
	var detail := "Свободная клетка" if build_slots(map_id).has(selected) else block_reason(map_id,selected) + " · цель"
	if ghost:
		detail = "%d кр. · радиус %d" % [Tower.DATA[ghost_kind][0],Tower.DATA[ghost_kind][3]]
	if t:
		detail = "%s · ур. %d" % [NAMES[t.kind],t.profile.level]
		if not t.branch.is_empty():
			detail += " · " + t.branch_name()
		note(1300,100,"РУИНА" if t.integrity == 0 else "ПРОЧНОСТЬ",16,GOLD)
		note(1460,100,"%d / %d" % [t.integrity,t.capacity()],18,PAPER,120)
		draw_rect(Rect2(1300,115,280,10),Color("142b25"))
		var shown_integrity := ui.integrity_fill if ui.integrity_key == selected else float(t.integrity)/t.capacity()
		draw_rect(Rect2(1300,115,280.0*clampf(shown_integrity,0,1),10),Color("9bcfc1").lerp(Color("e79783"),1.0-clampf(shown_integrity,0,1)))
		if t.kind == "radar_tower" and t.integrity > 0 and not pending_sale:
			note(1290,270,"Аура урона и обнаружение · %d" % t.radius,15,GOLD,300)
		if t.branch_choices_available():
			note(1290,318,"Выберите путь развития",16,GOLD,300)
			note(1290,634,"Уровень 3 откроет способность пути",15,GOLD,300)
		elif t.profile.level >= 2:
			note(1290,634,t.skill_data()[0]+" · "+("готов" if t.profile.level>=3 else "ур. 3"),15,GOLD,300)
	note(1300,60,detail,17,PAPER)
	note(1300,438,"ПОДДЕРЖКА",17,GOLD)
	note(1290,606,message,15,PAPER,300)

# Story victories and practice milestones are recorded only from the actual game state.
func campaign_bonus_progress(id: String) -> int:
	# The original objectives keep their original definitions. The letter
	# branch uses actual development levels, paths and functioning buildings.
	var paths := {}
	var achievements := {"developed":0,"working":0,"master":0,"paths":0}
	for t: Tower in towers.values():
		if t.integrity <= 0:
			continue
		achievements.working += 1
		achievements.developed += int(t.profile.level >= 2)
		achievements.master += int(t.profile.level >= 3)
		if not t.branch.is_empty():
			paths[t.branch] = true
	achievements.paths = paths.size()
	return campaign.bonus_value(id,hp,money,towers.size(),achievements)

func record_campaign_result() -> void:
	if active_mission.is_empty() or not ended or campaign_recorded:
		return
	campaign_recorded = true
	var won := phase == "victory" or outcome == "ДИРЕКТИВА ВЫПОЛНЕНА"
	var before: Dictionary = {}
	for data: Dictionary in campaign.available(SLOTS):
		before[data.id] = campaign.unlocked(data.id,SLOTS)
	var value := campaign_bonus_progress(active_mission)
	campaign.record_result(active_mission,won,value,SLOTS)
	var mission := campaign.mission(active_mission)
	campaign_result = "Миссия записана в архив" if won else "Миссия остаётся доступной"
	campaign_after = mission.get("after","") if won else "Мира: «Запись у нас. Передохнём и попробуем ещё раз». Прогресс уже пройденных миссий сохранён."
	campaign_unlocks = ""
	if won:
		campaign_report_visible = true
		var opened := PackedStringArray()
		for data: Dictionary in campaign.available(SLOTS):
			if campaign.unlocked(data.id,SLOTS) and not before.get(data.id,false):
				opened.append(data.title)
		if not opened.is_empty():
			campaign_unlocks = "Открыто: " + ", ".join(opened)
		if campaign.bonus_earned(active_mission):
			campaign_result += " · ★ дополнительная задача"
	if campaign.storage_error:
		campaign_result = "Не удалось записать прогресс"

func overlay_story_wrap(point: Vector2, width: float, text: String, size_px: int, color: Color) -> float:
	var line := ""
	for word: String in text.split(" ",false):
		var candidate := word if line.is_empty() else line+" "+word
		if not line.is_empty() and ThemeDB.fallback_font.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x > width:
			overlay.draw_string(ThemeDB.fallback_font,point,line,HORIZONTAL_ALIGNMENT_LEFT,width,size_px,color)
			point.y += size_px+7
			line = word
		else:
			line = candidate
	if not line.is_empty():
		overlay.draw_string(ThemeDB.fallback_font,point,line,HORIZONTAL_ALIGNMENT_LEFT,width,size_px,color)
		point.y += size_px+7
	return point.y

func draw_campaign_after_scene() -> void:
	var panel := Rect2(205,105,870,190)
	overlay.draw_rect(panel,Color("172e27f5"))
	overlay.draw_rect(panel,Color("d9b677"),false,2)
	var mission := campaign.mission(active_mission)
	overlay.draw_string(ThemeDB.fallback_font,Vector2(230,136),mission.title,HORIZONTAL_ALIGNMENT_LEFT,820,20,GOLD)
	var y := overlay_story_wrap(Vector2(230,167),820,campaign_after,18,PAPER)
	y = overlay_story_wrap(Vector2(230,y+9),820,campaign_result,16,GOLD)
	if not campaign_unlocks.is_empty():
		overlay_story_wrap(Vector2(230,y+5),820,campaign_unlocks,15,Color("a7dbdf"))

func practice_wave_cleared(_index: int) -> void:
	if not practice_active():
		return
	practice_flags["cleared"] = true
	# Keep practice flow user-controlled; the standard Start button still works.
	wave.preparation = 1000000.0
	update_practice()

func practice_wave_started(_index: int) -> void:
	if practice_active():
		practice_flags["started"] = true
		update_practice()

func practice_action_done(_command: Dictionary) -> void:
	if practice_active():
		update_practice()
		refresh()

func practice_refill() -> void:
	if not practice_mode.is_empty() and not in_menu and not ended and not paused:
		money = maxi(money,1500)
		message = "Учебный бюджет пополнен"
		refresh()

func update_practice() -> void:
	if practice_mode.is_empty() or ended:
		return
	for t: Tower in towers.values():
		practice_flags["placed"] = true
		if t.profile.level >= 1:
			practice_flags["upgraded"] = true
		if not String(t.get("branch")).is_empty():
			practice_flags["branch"] = true
	if wave.index > 0:
		practice_flags["started"] = true
	if practice_flags.size() >= PRACTICE_STEPS.size() and not practice_reward_shown:
		practice_reward_shown = true
		if not campaign.training_completed:
			campaign.complete_training()
		message = "Все учебные задачи выполнены"
		var radio := get_node_or_null("Radio")
		if radio and radio.has_method("announce_context"):
			radio.call("announce_context","training_done")

func practice_step_key() -> String:
	for key: String in PRACTICE_STEPS:
		if not practice_flags.has(key):
			return key
	return ""

func practice_target_slot() -> String:
	if not practice_active() or not SLOTS.has(map_id):
		return ""
	var key := practice_step_key()
	if key not in ["placed","upgraded","branch"]:
		return ""
	var ordered := [selected]
	for slot: String in active_build_slots:
		if slot != selected:
			ordered.append(slot)
	for slot: String in ordered:
		if not active_build_slots.has(slot):
			continue
		var t: Tower = towers.get(slot)
		if key == "placed" and not t:
			return slot
		if key == "upgraded" and t and t.integrity > 0 and t.profile.level == 0:
			return slot
		if key == "branch" and t and t.integrity > 0 and t.branch_choices_available():
			return slot
	for slot: String in ordered:
		var t: Tower = towers.get(slot)
		if t and t.integrity <= 0 and ((key == "upgraded" and t.profile.level == 0) or (key == "branch" and t.profile.level == 1)):
			return slot
	# If the player sold its first tower, recover via another placement.
	if key == "branch":
		for slot: String in ordered:
			var t: Tower = towers.get(slot)
			if t and t.profile.level == 0:
				return slot
	for slot: String in ordered:
		if not towers.has(slot) and active_build_slots.has(slot):
			return slot
	return selected

func practice_action_key() -> String:
	# A completed milestone stays done; help reconstruct prerequisites if
	# the player has since sold or lost the relevant tower.
	var key := practice_step_key()
	if key not in ["placed","upgraded","branch"]:
		return key
	var t: Tower = towers.get(practice_target_slot())
	if t and t.integrity <= 0:
		return "refill" if money < t.repair_price() else "repair"
	if not t:
		return "refill" if money < int(Tower.DATA["mg_nest"][0]) else "placed"
	if money < t.price():
		return "refill"
	if key == "branch" and t.profile.level == 0:
		return "upgraded"
	return key

func practice_focus_step() -> void:
	if not practice_active() or ended or paused:
		return
	var slot := practice_target_slot()
	if not slot.is_empty():
		selected = slot
		clear_preview()
	message = practice_step_hint()
	refresh()
	queue_redraw()

func practice_step_hint() -> String:
	if ended:
		return "Нажмите «Заново» и попробуйте ещё раз." if not practice_reward_shown else "Зачёт сохранён. Можно повторить полигон."
	if paused:
		return "Пауза · нажмите «Продолжить»."
	var slot := practice_target_slot()
	var place := slot_label(slot)
	var target := "клетку " + place
	match practice_action_key():
		"repair":
			return "Клик «%s» → «Восстановить» справа." % place
		"refill":
			return "Не хватает кредитов. Нажмите «Пополнить до 1500»."
		"placed":
			return "Клик «%s» → «Пулемёт» справа. Или: «Пулемёт на %s»." % [place,target]
		"upgraded":
			return "Клик «%s» → «Усилить» справа. Или: «Усиль %s»." % [place,target]
		"branch":
			return "Клик «%s» → выберите одну из двух веток справа." % place
		"started":
			return "Нажмите «Начать волну 1» вверху справа."
		"cleared":
			return "Дождитесь конца волны. Можно улучшаться и пополнять бюджет."
	return "✓ Все задания пройдены. Продолжайте в свободном режиме."

func draw_practice_guidance() -> void:
	if not practice_active() or practice_mode != "guided" or paused or ended:
		return
	var slot := practice_target_slot()
	if not slot.is_empty():
		var point: Vector2 = active_target_slots.get(slot,Vector2.ZERO)
		# The oblique presentation exposes this helper; the legacy map is a
		# one-to-one projection. Only the visual halo uses screen coordinates.
		if has_method("board_to_screen"):
			point = call("board_to_screen",point)
		overlay.draw_arc(point,44,0,TAU,48,Color("ffe5a0"),3.0,true)
		overlay.draw_line(point+Vector2(-9,-54),point+Vector2(0,-45),GOLD,3,true)
		overlay.draw_line(point+Vector2(0,-45),point+Vector2(9,-54),GOLD,3,true)
	if not slot.is_empty() and selected != slot:
		return
	var keys: Array[String] = []
	match practice_action_key():
		"repair": keys = ["repair"]
		"refill": keys = ["practice_refill"]
		"placed": keys = ["mg_nest"]
		"upgraded": keys = ["upgrade"]
		"branch": keys = ["power","speed_branch"]
		"started": keys = ["start"]
	for button_key: String in keys:
		var b: Button = buttons[button_key]
		if b.visible and not b.disabled:
			overlay.draw_rect(Rect2(b.position,b.size).grow(3),Color("ffe5a0"),false,3)

func draw_task_panel() -> void:
	if orders_tab:
		return
	var title := ""
	var detail := ""
	if not active_mission.is_empty():
		var data := campaign.mission(active_mission)
		var value := campaign_bonus_progress(active_mission)
		title = "ДИРЕКТИВА · " + data.title
		detail = data.task + "  [%d/%d]" % [mini(value,data.goal),data.goal]
		if not campaign_result.is_empty():
			detail = campaign_result
	elif coop.active:
		title = "P1 %s · P2 %s · общий бюджет %d кр." % ["ГОТОВ" if coop.ready[0] else "ОЖИДАНИЕ","ГОТОВ" if coop.ready[1] else "ОЖИДАНИЕ",money] if not wave.active else "СОВМЕСТНАЯ ОБОРОНА · общий бюджет %d кр." % money
		detail = "P2 · %s · %s" % [slot_label(coop.slot),coop.action_caption(self)]
		if coop_lan.mode == "phone" and not coop_lan.connected:
			title = coop_lan.host_status()
			detail = "Откройте адрес в браузере телефона · PIN с экрана · F6: новый PIN"
		if coop_lan.is_network_host() and not coop_lan.host_waiting():
			detail += "  |  "+coop_lan.host_status()
		if not coop.last_result.is_empty():
			detail += "  |  "+coop.last_result
		elif not coop_lan.is_network_host():
			detail += "  ·  J/L клетка · I/K действие · U выполнить · O готов"
		detail = fit_ui_text(detail,830,17)
	elif practice_active():
		var label := "ПОШАГОВЫЙ ПОЛИГОН" if practice_mode == "guided" else "СВОБОДНЫЙ ПОЛИГОН"
		title = "%s · %d / 5 · мышь и F2 доступны" % [label,practice_flags.size()]
		if voice_failed():
			title += " · микрофон необязателен"
		detail = practice_step_hint() if practice_mode == "guided" or ended or paused else "Выбирайте клетку, затем действие справа. Волны по кнопке."
		draw_practice_guidance()
	else:
		return
	var panel := Rect2(12,633,858,53)
	overlay.draw_rect(panel,Color("172e27ee"))
	overlay.draw_rect(panel,Color("d9b67799"),false,2)
	overlay.draw_string(ThemeDB.fallback_font,Vector2(27,654),title,HORIZONTAL_ALIGNMENT_LEFT,830,17,GOLD)
	overlay.draw_string(ThemeDB.fallback_font,Vector2(27,675),detail,HORIZONTAL_ALIGNMENT_LEFT,830,17,PAPER)
