# godot --headless --script res://tests/qa/ui_presentation.gd -- --primitives
extends SceneTree

const Game := preload("res://scripts/core/main.gd")
const UI := preload("res://scripts/core/ui_presentation.gd")
const SETTINGS := "user://ui.cfg"
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func move_mouse(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion,true)

func press(point: Vector2) -> void:
	move_mouse(point)
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)

func run() -> void:
	root.size = Vector2i(1600,800)
	var existed := FileAccess.file_exists(SETTINGS)
	var original := FileAccess.get_file_as_bytes(SETTINGS) if existed else PackedByteArray()
	if existed:
		DirAccess.remove_absolute(SETTINGS)
	var game: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	await process_frame
	game.ui.advance(0.0,game.buttons,true,game.menu_page)
	check(game.menu_page == "home" and not game.ui.reduced_motion,"default motion")
	for i: int in UI.HOME_KEYS.size():
		var key := "mhome_"+String(UI.HOME_KEYS[i])
		var b: Button = game.buttons[key]
		check(b.visible and b.size == UI.CARD_SIZE,label_card(i,"full native card"))
		check(b.position.is_equal_approx(UI.HOME_ORIGIN+Vector2(UI.CARD_STRIDE*i,0)),label_card(i,"aligned hitbox"))
		check(not b.text.is_empty() and b.focus_mode == Control.FOCUS_ALL,label_card(i,"accessible name"))
	var card: Button = game.buttons.mhome_campaign
	var card_rect := card.get_global_rect()
	# Upper image is part of the clickable card (not only the lower CTA).
	press(card_rect.position+Vector2(45,28))
	check(game.menu_page == "campaign","upper-card click opens page")
	game.ui.advance(0.0,game.buttons,true,game.menu_page)
	check(game.ui.transition == 0.0,"transition begins")
	game.ui.advance(0.05,game.buttons,true,game.menu_page)
	check(game.ui.transition > 0 and game.ui.transition < 1,"transition progresses")
	check(game.buttons.mnav_campaign.self_modulate.a == 1,"navigation remains readable")
	for i: int in 4:
		game.ui.advance(0.1,game.buttons,true,game.menu_page)
	check(game.ui.transition == 1,"transition completes")
	press(game.buttons.mnav_home.get_global_rect().get_center())
	check(game.menu_page == "home","return via nav")
	check(game.buttons.mhome_campaign.get_global_rect().is_equal_approx(card_rect),"card geometry preserved")
	var nav: Button = game.buttons.mnav_quick
	var hit := nav.get_global_rect()
	var base := nav.get_theme_stylebox("normal") as StyleBoxTexture
	check(base == nav.get_theme_stylebox("hover") and base == nav.get_theme_stylebox("pressed"),"same interpolated style across native states")
	var border := base.texture_margin_left
	check(base.texture != null and base.texture.resource_path.ends_with("button_normal.png"),"normal button uses original PNG")
	var disabled := nav.get_theme_stylebox("disabled") as StyleBoxTexture
	check(disabled.texture.resource_path.ends_with("button_disabled.png") and disabled.texture_margin_left == border,"disabled uses matched PNG slices")
	var focus := nav.get_theme_stylebox("focus") as StyleBoxTexture
	check(focus.texture.resource_path.ends_with("focus.png") and not focus.draw_center,"visible image focus ring")
	nav.grab_focus()
	game.ui.advance(0.06,game.buttons,true,game.menu_page)
	check(game.ui.hover_amount("mnav_quick") > 0 and game.ui.hover_amount("mnav_quick") < 1,"focus interpolation")
	game.ui.advance(0.1,game.buttons,true,game.menu_page)
	check(nav.get_global_rect().is_equal_approx(hit) and base.texture_margin_left == border,"hover never moves hitbox")
	check(base.texture.resource_path.ends_with("button_hover.png"),"hover material switches to original hover PNG")
	var toggled: Button = game.buttons.mnav_motion
	toggled.toggle_mode = true
	toggled.set_pressed_no_signal(true)
	game.ui.advance(0.1,game.buttons,true,game.menu_page)
	check((toggled.get_theme_stylebox("pressed") as StyleBoxTexture).texture.resource_path.ends_with("button_pressed.png"),"pressed material switches to original pressed PNG")
	toggled.set_pressed_no_signal(false)
	toggled.toggle_mode = false
	nav.release_focus()
	press(game.buttons.mnav_motion.get_global_rect().get_center())
	check(game.ui.reduced_motion,"motion toggle")
	var clock := game.ui.clock
	game.open_menu_page("quick")
	game.ui.advance(0.1,game.buttons,true,game.menu_page)
	check(game.ui.transition == 1 and game.ui.clock == clock,"reduced animation skips and freezes")
	check(game.buttons.river.self_modulate.a == 1,"reduced: full button opacity")
	var cfg := ConfigFile.new()
	check(cfg.load(SETTINGS) == OK and cfg.get_value("ui","reduced_motion",false),"preference written")
	game.choose_mode(false)
	game.ui.advance(0.01,game.buttons,false,game.menu_page)
	game.ui.update_stats(15,100,1,"bridge",1.0)
	game.ui.update_stats(14,150,2,"bridge",0.5)
	check(game.ui.stat_glow.is_empty() and game.ui.integrity_fill == 0.5,"reduced HUD updates directly")
	game.ui.set_reduced_motion(false)
	game.ui.update_stats(13,200,3,"bridge",0.2)
	check(float(game.ui.stat_glow.get("heart",0)) == 1.0 and float(game.ui.stat_glow.get("coin",0)) == 1.0,"HUD reacts to actual value changes")
	game.ui.advance(0.05,game.buttons,false,game.menu_page)
	check(float(game.ui.stat_glow["heart"]) < 1 and float(game.ui.stat_glow["heart"]) > 0,"HUD glow fades")
	check(game.ui.integrity_fill > 0.2 and game.ui.integrity_fill < 0.5,"health bar interpolation")
	game.queue_free()
	await process_frame
	var reopened: Game = load("res://scenes/main.tscn").instantiate()
	root.add_child(reopened)
	reopened.set_physics_process(false)
	check(reopened.ui.reduced_motion and reopened.buttons.mnav_motion.text.contains("выкл"),"motion preference restored")
	reopened.queue_free()
	await process_frame
	if existed:
		var file := FileAccess.open(SETTINGS,FileAccess.WRITE)
		if file:
			file.store_buffer(original)
			file.close()
		else:
			check(false,"restore original preferences")
	else:
		DirAccess.remove_absolute(SETTINGS)
	await create_timer(0.5).timeout
	print("UI presentation: ",checks," checks, ",failures," failures")
	quit(int(failures > 0))

func label_card(i: int, text: String) -> String:
	return "card %d: %s" % [i,text]
