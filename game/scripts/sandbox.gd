extends Node2D

enum GravityMode { TILT, DOWN, LEFT, RIGHT, UP }

const CONFIG_PATH := "res://data/sandbox_config.json"

var _cfg: Dictionary = {}
var _state: FondoGameState
var _sim: SandSim
var _audio: FondoSandAudio
var _updater: FondoUpdater
var _tree_overlay: FondoTreeOverlay

var _multimesh_node: MultiMeshInstance2D
var _multimesh: MultiMesh
var _shader_mat: ShaderMaterial
var _camera: Camera2D
var _jar_overlay: Control

var _world_width: float = 432.0
var _world_height: float = 11000.0
var _headroom: float = 700.0
var _max_instances: int = 120000
var _gravity_mag: float = 1000.0
var _awake_budgets: Array = [5000, 10000]
var _budget_idx: int = 0
var _smooth_gravity: Vector2 = Vector2(0.0, 1000.0)

# Gameplay state
var _hand_grains: int = 0
var _hand_golds: int = 0
var _scoop_acc: float = 0.0
var _launch_cool: float = 0.0
var _combo: int = 0
var _combo_timer: float = 0.0
var _shown_coins: float = 0.0
var _jar_bounce: float = 0.0
var _jar_fill: float = 0.0
var _machine_acc: float = 0.0
var _save_timer: float = 0.0
var _hud_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

# Visual particles & physical helpers (ants, moles)
var _flying: Array = []   # [{pos, start, target, t, dur, gold}]
var _floats: Array = []   # [{pos, txt, t, col}]
var _ants: Array = []     # [{x, y, dir, carrying, trip_t, state}]
var _moles: Array = []    # [{x, y, vx, vy, dig_acc}]

# Touch tracking
var _touches: Dictionary = {}
var _primary_touch: int = -1
var _touch_world: Vector2 = Vector2.ZERO
var _touch_screen: Vector2 = Vector2.ZERO
var _scroll_prev_y: float = 0.0
var _cam_y: float = 0.0
var _slider_dragging: bool = false

# UI nodes
var _canvas: CanvasLayer
var _coins_lbl: Label
var _left_lbl: Label
var _progress_bar: ProgressBar
var _hand_tool_lbl: Label
var _hand_count_lbl: Label
var _hand_bar: ProgressBar
var _tree_btn: Button
var _tree_badge: Label
var _hint_lbl: Label
var _depth_slider: VSlider
var _debug_panel: PanelContainer
var _debug_label: Label
var _budget_btn: Button
var _settings_panel: PanelContainer
var _reset_confirm_panel: PanelContainer
var _set_audio_btn: Button
var _set_haptics_btn: Button
var _set_motion_btn: Button
var _set_grav_btn: Button
var _set_debug_btn: Button
var _update_panel: PanelContainer
var _update_label: Label
var _update_install_btn: Button
var _top_pad: float = 52.0
var _bot_pad: float = 44.0


func _ready() -> void:
	_rng.randomize()
	TranslationServer.set_locale("it")
	_load_config()

	_state = FondoGameState.new()
	FondoSaveManager.load_state(_state)
	_shown_coins = _state.coins

	_audio = FondoSandAudio.new()
	add_child(_audio)
	_apply_settings()

	_setup_world_nodes()
	_setup_ui()
	_init_simulation()
	_setup_updater()

	get_viewport().size_changed.connect(_update_camera_fit)
	_update_camera_fit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _state != null:
			FondoSaveManager.save_atomic(_state)


func _load_config() -> void:
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY:
			_cfg = parsed
	var sb: Dictionary = _cfg.get("sandbox", {})
	_world_width = float(sb.get("world_width", 432.0))
	_headroom = float(sb.get("headroom", 700.0))
	_max_instances = int(sb.get("max_visible_instances", 120000))
	_gravity_mag = float(sb.get("gravity_magnitude", 1000.0))


func _apply_settings() -> void:
	if _audio:
		_audio.enabled = bool(_state.settings.get("audio", true))
	FondoHaptics.enabled = bool(_state.settings.get("haptics", true))
	if _debug_panel:
		_debug_panel.visible = bool(_state.settings.get("debug", false))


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


func _init_simulation() -> void:
	var sb: Dictionary = _cfg.get("sandbox", {})
	var seed_val := int(sb.get("default_seed", 202601))
	var rem := maxi(0, _state.total_grains - _state.sold)
	_sim.init(rem, _world_width, seed_val, _headroom)
	_sim.set_awake_budget(int(_awake_budgets[_budget_idx]))
	_world_height = _sim.get_world_height()

	# CRITICAL FIX: span custom_aabb across the entire shaft so Godot never frustum-culls MultiMeshInstance2D on scroll!
	_multimesh.custom_aabb = AABB(
		Vector3(-400.0, -400.0, -10.0),
		Vector3(_world_width + 800.0, _world_height + 800.0, 20.0)
	)

	_shader_mat.set_shader_parameter("surface_y", _sim.get_surface_y())
	_shader_mat.set_shader_parameter("world_height", _world_height)
	_cam_y = _sim.get_surface_y() + 180.0
	_hand_grains = 0
	_hand_golds = 0
	_ants.clear()
	_moles.clear()
	_clamp_camera()
	queue_redraw()


func _pill(hex: String, radius: int = 20) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(hex)
	st.set_corner_radius_all(radius)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 10
	st.content_margin_bottom = 10
	return st


func _setup_ui() -> void:
	var theme_cfg: Dictionary = _cfg.get("theme", {})
	var surf := str(theme_cfg.get("surface", "#2D251F"))
	var cont := str(theme_cfg.get("surface_container", "#3A3028"))
	var prim := str(theme_cfg.get("primary", "#F0AD52"))
	var on_prim := str(theme_cfg.get("on_primary", "#261706"))
	var txt := str(theme_cfg.get("text_primary", "#F7EFE6"))
	var txt2 := str(theme_cfg.get("text_secondary", "#C5B6A6"))

	_canvas = CanvasLayer.new()
	add_child(_canvas)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(root)

	# Compute safe area padding for Pixel 10 Pro punch-hole & gesture bar
	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.y > 0 and safe.size.y > 0:
		var scale_y := 2400.0 / float(win_size.y)
		_top_pad = maxf(44.0, float(safe.position.y) * scale_y + 18.0)
		_bot_pad = maxf(40.0, float(win_size.y - (safe.position.y + safe.size.y)) * scale_y + 18.0)

	# Glass Jar + Flying Grains + Floating +€ Overlay (drawn in screen space, non-blocking)
	_jar_overlay = Control.new()
	_jar_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_jar_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jar_overlay.draw.connect(_draw_jar_and_vfx)
	root.add_child(_jar_overlay)

	# Top Header Bar: Settings | Coins & Progress | Audio
	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 20
	top_bar.offset_right = -20
	top_bar.offset_top = _top_pad
	top_bar.offset_bottom = _top_pad + 136
	top_bar.add_theme_constant_override("separation", 12)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_bar)

	var set_btn := Button.new()
	set_btn.text = "⚙"
	set_btn.custom_minimum_size = Vector2(86, 86)
	set_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	set_btn.add_theme_font_size_override("font_size", 36)
	set_btn.add_theme_stylebox_override("normal", _pill(surf + "E6", 24))
	set_btn.add_theme_color_override("font_color", Color(txt))
	set_btn.pressed.connect(func():
		_refresh_settings_labels()
		_settings_panel.visible = not _settings_panel.visible
	)
	top_bar.add_child(set_btn)

	var wallet_panel := PanelContainer.new()
	wallet_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wallet_panel.add_theme_stylebox_override("panel", _pill(surf + "DF", 26))
	top_bar.add_child(wallet_panel)

	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 4)
	wallet_panel.add_child(wv)

	_coins_lbl = Label.new()
	_coins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coins_lbl.add_theme_font_size_override("font_size", 42)
	_coins_lbl.add_theme_color_override("font_color", Color(prim))
	wv.add_child(_coins_lbl)

	_left_lbl = Label.new()
	_left_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_lbl.add_theme_font_size_override("font_size", 22)
	_left_lbl.add_theme_color_override("font_color", Color(txt2))
	wv.add_child(_left_lbl)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 12)
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color("#1B1511")
	pbg.set_corner_radius_all(6)
	var pfg := StyleBoxFlat.new()
	pfg.bg_color = Color(prim)
	pfg.set_corner_radius_all(6)
	_progress_bar.add_theme_stylebox_override("background", pbg)
	_progress_bar.add_theme_stylebox_override("fill", pfg)
	wv.add_child(_progress_bar)

	var snd_btn := Button.new()
	snd_btn.text = "🔊" if bool(_state.settings.get("audio", true)) else "🔇"
	snd_btn.custom_minimum_size = Vector2(86, 86)
	snd_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	snd_btn.add_theme_font_size_override("font_size", 34)
	snd_btn.add_theme_stylebox_override("normal", _pill(surf + "E6", 24))
	snd_btn.add_theme_color_override("font_color", Color(txt))
	snd_btn.pressed.connect(func():
		_state.settings["audio"] = not bool(_state.settings.get("audio", true))
		snd_btn.text = "🔊" if bool(_state.settings["audio"]) else "🔇"
		_apply_settings()
		FondoSaveManager.save_atomic(_state)
	)
	top_bar.add_child(snd_btn)

	# Right-edge vertical depth slider (one-handed scrolling through all 1M grains)
	_depth_slider = VSlider.new()
	_depth_slider.min_value = 0.0
	_depth_slider.max_value = 1.0
	_depth_slider.step = 0.0004
	_depth_slider.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_depth_slider.offset_left = -64
	_depth_slider.offset_right = -10
	_depth_slider.offset_top = _top_pad + 260
	_depth_slider.offset_bottom = -(_bot_pad + 190)
	_depth_slider.drag_started.connect(func(): _slider_dragging = true)
	_depth_slider.drag_ended.connect(func(_c): _slider_dragging = false)
	_depth_slider.value_changed.connect(_on_depth_slider_changed)
	root.add_child(_depth_slider)

	# Hint pill above bottom bar
	_hint_lbl = Label.new()
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_lbl.offset_left = 48
	_hint_lbl.offset_right = -48
	_hint_lbl.offset_top = -(_bot_pad + 218)
	_hint_lbl.offset_bottom = -(_bot_pad + 150)
	_hint_lbl.add_theme_font_size_override("font_size", 22)
	_hint_lbl.add_theme_color_override("font_color", Color(txt))
	_hint_lbl.add_theme_stylebox_override("normal", _pill("#1C1612D8", 18))
	root.add_child(_hint_lbl)

	# Bottom One-Handed Bar: Hand Meter + Albero Button
	var bot_bar := HBoxContainer.new()
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.offset_left = 20
	bot_bar.offset_right = -20
	bot_bar.offset_top = -(_bot_pad + 132)
	bot_bar.offset_bottom = -_bot_pad
	bot_bar.add_theme_constant_override("separation", 12)
	root.add_child(bot_bar)

	var hand_panel := PanelContainer.new()
	hand_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_panel.add_theme_stylebox_override("panel", _pill(surf + "F0", 28))
	bot_bar.add_child(hand_panel)

	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 8)
	hand_panel.add_child(hv)

	var hr := HBoxContainer.new()
	hv.add_child(hr)

	_hand_tool_lbl = Label.new()
	_hand_tool_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_tool_lbl.add_theme_font_size_override("font_size", 28)
	_hand_tool_lbl.add_theme_color_override("font_color", Color(txt))
	hr.add_child(_hand_tool_lbl)

	_hand_count_lbl = Label.new()
	_hand_count_lbl.add_theme_font_size_override("font_size", 26)
	_hand_count_lbl.add_theme_color_override("font_color", Color(txt2))
	hr.add_child(_hand_count_lbl)

	_hand_bar = ProgressBar.new()
	_hand_bar.min_value = 0.0
	_hand_bar.max_value = 1.0
	_hand_bar.show_percentage = false
	_hand_bar.custom_minimum_size = Vector2(0, 18)
	var hbg := StyleBoxFlat.new()
	hbg.bg_color = Color("#1A1410")
	hbg.set_corner_radius_all(9)
	var hfg := StyleBoxFlat.new()
	hfg.bg_color = Color("#E5B36A")
	hfg.set_corner_radius_all(9)
	_hand_bar.add_theme_stylebox_override("background", hbg)
	_hand_bar.add_theme_stylebox_override("fill", hfg)
	hv.add_child(_hand_bar)

	_tree_btn = Button.new()
	_tree_btn.text = tr("HUD_BTN_TREE")
	_tree_btn.custom_minimum_size = Vector2(240, 118)
	_tree_btn.add_theme_font_size_override("font_size", 30)
	_tree_btn.add_theme_stylebox_override("normal", _pill(prim, 28))
	_tree_btn.add_theme_stylebox_override("pressed", _pill("#D9943A", 28))
	_tree_btn.add_theme_color_override("font_color", Color(on_prim))
	_tree_btn.pressed.connect(func():
		_release_touch_and_launch()
		_tree_overlay.open_tree()
	)
	bot_bar.add_child(_tree_btn)

	_tree_badge = Label.new()
	_tree_badge.visible = false
	_tree_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tree_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tree_badge.position = Vector2(188, -10)
	_tree_badge.custom_minimum_size = Vector2(46, 46)
	_tree_badge.add_theme_font_size_override("font_size", 24)
	_tree_badge.add_theme_color_override("font_color", Color("#0E2623"))
	_tree_badge.add_theme_stylebox_override("normal", _pill("#5EEAD4", 23))
	_tree_btn.add_child(_tree_badge)

	# Collapsible Debug Panel (toggled from Settings)
	_debug_panel = PanelContainer.new()
	_debug_panel.visible = bool(_state.settings.get("debug", false))
	_debug_panel.add_theme_stylebox_override("panel", _pill(surf + "DD", 18))
	_debug_panel.position = Vector2(20, _top_pad + 152)
	root.add_child(_debug_panel)

	var dbg_v := VBoxContainer.new()
	_debug_panel.add_child(dbg_v)
	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 22)
	_debug_label.add_theme_color_override("font_color", Color(txt))
	dbg_v.add_child(_debug_label)

	_budget_btn = Button.new()
	_budget_btn.text = "Budget: 5K"
	_budget_btn.add_theme_font_size_override("font_size", 22)
	_budget_btn.add_theme_stylebox_override("normal", _pill(cont, 12))
	_budget_btn.add_theme_color_override("font_color", Color(txt))
	_budget_btn.pressed.connect(func():
		_budget_idx = (_budget_idx + 1) % _awake_budgets.size()
		var b := int(_awake_budgets[_budget_idx])
		_sim.set_awake_budget(b)
		_budget_btn.text = "Budget: %dK" % (b / 1000)
	)
	dbg_v.add_child(_budget_btn)

	# Updater Banner
	_update_panel = PanelContainer.new()
	_update_panel.visible = false
	_update_panel.add_theme_stylebox_override("panel", _pill(cont + "F5", 20))
	_update_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_update_panel.offset_left = 20
	_update_panel.offset_right = -20
	_update_panel.offset_top = _top_pad + 150
	_update_panel.offset_bottom = _top_pad + 250
	root.add_child(_update_panel)

	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 10)
	_update_panel.add_child(uh)

	_update_label = Label.new()
	_update_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_label.add_theme_font_size_override("font_size", 24)
	_update_label.add_theme_color_override("font_color", Color(txt))
	uh.add_child(_update_label)

	_update_install_btn = Button.new()
	_update_install_btn.visible = false
	_update_install_btn.text = tr("UPD_BTN_INSTALL")
	_update_install_btn.add_theme_font_size_override("font_size", 24)
	_update_install_btn.add_theme_stylebox_override("normal", _pill(prim, 14))
	_update_install_btn.add_theme_color_override("font_color", Color(on_prim))
	_update_install_btn.pressed.connect(func(): _updater.trigger_install())
	uh.add_child(_update_install_btn)

	var uclose := Button.new()
	uclose.text = "✕"
	uclose.add_theme_font_size_override("font_size", 24)
	uclose.add_theme_stylebox_override("normal", _pill(surf, 14))
	uclose.add_theme_color_override("font_color", Color(txt))
	uclose.pressed.connect(func(): _update_panel.visible = false)
	uh.add_child(uclose)

	# Settings Modal
	_build_settings_modal(root, surf, cont, prim, on_prim, txt)

	# Upgrade Tree Overlay
	_tree_overlay = FondoTreeOverlay.new()
	root.add_child(_tree_overlay)
	_tree_overlay.setup(_state, theme_cfg, _top_pad, _bot_pad)
	_tree_overlay.purchased.connect(_on_upgrade_purchased)


func _build_settings_modal(root: Control, surf: String, cont: String, prim: String, on_prim: String, txt: String) -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.visible = false
	_settings_panel.add_theme_stylebox_override("panel", _pill(surf + "FA", 28))
	_settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	_settings_panel.offset_left = -380
	_settings_panel.offset_right = 380
	_settings_panel.offset_top = -380
	_settings_panel.offset_bottom = 380
	root.add_child(_settings_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 14)
	_settings_panel.add_child(sv)

	var sh := HBoxContainer.new()
	sv.add_child(sh)
	var stitle := Label.new()
	stitle.text = tr("SET_TITLE")
	stitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stitle.add_theme_font_size_override("font_size", 32)
	stitle.add_theme_color_override("font_color", Color(txt))
	sh.add_child(stitle)

	var sclose := Button.new()
	sclose.text = "✕"
	sclose.custom_minimum_size = Vector2(72, 72)
	sclose.add_theme_font_size_override("font_size", 28)
	sclose.add_theme_stylebox_override("normal", _pill(cont, 18))
	sclose.add_theme_color_override("font_color", Color(txt))
	sclose.pressed.connect(func(): _settings_panel.visible = false)
	sh.add_child(sclose)

	_set_audio_btn = _make_setting_btn(cont, txt)
	_set_audio_btn.pressed.connect(func():
		_state.settings["audio"] = not bool(_state.settings.get("audio", true))
		_apply_settings(); _refresh_settings_labels(); FondoSaveManager.save_atomic(_state)
	)
	sv.add_child(_set_audio_btn)

	_set_haptics_btn = _make_setting_btn(cont, txt)
	_set_haptics_btn.pressed.connect(func():
		_state.settings["haptics"] = not bool(_state.settings.get("haptics", true))
		_apply_settings(); _refresh_settings_labels(); FondoSaveManager.save_atomic(_state)
	)
	sv.add_child(_set_haptics_btn)

	_set_motion_btn = _make_setting_btn(cont, txt)
	_set_motion_btn.pressed.connect(func():
		_state.settings["reduced_motion"] = not bool(_state.settings.get("reduced_motion", false))
		_refresh_settings_labels(); FondoSaveManager.save_atomic(_state)
	)
	sv.add_child(_set_motion_btn)

	_set_grav_btn = _make_setting_btn(cont, txt)
	_set_grav_btn.pressed.connect(func():
		_state.settings["gravity_mode"] = (int(_state.settings.get("gravity_mode", 1)) + 1) % 5
		_refresh_settings_labels(); FondoSaveManager.save_atomic(_state)
	)
	sv.add_child(_set_grav_btn)

	_set_debug_btn = _make_setting_btn(cont, txt)
	_set_debug_btn.pressed.connect(func():
		_state.settings["debug"] = not bool(_state.settings.get("debug", false))
		_apply_settings(); _refresh_settings_labels(); FondoSaveManager.save_atomic(_state)
	)
	sv.add_child(_set_debug_btn)

	var rbtn := _make_setting_btn("#5C2B29", txt)
	rbtn.text = tr("SET_RESET")
	rbtn.pressed.connect(func():
		_settings_panel.visible = false
		_reset_confirm_panel.visible = true
	)
	sv.add_child(rbtn)

	# Reset Confirmation Modal
	_reset_confirm_panel = PanelContainer.new()
	_reset_confirm_panel.visible = false
	_reset_confirm_panel.add_theme_stylebox_override("panel", _pill(surf + "FA", 28))
	_reset_confirm_panel.set_anchors_preset(Control.PRESET_CENTER)
	_reset_confirm_panel.offset_left = -360
	_reset_confirm_panel.offset_right = 360
	_reset_confirm_panel.offset_top = -180
	_reset_confirm_panel.offset_bottom = 180
	root.add_child(_reset_confirm_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 18)
	_reset_confirm_panel.add_child(rv)

	var rlbl := Label.new()
	rlbl.text = tr("SET_RESET_CONFIRM")
	rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rlbl.add_theme_font_size_override("font_size", 26)
	rlbl.add_theme_color_override("font_color", Color(txt))
	rv.add_child(rlbl)

	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 14)
	rv.add_child(rh)

	var cbtn := _make_setting_btn(cont, txt)
	cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cbtn.text = tr("SET_CANCEL")
	cbtn.pressed.connect(func(): _reset_confirm_panel.visible = false)
	rh.add_child(cbtn)

	var okbtn := _make_setting_btn(prim, on_prim)
	okbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	okbtn.text = tr("SET_CONFIRM")
	okbtn.pressed.connect(func():
		_reset_confirm_panel.visible = false
		_state.reset_progress()
		_shown_coins = 0.0
		_init_simulation()
		FondoSaveManager.save_atomic(_state)
	)
	rh.add_child(okbtn)


func _make_setting_btn(bg: String, fg: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 78)
	b.add_theme_font_size_override("font_size", 25)
	b.add_theme_stylebox_override("normal", _pill(bg, 18))
	b.add_theme_stylebox_override("pressed", _pill(bg, 18))
	b.add_theme_color_override("font_color", Color(fg))
	return b


func _refresh_settings_labels() -> void:
	var on := tr("SET_ON")
	var off := tr("SET_OFF")
	_set_audio_btn.text = "%s: %s" % [tr("SET_AUDIO"), on if bool(_state.settings.get("audio", true)) else off]
	_set_haptics_btn.text = "%s: %s" % [tr("SET_HAPTICS"), on if bool(_state.settings.get("haptics", true)) else off]
	_set_motion_btn.text = "%s: %s" % [tr("SET_REDUCED_MOTION"), on if bool(_state.settings.get("reduced_motion", false)) else off]
	_set_debug_btn.text = "%s: %s" % [tr("SET_DEBUG"), on if bool(_state.settings.get("debug", false)) else off]
	var gm := int(_state.settings.get("gravity_mode", 1))
	var gkeys: Array[String] = ["GRAVITY_TILT", "GRAVITY_DOWN", "GRAVITY_LEFT", "GRAVITY_RIGHT", "GRAVITY_UP"]
	var gkey: String = gkeys[clampi(gm, 0, gkeys.size() - 1)]
	_set_grav_btn.text = "%s: %s" % [tr("SET_GRAVITY"), tr(gkey)]


func _setup_updater() -> void:
	_updater = FondoUpdater.new()
	add_child(_updater)
	_updater.configure(_cfg.get("app", {}))
	_updater.status_changed.connect(func(txt: String): _update_label.text = txt)
	_updater.update_available.connect(func(_b: int, _u: String):
		_update_panel.visible = true
		_update_install_btn.visible = false
	)
	_updater.download_progress.connect(func(_pct: int): _update_panel.visible = true)
	_updater.permission_needed.connect(func(_p: String):
		_update_panel.visible = true
		_update_install_btn.visible = true
	)
	_updater.update_error.connect(func(reason: String):
		if _update_panel.visible:
			_update_label.text = tr("UPD_ERROR") % reason
	)
	_updater.check_for_updates()


func _on_upgrade_purchased(_node_id: String) -> void:
	_audio.play_chime(true)
	FondoHaptics.tap_gold_or_buy()
	FondoSaveManager.save_atomic(_state)


func _on_depth_slider_changed(val: float) -> void:
	if not _slider_dragging:
		return
	var vis_h := _get_visible_world_height()
	var min_y := vis_h * 0.45
	var max_y := maxf(min_y, _world_height - vis_h * 0.45)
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
	var z := vp.x / (_world_width + 36.0)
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


func _world_to_screen(world_pos: Vector2) -> Vector2:
	return get_canvas_transform() * world_pos


func _jar_screen_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var w := minf(220.0, vp.x * 0.24)
	var h := 148.0
	return Rect2(vp.x * 0.5 - w * 0.5, _top_pad + 148.0, w, h)


func _unhandled_input(event: InputEvent) -> void:
	if _tree_overlay.visible or _settings_panel.visible or _reset_confirm_panel.visible:
		return
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			_touches[idx] = event.position
			if _touches.size() == 1:
				_primary_touch = idx
				_touch_screen = event.position
				_touch_world = _screen_to_world(event.position)
				_scoop_acc = 1.0 # immediate tactile scoop on touch down
			elif _touches.size() == 2:
				_release_touch_and_launch()
				_scroll_prev_y = _avg_touch_y()
		else:
			_touches.erase(idx)
			if idx == _primary_touch:
				_release_touch_and_launch()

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
			_touch_screen = event.position
			_touch_world = _screen_to_world(event.position)

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_cam_y -= 90.0
			_clamp_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_cam_y += 90.0
			_clamp_camera()


func _release_touch_and_launch() -> void:
	_primary_touch = -1
	_sim.set_pusher(false, Vector2.ZERO, 10.0)
	if _hand_grains > 0:
		_launch_hand()


func _avg_touch_y() -> float:
	var sum := 0.0
	for p in _touches.values():
		sum += p.y
	return sum / maxf(1.0, float(_touches.size()))


func _update_gravity() -> void:
	var target := Vector2(0.0, _gravity_mag)
	var gm := int(_state.settings.get("gravity_mode", 1))
	match gm:
		GravityMode.TILT:
			var g := Input.get_gravity()
			if g.length() < 0.1:
				g = Input.get_accelerometer()
			if g.length() >= 0.5:
				var dir := Vector2(g.x, -g.y)
				if dir.length() > 0.2:
					var nd := dir.normalized()
					# 12-degree deadzone around straight down so normal holding stays rock-solid
					if nd.y > 0.978 and absf(nd.x) < 0.21:
						target = Vector2(0.0, _gravity_mag)
					else:
						target = nd * _gravity_mag
		GravityMode.DOWN:
			target = Vector2(0.0, _gravity_mag)
		GravityMode.LEFT:
			target = Vector2(-_gravity_mag, 0.0)
		GravityMode.RIGHT:
			target = Vector2(_gravity_mag, 0.0)
		GravityMode.UP:
			target = Vector2(0.0, -_gravity_mag)
	_smooth_gravity = _smooth_gravity.lerp(target, 0.22)
	_sim.set_gravity(_smooth_gravity)


func _launch_hand() -> void:
	if _hand_grains <= 0:
		return
	var st := _state.get_stats()
	var n := _hand_grains
	var golds := _hand_golds
	if n >= int(st["cap"]) and int(st["cap"]) > 1 and _combo_timer > 0.0:
		_combo = mini(3, _combo + 1)
	else:
		_combo = 0
	_combo_timer = 2.6

	var mult := 1.0 + float(st["serie_bonus"]) * float(_combo) / 3.0
	var money := (float(n - golds) + float(golds) * float(st["gold_x"])) * float(st["value"]) * mult
	_pay_grains(n, money, golds > 0)

	var jar := _jar_screen_rect()
	var origin := _touch_screen if _touch_screen.length() > 1.0 else Vector2(get_viewport_rect().size.x * 0.5, get_viewport_rect().size.y * 0.65)
	var show := mini(n, 28)
	var dur := float(st["flight"])
	if not bool(_state.settings.get("reduced_motion", false)):
		for i in range(show):
			_flying.append({
				"start": origin + Vector2(_rng.randf_range(-18, 18), _rng.randf_range(-18, 18)),
				"target": Vector2(jar.position.x + jar.size.x * _rng.randf_range(0.25, 0.75), jar.position.y + jar.size.y * 0.72),
				"t": -float(i) * 0.012,
				"dur": dur,
				"gold": i < golds,
			})
	_spawn_float(jar.position + Vector2(jar.size.x + 12, jar.size.y * 0.5), "+%s €" % _fmt_money(money), Color("#FFD56B") if golds > 0 else Color("#F7EFE6"))
	if _combo > 0:
		_spawn_float(jar.position + Vector2(-110, jar.size.y * 0.5), tr("HUD_SERIES") % _combo, Color("#6CC4DA"))

	_hand_grains = 0
	_hand_golds = 0
	_launch_cool = dur * 0.35
	_jar_bounce = 1.0
	_audio.play_pour(n)
	if golds > 0:
		_audio.play_chime(true)
		FondoHaptics.tap_gold_or_buy()
	else:
		FondoHaptics.tap_launch()


func _pay_grains(n: int, money: float, is_gold: bool = false) -> void:
	var actual := mini(n, maxi(0, _state.total_grains - _state.sold))
	if actual <= 0:
		return
	_state.sold += actual
	_state.coins += money
	_jar_fill = fmod(_jar_fill + float(actual) / maxf(25.0, float(_state.get_stats()["cap"]) * 3.0), 1.0)
	if is_gold:
		_jar_bounce = 1.0


func _spawn_float(pos: Vector2, txt: String, col: Color) -> void:
	if _floats.size() > 24:
		_floats.pop_front()
	_floats.append({"pos": pos, "txt": txt, "t": 0.0, "col": col})


func _fmt_money(m: float) -> String:
	if m < 10.0 and absf(m - roundf(m)) > 0.01:
		return ("%.2f" % m).replace(".", ",")
	return FondoGameState.format_int(int(round(m)))


func _step_helpers(delta: float, st: Dictionary) -> void:
	var surf := _sim.get_surface_y()
	var ant_target := int(st["ants"])
	while _ants.size() < ant_target:
		_ants.append({
			"x": _rng.randf_range(36.0, _world_width - 36.0),
			"y": surf + 8.0,
			"dir": 1.0 if _rng.randf() > 0.5 else -1.0,
			"timer": _rng.randf_range(0.0, float(st["ant_trip"])),
			"carrying": false,
		})
	while _ants.size() > ant_target:
		_ants.pop_back()

	for ant in _ants:
		ant["x"] = clampf(float(ant["x"]) + float(ant["dir"]) * 32.0 * delta, 24.0, _world_width - 24.0)
		if float(ant["x"]) <= 26.0 or float(ant["x"]) >= _world_width - 26.0:
			ant["dir"] = -float(ant["dir"])
		ant["timer"] = float(ant["timer"]) + delta
		if float(ant["timer"]) >= float(st["ant_trip"]):
			ant["timer"] = 0.0
			var carry := int(st["ant_carry"])
			var got := _sim.scoop_at(Vector2(float(ant["x"]), _cam_y), 14.0, carry)
			if got <= 0:
				got = _sim.take_surface_grains(carry)
			if got > 0:
				_pay_grains(got, float(got) * float(st["value"]))

	# Physical moles burrowing in the visible shaft
	var mole_target := int(st["moles"])
	while _moles.size() < mole_target:
		_moles.append({
			"x": _rng.randf_range(50.0, _world_width - 50.0),
			"y": _cam_y + _rng.randf_range(-80.0, 120.0),
			"vx": _rng.randf_range(-38.0, 38.0),
			"vy": _rng.randf_range(-16.0, 16.0),
			"acc": 0.0,
		})
	while _moles.size() > mole_target:
		_moles.pop_back()

	var per_mole_gps := float(st["mole_gps"]) / maxf(1.0, float(mole_target)) if mole_target > 0 else 0.0
	for m in _moles:
		m["x"] = float(m["x"]) + float(m["vx"]) * delta
		m["y"] = float(m["y"]) + float(m["vy"]) * delta
		if float(m["x"]) < 28.0 or float(m["x"]) > _world_width - 28.0:
			m["vx"] = -float(m["vx"])
		if float(m["y"]) < surf + 20.0 or float(m["y"]) > _world_height - 30.0:
			m["vy"] = -float(m["vy"])
		m["acc"] = float(m["acc"]) + per_mole_gps * delta
		if float(m["acc"]) >= 1.0:
			var take := int(floor(float(m["acc"])))
			m["acc"] = float(m["acc"]) - float(take)
			var got := _sim.scoop_at(Vector2(float(m["x"]), float(m["y"])), 18.0, take)
			if got <= 0:
				got = _sim.take_surface_grains(take)
			if got > 0:
				_pay_grains(got, float(got) * float(st["value"]))

	# Off-screen continuous machines (Nastro, Pompa, Escavatore)
	var mgps := float(st["machine_gps"])
	if mgps > 0.0:
		_machine_acc += mgps * delta
		if _machine_acc >= 1.0:
			var take := int(floor(_machine_acc))
			_machine_acc -= float(take)
			var got := _sim.take_surface_grains(take)
			if got > 0:
				_pay_grains(got, float(got) * float(st["value"]))


func _process(delta: float) -> void:
	var dt := minf(delta, 1.0 / 30.0)
	_state.play_time += dt
	_update_gravity()

	var st := _state.get_stats()
	if _launch_cool > 0.0:
		_launch_cool = maxf(0.0, _launch_cool - dt)
	if _combo_timer > 0.0:
		_combo_timer = maxf(0.0, _combo_timer - dt)

	# Active single-finger scooping + physical pushing
	if _primary_touch >= 0 and _launch_cool <= 0.0 and not _tree_overlay.visible:
		_sim.set_pusher(true, _touch_world, float(st["push_radius"]))
		var cap := int(st["cap"])
		if _hand_grains < cap:
			_scoop_acc += float(st["rate"]) * dt
			var want := mini(cap - _hand_grains, int(floor(_scoop_acc)))
			if want > 0:
				_scoop_acc -= float(want)
				var got := _sim.scoop_at(_touch_world, float(st["scoop_radius"]), want)
				if got > 0:
					_hand_grains += got
					var gp := float(st["gold_p"])
					if gp > 0.0:
						for _k in range(mini(got, 20)):
							if _rng.randf() < gp:
								_hand_golds += 1
					_audio.play_scrape()
					FondoHaptics.tap_scoop()
		if _hand_grains >= cap and bool(st["auto_throw"]):
			_launch_hand()

	_step_helpers(dt, st)

	# Step C++ physics & upload visible grains to MultiMesh
	var vis_h := _get_visible_world_height()
	var y0 := _cam_y - vis_h * 0.55 - 40.0
	var y1 := _cam_y + vis_h * 0.55 + 40.0
	_sim.set_active_region(y0, y1)
	_sim.step(dt)

	var vis_count := _sim.collect_visible(y0, y1, _max_instances)
	_multimesh.visible_instance_count = vis_count
	_multimesh.buffer = _sim.get_buffer()

	var sim_stats: Dictionary = _sim.get_stats()
	_audio.awake_intensity = clampf(float(sim_stats.get("awake", 0)) / 2500.0, 0.0, 1.0)

	# Animate coins, jar bounce, flying grains & floating popups
	_shown_coins = lerpf(_shown_coins, _state.coins, minf(1.0, dt * 12.0))
	if absf(_shown_coins - _state.coins) < 0.5:
		_shown_coins = _state.coins
	_jar_bounce = maxf(0.0, _jar_bounce - dt * 4.5)

	for i in range(_flying.size() - 1, -1, -1):
		var f: Dictionary = _flying[i]
		f["t"] = float(f["t"]) + dt
		if float(f["t"]) >= float(f["dur"]):
			_flying.remove_at(i)
	for i in range(_floats.size() - 1, -1, -1):
		var fl: Dictionary = _floats[i]
		fl["t"] = float(fl["t"]) + dt
		if float(fl["t"]) >= 1.1:
			_floats.remove_at(i)

	_jar_overlay.queue_redraw()
	queue_redraw()

	_hud_timer += dt
	if _hud_timer >= 0.10:
		_hud_timer = 0.0
		_refresh_hud(st, sim_stats)

	_save_timer += dt
	if _save_timer >= 10.0:
		_save_timer = 0.0
		FondoSaveManager.save_atomic(_state)


func _refresh_hud(st: Dictionary, sim_stats: Dictionary) -> void:
	_coins_lbl.text = "%s €" % FondoGameState.format_int(int(floor(_shown_coins)))
	var rem := maxi(0, _state.total_grains - _state.sold)
	_left_lbl.text = tr("HUD_REMAINING") % FondoGameState.format_int(rem)
	_progress_bar.value = float(_state.sold) / float(maxi(1, _state.total_grains))

	_hand_tool_lbl.text = tr(str(st["tool_name_key"]))
	var cap := int(st["cap"])
	_hand_count_lbl.text = tr("HUD_HAND") % [_hand_grains, cap]
	_hand_bar.value = float(_hand_grains) / float(maxi(1, cap))

	var aff := _state.count_affordable()
	_tree_badge.visible = aff > 0
	if aff > 0:
		_tree_badge.text = str(aff)

	if rem <= 0:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_LAYER_DONE")
	elif _state.sold < 5:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_HINT_START")
	elif _state.sold < 40:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_HINT_SCROLL")
	else:
		_hint_lbl.visible = false

	if _debug_panel.visible:
		var build_num := int(_cfg.get("app", {}).get("build_number", 2))
		_debug_label.text = "\n".join(PackedStringArray([
			tr("DBG_FPS") % Engine.get_frames_per_second(),
			tr("DBG_GRAINS") % [FondoGameState.format_int(int(sim_stats.get("remaining", 0))), FondoGameState.format_int(int(sim_stats.get("visible", 0))), str(int(sim_stats.get("awake", 0)))],
			tr("DBG_SIM") % [float(sim_stats.get("step_ms", 0.0)), int(sim_stats.get("pending_wake", 0))],
			tr("DBG_MEM") % float(sim_stats.get("memory_mb", 0.0)),
			tr("DBG_GRAVITY") % [_smooth_gravity.x, _smooth_gravity.y],
			tr("DBG_BUILD") % build_num,
		]))


func _draw() -> void:
	var shaft_col := Color("#231D18")
	var wall_col := Color("#171310")
	var strata_col := Color("#2A221C")
	var rim_col := Color("#4B3D31")

	# Shaft background
	draw_rect(Rect2(0.0, 0.0, _world_width, _world_height), shaft_col, true)
	# Stratified side rock walls & floor
	draw_rect(Rect2(-240.0, -240.0, 240.0, _world_height + 480.0), wall_col, true)
	draw_rect(Rect2(_world_width, -240.0, 240.0, _world_height + 480.0), wall_col, true)
	draw_rect(Rect2(-240.0, _world_height, _world_width + 480.0, 480.0), wall_col, true)

	# Subtle geological strata bands on rock walls
	var sy := 0.0
	while sy < _world_height:
		draw_rect(Rect2(-240.0, sy, 238.0, 34.0), strata_col, true)
		draw_rect(Rect2(_world_width + 2.0, sy + 18.0, 238.0, 34.0), strata_col, true)
		sy += 140.0

	draw_line(Vector2(0.0, 0.0), Vector2(0.0, _world_height), rim_col, 3.0)
	draw_line(Vector2(_world_width, 0.0), Vector2(_world_width, _world_height), rim_col, 3.0)
	draw_line(Vector2(0.0, _world_height), Vector2(_world_width, _world_height), rim_col, 3.5)

	# Draw physical ants & moles in world space
	for ant in _ants:
		var ap := Vector2(float(ant["x"]), _sim.get_surface_y() + 2.0)
		draw_circle(ap, 3.2, Color("#24150E"))
		draw_circle(ap + Vector2(float(ant["dir"]) * 3.0, -0.5), 2.2, Color("#3B2114"))
	for m in _moles:
		var mp := Vector2(float(m["x"]), float(m["y"]))
		draw_circle(mp, 8.5, Color("#4A3A32"))
		draw_circle(mp + Vector2(3.5 if float(m["vx"]) >= 0 else -3.5, -1.0), 3.0, Color("#D99B8C"))

	# Draw tactile scoop ring while touching sand
	if _primary_touch >= 0:
		var st := _state.get_stats()
		draw_arc(_touch_world, float(st["scoop_radius"]), 0.0, TAU, 28, Color("#F0AD52", 0.65), 1.8)


func _draw_jar_and_vfx() -> void:
	var jar := _jar_screen_rect()
	var sc := 1.0 + _jar_bounce * 0.08
	var c := jar.get_center()
	var r := Rect2(c - jar.size * 0.5 * sc, jar.size * sc)

	# Jar body (translucent warm glass)
	_jar_overlay.draw_rect(r, Color(0.88, 0.93, 0.96, 0.13), true)
	# Sand level inside jar
	var fill_h := r.size.y * clampf(0.12 + _jar_fill * 0.72, 0.12, 0.85)
	var sand_r := Rect2(r.position.x + 6, r.position.y + r.size.y - fill_h, r.size.x - 12, fill_h - 4)
	_jar_overlay.draw_rect(sand_r, Color("#D9A155", 0.82), true)
	# Glass rim & neck
	var neck := Rect2(r.position.x + r.size.x * 0.18, r.position.y - 14, r.size.x * 0.64, 16)
	_jar_overlay.draw_rect(neck, Color("#E7D6BE", 0.55), true)
	_jar_overlay.draw_rect(r, Color("#FFF3DC", 0.45), false, 3.0)
	# Glass specular reflection streak
	_jar_overlay.draw_line(
		Vector2(r.position.x + 16, r.position.y + 18),
		Vector2(r.position.x + 16, r.position.y + r.size.y - 20),
		Color(1.0, 1.0, 1.0, 0.35), 5.0
	)

	# Flying sand & golden grains rising up into the jar
	for f in _flying:
		var t := float(f["t"]) / maxf(0.05, float(f["dur"]))
		if t < 0.0 or t > 1.0:
			continue
		var s: Vector2 = f["start"]
		var e: Vector2 = f["target"]
		var p := s.lerp(e, t) + Vector2(0.0, -sin(t * PI) * 120.0)
		var col := Color("#FFD56B") if bool(f["gold"]) else Color("#E8B76A")
		_jar_overlay.draw_circle(p, 7.5 if bool(f["gold"]) else 5.0, col)

	# Floating +€ and combo text
	var font := ThemeDB.fallback_font
	for fl in _floats:
		var alpha := clampf(1.0 - float(fl["t"]) / 1.1, 0.0, 1.0)
		var pos: Vector2 = fl["pos"] + Vector2(0.0, -float(fl["t"]) * 65.0)
		var col: Color = fl["col"]
		col.a = alpha
		_jar_overlay.draw_string(font, pos, str(fl["txt"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, col)
