extends RefCounted

# A match's settings are copied at reset, never changed mid-battle.
const IDS := ["story","standard","challenge"]
const PROFILES := {
	"story": {
		"label":"Сюжет", "summary":"440 кр. на старте • мягче волны • 14 с подготовки",
		"start_money":440, "enemy_hp":0.78, "enemy_speed":0.90,
		"enemy_contact":0.75, "reward":1.20, "wave_bonus":80,
		"preparation":14.0, "spawn_spacing":1.12, "rival_money":90
	},
	"standard": {
		"label":"Обычная", "summary":"300 кр. на старте • исходный баланс • 10 с подготовки",
		"start_money":300, "enemy_hp":1.0, "enemy_speed":1.0,
		"enemy_contact":1.0, "reward":1.0, "wave_bonus":60,
		"preparation":10.0, "spawn_spacing":1.0, "rival_money":130
	},
	"challenge": {
		"label":"Испытание", "summary":"250 кр. на старте • плотнее волны • 7,5 с подготовки",
		"start_money":250, "enemy_hp":1.22, "enemy_speed":1.08,
		"enemy_contact":1.20, "reward":0.90, "wave_bonus":45,
		"preparation":7.5, "spawn_spacing":0.92, "rival_money":170
	}
}

static func valid(id: Variant) -> bool:
	return id is String and PROFILES.has(id)

static func normalize(id: Variant) -> String:
	return id if valid(id) else "standard"

static func profile(id: Variant) -> Dictionary:
	return PROFILES[normalize(id)].duplicate()

static func label(id: Variant) -> String:
	return PROFILES[normalize(id)].label

static func summary(id: Variant) -> String:
	return PROFILES[normalize(id)].summary
