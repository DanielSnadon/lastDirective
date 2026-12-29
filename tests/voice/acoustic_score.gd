extends SceneTree
# Read saved dual-worker PCM results from the synthetic replay, score actual
# parser semantics (not word error rate). No model or microphone required here.
const Parser := preload("res://scripts/voice/parser.gd")
const Fusion := preload("res://scripts/voice/speech_fusion.gd")
func _initialize() -> void:
	call_deferred("run")
func signature(items: Array) -> Array:
	return Fusion._signature(items)
func run() -> void:
	var p := Parser.new()
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not FileAccess.file_exists(args[0]):
		quit(2)
		return
	var corpus: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var scores := {"free":{"correct":0,"wrong":0,"abstain":0,"false":0,"negative":0},"restricted":{"correct":0,"wrong":0,"abstain":0,"false":0,"negative":0},"fusion":{"correct":0,"wrong":0,"abstain":0,"false":0,"negative":0}}
	for sample: Dictionary in corpus:
		var expected := signature(p.parse_utterance(sample.phrase,"river",false))
		var outputs := {"free":[],"restricted":[],"fusion":[]}
		for endpoint: Dictionary in sample.endpoints:
			outputs.free += signature(p.parse_utterance(endpoint.free.get("text",""),"river",false))
			outputs.restricted += signature(p.parse_utterance(endpoint.grammar.get("text",""),"river",false))
			var result := Fusion.choose(endpoint.free,endpoint.grammar,p,"river",false)
			outputs.fusion += signature(p.parse_utterance(result.text,"river",false))
		var row := {"phrase":sample.phrase,"file":sample.file,"expected":expected,"outcomes":{}}
		for name: String in outputs:
			var outcome := "negative" if outputs[name].is_empty() else "false"
			if not expected.is_empty():
				outcome = "correct" if outputs[name] == expected else "abstain" if outputs[name].is_empty() else "wrong"
			scores[name][outcome] += 1
			row.outcomes[name] = outcome
		print(JSON.stringify(row))
	print(JSON.stringify({"scores":scores,"clips":corpus.size()}))
	quit(0)
