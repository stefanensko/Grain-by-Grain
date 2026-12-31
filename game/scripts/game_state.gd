extends RefCounted
class_name FondoGameState

const ECON_PATH := "res://data/layer1_economy.json"
const ROMAN := ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII"]

var econ: Dictionary = {}
var tools: Array = []
var strata: Array = []
var relic_defs: Array = []
var nodes: Array = []
var nodes_by_id: Dictionary = {}
var group_max_tier: Dictionary = {}
var branches: Dictionary = {}
var machine_rates: Dictionary = {}

var grains_per_sector: int = 1000000
var total_sectors: int = 5
var total_grains: int = 5000000

# Persistent player state (versioned schema v3, backwards-compatible with v1 & v2)
var current_sector: int = 0
var sector_sold: int = 0
var sold: int = 0
var coins: float = 0.0
var play_time: float = 0.0
var levels: Dictionary = {"mano": 1}
var found_relics: Array = [] # Array of fragment IDs ("frag_1" .. "frag_8")
var relic_seed: int = 42077
var max_stratum_reached: int = 1 # 1..5 (Strato 2 unlocks Giara!)
var tutorial_step: int = 0 # 0: hold & scoop, 1: drag to 3D Furnace, 2: free speed upgrade in Tree, 3: done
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
	group_max_tier.clear()
	for n in nodes:
		var nid := str(n["id"])
		nodes_by_id[nid] = n
		var grp := str(n.get("group", nid))
		var tier := int(n.get("tier", 0))
		if tier > int(group_max_tier.get(grp, 0)):
			group_max_tier[grp] = tier


func get_stratum_index_at(depth_frac: float) -> int:
	var d := clampf(depth_frac, 0.0, 1.0)
	for i in range(strata.size()):
		if d <= float(strata[i].get("max_depth", 1.0)):
			return i
	return maxi(0, strata.size() - 1)


func get_stratum_at(depth_frac: float) -> Dictionary:
	var idx := get_stratum_index_at(depth_frac)
	if idx < strata.size():
		var s: Dictionary = strata[idx].duplicate()
		# Deeper sectors scale hardness & value further while matching the 5 visual strata 1:1
		s["stratum_num"] = idx + 1
		s["hardness"] = float(s.get("hardness", 1.0)) * (1.0 + 0.16 * float(current_sector))
		s["value_mult"] = float(s.get("value_mult", 1.0)) * (1.0 + 0.12 * float(current_sector))
		return s
	return {"id": "gold_sand", "name_key": "STRATUM_0", "stratum_num": 1, "hardness": 1.0, "value_mult": 1.0, "color": "#EED397"}


func register_stratum_reached(stratum_num: int) -> bool:
	if stratum_num > max_stratum_reached:
		max_stratum_reached = clampi(stratum_num, 1, 5)
		return true
	return false


func get_sector_relics(sector_idx: int, world_width: float, surface_y: float, world_height: float) -> Array:
	var out: Array = []
	var pile_h := maxf(220.0, world_height - surface_y)
	for i in range(relic_defs.size()):
		var rd: Dictionary = relic_defs[i]
		if int(rd.get("sector", 0)) != sector_idx:
			continue
		var rid := str(rd["id"])
		var rng := RandomNumberGenerator.new()
		rng.seed = int(relic_seed) + (i + 1) * 7919 + sector_idx * 104729
		var x := rng.randf_range(96.0, world_width - 96.0)
		if i == 0:
			# Keep first relic comfortably centered right in the player's opening view of Strato 1!
			x = rng.randf_range(world_width * 0.34, world_width * 0.72)
		var dmin := float(rd.get("depth_min", 0.08))
		var dmax := float(rd.get("depth_max", 0.45))
		var y := surface_y + pile_h * rng.randf_range(dmin, dmax)
		if i == 0:
			# Guarantee frag_1 is visible on the very first screen inside Strato 1 (golden sand), ~95-140 units below top!
			y = surface_y + minf(pile_h * 0.30, rng.randf_range(95.0, 140.0))
		if sector_idx >= total_sectors - 1:
			y = minf(y, maxf(surface_y + 52.0, world_height - 375.0))
		out.append({
			"id": rid,
			"wedge_idx": i,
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
		if current_sector >= 1 and max_stratum_reached < 2:
			max_stratum_reached = 2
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
	max_stratum_reached = 1
	tutorial_step = 0
	pyramid_exterior_freed = false
	ending_completed = false
	var r := RandomNumberGenerator.new()
	r.randomize()
	relic_seed = r.randi_range(1000, 999999)


func lv(id: String) -> int:
	return int(levels.get(id, 0))


func group_lv(group_name: String) -> int:
	var total := 0
	for n in nodes:
		if str(n.get("group", "")) == group_name and lv(str(n["id"])) > 0:
			total += lv(str(n["id"]))
	return total


func node_display_name(node_id: String) -> String:
	if not nodes_by_id.has(node_id):
		return node_id
	var n: Dictionary = nodes_by_id[node_id]
	var base := tr(str(n.get("name_key", node_id)))
	var tier := int(n.get("tier", 0))
	var grp := str(n.get("group", node_id))
	if tier > 0 and int(group_max_tier.get(grp, 0)) > 1 and tier < ROMAN.size():
		return "%s %s" % [base, ROMAN[tier]]
	return base


func tool_index() -> int:
	var idx := 0
	var ids := ["t1", "t2", "t3", "t4", "t5"]
	for i in range(ids.size()):
		if lv(ids[i]) > 0:
			idx = i + 1
	return mini(idx, maxi(0, tools.size() - 1))


func get_stats() -> Dictionary:
	var rb := get_relic_bonuses()
	var bussola_mult := 1.0 + 0.10 * float(group_lv("bussola"))
	var t_idx := tool_index()
	var tool: Dictionary = tools[t_idx] if t_idx < tools.size() else {"id": "dito", "name_key": "TOOL_FINGER", "cap": 1, "rate": 2.2, "scoop_radius": 10.0, "push_radius": 7.0}

	var grani_lv := group_lv("grani")
	var manico_lv := group_lv("manico")
	var svelte_lv := group_lv("svelte")
	var risalita_lv := group_lv("risalita")
	var serie_lv := group_lv("serie")
	var mantice_lv := group_lv("mantice")
	var crogiolo_lv := group_lv("crogiolo")
	var scorie_lv := group_lv("scorie")
	var scalpello_lv := group_lv("scalpello")
	var vena_lv := group_lv("vena")
	var risonanza_lv := group_lv("risonanza")
	var setaccio_lv := group_lv("setaccio")
	var oro_lv := group_lv("oro")
	var pepita_lv := group_lv("pepita")
	var mercato_lv := group_lv("mercato")
	var formica_lv := group_lv("formica")
	var zampe_lv := group_lv("zampe")
	var zaino_lv := group_lv("zaino")
	var talpa_lv := group_lv("talpa")
	var artigli_lv := group_lv("artigli")
	var carr_lv := group_lv("carrucola")
	var carr_vel_lv := group_lv("carrucola_vel")
	var carr_sec_lv := group_lv("carrucola_sec")
	var nastro_lv := group_lv("nastro")
	var pompa_lv := group_lv("pompa")
	var escav_lv := group_lv("escavatore")
	var pennello_lv := group_lv("pennello")
	var rilev_lv := group_lv("rilevatore")
	var fortuna_lv := group_lv("fortuna")
	var jar_lv := group_lv("giara")

	var cap := int(round((float(tool["cap"]) + float(grani_lv)) * (1.0 + 0.25 * float(manico_lv))))
	var rate := float(tool["rate"]) * pow(1.22, float(svelte_lv))
	var scoop_r := float(tool["scoop_radius"]) * (1.0 + float(rb["radius_pct"]) * bussola_mult) * (1.0 + 0.12 * float(risonanza_lv))
	var guardian_mult := 1.25 if ending_completed else 1.0
	var value := (1.0 + 0.35 * float(setaccio_lv)) * (1.0 + 0.18 * float(mantice_lv)) * (1.0 + 0.25 * float(mercato_lv)) * (1.0 + float(rb["value_pct"]) * bussola_mult) * (1.0 + float(rb["smelt_pct"]) * bussola_mult) * guardian_mult
	var gold_p := 0.025 * float(oro_lv) + 0.02 * float(scorie_lv) + float(rb["gold_flat"]) * bussola_mult
	var gold_x := 10.0 + 6.0 * float(pepita_lv)
	var flight := 0.48 * pow(0.82, float(risalita_lv))
	var ascent_speed := 1550.0 * (1.0 + 0.38 * float(risalita_lv))
	var serie_bonus := 0.16 * float(serie_lv)
	var crucible_bonus := 0.12 * float(crogiolo_lv)
	var deep_vein_bonus := 0.15 * float(vena_lv)

	var helper_mult := 1.0 + float(rb["helper_pct"]) * bussola_mult
	var ant_trip := 3.8 / ((1.0 + 0.32 * float(zampe_lv)) * helper_mult)
	var ant_carry := 1 + zaino_lv * 2

	var mole_gps := float(talpa_lv) * float(machine_rates.get("mole_base", 5.0)) * (1.0 + 0.55 * float(artigli_lv)) * helper_mult

	var pulley_speed := (1.0 + 0.45 * float(carr_vel_lv)) * (1.0 + float(rb["pulley_pct"]) * bussola_mult)
	var pulley_cap := int(round(float(machine_rates.get("pulley_base", 12.0)) * (1.0 + 0.65 * float(carr_sec_lv))))
	var pulley_trip := 3.2 / pulley_speed

	var conveyor_gps := float(nastro_lv) * float(machine_rates.get("conveyor_per_lv", 42.0))
	var pump_gps := float(pompa_lv) * float(machine_rates.get("pump_per_lv", 120.0))
	var excavator_gps := float(escav_lv) * float(machine_rates.get("excavator_per_lv", 340.0))

	var jar_caps: Array[int] = [0, 45, 160, 550, 2000]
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
		"auto_throw": false,
		"flight": flight,
		"ascent_speed": ascent_speed,
		"serie_bonus": serie_bonus,
		"crucible_bonus": crucible_bonus,
		"deep_vein_bonus": deep_vein_bonus,
		"ants": formica_lv,
		"ant_trip": ant_trip,
		"ant_carry": ant_carry,
		"moles": talpa_lv,
		"mole_gps": mole_gps,
		"pulleys": carr_lv,
		"pulley_cap": pulley_cap,
		"pulley_trip": pulley_trip,
		"conveyor_gps": conveyor_gps,
		"pump_gps": pump_gps,
		"excavator_gps": excavator_gps,
		"machine_gps": conveyor_gps + pump_gps + excavator_gps,
		"hardness_red": float(rb["hardness_red"]) * bussola_mult + 0.09 * float(scalpello_lv),
		"deep_hardness_red": float(rb["deep_hardness_red"]) * bussola_mult,
		"brush_mult": 1.0 + 0.30 * float(pennello_lv),
		"detector_lv": rilev_lv,
		"luck_bonus": 0.10 * float(fortuna_lv),
	}


func cost_of(node_id: String) -> int:
	if not nodes_by_id.has(node_id):
		return 999999999
	var n: Dictionary = nodes_by_id[node_id]
	return int(round(float(n["base_cost"]) * pow(float(n["cost_mul"]), float(lv(node_id)))))


func required_stratum(node_id: String) -> int:
	if not nodes_by_id.has(node_id):
		return 1
	return int(nodes_by_id[node_id].get("req_stratum", 1))


func is_stratum_met(node_id: String) -> bool:
	return max_stratum_reached >= required_stratum(node_id)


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
	if node_id == "svelte_1" and tutorial_step < 2 and sold < 1:
		return false
	return is_unlocked(node_id) and is_stratum_met(node_id) and not is_maxed(node_id) and coins >= float(cost_of(node_id))


func buy(node_id: String) -> bool:
	if not can_buy(node_id):
		return false
	coins -= float(cost_of(node_id))
	levels[node_id] = lv(node_id) + 1
	if node_id == "svelte_1" and tutorial_step == 2:
		tutorial_step = 3
	return true


func count_affordable() -> int:
	var c := 0
	for n in nodes:
		if can_buy(str(n["id"])):
			c += 1
	return c


func preview_before_after(node_id: String) -> String:
	if not nodes_by_id.has(node_id):
		return ""
	var grp := str(nodes_by_id[node_id].get("group", node_id))
	var cur := group_lv(grp)
	var st := get_stats()
	match grp:
		"giara":
			var caps: Array[int] = [0, 45, 160, 550, 2000]
			var c0 := caps[clampi(cur, 0, caps.size() - 1)]
			var c1 := caps[clampi(cur + 1, 0, caps.size() - 1)]
			return ("Sblocca Giara (%d granelli)" % c1) if cur == 0 else ("%d → %d granelli" % [c0, c1])
		"grani": return "%d → %d granelli" % [st["cap"], st["cap"] + 1]
		"t1": return "%d → 12 granelli" % st["cap"]
		"t2": return "%d → 55 granelli" % st["cap"]
		"t3": return "%d → 240 granelli" % st["cap"]
		"t4": return "%d → 1.050 granelli" % st["cap"]
		"t5": return "%d → 4.200 granelli" % st["cap"]
		"manico": return "+%d%% → +%d%% capienza" % [cur * 25, (cur + 1) * 25]
		"svelte": return "%.1f/s → %.1f/s" % [st["rate"], st["rate"] * 1.22]
		"risalita": return "+%d%% → +%d%% risalita pozzo" % [cur * 38, (cur + 1) * 38]
		"serie": return "+%d%% → +%d%% serie" % [cur * 16, (cur + 1) * 16]
		"mantice": return "+%d%% → +%d%% fusione Fornace" % [cur * 18, (cur + 1) * 18]
		"crogiolo": return "+%d%% → +%d%% carico pieno" % [cur * 12, (cur + 1) * 12]
		"scorie": return "+%d%% → +%d%% oro in Fornace" % [cur * 2, (cur + 1) * 2]
		"scalpello": return "−%d%% → −%d%% durezza" % [cur * 9, (cur + 1) * 9]
		"vena": return "+%d%% → +%d%% strati profondi" % [cur * 15, (cur + 1) * 15]
		"risonanza": return "+%d%% → +%d%% raggio scavo" % [cur * 12, (cur + 1) * 12]
		"setaccio": return "%.2f € → %.2f €" % [st["value"], st["value"] + 0.35]
		"oro": return "%.1f%% → %.1f%%" % [st["gold_p"] * 100.0, (st["gold_p"] + 0.025) * 100.0]
		"pepita": return "×%d → ×%d" % [int(st["gold_x"]), int(st["gold_x"]) + 6]
		"mercato": return "+%d%% → +%d%% monete globali" % [cur * 25, (cur + 1) * 25]
		"formica": return "%d → %d formiche" % [cur, cur + 1]
		"zampe": return "+%d%% → +%d%% velocità" % [cur * 32, (cur + 1) * 32]
		"zaino": return "%d → %d granelli/viaggio" % [1 + cur * 2, 1 + (cur + 1) * 2]
		"talpa": return "%d → %d talpe" % [cur, cur + 1]
		"artigli": return "+%d%% → +%d%% scavo" % [cur * 55, (cur + 1) * 55]
		"carrucola": return "%d → %d pareti" % [cur, cur + 1]
		"carrucola_vel": return "+%d%% → +%d%% argano" % [cur * 45, (cur + 1) * 45]
		"carrucola_sec": return "+%d%% → +%d%% secchio" % [cur * 65, (cur + 1) * 65]
		"nastro": return "%.0f/s → %.0f/s" % [st["conveyor_gps"], st["conveyor_gps"] + float(machine_rates.get("conveyor_per_lv", 42.0))]
		"pompa": return "%.0f/s → %.0f/s" % [st["pump_gps"], st["pump_gps"] + float(machine_rates.get("pump_per_lv", 120.0))]
		"escavatore": return "%.0f/s → %.0f/s" % [st["excavator_gps"], st["excavator_gps"] + float(machine_rates.get("excavator_per_lv", 340.0))]
		"pennello": return "+%d%% → +%d%%" % [cur * 30, (cur + 1) * 30]
		"rilevatore": return "Liv. %d → Liv. %d" % [cur, cur + 1]
		"fortuna": return "+%d%% → +%d%%" % [cur * 10, (cur + 1) * 10]
		"bussola": return "+%d%% → +%d%% poteri Reliquie" % [cur * 10, (cur + 1) * 10]
	return ""


func to_dict() -> Dictionary:
	return {
		"schema_version": 3,
		"current_sector": current_sector,
		"sector_sold": sector_sold,
		"sold": sold,
		"coins": coins,
		"play_time": play_time,
		"levels": levels.duplicate(),
		"found_relics": found_relics.duplicate(),
		"relic_seed": relic_seed,
		"max_stratum_reached": max_stratum_reached,
		"tutorial_step": tutorial_step,
		"lore_seen": lore_seen,
		"lore_parallax_seen": lore_parallax_seen,
		"lore_v8_seen": lore_v8_seen,
		"pyramid_exterior_freed": pyramid_exterior_freed,
		"ending_completed": ending_completed,
		"settings": settings.duplicate(),
	}


func _migrate_legacy_levels() -> void:
	# Seamless migration from Build #1-#8 multi-level keys ("svelte": 3 -> "svelte_1": 1, "svelte_2": 1, "svelte_3": 1)
	var legacy_groups := [
		"grani", "giara", "manico", "svelte", "serie", "setaccio", "oro", "pepita",
		"formica", "zampe", "zaino", "talpa", "artigli", "carrucola",
		"nastro", "pompa", "escavatore", "pennello", "rilevatore", "fortuna"
	]
	for grp in legacy_groups:
		if levels.has(grp) and not nodes_by_id.has(grp):
			var old_lv := int(levels[grp])
			levels.erase(grp)
			for k in range(1, old_lv + 1):
				var target_id := "%s_%d" % [grp, k]
				if nodes_by_id.has(target_id):
					levels[target_id] = 1
	if levels.has("fionda"):
		var flv := int(levels["fionda"])
		levels.erase("fionda")
		for k in range(1, flv + 1):
			var rid := "risalita_%d" % k
			if nodes_by_id.has(rid):
				levels[rid] = 1
	if levels.has("carrucola_vel"):
		if int(levels["carrucola_vel"]) > 0 and nodes_by_id.has("carr_vel_1"):
			levels["carr_vel_1"] = 1
		levels.erase("carrucola_vel")
	if levels.has("carrucola_sec"):
		if int(levels["carrucola_sec"]) > 0 and nodes_by_id.has("carr_sec_1"):
			levels["carr_sec_1"] = 1
		levels.erase("carrucola_sec")


func from_dict(d: Dictionary) -> void:
	if typeof(d) != TYPE_DICTIONARY:
		return
	current_sector = clampi(int(d.get("current_sector", 0)), 0, maxi(0, total_sectors - 1))
	sold = clampi(int(d.get("sold", 0)), 0, total_grains)
	sector_sold = clampi(int(d.get("sector_sold", sold % grains_per_sector)), 0, grains_per_sector)
	coins = maxf(0.0, float(d.get("coins", 0.0)))
	play_time = maxf(0.0, float(d.get("play_time", 0.0)))
	relic_seed = int(d.get("relic_seed", 42077))
	max_stratum_reached = clampi(int(d.get("max_stratum_reached", 2 if (current_sector > 0 or sold >= 160000) else 1)), 1, 5)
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
	_migrate_legacy_levels()
	if d.has("tutorial_step"):
		tutorial_step = clampi(int(d.get("tutorial_step", 0)), 0, 3)
	else:
		# Existing players with progress skip tutorial only if they already sold sand & upgraded speed
		tutorial_step = 3 if (sold > 20 and group_lv("svelte") > 0) else 0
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
