extends RefCounted
## Exact finite board vocabulary, solely for the fictional game's 16x9 cells.
## Sound aliases are curated and one-to-one. Never approximate a letter or row.
const COLUMNS := "abcdefghijklmnop"
const LETTERS := {
	"a":"a","а":"a","эй":"a","ей":"a",
	"b":"b","б":"b","бэ":"b","бе":"b","би":"b","в":"b","вэ":"b","ве":"b",
	"c":"c","с":"c","ц":"c","си":"c","сэ":"c","се":"c","цэ":"c","це":"c","эс":"c","ес":"c",
	"d":"d","д":"d","дэ":"d","де":"d","ди":"d",
	"e":"e","е":"e","э":"e",
	"f":"f","ф":"f","эф":"f","еф":"f","фэ":"f",
	"g":"g","г":"g","гэ":"g","ге":"g","джи":"g",
	"h":"h","х":"h","н":"h","эйч":"h","ейч":"h","аш":"h","хэ":"h","ха":"h",
	"i":"i","и":"i","ай":"i",
	"j":"j","джей":"j","джэй":"j","жей":"j",
	"k":"k","к":"k","ка":"k","кей":"k","кэй":"k",
	"l":"l","л":"l","эль":"l","эл":"l","ел":"l",
	"m":"m","м":"m","эм":"m","эмм":"m",
	"n":"n","эн":"n",
	"o":"o","о":"o","оу":"o",
	"p":"p","п":"p","пи":"p","пэ":"p",
}
# Longer alternatives are accepted only after an explicit cell marker;
# they are not ordinary standalone targets or arbitrary name aliases.
const SPELLING := {
	"альфа":"a","браво":"b","чарли":"c","дельта":"d","дима":"d",
	"эхо":"e","фокстрот":"f","гольф":"g","отель":"h","индия":"i","джульетта":"j",
	"кило":"k","лима":"l","майк":"m","ноябрь":"n","оскар":"o","папа":"p",
}
const ROWS := {
	"1":"1","один":"1","одна":"1","первый":"1","первая":"1","первую":"1","первом":"1",
	"2":"2","два":"2","две":"2","второй":"2","вторая":"2","вторую":"2","втором":"2",
	"3":"3","три":"3","третий":"3","третья":"3","третью":"3","третьем":"3",
	"4":"4","четыре":"4","четвертый":"4","четвертая":"4","четвертую":"4","четвертом":"4",
	"5":"5","пять":"5","пятый":"5","пятая":"5","пятую":"5","пятом":"5",
	"6":"6","шесть":"6","шестой":"6","шестая":"6","шестую":"6","шестом":"6",
	"7":"7","семь":"7","седьмой":"7","седьмая":"7","седьмую":"7","седьмом":"7",
	"8":"8","восемь":"8","восьмой":"8","восьмая":"8","восьмую":"8","восьмом":"8",
	"9":"9","девять":"9","девятый":"9","девятая":"9","девятую":"9","девятом":"9",
}
const MARKERS := ["позиция","позицию","позиции","позицию","клетка","клетку","клетке","клетки","ячейка","ячейку","ячейке","ячейки","точка","точку","точке","координата","координату","координате","координаты","сектор","секторе","сектору"]
const OUTSIDE_LETTERS := ["кью","эр","эсс","ти","ю","ви","дабл ю","икс","уай","зед","зи","зет","р","т","ш","щ","й","у","з","ч","ж","ю","я"]
const OUTSIDE_ROWS := ["ноль","десять","одиннадцать","двенадцать","десятый"]

static func is_id(value: String) -> bool:
	return value.length() == 2 and value[0] in COLUMNS and value[1] in "123456789"


static func resolve(phrase: String, allow_marker := true) -> String:
	# Input already normalized by Parser; this function also accepts plain
	# lowercased coordinate lexemes standalone (without any larger sentence).
	var words := phrase.to_lower().replace("ё","е").strip_edges().split(" ",false)
	if words.is_empty() or words.size() > 5:
		return ""
	var marked := allow_marker and words[0] in MARKERS
	if marked:
		words.remove_at(0)
	if words.is_empty():
		return ""
	# A single punctuation pause may split a spoken letter and row.
	if words.count("|") > 1 or words[0] == "|" or words[-1] == "|":
		return ""
	var compact := "".join(words).replace("|", "")
	var matches := {}
	var vocabulary: Dictionary = LETTERS.duplicate() if marked else LETTERS
	if marked:
		vocabulary.merge(SPELLING)
	for letter: String in vocabulary:
		var candidates: Array[String] = []
		if compact.begins_with(letter):
			candidates.append(compact.trim_prefix(letter))
		if compact.ends_with(letter):
			candidates.append(compact.trim_suffix(letter))
		for tail: String in candidates:
			if not ROWS.has(tail):
				continue
			# «и два», «в два», «о два» are ordinary function words.
			# An unambiguous English letter name or compact number+glyph
			# avoids claiming a coordinate from a loose conjunction.
			if letter in ["и","в","о"] and not (words.size() == 1 and tail.length() == 1 and tail in "123456789"):
				continue
			matches[vocabulary[letter] + ROWS[tail]] = true
	return str(matches.keys()[0]) if matches.size() == 1 else ""


static func canonicalize(phrase: String) -> String:
	var words := phrase.split(" ", false)
	var result := PackedStringArray()
	var i := 0
	while i < words.size():
		# Preserve the existing speed shortcut, whose Cyrillic х1/х2
		# otherwise resembles the H-column glyph.
		if i > 0 and words[i-1] == "скорость" and words[i] in ["х1","х2","x1","x2"]:
			result.append(words[i])
			i += 1
			continue
		var used := 0
		# Consume only complete letter+row or row+letter vocabulary; never a substring.
		# Keep designators in the sentence for explicit cell selection.
		for count: int in range(mini(4,words.size()-i),0,-1):
			var candidate := " ".join(words.slice(i,i+count))
			var value := resolve((words[i-1]+" "+candidate) if i > 0 and words[i-1] in MARKERS else candidate, i > 0 and words[i-1] in MARKERS)
			if value != "":
				result.append(value)
				used = count
				break
		if used == 0:
			result.append(words[i])
			used = 1
		i += used
	return " ".join(result)


static func is_marker_selection(phrase: String) -> bool:
	var words := phrase.split(" ", false)
	return words.size() >= 2 and words[0] in MARKERS and resolve(phrase) != ""


static func resembles(phrase: String) -> bool:
	# True for malformed/partial grid vocabulary too, to prevent legacy
	# fuzzy named-place matching or discarding an invalid second target.
	var words := phrase.split(" ",false)
	if words.is_empty() or words.size() > 5:
		return false
	if words[0] in MARKERS or resolve(phrase) != "":
		return true
	var compact := "".join(words)
	if compact.length() == 1 and compact in ["а","и","в","с","к","я","у","о"]:
		return false # ordinary function words, not coordinate evidence
	if LETTERS.has(compact) or compact in OUTSIDE_LETTERS or ROWS.has(compact) or compact in OUTSIDE_ROWS:
		return true
	if compact.length() <= 16:
		# A letter/designator followed by an invalid numeric row is still
		# a coordinate attempt, not a named destination to approximate.
		for alias: String in LETTERS.keys() + OUTSIDE_LETTERS:
			if compact.begins_with(alias):
				var tail := compact.trim_prefix(alias)
				if tail.is_valid_int() or tail in OUTSIDE_ROWS or ROWS.has(tail):
					return true
			if compact.ends_with(alias):
				var head := compact.trim_suffix(alias)
				if head.is_valid_int() or head in OUTSIDE_ROWS or ROWS.has(head):
					return true
		# Latin letters outside A-P (e.g. q3 or z2) must not be guessed.
		if compact.length() > 1 and compact[0] in "qrstuvwxyz" and compact.substr(1).is_valid_int():
			return true
	return false
