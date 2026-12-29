extends Node2D
## Presentation only: an incoming transmission follows the actual Radio player.
## Its fixed, noninteractive rail never claims the map's click/hit-test input.
const CARD := Rect2(878,634,388,60)
const PORTRAIT := Rect2(882,634,60,60)
const SMALL_PORTRAIT := Rect2(882,634,60,60)
const GOLD := Color("e9be78")
const AQUA := Color("a6ddd0")
const LIGHT := Color("f0ead8")
const MUTED := Color("a0b7ad")
const FRAME_TEXTURE := preload("res://assets/ui/radio/frame.png")
const PORTRAIT_TEXTURES := {
	"commander": preload("res://assets/ui/radio/commander.png"),
	"operator": preload("res://assets/ui/radio/operator.png"),
	"instructor": preload("res://assets/ui/radio/instructor.png")
}

var controller: Node
var radio: Node
var _speech: Dictionary = {}
var _clip_key := ""
var _entrance := 0.0
var _small_portrait := true
var _caption_lines: PackedStringArray = []
var _caption_size := 14

func _ready() -> void:
	# Keeps the native Control buttons (z-index 5) above the panel.
	z_index = 4
	hide()

func bind_source(source: Node, game: Node) -> void:
	if is_instance_valid(radio) and radio.has_signal("speech_changed") and radio.is_connected("speech_changed",_on_speech_changed):
		radio.disconnect("speech_changed",_on_speech_changed)
	radio = source
	controller = game
	_clear()
	if is_instance_valid(radio) and radio.has_signal("speech_changed"):
		radio.connect("speech_changed",_on_speech_changed)
	sync_from_radio(0.0)

func _on_speech_changed(info: Dictionary) -> void:
	# Replacement clips may repeat a path. A new transmission still receives
	# its own brief entrance, and cancellation never leaves an old face visible.
	_accept(info,true)
	_update_visibility()
	if visible:
		queue_redraw()

func _clear() -> void:
	_speech.clear()
	_clip_key = ""
	_caption_lines.clear()
	_entrance = 0.0
	hide()

func _accept(info: Dictionary, fresh := false) -> void:
	if info.is_empty() or not PORTRAIT_TEXTURES.has(str(info.get("speaker_id",""))) or str(info.get("text","")).strip_edges().is_empty():
		_clear()
		return
	var candidate := str(info.get("path",""))+"|"+str(info.get("speaker_id",""))+"|"+str(info.get("text",""))
	if candidate != _clip_key or fresh:
		_entrance = 0.0
		_clip_key = candidate
		_speech = info.duplicate()
		_prepare_caption()
	else:
		_speech = info.duplicate()

func _reduced() -> bool:
	if not is_instance_valid(controller):
		return true
	var ui: Variant = controller.get("ui")
	return ui != null and "reduced_motion" in ui and bool(ui.reduced_motion)

func _blocked() -> bool:
	if not is_instance_valid(controller):
		return true
	if bool(controller.get("in_menu")) or bool(controller.get("paused")) or bool(controller.get("show_help")):
		return true
	if controller.has_method("menu_dialog_open") and bool(controller.call("menu_dialog_open")):
		return true
	# Standalone tests and older scenes that lack the consolidated predicate.
	for child: Node in controller.get_children():
		if child is Window and child.visible:
			return true
	# Match opening speech is already active. Don't delay the actual portrait
	# behind a decorative menu fade; modal windows still take precedence.
	var path := str(_speech.get("path",""))
	if path.contains("/announcer/map_") or path.ends_with("context_progress_4.ogg"):
		return false
	var ui: Variant = controller.get("ui")
	return ui != null and "transition" in ui and not _reduced() and float(ui.transition) < 0.42

func _update_visibility() -> void:
	var should_show := not _speech.is_empty() and not _blocked()
	var smaller := true
	# Keep the entire portrait within the footer rail on every map.
	# Projected site labels can reach y630, so never extend a portrait above it.
	if smaller != _small_portrait:
		_small_portrait = smaller
		if not _speech.is_empty():
			_prepare_caption()
	visible = should_show

func sync_from_radio(delta: float) -> void:
	if not is_instance_valid(radio) or not radio.has_method("get_speech_state"):
		_clear()
		return
	var newest: Variant = radio.call("get_speech_state")
	if not newest is Dictionary:
		_clear()
		return
	_accept(newest)
	_update_visibility()
	if visible:
		_entrance = 1.0 if _reduced() else move_toward(_entrance,1.0,clampf(delta,0.0,0.1)/0.12)
		queue_redraw()

func _process(delta: float) -> void:
	sync_from_radio(delta)

func get_display_state() -> Dictionary:
	return _speech.duplicate() if visible else {}

func visual_rects() -> Array[Rect2]:
	return [CARD,SMALL_PORTRAIT if _small_portrait else PORTRAIT] if visible else []

func caption_lines() -> PackedStringArray:
	return _caption_lines.duplicate()

func _caption_width() -> float:
	return 305.0 if _small_portrait else 282.0

func _line_width(value: String, size_px: int) -> float:
	return ThemeDB.fallback_font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x

func _wrap(value: String, size_px: int) -> PackedStringArray:
	var lines := PackedStringArray()
	var line := ""
	for word: String in value.replace("\n"," ").replace("\r"," ").split(" ",false):
		var candidate := word if line.is_empty() else line+" "+word
		if not line.is_empty() and _line_width(candidate,size_px) > _caption_width():
			lines.append(line)
			line = word
		else:
			line = candidate
		# Rare mod-added long tokens must not draw beyond the caption.
		while not line.is_empty() and _line_width(line,size_px) > _caption_width():
			var split := line.length()-1
			while split > 1 and _line_width(line.left(split),size_px) > _caption_width():
				split -= 1
			lines.append(line.left(split))
			line = line.substr(split)
	if not line.is_empty():
		lines.append(line)
	return lines

func _prepare_caption() -> void:
	var text := str(_speech.get("text","")).strip_edges()
	for size_px: int in [15,14,13]:
		_caption_size = size_px
		_caption_lines = _wrap(text,size_px)
		if _caption_lines.size() <= 3:
			return
	# All shipped transmissions fit within three lines; maintain a safe
	# boundary for unexpectedly long modded captions rather than overflowing.
	_caption_lines = _caption_lines.slice(0,3)
	var line := _caption_lines[2]
	while not line.is_empty() and _line_width(line+"…",_caption_size) > _caption_width():
		line = line.left(line.length()-1)
	_caption_lines[2] = line+"…"

func _opacity() -> float:
	return 1.0 if _reduced() else 0.64+0.36*clampf(_entrance,0.0,1.0)

func _color(color: Color, strength := 1.0) -> Color:
	return Color(color,color.a*strength*_opacity())

func _draw() -> void:
	if _speech.is_empty():
		return
	var portrait_rect := SMALL_PORTRAIT if _small_portrait else PORTRAIT
	var accent := AQUA
	match str(_speech.speaker_id):
		"commander": accent = GOLD
		"instructor": accent = Color("d5bd8d")
	var shadow := CARD.grow(2)
	draw_rect(shadow,_color(Color("102023dd")))
	draw_texture_rect(FRAME_TEXTURE,CARD,false,_color(Color.WHITE))
	draw_rect(CARD,_color(accent,0.65),false,1.5)
	draw_line(CARD.position+Vector2(1,1),CARD.position+Vector2(CARD.size.x-1,1),_color(accent,0.9),2.0,true)
	draw_rect(portrait_rect.grow(2),_color(Color("14252bff")))
	draw_texture_rect(PORTRAIT_TEXTURES[str(_speech.speaker_id)],portrait_rect,false,_color(Color.WHITE))
	# Deliberate scan-line/receiver bezel, not an actual microphone waveform.
	for y: int in range(int(portrait_rect.position.y)+4,int(portrait_rect.end.y)-2,4):
		draw_line(Vector2(portrait_rect.position.x+2,y),Vector2(portrait_rect.end.x-2,y),_color(Color("0b2327"),0.12))
	draw_rect(portrait_rect,_color(accent,0.9),false,1.5)
	var tx := portrait_rect.position+Vector2(8,10)
	draw_circle(tx,3.0,_color(accent),true,-1.0,true)
	var text_x := portrait_rect.end.x+7
	var header_color := _color(accent)
	draw_string(ThemeDB.fallback_font,Vector2(text_x,647),str(_speech.get("speaker","Связь")).to_upper(),HORIZONTAL_ALIGNMENT_LEFT,170,14,header_color)
	# A compact indicator animated from real playback time, stylized only.
	var position_seconds := clampf(float(_speech.get("position",0.0)),0,3600)
	var duration := maxf(0.001,float(_speech.get("seconds",0.001)))
	var progress := clampf(position_seconds/duration,0,1)
	var pulse := 0.0 if _reduced() else position_seconds*12.0
	for i: int in range(5):
		var h := 4.0+float(i)*1.6
		if not _reduced():
			h *= 0.72+0.28*(0.5+0.5*sin(pulse+i*1.9))
		draw_rect(Rect2(1197+i*5,646-h,3,h),_color(accent,0.75))
	draw_string(ThemeDB.fallback_font,Vector2(1224,647),"ЭФИР",HORIZONTAL_ALIGNMENT_LEFT,42,11,_color(MUTED))
	for i: int in _caption_lines.size():
		var y := 660.0+i*14.0
		draw_string(ThemeDB.fallback_font,Vector2(text_x,y),_caption_lines[i],HORIZONTAL_ALIGNMENT_LEFT,int(_caption_width()),_caption_size,_color(LIGHT))
	# Track follows actual AudioStreamPlayer position and vanishes on stop.
	draw_rect(Rect2(text_x,CARD.end.y-2,maxf(0,CARD.end.x-text_x-2),1),_color(MUTED,0.22))
	draw_rect(Rect2(text_x,CARD.end.y-2,maxf(0,CARD.end.x-text_x-2)*progress,1),_color(accent))
