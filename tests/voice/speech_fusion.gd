extends SceneTree
# Deterministic two-decoder transcript tests. Real PCM is covered separately
# by the acoustic replay utility; this is not a human microphone test.
const Fusion := preload("res://scripts/voice/speech_fusion.gd")
const Parser := preload("res://scripts/voice/parser.gd")
const Runtime := preload("res://scripts/voice/local_vosk.gd")
var parser := Parser.new()
var checks := 0
var failures := 0
var events: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func hyp(phrase: String, conf := 0.97) -> Dictionary:
	var words := []
	for word: String in phrase.split(" ",false):
		words.append({"word":word,"conf":conf})
	return {"text":phrase,"result":words}

func choose(raw: String, restricted: String, conf := 0.97) -> Dictionary:
	return Fusion.choose(hyp(raw),hyp(restricted,conf),parser,"river",false)

func run() -> void:
	var result := choose("клетка шест и дефис","клетка шесть дэ")
	check(result.corrected and parser.coordinate_id(result.text) == "d6","Reported D6 misrecognition resolved from both hypotheses")
	result = choose("клетка шесть","клетка дэ шесть")
	check(result.corrected and parser.coordinate_id(result.text) == "d6","Incomplete unrestricted letter recovered")
	result = choose("клетка писем","клетка пи семь")
	check(result.corrected and parser.coordinate_id(result.text) == "p7","Merged lexical word can recover non-spending cell selection")
	result = choose("клетка шесть детта","клетка шесть дельта")
	check(result.corrected and parser.coordinate_id(result.text) == "d6","High-confidence near-word explicit long spelling")
	result = choose("клетка шесть детта","клетка шесть дельта",0.7)
	check(not result.corrected,"Near long spelling requires strong confidence")
	result = choose("клетка четыре","клетка дима четыре")
	check(not result.corrected,"Long spelling word requires independent evidence")
	result = choose("клетка дэ шесть","клетка бэ шесть")
	check(result.text == "" and result.reason != "","Disagreeing complete coordinates require repetition")
	result = choose("клетка и три","клетка джей три")
	check(not result.corrected,"Confusable G/J letter without corroboration is rejected")
	result = choose("клетка пять","клетка дэ шесть")
	check(result.text == "" and result.reason != "","Independent conflicting row rejected")
	result = choose("клетка шесть","клетка дэ шесть",0.30)
	check(result.text == "" and result.reason != "","Low acoustic confidence rejected")
	result = choose("клетка шесть","клетка [unk] дэ шесть")
	check(not result.corrected,"Unknown marker never projected to cell")
	result = choose("не выбирай дэ шесть","выбери дэ шесть")
	check(not result.corrected and parser.parse_utterance(result.text,"river").is_empty(),"Negation cannot become command")
	result = choose("клетка дэ шесть или бэ два","клетка дэ шесть")
	check(not result.corrected and parser.parse_utterance(result.text,"river").is_empty(),"Alternative coordinates cannot become command")
	result = choose("сегодня хорошая погода","клетка дэ шесть")
	check(not result.corrected and parser.parse_utterance(result.text,"river").is_empty(),"Unrelated speech cannot become cell select")
	result = choose("поговорим про погоду","начать волну")
	check(not result.corrected,"Unrelated speech cannot start wave")
	result = choose("начать ванну","начать волну")
	check(result.corrected and parser.parse_utterance(result.text,"river").size() == 1,"Near complete low-risk command recovered")
	result = choose("покажи карту протиника","покажи карту противника")
	check(result.corrected,"Near complete game UI command recovered")
	result = choose("пулемёт надеть шесть","пулемёт на дэ шесть")
	var build := parser.parse_utterance(result.text,"river")
	check(result.corrected and build.size() == 1 and build[0].order.target == "d6","Object and row corroborate constrained build")
	result = choose("пулемёт надеть шесть","пулемёт на дэ шесть",0.80)
	check(not result.corrected,"Incomplete spending command requires stronger confidence")
	result = choose("поставь радар на а один потом усиль ее","клетка дэ шесть")
	check(not result.corrected and parser.parse_utterance(result.text,"river").size() == 2,"Valid chain preserved")
	result = choose("подтверждаю снос","подтверждаю снос")
	var parsed := parser.parse_utterance(result.text,"river")
	check(parsed.size() == 1 and parsed[0].kind == "maintenance","Exact maintenance preserved")
	result = choose("поставь зенитку на дэ шесть","поставь зенит ка на дэ шесть")
	parsed = parser.parse_utterance(result.text,"river")
	check(parsed.size() == 1 and parsed[0].order.tower_type == "aa_gun","Split model lexicon word retains game identity")
	for sample: Array in [["клетка Дима шесть","d6"],["клетка шесть Дима","d6"],["позиция осень",""],["клетка ноябрь девять","n9"],["клетка папа восемь","p8"],["клетка четыре отель","h4"]]:
		check(parser.coordinate_id(sample[0]) == sample[1],"Spelling alias "+str(sample))
	check(parser.coordinate_id("дима шесть") == "","Long spelling aliases require cell marker")
	check(FileAccess.get_sha256(Runtime.COMMAND_EXE) == Runtime.COMMAND_HASH,"Bundled command worker integrity")
	check(FileAccess.get_sha256(Runtime.COMMAND_GRAMMAR) == Runtime.GRAMMAR_HASH,"Bundled grammar integrity")
	var grammar: Variant = JSON.parse_string(FileAccess.get_file_as_string(Runtime.COMMAND_GRAMMAR))
	check(grammar is Array and grammar.size() > 2000 and "[unk]" in grammar,"Finite domain grammar, unknown branch")
	check("клетка шесть дэ" in grammar and "клетка дэ шесть" in grammar and "клетка дима шесть" in grammar,"Both coordinate orders and explicit long alias")

	var voice = preload("res://scripts/voice/voice.gd").new()
	root.add_child(voice)
	voice.tactical_requested.connect(func(a:String,b:String) -> void: events.append(a+":"+b))
	voice.transcript_changed.connect(func(t:String) -> void: events.append(t))
	voice._on_map_changed("river")
	voice._worker_hypotheses(hyp("клетка шест и дефис"),hyp("клетка шесть дэ"),voice._generation)
	check(events.size() == 2 and events[0].contains("→") and events[1] == "select:d6","Actual worker callback exposes correction and selects D6")
	events.clear()
	voice._worker_hypotheses(hyp("клетка дэ шесть"),hyp("клетка бэ шесть"),voice._generation)
	check(events.size() == 1 and voice.last_interpretation.contains("разные команды"),"Conflicting decoders show prompt without action")
	events.clear()
	voice._worker_hypotheses(hyp("клетка шесть"),hyp("клетка дэ шесть"),voice._generation-1)
	check(events.is_empty(),"Stale decoder callback cannot act")
	voice.queue_free()
	await process_frame
	print("Constrained voice checks: ",checks,", failures: ",failures)
	quit(int(failures > 0))
