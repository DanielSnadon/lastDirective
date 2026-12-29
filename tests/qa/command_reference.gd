# Cross-check the in-game/user Markdown reference against the actual game catalog.
extends SceneTree

const Battle := preload("res://scripts/core/battle.gd")
const Tower := preload("res://scripts/core/tower.gd")
const Coordinates := preload("res://scripts/voice/coordinates.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func normalize(value: String) -> String:
	return value.to_lower().replace("ё","е")

func run() -> void:
	var path := "res://docs/VOICE_COMMANDS.md"
	check(FileAccess.file_exists(path),"Markdown command reference exists")
	var doc := normalize(FileAccess.get_file_as_string(path))
	for tower: String in Tower.PATHS:
		check(doc.contains(normalize(Battle.NAMES[tower])),"User reference contains tower "+tower)
		for branch: String in Tower.PATHS[tower]:
			var names: Array = Tower.PATHS[tower][branch]
			check(doc.contains(normalize(names[0])),"User reference contains branch "+str(names[0]))
			check(doc.contains(normalize(names[2])),"User reference contains skill "+str(names[2]))
	for id: String in Battle.ABILITIES:
		check(doc.contains(normalize(Battle.NAMES[id])),"User reference contains support "+id)
	for phrase: String in ["a1","p9","улучши","ветк","выбери","навык","волна","пауза","справк","t-one","vosk"]:
		check(doc.contains(phrase),"Reference contains "+phrase)
	check(Coordinates.is_id("a1") and Coordinates.is_id("p9"),"reference coordinate bounds are actual")
	print("Command reference checks: ",checks,", failures: ",failures)
	quit(int(failures > 0))
