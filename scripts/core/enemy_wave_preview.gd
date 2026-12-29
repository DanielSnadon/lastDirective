extends RefCounted
## A compact briefing based only on the real upcoming WaveManager schedule.
## Portraits are generated from the same GLB meshes as the live game figures.
const WaveManager := preload("wave_manager.gd")
const GOLD := Color("ffd481")
const PAPER := Color("e6d9b4")
const DIM := Color("b1c6be")
var portraits: Dictionary = {}

func new_codes(wave: Variant, upcoming: int) -> Array[String]:
	var result: Array[String] = []
	if not wave or upcoming < 1 or upcoming > wave.limit:
		return result
	var previous := {}
	for index: int in range(1,upcoming):
		for code: String in wave.preview_codes(index):
			previous[code] = true
	for code: String in wave.preview_codes(upcoming):
		if code not in previous and WaveManager.NAMES.has(code):
			result.append(code)
	return result

func portrait(code: String) -> Texture2D:
	if not WaveManager.NAMES.has(code):
		return null
	if not portraits.has(code):
		var path := "res://assets/ui/dispatch/%s.png" % code.to_lower()
		portraits[code] = load(path) if ResourceLoader.exists(path) else null
	return portraits[code]

func panel_rect(area: Rect2, codes: Array[String]) -> Rect2:
	return Rect2(area.position,Vector2(area.size.x,minf(area.size.y,62.0 if codes.is_empty() else 82.0)))

func card_rects(codes: Array[String], area: Rect2, reserved_right := 0.0) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if codes.is_empty():
		return result
	var panel := panel_rect(area,codes)
	var gap := 5.0
	var available := maxf(0.0,panel.size.x-reserved_right-18.0)
	# Give the title and full formation summary room even on a split board.
	var budget := maxf(available*.44,available-240.0)
	var width := minf(136.0,(budget-gap*float(codes.size()-1))/float(codes.size()))
	var end := panel.end.x-reserved_right-6.0
	var start := end-width*codes.size()-gap*(codes.size()-1)
	for index: int in codes.size():
		result.append(Rect2(start+index*(width+gap),panel.position.y+6.0,width,panel.size.y-12.0))
	return result

func fit_text(text: String, width: float, size_px: int) -> String:
	var font := ThemeDB.fallback_font
	if font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x <= width:
		return text
	var shortened := text
	while shortened.length() > 0 and font.get_string_size(shortened+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x > width:
		shortened = shortened.left(-1)
	return shortened+"…"

func wrap_groups(groups: PackedStringArray, width: float, size_px: int) -> Array[String]:
	var result: Array[String] = []
	var line := ""
	var font := ThemeDB.fallback_font
	for group: String in groups:
		var candidate := group if line.is_empty() else line+" · "+group
		if not line.is_empty() and font.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x > width:
			result.append(line)
			line = group
		else:
			line = candidate
	if not line.is_empty():
		result.append(line)
	return result

func name_lines(name: String, width: float, font_size: int) -> Array[String]:
	var font := ThemeDB.fallback_font
	if font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x <= width:
		return [name]
	var words := name.split(" ",false)
	if words.size()==2:
		return [fit_text(words[0],width,font_size),fit_text(words[1],width,font_size)]
	return [fit_text(name,width,font_size)]

func draw_card(c: CanvasItem, code: String, count: int, rect: Rect2) -> void:
	var boss := code in ["X","Y","Z","Q"]
	var border := Color("ffbb83") if boss else Color("78d3c7")
	c.draw_rect(rect,Color("263e41f5"))
	c.draw_rect(rect,border,false,1.3)
	var icon_size := minf(rect.size.y-9.0,rect.size.x*.43)
	var image := portrait(code)
	if image:
		c.draw_texture_rect(image,Rect2(rect.position+Vector2(3.0,(rect.size.y-icon_size)*.5),Vector2.ONE*icon_size),false)
	var font := ThemeDB.fallback_font
	var label_x := rect.position.x+icon_size+6.0
	var label_width := rect.end.x-label_x-3.0
	c.draw_string(font,Vector2(label_x,rect.position.y+14.0),"БОСС" if boss else "НОВЫЙ",HORIZONTAL_ALIGNMENT_LEFT,label_width,10,border)
	var name := String(WaveManager.NAMES[code])
	var name_size := 13 if rect.size.x>=118.0 else 11
	var names := name_lines(name,label_width,name_size)
	for i: int in names.size():
		c.draw_string(font,Vector2(label_x,rect.position.y+31.0+i*13.0),names[i],HORIZONTAL_ALIGNMENT_LEFT,label_width,name_size,PAPER)
	c.draw_string(font,Vector2(label_x,rect.end.y-7.0),"× %d" % count,HORIZONTAL_ALIGNMENT_LEFT,label_width,12,GOLD)

# Draw only before the wave. The caller passes board-local space so this works
# both on the normal board and compact independent split-duel presentations.
func draw(c: CanvasItem, wave: Variant, area: Rect2, title: String, reserved_right := 0.0) -> void:
	if not wave or wave.active or wave.index>=wave.limit:
		return
	var upcoming: int = wave.index+1
	var codes := new_codes(wave,upcoming)
	var counts: Dictionary = wave.preview_codes(upcoming)
	var panel := panel_rect(area,codes)
	var cards := card_rects(codes,area,reserved_right)
	c.draw_rect(panel,Color("102923ed"))
	c.draw_rect(panel,Color("6eaaa349"),false,1.0)
	var font := ThemeDB.fallback_font
	var left := panel.position.x+12.0
	var summary_width := (cards[0].position.x-10.0 if not cards.is_empty() else panel.end.x-12.0)-left
	var title_width := summary_width if not cards.is_empty() else summary_width-reserved_right
	var title_size := 19 if panel.size.x>=850.0 else 15
	c.draw_string(font,Vector2(left,panel.position.y+23.0),fit_text(title,title_width,title_size),HORIZONTAL_ALIGNMENT_LEFT,title_width,title_size,GOLD)
	var groups := PackedStringArray()
	for code: String in counts:
		groups.append("%s × %d" % [WaveManager.NAMES[code],counts[code]])
	var summary_size := 16 if panel.size.x>=850.0 else 13
	var lines := wrap_groups(groups,summary_width,summary_size)
	var capacity := 3 if panel.size.y>=78.0 else 2
	while lines.size()>capacity and summary_size>11:
		summary_size-=1
		lines=wrap_groups(groups,summary_width,summary_size)
	for index: int in range(mini(lines.size(),capacity)):
		var text := lines[index]
		if index==capacity-1 and lines.size()>capacity:
			text+=" · …"
		c.draw_string(font,Vector2(left,panel.position.y+43.0+index*15.0),fit_text(text,summary_width,summary_size),HORIZONTAL_ALIGNMENT_LEFT,summary_width,summary_size,DIM)
	for index: int in cards.size():
		draw_card(c,codes[index],counts[codes[index]],cards[index])
