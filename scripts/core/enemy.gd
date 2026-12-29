extends PathFollow2D

## Presentation only: does not change hit positions, speed, collision or stats.
const VISUAL_SCALE := 1.5
const BOSSES := ["X","Y","Z","Q"]
const BASE := {"S":"I","H":"B","C":"D","R":"I","V":"B","M":"D","X":"T","Y":"T","Z":"D","Q":"B"}
const TINT := {"S":Color("ffba36"),"H":Color("9977dc"),"C":Color("42e5ed"),
	"R":Color("f7ad39"),"V":Color("75d6bc"),"M":Color("d9a1f7"),"X":Color("ffda79"),"Y":Color("dfbeff"),"Z":Color("89def7"),"Q":Color("ffac8f")}
const DATA := {
	"S":[55,0,120,1,5], "H":[350,12,72,3,14], "C":[105,0,125,1,8],
	"I":[60,0,75,1,4], "B":[220,5,95,2,9],
	"T":[650,10,42,4,18], "D":[90,0,130,1,6],
	"R":[76,0,148,1,7], "V":[240,3,70,2,16],
	"M":[130,0,112,1,10], "X":[1900,5,39,5,120],
	"Y":[1350,8,42,4,95], "Z":[850,0,66,3,90], "Q":[1100,4,64,3,100]
}
const CONTACT_DAMAGE := {"I":2,"B":6,"T":12,"D":3,"S":2,"H":9,"C":3,
	"R":3,"V":5,"M":3,"X":15,"Y":10,"Z":7,"Q":9}
const SHIELDS := {"V":95, "X":260,"Y":180,"Z":100,"Q":125}
var kind: String
var base_kind: String
var detected := false
var hp: int
var max_hp: int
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
var shield := 0
var shield_max := 0
var route_index := 0
var shield_regenerated := false

func _init(code: String) -> void:
	kind = code
	base_kind = BASE.get(code, code)
	air = base_kind == "D"
	var stats: Array = DATA[code]
	max_hp = stats[0]
	hp = max_hp
	armor = stats[1]
	speed = stats[2]
	breach = stats[3]
	reward = stats[4]
	shield_max = SHIELDS.get(code,0)
	shield = shield_max
	loop = false
	rotates = false
	cubic_interp = false
	add_to_group("air" if air else "ground")

# Calibrate this arcade enemy only at creation. Its health gauge uses the
# actual cap rather than the unscaled catalogue value.
func configure_difficulty(health_multiplier: float, speed_multiplier: float, reward_multiplier: float) -> void:
	var stats: Array = DATA[kind]
	max_hp = maxi(1,roundi(float(stats[0]) * health_multiplier))
	hp = max_hp
	shield_max = maxi(0,roundi(float(SHIELDS.get(kind,0)) * health_multiplier))
	shield = shield_max
	speed = float(stats[2]) * speed_multiplier
	reward = maxi(1,roundi(float(stats[4]) * reward_multiplier))

func is_boss() -> bool:
	return kind in BOSSES

func move(dt: float) -> void:
	var previous := position
	# Distinct arcade motion profiles: wounded sparks sprint, moths
	# undulate along the route, and the final guardian enters a second phase.
	var modifier := 1.0
	match kind:
		"R":
			modifier = 1.32 if health_fraction() <= 0.5 else 1.0
		"M":
			modifier = 1.0 + 0.24 * sin(progress / 86.0)
		"X":
			modifier = 1.35 if health_fraction() <= 0.5 else 1.0
		"Y":
			modifier = 0.88 if shield > 0 else 1.22
		"Z":
			modifier = 1.0 + 0.28 * sin(progress / 104.0)
		"Q":
			modifier = 1.24 if shield_regenerated else 0.95
	progress += speed * modifier * maxf(0, dt - frozen)
	if previous != position:
		facing = (position - previous).angle()
	frozen = maxf(0, frozen - dt)
	queue_redraw()

func hit(amount: int) -> void:
	if amount <= 0:
		return
	var actual := maxi(1, roundi(amount * 0.6)) if kind == "C" and not detected else amount
	if shield > 0:
		var absorbed := mini(shield, actual)
		shield -= absorbed
		actual -= absorbed
	hp -= actual
	# Mirage reforms a smaller shield exactly once at half health. It never
	# revives after lethal damage and this is purely fictional arcade logic.
	if kind == "Q" and hp > 0 and health_fraction() <= 0.5 and not shield_regenerated:
		shield_regenerated = true
		shield = maxi(1,roundi(shield_max*0.5))
	queue_redraw()

func _draw() -> void:
	# Scale fallback shapes, unit letter badges and cosmetic status rings together.
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE*VISUAL_SCALE)
	if kind in TINT:
		draw_circle(Vector2(15,-14),10,Color("162831"))
		draw_string(ThemeDB.fallback_font,Vector2(7,-9),kind,HORIZONTAL_ALIGNMENT_CENTER,16,14,TINT[kind])
	if shield > 0:
		var r := 35.0 if is_boss() else 23.0
		draw_arc(Vector2.ZERO,r,0,TAU*float(shield)/shield_max,48,Color("92e5ef"),3)
	if is_boss():
		draw_arc(Vector2.ZERO,39,0,TAU,48,Color("f6ae66") if health_fraction() <= 0.5 else TINT[kind],3)
	if detected:
		draw_arc(Vector2.ZERO,24,0,TAU,32,Color("72ffe0"),2)
	if marked > 0:
		draw_arc(Vector2.ZERO,19,0,TAU,32,Color("ffd481"),2)
	var ink := Color("913426") if frozen <= 0 else Color("246fa1")
	if modeled:
		if frozen > 0:
			draw_arc(Vector2.ZERO,23,0,TAU,32,ink,3)
	else:
		var r: int = 28 if is_boss() else {"I":10,"D":12,"B":14,"T":17}[base_kind]
		if air:
			draw_line(Vector2(-21,0), Vector2(21,0), ink, 5)
		if air or base_kind == "I":
			draw_circle(Vector2.ZERO, r, ink)
		else:
			draw_rect(Rect2(-r,-13,2*r,26), ink)
		draw_string(ThemeDB.fallback_font, Vector2(-6,6), kind, HORIZONTAL_ALIGNMENT_CENTER,12,16,Color.WHITE)

	draw_set_transform(Vector2.ZERO)

func health_fraction() -> float:
	return float(hp) / max_hp
