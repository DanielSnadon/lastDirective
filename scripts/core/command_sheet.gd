extends Panel
## Non-modal, searchable voice command sheet in the logical 1600×800 game
## canvas. It captures only input inside its own rectangle or title drag.
signal closed
const DOCUMENT := "res://docs/VOICE_COMMANDS.md"
const PAPER := Color("e6eee3")
const GOLD := Color("ebca87")
const DIM := Color("a9c5be")
const AQUA := Color("8edbd2")
const SIZE := Vector2(510,550)
const DEFAULT_POSITION := Vector2(748,66)
# Reserve the top HUD strip so the ? button and pause controls stay
# clickable even after dragging the sheet to the screen edge.
const BOUNDS := Rect2(8,3,1584,734)
var search: LineEdit
var scroll: ScrollContainer
var body: VBoxContainer
var summary: Label
var context: Label
var handle: HBoxContainer
var close_button: Button
var sections: Array[Dictionary] = []
var filtered_count := 0
var dragging := false
var drag_offset := Vector2.ZERO
var loaded_document := false
var _ready_done := false

func panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("102b32f5")
	style.border_color = Color("bba477")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.shadow_color = Color("050e1488")
	style.shadow_size = 8
	style.shadow_offset = Vector2(2,4)
	return style

func button_style(base: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = base
	style.border_color = Color("789a91")
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style

func label(text: String, size_px: int, tint: Color) -> Label:
	var item := Label.new()
	item.text = text
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size",size_px)
	item.add_theme_color_override("font_color",tint)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return item

func _ready() -> void:
	name = "VoiceCommandSheet"
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	z_index = 9
	position = DEFAULT_POSITION
	size = SIZE
	clip_contents = true
	add_theme_stylebox_override("panel",panel_style())
	var margin := MarginContainer.new()
	for side: String in ["left","top","right","bottom"]:
		margin.add_theme_constant_override("margin_"+side,14 if side in ["left","right"] else 10)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",7)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)
	handle = HBoxContainer.new()
	handle.name = "CommandSheetDragHandle"
	handle.mouse_filter = Control.MOUSE_FILTER_STOP
	handle.mouse_default_cursor_shape = Control.CURSOR_MOVE
	handle.custom_minimum_size.y = 35
	handle.gui_input.connect(_handle_input)
	column.add_child(handle)
	var title := label("⋮⋮  ГОЛОСОВЫЕ КОМАНДЫ",21,GOLD)
	handle.add_child(title)
	close_button = Button.new()
	close_button.name = "CommandSheetClose"
	close_button.text = "×"
	close_button.tooltip_text = "Закрыть справочник · Esc / F1"
	close_button.custom_minimum_size = Vector2(38,34)
	close_button.add_theme_font_size_override("font_size",23)
	for state: String in ["normal","hover","pressed","focus"]:
		close_button.add_theme_stylebox_override(state,button_style(Color("26454a") if state=="normal" else Color("556c5a")))
	close_button.add_theme_color_override("font_color",PAPER)
	close_button.pressed.connect(func()->void: closed.emit())
	handle.add_child(close_button)
	context = label("Перетащите заголовок, чтобы освободить карту. Справочник не ставит бой на паузу.",14,DIM)
	column.add_child(context)
	search = LineEdit.new()
	search.name = "CommandSheetSearch"
	search.placeholder_text = "Поиск · клетка, улучшение, карта…"
	search.clear_button_enabled = true
	search.custom_minimum_size.y = 36
	search.add_theme_font_size_override("font_size",17)
	search.add_theme_stylebox_override("normal",button_style(Color("183d43")))
	search.add_theme_stylebox_override("focus",button_style(Color("27545a")))
	search.text_changed.connect(_filter)
	column.add_child(search)
	summary = label("",13,AQUA)
	column.add_child(summary)
	scroll = ScrollContainer.new()
	scroll.name = "CommandSheetScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.mouse_force_pass_scroll_events = false
	column.add_child(scroll)
	body = VBoxContainer.new()
	body.name = "CommandSheetRows"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",7)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(body)
	load_document()
	_filter("")
	_ready_done = true
	call_deferred("_fit_rect")
	hide()

func load_document() -> void:
	# The Markdown is the single source maintained alongside the parser.
	# Running a source checkout always reads it; a build without non-resource
	# Markdown should include docs/*.md in its export filter.
	loaded_document = FileAccess.file_exists(DOCUMENT)
	var raw := FileAccess.get_file_as_string(DOCUMENT) if loaded_document else """# Краткая помощь
- Полный справочник: docs/VOICE_COMMANDS.md. В этой сборке документ не включён.
## Управление
- F2 — текстовый приказ; F3 — микрофон в поддерживаемом режиме.
- «Начать волну», «Пауза», «Продолжить», «Вернуться в меню».
## Координаты
- Назовите клетку от A1 до P9.
"""
	sections = parse_markdown(raw)
	_rebuild_document()

static func plain(value: String) -> String:
	return value.replace("**","").replace("__","").replace("`","").replace("\\|","|").strip_edges()

static func normalized(value: String) -> String:
	return value.to_lower().replace("ё","е").strip_edges()

static func parse_markdown(raw: String) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var section := {"heading":"Краткая помощь","rows":[]}
	for source: String in raw.split("\n"):
		var row := source.strip_edges()
		if row.is_empty() or row.begins_with("<!--") or row.begins_with("```"):
			continue
		if row.begins_with("#"):
			if not section.rows.is_empty():
				groups.append(section)
			while row.begins_with("#"):
				row = row.substr(1)
			section={"heading":plain(row),"rows":[]}
			continue
		if row.begins_with("- ") or row.begins_with("* "):
			row="•  "+row.substr(2)
		elif row.begins_with("> "):
			row=row.substr(2)
		section.rows.append(plain(row))
	if not section.rows.is_empty():
		groups.append(section)
	return groups

func _rebuild_document() -> void:
	if not body:
		return
	for node: Node in body.get_children():
		body.remove_child(node)
		node.queue_free()
	for section: Dictionary in sections:
		var frame := VBoxContainer.new()
		frame.mouse_filter = Control.MOUSE_FILTER_PASS
		frame.add_theme_constant_override("separation",5)
		body.add_child(frame)
		frame.set_meta("heading",normalized(section.heading))
		var title := label(section.heading,19,GOLD)
		frame.add_child(title)
		for text: String in section.rows:
			var item := label(text,17,PAPER)
			item.set_meta("search_text",normalized(text))
			frame.add_child(item)
		var separator := HSeparator.new()
		separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(separator)

func _filter(query: String) -> void:
	if not body or not summary:
		return
	query=normalized(query)
	filtered_count=0
	var total := 0
	for section: VBoxContainer in body.get_children():
		var heading: String=section.get_meta("heading","")
		var title_match := query.is_empty() or heading.contains(query)
		var hits := 0
		for row: Node in section.get_children():
			if not row.has_meta("search_text"):
				continue
			total+=1
			row.visible=title_match or str(row.get_meta("search_text")).contains(query)
			if row.visible:
				hits+=1
		section.visible=hits>0
		filtered_count+=hits
	summary.text = "Найдено: %d / %d · прокрутите список" % [filtered_count,total] if not query.is_empty() else "%d разделов · %d подсказок · Esc / F1 — закрыть" % [sections.size(),total]
	if filtered_count==0:
		summary.text="Ничего не найдено. Попробуйте другое слово или координату."
	scroll.set_deferred("scroll_vertical",0)

func exhibit(active: bool, mode_hint := "") -> void:
	if not _ready_done:
		return
	if active:
		context.text="Перетащите заголовок · бой не приостанавливается." + ("\n"+mode_hint if not mode_hint.is_empty() else "")
		show()
		move_to_front()
		_fit_rect()
		call_deferred("_fit_rect")
	else:
		dragging=false
		if search and search.has_focus():
			search.release_focus()
		hide()

func owns_keyboard() -> bool:
	return visible and is_instance_valid(search) and search.has_focus()

func _fit_rect() -> void:
	# Autowrapped labels briefly report a tall minimum before Container
	# layout knows their width. Restore the fixed sheet after that layout.
	size=SIZE
	clamp_to_canvas()

func clamp_to_canvas() -> void:
	position=position.clamp(BOUNDS.position,BOUNDS.end-size.max(Vector2.ONE))

func _logical(viewport_point: Vector2) -> Vector2:
	var host: CanvasItem=get_parent() as CanvasItem
	return host.get_global_transform_with_canvas().affine_inverse()*viewport_point

func _handle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		var viewport_point: Vector2 = handle.get_global_transform_with_canvas()*event.position
		drag_offset=_logical(viewport_point)-position
		dragging=true
		accept_event()

func _input(event: InputEvent) -> void:
	if not visible or not dragging:
		return
	if event is InputEventMouseMotion:
		position=_logical(event.position)-drag_offset
		clamp_to_canvas()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		dragging=false
		get_viewport().set_input_as_handled()
