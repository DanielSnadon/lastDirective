extends RefCounted
## Combine the domain-restricted and unrestricted acoustic results from one
## PCM utterance. The limited vocabulary boosts expected words but is not
## permission to interpret arbitrary conversation as a game command.
const Parser := preload("parser.gd")
const FreeSpeech := preload("free_speech.gd")
const Coordinates := preload("coordinates.gd")
const MIN_CONFIDENCE := 0.55
const MEAN_CONFIDENCE := 0.76
const SHORT_MIN := 0.82
const STRICT_MEAN := 0.90
# A clipped spoken number is evidence only when the grammar separately
# recognized a whole coordinate. It is not a typed coordinate alias.
const CLIPPED_ROWS := {"шест":"6","сем":"7","восем":"8","девят":"9","пят":"5"}
const CLIPPED_COLUMNS := {"дефис":"d"}

static func _text(hypothesis: Dictionary) -> String:
	return str(hypothesis.get("text","")).strip_edges()


static func _score(hypothesis: Dictionary) -> Vector2:
	# Return minimum and mean confidence across every aligned word.
	var words: Variant = hypothesis.get("result",[])
	if not words is Array or words.is_empty() or words.size() > 72:
		return Vector2.ZERO
	var low := 1.0
	var total := 0.0
	for word: Variant in words:
		if not word is Dictionary or not word.get("conf",-1) is float:
			# Some JSON implementations decode integral values as ints.
			if not word is Dictionary or not word.get("conf",-1) is int:
				return Vector2.ZERO
		var conf := float(word.conf)
		if not is_finite(conf) or conf < 0.0 or conf > 1.0:
			return Vector2.ZERO
		low = minf(low, conf)
		total += conf
	return Vector2(low,total/words.size())


static func _signature(items: Array) -> Array:
	var result := []
	for item: Dictionary in items:
		if item.kind == "order":
			var order: Dictionary = item.order
			result.append([order.action,order.target,order.tower_type,order.ability_name])
		else:
			result.append([item.kind,item.get("action",""),item.get("arg","")])
	return result


static func _rejected(text: String, reason: String) -> Dictionary:
	return {"text":"","heard":text,"corrected":false,"reason":reason}


static func _accepted(text: String, heard: String, corrected: bool = false) -> Dictionary:
	return {"text":text,"heard":heard,"corrected":corrected,"reason":""}


static func _negative(phrase: String, parser: RefCounted) -> bool:
	for word: String in phrase.split(" ",false):
		if word in FreeSpeech.NEGATIVE or word in FreeSpeech.EXCLUSIVE:
			return true
	return FreeSpeech.new(parser).has_negated_anchor(phrase)


static func _contains_phrase(words: String, phrase: String) -> bool:
	return (" "+words+" ").contains(" "+phrase+" ")


static func _anchor(raw: String, restricted: String, parsed: Dictionary, parser: RefCounted) -> bool:
	# Check the unrestricted hypothesis for independent explicit evidence
	# of the same action, not merely that the constrained decoder produced
	# a syntactically valid command. No fuzzy action inference here.
	var action: String = parsed.get("action", "")
	if parsed.kind == "order":
		action = parsed.order.action
		if action == "build" or action == "ability":
			var object_id: String = parsed.order.tower_type if action == "build" else parsed.order.ability_name
			var forms: Dictionary = parser.FORMS[action]
			for ref: String in forms:
				if forms[ref] == object_id and _contains_phrase(raw,ref):
					return true
			var aliases: Dictionary = FreeSpeech.OBJECT_ALIASES if action == "build" else FreeSpeech.ABILITY_ALIASES
			for alias: String in aliases:
				if aliases[alias] == object_id and _contains_phrase(raw,alias):
					return true
			# A clear request verb can corroborate an acoustically close
			# whole phrase, but never override a different named object.
			for family: String in ["build","ability"]:
				for ref: String in parser.FORMS[family]:
					if parser.FORMS[family][ref] != object_id and _contains_phrase(raw,ref):
						return false
			for verb: String in FreeSpeech.BUILD_VERBS.keys()+FreeSpeech.NATURAL_BUILD_VERBS.keys():
				if FreeSpeech._build_verb(verb) == action and _contains_phrase(raw,verb) and _close(raw,restricted,parser,0.28):
					return true
			return false
	if action.begins_with("branch_named:") or action.begins_with("skill_named:"):
		var is_branch := action.begins_with("branch_named:")
		var wanted := action.get_slice(":",1)
		var forms: Dictionary = FreeSpeech.NAMED_BRANCHES if is_branch else FreeSpeech.NAMED_SKILLS
		if is_branch and not FreeSpeech._branch_intent(raw.split(" ",false)):
			return false
		var names := {}
		for form: String in forms:
			if _contains_phrase(raw,form):
				names[forms[form]] = true
		return names.size() == 1 and names.has(wanted)
	if action == "select":
		for word: String in Coordinates.MARKERS:
			if _contains_phrase(raw,word):
				return true
	for verb: String in FreeSpeech.TARGET_VERBS.keys()+FreeSpeech.NATURAL_TARGET_VERBS.keys():
		if str(FreeSpeech.TARGET_VERBS.get(verb,FreeSpeech.NATURAL_TARGET_VERBS.get(verb,""))) == action and _contains_phrase(raw,verb):
			return true
	return false


static func _close(a: String, b: String, parser: RefCounted, ratio: float = 0.22) -> bool:
	var aa := a.replace(" ","")
	var bb := b.replace(" ","")
	if aa.length() < 5 or bb.length() < 5:
		return false
	return parser._distance(aa,bb) <= maxi(1,floori(bb.length()*ratio))


static func _supported_coordinate(raw: String, restricted: String, target: String, parser: RefCounted, selecting: bool, strong: bool) -> bool:
	# A number must be corroborated by the unrestricted transcript. If a
	# clearly recognized letter exists, it must agree too. Never silently
	# choose a competing coordinate or out-of-range spoken number.
	var full := Coordinates.canonicalize(raw)
	var rows := {}
	var letters := {}
	var tokens := raw.split(" ",false)
	for token: String in full.split(" ",false):
		if Coordinates.is_id(token):
			if token != target:
				return false
			rows[token[1]] = true
			letters[token[0]] = true
	for token: String in tokens:
		if token in Coordinates.OUTSIDE_ROWS or (token.length() > 1 and token in Coordinates.OUTSIDE_LETTERS):
			return false
		if Coordinates.ROWS.has(token):
			rows[Coordinates.ROWS[token]] = true
		elif CLIPPED_ROWS.has(token):
			rows[CLIPPED_ROWS[token]] = true
		elif token.length() > 1 and Coordinates.LETTERS.has(token):
			letters[Coordinates.LETTERS[token]] = true
		elif CLIPPED_COLUMNS.has(token):
			letters[CLIPPED_COLUMNS[token]] = true
		elif Coordinates.SPELLING.has(token):
			letters[Coordinates.SPELLING[token]] = true
	# A long spelling word isn't plausibly omitted by the unconstrained
	# decoder; require positive evidence rather than projecting it onto noise.
	for alias: String in Coordinates.SPELLING:
		if not _contains_phrase(restricted,alias) or _contains_phrase(raw,alias):
			continue
		# A high-confidence, long spelling correction may recover a near
		# word in explicit non-spending cell selection. It still requires
		# the independent row and cannot replace a different known letter.
		var close_alias := false
		if selecting and strong:
			for i: int in range(tokens.size()):
				for count: int in range(1,mini(2,tokens.size()-i)+1):
					var part := "".join(tokens.slice(i,i+count))
					if part.length() >= 3 and parser._distance(part,alias) <= 2:
						close_alias = true
		if not close_alias:
			return false
		letters[Coordinates.SPELLING[alias]] = true
	# The short G/J names are especially confusable. Without independent
	# letter evidence use the long «гольф» / «джульетта» cell alias.
	if target[0] in ["g","j"] and letters.is_empty():
		return false
	if rows.is_empty() and selecting and _close(raw,restricted,parser,0.12):
		# E.g. a recognizer combines «пи семь» into one lexical token.
		# This can rescue cell selection only, not a spending action.
		return letters.is_empty() or (letters.size() == 1 and letters.has(target[0]))
	if rows.size() != 1 or not rows.has(target[1]):
		return false
	return letters.is_empty() or (letters.size() == 1 and letters.has(target[0]))


static func choose(free_hyp: Dictionary, grammar_hyp: Dictionary, parser: RefCounted, map_id: String, combat: bool) -> Dictionary:
	var raw := _text(free_hyp)
	var restricted := _text(grammar_hyp)
	var raw_norm: String = parser.normalize(raw)
	var restricted_norm: String = parser.normalize(restricted)
	var heard := raw if not raw.is_empty() else restricted
	var free_items: Array = parser.parse_utterance(raw,map_id,combat)
	var safe_grammar := not restricted.is_empty() and not restricted.contains("[unk]") and not _negative(restricted_norm,parser)
	var confidence := _score(grammar_hyp)
	var grammar_items: Array = parser.parse_utterance(restricted,map_id,combat) if safe_grammar else []
	safe_grammar = safe_grammar and grammar_items.size() == 1 and parser.skipped_fragments == 0 and not grammar_items[0].has("correction")
	if not free_items.is_empty():
		# Two complete but different short commands means genuinely
		# ambiguous recognition; don't prefer one arbitrary coordinate.
		if safe_grammar and confidence.x >= MIN_CONFIDENCE and confidence.y >= MEAN_CONFIDENCE and free_items.size() == 1 and _signature(free_items) != _signature(grammar_items):
			return _rejected(heard,"Две модели услышали разные команды · повторите приказ")
		# Keep complete natural phrases, exact maintenance and chains.
		# [unk] in unrestricted output is never a clean command.
		if raw.contains("[unk]"):
			return _rejected(heard,"Часть фразы не распознана · повторите приказ")
		if safe_grammar and _signature(free_items) == _signature(grammar_items):
			return _accepted(restricted,heard,restricted != raw)
		return _accepted(raw,heard)
	# If unrestricted heard negative, quoted or alternative speech, do
	# not transform the restricted projection into an executable request.
	if _negative(raw_norm,parser) or raw.contains("[unk]") or not safe_grammar:
		return _accepted(raw,heard) if not raw.contains("[unk]") else _rejected(heard,"Часть фразы не распознана · повторите приказ")
	var candidate: Dictionary = grammar_items[0]
	var target: String = candidate.get("slot","")
	if not Coordinates.is_id(target):
		# Common low-risk UI/wave corrections must resemble a complete
		# original phrase. Never synthesize maintenance, menu, restart,
		# send or an unrelated utterance from the restricted vocabulary.
		var action: String = candidate.get("action","")
		var common_ui: bool = candidate.kind == "tactic" and action in ["rival_map","orders_tab","help","close_help","speed","pause","resume"]
		if (common_ui or candidate.kind == "wave") and confidence.x >= SHORT_MIN and confidence.y >= STRICT_MEAN and _close(raw_norm,restricted_norm,parser):
			return _accepted(restricted,heard,restricted != raw)
		return _accepted(raw,heard)
	if not _anchor(raw_norm,restricted_norm,candidate,parser):
		return _accepted(raw,heard)
	var candidate_action: String = candidate.get("action","")
	var selecting: bool = candidate.kind == "tactic" and candidate_action == "select"
	if (candidate_action.begins_with("branch_named:") or candidate_action.begins_with("skill_named:")) and not _contains_phrase(Coordinates.canonicalize(raw_norm),target):
		return _rejected(heard,"Уточните точное имя и клетку")
	if not _supported_coordinate(raw_norm,restricted_norm,target,parser,selecting,confidence.x >= SHORT_MIN and confidence.y >= STRICT_MEAN):
		return _rejected(heard,"Неясная координата · назовите букву и номер")
	if confidence.x < MIN_CONFIDENCE or confidence.y < MEAN_CONFIDENCE:
		return _rejected(heard,"Тихая или неясная фраза · повторите приказ")
	# Building/upgrade selection can change game state. For corrections
	# without a full independently recognized coordinate require higher
	# acoustic confidence before accepting the constrained hypothesis.
	if candidate.kind != "tactic" or candidate.get("action","") != "select":
		if not _contains_phrase(Coordinates.canonicalize(raw_norm),target) and (confidence.x < SHORT_MIN or confidence.y < STRICT_MEAN):
			return _rejected(heard,"Неясный приказ · повторите букву и номер")
	return _accepted(restricted,heard,restricted != raw)
