extends RefCounted

var time := 0.0
var last := -10.0
var history := {}
var value := 0.0

func credit(command: Dictionary) -> void:
	var key := JSON.stringify(command, "", true)
	if time - last < 0.999999 or time - float(history.get(key, -10.0)) < 3.999999:
		return
	value = minf(100, value + (20 if time - last <= 2.500001 else 15))
	last = time
	history[key] = time

func bonus() -> float:
	return [1.0, 1.1, 1.25, 1.5][floori(minf(value, 75) / 25)]

# Integrate cooldown across each threshold crossed while cooling.
func advance(dt: float) -> float:
	time += dt
	var decay := clampf(time - last - 3, 0, dt)
	var elapsed := (dt - decay) * bonus() + decay
	for threshold: int in [25, 50, 75]:
		elapsed += clampf((value - threshold) / 8, 0, decay) * {25:0.1, 50:0.15, 75:0.25}[threshold]
	value = maxf(0, value - decay * 8)
	return elapsed
