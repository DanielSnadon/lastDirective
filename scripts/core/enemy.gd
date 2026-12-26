extends PathFollow2D

const DATA := {
	"I":[60,0,75,1,4], "B":[220,5,95,2,9],
	"T":[650,10,42,4,18], "D":[90,0,130,1,6]
}
var kind: String
var hp: int
var armor: int
var speed: float
var breach: int
var reward: int
var attacked := false
var marked := 0.0
var frozen := 0.0
var air: bool
var modeled := false
var facing := 0.0

func _init(code: String) -> void:
	kind = code
	air = code == "D"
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

func _draw() -> void:
	if marked > 0:
		draw_arc(Vector2.ZERO,19,0,TAU,32,Color("ffd481"),2)
	var ink := Color("913426") if frozen <= 0 else Color("246fa1")
	if modeled:
		if frozen > 0:
			draw_arc(Vector2.ZERO,23,0,TAU,32,ink,3)
	else:
		var r: int = {"I":10,"D":12,"B":14,"T":17}[kind]
		if air:
			draw_line(Vector2(-21,0), Vector2(21,0), ink, 5)
		if air or kind == "I":
			draw_circle(Vector2.ZERO, r, ink)
		else:
			draw_rect(Rect2(-r,-13,2*r,26), ink)
		draw_string(ThemeDB.fallback_font, Vector2(-6,6), kind, HORIZONTAL_ALIGNMENT_CENTER,12,16,Color.WHITE)

func health_fraction() -> float:
	return float(hp) / DATA[kind][0]
