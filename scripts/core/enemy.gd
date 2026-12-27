extends PathFollow2D

const BASE := {"S":"I","H":"B","C":"D"}
const TINT := {"S":Color("ffba36"),"H":Color("9977dc"),"C":Color("42e5ed")}
const DATA := {
	"S":[55,0,120,1,5], "H":[350,12,72,3,14], "C":[105,0,125,1,8],
	"I":[60,0,75,1,4], "B":[220,5,95,2,9],
	"T":[650,10,42,4,18], "D":[90,0,130,1,6]
}
var kind: String
var base_kind: String
var detected := false
var hp: int
var armor: int
var speed: float
var breach: int
var reward: int
var attacked := false
var mark_source: Node
var marked := 0.0
var frozen := 0.0
var air: bool
var modeled := false
var facing := 0.0

func _init(code: String) -> void:
	kind = code
	base_kind = BASE.get(code, code)
	air = base_kind == "D"
	var stats: Array = DATA[code]
	hp = stats[0]
	armor = stats[1]
	speed = stats[2]
	breach = stats[3]
	reward = stats[4]
	loop = false
	rotates = false
	cubic_interp = false
	add_to_group("air" if air else "ground")

func move(dt: float) -> void:
	var previous := position
	progress += speed * maxf(0, dt - frozen)
	if previous != position:
		facing = (position - previous).angle()
	frozen = maxf(0, frozen - dt)
	queue_redraw()

func hit(amount: int) -> void:
	hp -= maxi(1, roundi(amount * 0.6)) if kind == "C" and not detected else amount

func _draw() -> void:
	if kind in TINT:
		draw_circle(Vector2(15,-14),10,Color("162831"))
		draw_string(ThemeDB.fallback_font,Vector2(7,-9),kind,HORIZONTAL_ALIGNMENT_CENTER,16,14,TINT[kind])
	if detected:
		draw_arc(Vector2.ZERO,24,0,TAU,32,Color("72ffe0"),2)
	if marked > 0:
		draw_arc(Vector2.ZERO,19,0,TAU,32,Color("ffd481"),2)
	var ink := Color("913426") if frozen <= 0 else Color("246fa1")
	if modeled:
		if frozen > 0:
			draw_arc(Vector2.ZERO,23,0,TAU,32,ink,3)
	else:
		var r: int = {"I":10,"D":12,"B":14,"T":17}[base_kind]
		if air:
			draw_line(Vector2(-21,0), Vector2(21,0), ink, 5)
		if air or base_kind == "I":
			draw_circle(Vector2.ZERO, r, ink)
		else:
			draw_rect(Rect2(-r,-13,2*r,26), ink)
		draw_string(ThemeDB.fallback_font, Vector2(-6,6), kind, HORIZONTAL_ALIGNMENT_CENTER,12,16,Color.WHITE)

func health_fraction() -> float:
	return float(hp) / DATA[kind][0]
