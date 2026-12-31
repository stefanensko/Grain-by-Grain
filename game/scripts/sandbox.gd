extends Node2D

enum GravityMode { TILT, DOWN, LEFT, RIGHT, UP }

const CONFIG_PATH := "res://data/sandbox_config.json"

var _cfg: Dictionary = {}
var _state: FondoGameState
var _sim: SandSim
var _audio: FondoSandAudio
var _updater: FondoUpdater
var _furnace_3d: FondoFurnace3D
var _tree_overlay: FondoTreeOverlay
var _relic_chamber: FondoRelicChamber
var _ending_parallax: FondoEndingParallax
var _title_screen: FondoTitleScreen

var _multimesh_node: MultiMeshInstance2D
var _multimesh: MultiMesh
var _shader_mat: ShaderMaterial
var _camera: Camera2D
var _embedded_node: Node2D
var _helpers_node: Node2D
var _stage_overlay: Control
var _minimap_ctrl: Control

# High-craft 2.5D art assets
var _wall_tex: Texture2D
var _jar_tex: Texture2D
var _pyramid_tex: Texture2D
var _ui_font: Font

var _world_width: float = 432.0
var _world_height: float = 11000.0
var _initial_surface_y: float = 420.0
var _headroom: float = 420.0
var _max_instances: int = 120000
var _gravity_mag: float = 1000.0
var _awake_budgets: Array = [5000, 10000]
var _budget_idx: int = 0
var _smooth_gravity: Vector2 = Vector2(0.0, 1000.0)

# Camera & Zoom state (1.0x full shaft -> 4.5x macro grain view!)
var _user_zoom: float = 1.0
var _zoom_presets: Array[float] = [1.0, 2.0, 3.8]
var _zoom_preset_idx: int = 0
var _cam_x: float = 216.0
var _cam_y: float = 0.0
var _cam_glide_target: float = -1.0

# Gameplay state: Manual Drag-to-Furnace Hand Pouch & World-Space Wedged Giara (Strato 2+)
var _hand_grains: int = 0
var _hand_golds: int = 0
var _hand_value_sum: float = 0.0
var _carrying_hand: bool = false
var _touch_start_screen: Vector2 = Vector2.ZERO

var _jar_grains: int = 0
var _jar_golds: int = 0
var _jar_value_sum: float = 0.0
var _jar_world_x: float = 104.0
var _jar_world_pos: Vector2 = Vector2.ZERO
var _jar_drag_screen_pos: Vector2 = Vector2.ZERO
var _dragging_jar: bool = false
var _jar_touch_idx: int = -1
var _auto_ascending: bool = false

var _scoop_acc: float = 0.0
var _launch_cool: float = 0.0
var _combo: int = 0
var _combo_timer: float = 0.0
var _shown_coins: float = 0.0
var _furnace_flare: float = 0.0
var _fire_phase: float = 0.0
var _machine_acc: float = 0.0
var _pulley_timers: Array[float] = [0.0, 1.6]
var _pulley_blocked: bool = false
var _compact_blocked: bool = false
var _compact_warn_timer: float = 0.0
var _toast_msg: String = ""
var _toast_timer: float = 0.0
var _pyr_initial_cover: int = 1
var _pyr_cover_now: int = 0
var _pyr_uncover_pct: int = 0
var _relic_check_timer: float = 0.0
var _sector_relics: Array = []
var _save_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

# Visual particles & physical helpers
var _flying: Array = []   # [{start, target, t, dur, gold}]
var _embers: Array = []   # [{pos, vel, t, dur, col}]
var _floats: Array = []   # [{pos, txt, t, col}]
var _ants: Array = []
var _moles: Array = []

# Multi-touch tracking
var _touches: Dictionary = {}
var _touch_times: Dictionary = {}
var _primary_touch: int = -1
var _touch_world: Vector2 = Vector2.ZERO
var _touch_screen: Vector2 = Vector2.ZERO
var _pinch_prev_dist: float = 0.0
var _pinch_prev_mid: Vector2 = Vector2.ZERO
var _minimap_dragging: bool = false

# UI nodes (isolated CanvasLayers guarantee zero bleed/compenetration across pages!)
var _canvas: CanvasLayer
var _tree_canvas: CanvasLayer
var _relic_canvas: CanvasLayer
var _story_canvas: CanvasLayer
var _title_canvas: CanvasLayer
var _modal_canvas: CanvasLayer
var _updater_canvas: CanvasLayer
var _hud_root: Control
var _coins_lbl: Label
var _left_lbl: Label
var _progress_bar: ProgressBar
var _hand_panel: PanelContainer
var _hand_tool_ico: Control
var _hand_tool_lbl: Label
var _hand_count_lbl: Label
var _hand_bar: ProgressBar
var _tree_btn: Button
var _tree_badge: Label
var _relic_btn: Button
var _zoom_btn: Button
var _to_furnace_btn: Button
var _to_dig_btn: Button
var _pyramid_btn: Button
var _hint_lbl: Label
var _tut_panel: PanelContainer
var _tut_lbl: Label
var _stratum_lbl: Label
var _debug_panel: PanelContainer
var _debug_label: Label
var _budget_btn: Button
var _settings_backdrop: Control
var _settings_panel: PanelContainer
var _reset_backdrop: Control
var _reset_confirm_panel: PanelContainer
var _set_audio_btn: Button
var _set_haptics_btn: Button
var _set_motion_btn: Button
var _set_grav_btn: Button
var _set_debug_btn: Button
var _set_replay_end_btn: Button
var _snd_icon_ctrl: Control
var _update_panel: PanelContainer
var _update_label: Label
var _update_install_btn: Button
var _top_pad: float = 52.0
var _bot_pad: float = 44.0


static func _fill_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH


func _sync_overlay_visibility() -> void:
	if _hud_root == null:
		return
	var full_page_open := (_title_screen != null and _title_screen.visible) or (_tree_overlay != null and _tree_overlay.visible) or (_relic_chamber != null and _relic_chamber.visible) or (_ending_parallax != null and _ending_parallax.visible)
	_hud_root.visible = not full_page_open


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
	_refresh_hud(_state.get_stats(), _sim.get_stats())

	# Always greet the player with the dedicated Title Screen (Gioca / Storia / Impostazioni)
	if _title_screen != null:
		_title_screen.refresh_from_state(_state)
		_title_screen.visible = true
		_sync_overlay_visibility()


func _reset_all_input_state() -> void:
	_touches.clear()
	_touch_times.clear()
	_primary_touch = -1
	_carrying_hand = false
	_dragging_jar = false
	_jar_touch_idx = -1
	_auto_ascending = false
	_minimap_dragging = false
	_pinch_prev_dist = 0.0
	_scoop_acc = 0.0
	_launch_cool = 0.0
	_compact_blocked = false
	if _furnace_3d != null:
		_furnace_3d.set_drop_hover(false)
	if _tree_overlay != null:
		_tree_overlay.reset_input_state()
	if get_tree() != null:
		get_tree().paused = false
	set_process(true)
	set_process_unhandled_input(true)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_reset_all_input_state()
			if _state != null:
				FondoSaveManager.save_atomic(_state)
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_reset_all_input_state()
			_update_camera_fit()
			queue_redraw()
			if _stage_overlay:
				_stage_overlay.queue_redraw()
		NOTIFICATION_WM_CLOSE_REQUEST:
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

	# World-space 3D Furnace sitting at the top of the excavation shaft!
	_furnace_3d = FondoFurnace3D.new()
	_furnace_3d.z_index = 4
	add_child(_furnace_3d)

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

	_embedded_node = Node2D.new()
	_embedded_node.z_index = 5
	_embedded_node.draw.connect(_draw_embedded_behind_sand)
	add_child(_embedded_node)

	_multimesh_node = MultiMeshInstance2D.new()
	_multimesh_node.z_index = 6
	_multimesh_node.multimesh = _multimesh
	_multimesh_node.material = _shader_mat
	add_child(_multimesh_node)

	_helpers_node = Node2D.new()
	_helpers_node.z_index = 10
	_helpers_node.draw.connect(_draw_helpers_on_top)
	add_child(_helpers_node)

	_wall_tex = load("res://assets/textures/sandstone_wall.png") as Texture2D
	_jar_tex = load("res://assets/textures/glass_jar.png") as Texture2D
	_pyramid_tex = load("res://assets/textures/pyramid_monument.png") as Texture2D
	_ui_font = load("res://assets/fonts/Fredoka.ttf") as Font
	if _ui_font == null:
		_ui_font = ThemeDB.fallback_font

	_sim = SandSim.new()


func _init_simulation() -> void:
	var sb: Dictionary = _cfg.get("sandbox", {})
	var seed_val := int(sb.get("default_seed", 202601)) + _state.current_sector * 9973
	var rem := maxi(0, _state.grains_per_sector - _state.sector_sold)
	_sim.init(rem, _world_width, seed_val, _headroom)
	_sim.set_awake_budget(int(_awake_budgets[_budget_idx]))
	_world_height = _sim.get_world_height()
	_initial_surface_y = _sim.get_surface_y()

	# Mount the 3D Furnace PERMANENTLY at the top of the shaft (_headroom), NEVER following the sand surface down!
	_furnace_3d.setup(_world_width, _headroom + 4.0)

	# In Sector 5, embed the solid Monumental Pyramid at the bottom so sand buries its exterior flanks & apex!
	if _state.current_sector == _state.total_sectors - 1:
		var pyr_h := 340.0
		var pyr_hw := 190.0
		_sim.set_pyramid_solid(true, _world_width * 0.5, _world_height - pyr_h, pyr_hw, _world_height)
		_pyr_cover_now = _sim.count_grains_covering_pyramid()
		_pyr_initial_cover = maxi(1, _pyr_cover_now)
		_pyr_uncover_pct = 0 if _pyr_cover_now > 45 else 100
		if _pyr_cover_now <= 45:
			_state.pyramid_exterior_freed = true
	else:
		_sim.set_pyramid_solid(false, 0.0, 0.0, 0.0, 0.0)
		_pyr_cover_now = 0
		_pyr_initial_cover = 1
		_pyr_uncover_pct = 0

	_multimesh.custom_aabb = AABB(
		Vector3(-400.0, -600.0, -10.0),
		Vector3(_world_width + 800.0, _world_height + 1200.0, 20.0)
	)

	_shader_mat.set_shader_parameter("surface_y", _initial_surface_y)
	_shader_mat.set_shader_parameter("world_height", _world_height)
	_sector_relics = _state.get_sector_relics(_state.current_sector, _world_width, _initial_surface_y, _world_height)

	# Position wedged Giara embedded into the sand on the left side of the dig
	_jar_world_x = 108.0
	var jar_col_y := _sim.get_column_surface_y(_jar_world_x, 15.0)
	_jar_world_pos = Vector2(_jar_world_x, minf(_world_height - 28.0, jar_col_y - 19.0))

	# Carve C++ solid pockets for buried Relics (& upper waist of wedged Giara so real sand grains bury its lower third!)
	_sync_world_obstacles(true)
	for rel in _sector_relics:
		var rx := float(rel["x"])
		var ry := float(rel["y"])
		var rs := float(rel["size"])
		var above := _sim.count_grains_in_rect(rx - rs * 0.80, maxf(0.0, ry - rs * 2.3), rx + rs * 0.80, ry - rs * 0.65)
		rel["initial_above"] = maxi(1, above)
		rel["above_now"] = above
		if above <= 4:
			rel["uncovered"] = true

	_cam_x = _world_width * 0.5
	_cam_y = _min_cam_y()
	_cam_glide_target = -1.0
	_hand_grains = 0
	_hand_golds = 0
	_hand_value_sum = 0.0
	_carrying_hand = false
	_jar_grains = 0
	_jar_golds = 0
	_jar_value_sum = 0.0
	_scoop_acc = 0.0
	_pulley_blocked = false
	_compact_blocked = false
	_ants.clear()
	_moles.clear()
	_clamp_camera()
	queue_redraw()


func _sync_world_obstacles(carve_sleeping: bool) -> void:
	var xyr := PackedFloat32Array()
	for rel in _sector_relics:
		if not bool(rel["found"]):
			xyr.append(float(rel["x"]))
			xyr.append(float(rel["y"]))
			xyr.append(float(rel["size"]) * 0.88)
	var st := _state.get_stats()
	if bool(st["has_jar"]) and not _dragging_jar and _jar_world_pos.length() > 1.0 and not carve_sleeping:
		# Awake grains deflect off the wedged glass waist while sleeping surface grains naturally bury its bottom 30%!
		xyr.append(_jar_world_pos.x)
		xyr.append(_jar_world_pos.y + 8.0)
		xyr.append(14.0)
	_sim.set_obstacles(xyr, carve_sleeping)


func _show_toast(msg: String, duration: float = 3.2) -> void:
	_toast_msg = msg
	_toast_timer = duration


func _pill(hex: String, radius: int = 28, border_hex: String = "", border_w: int = 0, shadow_sz: int = 0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(hex)
	st.set_corner_radius_all(radius)
	if border_w > 0 and not border_hex.is_empty():
		st.border_color = Color(border_hex)
		st.set_border_width_all(border_w)
	if shadow_sz > 0:
		st.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		st.shadow_size = shadow_sz
		st.shadow_offset = Vector2(0, 5)
	st.content_margin_left = 22
	st.content_margin_right = 22
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	return st


func _top_hud_bottom_y() -> float:
	return _top_pad + 204.0


func _setup_ui() -> void:
	var theme_cfg: Dictionary = _cfg.get("theme", {})
	var prim := "#F4B254"
	var on_prim := "#261505"
	var txt := "#FFF6EB"
	var txt2 := "#E3D2BE"

	var safe := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	if win_size.y > 0 and safe.size.y > 0:
		var scale_y := 2400.0 / float(win_size.y)
		_top_pad = maxf(44.0, float(safe.position.y) * scale_y + 14.0)
		_bot_pad = maxf(40.0, float(win_size.y - (safe.position.y + safe.size.y)) * scale_y + 14.0)

	# Layer 10: Gameplay Stage & Compact Floating HUD (3D Furnace lives in world space below this!)
	_canvas = CanvasLayer.new()
	_canvas.layer = 10
	add_child(_canvas)

	_hud_root = Control.new()
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_hud_root)
	_fill_rect(_hud_root)

	_stage_overlay = Control.new()
	_stage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_overlay.draw.connect(_draw_stage_overlay)
	_hud_root.add_child(_stage_overlay)
	_fill_rect(_stage_overlay)

	# 1. Compact Floating Top Bar (Settings | Wallet Pill | Sound)
	var top_bar := HBoxContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 24
	top_bar.offset_right = -24
	top_bar.offset_top = _top_pad
	top_bar.offset_bottom = _top_pad + 122
	top_bar.add_theme_constant_override("separation", 16)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(top_bar)

	var set_btn := Button.new()
	set_btn.custom_minimum_size = Vector2(92, 92)
	set_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	FondoUI.apply_bronze_button(set_btn, 18, 0, 0)
	set_btn.pressed.connect(func():
		_refresh_settings_labels()
		_settings_backdrop.visible = not _settings_backdrop.visible
	)
	var gear_icon := Control.new()
	gear_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_icon.draw.connect(func(): _draw_gear_icon(gear_icon))
	set_btn.add_child(gear_icon)
	_fill_rect(gear_icon)
	top_bar.add_child(set_btn)

	var left_sp := Control.new()
	left_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(left_sp)

	var wallet_panel := PanelContainer.new()
	wallet_panel.custom_minimum_size = Vector2(540, 120)
	wallet_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wallet_panel.add_theme_stylebox_override("panel", FondoUI.plate_dark(18, 28, 10))
	top_bar.add_child(wallet_panel)

	var wv := VBoxContainer.new()
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	wv.add_theme_constant_override("separation", 4)
	wallet_panel.add_child(wv)

	_coins_lbl = Label.new()
	_coins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coins_lbl.add_theme_font_size_override("font_size", 42)
	_coins_lbl.add_theme_color_override("font_color", FondoUI.COL_GOLD_HI)
	wv.add_child(_coins_lbl)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 12)
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color("#120C08")
	pbg.set_corner_radius_all(4)
	pbg.border_width_top = 1
	pbg.border_color = Color("#3F2E20")
	var pfg := StyleBoxFlat.new()
	pfg.bg_color = FondoUI.COL_GOLD_BODY
	pfg.set_corner_radius_all(4)
	_progress_bar.add_theme_stylebox_override("background", pbg)
	_progress_bar.add_theme_stylebox_override("fill", pfg)
	wv.add_child(_progress_bar)

	_left_lbl = Label.new()
	_left_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_lbl.add_theme_font_size_override("font_size", 20)
	_left_lbl.add_theme_color_override("font_color", FondoUI.COL_TEXT_SUB)
	wv.add_child(_left_lbl)

	var right_sp := Control.new()
	right_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(right_sp)

	var snd_btn := Button.new()
	snd_btn.custom_minimum_size = Vector2(92, 92)
	snd_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	FondoUI.apply_bronze_button(snd_btn, 18, 0, 0)
	snd_btn.pressed.connect(func():
		_state.settings["audio"] = not bool(_state.settings.get("audio", true))
		_apply_settings()
		FondoSaveManager.save_atomic(_state)
	)
	_snd_icon_ctrl = Control.new()
	_snd_icon_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_snd_icon_ctrl.draw.connect(func(): _draw_sound_icon(_snd_icon_ctrl))
	snd_btn.add_child(_snd_icon_ctrl)
	_fill_rect(_snd_icon_ctrl)
	top_bar.add_child(snd_btn)

	# 2. Sub-Bar Strip directly under Top Bar: Sigillo X/8 | Stratum & Hardness | 1x Zoom
	var sub_bar := HBoxContainer.new()
	sub_bar.anchor_left = 0.0
	sub_bar.anchor_right = 1.0
	sub_bar.anchor_top = 0.0
	sub_bar.anchor_bottom = 0.0
	sub_bar.offset_left = 24
	sub_bar.offset_right = -24
	sub_bar.offset_top = _top_pad + 132.0
	sub_bar.offset_bottom = _top_pad + 196.0
	sub_bar.add_theme_constant_override("separation", 12)
	sub_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(sub_bar)

	_relic_btn = Button.new()
	_relic_btn.text = tr("HUD_BTN_RELICS") % 0
	_relic_btn.custom_minimum_size = Vector2(186, 62)
	_relic_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_relic_btn.add_theme_font_size_override("font_size", 22)
	FondoUI.apply_bronze_button(_relic_btn, 4, 14, 8)
	_relic_btn.pressed.connect(func():
		_reset_all_input_state()
		_relic_chamber.open_chamber()
		_sync_overlay_visibility()
	)
	sub_bar.add_child(_relic_btn)

	_stratum_lbl = Label.new()
	_stratum_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stratum_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stratum_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stratum_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stratum_lbl.custom_minimum_size = Vector2(0, 58)
	_stratum_lbl.add_theme_font_size_override("font_size", 21)
	_stratum_lbl.add_theme_color_override("font_color", FondoUI.COL_PAPYRUS)
	_stratum_lbl.add_theme_stylebox_override("normal", FondoUI.plate_inset(3, 14, 8))
	sub_bar.add_child(_stratum_lbl)

	_zoom_btn = Button.new()
	_zoom_btn.text = "1×"
	_zoom_btn.custom_minimum_size = Vector2(92, 62)
	_zoom_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zoom_btn.add_theme_font_size_override("font_size", 25)
	FondoUI.apply_bronze_button(_zoom_btn, 4, 10, 8)
	_zoom_btn.pressed.connect(_on_cycle_zoom)
	sub_bar.add_child(_zoom_btn)

	# Quick Shaft Elevator Slabs (appear ONLY when 3D Furnace is off-screen above, or Dig frontier is off-screen below!)
	_to_furnace_btn = Button.new()
	_to_furnace_btn.visible = false
	_to_furnace_btn.text = tr("HUD_BTN_TO_FURNACE")
	_to_furnace_btn.anchor_left = 0.5
	_to_furnace_btn.anchor_right = 0.5
	_to_furnace_btn.anchor_top = 0.0
	_to_furnace_btn.anchor_bottom = 0.0
	_to_furnace_btn.offset_left = -132
	_to_furnace_btn.offset_right = 132
	_to_furnace_btn.offset_top = _top_hud_bottom_y() + 10.0
	_to_furnace_btn.offset_bottom = _top_hud_bottom_y() + 74.0
	_to_furnace_btn.add_theme_font_size_override("font_size", 24)
	FondoUI.apply_gold_button(_to_furnace_btn, 4, 16, 8)
	_to_furnace_btn.pressed.connect(func():
		_cam_glide_target = _min_cam_y()
	)
	_hud_root.add_child(_to_furnace_btn)

	_to_dig_btn = Button.new()
	_to_dig_btn.visible = false
	_to_dig_btn.text = tr("HUD_BTN_TO_DIG")
	_to_dig_btn.anchor_left = 0.5
	_to_dig_btn.anchor_right = 0.5
	_to_dig_btn.anchor_top = 0.0
	_to_dig_btn.anchor_bottom = 0.0
	_to_dig_btn.offset_left = -164
	_to_dig_btn.offset_right = 164
	_to_dig_btn.offset_top = _top_hud_bottom_y() + 510.0
	_to_dig_btn.offset_bottom = _top_hud_bottom_y() + 574.0
	_to_dig_btn.add_theme_font_size_override("font_size", 23)
	FondoUI.apply_bronze_button(_to_dig_btn, 4, 16, 8)
	_to_dig_btn.pressed.connect(func():
		_cam_glide_target = _dig_surface_cam_y()
	)
	_hud_root.add_child(_to_dig_btn)

	# 3. Sleek Right-Edge 5-Strata Depth Minimap (with Golden Relic Diamond Markers!)
	_minimap_ctrl = Control.new()
	_minimap_ctrl.anchor_left = 1.0
	_minimap_ctrl.anchor_right = 1.0
	_minimap_ctrl.anchor_top = 0.0
	_minimap_ctrl.anchor_bottom = 1.0
	_minimap_ctrl.offset_left = -58
	_minimap_ctrl.offset_right = -14
	_minimap_ctrl.offset_top = _top_hud_bottom_y() + 18.0
	_minimap_ctrl.offset_bottom = -(_bot_pad + 236.0)
	_minimap_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_minimap_ctrl.draw.connect(_draw_depth_minimap)
	_minimap_ctrl.gui_input.connect(_on_minimap_input)
	_hud_root.add_child(_minimap_ctrl)

	# 4. Contextual Banner Slot above Bottom Bar (Tutorial / Toast / Pyramid Final CTA / Hints — never overlapping!)
	_pyramid_btn = Button.new()
	_pyramid_btn.visible = false
	_pyramid_btn.text = tr("HUD_PYRAMID_BTN")
	_pyramid_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pyramid_btn.anchor_left = 0.0
	_pyramid_btn.anchor_right = 1.0
	_pyramid_btn.anchor_top = 1.0
	_pyramid_btn.anchor_bottom = 1.0
	_pyramid_btn.offset_left = 34
	_pyramid_btn.offset_right = -34
	_pyramid_btn.offset_top = -(_bot_pad + 246.0)
	_pyramid_btn.offset_bottom = -(_bot_pad + 148.0)
	_pyramid_btn.add_theme_font_size_override("font_size", 25)
	FondoUI.apply_gold_button(_pyramid_btn, 18, 22, 12)
	_pyramid_btn.pressed.connect(func():
		_state.ending_completed = true
		FondoSaveManager.save_atomic(_state)
		_ending_parallax.play_ending()
		_sync_overlay_visibility()
	)
	_hud_root.add_child(_pyramid_btn)

	_hint_lbl = Label.new()
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl.anchor_left = 0.0
	_hint_lbl.anchor_right = 1.0
	_hint_lbl.anchor_top = 1.0
	_hint_lbl.anchor_bottom = 1.0
	_hint_lbl.offset_left = 34
	_hint_lbl.offset_right = -34
	_hint_lbl.offset_top = -(_bot_pad + 234.0)
	_hint_lbl.offset_bottom = -(_bot_pad + 148.0)
	_hint_lbl.add_theme_font_size_override("font_size", 23)
	_hint_lbl.add_theme_color_override("font_color", FondoUI.COL_TEXT)
	_hint_lbl.add_theme_stylebox_override("normal", FondoUI.plate_dark(4, 18, 10))
	_hud_root.add_child(_hint_lbl)

	# 4b. Dedicated Mid-Screen Tutorial Card (impossible to miss, click-through so you can dig/drag right through it!)
	_tut_panel = PanelContainer.new()
	_tut_panel.visible = false
	_tut_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tut_panel.anchor_left = 0.08
	_tut_panel.anchor_right = 0.92
	_tut_panel.anchor_top = 0.43
	_tut_panel.anchor_bottom = 0.43
	_tut_panel.offset_top = -68.0
	_tut_panel.offset_bottom = 68.0
	_tut_panel.add_theme_stylebox_override("panel", FondoUI.plate_papyrus(4, 24, 18))
	_hud_root.add_child(_tut_panel)

	_tut_lbl = Label.new()
	_tut_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tut_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tut_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tut_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tut_lbl.add_theme_font_size_override("font_size", 28)
	_tut_lbl.add_theme_color_override("font_color", FondoUI.COL_INK)
	_tut_panel.add_child(_tut_lbl)

	# 5. Bottom One-Handed Architectural Dock (Carved Stone Tool Load Slab + Terracotta Albero Slab)
	var bot_bar := HBoxContainer.new()
	bot_bar.anchor_left = 0.0
	bot_bar.anchor_right = 1.0
	bot_bar.anchor_top = 1.0
	bot_bar.anchor_bottom = 1.0
	bot_bar.offset_left = 24
	bot_bar.offset_right = -24
	bot_bar.offset_top = -(_bot_pad + 132.0)
	bot_bar.offset_bottom = -_bot_pad
	bot_bar.add_theme_constant_override("separation", 18)
	bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(bot_bar)

	_hand_panel = PanelContainer.new()
	_hand_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_panel.add_theme_stylebox_override("panel", FondoUI.plate_dark(4, 22, 14))
	bot_bar.add_child(_hand_panel)

	var hand_hbox := HBoxContainer.new()
	hand_hbox.add_theme_constant_override("separation", 16)
	hand_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_panel.add_child(hand_hbox)

	_hand_tool_ico = Control.new()
	_hand_tool_ico.custom_minimum_size = Vector2(52, 52)
	_hand_tool_ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hand_tool_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_tool_ico.draw.connect(func(): _draw_active_tool_icon(_hand_tool_ico))
	hand_hbox.add_child(_hand_tool_ico)

	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.add_theme_constant_override("separation", 10)
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand_hbox.add_child(hv)

	var hr := HBoxContainer.new()
	hr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_child(hr)

	_hand_tool_lbl = Label.new()
	_hand_tool_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_tool_lbl.add_theme_font_size_override("font_size", 32)
	_hand_tool_lbl.add_theme_color_override("font_color", FondoUI.COL_TEXT)
	hr.add_child(_hand_tool_lbl)

	_hand_count_lbl = Label.new()
	_hand_count_lbl.add_theme_font_size_override("font_size", 30)
	_hand_count_lbl.add_theme_color_override("font_color", FondoUI.COL_GOLD_HI)
	hr.add_child(_hand_count_lbl)

	_hand_bar = ProgressBar.new()
	_hand_bar.min_value = 0.0
	_hand_bar.max_value = 1.0
	_hand_bar.show_percentage = false
	_hand_bar.custom_minimum_size = Vector2(0, 16)
	_hand_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hbg := StyleBoxFlat.new()
	hbg.bg_color = Color("#120C08")
	hbg.set_corner_radius_all(2)
	hbg.border_width_top = 2
	hbg.border_color = Color("#574A3E")
	var hfg := StyleBoxFlat.new()
	hfg.bg_color = FondoUI.COL_TERRACOTTA_HI
	hfg.set_corner_radius_all(2)
	_hand_bar.add_theme_stylebox_override("background", hbg)
	_hand_bar.add_theme_stylebox_override("fill", hfg)
	hv.add_child(_hand_bar)

	_tree_btn = Button.new()
	_tree_btn.text = ""
	_tree_btn.custom_minimum_size = Vector2(286, 132)
	FondoUI.apply_gold_button(_tree_btn, 4, 16, 12)
	_tree_btn.pressed.connect(func():
		_reset_all_input_state()
		_tree_overlay.open_tree()
		_sync_overlay_visibility()
	)
	bot_bar.add_child(_tree_btn)

	var tree_btn_content := HBoxContainer.new()
	tree_btn_content.alignment = BoxContainer.ALIGNMENT_CENTER
	tree_btn_content.add_theme_constant_override("separation", 12)
	tree_btn_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tree_btn.add_child(tree_btn_content)
	_fill_rect(tree_btn_content)

	var tree_ico := Control.new()
	tree_ico.custom_minimum_size = Vector2(46, 46)
	tree_ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tree_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tree_ico.draw.connect(func(): _draw_tree_icon(tree_ico, FondoUI.COL_PAPYRUS))
	tree_btn_content.add_child(tree_ico)

	var tree_txt := Label.new()
	tree_txt.text = tr("HUD_BTN_TREE")
	tree_txt.add_theme_font_size_override("font_size", 35)
	tree_txt.add_theme_color_override("font_color", FondoUI.COL_PAPYRUS)
	tree_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tree_btn_content.add_child(tree_txt)

	_tree_badge = Label.new()
	_tree_badge.visible = false
	_tree_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tree_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tree_badge.anchor_left = 1.0
	_tree_badge.anchor_right = 1.0
	_tree_badge.anchor_top = 0.0
	_tree_badge.anchor_bottom = 0.0
	_tree_badge.offset_left = -52
	_tree_badge.offset_right = 6
	_tree_badge.offset_top = -14
	_tree_badge.offset_bottom = 44
	_tree_badge.add_theme_font_size_override("font_size", 26)
	_tree_badge.add_theme_color_override("font_color", Color("#0B2420"))
	var bdg_st := StyleBoxFlat.new()
	bdg_st.bg_color = Color("#45D5BE")
	bdg_st.set_corner_radius_all(12)
	bdg_st.border_width_top = 2
	bdg_st.border_width_left = 2
	bdg_st.border_width_right = 2
	bdg_st.border_width_bottom = 4
	bdg_st.border_color = Color("#1B776A")
	bdg_st.content_margin_left = 6
	bdg_st.content_margin_right = 6
	bdg_st.content_margin_top = 4
	bdg_st.content_margin_bottom = 4
	_tree_badge.add_theme_stylebox_override("normal", bdg_st)
	_tree_btn.add_child(_tree_badge)

	# 6. Collapsible Debug Panel cleanly positioned below sub-bar
	_debug_panel = PanelContainer.new()
	_debug_panel.visible = bool(_state.settings.get("debug", false))
	_debug_panel.add_theme_stylebox_override("panel", FondoUI.plate_dark(14, 16, 12))
	_debug_panel.position = Vector2(24, _top_hud_bottom_y() + 18.0)
	_hud_root.add_child(_debug_panel)

	var dbg_v := VBoxContainer.new()
	dbg_v.add_theme_constant_override("separation", 8)
	_debug_panel.add_child(dbg_v)
	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 21)
	_debug_label.add_theme_color_override("font_color", FondoUI.COL_TEXT)
	dbg_v.add_child(_debug_label)

	_budget_btn = Button.new()
	_budget_btn.text = "Budget: 5K"
	_budget_btn.add_theme_font_size_override("font_size", 21)
	FondoUI.apply_bronze_button(_budget_btn, 12, 12, 6)
	_budget_btn.pressed.connect(func():
		_budget_idx = (_budget_idx + 1) % _awake_budgets.size()
		var b := int(_awake_budgets[_budget_idx])
		_sim.set_awake_budget(b)
		_budget_btn.text = "Budget: %dK" % (b / 1000)
	)
	dbg_v.add_child(_budget_btn)

	# Layer 20: Dedicated Full-Screen Upgrade Tree Page
	_tree_canvas = CanvasLayer.new()
	_tree_canvas.layer = 20
	add_child(_tree_canvas)
	_tree_overlay = FondoTreeOverlay.new()
	_tree_canvas.add_child(_tree_overlay)
	_tree_overlay.setup(_state, theme_cfg, _top_pad, _bot_pad)
	_tree_overlay.purchased.connect(_on_upgrade_purchased)
	_tree_overlay.closed.connect(_sync_overlay_visibility)

	# Layer 25: Dedicated Full-Screen Relics & Solar Seal Page
	_relic_canvas = CanvasLayer.new()
	_relic_canvas.layer = 25
	add_child(_relic_canvas)
	_relic_chamber = FondoRelicChamber.new()
	_relic_canvas.add_child(_relic_chamber)
	_relic_chamber.setup(_state, _top_pad, _bot_pad)
	_relic_chamber.closed.connect(_sync_overlay_visibility)

	# Layer 30: Dedicated Full-Screen Parallax Story Player (Lore Intro & Pyramid Finale)
	_story_canvas = CanvasLayer.new()
	_story_canvas.layer = 30
	add_child(_story_canvas)
	_ending_parallax = FondoEndingParallax.new()
	_story_canvas.add_child(_ending_parallax)
	_ending_parallax.setup(_top_pad, _bot_pad)
	_ending_parallax.finished.connect(func(chapter: String):
		_reset_all_input_state()
		_sync_overlay_visibility()
		if chapter == "lore":
			_state.lore_seen = true
			_state.lore_parallax_seen = true
			_state.lore_v8_seen = true
			FondoSaveManager.save_atomic(_state)
	)

	# Layer 35: Dedicated Full-Screen Title / Start Menu (Gioca, Storia, Impostazioni)
	_title_canvas = CanvasLayer.new()
	_title_canvas.layer = 35
	add_child(_title_canvas)
	_title_screen = FondoTitleScreen.new()
	_title_canvas.add_child(_title_screen)
	var app_cfg: Dictionary = _cfg.get("app", {})
	var ver_str := "v%s • Build %d" % [str(app_cfg.get("version_name", "0.11.0")), int(app_cfg.get("build_number", 11))]
	_title_screen.setup(_top_pad, _bot_pad, ver_str)
	_title_screen.play_pressed.connect(func():
		_reset_all_input_state()
		if not _state.lore_v8_seen:
			_ending_parallax.play_lore()
		_sync_overlay_visibility()
	)
	_title_screen.lore_pressed.connect(func():
		_title_screen.visible = false
		_reset_all_input_state()
		_ending_parallax.play_lore()
		_sync_overlay_visibility()
	)
	_title_screen.settings_pressed.connect(func():
		_refresh_settings_labels()
		_settings_backdrop.visible = true
	)

	# Layer 40: Centered Settings & Reset Modals
	_modal_canvas = CanvasLayer.new()
	_modal_canvas.layer = 40
	add_child(_modal_canvas)
	_build_settings_modal(_modal_canvas, "#261D16", "#3A2C21", prim, on_prim, txt)

	# Layer 50: Topmost OTA Updater Banner
	_updater_canvas = CanvasLayer.new()
	_updater_canvas.layer = 50
	add_child(_updater_canvas)

	_update_panel = PanelContainer.new()
	_update_panel.visible = false
	_update_panel.add_theme_stylebox_override("panel", FondoUI.plate_dark(4, 20, 14))
	_update_panel.anchor_left = 0.0
	_update_panel.anchor_right = 1.0
	_update_panel.anchor_top = 0.0
	_update_panel.anchor_bottom = 0.0
	_update_panel.offset_left = 26
	_update_panel.offset_right = -26
	_update_panel.offset_top = _top_pad + 140
	_update_panel.offset_bottom = _top_pad + 244
	_updater_canvas.add_child(_update_panel)

	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 12)
	_update_panel.add_child(uh)

	_update_label = Label.new()
	_update_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_label.add_theme_font_size_override("font_size", 24)
	_update_label.add_theme_color_override("font_color", FondoUI.COL_TEXT)
	uh.add_child(_update_label)

	_update_install_btn = Button.new()
	_update_install_btn.visible = false
	_update_install_btn.text = tr("UPD_BTN_INSTALL")
	_update_install_btn.add_theme_font_size_override("font_size", 24)
	FondoUI.apply_gold_button(_update_install_btn, 4, 18, 10)
	_update_install_btn.pressed.connect(func(): _updater.trigger_install())
	uh.add_child(_update_install_btn)

	var uclose := Button.new()
	uclose.text = "×"
	uclose.add_theme_font_size_override("font_size", 28)
	FondoUI.apply_bronze_button(uclose, 4, 16, 8)
	uclose.pressed.connect(func(): _update_panel.visible = false)
	uh.add_child(uclose)

	var end_dbg_btn := Button.new()
	end_dbg_btn.text = "Anteprima Finale"
	end_dbg_btn.add_theme_font_size_override("font_size", 20)
	FondoUI.apply_bronze_button(end_dbg_btn, 4, 12, 6)
	end_dbg_btn.pressed.connect(func():
		_ending_parallax.play_ending()
		_sync_overlay_visibility()
	)
	dbg_v.add_child(end_dbg_btn)

	var pyr_dbg_btn := Button.new()
	pyr_dbg_btn.text = "Vai alla Piramide (S5)"
	pyr_dbg_btn.add_theme_font_size_override("font_size", 20)
	FondoUI.apply_bronze_button(pyr_dbg_btn, 4, 12, 6)
	pyr_dbg_btn.pressed.connect(func():
		_state.current_sector = _state.total_sectors - 1
		_state.sector_sold = _state.grains_per_sector - 38000
		_state.sold = _state.total_grains - 38000
		_state.pyramid_exterior_freed = false
		_init_simulation()
		_cam_y = _max_cam_y()
		_clamp_camera()
	)
	dbg_v.add_child(pyr_dbg_btn)


func _draw_active_tool_icon(ctrl: Control) -> void:
	var c := ctrl.size * 0.5
	var r := 21.0
	var col := Color("#EED09D")
	var w := 3.0
	var tid := "dito"
	if _state != null:
		var idx := _state.tool_index()
		if idx < _state.tools.size():
			tid = str(_state.tools[idx].get("id", "dito"))
	match tid:
		"cucchiaino":
			ctrl.draw_arc(c + Vector2(r * 0.34, -r * 0.36), r * 0.36, 0.0, TAU, 16, col, w, true)
			ctrl.draw_line(c + Vector2(r * 0.10, -r * 0.12), c + Vector2(-r * 0.66, r * 0.66), col, w * 1.2, true)
		"paletta":
			var pts := PackedVector2Array([c + Vector2(r * 0.56, -r * 0.64), c + Vector2(r * 0.14, r * 0.22), c + Vector2(-r * 0.32, -r * 0.24), c + Vector2(r * 0.56, -r * 0.64)])
			ctrl.draw_polyline(pts, col, w, true)
			ctrl.draw_line(c + Vector2(-r * 0.08, r * 0.02), c + Vector2(-r * 0.64, r * 0.60), col, w * 1.2, true)
		"pala":
			ctrl.draw_line(c + Vector2(-r * 0.58, r * 0.58), c + Vector2(r * 0.24, -r * 0.24), col, w * 1.2, true)
			ctrl.draw_rect(Rect2(c + Vector2(r * 0.06, -r * 0.66), Vector2(r * 0.56, r * 0.56)), col, false, w)
		"secchio":
			var pts := PackedVector2Array([c + Vector2(-r * 0.58, -r * 0.22), c + Vector2(r * 0.58, -r * 0.22), c + Vector2(r * 0.42, r * 0.64), c + Vector2(-r * 0.42, r * 0.64), c + Vector2(-r * 0.58, -r * 0.22)])
			ctrl.draw_polyline(pts, col, w, true)
			ctrl.draw_arc(c + Vector2(0, -r * 0.22), r * 0.48, PI, TAU, 14, col, w, true)
		"carriola":
			ctrl.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.72, -r * 0.30), c + Vector2(r * 0.54, -r * 0.30), c + Vector2(r * 0.34, r * 0.24), c + Vector2(-r * 0.40, r * 0.24)]), col, w, true)
			ctrl.draw_arc(c + Vector2(r * 0.46, r * 0.48), r * 0.24, 0.0, TAU, 14, col, w, true)
		_:
			ctrl.draw_rect(Rect2(c + Vector2(-r * 0.44, -r * 0.02), Vector2(r * 0.88, r * 0.66)), col, false, w)
			for fx in [-0.32, -0.10, 0.12, 0.34]:
				ctrl.draw_line(c + Vector2(r * fx, -r * 0.02), c + Vector2(r * fx, -r * 0.70), col, w, true)


func _draw_gear_icon(ctrl: Control) -> void:
	var c := ctrl.size * 0.5
	var col := FondoUI.COL_INK
	ctrl.draw_arc(c, 11.0, 0.0, TAU, 16, col, 3.4, true)
	ctrl.draw_arc(c, 21.0, 0.0, TAU, 20, col, 3.4, true)
	for i in range(8):
		var a := float(i) * TAU / 8.0
		var dir := Vector2(cos(a), sin(a))
		ctrl.draw_line(c + dir * 21.0, c + dir * 27.0, col, 4.8, true)


func _draw_sound_icon(ctrl: Control) -> void:
	var c := ctrl.size * 0.5
	var on := bool(_state.settings.get("audio", true))
	var col := FondoUI.COL_INK if on else Color("#8C7A6B")
	var heights := [14.0, 26.0, 38.0, 22.0, 14.0]
	for i in range(5):
		var x := c.x + float(i - 2) * 10.5
		var h: float = heights[i] * (0.5 if on else 0.16)
		ctrl.draw_line(Vector2(x, c.y - h), Vector2(x, c.y + h), col, 4.2, true)
	if not on:
		ctrl.draw_line(c + Vector2(-22, -22), c + Vector2(22, 22), Color("#E87E6B"), 4.0, true)


func _draw_tree_icon(ctrl: Control, col: Color) -> void:
	var c := ctrl.size * 0.5
	ctrl.draw_line(c + Vector2(0, 18), c + Vector2(0, -16), col, 4.4, true)
	ctrl.draw_line(c + Vector2(0, 5), c + Vector2(-14, -8), col, 3.8, true)
	ctrl.draw_line(c + Vector2(0, -2), c + Vector2(14, -14), col, 3.8, true)
	ctrl.draw_circle(c + Vector2(0, -18), 4.8, col)
	ctrl.draw_circle(c + Vector2(-15, -10), 4.2, col)
	ctrl.draw_circle(c + Vector2(15, -15), 4.2, col)


func _draw_depth_minimap() -> void:
	var sz := _minimap_ctrl.size
	var bar_w := 24.0
	var bx := sz.x - bar_w - 6.0
	var rect := Rect2(bx, 0.0, bar_w, sz.y)

	var bg_st := StyleBoxFlat.new()
	bg_st.bg_color = Color("#241A12D8")
	bg_st.border_color = Color("#C7965890")
	bg_st.set_border_width_all(2)
	bg_st.set_corner_radius_all(12)
	_minimap_ctrl.draw_style_box(bg_st, rect)

	var bands := [
		[0.00, 0.16, Color("#EED397")],
		[0.16, 0.36, Color("#D99D52")],
		[0.36, 0.56, Color("#C66A43")],
		[0.56, 0.78, Color("#B9736B")],
		[0.78, 1.00, Color("#6D4933")],
	]
	var inner_h := sz.y - 16.0
	for b in bands:
		var y0 := 8.0 + float(b[0]) * inner_h
		var y1 := 8.0 + float(b[1]) * inner_h
		_minimap_ctrl.draw_rect(Rect2(bx + 4.0, y0, bar_w - 8.0, maxf(2.0, y1 - y0 - 1.5)), Color(b[2], 0.88), true)
		if float(b[0]) > 0.0:
			_minimap_ctrl.draw_line(Vector2(bx + 3.0, y0), Vector2(bx + bar_w - 3.0, y0), Color("#1A1410", 0.9), 2.0)

	# Golden Relic Diamond Markers on the minimap so the player sees where each sector's Relics are buried!
	var pile_h := maxf(1.0, _world_height - _initial_surface_y)
	for rel in _sector_relics:
		if bool(rel["found"]):
			continue
		var r_frac := clampf((float(rel["y"]) - _initial_surface_y) / pile_h, 0.0, 1.0)
		var ry_m := 8.0 + r_frac * inner_h
		var rcx := bx + bar_w * 0.5
		var d_sz := 9.0 if bool(rel["uncovered"]) else 7.5
		var d_pts := PackedVector2Array([
			Vector2(rcx, ry_m - d_sz),
			Vector2(rcx + d_sz, ry_m),
			Vector2(rcx, ry_m + d_sz),
			Vector2(rcx - d_sz, ry_m),
		])
		_minimap_ctrl.draw_colored_polygon(d_pts, Color("#FFE082") if bool(rel["uncovered"]) else Color("#F5B85C"))
		_minimap_ctrl.draw_polyline(PackedVector2Array([d_pts[0], d_pts[1], d_pts[2], d_pts[3], d_pts[0]]), Color("#231507"), 1.8, true)

	var vis_h := _get_visible_world_height()
	var min_y := _min_cam_y()
	var max_y := maxf(min_y + 1.0, _max_cam_y())
	var frac := clampf((_cam_y - min_y) / (max_y - min_y), 0.0, 1.0)
	var ind_h := maxf(40.0, inner_h * clampf(vis_h / maxf(1.0, _world_height), 0.04, 0.32))
	var ind_y := 8.0 + frac * (inner_h - ind_h)
	var ind_st := StyleBoxFlat.new()
	ind_st.bg_color = Color("#FFF7E8D8")
	ind_st.set_corner_radius_all(8)
	_minimap_ctrl.draw_style_box(ind_st, Rect2(bx + 3.0, ind_y, bar_w - 6.0, ind_h))


func _on_minimap_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_minimap_dragging = event.pressed
		if event.pressed:
			_cam_glide_target = -1.0
			_jump_cam_from_minimap(event.position.y)
		_minimap_ctrl.accept_event()
	elif event is InputEventScreenDrag and _minimap_dragging:
		_cam_glide_target = -1.0
		_jump_cam_from_minimap(event.position.y)
		_minimap_ctrl.accept_event()


func _jump_cam_from_minimap(local_y: float) -> void:
	var frac := clampf(local_y / maxf(1.0, _minimap_ctrl.size.y), 0.0, 1.0)
	var min_y := _min_cam_y()
	var max_y := _max_cam_y()
	_cam_y = lerpf(min_y, max_y, frac)
	_clamp_camera()


func _build_settings_modal(modal_layer: CanvasLayer, surf: String, cont: String, prim: String, on_prim: String, txt: String) -> void:
	_settings_backdrop = Control.new()
	_settings_backdrop.visible = false
	_settings_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(_settings_backdrop)
	_fill_rect(_settings_backdrop)

	var s_scrim := ColorRect.new()
	s_scrim.color = Color(0.0, 0.0, 0.0, 0.68)
	s_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_backdrop.add_child(s_scrim)
	_fill_rect(s_scrim)

	var s_center := CenterContainer.new()
	s_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_backdrop.add_child(s_center)
	_fill_rect(s_center)

	_settings_panel = PanelContainer.new()
	_settings_panel.custom_minimum_size = Vector2(840, 0)
	_settings_panel.add_theme_stylebox_override("panel", FondoUI.plate_dark(20, 28, 24))
	s_center.add_child(_settings_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 14)
	_settings_panel.add_child(sv)

	var sh := HBoxContainer.new()
	sv.add_child(sh)
	var stitle := Label.new()
	stitle.text = tr("SET_TITLE")
	stitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stitle.add_theme_font_size_override("font_size", 36)
	stitle.add_theme_color_override("font_color", FondoUI.COL_GOLD_HI)
	sh.add_child(stitle)

	var sclose := Button.new()
	sclose.text = "×"
	sclose.custom_minimum_size = Vector2(76, 76)
	sclose.add_theme_font_size_override("font_size", 36)
	FondoUI.apply_bronze_button(sclose, 16, 0, 0)
	sclose.pressed.connect(func(): _settings_backdrop.visible = false)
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

	var lore_btn := _make_setting_btn("#4A3420", "#FCE0A2")
	lore_btn.text = tr("SET_REPLAY_LORE")
	lore_btn.pressed.connect(func():
		_settings_backdrop.visible = false
		if _title_screen != null:
			_title_screen.visible = false
		_reset_all_input_state()
		_ending_parallax.play_lore()
		_sync_overlay_visibility()
	)
	sv.add_child(lore_btn)

	var menu_btn := _make_setting_btn("#4A3420", "#FCE0A2")
	menu_btn.text = tr("SET_MAIN_MENU")
	menu_btn.pressed.connect(func():
		_settings_backdrop.visible = false
		_reset_all_input_state()
		if _title_screen != null:
			_title_screen.refresh_from_state(_state)
			_title_screen.visible = true
		_sync_overlay_visibility()
	)
	sv.add_child(menu_btn)

	_set_replay_end_btn = Button.new()
	_set_replay_end_btn.visible = false
	_set_replay_end_btn.custom_minimum_size = Vector2(0, 80)
	_set_replay_end_btn.text = tr("END_REPLAY_BTN")
	_set_replay_end_btn.add_theme_font_size_override("font_size", 26)
	FondoUI.apply_gold_button(_set_replay_end_btn, 16, 20, 10)
	_set_replay_end_btn.pressed.connect(func():
		_settings_backdrop.visible = false
		_reset_all_input_state()
		_ending_parallax.play_ending()
		_sync_overlay_visibility()
	)
	sv.add_child(_set_replay_end_btn)

	var rbtn := Button.new()
	rbtn.custom_minimum_size = Vector2(0, 78)
	rbtn.text = tr("SET_RESET")
	rbtn.add_theme_font_size_override("font_size", 26)
	FondoUI.apply_danger_button(rbtn, 16, 20, 10)
	rbtn.pressed.connect(func():
		_settings_backdrop.visible = false
		_reset_backdrop.visible = true
	)
	sv.add_child(rbtn)

	_reset_backdrop = Control.new()
	_reset_backdrop.visible = false
	_reset_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(_reset_backdrop)
	_fill_rect(_reset_backdrop)

	var r_scrim := ColorRect.new()
	r_scrim.color = Color(0.0, 0.0, 0.0, 0.72)
	r_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_reset_backdrop.add_child(r_scrim)
	_fill_rect(r_scrim)

	var r_center := CenterContainer.new()
	r_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reset_backdrop.add_child(r_center)
	_fill_rect(r_center)

	_reset_confirm_panel = PanelContainer.new()
	_reset_confirm_panel.custom_minimum_size = Vector2(780, 0)
	_reset_confirm_panel.add_theme_stylebox_override("panel", FondoUI.plate_dark(20, 28, 26))
	r_center.add_child(_reset_confirm_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 22)
	_reset_confirm_panel.add_child(rv)

	var rlbl := Label.new()
	rlbl.text = tr("SET_RESET_CONFIRM")
	rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rlbl.add_theme_font_size_override("font_size", 27)
	rlbl.add_theme_color_override("font_color", FondoUI.COL_TEXT)
	rv.add_child(rlbl)

	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 16)
	rv.add_child(rh)

	var cbtn := _make_setting_btn(cont, txt)
	cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cbtn.text = tr("SET_CANCEL")
	cbtn.pressed.connect(func(): _reset_backdrop.visible = false)
	rh.add_child(cbtn)

	var okbtn := Button.new()
	okbtn.custom_minimum_size = Vector2(0, 78)
	okbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	okbtn.text = tr("SET_CONFIRM")
	okbtn.add_theme_font_size_override("font_size", 26)
	FondoUI.apply_gold_button(okbtn, 16, 20, 10)
	okbtn.pressed.connect(func():
		_reset_backdrop.visible = false
		_state.reset_progress()
		_shown_coins = 0.0
		_init_simulation()
		FondoSaveManager.save_atomic(_state)
	)
	rh.add_child(okbtn)


func _make_setting_btn(_bg: String, _fg: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 78)
	b.add_theme_font_size_override("font_size", 26)
	FondoUI.apply_bronze_button(b, 16, 20, 10)
	return b


func _refresh_settings_labels() -> void:
	var on := tr("SET_ON")
	var off := tr("SET_OFF")
	_set_audio_btn.text = "%s: %s" % [tr("SET_AUDIO"), on if bool(_state.settings.get("audio", true)) else off]
	_set_haptics_btn.text = "%s: %s" % [tr("SET_HAPTICS"), on if bool(_state.settings.get("haptics", true)) else off]
	_set_motion_btn.text = "%s: %s" % [tr("SET_REDUCED_MOTION"), on if bool(_state.settings.get("reduced_motion", false)) else off]
	_set_debug_btn.text = "%s: %s" % [tr("SET_DEBUG"), on if bool(_state.settings.get("debug", false)) else off]
	if _set_replay_end_btn != null:
		_set_replay_end_btn.visible = _state.ending_completed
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


func _on_upgrade_purchased(node_id: String) -> void:
	_audio.play_chime(true)
	FondoHaptics.tap_gold_or_buy()
	if _hand_tool_ico:
		_hand_tool_ico.queue_redraw()
	if node_id == "giara_1":
		var jar_col_y := _sim.get_column_surface_y(_jar_world_x, 15.0)
		_jar_world_pos = Vector2(_jar_world_x, minf(_world_height - 28.0, jar_col_y - 19.0))
		_sync_world_obstacles(true)
	if node_id == "svelte_1" and _state.tutorial_step >= 3:
		_show_toast(tr("TUT_COMPLETE"), 4.2)
	FondoSaveManager.save_atomic(_state)


func _on_cycle_zoom() -> void:
	_zoom_preset_idx = (_zoom_preset_idx + 1) % _zoom_presets.size()
	_user_zoom = _zoom_presets[_zoom_preset_idx]
	_update_camera_fit()


func _get_base_zoom() -> float:
	var vp := get_viewport_rect().size
	if vp.x <= 0.0:
		return 2.0
	return vp.x / (_world_width + 44.0)


func _get_visible_world_height() -> float:
	var vp := get_viewport_rect().size
	if _camera == null or _camera.zoom.y <= 0.001:
		return 900.0
	return vp.y / _camera.zoom.y


func _get_visible_world_width() -> float:
	var vp := get_viewport_rect().size
	if _camera == null or _camera.zoom.x <= 0.001:
		return 432.0
	return vp.x / _camera.zoom.x


func _floor_cam_y() -> float:
	var vp := get_viewport_rect().size
	var z := _camera.zoom.y if (_camera != null and _camera.zoom.y > 0.001) else (_get_base_zoom() * _user_zoom)
	var bot_target_y := vp.y - (_bot_pad + 235.0)
	return _world_height + (vp.y * 0.5 - bot_target_y) / maxf(0.01, z)


func _min_cam_y() -> float:
	var vp := get_viewport_rect().size
	var z := _camera.zoom.y if (_camera != null and _camera.zoom.y > 0.001) else (_get_base_zoom() * _user_zoom)
	# Top of world-space 3D Furnace stays permanently at the top of the shaft (_headroom)!
	var furnace_top_world_y := (_headroom + 4.0) - FondoFurnace3D.FURNACE_WORLD_H
	var target_screen_y := _top_hud_bottom_y() + 8.0
	var top_y := furnace_top_world_y + (vp.y * 0.5 - target_screen_y) / maxf(0.01, z)
	return minf(top_y, _floor_cam_y())


func _dig_surface_cam_y() -> float:
	var vp := get_viewport_rect().size
	var z := _camera.zoom.y if (_camera != null and _camera.zoom.y > 0.001) else (_get_base_zoom() * _user_zoom)
	var target_screen_y := _top_hud_bottom_y() + 260.0
	var sy := _sim.get_surface_y() + (vp.y * 0.5 - target_screen_y) / maxf(0.01, z)
	return clampf(sy, _min_cam_y(), _max_cam_y())


func _max_cam_y() -> float:
	return _floor_cam_y()


func _update_camera_fit() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var z := _get_base_zoom() * _user_zoom
	_camera.zoom = Vector2(z, z)
	if _zoom_btn:
		_zoom_btn.text = "%.0f×" % _user_zoom if absf(_user_zoom - roundf(_user_zoom)) < 0.15 else "%.1f×" % _user_zoom
	_clamp_camera()


func _clamp_camera() -> void:
	var vis_w := _get_visible_world_width()
	if vis_w >= _world_width:
		_cam_x = _world_width * 0.5
	else:
		_cam_x = clampf(_cam_x, vis_w * 0.5 - 10.0, _world_width - vis_w * 0.5 + 10.0)
	var min_y := _min_cam_y()
	var max_y := _max_cam_y()
	_cam_y = clampf(_cam_y, min_y, max_y)
	_camera.position = Vector2(_cam_x, _cam_y)
	if _minimap_ctrl:
		_minimap_ctrl.queue_redraw()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _world_to_screen(world_pos: Vector2) -> Vector2:
	return get_canvas_transform() * world_pos


func _furnace_mouth_screen_pos() -> Vector2:
	if _furnace_3d == null:
		return Vector2(get_viewport_rect().size.x * 0.5, _top_pad + 340.0)
	return _world_to_screen(_furnace_3d.get_mouth_world_pos())


func _is_furnace_visible_on_screen() -> bool:
	var m := _furnace_mouth_screen_pos()
	return m.y >= _top_hud_bottom_y() - 30.0 and m.y <= get_viewport_rect().size.y * 0.75


func _is_in_furnace_drop_zone(screen_pos: Vector2) -> bool:
	if not _is_furnace_visible_on_screen():
		return false
	var mouth := _furnace_mouth_screen_pos()
	return screen_pos.distance_to(mouth) <= 215.0 or (absf(screen_pos.x - mouth.x) <= 210.0 and absf(screen_pos.y - mouth.y) <= 170.0)


func _jar_world_rect() -> Rect2:
	var w := 46.0
	var h := 87.0
	return Rect2(_jar_world_pos - Vector2(w * 0.5, h * 0.5), Vector2(w, h))


func _jar_drag_screen_rect(center: Vector2) -> Rect2:
	var w := 112.0
	var h := 212.0
	return Rect2(center - Vector2(w * 0.5, h * 0.5), Vector2(w, h))


func _pouch_rest_screen_pos() -> Vector2:
	var vp := get_viewport_rect().size
	return Vector2(vp.x * 0.34, vp.y - _bot_pad - 295.0)


func _unhandled_input(event: InputEvent) -> void:
	if (_title_screen != null and _title_screen.visible) or _tree_overlay.visible or _relic_chamber.visible or _ending_parallax.visible or _settings_backdrop.visible or _reset_backdrop.visible:
		return
	var st := _state.get_stats()
	var now_ms := Time.get_ticks_msec()

	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			_cam_glide_target = -1.0
			if idx == 0 and _touches.has(0):
				_reset_all_input_state()
			else:
				var stale: Array = []
				for k in _touches.keys():
					if now_ms - int(_touch_times.get(k, now_ms)) > 6000:
						stale.append(k)
				for k in stale:
					_touches.erase(k)
					_touch_times.erase(k)
			_touches[idx] = event.position
			_touch_times[idx] = now_ms

			if _touches.size() == 1:
				var wp := _screen_to_world(event.position)

				# 1. Check if player tapped a Relic Fragment (extract if uncovered, or alert if still buried under sand!)
				for rel in _sector_relics:
					if bool(rel["found"]):
						continue
					var rpos := Vector2(float(rel["x"]), float(rel["y"]))
					if wp.distance_to(rpos) <= float(rel["size"]) * 1.45:
						if bool(rel["uncovered"]):
							rel["found"] = true
							var rid := str(rel["id"])
							_state.collect_relic(rid)
							_sync_world_obstacles(false)
							_sim.wake_at(rpos, float(rel["size"]) + 16.0)
							_audio.play_chime(true)
							FondoHaptics.tap_gold_or_buy()
							FondoSaveManager.save_atomic(_state)
							_reset_all_input_state()
							_relic_chamber.open_chamber(rid)
							_sync_overlay_visibility()
						else:
							_show_toast(tr("HUD_RELIC_BURIED_TAP"), 2.8)
							FondoHaptics.tap_scoop()
						return

				# 2. Check if user grabbed the physical Giara wedged in the sand!
				if bool(st["has_jar"]):
					var jar_hit := _jar_world_rect().grow(18.0)
					if jar_hit.has_point(wp):
						_dragging_jar = true
						_jar_touch_idx = idx
						_jar_drag_screen_pos = event.position
						_sync_world_obstacles(false)
						_sim.wake_at(_jar_world_pos, 26.0)
						FondoHaptics.tap_scoop()
						return

				# 3. Check if user grabbed their gathered sand Pouch (or bottom-left hand capsule) to drag to 3D Furnace!
				if _hand_grains > 0:
					var pouch_p := _pouch_rest_screen_pos()
					var touch_pos: Vector2 = event.position
					var on_pouch: bool = (not bool(st["has_jar"])) and touch_pos.distance_to(pouch_p) <= 92.0
					var on_capsule: bool = _hand_panel != null and _hand_panel.get_global_rect().grow(14.0).has_point(touch_pos)
					if on_pouch or on_capsule or (_hand_grains >= int(st["cap"]) and wp.y < _sim.get_surface_y()):
						_primary_touch = idx
						_carrying_hand = true
						_touch_screen = event.position
						_touch_start_screen = event.position
						_touch_world = wp
						FondoHaptics.tap_scoop()
						return

				# 4. Otherwise start holding on exposed sand to scoop!
				_primary_touch = idx
				_carrying_hand = false
				_touch_screen = event.position
				_touch_start_screen = event.position
				_touch_world = wp
				_scoop_acc = 0.0
				_compact_blocked = false

			elif _touches.size() == 2:
				_primary_touch = -1
				_carrying_hand = false
				_scoop_acc = 0.0
				_dragging_jar = false
				_jar_touch_idx = -1
				_auto_ascending = false
				_sync_world_obstacles(false)
				var pts: Array = _touches.values()
				_pinch_prev_dist = maxf(10.0, (pts[0] as Vector2).distance_to(pts[1] as Vector2))
				_pinch_prev_mid = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
		else:
			_touches.erase(idx)
			_touch_times.erase(idx)
			if idx == _jar_touch_idx:
				_release_dragged_jar()
			elif idx == _primary_touch:
				_release_primary_touch()

	elif event is InputEventScreenDrag:
		var idx: int = event.index
		_touches[idx] = event.position
		_touch_times[idx] = now_ms
		if _touches.size() >= 2:
			var pts: Array = _touches.values()
			var p0: Vector2 = pts[0]
			var p1: Vector2 = pts[1]
			var dist := maxf(10.0, p0.distance_to(p1))
			var mid := (p0 + p1) * 0.5
			if _pinch_prev_dist > 1.0:
				var factor := dist / _pinch_prev_dist
				_user_zoom = clampf(_user_zoom * factor, 1.0, 4.5)
				_update_camera_fit()
			var dmid := mid - _pinch_prev_mid
			_cam_x -= dmid.x / _camera.zoom.x
			_cam_y -= dmid.y / _camera.zoom.y
			_clamp_camera()
			_pinch_prev_dist = dist
			_pinch_prev_mid = mid
		elif _dragging_jar and idx == _jar_touch_idx:
			_jar_drag_screen_pos = event.position
			if _to_furnace_btn.visible and _to_furnace_btn.get_global_rect().grow(24.0).has_point(event.position):
				_cam_glide_target = _min_cam_y()
		elif idx == _primary_touch:
			_touch_screen = event.position
			_touch_world = _screen_to_world(event.position)
			# Transition smoothly from scooping to carrying as soon as the player slides upward with gathered sand!
			if not _carrying_hand and _hand_grains > 0:
				var local_surf := _sim.get_column_surface_y(clampf(_touch_world.x, 12.0, _world_width - 12.0), 14.0)
				var pulled_up := (_touch_start_screen.y - _touch_screen.y) > 72.0 and (_hand_grains >= int(st["cap"]) or _touch_world.y < local_surf - 6.0)
				if _touch_world.y < local_surf - 14.0 or pulled_up:
					_carrying_hand = true
			if _carrying_hand and _to_furnace_btn.visible and _to_furnace_btn.get_global_rect().grow(24.0).has_point(event.position):
				_cam_glide_target = _min_cam_y()

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_user_zoom = clampf(_user_zoom * 1.15, 1.0, 4.5)
			_update_camera_fit()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_user_zoom = clampf(_user_zoom * 0.87, 1.0, 4.5)
			_update_camera_fit()


func _release_primary_touch() -> void:
	var drop_pos := _touch_screen
	var was_carrying := _carrying_hand
	_primary_touch = -1
	_carrying_hand = false
	_auto_ascending = false
	_scoop_acc = 0.0
	if _furnace_3d != null:
		_furnace_3d.set_drop_hover(false)

	if _hand_grains <= 0:
		return

	var st := _state.get_stats()
	# 1. Dropped into the 3D Furnace mouth -> ROARING 3D FLAMES & SMELT!
	if _is_in_furnace_drop_zone(drop_pos):
		_smelt_hand_in_furnace(st, drop_pos)
		return

	# 2. If Giara is unlocked (Strato 2+) and has space, gathered scoops pour directly into the wedged Giara!
	if bool(st["has_jar"]) and _jar_grains < int(st["jar_cap"]):
		_deposit_hand_into_jar(st, drop_pos)
		return

	# 3. Otherwise NO auto-fly to Furnace! Gathered sand stays in your draggable pouch ready to drag up to the 3D Furnace!
	if was_carrying:
		FondoHaptics.tap_scoop()


func _release_dragged_jar() -> void:
	var drop_screen := _jar_drag_screen_pos
	_dragging_jar = false
	_jar_touch_idx = -1
	_auto_ascending = false
	if _furnace_3d != null:
		_furnace_3d.set_drop_hover(false)

	# 1. Dropped over the 3D Furnace -> empty the entire Giara in 1 trip!
	if _jar_grains > 0 and _is_in_furnace_drop_zone(drop_screen):
		_empty_jar_into_furnace(drop_screen)
	else:
		# 2. Otherwise re-wedge the Giara into the sand where the player placed it!
		var drop_world := _screen_to_world(drop_screen)
		if drop_world.y >= _sim.get_surface_y() - 35.0:
			_jar_world_x = clampf(drop_world.x, 46.0, _world_width - 46.0)

	var col_y := _sim.get_column_surface_y(_jar_world_x, 15.0)
	_jar_world_pos = Vector2(_jar_world_x, clampf(col_y - 19.0, _initial_surface_y - 24.0, _world_height - 32.0))
	_sync_world_obstacles(false)


func _deposit_hand_into_jar(st: Dictionary, origin_screen: Vector2) -> void:
	var jcap := int(st["jar_cap"])
	var space := maxi(0, jcap - _jar_grains)
	var put := mini(_hand_grains, space)
	if put <= 0:
		return
	var ratio := float(put) / float(maxi(1, _hand_grains))
	var golds_put := mini(_hand_golds, int(round(float(_hand_golds) * ratio)))
	_jar_grains += put
	_jar_golds += golds_put
	_jar_value_sum += _hand_value_sum * ratio
	_hand_grains -= put
	_hand_golds = maxi(0, _hand_golds - golds_put)
	_hand_value_sum = maxf(0.0, _hand_value_sum * (1.0 - ratio))

	var j_screen := _world_to_screen(_jar_world_pos + Vector2(0.0, -34.0))
	for i in range(mini(put, 16)):
		_flying.append({
			"start": origin_screen + Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-14, 14)),
			"target": j_screen + Vector2(_rng.randf_range(-16, 16), _rng.randf_range(-8, 8)),
			"t": -float(i) * 0.012,
			"dur": 0.28,
			"gold": i < golds_put,
		})
	_audio.play_pour(put)
	FondoHaptics.tap_launch()


func _smelt_hand_in_furnace(st: Dictionary, origin_screen: Vector2) -> void:
	var n := _hand_grains
	var golds := _hand_golds
	var vsum := _hand_value_sum
	_hand_grains = 0
	_hand_golds = 0
	_hand_value_sum = 0.0
	_deliver_to_furnace(n, golds, vsum, origin_screen, st, n >= int(st["cap"]) and int(st["cap"]) > 1)


func _empty_jar_into_furnace(origin_screen: Vector2) -> void:
	if _jar_grains <= 0:
		return
	var st := _state.get_stats()
	var n := _jar_grains
	var golds := _jar_golds
	var vsum := _jar_value_sum
	_jar_grains = 0
	_jar_golds = 0
	_jar_value_sum = 0.0
	_deliver_to_furnace(n, golds, vsum, origin_screen, st, n >= int(st["jar_cap"]))


func _deliver_to_furnace(n: int, golds: int, vsum: float, origin: Vector2, st: Dictionary, is_full_batch: bool) -> void:
	if n <= 0:
		return
	if is_full_batch and _combo_timer > 0.0:
		_combo = mini(3, _combo + 1)
	else:
		_combo = 0
	_combo_timer = 3.6

	var mult := 1.0 + float(st["serie_bonus"]) * float(_combo) / 3.0
	if is_full_batch:
		mult *= 1.0 + float(st.get("crucible_bonus", 0.0))
	var avg_val_mult := (vsum / float(maxi(1, n))) if vsum > 0.0 else 1.0
	var money := (float(n - golds) + float(golds) * float(st["gold_x"])) * float(st["value"]) * avg_val_mult * mult
	_pay_grains(n, money)

	# Advance Tutorial Step 2 (Drag to 3D Furnace completed!) -> Step 3 (Free Speed Upgrade in Tree!)
	if _state.tutorial_step == 1:
		_state.tutorial_step = 2
		FondoSaveManager.save_atomic(_state)

	# Trigger roaring 3D flames & dynamic OmniLight3D inside the world-space 3D Furnace!
	if _furnace_3d != null:
		_furnace_3d.trigger_burn(n)

	var mouth := _furnace_mouth_screen_pos()
	var dur := maxf(0.18, float(st["flight"]) * 0.55)
	if not bool(_state.settings.get("reduced_motion", false)):
		for i in range(mini(n, 28)):
			_flying.append({
				"start": origin + Vector2(_rng.randf_range(-18, 18), _rng.randf_range(-18, 18)),
				"target": mouth + Vector2(_rng.randf_range(-32, 32), _rng.randf_range(-14, 14)),
				"t": -float(i) * 0.010,
				"dur": dur,
				"gold": i < golds,
			})
		for _e in range(mini(26, 8 + n)):
			_embers.append({
				"pos": mouth + Vector2(_rng.randf_range(-38, 38), _rng.randf_range(-12, 12)),
				"vel": Vector2(_rng.randf_range(-95, 95), _rng.randf_range(-210, -70)),
				"t": 0.0,
				"dur": _rng.randf_range(0.45, 0.95),
				"col": Color("#FFE082") if _rng.randf() > 0.35 else Color("#FF7A26"),
			})

	_spawn_float(mouth + Vector2(64, -12), "+%s €" % _fmt_money(money), Color("#FFE082") if golds > 0 else Color("#FFF4E0"))
	if _combo > 0:
		_spawn_float(mouth + Vector2(-180, -12), tr("HUD_SERIES") % _combo, Color("#75ECD8"))

	_launch_cool = 0.12
	_furnace_flare = 1.0
	_audio.play_pour(n)
	if golds > 0 or n >= 12:
		_audio.play_chime(true)
		FondoHaptics.tap_gold_or_buy()
	else:
		FondoHaptics.tap_launch()


func _pay_grains(n: int, money: float) -> void:
	var actual := mini(n, maxi(0, _state.total_grains - _state.sold))
	if actual <= 0:
		return
	_state.sold += actual
	_state.sector_sold = mini(_state.grains_per_sector, _state.sector_sold + actual)
	_state.coins += money
	if _state.advance_sector_if_ready():
		FondoSaveManager.save_atomic(_state)
		_init_simulation()


func _spawn_float(pos: Vector2, txt: String, col: Color) -> void:
	if _floats.size() > 24:
		_floats.pop_front()
	_floats.append({"pos": pos, "txt": txt, "t": 0.0, "col": col})


func _fmt_money(m: float) -> String:
	if m < 10.0 and absf(m - roundf(m)) > 0.01:
		return ("%.2f" % m).replace(".", ",")
	return FondoGameState.format_int(int(round(m)))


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
				if _furnace_3d != null and _furnace_3d._burn_boost < 0.35:
					_furnace_3d.trigger_burn(got)
				_pay_grains(got, float(got) * float(st["value"]))

	var mole_target := int(st["moles"])
	while _moles.size() < mole_target:
		_moles.append({
			"x": _rng.randf_range(50.0, _world_width - 50.0),
			"y": surf + _rng.randf_range(8.0, 28.0),
			"vx": _rng.randf_range(-34.0, 34.0),
			"vy": _rng.randf_range(-8.0, 8.0),
			"acc": 0.0,
		})
	while _moles.size() > mole_target:
		_moles.pop_back()

	var per_mole_gps := float(st["mole_gps"]) / maxf(1.0, float(mole_target)) if mole_target > 0 else 0.0
	for m in _moles:
		m["x"] = float(m["x"]) + float(m["vx"]) * delta
		m["y"] = clampf(float(m["y"]) + float(m["vy"]) * delta, surf + 6.0, minf(_world_height - 30.0, surf + 34.0))
		if float(m["x"]) < 28.0 or float(m["x"]) > _world_width - 28.0:
			m["vx"] = -float(m["vx"])
		if float(m["y"]) <= surf + 7.0 or float(m["y"]) >= surf + 33.0:
			m["vy"] = -float(m["vy"])
		m["acc"] = float(m["acc"]) + per_mole_gps * delta
		if float(m["acc"]) >= 1.0:
			var take := int(floor(float(m["acc"])))
			m["acc"] = float(m["acc"]) - float(take)
			var got := _sim.scoop_at(Vector2(float(m["x"]), float(m["y"])), 12.0, take)
			if got <= 0:
				got = _sim.take_surface_grains(take)
			if got > 0:
				_pay_grains(got, float(got) * float(st["value"]))

	var p_cnt := int(st["pulleys"])
	_pulley_blocked = false
	if p_cnt > 0:
		for rel in _sector_relics:
			if not bool(rel["found"]) and (bool(rel["uncovered"]) or float(rel["y"]) <= surf + 52.0):
				_pulley_blocked = true
				break
		if not _pulley_blocked:
			var ptrip := maxf(0.4, float(st["pulley_trip"]))
			var pcap := int(st["pulley_cap"])
			for k in range(mini(p_cnt, 2)):
				_pulley_timers[k] += delta
				if _pulley_timers[k] >= ptrip:
					_pulley_timers[k] = 0.0
					var got := _sim.take_surface_grains(pcap)
					if got > 0:
						if _furnace_3d != null:
							_furnace_3d.trigger_burn(got)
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
	_fire_phase += dt * 5.2
	_update_gravity()

	var st := _state.get_stats()
	if _launch_cool > 0.0:
		_launch_cool = maxf(0.0, _launch_cool - dt)
	if _combo_timer > 0.0:
		_combo_timer = maxf(0.0, _combo_timer - dt)
	if _compact_warn_timer > 0.0:
		_compact_warn_timer = maxf(0.0, _compact_warn_timer - dt)
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - dt)

	# Smooth camera elevator glide (when player taps ↑ Fornace or ↓ Torna allo scavo)
	if _cam_glide_target >= 0.0:
		_cam_y = lerpf(_cam_y, _cam_glide_target, minf(1.0, dt * 11.0))
		if absf(_cam_y - _cam_glide_target) < 3.0:
			_cam_y = _cam_glide_target
			_cam_glide_target = -1.0
		_clamp_camera()

	# Automatic One-Handed Upward Shaft Scroll when dragging Gathered Sand or the Giara toward the top edge!
	_auto_ascending = false
	var carrying_any := (_dragging_jar and _jar_grains > 0) or (_carrying_hand and _hand_grains > 0)
	if carrying_any:
		var drag_p := _jar_drag_screen_pos if _dragging_jar else _touch_screen
		var asc_zone_y := _top_hud_bottom_y() + 260.0
		if drag_p.y < asc_zone_y and _cam_y > _min_cam_y() + 2.0:
			_auto_ascending = true
			_cam_glide_target = -1.0
			var urgency := clampf(1.0 - (drag_p.y - _top_pad) / maxf(40.0, asc_zone_y - _top_pad), 0.20, 1.0)
			_cam_y -= float(st["ascent_speed"]) * (0.45 + 1.15 * urgency) * dt
			_clamp_camera()
		if _furnace_3d != null:
			_furnace_3d.set_drop_hover(_is_in_furnace_drop_zone(drag_p))
	elif _furnace_3d != null:
		_furnace_3d.set_drop_hover(false)

	# Keep physical Giara wedged ~30% deep into the live local sand surface when not dragged!
	if bool(st["has_jar"]) and not _dragging_jar:
		var col_y := _sim.get_column_surface_y(_jar_world_x, 15.0)
		var target_jy := clampf(col_y - 19.0, _initial_surface_y - 24.0, _world_height - 32.0)
		if _jar_world_pos.length() < 1.0:
			_jar_world_pos = Vector2(_jar_world_x, target_jy)
		else:
			_jar_world_pos.x = _jar_world_x
			_jar_world_pos.y = lerpf(_jar_world_pos.y, target_jy, minf(1.0, dt * 8.0))

	# Hold-on-sand scooping (only when NOT carrying load up to Furnace and NOT dragging Giara)
	if _primary_touch >= 0 and not _carrying_hand and _launch_cool <= 0.0 and not _tree_overlay.visible and not _dragging_jar:
		_touch_world = _screen_to_world(_touch_screen)
		var pile_h := maxf(1.0, _world_height - _initial_surface_y)
		if _touch_world.y >= _sim.get_surface_y() - 14.0:
			var scoop_r := float(st["scoop_radius"])
			var exposed := _sim.is_point_exposed(_touch_world, scoop_r)
			_compact_blocked = not exposed
			if _compact_blocked:
				_compact_warn_timer = 1.8
				_scoop_acc = 0.0
			else:
				var cap := int(st["cap"])
				if _hand_grains < cap:
					var depth_f := clampf((_touch_world.y - _initial_surface_y) / pile_h, 0.0, 1.0)
					var stratum := _state.get_stratum_at(depth_f)
					var s_num := int(stratum.get("stratum_num", 1))
					if _state.register_stratum_reached(s_num) and s_num == 2:
						_show_toast(tr("HUD_STRATUM2_JAR_UNLOCKED"), 4.2)
						_audio.play_chime(true)
						FondoSaveManager.save_atomic(_state)
					var raw_h := maxf(0.5, float(stratum.get("hardness", 1.0)))
					var red := float(st["hardness_red"]) + (float(st["deep_hardness_red"]) if depth_f > 0.55 else 0.0)
					var hardness := maxf(0.5, raw_h * maxf(0.35, 1.0 - red))
					var val_mult := float(stratum.get("value_mult", 1.0))
					if s_num >= 2:
						val_mult *= 1.0 + float(st.get("deep_vein_bonus", 0.0))
					_scoop_acc += (float(st["rate"]) / hardness) * dt
					var want := mini(cap - _hand_grains, int(floor(_scoop_acc)))
					if want > 0:
						var got := _sim.scoop_at(_touch_world, scoop_r, want)
						if got > 0:
							_scoop_acc -= float(want)
							_hand_grains += got
							_hand_value_sum += float(got) * val_mult
							# Advance Tutorial Step 1 (Hold & Gather) -> Step 2 (Drag into 3D Furnace!)
							if _state.tutorial_step == 0:
								_state.tutorial_step = 1
								_audio.play_chime(false)
								FondoHaptics.tap_gold_or_buy()
								FondoSaveManager.save_atomic(_state)
							var gp := float(st["gold_p"])
							if gp > 0.0:
								for _k in range(mini(got, 20)):
									if _rng.randf() < gp:
										_hand_golds += 1
							_audio.play_scrape()
							FondoHaptics.tap_scoop()
						else:
							_scoop_acc = minf(_scoop_acc, 0.35)
		else:
			_compact_blocked = false
	else:
		_compact_blocked = false

	# Also unlock Strato 2 automatically if top surface excavation reaches the Ochre stratum (depth >= 0.155)!
	var surf_depth := clampf((_sim.get_surface_y() - _initial_surface_y) / maxf(1.0, _world_height - _initial_surface_y), 0.0, 1.0)
	var surf_s_num := _state.get_stratum_index_at(surf_depth) + 1
	if _state.register_stratum_reached(surf_s_num) and surf_s_num == 2:
		_show_toast(tr("HUD_STRATUM2_JAR_UNLOCKED"), 4.2)
		_audio.play_chime(true)
		FondoSaveManager.save_atomic(_state)

	_step_helpers(dt, st)

	# Periodically check buried relics, sync wedged Giara obstacle, & check external sand covering Sector 5 Pyramid!
	_relic_check_timer += dt
	if _relic_check_timer >= 0.30:
		_relic_check_timer = 0.0
		_sync_world_obstacles(false)
		for rel in _sector_relics:
			if bool(rel["found"]):
				continue
			var rx := float(rel["x"])
			var ry := float(rel["y"])
			var rs := float(rel["size"])
			var above := _sim.count_grains_in_rect(rx - rs * 0.80, maxf(0.0, ry - rs * 2.3), rx + rs * 0.80, ry - rs * 0.65)
			rel["above_now"] = above
			if above <= 4 and not bool(rel["uncovered"]):
				rel["uncovered"] = true
				_audio.play_chime(true)
				FondoHaptics.tap_gold_or_buy()
		if _state.current_sector == _state.total_sectors - 1:
			_pyr_cover_now = _sim.count_grains_covering_pyramid()
			_pyr_uncover_pct = clampi(int(round((1.0 - float(_pyr_cover_now) / float(maxi(1, _pyr_initial_cover))) * 100.0)), 0, 100)
			if _pyr_cover_now <= 45 and not _state.pyramid_exterior_freed:
				_state.pyramid_exterior_freed = true
				_audio.play_chime(true)
				FondoHaptics.tap_gold_or_buy()
				FondoSaveManager.save_atomic(_state)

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
	_furnace_flare = maxf(0.0, _furnace_flare - dt * 2.4)

	for i in range(_flying.size() - 1, -1, -1):
		var f: Dictionary = _flying[i]
		f["t"] = float(f["t"]) + dt
		if float(f["t"]) >= float(f["dur"]):
			_flying.remove_at(i)

	for i in range(_embers.size() - 1, -1, -1):
		var em: Dictionary = _embers[i]
		em["t"] = float(em["t"]) + dt
		em["pos"] = (em["pos"] as Vector2) + (em["vel"] as Vector2) * dt
		if float(em["t"]) >= float(em["dur"]):
			_embers.remove_at(i)

	for i in range(_floats.size() - 1, -1, -1):
		var fl: Dictionary = _floats[i]
		fl["t"] = float(fl["t"]) + dt
		if float(fl["t"]) >= 1.1:
			_floats.remove_at(i)

	_refresh_hud(st, sim_stats)
	_embedded_node.queue_redraw()
	_helpers_node.queue_redraw()
	_stage_overlay.queue_redraw()

	_save_timer += dt
	if _save_timer >= 10.0:
		_save_timer = 0.0
		FondoSaveManager.save_atomic(_state)


func _refresh_hud(st: Dictionary, sim_stats: Dictionary) -> void:
	_coins_lbl.text = "%s €" % FondoGameState.format_int(int(floor(_shown_coins)))
	var rem_total := maxi(0, _state.total_grains - _state.sold)
	var rem_sector := maxi(0, _state.grains_per_sector - _state.sector_sold)
	if _state.ending_completed:
		_left_lbl.text = tr("HUD_GUARDIAN_BADGE") if rem_total <= 0 else "%s  •  %s" % [tr("HUD_REMAINING") % FondoGameState.format_int(rem_total), tr("HUD_GUARDIAN_BADGE")]
		_left_lbl.add_theme_color_override("font_color", FondoUI.COL_GOLD_HI)
	else:
		_left_lbl.text = tr("HUD_REMAINING") % FondoGameState.format_int(rem_total)
		_left_lbl.add_theme_color_override("font_color", FondoUI.COL_TEXT_SUB)
	_progress_bar.value = float(_state.sold) / float(maxi(1, _state.total_grains))

	_hand_tool_lbl.text = tr(str(st["tool_name_key"]))
	var cap := int(st["cap"])
	_hand_count_lbl.text = tr("HUD_HAND") % [_hand_grains, cap]
	_hand_bar.value = float(_hand_grains) / float(maxi(1, cap))

	_relic_btn.text = tr("HUD_BTN_RELICS") % _state.found_relics.size()
	if _state.ending_completed:
		var near_pyr := (_state.current_sector == _state.total_sectors - 1) and (_cam_y >= _world_height - 950.0)
		_pyramid_btn.visible = near_pyr
		_pyramid_btn.text = tr("END_REPLAY_BTN")
	else:
		_pyramid_btn.visible = _state.can_assemble_pyramid()
		_pyramid_btn.text = tr("HUD_PYRAMID_BTN")

	# Show quick shaft elevator buttons only when needed!
	var furnace_vis := _is_furnace_visible_on_screen()
	_to_furnace_btn.visible = not furnace_vis
	var surf_screen_y := _world_to_screen(Vector2(_world_width * 0.5, _sim.get_surface_y())).y
	_to_dig_btn.visible = furnace_vis and (surf_screen_y > get_viewport_rect().size.y - _bot_pad - 240.0)

	var pile_h := maxf(1.0, _world_height - _initial_surface_y)
	var probe_y := maxf(_sim.get_surface_y() + 4.0, _cam_y)
	var cam_depth := clampf((probe_y - _initial_surface_y) / pile_h, 0.0, 1.0)
	var cur_s := _state.get_stratum_at(cam_depth)
	_stratum_lbl.text = tr("HUD_STRATUM_FMT") % [tr(str(cur_s.get("name_key", "STRATUM_0"))), _state.current_sector + 1, float(cur_s.get("hardness", 1.0))]

	var aff := _state.count_affordable()
	if _state.tutorial_step == 2:
		_tree_badge.visible = true
		_tree_badge.text = "!"
	else:
		_tree_badge.visible = aff > 0
		if aff > 0:
			_tree_badge.text = str(aff)

	var has_uncovered := false
	for rel in _sector_relics:
		if not bool(rel["found"]) and bool(rel["uncovered"]):
			has_uncovered = true
			break

	# Mid-Screen Tutorial Card (ONLY during tutorial_step 0..2, impossible to miss!)
	if _tut_panel != null:
		if _state.tutorial_step == 0:
			_tut_panel.visible = true
			_tut_lbl.text = tr("TUT_STEP_1")
		elif _state.tutorial_step == 1:
			_tut_panel.visible = true
			_tut_lbl.text = tr("TUT_STEP_2")
		elif _state.tutorial_step == 2:
			_tut_panel.visible = true
			_tut_lbl.text = tr("TUT_STEP_3")
		else:
			_tut_panel.visible = false

	# Contextual bottom alert ONLY for real events — NEVER repeat basic instructions after the tutorial!
	if _pyramid_btn.visible or (_tut_panel != null and _tut_panel.visible):
		_hint_lbl.visible = false
	elif _toast_timer > 0.0:
		_hint_lbl.visible = true
		_hint_lbl.text = _toast_msg
	elif _compact_warn_timer > 0.0:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_COMPACT_SAND")
	elif _state.is_pyramid_uncovered() and not _state.can_assemble_pyramid():
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_PYRAMID_NEED") % _state.found_relics.size()
	elif _state.current_sector == _state.total_sectors - 1 and _cam_y > _world_height - 560.0 and not _state.is_pyramid_uncovered():
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_PYRAMID_EXCAVATE") % _pyr_uncover_pct
	elif _pulley_blocked:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_PULLEY_BLOCKED")
	elif has_uncovered:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_RELIC_READY")
	elif cam_depth > 0.90 and rem_sector > 0 and _state.current_sector < _state.total_sectors - 1:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_SECTOR_LOCKED") % FondoGameState.format_int(rem_sector)
	else:
		_hint_lbl.visible = false

	if _debug_panel.visible:
		var build_num := int(_cfg.get("app", {}).get("build_number", 9))
		_debug_label.text = "\n".join(PackedStringArray([
			tr("DBG_FPS") % Engine.get_frames_per_second(),
			tr("DBG_GRAINS") % [FondoGameState.format_int(int(sim_stats.get("remaining", 0))), FondoGameState.format_int(int(sim_stats.get("visible", 0))), str(int(sim_stats.get("awake", 0)))],
			tr("DBG_SIM") % [float(sim_stats.get("step_ms", 0.0)), int(sim_stats.get("pending_wake", 0))],
			tr("DBG_MEM") % float(sim_stats.get("memory_mb", 0.0)),
			tr("DBG_GRAVITY") % [_smooth_gravity.x, _smooth_gravity.y],
			tr("DBG_BUILD") % build_num,
		]))


func _draw() -> void:
	draw_rect(Rect2(0.0, -900.0, _world_width, _world_height + 900.0), Color("#221710"), true)

	if _wall_tex != null:
		var tile_w := 180.0
		var tile_h := 240.0
		var y := -960.0
		while y < _world_height + 300.0:
			draw_texture_rect(_wall_tex, Rect2(-tile_w, y, tile_w, tile_h), false)
			draw_texture_rect(_wall_tex, Rect2(_world_width, y, tile_w, tile_h), false)
			y += tile_h
		var fx := -tile_w
		while fx < _world_width + tile_w:
			draw_texture_rect(_wall_tex, Rect2(fx, _world_height, tile_w, tile_h), false, Color(0.72, 0.64, 0.56, 1.0))
			fx += tile_w
		draw_line(Vector2(0.0, _world_height + 1.0), Vector2(_world_width, _world_height + 1.0), Color("#8B6846", 0.85), 3.0)
	else:
		draw_rect(Rect2(-240.0, -900.0, 240.0, _world_height + 1200.0), Color("#4A3524"), true)
		draw_rect(Rect2(_world_width, -900.0, 240.0, _world_height + 1200.0), Color("#4A3524"), true)
		draw_rect(Rect2(-240.0, _world_height, _world_width + 480.0, 300.0), Color("#3B2A1C"), true)

	if _state.current_sector == _state.total_sectors - 1:
		var py_h := 340.0
		var py_hw := 190.0
		var py_rect := Rect2(_world_width * 0.5 - py_hw, _world_height - py_h, py_hw * 2.0, py_h)
		if _pyramid_tex != null:
			draw_texture_rect(_pyramid_tex, py_rect, false)
		else:
			var pts := PackedVector2Array([
				Vector2(_world_width * 0.5, _world_height - py_h),
				Vector2(_world_width * 0.5 + py_hw, _world_height),
				Vector2(_world_width * 0.5 - py_hw, _world_height),
			])
			draw_colored_polygon(pts, Color("#C69352"))
		draw_rect(Rect2(-240.0, _world_height, _world_width + 480.0, 480.0), Color("#2B1D13"), true)
	else:
		var tip := PackedVector2Array([
			Vector2(_world_width * 0.5, _world_height + 24.0),
			Vector2(_world_width * 0.5 + 150.0, _world_height + 210.0),
			Vector2(_world_width * 0.5 - 150.0, _world_height + 210.0),
		])
		draw_rect(Rect2(-240.0, _world_height, _world_width + 480.0, 480.0), Color("#1E150F"), true)
		draw_colored_polygon(tip, Color("#7A5830", 0.55))
		draw_polyline(PackedVector2Array([tip[0], tip[1], tip[2], tip[0]]), Color("#F5C16C", 0.55), 3.0, true)

	draw_line(Vector2(0.0, -400.0), Vector2(0.0, _world_height), Color("#1A110B", 0.75), 4.0)
	draw_line(Vector2(_world_width, -400.0), Vector2(_world_width, _world_height), Color("#1A110B", 0.75), 4.0)


func _draw_sculpted_relic_in_world(rp: Vector2, rs: float, wedge_idx: int, uncov: bool, cover_frac: float, pulse: float, det_lv: int) -> void:
	var lift := Vector2(0.0, -2.5 * pulse) if uncov else Vector2.ZERO
	var c := rp + lift

	# Recessed dark sand cavity pocket behind the sculpted relic
	_helpers_node.draw_circle(rp + Vector2(0.0, 2.0), rs * 1.02, Color("#18100A", 0.90))
	_helpers_node.draw_arc(rp, rs * 1.02, 0.0, TAU, 28, Color("#4D3520", 0.85), 2.2, true)

	if uncov:
		_helpers_node.draw_circle(c, rs * (1.42 + 0.22 * pulse), Color("#FFE082", 0.30))

	# Outer carved obsidian-gold Egyptian Cartouche medallion + unique Deity Emblem!
	var rim_col := Color("#D99B26") if not uncov else Color("#F7D47A")
	var cart_pts := PackedVector2Array()
	for k in range(8):
		var a := -PI * 0.5 + float(k) * TAU / 8.0 + PI / 8.0
		cart_pts.append(c + Vector2(cos(a), sin(a)) * (rs * 0.92))
	_helpers_node.draw_colored_polygon(cart_pts, rim_col)
	_helpers_node.draw_circle(c, rs * 0.74, Color("#1C1712"))
	_helpers_node.draw_arc(c, rs * 0.74, 0.0, TAU, 24, rim_col, 2.0, true)

	# Unique Egyptian Pyramid Deity Emblem (Horus, Khepri, Iside, Anubi, Ma'at, Osiride, Thoth, Ra)
	var glyph_col := Color("#FFF3C4") if uncov else Color("#F2C464")
	FondoUI.draw_deity_emblem(_helpers_node, c, rs * 0.58, wedge_idx, glyph_col, Color("#1C1712"))

	if not uncov:
		# Overlying sand crest resting physically on the upper rim + clear teal/gold liberation progress ring!
		var pile_h := maxf(1.0, _world_height - _initial_surface_y)
		var d := clampf((rp.y - _initial_surface_y) / pile_h, 0.0, 1.0)
		var st_col := Color(str(_state.get_stratum_at(d).get("color", "#EED397"))).darkened(0.10)
		_helpers_node.draw_arc(rp, rs * 0.94, PI + 0.30, TAU - 0.30, 16, st_col, 4.2, true)
		var freed_frac := clampf(1.0 - cover_frac, 0.08, 0.98)
		_helpers_node.draw_arc(rp, rs * 1.08, -PI * 0.5, -PI * 0.5 + TAU * freed_frac, 28, Color("#5EEAD4", 0.85), 2.4, true)
		if det_lv > 0:
			_helpers_node.draw_circle(rp, rs * (1.25 + 0.15 * float(det_lv)), Color("#5EEAD4", 0.10 + 0.05 * pulse))
	else:
		_helpers_node.draw_arc(c, rs * 1.05, 0.0, TAU, 28, Color("#FFF4C2", 0.95), 2.6, true)


func _draw_embedded_behind_sand() -> void:
	var st := _state.get_stats()
	if not bool(st["has_jar"]) or _dragging_jar:
		return
	var jr := _jar_world_rect()
	var jcap := maxi(1, int(st["jar_cap"]))
	var jfill := clampf(float(_jar_grains) / float(jcap), 0.0, 1.0)

	# Drawn at z_index=5 BEHIND the real MultiMesh sand grains (z_index=6)!
	# Because only the upper glass chamber is carved, real 2.5D simulated sand grains physically cover and wedge the bottom ~36% of the glass jar!
	_embedded_node.draw_set_transform(_jar_world_pos, -0.125, Vector2.ONE)
	var local_r := Rect2(-jr.size * 0.5, jr.size)

	if jfill > 0.01:
		var btop := local_r.position.y + local_r.size.y * 0.34
		var bbot := local_r.position.y + local_r.size.y * 0.90
		var fh := (bbot - btop) * clampf(jfill, 0.08, 0.96)
		var snd := StyleBoxFlat.new()
		snd.bg_color = Color("#E8B25E", 0.95)
		snd.set_corner_radius_all(7)
		_embedded_node.draw_style_box(snd, Rect2(local_r.position.x + local_r.size.x * 0.14, bbot - fh, local_r.size.x * 0.72, fh))

	if _jar_tex != null:
		_embedded_node.draw_texture_rect(_jar_tex, local_r, false)
	else:
		_embedded_node.draw_rect(local_r, Color("#A8D8EA", 0.45), true)
	_embedded_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_wedged_jar_in_world(st: Dictionary) -> void:
	if not bool(st["has_jar"]) or _dragging_jar:
		return
	var jcap := maxi(1, int(st["jar_cap"]))
	var jtxt := "%d / %d" % [_jar_grains, jcap]
	var fsz := 11
	var jsz := _ui_font.get_string_size(jtxt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsz)
	var jbp := _jar_world_pos + Vector2(0.0, 16.0)
	var jp := StyleBoxFlat.new()
	jp.bg_color = Color("#F4B254") if _jar_grains >= jcap else Color("#261B12F0")
	jp.border_color = Color("#FFE0A3") if _jar_grains > 0 else Color("#8C6C4A")
	jp.set_border_width_all(1)
	jp.set_corner_radius_all(8)
	_helpers_node.draw_style_box(jp, Rect2(jbp - Vector2(jsz.x * 0.5 + 6.5, 8.5), Vector2(jsz.x + 13.0, 16.5)))
	var jfg := Color("#261505") if _jar_grains >= jcap else Color("#FFF4E0")
	_helpers_node.draw_string(_ui_font, jbp + Vector2(-jsz.x * 0.5, 3.8), jtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, jfg)


func _draw_helpers_on_top() -> void:
	var st := _state.get_stats()
	var pulse := 0.5 + 0.5 * sin(_fire_phase)

	# 0. Sector 5 Pyramid golden altar pulse when exterior sand is cleared!
	if _state.current_sector == _state.total_sectors - 1:
		var slot_pos := Vector2(_world_width * 0.5, _world_height - 68.0)
		if _state.is_pyramid_uncovered():
			_helpers_node.draw_circle(slot_pos, 32.0 + 8.0 * pulse, Color("#FFE082", 0.25 + 0.15 * pulse))
			_helpers_node.draw_arc(slot_pos, 26.0, 0.0, TAU, 24, Color("#FFF4C2", 0.90), 2.8, true)
		else:
			var apex_pos := Vector2(_world_width * 0.5, _world_height - 340.0)
			_helpers_node.draw_circle(apex_pos, 18.0 + 5.0 * pulse, Color("#F5B85C", 0.14))

	# 1. Sculpted 2.5D Buried & Uncovered Relic Fragments physically embedded in the sand!
	var det_lv := int(st["detector_lv"])
	for rel in _sector_relics:
		if bool(rel["found"]):
			continue
		var rp := Vector2(float(rel["x"]), float(rel["y"]))
		var rs := float(rel["size"])
		var uncov := bool(rel["uncovered"])
		var init_abv := float(maxi(1, int(rel.get("initial_above", 1))))
		var now_abv := float(int(rel.get("above_now", int(init_abv))))
		var cover_frac := clampf(now_abv / init_abv, 0.0, 1.0)
		_draw_sculpted_relic_in_world(rp, rs, int(rel.get("wedge_idx", 0)), uncov, cover_frac, pulse, det_lv)

	# 2. World-space Physical Giara wedged INTO the sand (from Strato 2+)!
	_draw_wedged_jar_in_world(st)

	# 3. Side-mounted Carrucole (Pulleys on left & right rock walls; stop & glow red when blocked by a Relic!)
	var p_cnt := int(st["pulleys"])
	var ptrip := maxf(0.4, float(st["pulley_trip"]))
	for k in range(mini(p_cnt, 2)):
		var px := 16.0 if k == 0 else (_world_width - 16.0)
		var top_y := _sim.get_surface_y() - 60.0
		var bot_y := _sim.get_surface_y() + 18.0
		var t := clampf(_pulley_timers[k] / ptrip, 0.0, 1.0)
		var bucket_y := lerpf(top_y, bot_y, absf(1.0 - 2.0 * t))
		var rim_col := Color("#FF6B6B") if _pulley_blocked else Color("#F5B85C")
		_helpers_node.draw_circle(Vector2(px, top_y), 9.0, Color("#3A2A1E"))
		_helpers_node.draw_arc(Vector2(px, top_y), 9.0, 0.0, TAU, 16, rim_col, 2.5, true)
		_helpers_node.draw_line(Vector2(px, top_y + 9.0), Vector2(px, bucket_y), Color("#C9A87A"), 2.0, true)
		_helpers_node.draw_rect(Rect2(Vector2(px - 7.0, bucket_y), Vector2(14.0, 11.0)), Color("#7A5230"), true)
		_helpers_node.draw_rect(Rect2(Vector2(px - 7.0, bucket_y), Vector2(14.0, 11.0)), rim_col, false, 1.8)

	# 4. Physical Ants & Moles
	for ant in _ants:
		var ap := Vector2(float(ant["x"]), _sim.get_surface_y() + 2.0)
		_helpers_node.draw_circle(ap, 3.6, Color("#24150E"))
		_helpers_node.draw_circle(ap + Vector2(float(ant["dir"]) * 3.2, -0.5), 2.5, Color("#4D2B1A"))
	for m in _moles:
		var mp := Vector2(float(m["x"]), float(m["y"]))
		_helpers_node.draw_circle(mp, 9.0, Color("#4A3A32"))
		_helpers_node.draw_circle(mp + Vector2(3.8 if float(m["vx"]) >= 0 else -3.8, -1.0), 3.2, Color("#E3A394"))


func _draw_dashed_screen_arrow(p0: Vector2, p1: Vector2, col: Color, phase: float) -> void:
	var steps := 14
	for i in range(steps):
		if i % 2 == 0:
			var t0 := float(i) / float(steps)
			var t1 := float(i + 1) / float(steps)
			var q0 := p0.lerp(p1, t0) + Vector2(sin(t0 * PI) * -36.0, 0.0)
			var q1 := p0.lerp(p1, t1) + Vector2(sin(t1 * PI) * -36.0, 0.0)
			_stage_overlay.draw_line(q0, q1, col, 4.5, true)
	# Animated traveling golden dot along the trajectory
	var tm := fmod(phase * 0.45, 1.0)
	var qm := p0.lerp(p1, tm) + Vector2(sin(tm * PI) * -36.0, 0.0)
	_stage_overlay.draw_circle(qm, 12.0, Color("#FFE49E"))
	# Arrowhead at p1
	var dir := (p1 - p0).normalized()
	var perp := Vector2(-dir.y, dir.x)
	_stage_overlay.draw_line(p1, p1 - dir * 26.0 + perp * 16.0, col, 5.0, true)
	_stage_overlay.draw_line(p1, p1 - dir * 26.0 - perp * 16.0, col, 5.0, true)


func _draw_stage_overlay() -> void:
	var st := _state.get_stats()
	var pulse := 0.5 + 0.5 * sin(_fire_phase)
	var mouth := _furnace_mouth_screen_pos()
	var furnace_vis := _is_furnace_visible_on_screen()

	# 1. 3D Furnace drop target halo when player is dragging Gathered Sand or the Giara!
	var carrying_any := (_dragging_jar and _jar_grains > 0) or (_carrying_hand and _hand_grains > 0)
	if carrying_any and furnace_vis:
		var drag_p := _jar_drag_screen_pos if _dragging_jar else _touch_screen
		var in_zone := _is_in_furnace_drop_zone(drag_p)
		var r_col := Color("#75ECD8", 0.95) if in_zone else Color("#FFE082", 0.80)
		_stage_overlay.draw_arc(mouth, (118.0 if not in_zone else 134.0) + pulse * 10.0, 0.0, TAU, 40, r_col, 5.5, true)
		var drop_txt := tr("HUD_FURNACE_DROP")
		var dsz := _ui_font.get_string_size(drop_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 27)
		_stage_overlay.draw_string(_ui_font, mouth + Vector2(-dsz.x * 0.5, 108.0), drop_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color("#FFF3C4"))

	# 2. Interactive 3-Step Tutorial Visual Beacons!
	if _state.tutorial_step == 0 and _primary_touch < 0:
		var sand_target := _world_to_screen(Vector2(_world_width * 0.48, _sim.get_surface_y() + 44.0))
		_stage_overlay.draw_circle(sand_target, 54.0 + pulse * 14.0, Color("#FFE082", 0.16))
		_stage_overlay.draw_arc(sand_target, 54.0 + pulse * 14.0, 0.0, TAU, 36, Color("#FFE082", 0.92), 5.0, true)
		_stage_overlay.draw_circle(sand_target, 14.0, Color("#FFF4C2", 0.95))
	elif _state.tutorial_step == 1 and _hand_grains > 0:
		var from_p := _touch_screen if (_primary_touch >= 0) else _pouch_rest_screen_pos()
		if furnace_vis:
			_draw_dashed_screen_arrow(from_p, mouth, Color("#FFE082", 0.90), _fire_phase)
	elif _state.tutorial_step == 2 and _tree_btn != null:
		var tr_rect := _tree_btn.get_global_rect().grow(10.0 + 8.0 * pulse)
		var tb_st := StyleBoxFlat.new()
		tb_st.bg_color = Color(0, 0, 0, 0)
		tb_st.border_color = Color("#75ECD8", 0.92)
		tb_st.set_border_width_all(5)
		tb_st.set_corner_radius_all(62)
		_stage_overlay.draw_style_box(tb_st, tr_rect)

	# 3. Draggable Gathered-Sand Pouch (when holding grains outside the Giara, or actively dragging them up to the 3D Furnace!)
	if _hand_grains > 0 and (_carrying_hand or (_primary_touch < 0 and not bool(st["has_jar"]))):
		var ppos := _touch_screen if _carrying_hand else _pouch_rest_screen_pos()
		var pr := 54.0 if _carrying_hand else (46.0 + 4.0 * pulse)
		_stage_overlay.draw_circle(ppos, pr + 10.0, Color("#F5B85C", 0.20))
		_stage_overlay.draw_circle(ppos, pr, Color("#3A2718F4"))
		_stage_overlay.draw_arc(ppos, pr, 0.0, TAU, 32, Color("#FFE082"), 4.0, true)
		# Mini golden sand mound inside the draggable pouch
		var mound := PackedVector2Array([
			ppos + Vector2(-26.0, 14.0),
			ppos + Vector2(-10.0, -14.0),
			ppos + Vector2(6.0, -18.0),
			ppos + Vector2(26.0, 14.0),
		])
		_stage_overlay.draw_colored_polygon(mound, Color("#F5BE58"))
		var ptxt := "%d / %d" % [_hand_grains, int(st["cap"])]
		var psz := _ui_font.get_string_size(ptxt, HORIZONTAL_ALIGNMENT_CENTER, -1, 24)
		_stage_overlay.draw_string(_ui_font, ppos + Vector2(-psz.x * 0.5, pr + 30.0), ptxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#FFE49E"))
		if not _carrying_hand:
			var up_txt := "▲"
			var usz := _ui_font.get_string_size(up_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 24)
			_stage_overlay.draw_string(_ui_font, ppos + Vector2(-usz.x * 0.5, -pr - 12.0), up_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#FFE082"))

	# 4. Physical Giara when grabbed and carried in the player's hand up toward the 3D Furnace!
	if _dragging_jar and bool(st["has_jar"]):
		var jpos := _jar_drag_screen_pos
		var jr := _jar_drag_screen_rect(jpos)
		var jcap := maxi(1, int(st["jar_cap"]))
		var jfill := clampf(float(_jar_grains) / float(jcap), 0.0, 1.0)
		var tilt := 0.55 if _is_in_furnace_drop_zone(jpos) else 0.0
		_stage_overlay.draw_set_transform(jpos, tilt, Vector2.ONE)
		var lr := Rect2(-jr.size * 0.5, jr.size)
		if jfill > 0.01:
			var btop := lr.position.y + lr.size.y * 0.35
			var bbot := lr.position.y + lr.size.y * 0.90
			var fh := (bbot - btop) * clampf(jfill, 0.08, 0.96)
			var snd := StyleBoxFlat.new()
			snd.bg_color = Color("#E5AF5E", 0.94)
			snd.set_corner_radius_all(16)
			_stage_overlay.draw_style_box(snd, Rect2(lr.position.x + lr.size.x * 0.14, bbot - fh, lr.size.x * 0.72, fh))
		if _jar_tex != null:
			_stage_overlay.draw_texture_rect(_jar_tex, lr, false)
		_stage_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		var jtxt := "%d / %d" % [_jar_grains, jcap]
		var jsz := _ui_font.get_string_size(jtxt, HORIZONTAL_ALIGNMENT_CENTER, -1, 25)
		var jbp := Vector2(jpos.x, jr.position.y + jr.size.y + 22.0)
		var jp := StyleBoxFlat.new()
		jp.bg_color = Color("#F4B254")
		jp.border_color = Color("#FFF0C2")
		jp.set_border_width_all(2)
		jp.set_corner_radius_all(16)
		_stage_overlay.draw_style_box(jp, Rect2(jbp - Vector2(jsz.x * 0.5 + 14, 18), Vector2(jsz.x + 28, 36)))
		_stage_overlay.draw_string(_ui_font, jbp + Vector2(-jsz.x * 0.5, 8), jtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("#261505"))

	# 5. Tactile Gathering Ring while actively scooping on exposed sand
	if _primary_touch >= 0 and not _carrying_hand and not _tree_overlay.visible and not _dragging_jar:
		var screen_r := maxf(46.0, float(st["scoop_radius"]) * _camera.zoom.x)
		if _compact_blocked:
			_stage_overlay.draw_circle(_touch_screen, screen_r, Color("#8E7D6F", 0.14))
			_stage_overlay.draw_arc(_touch_screen, screen_r, 0.0, TAU, 36, Color("#B5A292", 0.70), 4.5, true)
		else:
			_stage_overlay.draw_circle(_touch_screen, screen_r, Color("#F5B85C", 0.12))
			_stage_overlay.draw_arc(_touch_screen, screen_r, 0.0, TAU, 36, Color("#F5B85C", 0.52), 4.5, true)
			var fill_frac := clampf(_scoop_acc, 0.0, 1.0)
			if fill_frac > 0.01:
				_stage_overlay.draw_arc(_touch_screen, screen_r, -PI * 0.5, -PI * 0.5 + TAU * fill_frac, 36, Color("#FFE49E", 0.98), 8.0, true)
		if _hand_grains > 0:
			var badge_txt := "%d / %d  ▲" % [_hand_grains, int(st["cap"])]
			var bsz := _ui_font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 28)
			var bp := _touch_screen + Vector2(0.0, -screen_r - 30.0)
			var pill_st := StyleBoxFlat.new()
			pill_st.bg_color = Color("#2C2017F2")
			pill_st.border_color = Color("#F5B85C")
			pill_st.set_border_width_all(2)
			pill_st.set_corner_radius_all(18)
			_stage_overlay.draw_style_box(pill_st, Rect2(bp - Vector2(bsz.x * 0.5 + 16.0, 24.0), Vector2(bsz.x + 32.0, 42.0)))
			_stage_overlay.draw_string(_ui_font, bp + Vector2(-bsz.x * 0.5, 8.0), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#FFE49E"))

	# 6. Flying grains & molten 3D Fornace embers
	for f in _flying:
		var t := float(f["t"]) / maxf(0.05, float(f["dur"]))
		if t < 0.0 or t > 1.0:
			continue
		var s: Vector2 = f["start"]
		var e: Vector2 = f["target"]
		var p := s.lerp(e, t) + Vector2(0.0, -sin(t * PI) * 85.0)
		var col := Color("#FFE082") if bool(f["gold"]) else Color("#EEBE70")
		_stage_overlay.draw_circle(p, 8.5 if bool(f["gold"]) else 5.5, col)

	for em in _embers:
		var a := clampf(1.0 - float(em["t"]) / maxf(0.05, float(em["dur"])), 0.0, 1.0)
		var col: Color = em["col"]
		col.a = a
		_stage_overlay.draw_circle(em["pos"] as Vector2, 4.8 * a + 1.6, col)

	# 7. Floating +€ and combo text
	for fl in _floats:
		var alpha := clampf(1.0 - float(fl["t"]) / 1.1, 0.0, 1.0)
		var pos: Vector2 = fl["pos"] + Vector2(0.0, -float(fl["t"]) * 65.0)
		var col: Color = fl["col"]
		col.a = alpha
		_stage_overlay.draw_string(_ui_font, pos, str(fl["txt"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, col)
