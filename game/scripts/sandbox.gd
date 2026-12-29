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
var _helpers_node: Node2D
var _jar_overlay: Control
var _minimap_ctrl: Control
var _jar_tex: Texture2D
var _ui_font: Font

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
var _hand_value_sum: float = 0.0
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

# Visual particles & physical helpers
var _flying: Array = []
var _floats: Array = []
var _ants: Array = []
var _moles: Array = []

# Touch tracking
var _touches: Dictionary = {}
var _primary_touch: int = -1
var _touch_world: Vector2 = Vector2.ZERO
var _touch_screen: Vector2 = Vector2.ZERO
var _scroll_prev_y: float = 0.0
var _cam_y: float = 0.0
var _minimap_dragging: bool = false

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
var _stratum_lbl: Label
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
var _snd_icon_ctrl: Control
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
	if _snd_icon_ctrl:
		_snd_icon_ctrl.queue_redraw()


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

	_helpers_node = Node2D.new()
	_helpers_node.z_index = 10
	_helpers_node.draw.connect(_draw_helpers_on_top)
	add_child(_helpers_node)

	_jar_tex = load("res://assets/textures/glass_jar.png") as Texture2D
	_ui_font = load("res://assets/fonts/Fredoka.ttf") as Font
	if _ui_font == null:
		_ui_font = ThemeDB.fallback_font

	_sim = SandSim.new()


func _init_simulation() -> void:
	var sb: Dictionary = _cfg.get("sandbox", {})
	var seed_val := int(sb.get("default_seed", 202601))
	var rem := maxi(0, _state.total_grains - _state.sold)
	_sim.init(rem, _world_width, seed_val, _headroom)
	_sim.set_awake_budget(int(_awake_budgets[_budget_idx]))
	_world_height = _sim.get_world_height()

	_multimesh.custom_aabb = AABB(
		Vector3(-400.0, -400.0, -10.0),
		Vector3(_world_width + 800.0, _world_height + 800.0, 20.0)
	)

	_shader_mat.set_shader_parameter("surface_y", _sim.get_surface_y())
	_shader_mat.set_shader_parameter("world_height", _world_height)
	_cam_y = _sim.get_surface_y() + 180.0
	_hand_grains = 0
	_hand_golds = 0
	_scoop_acc = 0.0
	_ants.clear()
	_moles.clear()
	_clamp_camera()
	queue_redraw()


func _pill(hex: String, radius: int = 24, border_hex: String = "", border_w: int = 0, shadow_sz: int = 0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(hex)
	st.set_corner_radius_all(radius)
	if border_w > 0 and not border_hex.is_empty():
		st.border_color = Color(border_hex)
		st.set_border_width_all(border_w)
	if shadow_sz > 0:
		st.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
		st.shadow_size = shadow_sz
		st.shadow_offset = Vector2(0, 4)
	st.content_margin_left = 20
	st.content_margin_right = 20
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	return st


func _setup_ui() -> void:
	var theme_cfg: Dictionary = _cfg.get("theme", {})
	var prim := str(theme_cfg.get("primary", "#F0AD52"))
	var on_prim := str(theme_cfg.get("on_primary", "#241405"))
	var txt := str(theme_cfg.get("text_primary", "#F7EFE6"))
	var txt2 := str(theme_cfg.get("text_secondary", "#CBBBA9"))

	_canvas = CanvasLayer.new()
	add_child(_canvas)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(root)

	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.y > 0 and safe.size.y > 0:
		var scale_y := 2400.0 / float(win_size.y)
		_top_pad = maxf(44.0, float(safe.position.y) * scale_y + 18.0)
		_bot_pad = maxf(40.0, float(win_size.y - (safe.position.y + safe.size.y)) * scale_y + 18.0)

	# Glass Jar + Flying Grains + Floating +€ Overlay
	_jar_overlay = Control.new()
	_jar_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_jar_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jar_overlay.draw.connect(_draw_jar_and_vfx)
	root.add_child(_jar_overlay)

	# Top Header Bar: Circular Settings | Frosted Obsidian Wallet Pill | Circular Audio
	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 24
	top_bar.offset_right = -24
	top_bar.offset_top = _top_pad
	top_bar.offset_bottom = _top_pad + 132
	top_bar.add_theme_constant_override("separation", 16)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_bar)

	var set_btn := Button.new()
	set_btn.custom_minimum_size = Vector2(92, 92)
	set_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	set_btn.add_theme_stylebox_override("normal", _pill("#261F1AD8", 46, "#66554580", 2, 8))
	set_btn.add_theme_stylebox_override("pressed", _pill("#3A2F27EE", 46, "#88725D", 2, 4))
	set_btn.pressed.connect(func():
		_refresh_settings_labels()
		_settings_panel.visible = not _settings_panel.visible
	)
	var gear_icon := Control.new()
	gear_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	gear_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_icon.draw.connect(func(): _draw_gear_icon(gear_icon))
	set_btn.add_child(gear_icon)
	top_bar.add_child(set_btn)

	var wallet_panel := PanelContainer.new()
	wallet_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wallet_panel.add_theme_stylebox_override("panel", _pill("#211A15DC", 40, "#6E5A4678", 2, 12))
	top_bar.add_child(wallet_panel)

	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 6)
	wallet_panel.add_child(wv)

	_coins_lbl = Label.new()
	_coins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coins_lbl.add_theme_font_size_override("font_size", 44)
	_coins_lbl.add_theme_color_override("font_color", Color("#F5CE86"))
	wv.add_child(_coins_lbl)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 12)
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color("#130E0B")
	pbg.set_corner_radius_all(6)
	var pfg := StyleBoxFlat.new()
	pfg.bg_color = Color("#F0B254")
	pfg.set_corner_radius_all(6)
	_progress_bar.add_theme_stylebox_override("background", pbg)
	_progress_bar.add_theme_stylebox_override("fill", pfg)
	wv.add_child(_progress_bar)

	_left_lbl = Label.new()
	_left_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_lbl.add_theme_font_size_override("font_size", 21)
	_left_lbl.add_theme_color_override("font_color", Color(txt2))
	wv.add_child(_left_lbl)

	var snd_btn := Button.new()
	snd_btn.custom_minimum_size = Vector2(92, 92)
	snd_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	snd_btn.add_theme_stylebox_override("normal", _pill("#261F1AD8", 46, "#66554580", 2, 8))
	snd_btn.add_theme_stylebox_override("pressed", _pill("#3A2F27EE", 46, "#88725D", 2, 4))
	snd_btn.pressed.connect(func():
		_state.settings["audio"] = not bool(_state.settings.get("audio", true))
		_apply_settings()
		FondoSaveManager.save_atomic(_state)
	)
	_snd_icon_ctrl = Control.new()
	_snd_icon_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_snd_icon_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_snd_icon_ctrl.draw.connect(func(): _draw_sound_icon(_snd_icon_ctrl))
	snd_btn.add_child(_snd_icon_ctrl)
	top_bar.add_child(snd_btn)

	# Sleek Right-Edge Geological Strata Depth Minimap (replaces raw VSlider)
	_minimap_ctrl = Control.new()
	_minimap_ctrl.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_minimap_ctrl.offset_left = -56
	_minimap_ctrl.offset_right = -14
	_minimap_ctrl.offset_top = _top_pad + 270
	_minimap_ctrl.offset_bottom = -(_bot_pad + 210)
	_minimap_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_minimap_ctrl.draw.connect(_draw_depth_minimap)
	_minimap_ctrl.gui_input.connect(_on_minimap_input)
	root.add_child(_minimap_ctrl)

	# Subtle Hint Pill above bottom bar
	_hint_lbl = Label.new()
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_lbl.offset_left = 56
	_hint_lbl.offset_right = -56
	_hint_lbl.offset_top = -(_bot_pad + 216)
	_hint_lbl.offset_bottom = -(_bot_pad + 148)
	_hint_lbl.add_theme_font_size_override("font_size", 22)
	_hint_lbl.add_theme_color_override("font_color", Color(txt))
	_hint_lbl.add_theme_stylebox_override("normal", _pill("#1E1713DF", 22, "#59483B66", 1))
	root.add_child(_hint_lbl)

	# Stratum Hardness & Bonus Pill (top-center below jar)
	_stratum_lbl = Label.new()
	_stratum_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stratum_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_stratum_lbl.offset_left = 180
	_stratum_lbl.offset_right = -180
	_stratum_lbl.offset_top = _top_pad + 340
	_stratum_lbl.offset_bottom = _top_pad + 388
	_stratum_lbl.add_theme_font_size_override("font_size", 20)
	_stratum_lbl.add_theme_color_override("font_color", Color("#F5CE86"))
	_stratum_lbl.add_theme_stylebox_override("normal", _pill("#1E1713C8", 18, "#6E5A4666", 1))
	root.add_child(_stratum_lbl)

	# Bottom One-Handed Floating Pills: Hand Meter + Albero
	var bot_bar := HBoxContainer.new()
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.offset_left = 24
	bot_bar.offset_right = -24
	bot_bar.offset_top = -(_bot_pad + 126)
	bot_bar.offset_bottom = -_bot_pad
	bot_bar.add_theme_constant_override("separation", 14)
	root.add_child(bot_bar)

	var hand_panel := PanelContainer.new()
	hand_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_panel.add_theme_stylebox_override("panel", _pill("#261E18E6", 38, "#6A564488", 2, 10))
	bot_bar.add_child(hand_panel)

	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 8)
	hand_panel.add_child(hv)

	var hr := HBoxContainer.new()
	hv.add_child(hr)

	_hand_tool_lbl = Label.new()
	_hand_tool_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_tool_lbl.add_theme_font_size_override("font_size", 27)
	_hand_tool_lbl.add_theme_color_override("font_color", Color(txt))
	hr.add_child(_hand_tool_lbl)

	_hand_count_lbl = Label.new()
	_hand_count_lbl.add_theme_font_size_override("font_size", 25)
	_hand_count_lbl.add_theme_color_override("font_color", Color("#E8C07A"))
	hr.add_child(_hand_count_lbl)

	_hand_bar = ProgressBar.new()
	_hand_bar.min_value = 0.0
	_hand_bar.max_value = 1.0
	_hand_bar.show_percentage = false
	_hand_bar.custom_minimum_size = Vector2(0, 16)
	var hbg := StyleBoxFlat.new()
	hbg.bg_color = Color("#140F0C")
	hbg.set_corner_radius_all(8)
	var hfg := StyleBoxFlat.new()
	hfg.bg_color = Color("#F2B85E")
	hfg.set_corner_radius_all(8)
	_hand_bar.add_theme_stylebox_override("background", hbg)
	_hand_bar.add_theme_stylebox_override("fill", hfg)
	hv.add_child(_hand_bar)

	_tree_btn = Button.new()
	_tree_btn.text = "     " + tr("HUD_BTN_TREE")
	_tree_btn.custom_minimum_size = Vector2(252, 114)
	_tree_btn.add_theme_font_size_override("font_size", 30)
	_tree_btn.add_theme_stylebox_override("normal", _pill(prim, 38, "#FFD78E", 2, 10))
	_tree_btn.add_theme_stylebox_override("pressed", _pill("#D9943A", 38, "#F5BE69", 2, 4))
	_tree_btn.add_theme_color_override("font_color", Color(on_prim))
	_tree_btn.pressed.connect(func():
		_release_touch_and_launch()
		_tree_overlay.open_tree()
	)
	var tree_ico := Control.new()
	tree_ico.position = Vector2(26, 28)
	tree_ico.size = Vector2(56, 56)
	tree_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tree_ico.draw.connect(func(): _draw_tree_icon(tree_ico, Color(on_prim)))
	_tree_btn.add_child(tree_ico)
	bot_bar.add_child(_tree_btn)

	_tree_badge = Label.new()
	_tree_badge.visible = false
	_tree_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tree_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tree_badge.position = Vector2(204, -10)
	_tree_badge.custom_minimum_size = Vector2(48, 48)
	_tree_badge.add_theme_font_size_override("font_size", 24)
	_tree_badge.add_theme_color_override("font_color", Color("#0C2623"))
	_tree_badge.add_theme_stylebox_override("normal", _pill("#6EE7D4", 24, "#1A1410", 2))
	_tree_btn.add_child(_tree_badge)

	# Collapsible Debug Panel (toggled from Settings)
	_debug_panel = PanelContainer.new()
	_debug_panel.visible = bool(_state.settings.get("debug", false))
	_debug_panel.add_theme_stylebox_override("panel", _pill("#201A15DF", 20, "#4E3F33", 1))
	_debug_panel.position = Vector2(24, _top_pad + 152)
	root.add_child(_debug_panel)

	var dbg_v := VBoxContainer.new()
	_debug_panel.add_child(dbg_v)
	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 21)
	_debug_label.add_theme_color_override("font_color", Color(txt))
	dbg_v.add_child(_debug_label)

	_budget_btn = Button.new()
	_budget_btn.text = "Budget: 5K"
	_budget_btn.add_theme_font_size_override("font_size", 21)
	_budget_btn.add_theme_stylebox_override("normal", _pill("#362C24", 14))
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
	_update_panel.add_theme_stylebox_override("panel", _pill("#2A221BF5", 24, "#6E563B", 2, 8))
	_update_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_update_panel.offset_left = 24
	_update_panel.offset_right = -24
	_update_panel.offset_top = _top_pad + 148
	_update_panel.offset_bottom = _top_pad + 244
	root.add_child(_update_panel)

	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 10)
	_update_panel.add_child(uh)

	_update_label = Label.new()
	_update_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_label.add_theme_font_size_override("font_size", 23)
	_update_label.add_theme_color_override("font_color", Color(txt))
	uh.add_child(_update_label)

	_update_install_btn = Button.new()
	_update_install_btn.visible = false
	_update_install_btn.text = tr("UPD_BTN_INSTALL")
	_update_install_btn.add_theme_font_size_override("font_size", 23)
	_update_install_btn.add_theme_stylebox_override("normal", _pill(prim, 18))
	_update_install_btn.add_theme_color_override("font_color", Color(on_prim))
	_update_install_btn.pressed.connect(func(): _updater.trigger_install())
	uh.add_child(_update_install_btn)

	var uclose := Button.new()
	uclose.text = "×"
	uclose.add_theme_font_size_override("font_size", 28)
	uclose.add_theme_stylebox_override("normal", _pill("#3A3028", 18))
	uclose.add_theme_color_override("font_color", Color(txt))
	uclose.pressed.connect(func(): _update_panel.visible = false)
	uh.add_child(uclose)

	_build_settings_modal(root, "#241D18", "#342A23", prim, on_prim, txt)

	_tree_overlay = FondoTreeOverlay.new()
	root.add_child(_tree_overlay)
	_tree_overlay.setup(_state, theme_cfg, _top_pad, _bot_pad)
	_tree_overlay.purchased.connect(_on_upgrade_purchased)


func _draw_gear_icon(ctrl: Control) -> void:
	var c := ctrl.size * 0.5
	var col := Color("#F2E5D5")
	ctrl.draw_arc(c, 10.0, 0.0, TAU, 16, col, 3.0, true)
	ctrl.draw_arc(c, 19.0, 0.0, TAU, 20, col, 3.0, true)
	for i in range(8):
		var a := float(i) * TAU / 8.0
		var dir := Vector2(cos(a), sin(a))
		ctrl.draw_line(c + dir * 19.0, c + dir * 25.0, col, 4.5, true)


func _draw_sound_icon(ctrl: Control) -> void:
	var c := ctrl.size * 0.5
	var on := bool(_state.settings.get("audio", true))
	var col := Color("#F2E5D5") if on else Color("#8E7D6F")
	var heights := [12.0, 24.0, 34.0, 20.0, 12.0]
	for i in range(5):
		var x := c.x + float(i - 2) * 10.0
		var h: float = heights[i] * (0.5 if on else 0.16)
		ctrl.draw_line(Vector2(x, c.y - h), Vector2(x, c.y + h), col, 4.0, true)
	if not on:
		ctrl.draw_line(c + Vector2(-20, -20), c + Vector2(20, 20), Color("#E07A68"), 3.5, true)


func _draw_tree_icon(ctrl: Control, col: Color) -> void:
	var c := ctrl.size * 0.5
	ctrl.draw_line(c + Vector2(0, 16), c + Vector2(0, -14), col, 4.0, true)
	ctrl.draw_line(c + Vector2(0, 4), c + Vector2(-13, -7), col, 3.5, true)
	ctrl.draw_line(c + Vector2(0, -2), c + Vector2(13, -13), col, 3.5, true)
	ctrl.draw_circle(c + Vector2(0, -16), 4.5, col)
	ctrl.draw_circle(c + Vector2(-14, -9), 4.0, col)
	ctrl.draw_circle(c + Vector2(14, -14), 4.0, col)


func _draw_depth_minimap() -> void:
	var sz := _minimap_ctrl.size
	var bar_w := 18.0
	var bx := sz.x - bar_w - 6.0
	var rect := Rect2(bx, 0.0, bar_w, sz.y)

	# Translucent obsidian capsule frame
	var bg_st := StyleBoxFlat.new()
	bg_st.bg_color = Color("#1A1410C8")
	bg_st.border_color = Color("#7A645088")
	bg_st.set_border_width_all(2)
	bg_st.set_corner_radius_all(9)
	_minimap_ctrl.draw_style_box(bg_st, rect)

	# 5 divided geological strata bands matching layer1_economy.json
	var bands := [
		[0.00, 0.16, Color("#EED397")],
		[0.16, 0.36, Color("#D99D52")],
		[0.36, 0.56, Color("#C66A43")],
		[0.56, 0.78, Color("#B9736B")],
		[0.78, 1.00, Color("#6D4933")],
	]
	var inner_h := sz.y - 14.0
	for b in bands:
		var y0 := 7.0 + float(b[0]) * inner_h
		var y1 := 7.0 + float(b[1]) * inner_h
		_minimap_ctrl.draw_rect(Rect2(bx + 4.0, y0, bar_w - 8.0, maxf(2.0, y1 - y0 - 1.5)), Color(b[2], 0.80), true)
		if float(b[0]) > 0.0:
			_minimap_ctrl.draw_line(Vector2(bx + 2.0, y0), Vector2(bx + bar_w - 2.0, y0), Color("#1A1410", 0.9), 2.0)

	# Current camera viewport pill indicator
	var vis_h := _get_visible_world_height()
	var min_y := vis_h * 0.4
	var max_y := maxf(min_y + 1.0, _world_height - vis_h * 0.4)
	var frac := clampf((_cam_y - min_y) / (max_y - min_y), 0.0, 1.0)
	var ind_h := maxf(34.0, inner_h * clampf(vis_h / maxf(1.0, _world_height), 0.04, 0.35))
	var ind_y := 6.0 + frac * (inner_h - ind_h)
	var ind_st := StyleBoxFlat.new()
	ind_st.bg_color = Color("#FFF4E0EE")
	ind_st.set_corner_radius_all(7)
	_minimap_ctrl.draw_style_box(ind_st, Rect2(bx + 2.0, ind_y, bar_w - 4.0, ind_h))


func _on_minimap_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_minimap_dragging = event.pressed
		if event.pressed:
			_jump_cam_from_minimap(event.position.y)
		_minimap_ctrl.accept_event()
	elif event is InputEventScreenDrag and _minimap_dragging:
		_jump_cam_from_minimap(event.position.y)
		_minimap_ctrl.accept_event()


func _jump_cam_from_minimap(local_y: float) -> void:
	var frac := clampf(local_y / maxf(1.0, _minimap_ctrl.size.y), 0.0, 1.0)
	var vis_h := _get_visible_world_height()
	var min_y := vis_h * 0.4
	var max_y := maxf(min_y, _world_height - vis_h * 0.4)
	_cam_y = lerpf(min_y, max_y, frac)
	_clamp_camera()


func _build_settings_modal(root: Control, surf: String, cont: String, prim: String, on_prim: String, txt: String) -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.visible = false
	_settings_panel.add_theme_stylebox_override("panel", _pill(surf + "FA", 32, "#59483B", 2, 16))
	_settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	_settings_panel.offset_left = -390
	_settings_panel.offset_right = 390
	_settings_panel.offset_top = -390
	_settings_panel.offset_bottom = 390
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
	sclose.text = "×"
	sclose.custom_minimum_size = Vector2(72, 72)
	sclose.add_theme_font_size_override("font_size", 34)
	sclose.add_theme_stylebox_override("normal", _pill(cont, 22))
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

	var rbtn := _make_setting_btn("#5A2A27", txt)
	rbtn.text = tr("SET_RESET")
	rbtn.pressed.connect(func():
		_settings_panel.visible = false
		_reset_confirm_panel.visible = true
	)
	sv.add_child(rbtn)

	_reset_confirm_panel = PanelContainer.new()
	_reset_confirm_panel.visible = false
	_reset_confirm_panel.add_theme_stylebox_override("panel", _pill(surf + "FA", 32, "#59483B", 2, 16))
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
	rlbl.add_theme_font_size_override("font_size", 25)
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
	b.add_theme_stylebox_override("normal", _pill(bg, 22))
	b.add_theme_stylebox_override("pressed", _pill(bg, 22))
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
	if _minimap_ctrl:
		_minimap_ctrl.queue_redraw()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _jar_screen_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var w := minf(210.0, vp.x * 0.22)
	var h := 162.0
	return Rect2(vp.x * 0.5 - w * 0.5, _top_pad + 150.0, w, h)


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
				# Hold on sand to gather (never instant click-to-launch on quick tap!)
				_scoop_acc = 0.0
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
	_scoop_acc = 0.0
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
	var avg_val_mult := (_hand_value_sum / float(maxi(1, n))) if _hand_value_sum > 0.0 else 1.0
	var money := (float(n - golds) + float(golds) * float(st["gold_x"])) * float(st["value"]) * avg_val_mult * mult
	_pay_grains(n, money, golds > 0)

	var jar := _jar_screen_rect()
	var origin := _touch_screen if _touch_screen.length() > 1.0 else Vector2(get_viewport_rect().size.x * 0.5, get_viewport_rect().size.y * 0.65)
	var show := mini(n, 28)
	var dur := float(st["flight"])
	if not bool(_state.settings.get("reduced_motion", false)):
		for i in range(show):
			_flying.append({
				"start": origin + Vector2(_rng.randf_range(-18, 18), _rng.randf_range(-18, 18)),
				"target": Vector2(jar.position.x + jar.size.x * _rng.randf_range(0.28, 0.72), jar.position.y + jar.size.y * 0.70),
				"t": -float(i) * 0.012,
				"dur": dur,
				"gold": i < golds,
			})
	_spawn_float(jar.position + Vector2(jar.size.x + 14, jar.size.y * 0.52), "+%s €" % _fmt_money(money), Color("#FFD56B") if golds > 0 else Color("#F7EFE6"))
	if _combo > 0:
		_spawn_float(jar.position + Vector2(-120, jar.size.y * 0.52), tr("HUD_SERIES") % _combo, Color("#6CC4DA"))

	_hand_grains = 0
	_hand_golds = 0
	_hand_value_sum = 0.0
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
			var got := _sim.take_surface_grains(carry)
			if got > 0:
				_pay_grains(got, float(got) * float(st["value"]))

	var mole_target := int(st["moles"])
	while _moles.size() < mole_target:
		_moles.append({
			"x": _rng.randf_range(50.0, _world_width - 50.0),
			"y": _cam_y + _rng.randf_range(-60.0, 100.0),
			"vx": _rng.randf_range(-34.0, 34.0),
			"vy": _rng.randf_range(-14.0, 14.0),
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
			var got := _sim.scoop_at(Vector2(float(m["x"]), float(m["y"])), 14.0, take)
			if got <= 0:
				got = _sim.take_surface_grains(take)
			if got > 0:
				_pay_grains(got, float(got) * float(st["value"]))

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

	# Hold-on-sand scooping with depth-based stratum hardness & value bonus
	if _primary_touch >= 0 and _launch_cool <= 0.0 and not _tree_overlay.visible:
		var cap := int(st["cap"])
		if _hand_grains < cap:
			var surf := _sim.get_surface_y()
			var depth_f := clampf((_touch_world.y - surf) / maxf(1.0, _world_height - surf), 0.0, 1.0)
			var stratum := _state.get_stratum_at(depth_f)
			var hardness := maxf(0.5, float(stratum.get("hardness", 1.0)))
			var val_mult := float(stratum.get("value_mult", 1.0))
			_scoop_acc += (float(st["rate"]) / hardness) * dt
			var want := mini(cap - _hand_grains, int(floor(_scoop_acc)))
			if want > 0:
				var got := _sim.scoop_at(_touch_world, float(st["scoop_radius"]), want)
				if got > 0:
					_scoop_acc -= float(want)
					_hand_grains += got
					_hand_value_sum += float(got) * val_mult
					var gp := float(st["gold_p"])
					if gp > 0.0:
						for _k in range(mini(got, 20)):
							if _rng.randf() < gp:
								_hand_golds += 1
					_audio.play_scrape()
					FondoHaptics.tap_scoop()
				else:
					_scoop_acc = minf(_scoop_acc, 0.35)
		if _hand_grains >= cap and bool(st["auto_throw"]):
			_launch_hand()

	_step_helpers(dt, st)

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
	if _helpers_node:
		_helpers_node.queue_redraw()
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

	# Current geological stratum pill
	var surf := _sim.get_surface_y()
	var cam_depth := clampf((_cam_y - surf) / maxf(1.0, _world_height - surf), 0.0, 1.0)
	var cur_s := _state.get_stratum_at(cam_depth)
	var bonus_pct := int(round((float(cur_s.get("value_mult", 1.0)) - 1.0) * 100.0))
	_stratum_lbl.text = tr("HUD_STRATUM_FMT") % [tr(str(cur_s.get("name_key", "STRATUM_0"))), float(cur_s.get("hardness", 1.0)), bonus_pct]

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
		var build_num := int(_cfg.get("app", {}).get("build_number", 4))
		_debug_label.text = "\n".join(PackedStringArray([
			tr("DBG_FPS") % Engine.get_frames_per_second(),
			tr("DBG_GRAINS") % [FondoGameState.format_int(int(sim_stats.get("remaining", 0))), FondoGameState.format_int(int(sim_stats.get("visible", 0))), str(int(sim_stats.get("awake", 0)))],
			tr("DBG_SIM") % [float(sim_stats.get("step_ms", 0.0)), int(sim_stats.get("pending_wake", 0))],
			tr("DBG_MEM") % float(sim_stats.get("memory_mb", 0.0)),
			tr("DBG_GRAVITY") % [_smooth_gravity.x, _smooth_gravity.y],
			tr("DBG_BUILD") % build_num,
		]))


func _draw() -> void:
	var shaft_col := Color("#1C1510")
	var wall_col := Color("#35271C")
	var strata_col := Color("#463425")
	var rim_col := Color("#6E543E")

	draw_rect(Rect2(0.0, 0.0, _world_width, _world_height), shaft_col, true)
	draw_rect(Rect2(-240.0, -240.0, 240.0, _world_height + 480.0), wall_col, true)
	draw_rect(Rect2(_world_width, -240.0, 240.0, _world_height + 480.0), wall_col, true)
	draw_rect(Rect2(-240.0, _world_height, _world_width + 480.0, 480.0), wall_col, true)

	var sy := 0.0
	while sy < _world_height:
		draw_rect(Rect2(-240.0, sy, 238.0, 42.0), strata_col, true)
		draw_rect(Rect2(_world_width + 2.0, sy + 24.0, 238.0, 42.0), strata_col, true)
		sy += 155.0

	draw_line(Vector2(0.0, 0.0), Vector2(0.0, _world_height), rim_col, 3.5)
	draw_line(Vector2(_world_width, 0.0), Vector2(_world_width, _world_height), rim_col, 3.5)
	draw_line(Vector2(0.0, _world_height), Vector2(_world_width, _world_height), rim_col, 4.0)


func _draw_helpers_on_top() -> void:
	# Drawn at z_index=10 so ants and moles are ALWAYS visible on top of the sand!
	for ant in _ants:
		var ap := Vector2(float(ant["x"]), _sim.get_surface_y() + 2.0)
		_helpers_node.draw_circle(ap, 3.6, Color("#24150E"))
		_helpers_node.draw_circle(ap + Vector2(float(ant["dir"]) * 3.2, -0.5), 2.5, Color("#4D2B1A"))
	for m in _moles:
		var mp := Vector2(float(m["x"]), float(m["y"]))
		_helpers_node.draw_circle(mp, 9.0, Color("#4A3A32"))
		_helpers_node.draw_circle(mp + Vector2(3.8 if float(m["vx"]) >= 0 else -3.8, -1.0), 3.2, Color("#E3A394"))


func _draw_jar_and_vfx() -> void:
	var jar := _jar_screen_rect()
	var sc := 1.0 + _jar_bounce * 0.07
	var c := jar.get_center()
	var r := Rect2(c - jar.size * 0.5 * sc, jar.size * sc)

	# Soft ambient shadow beneath jar
	var shad := StyleBoxFlat.new()
	shad.bg_color = Color(0.0, 0.0, 0.0, 0.34)
	shad.set_corner_radius_all(36)
	_jar_overlay.draw_style_box(shad, Rect2(r.position + Vector2(18, r.size.y - 18), Vector2(r.size.x - 36, 26)))

	# Warm accumulated sand mound rising INSIDE the glass jar
	var body_top := r.position.y + r.size.y * 0.34
	var body_bot := r.position.y + r.size.y * 0.90
	var fill_h := (body_bot - body_top) * clampf(0.18 + _jar_fill * 0.72, 0.18, 0.90)
	var sand_st := StyleBoxFlat.new()
	sand_st.bg_color = Color("#DFAA60", 0.92)
	sand_st.corner_radius_bottom_left = 30
	sand_st.corner_radius_bottom_right = 30
	sand_st.corner_radius_top_left = 22
	sand_st.corner_radius_top_right = 12
	_jar_overlay.draw_style_box(sand_st, Rect2(r.position.x + r.size.x * 0.15, body_bot - fill_h, r.size.x * 0.70, fill_h))

	# Realistic Apothecary Glass Jar + Cork Sprite on top of the sand mound!
	if _jar_tex != null:
		_jar_overlay.draw_texture_rect(_jar_tex, r, false)
	else:
		var fallback := StyleBoxFlat.new()
		fallback.bg_color = Color(1.0, 1.0, 1.0, 0.16)
		fallback.border_color = Color("#FFF4E088")
		fallback.set_border_width_all(3)
		fallback.set_corner_radius_all(36)
		_jar_overlay.draw_style_box(fallback, r)

	# ON-TOP Tactile Gathering Ring + Radial Hold Fill + Live +N Counter at finger!
	if _primary_touch >= 0 and not _tree_overlay.visible:
		var st := _state.get_stats()
		var screen_r := maxf(38.0, float(st["scoop_radius"]) * _camera.zoom.x)
		# Soft warm halo
		_jar_overlay.draw_circle(_touch_screen, screen_r, Color("#F5B85C", 0.10))
		_jar_overlay.draw_arc(_touch_screen, screen_r, 0.0, TAU, 36, Color("#F5B85C", 0.45), 4.0, true)
		var fill_frac := clampf(_scoop_acc, 0.0, 1.0)
		if fill_frac > 0.01:
			_jar_overlay.draw_arc(_touch_screen, screen_r, -PI * 0.5, -PI * 0.5 + TAU * fill_frac, 36, Color("#FFE094", 0.96), 7.0, true)
		if _hand_grains > 0:
			var badge_txt := "+%d" % _hand_grains
			var bsz := _ui_font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 28)
			var bp := _touch_screen + Vector2(0.0, -screen_r - 22.0)
			var pill_st := StyleBoxFlat.new()
			pill_st.bg_color = Color("#241B14E8")
			pill_st.border_color = Color("#F5B85C")
			pill_st.set_border_width_all(2)
			pill_st.set_corner_radius_all(16)
			_jar_overlay.draw_style_box(pill_st, Rect2(bp - Vector2(bsz.x * 0.5 + 14.0, 22.0), Vector2(bsz.x + 28.0, 38.0)))
			_jar_overlay.draw_string(_ui_font, bp + Vector2(-bsz.x * 0.5, 6.0), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#FFE094"))

	# Flying sand & gold grains
	for f in _flying:
		var t := float(f["t"]) / maxf(0.05, float(f["dur"]))
		if t < 0.0 or t > 1.0:
			continue
		var s: Vector2 = f["start"]
		var e: Vector2 = f["target"]
		var p := s.lerp(e, t) + Vector2(0.0, -sin(t * PI) * 120.0)
		var col := Color("#FFD56B") if bool(f["gold"]) else Color("#E8B76A")
		_jar_overlay.draw_circle(p, 8.0 if bool(f["gold"]) else 5.5, col)

	# Floating +€ and combo popups using Fredoka font
	for fl in _floats:
		var alpha := clampf(1.0 - float(fl["t"]) / 1.1, 0.0, 1.0)
		var pos: Vector2 = fl["pos"] + Vector2(0.0, -float(fl["t"]) * 65.0)
		var col: Color = fl["col"]
		col.a = alpha
		_jar_overlay.draw_string(_ui_font, pos, str(fl["txt"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, col)
