extends RefCounted
## Exact finite board vocabulary, solely for the fictional game's 12x7 cells.
## Sound aliases are curated and one-to-one. Never approximate a letter or row.
const COLUMNS := "abcdefghijkl"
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
}
const ROWS := {
	"1":"1","один":"1","одна":"1","первый":"1","первая":"1","первую":"1","первом":"1",
	"2":"2","два":"2","две":"2","второй":"2","вторая":"2","вторую":"2","втором":"2",
	"3":"3","три":"3","третий":"3","третья":"3","третью":"3","третьем":"3",
	"4":"4","четыре":"4","четвертый":"4","четвертая":"4","четвертую":"4","четвертом":"4",
	"5":"5","пять":"5","пятый":"5","пятая":"5","пятую":"5","пятом":"5",
	"6":"6","шесть":"6","шестой":"6","шестая":"6","шестую":"6","шестом":"6",
	"7":"7","семь":"7","седьмой":"7","седьмая":"7","седьмую":"7","седьмом":"7",
}
const MARKERS := ["позиция","позицию","позиции","позицию","клетка","клетку","клетке","клетки","ячейка","ячейку","ячейке","ячейки","точка","точку","точке","координата","координату","координате","координаты","сектор","секторе","сектору"]
const OUTSIDE_LETTERS := ["эм","эмм","эн","оу","пи","кью","эр","эсс","ти","ю","ви","дабл ю","икс","уай","зед","зи","зет","м","п","р","т","ш","щ","й","у","з","ч","ж","ю","я"]
const OUTSIDE_ROWS := ["ноль","восемь","девять","десять","одиннадцать","двенадцать","восьмой","девятый","десятый"]

static func is_id(value: String) -> bool:
	return value.length() == 2 and value[0] in COLUMNS and value[1] in "1234567"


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
	for letter: String in LETTERS:
		if not compact.begins_with(letter):
			continue
		var tail := compact.trim_prefix(letter)
		if not ROWS.has(tail):
			continue
		# «и два» is a conjunction or English E/I ambiguity, not a
		# uniquely spoken I. Use «ай два», i2 or written «и2» instead.
		# The B glyph В is accepted attached to the row or spoken «вэ»;
		# ordinary «в два» is a time phrase, not enough to name B.
		if letter in ["и","в"] and not (words.size() == 1 and tail.length() == 1 and tail in "1234567"):
			continue
		matches[LETTERS[letter] + ROWS[tail]] = true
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
		# Consume only complete letter+row vocabulary; never a substring.
		# Keep designators in the sentence for explicit cell selection.
		for count: int in range(mini(4,words.size()-i),0,-1):
			var value := resolve(" ".join(words.slice(i,i+count)),false)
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
		# Latin letters outside A-L (e.g. m3 or z2) must not be guessed.
		if compact.length() > 1 and compact[0] in "mnopqrstuvwxyz" and compact.substr(1).is_valid_int():
			return true
	return false
