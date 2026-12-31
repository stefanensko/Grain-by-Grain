extends Control
class_name FondoTitleScreen

signal play_pressed
signal lore_pressed
signal settings_pressed

var _bg_tex: Texture2D
var _play_btn: Button
var _progress_lbl: Label
var _ver_lbl: Label
var _top_pad: float = 52.0
var _bot_pad: float = 44.0
var _phase: float = 0.0
var _art_ctrl: Control


func setup(top_pad: float, bot_pad: float, version_str: String) -> void:
	_top_pad = top_pad
	_bot_pad = bot_pad
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg_tex = load("res://assets/textures/ending_1.jpg") as Texture2D

	_art_ctrl = Control.new()
	_art_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_ctrl.draw.connect(_draw_backdrop)
	add_child(_art_ctrl)

	var root_v := VBoxContainer.new()
	root_v.anchor_left = 0.0
	root_v.anchor_right = 1.0
	root_v.anchor_top = 0.0
	root_v.anchor_bottom = 1.0
	root_v.offset_left = 48
	root_v.offset_right = -48
	root_v.offset_top = _top_pad + 80.0
	root_v.offset_bottom = -(_bot_pad + 24.0)
	root_v.add_theme_constant_override("separation", 20)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_v)

	# Top Title Cartouche
	var title_box := PanelContainer.new()
	title_box.add_theme_stylebox_override("panel", FondoUI.plate_papyrus(4, 28, 22))
	root_v.add_child(title_box)

	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 6)
	title_box.add_child(tv)

	var t_lbl := Label.new()
	t_lbl.text = "F O N D O"
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.add_theme_font_size_override("font_size", 74)
	t_lbl.add_theme_color_override("font_color", FondoUI.COL_INK)
	tv.add_child(t_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = tr("TITLE_SUB")
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 24)
	sub_lbl.add_theme_color_override("font_color", FondoUI.COL_TERRACOTTA_DARK)
	tv.add_child(sub_lbl)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(sp)

	# Saved Progress Strip (only shown when returning player has progress)
	_progress_lbl = Label.new()
	_progress_lbl.visible = false
	_progress_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_progress_lbl.add_theme_font_size_override("font_size", 22)
	_progress_lbl.add_theme_color_override("font_color", FondoUI.COL_PAPYRUS)
	_progress_lbl.add_theme_stylebox_override("normal", FondoUI.plate_dark(4, 18, 10))
	root_v.add_child(_progress_lbl)

	# Primary CTA: GIOCA / CONTINUA
	_play_btn = Button.new()
	_play_btn.text = tr("TITLE_PLAY")
	_play_btn.custom_minimum_size = Vector2(0, 104)
	_play_btn.add_theme_font_size_override("font_size", 38)
	FondoUI.apply_gold_button(_play_btn, 4, 24, 16)
	_play_btn.pressed.connect(func():
		visible = false
		play_pressed.emit()
	)
	root_v.add_child(_play_btn)

	# Secondary row: STORIA + IMPOSTAZIONI
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	root_v.add_child(row)

	var lore_btn := Button.new()
	lore_btn.text = tr("TITLE_LORE")
	lore_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lore_btn.custom_minimum_size = Vector2(0, 84)
	lore_btn.add_theme_font_size_override("font_size", 28)
	FondoUI.apply_bronze_button(lore_btn, 4, 18, 12)
	lore_btn.pressed.connect(func(): lore_pressed.emit())
	row.add_child(lore_btn)

	var set_btn := Button.new()
	set_btn.text = tr("TITLE_SETTINGS")
	set_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_btn.custom_minimum_size = Vector2(0, 84)
	set_btn.add_theme_font_size_override("font_size", 28)
	FondoUI.apply_bronze_button(set_btn, 4, 18, 12)
	set_btn.pressed.connect(func(): settings_pressed.emit())
	row.add_child(set_btn)

	_ver_lbl = Label.new()
	_ver_lbl.text = version_str
	_ver_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ver_lbl.add_theme_font_size_override("font_size", 19)
	_ver_lbl.add_theme_color_override("font_color", Color("#CFC3B2", 0.85))
	root_v.add_child(_ver_lbl)


func refresh_from_state(state: FondoGameState) -> void:
	if state == null:
		return
	if state.sold > 0:
		_play_btn.text = tr("TITLE_CONTINUE")
		_progress_lbl.visible = true
		_progress_lbl.text = tr("TITLE_PROGRESS") % [
			state.current_sector + 1,
			state.total_sectors,
			state.found_relics.size(),
			FondoGameState.format_int(int(floor(state.coins)))
		]
	else:
		_play_btn.text = tr("TITLE_PLAY")
		_progress_lbl.visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_phase += delta
	if _art_ctrl != null:
		_art_ctrl.queue_redraw()


func _draw_backdrop() -> void:
	var sz := size
	_art_ctrl.draw_rect(Rect2(Vector2.ZERO, sz), Color("#14110E"), true)
	if _bg_tex != null:
		var tw := float(_bg_tex.get_width())
		var th := float(_bg_tex.get_height())
		var scale := maxf(sz.x / maxf(1.0, tw), sz.y / maxf(1.0, th)) * 1.06
		var dw := tw * scale
		var dh := th * scale
		var drift := Vector2(sin(_phase * 0.35) * 14.0, cos(_phase * 0.25) * 10.0)
		var pos := (sz - Vector2(dw, dh)) * 0.5 + drift
		_art_ctrl.draw_texture_rect(_bg_tex, Rect2(pos, Vector2(dw, dh)), false, Color(0.95, 0.90, 0.84, 1.0))

	# Editorial top & bottom dark framing bands
	_art_ctrl.draw_rect(Rect2(0.0, 0.0, sz.x, sz.y * 0.30), Color(0.06, 0.05, 0.04, 0.52), true)
	_art_ctrl.draw_rect(Rect2(0.0, sz.y * 0.58, sz.x, sz.y * 0.42), Color(0.06, 0.05, 0.04, 0.72), true)

	# Subtle rotating Solar Seal geometric watermark behind the center
	var cc := Vector2(sz.x * 0.5, sz.y * 0.47)
	var r := minf(sz.x, sz.y) * 0.19
	_art_ctrl.draw_arc(cc, r, 0.0, TAU, 48, Color("#F4ECE1", 0.24), 2.5, true)
	_art_ctrl.draw_arc(cc, r * 0.76, 0.0, TAU, 48, Color("#D99B26", 0.30), 2.0, true)
	FondoUI.draw_deity_emblem(_art_ctrl, cc, r * 0.48, 7, Color("#F4ECE1", 0.78), Color("#181411", 0.85))
