extends RefCounted
class_name FondoGameState

const ECON_PATH := "res://data/layer1_economy.json"

var econ: Dictionary = {}
var tools: Array = []
var strata: Array = []
var nodes: Array = []
var nodes_by_id: Dictionary = {}
var branches: Dictionary = {}
var machine_rates: Dictionary = {}
var total_grains: int = 1000000

# Persistent player state
var sold: int = 0
var coins: float = 0.0
var play_time: float = 0.0
var levels: Dictionary = {"mano": 1}
var settings: Dictionary = {
	"audio": true,
	"haptics": true,
	"reduced_motion": false,
	"gravity_mode": 1, # 0=TILT, 1=DOWN (default compact), 2=LEFT, 3=RIGHT, 4=UP
	"debug": false,
}


func _init() -> void:
	load_economy()


func load_economy() -> void:
	var f := FileAccess.open(ECON_PATH, FileAccess.READ)
	if f == null:
		push_error("Cannot open " + ECON_PATH)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid JSON in " + ECON_PATH)
		return
	econ = parsed
	total_grains = int(econ.get("layer", {}).get("total_grains", 1000000))
	tools = econ.get("tools", [])
	strata = econ.get("strata", [])
	nodes = econ.get("nodes", [])
	branches = econ.get("branches", {})
	machine_rates = econ.get("machine_rates", {})
	nodes_by_id.clear()
	for n in nodes:
		nodes_by_id[str(n["id"])] = n


func get_stratum_at(depth_frac: float) -> Dictionary:
	var d := clampf(depth_frac, 0.0, 1.0)
	for s in strata:
		if d <= float(s.get("max_depth", 1.0)):
			return s
	if strata.size() > 0:
		return strata[strata.size() - 1]
	return {"id": "gold_sand", "name_key": "STRATUM_0", "hardness": 1.0, "value_mult": 1.0, "color": "#EED397"}


func reset_progress() -> void:
	sold = 0
	coins = 0.0
	play_time = 0.0
	levels = {"mano": 1}


func lv(id: String) -> int:
	return int(levels.get(id, 0))


func tool_index() -> int:
	var idx := 0
	var ids := ["t1", "t2", "t3", "t4", "t5"]
	for i in range(ids.size()):
		if lv(ids[i]) > 0:
			idx = i + 1
	return mini(idx, maxi(0, tools.size() - 1))


func get_stats() -> Dictionary:
	var t_idx := tool_index()
	var tool: Dictionary = tools[t_idx] if t_idx < tools.size() else {"id": "dito", "name_key": "TOOL_FINGER", "cap": 1, "rate": 1.6, "scoop_radius": 9.0, "push_radius": 7.0}
	var cap := int(round((float(tool["cap"]) + float(lv("grani"))) * (1.0 + 0.20 * float(lv("manico")))))
	var rate := float(tool["rate"]) * pow(1.15, float(lv("svelte")))
	var value := 1.0 + 0.25 * float(lv("setaccio"))
	var gold_p := 0.02 * float(lv("oro"))
	var gold_x := 10.0 + 5.0 * float(lv("pepita"))
	var auto_throw := lv("auto") > 0
	var flight := 0.55 * pow(0.80, float(lv("fionda")))
	var serie_bonus := 0.12 * float(lv("serie"))

	var ants := lv("formica")
	var ant_trip := 4.5 / (1.0 + 0.25 * float(lv("zampe")))
	var ant_carry := 1 + lv("zaino")

	var mole_count := lv("talpa")
	var mole_gps := float(mole_count) * float(machine_rates.get("mole_base", 3.5)) * (1.0 + 0.45 * float(lv("artigli")))
	var conveyor_gps := float(lv("nastro")) * float(machine_rates.get("conveyor_per_lv", 14.0))
	var pump_gps := float(lv("pompa")) * float(machine_rates.get("pump_per_lv", 36.0))
	var excavator_gps := float(lv("escavatore")) * float(machine_rates.get("excavator_per_lv", 85.0))

	var jar_lv := lv("giara")
	var jar_caps: Array[int] = [0, 25, 75, 220, 650]
	var jar_cap: int = jar_caps[clampi(jar_lv, 0, jar_caps.size() - 1)]

	return {
		"tool_idx": t_idx,
		"tool_name_key": str(tool["name_key"]),
		"scoop_radius": float(tool["scoop_radius"]),
		"push_radius": float(tool["push_radius"]),
		"cap": maxi(1, cap),
		"has_jar": jar_lv > 0,
		"jar_cap": jar_cap,
		"rate": rate,
		"value": value,
		"gold_p": gold_p,
		"gold_x": gold_x,
		"auto_throw": auto_throw,
		"flight": flight,
		"serie_bonus": serie_bonus,
		"ants": ants,
		"ant_trip": ant_trip,
		"ant_carry": ant_carry,
		"moles": mole_count,
		"mole_gps": mole_gps,
		"conveyor_gps": conveyor_gps,
		"pump_gps": pump_gps,
		"excavator_gps": excavator_gps,
		"machine_gps": conveyor_gps + pump_gps + excavator_gps,
		"brush_mult": 1.0 + 0.25 * float(lv("pennello")),
		"detector_lv": lv("rilevatore"),
		"luck_bonus": 0.08 * float(lv("fortuna")),
	}


func cost_of(node_id: String) -> int:
	if not nodes_by_id.has(node_id):
		return 999999999
	var n: Dictionary = nodes_by_id[node_id]
	return int(round(float(n["base_cost"]) * pow(float(n["cost_mul"]), float(lv(node_id)))))


func is_unlocked(node_id: String) -> bool:
	if not nodes_by_id.has(node_id):
		return false
	var p := str(nodes_by_id[node_id].get("parent", ""))
	return p.is_empty() or lv(p) > 0


func is_maxed(node_id: String) -> bool:
	if not nodes_by_id.has(node_id):
		return true
	return lv(node_id) >= int(nodes_by_id[node_id]["max_level"])


func can_buy(node_id: String) -> bool:
	return is_unlocked(node_id) and not is_maxed(node_id) and coins >= float(cost_of(node_id))


func buy(node_id: String) -> bool:
	if not can_buy(node_id):
		return false
	coins -= float(cost_of(node_id))
	levels[node_id] = lv(node_id) + 1
	return true


func count_affordable() -> int:
	var c := 0
	for n in nodes:
		if can_buy(str(n["id"])):
			c += 1
	return c


func preview_before_after(node_id: String) -> String:
	var cur := lv(node_id)
	var st := get_stats()
	match node_id:
		"giara":
			var caps: Array[int] = [0, 25, 75, 220, 650]
			var c0 := caps[clampi(cur, 0, caps.size() - 1)]
			var c1 := caps[clampi(cur + 1, 0, caps.size() - 1)]
			return ("Sblocca Giara (%d)" % c1) if cur == 0 else ("%d → %d granelli" % [c0, c1])
		"grani": return "%d → %d" % [st["cap"], st["cap"] + 1]
		"t1": return "%d → 10" % st["cap"]
		"t2": return "%d → 50" % st["cap"]
		"t3": return "%d → 250" % st["cap"]
		"t4": return "%d → 1.000" % st["cap"]
		"t5": return "%d → 5.000" % st["cap"]
		"manico": return "+%d%% → +%d%%" % [cur * 20, (cur + 1) * 20]
		"svelte": return "%.1f/s → %.1f/s" % [st["rate"], st["rate"] * 1.15]
		"auto": return "Manuale → Automatico"
		"fionda": return "%.2fs → %.2fs" % [st["flight"], st["flight"] * 0.80]
		"serie": return "+%d%% → +%d%%" % [cur * 12, (cur + 1) * 12]
		"setaccio": return "%.2f € → %.2f €" % [st["value"], st["value"] + 0.25]
		"oro": return "%d%% → %d%%" % [cur * 2, (cur + 1) * 2]
		"pepita": return "×%d → ×%d" % [int(st["gold_x"]), int(st["gold_x"]) + 5]
		"formica": return "%d → %d" % [cur, cur + 1]
		"zampe": return "+%d%% → +%d%%" % [cur * 25, (cur + 1) * 25]
		"zaino": return "%d → %d" % [1 + cur, 2 + cur]
		"talpa": return "%d → %d" % [cur, cur + 1]
		"artigli": return "+%d%% → +%d%%" % [cur * 45, (cur + 1) * 45]
		"nastro": return "%.0f/s → %.0f/s" % [st["conveyor_gps"], st["conveyor_gps"] + float(machine_rates.get("conveyor_per_lv", 14.0))]
		"pompa": return "%.0f/s → %.0f/s" % [st["pump_gps"], st["pump_gps"] + float(machine_rates.get("pump_per_lv", 36.0))]
		"escavatore": return "%.0f/s → %.0f/s" % [st["excavator_gps"], st["excavator_gps"] + float(machine_rates.get("excavator_per_lv", 85.0))]
		"pennello": return "+%d%% → +%d%%" % [cur * 25, (cur + 1) * 25]
		"rilevatore": return "Liv. %d → Liv. %d" % [cur, cur + 1]
		"fortuna": return "+%d%% → +%d%%" % [cur * 8, (cur + 1) * 8]
	return ""


func to_dict() -> Dictionary:
	return {
		"schema_version": 1,
		"sold": sold,
		"coins": coins,
		"play_time": play_time,
		"levels": levels.duplicate(),
		"settings": settings.duplicate(),
	}


func from_dict(d: Dictionary) -> void:
	if typeof(d) != TYPE_DICTIONARY:
		return
	sold = clampi(int(d.get("sold", 0)), 0, total_grains)
	coins = maxf(0.0, float(d.get("coins", 0.0)))
	play_time = maxf(0.0, float(d.get("play_time", 0.0)))
	var lvs = d.get("levels", {})
	if typeof(lvs) == TYPE_DICTIONARY:
		levels = lvs.duplicate()
	if not levels.has("mano"):
		levels["mano"] = 1
	var sets = d.get("settings", {})
	if typeof(sets) == TYPE_DICTIONARY:
		for k in sets.keys():
			settings[k] = sets[k]


static func format_int(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "." + out
		out = s[i] + out
		count += 1
	return ("-" + out) if n < 0 else out
