extends Control
class_name FondoRelicChamber

## Dedicated full-screen Relics Chamber ("Il Sigillo della Piramide"):
## - Giant sculpted Grand Final Relic (8-piece Golden Solar Seal) as the centerpiece of the screen.
## - 8 large interactive sculpted squares ("quadratini") orbiting the Grand Relic, each wired by a
##   conduit beam to its exact matching wedge on the Seal.
## - Tapping any square (or directly tapping a wedge) displays its full explanation, lore, and
##   unique permanent passive power in the sculpted stone inspector card below.

signal closed

const ROMAN := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII"]

var _state: FondoGameState
var _ui_font: Font
var _stage_ctrl: Control
var _progress_lbl: Label
var _sel_badge_lbl: Label
var _sel_name_lbl: Label
var _sel_desc_lbl: Label
var _sel_pow_panel: PanelContainer
var _sel_pow_lbl: Label
var _selected_idx: int = 0
var _pulse_t: float = 0.0
var _tile_rects: Array[Rect2] = []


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

	var bg := ColorRect.new()
	bg.color = Color("#110C08")
	_fill_rect(bg)
	add_child(bg)

	var page_vbox := VBoxContainer.new()
	_fill_rect(page_vbox)
	page_vbox.add_theme_constant_override("separation", 0)
	add_child(page_vbox)

	# 1. Architectural Carved Stone Header
	var hdr_bg := PanelContainer.new()
	hdr_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hst := StyleBoxFlat.new()
	hst.bg_color = Color("#1A130D")
	hst.border_color = Color("#5A422C")
	hst.border_width_bottom = 3
	hst.content_margin_left = 28
	hst.content_margin_right = 28
	hst.content_margin_top = int(top_pad + 10.0)
	hst.content_margin_bottom = 18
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
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color("#FAF0E1"))
	tbox.add_child(title)

	_progress_lbl = Label.new()
	_progress_lbl.add_theme_font_size_override("font_size", 22)
	_progress_lbl.add_theme_color_override("font_color", Color("#F5C16C"))
	tbox.add_child(_progress_lbl)

	var close_btn := Button.new()
	close_btn.text = tr("RELIC_CLOSE")
	close_btn.custom_minimum_size = Vector2(152, 74)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.add_theme_font_size_override("font_size", 26)
	FondoUI.apply_bronze_button(close_btn, 16, 20, 10)
	close_btn.pressed.connect(func():
		visible = false
		closed.emit()
	)
	hdr.add_child(close_btn)

	# 2. Monumental Centerpiece Interactive Stage (Giant Final Relic + 8 Clickable Squares)
	_stage_ctrl = Control.new()
	_stage_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_ctrl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage_ctrl.clip_contents = true
	_stage_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage_ctrl.draw.connect(_draw_chamber_stage)
	_stage_ctrl.gui_input.connect(_on_stage_input)
	page_vbox.add_child(_stage_ctrl)

	# 3. Bottom Sculpted Stone Inspector Card (explains the tapped square/fragment!)
	var bot_wrap := MarginContainer.new()
	bot_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_wrap.add_theme_constant_override("margin_left", 24)
	bot_wrap.add_theme_constant_override("margin_right", 24)
	bot_wrap.add_theme_constant_override("margin_top", 6)
	bot_wrap.add_theme_constant_override("margin_bottom", int(bot_pad + 16.0))
	page_vbox.add_child(bot_wrap)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", FondoUI.plate_dark(20, 26, 22))
	bot_wrap.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 12)
	card.add_child(cv)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	cv.add_child(top_row)

	_sel_name_lbl = Label.new()
	_sel_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_name_lbl.add_theme_font_size_override("font_size", 34)
	_sel_name_lbl.add_theme_color_override("font_color", Color("#FCE0A2"))
	top_row.add_child(_sel_name_lbl)

	var status_pill := PanelContainer.new()
	status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_pill.add_theme_stylebox_override("panel", FondoUI.plate_inset(10, 16, 6))
	top_row.add_child(status_pill)

	_sel_badge_lbl = Label.new()
	_sel_badge_lbl.add_theme_font_size_override("font_size", 21)
	_sel_badge_lbl.add_theme_color_override("font_color", Color("#F5C16C"))
	status_pill.add_child(_sel_badge_lbl)

	_sel_desc_lbl = Label.new()
	_sel_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_desc_lbl.custom_minimum_size = Vector2(0, 74)
	_sel_desc_lbl.add_theme_font_size_override("font_size", 24)
	_sel_desc_lbl.add_theme_color_override("font_color", Color("#D8C7B4"))
	cv.add_child(_sel_desc_lbl)

	var pow_row := HBoxContainer.new()
	cv.add_child(pow_row)

	_sel_pow_panel = PanelContainer.new()
	_sel_pow_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pow_row.add_child(_sel_pow_panel)

	_sel_pow_lbl = Label.new()
	_sel_pow_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sel_pow_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sel_pow_lbl.add_theme_font_size_override("font_size", 24)
	_sel_pow_panel.add_child(_sel_pow_lbl)


func open_chamber(highlight_frag_id: String = "") -> void:
	visible = true
	if not highlight_frag_id.is_empty():
		for i in range(_state.relic_defs.size()):
			if str(_state.relic_defs[i]["id"]) == highlight_frag_id:
				_selected_idx = i
				break
	else:
		# Default to first found relic if any, else slot 0
		_selected_idx = 0
		for i in range(_state.relic_defs.size()):
			if _state.has_relic(str(_state.relic_defs[i]["id"])):
				_selected_idx = i
				break
	refresh()


func _process(delta: float) -> void:
	if visible:
		_pulse_t += delta * 2.8
		if _stage_ctrl != null:
			_stage_ctrl.queue_redraw()


func refresh() -> void:
	if _state == null:
		return
	var got := _state.found_relics.size()
	var tot := _state.relic_defs.size()
	_progress_lbl.text = tr("RELIC_PROGRESS") % [got, tot]
	_refresh_inspector()
	if _stage_ctrl != null:
		_stage_ctrl.queue_redraw()


func _refresh_inspector() -> void:
	if _state == null or _state.relic_defs.is_empty():
		return
	var idx := clampi(_selected_idx, 0, _state.relic_defs.size() - 1)
	var rd: Dictionary = _state.relic_defs[idx]
	var rid := str(rd["id"])
	var owned := _state.has_relic(rid)
	var rom: String = str(ROMAN[idx]) if idx < ROMAN.size() else str(idx + 1)

	if owned:
		_sel_name_lbl.text = "%s · %s" % [rom, tr(str(rd["name_key"]))]
		_sel_name_lbl.add_theme_color_override("font_color", Color("#FFE08E"))
		_sel_badge_lbl.text = tr("TREE_UNLOCKED")
		_sel_badge_lbl.add_theme_color_override("font_color", Color("#7CF2DF"))
		_sel_desc_lbl.text = tr(str(rd["lore_key"]))
		_sel_desc_lbl.add_theme_color_override("font_color", Color("#E6D7C3"))
		var pst := StyleBoxFlat.new()
		pst.bg_color = Color("#133630")
		pst.border_color = Color("#4EDBC6")
		pst.set_border_width_all(2)
		pst.set_corner_radius_all(12)
		pst.content_margin_left = 18
		pst.content_margin_right = 18
		pst.content_margin_top = 12
		pst.content_margin_bottom = 12
		_sel_pow_panel.add_theme_stylebox_override("panel", pst)
		_sel_pow_lbl.text = "%s %s" % [tr("RELIC_POWER_PREFIX"), tr(str(rd["power_key"]))]
		_sel_pow_lbl.add_theme_color_override("font_color", Color("#8CF7E6"))
	else:
		_sel_name_lbl.text = "%s · %s" % [rom, tr("RELIC_HIDDEN_NAME")]
		_sel_name_lbl.add_theme_color_override("font_color", Color("#B6A593"))
		var sec_num := int(rd.get("sector", 0)) + 1
		_sel_badge_lbl.text = "Settore %d/5" % sec_num
		_sel_badge_lbl.add_theme_color_override("font_color", Color("#C99658"))
		_sel_desc_lbl.text = tr("RELIC_LOC_HINT") % sec_num
		_sel_desc_lbl.add_theme_color_override("font_color", Color("#9E8D7C"))
		_sel_pow_panel.add_theme_stylebox_override("panel", FondoUI.plate_inset(12, 18, 12))
		_sel_pow_lbl.text = tr("RELIC_HIDDEN_POWER")
		_sel_pow_lbl.add_theme_color_override("font_color", Color("#857567"))


func _compute_layout(sz: Vector2) -> Dictionary:
	var c := Vector2(sz.x * 0.5, sz.y * 0.50)
	var seal_r := minf(sz.x * 0.245, sz.y * 0.215)
	var rx := minf(sz.x * 0.395, seal_r + 178.0)
	var ry := minf(sz.y * 0.380, seal_r + 225.0)
	var tile_sz := clampf(minf(sz.x * 0.118, sz.y * 0.088), 96.0, 128.0)
	return {"center": c, "seal_r": seal_r, "rx": rx, "ry": ry, "tile_sz": tile_sz}


func _on_stage_input(event: InputEvent) -> void:
	var pressed := false
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch and event.pressed:
		pressed = true
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true
		pos = event.position
	if not pressed:
		return

	# 1. Check direct hit on any of the 8 interactive squares ("quadratini")
	for i in range(_tile_rects.size()):
		if _tile_rects[i].grow(14.0).has_point(pos):
			_selected_idx = i
			refresh()
			FondoHaptics.tap_scoop()
			_stage_ctrl.accept_event()
			return

	# 2. Also allow tapping directly on any of the 8 wedges of the Grand Central Relic!
	var lay := _compute_layout(_stage_ctrl.size)
	var c: Vector2 = lay["center"]
	var seal_r: float = lay["seal_r"]
	var dv := pos - c
	if dv.length() >= seal_r * 0.24 and dv.length() <= seal_r * 1.12:
		var ang := fmod(atan2(dv.y, dv.x) + PI * 0.5 + TAU, TAU)
		_selected_idx = clampi(int(floor(ang / (TAU / 8.0))), 0, 7)
		refresh()
		FondoHaptics.tap_scoop()
		_stage_ctrl.accept_event()


func _draw_chamber_stage() -> void:
	if _state == null:
		return
	var sz := _stage_ctrl.size
	var lay := _compute_layout(sz)
	var c: Vector2 = lay["center"]
	var seal_r: float = lay["seal_r"]
	var rx: float = lay["rx"]
	var ry: float = lay["ry"]
	var tile_sz: float = lay["tile_sz"]
	var got := _state.found_relics.size()
	var tot := maxi(1, _state.relic_defs.size())
	var pulse := 0.5 + 0.5 * sin(_pulse_t)

	# 1. Temple Altar Atmospheric Glow & Subtle Engraved Sunburst Rays
	var glow_boost := 1.0 + (0.6 if got >= tot else 0.0)
	for gpair in [[seal_r * 2.15, 0.04], [seal_r * 1.55, 0.07], [seal_r * 1.15, 0.12]]:
		_stage_ctrl.draw_circle(c, float(gpair[0]), Color("#D98E34", float(gpair[1]) * glow_boost))
	for k in range(16):
		var a := float(k) * TAU / 16.0 + _pulse_t * 0.03
		_stage_ctrl.draw_line(c + Vector2(cos(a), sin(a)) * (seal_r * 1.05), c + Vector2(cos(a), sin(a)) * (seal_r * 1.95), Color("#B87E3C", 0.06), 3.0, true)

	# Top subtle instruction text
	var hint_txt := tr("RELIC_ALL_FOUND") if got >= tot else tr("RELIC_TAP_HINT")
	var hsz := _ui_font.get_string_size(hint_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 21)
	_stage_ctrl.draw_string(_ui_font, Vector2((sz.x - hsz.x) * 0.5, 42.0), hint_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color("#C4AE94"))

	# 2. Compute the 8 Square ("Quadratino") positions around the Grand Relic & draw connecting conduit beams
	_tile_rects.clear()
	for i in range(tot):
		var mid_a := -PI * 0.5 + (float(i) + 0.5) * (TAU / float(tot))
		var t_center := c + Vector2(cos(mid_a) * rx, sin(mid_a) * ry)
		var trect := Rect2(t_center - Vector2(tile_sz * 0.5, tile_sz * 0.5), Vector2(tile_sz, tile_sz))
		_tile_rects.append(trect)

		var owned := _state.has_relic(str(_state.relic_defs[i]["id"]))
		var is_sel := (i == _selected_idx)
		var rim_p := c + Vector2(cos(mid_a), sin(mid_a)) * (seal_r * 1.04)

		if is_sel:
			_stage_ctrl.draw_line(rim_p, t_center, Color("#FFE28A", 0.28), 12.0, true)
			_stage_ctrl.draw_line(rim_p, t_center, Color("#FFE28A", 0.96), 4.0, true)
		elif owned:
			_stage_ctrl.draw_line(rim_p, t_center, Color("#D99B42", 0.55), 3.2, true)
		else:
			_stage_ctrl.draw_line(rim_p, t_center, Color("#3E3127", 0.72), 2.2, true)

	# 3. Monumental Sculpted Grand Final Relic (Solar Seal of the Pyramid)
	# Heavy carved sandstone-bronze outer altar ring
	_stage_ctrl.draw_circle(c, seal_r + 22.0, Color("#1A130D"))
	_stage_ctrl.draw_arc(c, seal_r + 22.0, 0.0, TAU, 64, Color("#6E5034"), 4.5, true)
	_stage_ctrl.draw_circle(c, seal_r + 10.0, Color("#291E15"))
	_stage_ctrl.draw_arc(c, seal_r + 10.0, 0.0, TAU, 64, Color("#C99658", 0.72), 3.0, true)
	# 16 engraved bronze rivets around the outer bezel
	for k in range(16):
		var a := float(k) * TAU / 16.0
		_stage_ctrl.draw_circle(c + Vector2(cos(a), sin(a)) * (seal_r + 16.0), 4.2, Color("#D9A55C"))

	# 8 Giant Interlocking Wedges
	var inner_r := seal_r * 0.34
	for i in range(tot):
		var owned := _state.has_relic(str(_state.relic_defs[i]["id"]))
		var is_sel := (i == _selected_idx)
		var a0 := -PI * 0.5 + float(i) * (TAU / float(tot)) + 0.045
		var a1 := -PI * 0.5 + float(i + 1) * (TAU / float(tot)) - 0.045
		var mid_a := (a0 + a1) * 0.5
		var pop := Vector2(cos(mid_a), sin(mid_a)) * (10.0 if is_sel else 0.0)
		var wc := c + pop

		var pts := PackedVector2Array()
		var steps := 12
		for s in range(steps + 1):
			var a := lerpf(a0, a1, float(s) / float(steps))
			pts.append(wc + Vector2(cos(a), sin(a)) * seal_r)
		for s in range(steps, -1, -1):
			var a := lerpf(a0, a1, float(s) / float(steps))
			pts.append(wc + Vector2(cos(a), sin(a)) * inner_r)

		var w_col := Color("#231A13")
		if owned:
			w_col = Color("#F5B84B") if is_sel else Color("#D9963A")
		elif is_sel:
			w_col = Color("#34271C")
		_stage_ctrl.draw_colored_polygon(pts, w_col)

		# Inner engraved golden arc on owned wedges
		if owned:
			var hi_pts := PackedVector2Array()
			for s in range(steps + 1):
				var a := lerpf(a0 + 0.03, a1 - 0.03, float(s) / float(steps))
				hi_pts.append(wc + Vector2(cos(a), sin(a)) * (seal_r * 0.86))
			_stage_ctrl.draw_polyline(hi_pts, Color("#FFF0B8", 0.85), 3.0, true)

		var outline_pts := PackedVector2Array(pts)
		outline_pts.append(pts[0])
		var brd_col := Color("#FFF4C2") if is_sel else (Color("#FFE094") if owned else Color("#4A3A2D"))
		_stage_ctrl.draw_polyline(outline_pts, brd_col, 3.6 if is_sel else 2.2, true)

		# Emblem inside each wedge
		var ep := wc + Vector2(cos(mid_a), sin(mid_a)) * (seal_r * 0.65)
		if owned:
			_draw_fragment_glyph(_stage_ctrl, ep, 22.0, i, Color("#3B2108"))
		else:
			var qsz := _ui_font.get_string_size("?", HORIZONTAL_ALIGNMENT_CENTER, -1, 28)
			_stage_ctrl.draw_string(_ui_font, ep + Vector2(-qsz.x * 0.5, 10.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#6D5C4E"))

	# Center Sun Core Medallion (X / 8)
	_stage_ctrl.draw_circle(c, inner_r + 4.0, Color("#18110B"))
	_stage_ctrl.draw_arc(c, inner_r + 4.0, 0.0, TAU, 36, Color("#F5C16C" if got > 0 else "#6E5842"), 4.0, true)
	_stage_ctrl.draw_arc(c, inner_r - 8.0, 0.0, TAU, 32, Color("#FFE49E", 0.35 + 0.25 * pulse), 2.0, true)
	var cnt_txt := "%d / %d" % [got, tot]
	var csz := _ui_font.get_string_size(cnt_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 40)
	_stage_ctrl.draw_string(_ui_font, c + Vector2(-csz.x * 0.5, 13.0), cnt_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color("#FFF4D2"))

	# 4. Draw the 8 Sculpted Clickable Squares ("Quadratini") around the Grand Relic!
	for i in range(_tile_rects.size()):
		var trect: Rect2 = _tile_rects[i]
		var tc := trect.get_center()
		var owned := _state.has_relic(str(_state.relic_defs[i]["id"]))
		var is_sel := (i == _selected_idx)

		if is_sel:
			var halo := StyleBoxFlat.new()
			halo.bg_color = Color("#FFE082", 0.16 + 0.08 * pulse)
			halo.set_corner_radius_all(20)
			_stage_ctrl.draw_style_box(halo, trect.grow(10.0))

		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(16)
		st.border_width_top = 2
		st.border_width_left = 2
		st.border_width_right = 2
		st.border_width_bottom = 6
		if owned:
			st.bg_color = Color("#4D3418") if is_sel else Color("#352414")
			st.border_color = Color("#FFF0B8") if is_sel else Color("#D99B42")
		else:
			st.bg_color = Color("#282019") if is_sel else Color("#1A1410")
			st.border_color = Color("#F5C16C") if is_sel else Color("#4A3B2F")
		st.shadow_color = Color(0, 0, 0, 0.55)
		st.shadow_size = 8
		st.shadow_offset = Vector2(0, 4)
		_stage_ctrl.draw_style_box(st, trect)

		# Roman numeral corner label
		var rom: String = str(ROMAN[i]) if i < ROMAN.size() else str(i + 1)
		_stage_ctrl.draw_string(_ui_font, trect.position + Vector2(10.0, 24.0), rom, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#FFE08E") if owned else Color("#807062"))

		if owned:
			_draw_fragment_glyph(_stage_ctrl, tc + Vector2(0.0, 6.0), tile_sz * 0.27, i, Color("#FFE59E"))
		else:
			var qsz := _ui_font.get_string_size("?", HORIZONTAL_ALIGNMENT_CENTER, -1, 38)
			_stage_ctrl.draw_string(_ui_font, tc + Vector2(-qsz.x * 0.5, 18.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color("#7A695A") if not is_sel else Color("#E5C088"))


func _draw_fragment_glyph(ctrl: Control, c: Vector2, r: float, idx: int, col: Color) -> void:
	var sides := 3 + (idx % 6)
	var pts := PackedVector2Array()
	for k in range(sides):
		var a := -PI * 0.5 + float(k) * TAU / float(sides)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	ctrl.draw_colored_polygon(pts, col)
	ctrl.draw_circle(c, r * 0.30, Color("#241508"))
