extends RefCounted
class_name FondoGameState

const ECON_PATH := "res://data/layer1_economy.json"

var econ: Dictionary = {}
var tools: Array = []
var strata: Array = []
var relic_defs: Array = []
var nodes: Array = []
var nodes_by_id: Dictionary = {}
var branches: Dictionary = {}
var machine_rates: Dictionary = {}

var grains_per_sector: int = 1000000
var total_sectors: int = 5
var total_grains: int = 5000000

# Persistent player state (versioned schema v2, backwards-compatible with v1)
var current_sector: int = 0
var sector_sold: int = 0
var sold: int = 0
var coins: float = 0.0
var play_time: float = 0.0
var levels: Dictionary = {"mano": 1}
var found_relics: Array = [] # Array of fragment IDs ("frag_1" .. "frag_8")
var relic_seed: int = 42077
var lore_seen: bool = false
var lore_parallax_seen: bool = false
var lore_v8_seen: bool = false
var pyramid_exterior_freed: bool = false
var ending_completed: bool = false
var settings: Dictionary = {
	"audio": true,
	"haptics": true,
	"reduced_motion": false,
	"gravity_mode": 1,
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
	var lay: Dictionary = econ.get("layer", {})
	grains_per_sector = int(lay.get("grains_per_sector", 1000000))
	total_sectors = int(lay.get("total_sectors", 5))
	total_grains = int(lay.get("total_grains", grains_per_sector * total_sectors))
	tools = econ.get("tools", [])
	strata = econ.get("strata", [])
	relic_defs = econ.get("relic_fragments", [])
	nodes = econ.get("nodes", [])
	branches = econ.get("branches", {})
	machine_rates = econ.get("machine_rates", {})
	nodes_by_id.clear()
	for n in nodes:
		nodes_by_id[str(n["id"])] = n


func get_stratum_at(depth_frac: float) -> Dictionary:
	# Global depth across all 5 sectors (sector 0..4 maps naturally to strata 0..4!)
	var g_depth := clampf((float(current_sector) + clampf(depth_frac, 0.0, 1.0)) / float(maxi(1, total_sectors)), 0.0, 1.0)
	for s in strata:
		if g_depth <= float(s.get("max_depth", 1.0)):
			return s
	if strata.size() > 0:
		return strata[strata.size() - 1]
	return {"id": "gold_sand", "name_key": "STRATUM_0", "hardness": 1.0, "value_mult": 1.0, "color": "#EED397"}


func get_sector_relics(sector_idx: int, world_width: float, surface_y: float, world_height: float) -> Array:
	var out: Array = []
	var pile_h := maxf(200.0, world_height - surface_y)
	for i in range(relic_defs.size()):
		var rd: Dictionary = relic_defs[i]
		if int(rd.get("sector", 0)) != sector_idx:
			continue
		var rid := str(rd["id"])
		var rng := RandomNumberGenerator.new()
		rng.seed = int(relic_seed) + (i + 1) * 7919 + sector_idx * 104729
		var x := rng.randf_range(68.0, world_width - 68.0)
		var dmin := float(rd.get("depth_min", 0.15))
		var dmax := float(rd.get("depth_max", 0.80))
		var y := surface_y + pile_h * rng.randf_range(dmin, dmax)
		if sector_idx >= total_sectors - 1:
			y = minf(y, maxf(surface_y + 48.0, world_height - 375.0))
		out.append({
			"id": rid,
			"def": rd,
			"x": x,
			"y": y,
			"size": float(rd.get("size", 24.0)),
			"found": has_relic(rid),
			"uncovered": false,
		})
	return out


func has_relic(rid: String) -> bool:
	return found_relics.has(rid)


func collect_relic(rid: String) -> bool:
	if has_relic(rid):
		return false
	found_relics.append(rid)
	return true


func get_relic_bonuses() -> Dictionary:
	var b := {
		"radius_pct": 0.0,
		"hardness_red": 0.0,
		"value_pct": 0.0,
		"helper_pct": 0.0,
		"pulley_pct": 0.0,
		"gold_flat": 0.0,
		"deep_hardness_red": 0.0,
		"smelt_pct": 0.0,
	}
	for rd in relic_defs:
		if has_relic(str(rd["id"])):
			var st_key := str(rd.get("stat", ""))
			if b.has(st_key):
				b[st_key] = float(b[st_key]) + float(rd.get("bonus", 0.0))
	return b


func is_pyramid_uncovered() -> bool:
	return current_sector >= total_sectors - 1 and (pyramid_exterior_freed or sector_sold >= grains_per_sector)


func can_assemble_pyramid() -> bool:
	return is_pyramid_uncovered() and found_relics.size() >= relic_defs.size()


func advance_sector_if_ready() -> bool:
	if sector_sold >= grains_per_sector and current_sector < total_sectors - 1:
		current_sector += 1
		sector_sold = 0
		return true
	return false


func reset_progress() -> void:
	current_sector = 0
	sector_sold = 0
	sold = 0
	coins = 0.0
	play_time = 0.0
	levels = {"mano": 1}
	found_relics.clear()
	pyramid_exterior_freed = false
	ending_completed = false
	var r := RandomNumberGenerator.new()
	r.randomize()
	relic_seed = r.randi_range(1000, 999999)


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
	var rb := get_relic_bonuses()
	var t_idx := tool_index()
	var tool: Dictionary = tools[t_idx] if t_idx < tools.size() else {"id": "dito", "name_key": "TOOL_FINGER", "cap": 1, "rate": 1.8, "scoop_radius": 9.0, "push_radius": 7.0}
	var cap := int(round((float(tool["cap"]) + float(lv("grani"))) * (1.0 + 0.20 * float(lv("manico")))))
	var rate := float(tool["rate"]) * pow(1.15, float(lv("svelte")))
	var scoop_r := float(tool["scoop_radius"]) * (1.0 + float(rb["radius_pct"]))
	var value := (1.0 + 0.25 * float(lv("setaccio"))) * (1.0 + float(rb["value_pct"])) * (1.0 + float(rb["smelt_pct"]))
	var gold_p := 0.02 * float(lv("oro")) + float(rb["gold_flat"])
	var gold_x := 10.0 + 5.0 * float(lv("pepita"))
	var auto_throw := lv("auto") > 0
	var flight := 0.55 * pow(0.80, float(lv("fionda")))
	var serie_bonus := 0.12 * float(lv("serie"))

	var helper_mult := 1.0 + float(rb["helper_pct"])
	var ants := lv("formica")
	var ant_trip := 4.5 / ((1.0 + 0.25 * float(lv("zampe"))) * helper_mult)
	var ant_carry := 1 + lv("zaino")

	var mole_count := lv("talpa")
	var mole_gps := float(mole_count) * float(machine_rates.get("mole_base", 4.5)) * (1.0 + 0.45 * float(lv("artigli"))) * helper_mult

	var pulley_count := lv("carrucola")
	var pulley_speed := (1.0 + 0.35 * float(lv("carrucola_vel"))) * (1.0 + float(rb["pulley_pct"]))
	var pulley_cap := int(round(float(machine_rates.get("pulley_base", 10.0)) * (1.0 + 0.50 * float(lv("carrucola_sec")))))
	var pulley_trip := 3.6 / pulley_speed

	var conveyor_gps := float(lv("nastro")) * float(machine_rates.get("conveyor_per_lv", 24.0))
	var pump_gps := float(lv("pompa")) * float(machine_rates.get("pump_per_lv", 65.0))
	var excavator_gps := float(lv("escavatore")) * float(machine_rates.get("excavator_per_lv", 165.0))

	var jar_lv := lv("giara")
	var jar_caps: Array[int] = [0, 25, 75, 220, 650]
	var jar_cap: int = jar_caps[clampi(jar_lv, 0, jar_caps.size() - 1)]

	return {
		"tool_idx": t_idx,
		"tool_name_key": str(tool["name_key"]),
		"scoop_radius": scoop_r,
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
		"pulleys": pulley_count,
		"pulley_cap": pulley_cap,
		"pulley_trip": pulley_trip,
		"conveyor_gps": conveyor_gps,
		"pump_gps": pump_gps,
		"excavator_gps": excavator_gps,
		"machine_gps": conveyor_gps + pump_gps + excavator_gps,
		"hardness_red": float(rb["hardness_red"]),
		"deep_hardness_red": float(rb["deep_hardness_red"]),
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
		"grani": return "%d → %d granelli" % [st["cap"], st["cap"] + 1]
		"t1": return "%d → 12 granelli" % st["cap"]
		"t2": return "%d → 60 granelli" % st["cap"]
		"t3": return "%d → 280 granelli" % st["cap"]
		"t4": return "%d → 1.200 granelli" % st["cap"]
		"t5": return "%d → 5.000 granelli" % st["cap"]
		"manico": return "+%d%% → +%d%%" % [cur * 20, (cur + 1) * 20]
		"svelte": return "%.1f/s → %.1f/s" % [st["rate"], st["rate"] * 1.15]
		"auto": return "Manuale → Automatico"
		"fionda": return "%.2fs → %.2fs" % [st["flight"], st["flight"] * 0.80]
		"serie": return "+%d%% → +%d%%" % [cur * 12, (cur + 1) * 12]
		"setaccio": return "%.2f € → %.2f €" % [st["value"], st["value"] + 0.25]
		"oro": return "%d%% → %d%%" % [int(round(st["gold_p"] * 100.0)), int(round((st["gold_p"] + 0.02) * 100.0))]
		"pepita": return "×%d → ×%d" % [int(st["gold_x"]), int(st["gold_x"]) + 5]
		"formica": return "%d → %d" % [cur, cur + 1]
		"zampe": return "+%d%% → +%d%%" % [cur * 25, (cur + 1) * 25]
		"zaino": return "%d → %d" % [1 + cur, 2 + cur]
		"talpa": return "%d → %d" % [cur, cur + 1]
		"artigli": return "+%d%% → +%d%%" % [cur * 45, (cur + 1) * 45]
		"carrucola": return "%d → %d pareti" % [cur, cur + 1]
		"carrucola_vel": return "+%d%% → +%d%%" % [cur * 35, (cur + 1) * 35]
		"carrucola_sec": return "+%d%% → +%d%%" % [cur * 50, (cur + 1) * 50]
		"nastro": return "%.0f/s → %.0f/s" % [st["conveyor_gps"], st["conveyor_gps"] + float(machine_rates.get("conveyor_per_lv", 24.0))]
		"pompa": return "%.0f/s → %.0f/s" % [st["pump_gps"], st["pump_gps"] + float(machine_rates.get("pump_per_lv", 65.0))]
		"escavatore": return "%.0f/s → %.0f/s" % [st["excavator_gps"], st["excavator_gps"] + float(machine_rates.get("excavator_per_lv", 165.0))]
		"pennello": return "+%d%% → +%d%%" % [cur * 25, (cur + 1) * 25]
		"rilevatore": return "Liv. %d → Liv. %d" % [cur, cur + 1]
		"fortuna": return "+%d%% → +%d%%" % [cur * 8, (cur + 1) * 8]
	return ""


func to_dict() -> Dictionary:
	return {
		"schema_version": 2,
		"current_sector": current_sector,
		"sector_sold": sector_sold,
		"sold": sold,
		"coins": coins,
		"play_time": play_time,
		"levels": levels.duplicate(),
		"found_relics": found_relics.duplicate(),
		"relic_seed": relic_seed,
		"lore_seen": lore_seen,
		"lore_parallax_seen": lore_parallax_seen,
		"lore_v8_seen": lore_v8_seen,
		"pyramid_exterior_freed": pyramid_exterior_freed,
		"ending_completed": ending_completed,
		"settings": settings.duplicate(),
	}


func from_dict(d: Dictionary) -> void:
	if typeof(d) != TYPE_DICTIONARY:
		return
	current_sector = clampi(int(d.get("current_sector", 0)), 0, maxi(0, total_sectors - 1))
	sold = clampi(int(d.get("sold", 0)), 0, total_grains)
	sector_sold = clampi(int(d.get("sector_sold", sold % grains_per_sector)), 0, grains_per_sector)
	coins = maxf(0.0, float(d.get("coins", 0.0)))
	play_time = maxf(0.0, float(d.get("play_time", 0.0)))
	relic_seed = int(d.get("relic_seed", 42077))
	lore_seen = bool(d.get("lore_seen", false))
	lore_parallax_seen = bool(d.get("lore_parallax_seen", false))
	lore_v8_seen = bool(d.get("lore_v8_seen", false))
	pyramid_exterior_freed = bool(d.get("pyramid_exterior_freed", false))
	ending_completed = bool(d.get("ending_completed", false))
	var fr = d.get("found_relics", [])
	if typeof(fr) == TYPE_ARRAY:
		found_relics = fr.duplicate()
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
