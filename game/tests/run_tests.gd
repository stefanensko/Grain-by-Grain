extends SceneTree

func _initialize() -> void:
	var failures := 0

	# 1. Verify sandbox_config.json (Build 10)
	var f := FileAccess.open("res://data/sandbox_config.json", FileAccess.READ)
	if f == null:
		printerr("FAIL: cannot open sandbox_config.json")
		failures += 1
	else:
		var cfg = JSON.parse_string(f.get_as_text())
		if typeof(cfg) != TYPE_DICTIONARY or int(cfg.get("sandbox", {}).get("default_grains", 0)) != 1000000 or int(cfg.get("app", {}).get("build_number", 0)) != 10:
			printerr("FAIL: sandbox_config.json mismatch")
			failures += 1
		else:
			print("PASS: sandbox_config.json valid (build=10, default_grains=1000000)")

	# 2. Verify Italian localization (including Tutorial, Strato 2 gate, & Build 10 strings)
	TranslationServer.set_locale("it")
	var title := tr("APP_TITLE")
	var tut1 := tr("TUT_STEP_1")
	var tut_free := tr("TREE_FREE")
	var req_s := tr("TREE_REQ_STRATUM") % [2, tr("STRATUM_1")]
	var end4 := tr("END_4")
	if title != "FONDO" or tut1.length() < 20 or not tut_free.contains("GRATIS") or not req_s.contains("Strato 2") or not end4.contains("Custode"):
		printerr("FAIL: localization check failed (%s, %s, %s, %s)" % [title, tut_free, req_s, end4])
		failures += 1
	else:
		print("PASS: Italian localization loaded (%s, %s)" % [tut_free, req_s])

	# 3. Verify 7-Branch 102-Node Single-Level Tree, Free Tutorial Upgrade, Strato 2 Giara Gate, & Guardian Bonus
	var gs := FondoGameState.new()
	var non_unit_max := 0
	var branch_set := {}
	for n in gs.nodes:
		if int(n.get("max_level", 0)) != 1:
			non_unit_max += 1
		branch_set[str(n.get("branch", ""))] = true
	if gs.nodes.size() != 102 or non_unit_max != 0 or branch_set.size() != 7 or gs.tools.size() != 6 or gs.relic_defs.size() != 8:
		printerr("FAIL: branching tree mismatch: nodes=%d non_unit=%d branches=%d tools=%d relics=%d" % [gs.nodes.size(), non_unit_max, branch_set.size(), gs.tools.size(), gs.relic_defs.size()])
		failures += 1
	else:
		# Tutorial step 2 -> free purchase of svelte_1 advances tutorial_step to 3!
		gs.tutorial_step = 2
		var free_ok := gs.cost_of("svelte_1") == 0 and gs.buy("svelte_1") and gs.tutorial_step == 3
		gs.coins = 25000.0
		var b_g1 := gs.buy("grani_1") and gs.buy("grani_2")
		# giara_1 must be blocked at Strato 1 even with coins & parent unlocked, then buyable once Strato 2 is reached!
		var blocked_at_s1 := not gs.can_buy("giara_1")
		gs.register_stratum_reached(2)
		var bought_at_s2 := gs.buy("giara_1")
		# Test new Furnace & Geology branches (mantice_1, scalpello_1)
		var b_mant := gs.buy("mantice_1")
		var b_scal := gs.buy("scalpello_1")
		var st_pre := gs.get_stats()
		gs.ending_completed = true
		var st := gs.get_stats()
		var guardian_ok := float(st["value"]) > float(st_pre["value"]) * 1.24
		gs.ending_completed = false
		var collected := gs.collect_relic("frag_1")
		if not free_ok or not b_g1 or not blocked_at_s1 or not bought_at_s2 or not b_mant or not b_scal or not guardian_ok or not bool(st["has_jar"]) or int(st["jar_cap"]) != 45 or not collected:
			printerr("FAIL: branching progression / new branches / Guardian bonus check failed")
			failures += 1
		else:
			print("PASS: 102 single-level nodes across 7 branches, Furnace/Geo branches, Strato 2 Giara gate, & +25%% Guardian bonus verified")

	# 4. Verify Atomic Save v3 & Legacy v2 Multi-Level Migration
	var test_save_path := "user://test_atomic_save_v3.json"
	gs.sold = 1234
	gs.current_sector = 1
	gs.sector_sold = 234
	gs.coins = 567.5
	gs.lore_v8_seen = true
	var saved := FondoSaveManager.save_atomic(gs, test_save_path)
	var gs2 := FondoGameState.new()
	var loaded := FondoSaveManager.load_state(gs2, test_save_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_save_path))

	# Also test legacy v2 levels migration ("svelte": 3 -> svelte_1, svelte_2, svelte_3)
	var gs_leg := FondoGameState.new()
	gs_leg.from_dict({"sold": 500, "levels": {"mano": 1, "svelte": 3, "grani": 2}})
	if not saved or not loaded or gs2.max_stratum_reached != 2 or gs2.tutorial_step != 3 or gs2.lv("giara_1") != 1 or gs_leg.group_lv("svelte") != 3 or gs_leg.group_lv("grani") != 2:
		printerr("FAIL: save v3 round-trip or legacy migration mismatch")
		failures += 1
	else:
		print("PASS: FondoSaveManager schema v3 + legacy v2 branching migration")

	# 5. Verify Updater tag parser
	var updater_script = load("res://scripts/updater.gd")
	if updater_script.parse_build_number("build-10") != 10 or updater_script.parse_build_number("v0.10.0-build.10") != 10:
		printerr("FAIL: updater parse_build_number failed")
		failures += 1
	else:
		print("PASS: updater tag parsing (build-10)")

	# 6. Verify GDExtension SandSim + solid relic obstacles + local column surface + pyramid
	if not ClassDB.class_exists(&"SandSim"):
		printerr("FAIL: GDExtension class SandSim not registered")
		failures += 1
	else:
		var sim = ClassDB.instantiate(&"SandSim")
		sim.init(25000, 432.0, 123, 420.0)
		var wh: float = sim.get_world_height()
		var surf: float = sim.get_surface_y()
		var col_surf: float = sim.get_column_surface_y(104.0, 15.0)
		var obs := PackedFloat32Array([216.0, surf + 110.0, 22.0])
		sim.set_obstacles(obs, true)
		var inside_carved: int = sim.count_grains_in_rect(206.0, surf + 100.0, 226.0, surf + 120.0)
		var above_relic: int = sim.count_grains_in_rect(200.0, surf + 40.0, 232.0, surf + 85.0)
		sim.step(1.0 / 60.0)
		if inside_carved != 0 or above_relic <= 0 or absf(col_surf - surf) > 12.0:
			printerr("FAIL: SandSim obstacle/column check mismatch: carved=%d above=%d col_surf=%.1f surf=%.1f" % [inside_carved, above_relic, col_surf, surf])
			failures += 1
		else:
			print("PASS: SandSim solid relic pocket carved (inside=%d, above=%d, col_surf=%.1f)" % [inside_carved, above_relic, col_surf])

	# 7. Verify Full-Screen UI Overlays + World-Space 3D Furnace instantiation
	var ui_parent := Control.new()
	root.add_child(ui_parent)
	ui_parent.size = Vector2(1080, 2400)
	var tree_ui := FondoTreeOverlay.new()
	ui_parent.add_child(tree_ui)
	tree_ui.setup(gs, {}, 48.0, 36.0)
	var relic_ui := FondoRelicChamber.new()
	ui_parent.add_child(relic_ui)
	relic_ui.setup(gs, 48.0, 36.0)
	var par_ui := FondoEndingParallax.new()
	ui_parent.add_child(par_ui)
	par_ui.setup(48.0, 36.0)
	var f3d := FondoFurnace3D.new()
	root.add_child(f3d)
	f3d.setup(432.0, 420.0)
	f3d.trigger_burn(25)
	await process_frame
	if tree_ui.size != Vector2(1080, 2400) or relic_ui.size != Vector2(1080, 2400) or par_ui.size != Vector2(1080, 2400):
		printerr("FAIL: UI full-screen size mismatch: tree=%s relic=%s parallax=%s" % [str(tree_ui.size), str(relic_ui.size), str(par_ui.size)])
		failures += 1
	else:
		print("PASS: Full-screen UI layouts (1080x2400) & FondoFurnace3D verified")
	f3d.free()
	ui_parent.free()

	if failures > 0:
		printerr("%d HEADLESS TEST FAILURE(S)" % failures)
		quit(1)
	else:
		print("ALL HEADLESS TESTS PASSED")
		quit(0)
