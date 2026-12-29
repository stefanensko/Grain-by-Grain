extends SceneTree

func _init() -> void:
	var failures := 0

	# 1. Verify sandbox_config.json loads and contains 1,000,000 default grains
	var f := FileAccess.open("res://data/sandbox_config.json", FileAccess.READ)
	if f == null:
		printerr("FAIL: cannot open sandbox_config.json")
		failures += 1
	else:
		var cfg = JSON.parse_string(f.get_as_text())
		if typeof(cfg) != TYPE_DICTIONARY or int(cfg.get("sandbox", {}).get("default_grains", 0)) != 1000000:
			printerr("FAIL: default_grains is not 1000000")
			failures += 1
		else:
			print("PASS: sandbox_config.json valid (default_grains=1000000)")

	# 2. Verify Italian localization loads
	TranslationServer.set_locale("it")
	var title := tr("APP_TITLE")
	if title == "APP_TITLE" or title.is_empty():
		printerr("FAIL: Italian localization not loaded (got '%s')" % title)
		failures += 1
	else:
		print("PASS: localization loaded (%s)" % title)

	# 3. Verify Updater version tag parser
	var updater_script = load("res://scripts/updater.gd")
	if updater_script.parse_build_number("build-42") != 42 or updater_script.parse_build_number("v0.1.0-build.7") != 7:
		printerr("FAIL: updater parse_build_number failed")
		failures += 1
	else:
		print("PASS: updater tag parsing")

	# 4. Verify GDExtension SandSim class loads and runs
	if not ClassDB.class_exists(&"SandSim"):
		printerr("FAIL: GDExtension class SandSim not registered")
		failures += 1
	else:
		var sim = ClassDB.instantiate(&"SandSim")
		sim.init(10000, 432.0, 123, 500.0)
		sim.set_active_region(0.0, sim.get_world_height())
		sim.step(1.0 / 60.0)
		var vis: int = sim.collect_visible(0.0, sim.get_world_height(), 20000)
		var buf: PackedFloat32Array = sim.get_buffer()
		var st: Dictionary = sim.get_stats()
		if int(st.get("total", 0)) != 10000 or vis != 10000 or buf.size() != 20000 * 12:
			printerr("FAIL: SandSim stats/buffer mismatch: total=%s vis=%d buf=%d" % [str(st.get("total")), vis, buf.size()])
			failures += 1
		else:
			print("PASS: SandSim GDExtension (total=10000, vis=%d, mem=%.2f MB)" % [vis, float(st.get("memory_mb", 0.0))])

	if failures > 0:
		printerr("%d HEADLESS TEST FAILURE(S)" % failures)
		quit(1)
	else:
		print("ALL HEADLESS TESTS PASSED")
		quit(0)
