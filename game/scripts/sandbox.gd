extends Node2D

enum GravityMode { TILT, DOWN, LEFT, RIGHT, UP }

const CONFIG_PATH := "res://data/sandbox_config.json"

var _cfg: Dictionary = {}
var _state: FondoGameState
var _sim: SandSim
var _audio: FondoSandAudio
var _updater: FondoUpdater
var _tree_overlay: FondoTreeOverlay
var _relic_chamber: FondoRelicChamber
var _ending_parallax: FondoEndingParallax

var _multimesh_node: MultiMeshInstance2D
var _multimesh: MultiMesh
var _shader_mat: ShaderMaterial
var _camera: Camera2D
var _helpers_node: Node2D
var _stage_overlay: Control
var _minimap_ctrl: Control

# High-craft 2.5D art assets
var _furnace_tex: Texture2D
var _wall_tex: Texture2D
var _jar_tex: Texture2D
var _pyramid_tex: Texture2D
var _ui_font: Font

var _world_width: float = 432.0
var _world_height: float = 11000.0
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

# Gameplay state: Hand (pre-Giara) & Physical Draggable Giara (post-Giara)
var _hand_grains: int = 0
var _hand_golds: int = 0
var _hand_value_sum: float = 0.0
var _jar_grains: int = 0
var _jar_golds: int = 0
var _jar_value_sum: float = 0.0
var _jar_screen_pos: Vector2 = Vector2.ZERO
var _dragging_jar: bool = false
var _jar_touch_idx: int = -1

var _scoop_acc: float = 0.0
var _launch_cool: float = 0.0
var _combo: int = 0
var _combo_timer: float = 0.0
var _shown_coins: float = 0.0
var _furnace_flare: float = 0.0
var _fire_phase: float = 0.0
var _machine_acc: float = 0.0
var _pulley_timers: Array[float] = [0.0, 1.8]
var _pulley_blocked: bool = false
var _compact_blocked: bool = false
var _compact_warn_timer: float = 0.0
var _pyr_initial_cover: int = 1
var _pyr_cover_now: int = 0
var _pyr_uncover_pct: int = 0
var _relic_check_timer: float = 0.0
var _sector_relics: Array = []
var _save_timer: float = 0.0
var _hud_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

# Visual particles & physical helpers
var _flying: Array = []   # [{start, target, t, dur, gold}]
var _embers: Array = []   # [{pos, vel, t, dur, col}]
var _floats: Array = []   # [{pos, txt, t, col}]
var _ants: Array = []
var _moles: Array = []

# Multi-touch tracking (single finger scoop/drag jar, two fingers pinch-zoom + pan)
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
var _modal_canvas: CanvasLayer
var _updater_canvas: CanvasLayer
var _hud_root: Control
var _coins_lbl: Label
var _left_lbl: Label
var _progress_bar: ProgressBar
var _hand_tool_ico: Control
var _hand_tool_lbl: Label
var _hand_count_lbl: Label
var _hand_bar: ProgressBar
var _tree_btn: Button
var _tree_badge: Label
var _relic_btn: Button
var _zoom_btn: Button
var _pyramid_btn: Button
var _hint_lbl: Label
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
	var full_page_open := (_tree_overlay != null and _tree_overlay.visible) or (_relic_chamber != null and _relic_chamber.visible) or (_ending_parallax != null and _ending_parallax.visible)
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

	# Play the 3-slide Illustrated Parallax Lore Intro on first launch!
	if not _state.lore_v8_seen:
		_ending_parallax.play_lore()
		_sync_overlay_visibility()


func _reset_all_input_state() -> void:
	_touches.clear()
	_touch_times.clear()
	_primary_touch = -1
	_dragging_jar = false
	_jar_touch_idx = -1
	_minimap_dragging = false
	_pinch_prev_dist = 0.0
	_scoop_acc = 0.0
	_launch_cool = 0.0
	_compact_blocked = false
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

	_furnace_tex = load("res://assets/textures/furnace_alcove.png") as Texture2D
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
		Vector3(-400.0, -400.0, -10.0),
		Vector3(_world_width + 800.0, _world_height + 800.0, 20.0)
	)

	_shader_mat.set_shader_parameter("surface_y", _sim.get_surface_y())
	_shader_mat.set_shader_parameter("world_height", _world_height)
	_sector_relics = _state.get_sector_relics(_state.current_sector, _world_width, _sim.get_surface_y(), _world_height)
	_cam_x = _world_width * 0.5
	_cam_y = _min_cam_y()
	_hand_grains = 0
	_hand_golds = 0
	_hand_value_sum = 0.0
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
		_top_pad = maxf(48.0, float(safe.position.y) * scale_y + 18.0)
		_bot_pad = maxf(44.0, float(win_size.y - (safe.position.y + safe.size.y)) * scale_y + 18.0)

	# Layer 10: Gameplay Stage & HUD
	_canvas = CanvasLayer.new()
	_canvas.layer = 10
	add_child(_canvas)

	_hud_root = Control.new()
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_hud_root)
	_fill_rect(_hud_root)

	# Full-screen stage overlay: Fixed Fornace Alcove at top, Draggable Giara on sand, Gathering Ring, Flying Grains, Embers, +€!
	_stage_overlay = Control.new()
	_stage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_overlay.draw.connect(_draw_stage_overlay)
	_hud_root.add_child(_stage_overlay)
	_fill_rect(_stage_overlay)

	# 1. Top Header Bar over the sunlit Fornace Alcove (1:1 Nano Banana gameplay mockup):
	#    Circular Settings | Centered Obsidian-Gold Wallet Pill | Circular Audio
	var top_bar := HBoxContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 26
	top_bar.offset_right = -26
	top_bar.offset_top = _top_pad
	top_bar.offset_bottom = _top_pad + 150
	top_bar.add_theme_constant_override("separation", 20)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(top_bar)

	var set_btn := Button.new()
	set_btn.custom_minimum_size = Vector2(96, 96)
	set_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	set_btn.add_theme_stylebox_override("normal", _pill("#3B2B1EE6", 48, "#D9A96C80", 2, 10))
	set_btn.add_theme_stylebox_override("pressed", _pill("#543D2BF2", 48, "#F4C27A", 2, 4))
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
	wallet_panel.custom_minimum_size = Vector2(560, 146)
	wallet_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var wst := _pill("#2A1F16EB", 73, "#C7965888", 2, 14)
	wst.content_margin_left = 34
	wst.content_margin_right = 34
	wst.content_margin_top = 14
	wst.content_margin_bottom = 14
	wallet_panel.add_theme_stylebox_override("panel", wst)
	top_bar.add_child(wallet_panel)

	var wv := VBoxContainer.new()
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	wv.add_theme_constant_override("separation", 6)
	wallet_panel.add_child(wv)

	_coins_lbl = Label.new()
	_coins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coins_lbl.add_theme_font_size_override("font_size", 50)
	_coins_lbl.add_theme_color_override("font_color", Color("#FCE0A2"))
	wv.add_child(_coins_lbl)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 14)
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color("#17100A")
	pbg.set_corner_radius_all(7)
	var pfg := StyleBoxFlat.new()
	pfg.bg_color = Color("#F5BA5E")
	pfg.set_corner_radius_all(7)
	_progress_bar.add_theme_stylebox_override("background", pbg)
	_progress_bar.add_theme_stylebox_override("fill", pfg)
	wv.add_child(_progress_bar)

	_left_lbl = Label.new()
	_left_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_lbl.add_theme_font_size_override("font_size", 23)
	_left_lbl.add_theme_color_override("font_color", Color(txt2))
	wv.add_child(_left_lbl)

	var right_sp := Control.new()
	right_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(right_sp)

	var snd_btn := Button.new()
	snd_btn.custom_minimum_size = Vector2(96, 96)
	snd_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	snd_btn.add_theme_stylebox_override("normal", _pill("#3B2B1EE6", 48, "#D9A96C80", 2, 10))
	snd_btn.add_theme_stylebox_override("pressed", _pill("#543D2BF2", 48, "#F4C27A", 2, 4))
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

	# 2. Clean Sub-Alcove Strip right below the Fornace ledge (ZERO overlap with Fornace, Minimap, or Debug!):
	#    Left: Sigillo X/8 | Center: Stratum & Hardness Pill | Right: Quick Zoom 1x
	var alcove_h := _top_pad + 456.0
	var sub_bar := HBoxContainer.new()
	sub_bar.anchor_left = 0.0
	sub_bar.anchor_right = 1.0
	sub_bar.anchor_top = 0.0
	sub_bar.anchor_bottom = 0.0
	sub_bar.offset_left = 24
	sub_bar.offset_right = -24
	sub_bar.offset_top = alcove_h + 12.0
	sub_bar.offset_bottom = alcove_h + 80.0
	sub_bar.add_theme_constant_override("separation", 12)
	sub_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(sub_bar)

	_relic_btn = Button.new()
	_relic_btn.text = tr("HUD_BTN_RELICS") % 0
	_relic_btn.custom_minimum_size = Vector2(186, 66)
	_relic_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_relic_btn.add_theme_font_size_override("font_size", 23)
	_relic_btn.add_theme_stylebox_override("normal", _pill("#2C1F14EC", 33, "#E8B45E99", 2, 8))
	_relic_btn.add_theme_stylebox_override("pressed", _pill("#4C341EF5", 33, "#FFE082", 2, 4))
	_relic_btn.add_theme_color_override("font_color", Color("#FCE0A2"))
	_relic_btn.pressed.connect(func():
		_release_primary_touch()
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
	_stratum_lbl.add_theme_font_size_override("font_size", 22)
	_stratum_lbl.add_theme_color_override("font_color", Color("#FCE0A2"))
	_stratum_lbl.add_theme_stylebox_override("normal", _pill("#261B12E6", 29, "#C7965878", 2, 6))
	sub_bar.add_child(_stratum_lbl)

	_zoom_btn = Button.new()
	_zoom_btn.text = "1×"
	_zoom_btn.custom_minimum_size = Vector2(96, 66)
	_zoom_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zoom_btn.add_theme_font_size_override("font_size", 26)
	_zoom_btn.add_theme_stylebox_override("normal", _pill("#2C1F14EC", 33, "#D9A96C88", 2, 8))
	_zoom_btn.add_theme_stylebox_override("pressed", _pill("#543D2BF5", 33, "#F4C27A", 2, 4))
	_zoom_btn.add_theme_color_override("font_color", Color("#F9D896"))
	_zoom_btn.pressed.connect(_on_cycle_zoom)
	sub_bar.add_child(_zoom_btn)

	# 3. Sleek Right-Edge 5-Strata Depth Minimap (cleanly below Zoom button and above Hint/Bottom bar!)
	_minimap_ctrl = Control.new()
	_minimap_ctrl.anchor_left = 1.0
	_minimap_ctrl.anchor_right = 1.0
	_minimap_ctrl.anchor_top = 0.0
	_minimap_ctrl.anchor_bottom = 1.0
	_minimap_ctrl.offset_left = -58
	_minimap_ctrl.offset_right = -14
	_minimap_ctrl.offset_top = alcove_h + 96.0
	_minimap_ctrl.offset_bottom = -(_bot_pad + 236.0)
	_minimap_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_minimap_ctrl.draw.connect(_draw_depth_minimap)
	_minimap_ctrl.gui_input.connect(_on_minimap_input)
	_hud_root.add_child(_minimap_ctrl)

	# 4. Contextual Banner Slot above Bottom Bar (either Pyramid Final CTA OR Hint Pill — never overlapping!)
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
	_pyramid_btn.add_theme_stylebox_override("normal", _pill("#F4B254", 36, "#FFF2C2", 3, 14))
	_pyramid_btn.add_theme_stylebox_override("pressed", _pill("#DC9638", 36, "#FFE082", 3, 6))
	_pyramid_btn.add_theme_color_override("font_color", Color("#261505"))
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
	_hint_lbl.offset_left = 38
	_hint_lbl.offset_right = -38
	_hint_lbl.offset_top = -(_bot_pad + 224.0)
	_hint_lbl.offset_bottom = -(_bot_pad + 148.0)
	_hint_lbl.add_theme_font_size_override("font_size", 23)
	_hint_lbl.add_theme_color_override("font_color", Color(txt))
	_hint_lbl.add_theme_stylebox_override("normal", _pill("#261B12EC", 28, "#C7965870", 2, 8))
	_hud_root.add_child(_hint_lbl)

	# 5. Bottom One-Handed Floating Capsules (1:1 Nano Banana gameplay mockup):
	#    Left: Tool Vector Icon + Name + Count + Golden Bar | Right: Golden "Albero" Stadium Button + Mint Badge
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
	_hud_root.add_child(bot_bar)

	var hand_panel := PanelContainer.new()
	hand_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h_st := _pill("#36271BEC", 54, "#D9A96C88", 2, 12)
	h_st.content_margin_left = 24
	h_st.content_margin_right = 26
	h_st.content_margin_top = 16
	h_st.content_margin_bottom = 16
	hand_panel.add_theme_stylebox_override("panel", h_st)
	bot_bar.add_child(hand_panel)

	var hand_hbox := HBoxContainer.new()
	hand_hbox.add_theme_constant_override("separation", 16)
	hand_panel.add_child(hand_hbox)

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
	hand_hbox.add_child(hv)

	var hr := HBoxContainer.new()
	hv.add_child(hr)

	_hand_tool_lbl = Label.new()
	_hand_tool_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_tool_lbl.add_theme_font_size_override("font_size", 32)
	_hand_tool_lbl.add_theme_color_override("font_color", Color(txt))
	hr.add_child(_hand_tool_lbl)

	_hand_count_lbl = Label.new()
	_hand_count_lbl.add_theme_font_size_override("font_size", 30)
	_hand_count_lbl.add_theme_color_override("font_color", Color("#F9D896"))
	hr.add_child(_hand_count_lbl)

	_hand_bar = ProgressBar.new()
	_hand_bar.min_value = 0.0
	_hand_bar.max_value = 1.0
	_hand_bar.show_percentage = false
	_hand_bar.custom_minimum_size = Vector2(0, 18)
	var hbg := StyleBoxFlat.new()
	hbg.bg_color = Color("#1B120C")
	hbg.set_corner_radius_all(9)
	var hfg := StyleBoxFlat.new()
	hfg.bg_color = Color("#F5BC62")
	hfg.set_corner_radius_all(9)
	_hand_bar.add_theme_stylebox_override("background", hbg)
	_hand_bar.add_theme_stylebox_override("fill", hfg)
	hv.add_child(_hand_bar)

	_tree_btn = Button.new()
	_tree_btn.text = ""
	_tree_btn.custom_minimum_size = Vector2(286, 132)
	_tree_btn.add_theme_stylebox_override("normal", _pill(prim, 54, "#FFE0A3", 2, 12))
	_tree_btn.add_theme_stylebox_override("pressed", _pill("#DC9638", 54, "#F5BE69", 2, 4))
	_tree_btn.pressed.connect(func():
		_release_primary_touch()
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
	tree_ico.draw.connect(func(): _draw_tree_icon(tree_ico, Color(on_prim)))
	tree_btn_content.add_child(tree_ico)

	var tree_txt := Label.new()
	tree_txt.text = tr("HUD_BTN_TREE")
	tree_txt.add_theme_font_size_override("font_size", 35)
	tree_txt.add_theme_color_override("font_color", Color(on_prim))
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
	_tree_badge.add_theme_color_override("font_color", Color("#0B2623"))
	var bdg_st := _pill("#75ECD8", 29, "#1A1410", 2)
	bdg_st.content_margin_left = 6
	bdg_st.content_margin_right = 6
	bdg_st.content_margin_top = 4
	bdg_st.content_margin_bottom = 4
	_tree_badge.add_theme_stylebox_override("normal", bdg_st)
	_tree_btn.add_child(_tree_badge)

	# 6. Collapsible Debug Panel cleanly positioned BELOW sub-alcove strip (zero overlap with Sigillo X/8!)
	_debug_panel = PanelContainer.new()
	_debug_panel.visible = bool(_state.settings.get("debug", false))
	_debug_panel.add_theme_stylebox_override("panel", _pill("#201812EC", 22, "#6E563B", 1))
	_debug_panel.position = Vector2(24, alcove_h + 96.0)
	_hud_root.add_child(_debug_panel)

	var dbg_v := VBoxContainer.new()
	dbg_v.add_theme_constant_override("separation", 8)
	_debug_panel.add_child(dbg_v)
	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 21)
	_debug_label.add_theme_color_override("font_color", Color(txt))
	dbg_v.add_child(_debug_label)

	_budget_btn = Button.new()
	_budget_btn.text = "Budget: 5K"
	_budget_btn.add_theme_font_size_override("font_size", 21)
	_budget_btn.add_theme_stylebox_override("normal", _pill("#3A2D22", 14))
	_budget_btn.add_theme_color_override("font_color", Color(txt))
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

	# Layer 40: Centered Settings & Reset Modals with dimmed backdrop
	_modal_canvas = CanvasLayer.new()
	_modal_canvas.layer = 40
	add_child(_modal_canvas)
	_build_settings_modal(_modal_canvas, "#261D16", "#3A2C21", prim, on_prim, txt)

	# Layer 50: Topmost OTA Updater Banner (always reachable above every screen!)
	_updater_canvas = CanvasLayer.new()
	_updater_canvas.layer = 50
	add_child(_updater_canvas)

	_update_panel = PanelContainer.new()
	_update_panel.visible = false
	_update_panel.add_theme_stylebox_override("panel", _pill("#2C2017F8", 26, "#F4B254", 2, 12))
	_update_panel.anchor_left = 0.0
	_update_panel.anchor_right = 1.0
	_update_panel.anchor_top = 0.0
	_update_panel.anchor_bottom = 0.0
	_update_panel.offset_left = 26
	_update_panel.offset_right = -26
	_update_panel.offset_top = _top_pad + 162
	_update_panel.offset_bottom = _top_pad + 266
	_updater_canvas.add_child(_update_panel)

	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 12)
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
	_update_install_btn.add_theme_stylebox_override("normal", _pill(prim, 18))
	_update_install_btn.add_theme_color_override("font_color", Color(on_prim))
	_update_install_btn.pressed.connect(func(): _updater.trigger_install())
	uh.add_child(_update_install_btn)

	var uclose := Button.new()
	uclose.text = "×"
	uclose.add_theme_font_size_override("font_size", 28)
	uclose.add_theme_stylebox_override("normal", _pill("#3F3024", 18))
	uclose.add_theme_color_override("font_color", Color(txt))
	uclose.pressed.connect(func(): _update_panel.visible = false)
	uh.add_child(uclose)

	# Debug-only quick previews of the Parallax Ending & Buried Pyramid excavation
	var end_dbg_btn := Button.new()
	end_dbg_btn.text = "Anteprima Finale"
	end_dbg_btn.add_theme_font_size_override("font_size", 20)
	end_dbg_btn.add_theme_stylebox_override("normal", _pill("#4C3320", 14))
	end_dbg_btn.add_theme_color_override("font_color", Color("#F9D896"))
	end_dbg_btn.pressed.connect(func():
		_ending_parallax.play_ending()
		_sync_overlay_visibility()
	)
	dbg_v.add_child(end_dbg_btn)

	var pyr_dbg_btn := Button.new()
	pyr_dbg_btn.text = "Vai alla Piramide (S5)"
	pyr_dbg_btn.add_theme_font_size_override("font_size", 20)
	pyr_dbg_btn.add_theme_stylebox_override("normal", _pill("#4C3320", 14))
	pyr_dbg_btn.add_theme_color_override("font_color", Color("#75ECD8"))
	pyr_dbg_btn.pressed.connect(func():
		_state.current_sector = _state.total_sectors - 1
		_state.sector_sold = _state.grains_per_sector - 38000
		_state.sold = _state.total_grains - 38000
		_state.pyramid_exterior_freed = false
		_init_simulation()
		_cam_y = _world_height - 260.0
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
	var col := Color("#FCEAD2")
	ctrl.draw_arc(c, 11.0, 0.0, TAU, 16, col, 3.2, true)
	ctrl.draw_arc(c, 21.0, 0.0, TAU, 20, col, 3.2, true)
	for i in range(8):
		var a := float(i) * TAU / 8.0
		var dir := Vector2(cos(a), sin(a))
		ctrl.draw_line(c + dir * 21.0, c + dir * 27.0, col, 4.8, true)


func _draw_sound_icon(ctrl: Control) -> void:
	var c := ctrl.size * 0.5
	var on := bool(_state.settings.get("audio", true))
	var col := Color("#FCEAD2") if on else Color("#9A8674")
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

	var vis_h := _get_visible_world_height()
	var min_y := _min_cam_y()
	var max_y := maxf(min_y + 1.0, _max_cam_y())
	var frac := clampf((_cam_y - min_y) / (max_y - min_y), 0.0, 1.0)
	var ind_h := maxf(40.0, inner_h * clampf(vis_h / maxf(1.0, _world_height), 0.04, 0.32))
	var ind_y := 8.0 + frac * (inner_h - ind_h)
	var ind_st := StyleBoxFlat.new()
	ind_st.bg_color = Color("#FFF7E8F2")
	ind_st.set_corner_radius_all(8)
	_minimap_ctrl.draw_style_box(ind_st, Rect2(bx + 3.0, ind_y, bar_w - 6.0, ind_h))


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
	var sp_st := _pill(surf + "FC", 36, "#C7965899", 2, 18)
	sp_st.content_margin_left = 28
	sp_st.content_margin_right = 28
	sp_st.content_margin_top = 24
	sp_st.content_margin_bottom = 26
	_settings_panel.add_theme_stylebox_override("panel", sp_st)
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
	stitle.add_theme_color_override("font_color", Color(txt))
	sh.add_child(stitle)

	var sclose := Button.new()
	sclose.text = "×"
	sclose.custom_minimum_size = Vector2(76, 76)
	sclose.add_theme_font_size_override("font_size", 36)
	sclose.add_theme_stylebox_override("normal", _pill(cont, 38))
	sclose.add_theme_color_override("font_color", Color(txt))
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
		_reset_all_input_state()
		_ending_parallax.play_lore()
		_sync_overlay_visibility()
	)
	sv.add_child(lore_btn)

	var rbtn := _make_setting_btn("#5A2A27", txt)
	rbtn.text = tr("SET_RESET")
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
	var rp_st := _pill(surf + "FC", 36, "#C7965899", 2, 18)
	rp_st.content_margin_left = 28
	rp_st.content_margin_right = 28
	rp_st.content_margin_top = 26
	rp_st.content_margin_bottom = 26
	_reset_confirm_panel.add_theme_stylebox_override("panel", rp_st)
	r_center.add_child(_reset_confirm_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 22)
	_reset_confirm_panel.add_child(rv)

	var rlbl := Label.new()
	rlbl.text = tr("SET_RESET_CONFIRM")
	rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rlbl.add_theme_font_size_override("font_size", 27)
	rlbl.add_theme_color_override("font_color", Color(txt))
	rv.add_child(rlbl)

	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 16)
	rv.add_child(rh)

	var cbtn := _make_setting_btn(cont, txt)
	cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cbtn.text = tr("SET_CANCEL")
	cbtn.pressed.connect(func(): _reset_backdrop.visible = false)
	rh.add_child(cbtn)

	var okbtn := _make_setting_btn(prim, on_prim)
	okbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	okbtn.text = tr("SET_CONFIRM")
	okbtn.pressed.connect(func():
		_reset_backdrop.visible = false
		_state.reset_progress()
		_shown_coins = 0.0
		_init_simulation()
		FondoSaveManager.save_atomic(_state)
	)
	rh.add_child(okbtn)


func _make_setting_btn(bg: String, fg: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 78)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_stylebox_override("normal", _pill(bg, 26))
	b.add_theme_stylebox_override("pressed", _pill(bg, 26))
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
	if _hand_tool_ico:
		_hand_tool_ico.queue_redraw()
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
	var bot_target_y := vp.y - (_bot_pad + 225.0)
	return _world_height + (vp.y * 0.5 - bot_target_y) / maxf(0.01, z)


func _min_cam_y() -> float:
	var vp := get_viewport_rect().size
	var z := _camera.zoom.y if (_camera != null and _camera.zoom.y > 0.001) else (_get_base_zoom() * _user_zoom)
	var target_screen_y := (_top_pad + 456.0) + 92.0
	var top_y := _sim.get_surface_y() + (vp.y * 0.5 - target_screen_y) / maxf(0.01, z)
	return minf(top_y, _floor_cam_y())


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


func _furnace_alcove_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var h := _top_pad + 456.0
	return Rect2(0.0, 0.0, vp.x, h)


func _furnace_mouth_pos() -> Vector2:
	var r := _furnace_alcove_rect()
	return Vector2(r.size.x * 0.5, _top_pad + 285.0)


func _jar_rest_screen_pos() -> Vector2:
	var vp := get_viewport_rect().size
	# Rests cleanly on the sand well above the Hint pill & Bottom Bar (zero overlap!)
	return Vector2(vp.x * 0.20, vp.y - _bot_pad - 365.0)


func _jar_screen_rect_at(center: Vector2) -> Rect2:
	# TRUE 210x398 aspect ratio (0.527) so glass_jar.png is NEVER squashed!
	var w := 112.0
	var h := 212.0
	return Rect2(center - Vector2(w * 0.5, h * 0.5), Vector2(w, h))


func _unhandled_input(event: InputEvent) -> void:
	if _tree_overlay.visible or _relic_chamber.visible or _ending_parallax.visible or _settings_backdrop.visible or _reset_backdrop.visible:
		return
	var st := _state.get_stats()
	var now_ms := Time.get_ticks_msec()

	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			# Self-heal ghost touches dropped by Android screen lock / notification shade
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
				# 1. Check if player tapped an uncovered buried Relic Fragment!
				var wp := _screen_to_world(event.position)
				for rel in _sector_relics:
					if not bool(rel["found"]) and bool(rel["uncovered"]):
						var rpos := Vector2(float(rel["x"]), float(rel["y"]))
						if wp.distance_to(rpos) <= float(rel["size"]) * 1.45:
							rel["found"] = true
							var rid := str(rel["id"])
							_state.collect_relic(rid)
							_audio.play_chime(true)
							FondoHaptics.tap_gold_or_buy()
							FondoSaveManager.save_atomic(_state)
							_reset_all_input_state()
							_relic_chamber.open_chamber(rid)
							_sync_overlay_visibility()
							return
				# 2. Check if user grabbed the physical Giara on the sand!
				if bool(st["has_jar"]) and _jar_grains > 0:
					var jpos := _jar_screen_pos if _jar_screen_pos.length() > 1.0 else _jar_rest_screen_pos()
					var hit := _jar_screen_rect_at(jpos).grow(34.0)
					if hit.has_point(event.position):
						_dragging_jar = true
						_jar_touch_idx = idx
						_jar_screen_pos = event.position
						FondoHaptics.tap_scoop()
						return
				# 3. Otherwise start holding on the sand to scoop
				_primary_touch = idx
				_touch_screen = event.position
				_touch_world = wp
				_scoop_acc = 0.0
				_compact_blocked = false
			elif _touches.size() == 2:
				_release_primary_touch()
				_dragging_jar = false
				_jar_touch_idx = -1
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
			# Smooth two-finger pinch-to-zoom + pan!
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
			_jar_screen_pos = event.position
		elif idx == _primary_touch:
			_touch_screen = event.position
			_touch_world = _screen_to_world(event.position)

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_user_zoom = clampf(_user_zoom * 1.15, 1.0, 4.5)
			_update_camera_fit()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_user_zoom = clampf(_user_zoom * 0.87, 1.0, 4.5)
			_update_camera_fit()


func _release_primary_touch() -> void:
	_primary_touch = -1
	_scoop_acc = 0.0
	if _hand_grains > 0:
		var st := _state.get_stats()
		if bool(st["has_jar"]):
			_deposit_hand_into_jar(st)
		else:
			_smelt_hand_in_furnace(st)


func _release_dragged_jar() -> void:
	_dragging_jar = false
	_jar_touch_idx = -1
	var mouth := _furnace_mouth_pos()
	# If dragged up near the glowing Fornace, empty the entire Giara into the fire!
	if _jar_screen_pos.y < _top_pad + 540.0 or _jar_screen_pos.distance_to(mouth) < 280.0:
		_empty_jar_into_furnace()


func _deposit_hand_into_jar(st: Dictionary) -> void:
	var jcap := int(st["jar_cap"])
	var space := maxi(0, jcap - _jar_grains)
	var put := mini(_hand_grains, space)
	if put > 0:
		var ratio := float(put) / float(maxi(1, _hand_grains))
		var golds_put := mini(_hand_golds, int(round(float(_hand_golds) * ratio)))
		_jar_grains += put
		_jar_golds += golds_put
		_jar_value_sum += _hand_value_sum * ratio
		var jpos := _jar_screen_pos if _jar_screen_pos.length() > 1.0 else _jar_rest_screen_pos()
		var origin := _touch_screen if _touch_screen.length() > 1.0 else jpos + Vector2(0, 80)
		for i in range(mini(put, 16)):
			_flying.append({
				"start": origin + Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-14, 14)),
				"target": jpos + Vector2(_rng.randf_range(-20, 20), -40),
				"t": -float(i) * 0.012,
				"dur": 0.32,
				"gold": i < golds_put,
			})
		_audio.play_pour(put)
		FondoHaptics.tap_launch()
	_hand_grains = 0
	_hand_golds = 0
	_hand_value_sum = 0.0


func _smelt_hand_in_furnace(st: Dictionary) -> void:
	var n := _hand_grains
	var golds := _hand_golds
	var vsum := _hand_value_sum
	_hand_grains = 0
	_hand_golds = 0
	_hand_value_sum = 0.0
	var origin := _touch_screen if _touch_screen.length() > 1.0 else Vector2(get_viewport_rect().size.x * 0.5, get_viewport_rect().size.y * 0.65)
	_deliver_to_furnace(n, golds, vsum, origin, st, n >= int(st["cap"]) and int(st["cap"]) > 1)


func _empty_jar_into_furnace() -> void:
	if _jar_grains <= 0:
		return
	var st := _state.get_stats()
	var n := _jar_grains
	var golds := _jar_golds
	var vsum := _jar_value_sum
	_jar_grains = 0
	_jar_golds = 0
	_jar_value_sum = 0.0
	_deliver_to_furnace(n, golds, vsum, _jar_screen_pos, st, n >= int(st["jar_cap"]))


func _deliver_to_furnace(n: int, golds: int, vsum: float, origin: Vector2, st: Dictionary, is_full_batch: bool) -> void:
	if n <= 0:
		return
	if is_full_batch and _combo_timer > 0.0:
		_combo = mini(3, _combo + 1)
	else:
		_combo = 0
	_combo_timer = 3.2

	var mult := 1.0 + float(st["serie_bonus"]) * float(_combo) / 3.0
	var avg_val_mult := (vsum / float(maxi(1, n))) if vsum > 0.0 else 1.0
	var money := (float(n - golds) + float(golds) * float(st["gold_x"])) * float(st["value"]) * avg_val_mult * mult
	_pay_grains(n, money)

	var mouth := _furnace_mouth_pos()
	var dur := float(st["flight"])
	if not bool(_state.settings.get("reduced_motion", false)):
		for i in range(mini(n, 30)):
			_flying.append({
				"start": origin + Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-20, 20)),
				"target": mouth + Vector2(_rng.randf_range(-36, 36), _rng.randf_range(-16, 16)),
				"t": -float(i) * 0.012,
				"dur": dur,
				"gold": i < golds,
			})
		for _e in range(mini(24, 6 + n)):
			_embers.append({
				"pos": mouth + Vector2(_rng.randf_range(-35, 35), _rng.randf_range(-10, 14)),
				"vel": Vector2(_rng.randf_range(-90, 90), _rng.randf_range(-180, -60)),
				"t": 0.0,
				"dur": _rng.randf_range(0.45, 0.95),
				"col": Color("#FFE082") if _rng.randf() > 0.4 else Color("#FF8A3D"),
			})

	_spawn_float(mouth + Vector2(68, -10), "+%s €" % _fmt_money(money), Color("#FFE082") if golds > 0 else Color("#FFF4E0"))
	if _combo > 0:
		_spawn_float(mouth + Vector2(-180, -10), tr("HUD_SERIES") % _combo, Color("#75ECD8"))

	_launch_cool = dur * 0.30
	_furnace_flare = 1.0
	_audio.play_pour(n)
	if golds > 0 or n >= 20:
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

	# Side-mounted Carrucole (pulleys): stop and alert player if an uncovered relic blocks the way!
	var p_cnt := int(st["pulleys"])
	_pulley_blocked = false
	if p_cnt > 0:
		for rel in _sector_relics:
			if not bool(rel["found"]) and bool(rel["uncovered"]):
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

	# Smoothly spring Giara back to resting spot on the sand when not dragged
	var rest_p := _jar_rest_screen_pos()
	if _jar_screen_pos.length() < 1.0:
		_jar_screen_pos = rest_p
	elif not _dragging_jar:
		_jar_screen_pos = _jar_screen_pos.lerp(rest_p, minf(1.0, dt * 10.0))

	# Hold-on-sand scooping: ONLY allowed on exposed surface/crater walls (prevents deep holes & upward shockwaves!)
	if _primary_touch >= 0 and _launch_cool <= 0.0 and not _tree_overlay.visible and not _dragging_jar:
		var scoop_r := float(st["scoop_radius"])
		var exposed := _sim.is_point_exposed(_touch_world, scoop_r)
		_compact_blocked = not exposed
		if _compact_blocked:
			_compact_warn_timer = 1.8
			_scoop_acc = 0.0
		else:
			var cap := int(st["cap"])
			if _hand_grains < cap:
				var surf := _sim.get_surface_y()
				var depth_f := clampf((_touch_world.y - surf) / maxf(1.0, _world_height - surf), 0.0, 1.0)
				var stratum := _state.get_stratum_at(depth_f)
				var raw_h := maxf(0.5, float(stratum.get("hardness", 1.0)))
				var red := float(st["hardness_red"]) + (float(st["deep_hardness_red"]) if depth_f > 0.55 else 0.0)
				var hardness := maxf(0.5, raw_h * maxf(0.35, 1.0 - red))
				var val_mult := float(stratum.get("value_mult", 1.0))
				_scoop_acc += (float(st["rate"]) / hardness) * dt
				var want := mini(cap - _hand_grains, int(floor(_scoop_acc)))
				if want > 0:
					var got := _sim.scoop_at(_touch_world, scoop_r, want)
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
				if bool(st["has_jar"]):
					_deposit_hand_into_jar(st)
				else:
					_smelt_hand_in_furnace(st)
	else:
		_compact_blocked = false

	_step_helpers(dt, st)

	# Periodically check buried relics & external sand covering the Sector 5 Pyramid (real C++ queries!)
	_relic_check_timer += dt
	if _relic_check_timer >= 0.35:
		_relic_check_timer = 0.0
		for rel in _sector_relics:
			if bool(rel["found"]) or bool(rel["uncovered"]):
				continue
			var rx := float(rel["x"])
			var ry := float(rel["y"])
			var rs := float(rel["size"])
			var above := _sim.count_grains_in_rect(rx - rs * 0.75, ry - rs * 1.9, rx + rs * 0.75, ry - rs * 0.15)
			if above <= 8:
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
	_furnace_flare = maxf(0.0, _furnace_flare - dt * 2.8)

	for i in range(_flying.size() - 1, -1, -1):
		var f: Dictionary = _flying[i]
		f["t"] = float(f["t"]) + dt
		if float(f["t"]) >= float(f["dur"]):
			_flying.remove_at(i)
	for i in range(_embers.size() - 1, -1, -1):
		var e: Dictionary = _embers[i]
		e["t"] = float(e["t"]) + dt
		e["pos"] = (e["pos"] as Vector2) + (e["vel"] as Vector2) * dt
		if float(e["t"]) >= float(e["dur"]):
			_embers.remove_at(i)
	for i in range(_floats.size() - 1, -1, -1):
		var fl: Dictionary = _floats[i]
		fl["t"] = float(fl["t"]) + dt
		if float(fl["t"]) >= 1.1:
			_floats.remove_at(i)

	_stage_overlay.queue_redraw()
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
	var rem_total := maxi(0, _state.total_grains - _state.sold)
	var rem_sector := maxi(0, _state.grains_per_sector - _state.sector_sold)
	_left_lbl.text = tr("HUD_REMAINING") % FondoGameState.format_int(rem_total)
	_progress_bar.value = float(_state.sold) / float(maxi(1, _state.total_grains))

	_hand_tool_lbl.text = tr(str(st["tool_name_key"]))
	var cap := int(st["cap"])
	_hand_count_lbl.text = tr("HUD_HAND") % [_hand_grains, cap]
	_hand_bar.value = float(_hand_grains) / float(maxi(1, cap))

	_relic_btn.text = tr("HUD_BTN_RELICS") % _state.found_relics.size()
	_pyramid_btn.visible = _state.can_assemble_pyramid() and not _state.ending_completed

	var surf := _sim.get_surface_y()
	var cam_depth := clampf((_cam_y - surf) / maxf(1.0, _world_height - surf), 0.0, 1.0)
	var cur_s := _state.get_stratum_at(cam_depth)
	_stratum_lbl.text = tr("HUD_STRATUM_FMT") % [tr(str(cur_s.get("name_key", "STRATUM_0"))), _state.current_sector + 1, float(cur_s.get("hardness", 1.0))]

	var aff := _state.count_affordable()
	_tree_badge.visible = aff > 0
	if aff > 0:
		_tree_badge.text = str(aff)

	# Priority contextual banner: Compact Guard / Pyramid / Pulley Blocked / Sector Depth Gate / Relic Ready / Intro Hints
	var has_uncovered := false
	for rel in _sector_relics:
		if not bool(rel["found"]) and bool(rel["uncovered"]):
			has_uncovered = true
			break

	if _pyramid_btn.visible:
		_hint_lbl.visible = false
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
	elif bool(st["has_jar"]) and _jar_grains > 0 and _state.sold < 250:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_HINT_JAR")
	elif _state.sold < 8:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_HINT_START")
	elif _state.sold < 30:
		_hint_lbl.visible = true
		_hint_lbl.text = tr("HUD_HINT_SCROLL")
	else:
		_hint_lbl.visible = false

	if _debug_panel.visible:
		var build_num := int(_cfg.get("app", {}).get("build_number", 8))
		_debug_label.text = "\n".join(PackedStringArray([
			tr("DBG_FPS") % Engine.get_frames_per_second(),
			tr("DBG_GRAINS") % [FondoGameState.format_int(int(sim_stats.get("remaining", 0))), FondoGameState.format_int(int(sim_stats.get("visible", 0))), str(int(sim_stats.get("awake", 0)))],
			tr("DBG_SIM") % [float(sim_stats.get("step_ms", 0.0)), int(sim_stats.get("pending_wake", 0))],
			tr("DBG_MEM") % float(sim_stats.get("memory_mb", 0.0)),
			tr("DBG_GRAVITY") % [_smooth_gravity.x, _smooth_gravity.y],
			tr("DBG_BUILD") % build_num,
		]))


func _draw() -> void:
	draw_rect(Rect2(0.0, -900.0, _world_width, _world_height + 900.0), Color("#261B13"), true)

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

	# Monumental 2.5D Buried Sandstone Pyramid sitting solidly at the bottom of Sector 5!
	# Because SandWorld excludes grains from the pyramid interior, the Pyramid is clearly visible at the bottom
	# while external sand buries its sloped left/right flanks and capstone until excavated!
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
	else:
		# Below Sectors 1-4 bedrock floor: tantalizing ancient golden Pyramid apex waiting deeper underground!
		var tip := PackedVector2Array([
			Vector2(_world_width * 0.5, _world_height + 24.0),
			Vector2(_world_width * 0.5 + 150.0, _world_height + 210.0),
			Vector2(_world_width * 0.5 - 150.0, _world_height + 210.0),
		])
		draw_rect(Rect2(-240.0, _world_height, _world_width + 480.0, 480.0), Color("#1E150F"), true)
		draw_colored_polygon(tip, Color("#7A5830", 0.55))
		draw_polyline(PackedVector2Array([tip[0], tip[1], tip[2], tip[0]]), Color("#F5C16C", 0.55), 3.0, true)

	if _state.current_sector == _state.total_sectors - 1:
		draw_rect(Rect2(-240.0, _world_height, _world_width + 480.0, 480.0), Color("#2B1D13"), true)
	draw_line(Vector2(0.0, 0.0), Vector2(0.0, _world_height), Color("#1A110B", 0.75), 4.0)
	draw_line(Vector2(_world_width, 0.0), Vector2(_world_width, _world_height), Color("#1A110B", 0.75), 4.0)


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
			# Subtle golden glint on the Pyramid capstone & altar beneath the last sand strata
			var apex_pos := Vector2(_world_width * 0.5, _world_height - 340.0)
			_helpers_node.draw_circle(apex_pos, 18.0 + 5.0 * pulse, Color("#F5B85C", 0.14))

	# 1. Buried & Uncovered Relic Fragments in this sector
	for rel in _sector_relics:
		if bool(rel["found"]):
			continue
		var rp := Vector2(float(rel["x"]), float(rel["y"]))
		var rs := float(rel["size"])
		var uncov := bool(rel["uncovered"])
		var det_boost := 0.14 * float(st["detector_lv"])
		if uncov:
			_helpers_node.draw_circle(rp, rs * (1.35 + 0.18 * pulse), Color("#FFE082", 0.28))
			_helpers_node.draw_circle(rp, rs * 0.75, Color("#E8AD4E"))
			_helpers_node.draw_arc(rp, rs * 0.75, 0.0, TAU, 20, Color("#FFF7D6"), 2.5, true)
			_helpers_node.draw_circle(rp, rs * 0.28, Color("#FFF8DC"))
		else:
			# Subtle mineral shimmer beneath the sand (brighter with Rilevatore!)
			_helpers_node.draw_circle(rp, rs * (0.95 + det_boost), Color("#F5B85C", 0.12 + det_boost))
			_helpers_node.draw_circle(rp, rs * 0.55, Color("#8C6230", 0.55))

	# 2. Side-mounted Carrucole (Pulleys on left & right rock walls with ropes & swinging buckets!)
	var p_cnt := int(st["pulleys"])
	var ptrip := maxf(0.4, float(st["pulley_trip"]))
	for k in range(mini(p_cnt, 2)):
		var px := 16.0 if k == 0 else (_world_width - 16.0)
		var top_y := _sim.get_surface_y() - 60.0
		var bot_y := _sim.get_surface_y() + 18.0
		var t := clampf(_pulley_timers[k] / ptrip, 0.0, 1.0)
		var bucket_y := lerpf(top_y, bot_y, absf(1.0 - 2.0 * t))
		var rim_col := Color("#FF6B6B") if _pulley_blocked else Color("#F5B85C")
		# Wheel mounted on rock wall
		_helpers_node.draw_circle(Vector2(px, top_y), 9.0, Color("#3A2A1E"))
		_helpers_node.draw_arc(Vector2(px, top_y), 9.0, 0.0, TAU, 16, rim_col, 2.5, true)
		# Rope & bucket
		_helpers_node.draw_line(Vector2(px, top_y + 9.0), Vector2(px, bucket_y), Color("#C9A87A"), 2.0, true)
		_helpers_node.draw_rect(Rect2(Vector2(px - 7.0, bucket_y), Vector2(14.0, 11.0)), Color("#7A5230"), true)
		_helpers_node.draw_rect(Rect2(Vector2(px - 7.0, bucket_y), Vector2(14.0, 11.0)), rim_col, false, 1.8)

	# 3. Physical Ants & Moles
	for ant in _ants:
		var ap := Vector2(float(ant["x"]), _sim.get_surface_y() + 2.0)
		_helpers_node.draw_circle(ap, 3.6, Color("#24150E"))
		_helpers_node.draw_circle(ap + Vector2(float(ant["dir"]) * 3.2, -0.5), 2.5, Color("#4D2B1A"))
	for m in _moles:
		var mp := Vector2(float(m["x"]), float(m["y"]))
		_helpers_node.draw_circle(mp, 9.0, Color("#4A3A32"))
		_helpers_node.draw_circle(mp + Vector2(3.8 if float(m["vx"]) >= 0 else -3.8, -1.0), 3.2, Color("#E3A394"))


func _draw_stage_overlay() -> void:
	var st := _state.get_stats()

	# 1. FIXED TOP FORNACE ALCOVE (warm sunlit sandstone cavern + glowing furnace!)
	var alcove := _furnace_alcove_rect()
	if _furnace_tex != null:
		_stage_overlay.draw_texture_rect(_furnace_tex, alcove, false)
	else:
		_stage_overlay.draw_rect(alcove, Color("#4E3927"), true)

	# Animated molten fire glow inside the Fornace mouth
	var mouth := _furnace_mouth_pos()
	var pulse := 0.5 + 0.5 * sin(_fire_phase)
	var glow_r := 78.0 + pulse * 14.0 + _furnace_flare * 52.0
	_stage_overlay.draw_circle(mouth, glow_r, Color("#FF9436", 0.16 + _furnace_flare * 0.25))
	_stage_overlay.draw_circle(mouth, glow_r * 0.55, Color("#FFD466", 0.20 + _furnace_flare * 0.30))

	# Highlight drop target when player is dragging the Giara upward
	if _dragging_jar:
		_stage_overlay.draw_arc(mouth, 118.0 + pulse * 10.0, 0.0, TAU, 36, Color("#FFE082", 0.85), 5.0, true)
		var drop_txt := tr("HUD_FURNACE_DROP")
		var dsz := _ui_font.get_string_size(drop_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 28)
		_stage_overlay.draw_string(_ui_font, mouth + Vector2(-dsz.x * 0.5, 94.0), drop_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#FFE49E"))

	# 2. UNLOCKABLE PHYSICAL GIARA SITTING ON THE SAND (true aspect ratio, draggable up to Fornace!)
	if bool(st["has_jar"]):
		var jpos := _jar_screen_pos if _jar_screen_pos.length() > 1.0 else _jar_rest_screen_pos()
		var jr := _jar_screen_rect_at(jpos)
		var jcap := maxi(1, int(st["jar_cap"]))
		var jfill := clampf(float(_jar_grains) / float(jcap), 0.0, 1.0)

		# Soft contact shadow under jar on the sand
		if not _dragging_jar:
			var sh := StyleBoxFlat.new()
			sh.bg_color = Color(0.0, 0.0, 0.0, 0.35)
			sh.set_corner_radius_all(24)
			_stage_overlay.draw_style_box(sh, Rect2(jr.position + Vector2(10, jr.size.y - 16), Vector2(jr.size.x - 20, 22)))

		# Rising golden sand inside the tall glass jar
		if jfill > 0.01:
			var btop := jr.position.y + jr.size.y * 0.35
			var bbot := jr.position.y + jr.size.y * 0.90
			var fh := (bbot - btop) * clampf(jfill, 0.08, 0.96)
			var snd := StyleBoxFlat.new()
			snd.bg_color = Color("#E5AF5E", 0.92)
			snd.corner_radius_bottom_left = 20
			snd.corner_radius_bottom_right = 20
			snd.corner_radius_top_left = 10
			snd.corner_radius_top_right = 6
			_stage_overlay.draw_style_box(snd, Rect2(jr.position.x + jr.size.x * 0.14, bbot - fh, jr.size.x * 0.72, fh))

		if _jar_tex != null:
			_stage_overlay.draw_texture_rect(_jar_tex, jr, false)

		# Bold capacity badge below the Giara (glows amber when ready to drag to Fornace!)
		var jtxt := "%d / %d" % [_jar_grains, jcap]
		var jsz := _ui_font.get_string_size(jtxt, HORIZONTAL_ALIGNMENT_CENTER, -1, 24)
		var jbp := Vector2(jpos.x, jr.position.y + jr.size.y + 18.0)
		var jp := StyleBoxFlat.new()
		jp.bg_color = Color("#F4B254") if _jar_grains >= jcap else Color("#2C2017E8")
		jp.border_color = Color("#FFE0A3") if _jar_grains > 0 else Color("#7A5E42")
		jp.set_border_width_all(2)
		jp.set_corner_radius_all(16)
		_stage_overlay.draw_style_box(jp, Rect2(jbp - Vector2(jsz.x * 0.5 + 14, 18), Vector2(jsz.x + 28, 36)))
		var jfg := Color("#261505") if _jar_grains >= jcap else Color("#FFF4E0")
		_stage_overlay.draw_string(_ui_font, jbp + Vector2(-jsz.x * 0.5, 8), jtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, jfg)

	# 3. ON-TOP TACTILE GATHERING RING (warm amber on exposed sand, stone-gray if deep compacted strata!)
	if _primary_touch >= 0 and not _tree_overlay.visible and not _dragging_jar:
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
			var badge_txt := "+%d" % _hand_grains
			var bsz := _ui_font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 30)
			var bp := _touch_screen + Vector2(0.0, -screen_r - 28.0)
			var pill_st := StyleBoxFlat.new()
			pill_st.bg_color = Color("#2C2017EE")
			pill_st.border_color = Color("#F5B85C")
			pill_st.set_border_width_all(2)
			pill_st.set_corner_radius_all(18)
			_stage_overlay.draw_style_box(pill_st, Rect2(bp - Vector2(bsz.x * 0.5 + 16.0, 24.0), Vector2(bsz.x + 32.0, 42.0)))
			_stage_overlay.draw_string(_ui_font, bp + Vector2(-bsz.x * 0.5, 8.0), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#FFE49E"))

	# 4. Flying grains & molten Fornace embers
	for f in _flying:
		var t := float(f["t"]) / maxf(0.05, float(f["dur"]))
		if t < 0.0 or t > 1.0:
			continue
		var s: Vector2 = f["start"]
		var e: Vector2 = f["target"]
		var p := s.lerp(e, t) + Vector2(0.0, -sin(t * PI) * 110.0)
		var col := Color("#FFE082") if bool(f["gold"]) else Color("#EEBE70")
		_stage_overlay.draw_circle(p, 8.5 if bool(f["gold"]) else 5.5, col)

	for em in _embers:
		var a := clampf(1.0 - float(em["t"]) / maxf(0.05, float(em["dur"])), 0.0, 1.0)
		var col: Color = em["col"]
		col.a = a
		_stage_overlay.draw_circle(em["pos"] as Vector2, 4.5 * a + 1.5, col)

	# 5. Floating +€ and combo text
	for fl in _floats:
		var alpha := clampf(1.0 - float(fl["t"]) / 1.1, 0.0, 1.0)
		var pos: Vector2 = fl["pos"] + Vector2(0.0, -float(fl["t"]) * 65.0)
		var col: Color = fl["col"]
		col.a = alpha
		_stage_overlay.draw_string(_ui_font, pos, str(fl["txt"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 36, col)
