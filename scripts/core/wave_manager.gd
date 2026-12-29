extends RefCounted

# Preserve the original 12–20-wave cadence and final set piece; regional boss encounters replace some late ordinary waves.
const GROUPS := ["I10", "I8 B2 I6", "I8 D5 B3", "I18 B5 D6", "B4 T2 I14 D6",
	"D10 B8 T3 I16", "T4 I20 B10 D12",
	"S12 B6 I12 D8 H4 T3", "H5 S14 C6 B8 I12 T4",
	"T5 H6 D10 S16 C8 B6", "C10 H8 S16 T6 D10 B8",
	"T2 B4 I8 D5 T2 B4 I8 D5 T2 B4 I8 D5 T2 B4 I8 D5"]
const STEP := [1.25, 1.15, 1.10, 1.0, 1.2, 0.95, 0.85, 0.95, 0.90, 0.86, 0.82, 0.8]
const MAP_LIMITS := {"river":12, "port":12, "canyon":14, "tundra":14, "marsh":14,
	"forest":15, "station":16, "quarry":17, "islands":18, "ridge":20}
const NAMES := {
	"I":"Пехота", "B":"БТР", "D":"Дрон", "T":"Танк",
	"S":"Разведчик", "H":"Тяжёлый отряд", "C":"Призрак",
	"R":"Искра", "V":"Щит", "M":"Мотылёк", "X":"Колосс",
	"Y":"Обелиск", "Z":"Ворон", "Q":"Мираж"
}
# Introducing variants gradually, with regional combinations.
const INTRO := {
	"canyon": {6:"I12 R8 B6 D8 T3",9:"V6 S12 C6 I12 T4"},
	"tundra": {6:"D8 B6 R12 T3",9:"H5 M8 S12 V6 T4"},
	"marsh": {6:"R12 D8 B6 T3",9:"C8 M6 S12 V6 T4"},
	"forest": {4:"I12 R10 B4 D6",7:"V5 R12 I8 B6 D10 T3",9:"H5 S12 M8 C6 B6 T4"},
	"station": {4:"I12 R8 B5 D8",7:"T4 V5 I12 M6 D8",9:"V8 S10 C8 R12 H5"},
	"quarry": {4:"I12 V4 B5 R8",7:"V8 H4 T3 I12 D8",9:"H6 V8 S14 M6 C5"},
	"islands": {4:"I12 R8 M4 B4",7:"M10 D8 V5 R10 T3",9:"C10 M12 H5 V6 I8"},
	"ridge": {4:"I10 R12 V4 M4",7:"T4 V6 R12 M10 B5",9:"H6 M12 S12 C8 V6"}
}
const EXTRA := [
	"I8 R12 V6 D8 H4", "V7 S12 M8 B6 T4", "H8 R16 C10 V9 M8",
	"M14 V12 R16 T6 H5", "R14 C16 V10 T7", "H10 T8 V10 R16 M12",
	"M18 R20 V12 C12 H8"
]
const BOSS_WAVE := "V5 R8 H4 X1 M8 V4 T3 R8"
# Varied later encounters: fewer accompanying units around a stronger boss.
# The opening tutorial waves and the final cinematic 76-spawn count never
# change, and the original Colossus remains the penultimate long-map boss.
const BOSS_ENCOUNTERS := {
	"Y":"H4 S10 Y1 B6 R12 D8",
	"Z":"M6 I10 Z1 D8 V4 T3",
	"Q":"C5 R10 Q1 V5 B8 S10"
}
const BOSSES_BY_MAP := {
	"river":{10:"Y"},
	"port":{10:"Z"},
	"canyon":{10:"Q",13:"Y"},
	"tundra":{10:"Z",13:"Q"},
	"marsh":{10:"Q",13:"Z"},
	"forest":{10:"Y",13:"Z"},
	"station":{10:"Q",14:"Y"},
	"quarry":{10:"Y",15:"Q"},
	"islands":{10:"Z",15:"Q",16:"Y"},
	"ridge":{10:"Q",14:"Y",17:"Z"},
}
var groups: Array[String] = []
var steps: Array[float] = []
var limit := 12
var index := 0
var active := false
var preparation := 0.0
var pending := ""
var delay := 0.0

func _init(map_id := "river", spawn_spacing := 1.0) -> void:
	limit = MAP_LIMITS.get(map_id, 12)
	for i: int in GROUPS.size() - 1:
		groups.append(encounter(map_id,i+1,INTRO.get(map_id, {}).get(i + 1, GROUPS[i])))
		steps.append(STEP[i])
	var extras := limit - GROUPS.size()
	for i: int in extras:
		# Boss encounter before the final (unchanged) cinematic wave: it is
		# defeated by ordinary game health mechanics, not by the finale timer.
		var boss := map_id in ["forest","station","quarry","islands","ridge"] and i == extras - 1
		groups.append(BOSS_WAVE if boss else encounter(map_id, GROUPS.size()+i, EXTRA[i % EXTRA.size()]))
		steps.append(0.94 if boss else maxf(0.84, 0.97 - i * 0.025))
	# Keep the scripted finale cadence (1/39/76) identical in every mode;
	# its difficulty still varies through enemies, income and starting funds.
	for i: int in steps.size():
		steps[i] *= clampf(spawn_spacing,0.7,1.4)
	groups.append(GROUPS[-1])
	steps.append(STEP[-1])

static func encounter(map_id: String, wave_index: int, fallback: String) -> String:
	var boss: String = BOSSES_BY_MAP.get(map_id,{}).get(wave_index,"")
	return BOSS_ENCOUNTERS.get(boss,fallback)

# A one-based preview of a scheduled wave. The dictionary preserves the
# composition's first-appearance order and aggregates repeated groups.
func preview_codes(wave_index: int) -> Dictionary:
	var counts := {}
	if wave_index < 1 or wave_index > limit:
		return counts
	for group: String in groups[wave_index - 1].split(" ", false):
		var code := group[0]
		counts[code] = counts.get(code, 0) + int(group.substr(1))
	return counts

func briefing(wave_index: int) -> String:
	var counts := preview_codes(wave_index)
	var details: Array[String] = []
	for code: String in counts:
		details.append("%s × %d" % [NAMES[code], counts[code]])
	return " · ".join(details)

func start() -> void:
	if active or index >= limit or index < 0:
		return
	pending = ""
	for group: String in groups[index].split(" ", false):
		pending += group[0].repeat(int(group.substr(1)))
	index += 1
	active = true
	delay = 0.0

func spawn(dt: float) -> String:
	if not active:
		return ""
	delay -= dt
	if pending.is_empty() or delay > 0.000001:
		return ""
	delay += steps[index - 1]
	var unit := pending[0]
	pending = pending.substr(1)
	return unit
