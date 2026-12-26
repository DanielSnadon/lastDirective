extends RefCounted

var value := 0.0
var silence := 0.0

func pulse() -> void:
	silence = 0.0
	value = minf(100, value + 20)

func advance(dt: float) -> void:
	silence += dt
	value = maxf(0, value - 10 * clampf(silence - 2, 0, dt))

func tier() -> int:
	return mini(3, floori(value / 25))

func fire_rate() -> float:
	return [1.0, 1.2, 1.5, 2.0][tier()]

func recovery() -> float:
	return [1.0, 1.15, 1.35, 1.75][tier()]

func breach_factor() -> float:
	return [1.0, 0.9, 0.75, 0.5][tier()]
