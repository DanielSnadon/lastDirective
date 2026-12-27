extends RefCounted

const GROUPS := ["I10", "I8 B2 I6", "I8 D5 B3", "I18 B5 D6", "B4 T2 I14 D6",
	"D10 B8 T3 I16", "T4 I20 B10 D12",
	"S12 B6 I12 D8 H4 T3", "H5 S14 C6 B8 I12 T4",
	"T5 H6 D10 S16 C8 B6", "C10 H8 S16 T6 D10 B8",
	"T2 B4 I8 D5 T2 B4 I8 D5 T2 B4 I8 D5 T2 B4 I8 D5"]
const STEP := [1.25, 1.15, 1.10, 1.0, 1.2, 0.95, 0.85, 0.95, 0.90, 0.86, 0.82, 0.8]
var index := 0
var active := false
var preparation := 0.0
var pending := ""
var delay := 0.0

func start() -> void:
	for group: String in GROUPS[index].split(" ", false):
		pending += group[0].repeat(int(group.substr(1)))
	index += 1
	active = true
	delay = 0.0

func spawn(dt: float) -> String:
	delay -= dt
	if pending.is_empty() or delay > 0.000001:
		return ""
	delay += STEP[index - 1]
	var unit := pending[0]
	pending = pending.substr(1)
	return unit
