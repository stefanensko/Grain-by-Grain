extends Node2D

enum InteractMode { PICK, PUSH }
enum GravityMode { TILT, DOWN, LEFT, RIGHT, UP }

const CONFIG_PATH := "res://data/sandbox_config.json"

var _cfg: Dictionary = {}
var _sim: SandSim
var _multimesh_node: MultiMeshInstance2D
var _multimesh: MultiMesh
var _shader_mat: ShaderMaterial
var _camera: Camera2D
var _updater: FondoUpdater

var _world_width: float = 432.0
var _world_height: float = 12000.0
var _headroom: float = 1000.0
var _max_instances: int = 120000
var _pick_radius: float = 10.0
var _push_radius: float = 24.0
var _gravity_mag: float = 1000.0

var _grain_presets: Array = [10000, 100000, 500000, 1000000]
var _preset_idx: int = 3
var _awake_budgets: Array = [5000, 10000]
var _budget_idx: int = 0
var _mode: int = InteractMode.PICK
var _gravity_mode: int = GravityMode.TILT
var _smooth_gravity: Vector2 = Vector2(0.0, 1000.0)

# Touch tracking (single-finger interact, two-finger scroll)
var _touches: Dictionary = {}
var _primary_touch: int = -1
var _last_world_pos: Vector2 = Vector2.ZERO
var _touch_vel: Vector2 = Vector2.ZERO
var _scroll_prev_y: float = 0.0
var _cam_y: float = 0.0

# UI nodes
var _canvas: CanvasLayer
var _debug_panel: PanelContainer
var _debug_label: Label
var _depth_label: Label
var _depth_slider: VSlider
var _mode_btn: Button
var _grav_btn: Button
var _grains_btn: Button
var _budget_btn: Button
var _update_panel: PanelContainer
var _update_label: Label
var _update_install_btn: Button
var _update_dismiss_btn: Button
var _slider_dragging: bool = false
var _debug_visible: bool = true
var _hud_timer: float = 0.0


func _ready() -> void:
	TranslationServer.set_locale("it")
	_load_config()
	_setup_world_nodes()
	_setup_ui()
	_init_simulation(_grain_presets[_preset_idx])
	_setup_updater()
	get_viewport().size_changed.connect(_update_camera_fit)
	_update_camera_fit()


func _load_config() -> void:
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			_cfg = parsed
	var sb: Dictionary = _cfg.get("sandbox", {})
	_world_width = float(sb.get("world_width", 432.0))
	_headroom = float(sb.get("headroom", 1000.0))
	_max_instances = int(sb.get("max_visible_instances", 120000))
	_pick_radius = float(sb.get("pick_radius", 10.0))
	_push_radius = float(sb.get("push_radius", 24.0))
	_gravity_mag = float(sb.get("gravity_magnitude", 1000.0))
	var presets = sb.get("grain_presets", [10000, 100000, 500000, 1000000])
	if typeof(presets) == TYPE_ARRAY and presets.size() > 0:
		_grain_presets = presets
	var def_grains := int(sb.get("default_grains", 1000000))
	_preset_idx = _grain_presets.find(def_grains)
	if _preset_idx < 0:
		_preset_idx = _grain_presets.size() - 1


func _setup_world_nodes() -> void:
	_camera = Camera2D.new()
	_camera.enabled = true
	add_child(_camera)

	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_2D
	_multimesh.use_colors = false
	_multimesh.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_multimesh.mesh = quad
	_multimesh.instance_count = _max_instances
	_multimesh.visible_instance_count = 0

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = load("res://shaders/grain.gdshader")

	_multimesh_node = MultiMeshInstance2D.new()
	_multimesh_node.multimesh = _multimesh
	_multimesh_node.material = _shader_mat
	add_child(_multimesh_node)

	_sim = SandSim.new()


func _init_simulation(grain_count: int) -> void:
	var sb: Dictionary = _cfg.get("sandbox", {})
	var seed_val := int(sb.get("default_seed", 202601))
	_sim.init(grain_count, _world_width, seed_val, _headroom)
	_sim.set_awake_budget(int(_awake_budgets[_budget_idx]))
	_world_height = _sim.get_world_height()
	_shader_mat.set_shader_parameter("surface_y", _sim.get_surface_y())
	_shader_mat.set_shader_parameter("world_height", _world_height)
	_cam_y = _sim.get_surface_y() + 180.0
	_clamp_camera()
	_update_button_labels()
	queue_redraw()


func _make_pill_style(bg_hex: String, radius: int = 18) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(bg_hex)
	st.set_corner_radius_all(radius)
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	return st


func _setup_ui() -> void:
	var theme_cfg: Dictionary = _cfg.get("theme", {})
	var surface_hex := str(theme_cfg.get("surface", "#2E2620"))
	var container_hex := str(theme_cfg.get("surface_container", "#3A3028"))
	var primary_hex := str(theme_cfg.get("primary", "#E5A95C"))
	var on_primary_hex := str(theme_cfg.get("on_primary", "#261808"))
	var text_hex := str(theme_cfg.get("text_primary", "#F5ECE2"))
	var rad := int(theme_cfg.get("corner_radius", 18))

	_canvas = CanvasLayer.new()
	add_child(_canvas)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(root)

	# Compute safe area padding
	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	var top_pad: float = 48.0
	var bot_pad: float = 40.0
	if win_size.y > 0 and safe.size.y > 0:
		var scale_y := 2400.0 / float(win_size.y)
		top_pad = maxf(36.0, float(safe.position.y) * scale_y + 16.0)
		bot_pad = maxf(36.0, float(win_size.y - (safe.position.y + safe.size.y)) * scale_y + 16.0)

	# Top-left Debug Panel
	_debug_panel = PanelContainer.new()
	_debug_panel.add_theme_stylebox_override("panel", _make_pill_style(surface_hex + "DD", rad))
	_debug_panel.position = Vector2(24, top_pad)
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_debug_panel)

	var dbg_vbox := VBoxContainer.new()
	_debug_panel.add_child(dbg_vbox)

	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 24)
	_debug_label.add_theme_color_override("font_color", Color(text_hex))
	dbg_vbox.add_child(_debug_label)

	_budget_btn = Button.new()
	_budget_btn.add_theme_font_size_override("font_size", 22)
	_budget_btn.add_theme_stylebox_override("normal", _make_pill_style(container_hex, 12))
	_budget_btn.add_theme_color_override("font_color", Color(text_hex))
	_budget_btn.pressed.connect(_on_toggle_budget)
	dbg_vbox.add_child(_budget_btn)

	# Top-right Depth Pill
	var depth_panel := PanelContainer.new()
	depth_panel.add_theme_stylebox_override("panel", _make_pill_style(surface_hex + "DD", rad))
	depth_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	depth_panel.offset_left = -280
	depth_panel.offset_right = -24
	depth_panel.offset_top = top_pad
	depth_panel.offset_bottom = top_pad + 68
	root.add_child(depth_panel)

	_depth_label = Label.new()
	_depth_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_depth_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_depth_label.add_theme_font_size_override("font_size", 26)
	_depth_label.add_theme_color_override("font_color", Color(primary_hex))
	depth_panel.add_child(_depth_label)

	# Right-edge vertical depth scrollbar (one-handed scrolling)
	_depth_slider = VSlider.new()
	_depth_slider.min_value = 0.0
	_depth_slider.max_value = 1.0
	_depth_slider.step = 0.0005
	_depth_slider.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_depth_slider.offset_left = -64
	_depth_slider.offset_right = -12
	_depth_slider.offset_top = top_pad + 100
	_depth_slider.offset_bottom = -(bot_pad + 180)
	_depth_slider.drag_started.connect(func(): _slider_dragging = true)
	_depth_slider.drag_ended.connect(func(_changed): _slider_dragging = false)
	_depth_slider.value_changed.connect(_on_depth_slider_changed)
	root.add_child(_depth_slider)

	# In-app Updater Banner (hidden until needed)
	_update_panel = PanelContainer.new()
	_update_panel.visible = false
	_update_panel.add_theme_stylebox_override("panel", _make_pill_style(container_hex + "F2", rad))
	_update_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_update_panel.offset_left = 24
	_update_panel.offset_right = -24
	_update_panel.offset_top = top_pad + 230
	_update_panel.offset_bottom = top_pad + 340
	root.add_child(_update_panel)

	var upd_hbox := HBoxContainer.new()
	upd_hbox.add_theme_constant_override("separation", 12)
	_update_panel.add_child(upd_hbox)

	_update_label = Label.new()
	_update_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_label.add_theme_font_size_override("font_size", 24)
	_update_label.add_theme_color_override("font_color", Color(text_hex))
	upd_hbox.add_child(_update_label)

	_update_install_btn = Button.new()
	_update_install_btn.visible = false
	_update_install_btn.text = tr("UPD_BTN_INSTALL")
	_update_install_btn.add_theme_font_size_override("font_size", 24)
	_update_install_btn.add_theme_stylebox_override("normal", _make_pill_style(primary_hex, 14))
	_update_install_btn.add_theme_color_override("font_color", Color(on_primary_hex))
	_update_install_btn.pressed.connect(func(): _updater.trigger_install())
	upd_hbox.add_child(_update_install_btn)

	_update_dismiss_btn = Button.new()
	_update_dismiss_btn.text = "✕"
	_update_dismiss_btn.add_theme_font_size_override("font_size", 24)
	_update_dismiss_btn.add_theme_stylebox_override("normal", _make_pill_style(surface_hex, 14))
	_update_dismiss_btn.add_theme_color_override("font_color", Color(text_hex))
	_update_dismiss_btn.pressed.connect(func(): _update_panel.visible = false)
	upd_hbox.add_child(_update_dismiss_btn)

	# Bottom One-Handed Control Bar
	var bar_panel := PanelContainer.new()
	bar_panel.add_theme_stylebox_override("panel", _make_pill_style(surface_hex + "EE", 24))
	bar_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_panel.offset_left = 20
	bar_panel.offset_right = -20
	bar_panel.offset_top = -(bot_pad + 132)
	bar_panel.offset_bottom = -bot_pad
	root.add_child(bar_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	bar_panel.add_child(hbox)

	_mode_btn = _make_bar_button(primary_hex, on_primary_hex)
	_mode_btn.pressed.connect(_on_toggle_mode)
	hbox.add_child(_mode_btn)

	_grav_btn = _make_bar_button(container_hex, text_hex)
	_grav_btn.pressed.connect(_on_cycle_gravity)
	hbox.add_child(_grav_btn)

	_grains_btn = _make_bar_button(container_hex, text_hex)
	_grains_btn.pressed.connect(_on_cycle_grains)
	hbox.add_child(_grains_btn)

	var reset_btn := _make_bar_button(container_hex, text_hex)
	reset_btn.text = tr("BTN_RESET")
	reset_btn.pressed.connect(func(): _init_simulation(_grain_presets[_preset_idx]))
	hbox.add_child(reset_btn)

	var dbg_btn := _make_bar_button(container_hex, text_hex)
	dbg_btn.text = tr("BTN_DEBUG")
	dbg_btn.pressed.connect(func():
		_debug_visible = not _debug_visible
		_debug_panel.visible = _debug_visible
	)
	hbox.add_child(dbg_btn)


func _make_bar_button(bg_hex: String, fg_hex: String) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 88)
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_stylebox_override("normal", _make_pill_style(bg_hex, 16))
	b.add_theme_stylebox_override("pressed", _make_pill_style(bg_hex, 16))
	b.add_theme_stylebox_override("hover", _make_pill_style(bg_hex, 16))
	b.add_theme_color_override("font_color", Color(fg_hex))
	return b


func _setup_updater() -> void:
	_updater = FondoUpdater.new()
	add_child(_updater)
	_updater.configure(_cfg.get("app", {}))
	_updater.status_changed.connect(func(txt: String):
		_update_label.text = txt
	)
	_updater.update_available.connect(func(_b: int, _u: String):
		_update_panel.visible = true
		_update_install_btn.visible = false
	)
	_updater.download_progress.connect(func(_pct: int):
		_update_panel.visible = true
	)
	_updater.permission_needed.connect(func(_p: String):
		_update_panel.visible = true
		_update_install_btn.visible = true
	)
	_updater.update_error.connect(func(reason: String):
		# Only surface errors if banner was already visible (downloading/updating)
		if _update_panel.visible:
			_update_label.text = tr("UPD_ERROR") % reason
	)
	_updater.check_for_updates()


func _format_count(n: int) -> String:
	if n >= 1000000:
		return "%.1fM" % (float(n) / 1000000.0) if (n % 1000000) != 0 else "%dM" % (n / 1000000)
	if n >= 1000:
		return "%dK" % (n / 1000)
	return str(n)


func _update_button_labels() -> void:
	_mode_btn.text = tr("MODE_PICK") if _mode == InteractMode.PICK else tr("MODE_PUSH")
	match _gravity_mode:
		GravityMode.TILT: _grav_btn.text = tr("GRAVITY_TILT")
		GravityMode.DOWN: _grav_btn.text = tr("GRAVITY_DOWN")
		GravityMode.LEFT: _grav_btn.text = tr("GRAVITY_LEFT")
		GravityMode.RIGHT: _grav_btn.text = tr("GRAVITY_RIGHT")
		GravityMode.UP: _grav_btn.text = tr("GRAVITY_UP")
	_grains_btn.text = _format_count(int(_grain_presets[_preset_idx]))
	_budget_btn.text = "Budget: %s" % _format_count(int(_awake_budgets[_budget_idx]))


func _on_toggle_mode() -> void:
	_sim.release(Vector2.ZERO)
	_sim.set_pusher(false, Vector2.ZERO, _push_radius)
	_mode = InteractMode.PUSH if _mode == InteractMode.PICK else InteractMode.PICK
	_update_button_labels()


func _on_cycle_gravity() -> void:
	_gravity_mode = (_gravity_mode + 1) % 5
	_update_button_labels()


func _on_cycle_grains() -> void:
	_preset_idx = (_preset_idx + 1) % _grain_presets.size()
	_init_simulation(int(_grain_presets[_preset_idx]))


func _on_toggle_budget() -> void:
	_budget_idx = (_budget_idx + 1) % _awake_budgets.size()
	_sim.set_awake_budget(int(_awake_budgets[_budget_idx]))
	_update_button_labels()


func _on_depth_slider_changed(val: float) -> void:
	if not _slider_dragging:
		return
	# VSlider value 1.0 is top, 0.0 is bottom
	var vis_h := _get_visible_world_height()
	var min_y := vis_h * 0.5
	var max_y := maxf(min_y, _world_height - vis_h * 0.5)
	_cam_y = lerpf(max_y, min_y, val)
	_clamp_camera()


func _get_visible_world_height() -> float:
	var vp := get_viewport_rect().size
	if _camera == null or _camera.zoom.y <= 0.001:
		return 900.0
	return vp.y / _camera.zoom.y


func _update_camera_fit() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var z := vp.x / (_world_width + 32.0)
	_camera.zoom = Vector2(z, z)
	_camera.position.x = _world_width * 0.5
	_clamp_camera()


func _clamp_camera() -> void:
	var vis_h := _get_visible_world_height()
	var min_y := vis_h * 0.4
	var max_y := maxf(min_y, _world_height - vis_h * 0.4)
	_cam_y = clampf(_cam_y, min_y, max_y)
	_camera.position = Vector2(_world_width * 0.5, _cam_y)
	if _depth_slider and not _slider_dragging and max_y > min_y:
		_depth_slider.set_value_no_signal(1.0 - (_cam_y - min_y) / (max_y - min_y))


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			_touches[idx] = event.position
			if _touches.size() == 1:
				_primary_touch = idx
				var wp := _screen_to_world(event.position)
				_last_world_pos = wp
				_touch_vel = Vector2.ZERO
				if _mode == InteractMode.PICK:
					_sim.pick(wp, _pick_radius)
				else:
					_sim.set_pusher(true, wp, _push_radius)
			elif _touches.size() == 2:
				# Switch to two-finger vertical scroll
				_sim.release(Vector2.ZERO)
				_sim.set_pusher(false, Vector2.ZERO, _push_radius)
				_primary_touch = -1
				_scroll_prev_y = _avg_touch_y()
		else:
			_touches.erase(idx)
			if idx == _primary_touch:
				if _mode == InteractMode.PICK:
					_sim.release(_touch_vel.limit_length(220.0))
				else:
					_sim.set_pusher(false, Vector2.ZERO, _push_radius)
				_primary_touch = -1

	elif event is InputEventScreenDrag:
		var idx: int = event.index
		_touches[idx] = event.position
		if _touches.size() >= 2:
			var cur_y := _avg_touch_y()
			var dy := (cur_y - _scroll_prev_y) / _camera.zoom.y
			_scroll_prev_y = cur_y
			_cam_y -= dy
			_clamp_camera()
		elif idx == _primary_touch:
			var wp := _screen_to_world(event.position)
			var dt := maxf(get_process_delta_time(), 1.0 / 120.0)
			_touch_vel = _touch_vel.lerp((wp - _last_world_pos) / dt, 0.4)
			_last_world_pos = wp
			if _mode == InteractMode.PICK:
				_sim.move_held(wp)
			else:
				_sim.set_pusher(true, wp, _push_radius)

	elif event is InputEventMouseButton:
		# Desktop convenience: wheel scrolls vertically
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_cam_y -= 90.0
			_clamp_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_cam_y += 90.0
			_clamp_camera()


func _avg_touch_y() -> float:
	var sum := 0.0
	for p in _touches.values():
		sum += p.y
	return sum / maxf(1.0, float(_touches.size()))


func _update_gravity() -> void:
	var target := Vector2(0.0, _gravity_mag)
	match _gravity_mode:
		GravityMode.TILT:
			var g := Input.get_gravity()
			if g.length() < 0.1:
				g = Input.get_accelerometer()
			if g.length() >= 0.5:
				var dir := Vector2(g.x, -g.y)
				if dir.length() > 0.15:
					target = dir.normalized() * _gravity_mag
		GravityMode.DOWN:
			target = Vector2(0.0, _gravity_mag)
		GravityMode.LEFT:
			target = Vector2(-_gravity_mag, 0.0)
		GravityMode.RIGHT:
			target = Vector2(_gravity_mag, 0.0)
		GravityMode.UP:
			target = Vector2(0.0, -_gravity_mag)
	_smooth_gravity = _smooth_gravity.lerp(target, 0.25)
	_sim.set_gravity(_smooth_gravity)


func _process(delta: float) -> void:
	_update_gravity()
	var vis_h := _get_visible_world_height()
	var y0 := _cam_y - vis_h * 0.55 - 40.0
	var y1 := _cam_y + vis_h * 0.55 + 40.0
	_sim.set_active_region(y0, y1)
	_sim.step(minf(delta, 1.0 / 30.0))

	var vis_count := _sim.collect_visible(y0, y1, _max_instances)
	_multimesh.visible_instance_count = vis_count
	_multimesh.buffer = _sim.get_buffer()

	_hud_timer += delta
	if _hud_timer >= 0.12:
		_hud_timer = 0.0
		_refresh_hud()


func _refresh_hud() -> void:
	var st: Dictionary = _sim.get_stats()
	var surf := _sim.get_surface_y()
	var depth_m := maxi(0, int(round((_cam_y - surf) * 0.05)))
	_depth_label.text = tr("HUD_DEPTH") % depth_m

	if _debug_visible:
		var app_cfg: Dictionary = _cfg.get("app", {})
		var build_num := int(app_cfg.get("build_number", 1))
		var lines := PackedStringArray([
			tr("DBG_FPS") % Engine.get_frames_per_second(),
			tr("DBG_GRAINS") % [_format_count(int(st.get("total", 0))), _format_count(int(st.get("visible", 0))), str(int(st.get("awake", 0)))],
			tr("DBG_SIM") % [float(st.get("step_ms", 0.0)), int(st.get("pending_wake", 0))],
			tr("DBG_MEM") % float(st.get("memory_mb", 0.0)),
			tr("DBG_GRAVITY") % [_smooth_gravity.x, _smooth_gravity.y],
			tr("DBG_BUILD") % build_num,
		])
		_debug_label.text = "\n".join(lines)


func _draw() -> void:
	var theme_cfg: Dictionary = _cfg.get("theme", {})
	var shaft_col := Color(str(theme_cfg.get("bg_shaft", "#26201B")))
	var wall_col := Color(str(theme_cfg.get("bg_wall", "#1C1815")))
	var rim_col := Color("#46392E")

	# Shaft background
	draw_rect(Rect2(0.0, 0.0, _world_width, _world_height), shaft_col, true)
	# Side rock walls and floor
	draw_rect(Rect2(-200.0, -200.0, 200.0, _world_height + 400.0), wall_col, true)
	draw_rect(Rect2(_world_width, -200.0, 200.0, _world_height + 400.0), wall_col, true)
	draw_rect(Rect2(-200.0, _world_height, _world_width + 400.0, 400.0), wall_col, true)
	# Subtle bevel border along walls
	draw_line(Vector2(0.0, 0.0), Vector2(0.0, _world_height), rim_col, 2.5)
	draw_line(Vector2(_world_width, 0.0), Vector2(_world_width, _world_height), rim_col, 2.5)
	draw_line(Vector2(0.0, _world_height), Vector2(_world_width, _world_height), rim_col, 3.0)
