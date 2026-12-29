extends SceneTree

func _init() -> void:
	var failures := 0

	# 1. Verify sandbox_config.json
	var f := FileAccess.open("res://data/sandbox_config.json", FileAccess.READ)
	if f == null:
		printerr("FAIL: cannot open sandbox_config.json")
		failures += 1
	else:
		var cfg = JSON.parse_string(f.get_as_text())
		if typeof(cfg) != TYPE_DICTIONARY or int(cfg.get("sandbox", {}).get("default_grains", 0)) != 1000000 or int(cfg.get("app", {}).get("build_number", 0)) != 6:
			printerr("FAIL: sandbox_config.json mismatch")
			failures += 1
		else:
			print("PASS: sandbox_config.json valid (build=6, default_grains=1000000)")

	# 2. Verify Italian localization
	TranslationServer.set_locale("it")
	var title := tr("APP_TITLE")
	var arch_name := tr("N_PENNELLO_NAME")
	var pulley_name := tr("N_CARRUCOLA_NAME")
	var grav_fmt := tr("DBG_GRAVITY") % [0.0, 1000.0]
	if title != "FONDO" or arch_name != "Pennello" or pulley_name != "Carrucola laterale" or not grav_fmt.contains("1000"):
		printerr("FAIL: localization check failed (%s, %s, %s, %s)" % [title, arch_name, pulley_name, grav_fmt])
		failures += 1
	else:
		print("PASS: Italian localization loaded (%s, %s, %s)" % [title, arch_name, pulley_name])

	# 3. Verify GameState, Economy, Pulleys & Relics
	var gs := FondoGameState.new()
	if gs.nodes.size() != 30 or gs.tools.size() != 6 or gs.relic_defs.size() != 8:
		printerr("FAIL: expected 30 nodes, 6 tools, 8 relics, got %d, %d, %d" % [gs.nodes.size(), gs.tools.size(), gs.relic_defs.size()])
		failures += 1
	else:
		gs.coins = 5000.0
		var bought := gs.buy("grani")
		var st := gs.get_stats()
		var first_relic_id := String(gs.relic_defs[0].get("id", ""))
		var collected := gs.collect_relic(first_relic_id)
		var rb := gs.get_relic_bonuses()
		if not bought or int(st["cap"]) != 2 or not collected or gs.found_relics.size() != 1 or float(rb.get("radius_pct", 0.0)) <= 0.0:
			printerr("FAIL: upgrade or relic collection check failed")
			failures += 1
		else:
			print("PASS: FondoGameState economy, 30 nodes, 6 tools & 8 relics (found=1)")

	# 4. Verify Atomic Save & Reload (schema v2)
	var test_save_path := "user://test_atomic_save_v2.json"
	gs.sold = 1234
	gs.current_sector = 1
	gs.sector_sold = 234
	gs.coins = 567.5
	gs.lore_seen = true
	gs.settings["haptics"] = false
	var saved := FondoSaveManager.save_atomic(gs, test_save_path)
	var gs2 := FondoGameState.new()
	var loaded := FondoSaveManager.load_state(gs2, test_save_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_save_path))
	if not saved or not loaded or gs2.sold != 1234 or gs2.current_sector != 1 or gs2.sector_sold != 234 or absf(gs2.coins - 567.5) > 0.01 or gs2.lv("grani") != 1 or gs2.found_relics.size() != 1 or not gs2.lore_seen or bool(gs2.settings["haptics"]) != false:
		printerr("FAIL: atomic save v2 round-trip mismatch")
		failures += 1
	else:
		print("PASS: FondoSaveManager atomic write & reload (schema v2)")

	# 5. Verify Updater tag parser
	var updater_script = load("res://scripts/updater.gd")
	if updater_script.parse_build_number("build-6") != 6 or updater_script.parse_build_number("v0.6.0-build.7") != 7:
		printerr("FAIL: updater parse_build_number failed")
		failures += 1
	else:
		print("PASS: updater tag parsing")

	# 6. Verify GDExtension SandSim + scoop_at + take_surface_grains + count_grains_in_rect
	if not ClassDB.class_exists(&"SandSim"):
		printerr("FAIL: GDExtension class SandSim not registered")
		failures += 1
	else:
		var sim = ClassDB.instantiate(&"SandSim")
		sim.init(10000, 432.0, 123, 500.0)
		sim.set_active_region(0.0, sim.get_world_height())
		var surf: float = sim.get_surface_y()
		var above_cnt: int = sim.count_grains_in_rect(100.0, 0.0, 300.0, maxf(1.0, surf - 20.0))
		var inside_cnt: int = sim.count_grains_in_rect(100.0, surf + 10.0, 300.0, surf + 60.0)
		var scooped: int = sim.scoop_at(Vector2(216.0, surf + 20.0), 15.0, 10)
		var surf_taken: int = sim.take_surface_grains(5)
		sim.step(1.0 / 60.0)
		var rem: int = sim.get_remaining_count()
		if above_cnt != 0 or inside_cnt <= 0 or scooped <= 0 or surf_taken != 5 or rem != 10000 - scooped - surf_taken:
			printerr("FAIL: SandSim check mismatch: above=%d inside=%d scooped=%d surf=%d rem=%d" % [above_cnt, inside_cnt, scooped, surf_taken, rem])
			failures += 1
		else:
			print("PASS: SandSim GDExtension (above=%d, inside=%d, scooped=%d, surface_taken=%d, rem=%d)" % [above_cnt, inside_cnt, scooped, surf_taken, rem])

	if failures > 0:
		printerr("%d HEADLESS TEST FAILURE(S)" % failures)
		quit(1)
	else:
		print("ALL HEADLESS TESTS PASSED")
		quit(0)
