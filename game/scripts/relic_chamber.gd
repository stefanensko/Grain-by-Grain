extends Control
class_name FondoRelicChamber

## Dedicated full-screen Relics & Solar Seal page:
## - Mounted on its own dedicated CanvasLayer with explicit set_anchors_and_offsets_preset(PRESET_FULL_RECT).
## - VBoxContainer layout: Top Header -> 8-wedge Solar Seal Assembly Diagram -> Full-width ScrollContainer
##   of Found Relics (with permanent powers) and Hidden Relics (shrouded mystery cards).

signal closed

var _state: FondoGameState
var _ui_font: Font
var _seal_ctrl: Control
var _list_vbox: VBoxContainer
var _progress_lbl: Label
var _highlight_id: String = ""


static func _fill_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH


func setup(state: FondoGameState, top_pad: float, bot_pad: float) -> void:
	_state = state
	_ui_font = load("res://assets/fonts/Fredoka.ttf") as Font
	if _ui_font == null:
		_ui_font = ThemeDB.fallback_font

	_fill_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	# 100% Opaque Full-Screen obsidian-espresso backdrop
	var bg := ColorRect.new()
	bg.color = Color("#120D0A")
	_fill_rect(bg)
	add_child(bg)

	var page_vbox := VBoxContainer.new()
	_fill_rect(page_vbox)
	page_vbox.add_theme_constant_override("separation", 0)
	add_child(page_vbox)

	# 1. Top Header Bar with warm bottom hairline divider
	var hdr_bg := PanelContainer.new()
	hdr_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hst := StyleBoxFlat.new()
	hst.bg_color = Color("#16100C")
	hst.border_color = Color("#342820")
	hst.border_width_bottom = 2
	hst.content_margin_left = 30
	hst.content_margin_right = 30
	hst.content_margin_top = int(top_pad + 10.0)
	hst.content_margin_bottom = 20
	hdr_bg.add_theme_stylebox_override("panel", hst)
	page_vbox.add_child(hdr_bg)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 14)
	hdr_bg.add_child(hdr)

	var tbox := VBoxContainer.new()
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tbox.add_theme_constant_override("separation", 2)
	hdr.add_child(tbox)

	var title := Label.new()
	title.text = tr("RELIC_CHAMBER_TITLE")
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("#FFF6EB"))
	tbox.add_child(title)

	_progress_lbl = Label.new()
	_progress_lbl.add_theme_font_size_override("font_size", 22)
	_progress_lbl.add_theme_color_override("font_color", Color("#F5C16C"))
	tbox.add_child(_progress_lbl)

	var close_btn := Button.new()
	close_btn.text = tr("RELIC_CLOSE")
	close_btn.custom_minimum_size = Vector2(148, 74)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.add_theme_font_size_override("font_size", 26)
	close_btn.add_theme_stylebox_override("normal", _pill("#352C25", 37, "#5E5044", 1))
	close_btn.add_theme_stylebox_override("pressed", _pill("#4B3F35", 37, "#85715F", 1))
	close_btn.add_theme_color_override("font_color", Color("#FFF6EB"))
	close_btn.pressed.connect(func():
		visible = false
		closed.emit()
	)
	hdr.add_child(close_btn)

	# 2. Padded Full-Screen Body below Header
	var body_margin := MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 26)
	body_margin.add_theme_constant_override("margin_right", 26)
	body_margin.add_theme_constant_override("margin_top", 20)
	body_margin.add_theme_constant_override("margin_bottom", int(bot_pad + 14.0))
	page_vbox.add_child(body_margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 18)
	body_margin.add_child(vbox)

	# Visual 8-piece Solar Seal Assembly Diagram
	var seal_panel := PanelContainer.new()
	seal_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seal_panel.custom_minimum_size = Vector2(0, 320)
	seal_panel.add_theme_stylebox_override("panel", _pill("#1A130E", 32, "#4F3B28", 2, 14, 14, 14, 14))
	vbox.add_child(seal_panel)

	_seal_ctrl = Control.new()
	_seal_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seal_ctrl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_seal_ctrl.custom_minimum_size = Vector2(0, 290)
	_seal_ctrl.draw.connect(_draw_solar_seal)
	seal_panel.add_child(_seal_ctrl)

	# Full-screen scrollable gallery of Found Relics + Hidden Relics
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 14)
	scroll.add_child(_list_vbox)


func _pill(hex: String, radius: int, border_hex: String = "", border_w: int = 0, ml: int = 20, mr: int = 20, mt: int = 12, mb: int = 12) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(hex)
	st.set_corner_radius_all(radius)
	if border_w > 0 and not border_hex.is_empty():
		st.border_color = Color(border_hex)
		st.set_border_width_all(border_w)
	st.content_margin_left = ml
	st.content_margin_right = mr
	st.content_margin_top = mt
	st.content_margin_bottom = mb
	return st


func open_chamber(highlight_frag_id: String = "") -> void:
	_highlight_id = highlight_frag_id
	visible = true
	refresh()


func refresh() -> void:
	if _state == null:
		return
	var got := _state.found_relics.size()
	var tot := _state.relic_defs.size()
	_progress_lbl.text = tr("RELIC_PROGRESS") % [got, tot]
	if _seal_ctrl:
		_seal_ctrl.queue_redraw()

	for ch in _list_vbox.get_children():
		ch.queue_free()

	var found_list: Array = []
	var hidden_list: Array = []
	for i in range(_state.relic_defs.size()):
		var rd: Dictionary = _state.relic_defs[i]
		if _state.has_relic(str(rd["id"])):
			found_list.append({"idx": i, "def": rd})
		else:
			hidden_list.append({"idx": i, "def": rd})

	if found_list.size() > 0:
		_add_section_header(tr("RELIC_SEC_FOUND") % found_list.size(), Color("#F8C86E"))
		for entry in found_list:
			_add_relic_card(int(entry["idx"]), entry["def"] as Dictionary, true)

	if hidden_list.size() > 0:
		_add_section_header(tr("RELIC_SEC_HIDDEN") % hidden_list.size(), Color("#9C8B7B"))
		for entry in hidden_list:
			_add_relic_card(int(entry["idx"]), entry["def"] as Dictionary, false)


func _add_section_header(txt: String, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 23)
	lbl.add_theme_color_override("font_color", col)
	_list_vbox.add_child(lbl)


func _add_relic_card(idx: int, rd: Dictionary, owned: bool) -> void:
	var rid := str(rd["id"])
	var is_hl := owned and (rid == _highlight_id)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg_hex := "#362717" if is_hl else ("#231A13" if owned else "#17120E")
	var brd_hex := "#FFE28A" if is_hl else ("#D49B4E" if owned else "#30261F")
	card.add_theme_stylebox_override("panel", _pill(bg_hex, 28, brd_hex, 2 if (owned or is_hl) else 1, 20, 20, 16, 16))
	_list_vbox.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	card.add_child(row)

	var badge := Control.new()
	badge.custom_minimum_size = Vector2(84, 84)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var b_idx := idx
	var b_owned := owned
	badge.draw.connect(func(): _draw_relic_emblem(badge, b_idx, b_owned))
	row.add_child(badge)

	var cv := VBoxContainer.new()
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_theme_constant_override("separation", 6)
	row.add_child(cv)

	var name_lbl := Label.new()
	name_lbl.text = tr(str(rd["name_key"])) if owned else tr("RELIC_HIDDEN_NAME")
	name_lbl.add_theme_font_size_override("font_size", 28)
	name_lbl.add_theme_color_override("font_color", Color("#FCE0A2") if owned else Color("#7E7165"))
	cv.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.text = tr(str(rd["lore_key"])) if owned else tr("RELIC_HIDDEN_DESC")
	desc_lbl.add_theme_font_size_override("font_size", 21)
	desc_lbl.add_theme_color_override("font_color", Color("#D2C2B0") if owned else Color("#63574D"))
	cv.add_child(desc_lbl)

	var pow_row := HBoxContainer.new()
	cv.add_child(pow_row)
	var pow_pill := PanelContainer.new()
	if owned:
		pow_pill.add_theme_stylebox_override("panel", _pill("#17332F", 16, "#5EEAD4", 1, 14, 14, 6, 6))
	else:
		pow_pill.add_theme_stylebox_override("panel", _pill("#201914", 16, "#3C3128", 1, 14, 14, 6, 6))
	pow_row.add_child(pow_pill)

	var pow_lbl := Label.new()
	pow_lbl.text = ("%s %s" % [tr("RELIC_POWER_PREFIX"), tr(str(rd["power_key"]))]) if owned else tr("RELIC_HIDDEN_POWER")
	pow_lbl.add_theme_font_size_override("font_size", 21)
	pow_lbl.add_theme_color_override("font_color", Color("#7CF2DF") if owned else Color("#786B5F"))
	pow_pill.add_child(pow_lbl)


func _draw_relic_emblem(ctrl: Control, idx: int, owned: bool) -> void:
	var c := ctrl.size * 0.5
	var r := 36.0
	if owned:
		ctrl.draw_circle(c, r + 4.0, Color("#F5B85C", 0.16))
		ctrl.draw_circle(c, r, Color("#3B2A18"))
		ctrl.draw_arc(c, r, 0.0, TAU, 24, Color("#F6C36E"), 3.0, true)
		var pts := PackedVector2Array()
		var sides := 3 + (idx % 4)
		for k in range(sides):
			var a := -PI * 0.5 + float(k) * TAU / float(sides)
			pts.append(c + Vector2(cos(a), sin(a)) * 18.0)
		ctrl.draw_colored_polygon(pts, Color("#F8CA72"))
		ctrl.draw_circle(c, 5.5, Color("#FFF7DC"))
	else:
		ctrl.draw_circle(c, r, Color("#1F1813"))
		ctrl.draw_arc(c, r, 0.0, TAU, 24, Color("#3E3229"), 2.2, true)
		var qsz := _ui_font.get_string_size("?", HORIZONTAL_ALIGNMENT_CENTER, -1, 34)
		ctrl.draw_string(_ui_font, c + Vector2(-qsz.x * 0.5, 12.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color("#6D6055"))


func _draw_solar_seal() -> void:
	if _state == null:
		return
	var c := _seal_ctrl.size * 0.5
	var r_outer := minf(_seal_ctrl.size.x, _seal_ctrl.size.y) * 0.43
	var r_inner := r_outer * 0.35
	var n := maxi(1, _state.relic_defs.size())

	var frac := float(_state.found_relics.size()) / float(n)
	_seal_ctrl.draw_circle(c, r_outer * 1.24, Color("#F5B85C", 0.06 + 0.16 * frac))
	_seal_ctrl.draw_circle(c, r_outer * 1.06, Color("#241B14"))
	_seal_ctrl.draw_arc(c, r_outer * 1.06, 0.0, TAU, 36, Color("#5A4531"), 2.5, true)

	for i in range(n):
		var rd: Dictionary = _state.relic_defs[i]
		var owned := _state.has_relic(str(rd["id"]))
		var a0 := -PI * 0.5 + float(i) * TAU / float(n) + 0.055
		var a1 := -PI * 0.5 + float(i + 1) * TAU / float(n) - 0.055
		var pts := PackedVector2Array()
		for k in range(7):
			var a := lerpf(a0, a1, float(k) / 6.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r_outer)
		for k in range(6, -1, -1):
			var a := lerpf(a0, a1, float(k) / 6.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r_inner)
		var fill := Color("#E9AE4F") if owned else Color("#1D1611")
		var rim := Color("#FFF2BE") if owned else Color("#3E3228")
		_seal_ctrl.draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		_seal_ctrl.draw_polyline(pts, rim, 3.0 if owned else 2.0, true)

		var amid := (a0 + a1) * 0.5
		var cp := c + Vector2(cos(amid), sin(amid)) * ((r_inner + r_outer) * 0.52)
		if owned:
			_seal_ctrl.draw_circle(cp, 7.5, Color("#FFF8DC"))
		else:
			var qsz := _ui_font.get_string_size("?", HORIZONTAL_ALIGNMENT_CENTER, -1, 18)
			_seal_ctrl.draw_string(_ui_font, cp + Vector2(-qsz.x * 0.5, 6.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#5A4D42"))

	_seal_ctrl.draw_circle(c, r_inner * 0.88, Color("#342416") if frac < 1.0 else Color("#F9D276"))
	_seal_ctrl.draw_arc(c, r_inner * 0.88, 0.0, TAU, 24, Color("#F5C16C"), 3.5, true)
	var txt := "%d/%d" % [_state.found_relics.size(), n]
	var tsz := _ui_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 30)
	_seal_ctrl.draw_string(_ui_font, c + Vector2(-tsz.x * 0.5, 10.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#FFF6EB") if frac < 1.0 else Color("#261505"))
