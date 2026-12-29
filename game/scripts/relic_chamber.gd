extends Control
class_name FondoRelicChamber

## Dedicated screen showing the 8 interlocking fragments of the Pyramid Solar Seal,
## which fragments are found/missing, their lore, and their unique permanent passive powers.

signal closed

var _state: FondoGameState
var _ui_font: Font
var _seal_ctrl: Control
var _list_vbox: VBoxContainer
var _progress_lbl: Label
var _highlight_id: String = ""


func setup(state: FondoGameState, top_pad: float, bot_pad: float) -> void:
	_state = state
	_ui_font = load("res://assets/fonts/Fredoka.ttf") as Font
	if _ui_font == null:
		_ui_font = ThemeDB.fallback_font

	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var bg := ColorRect.new()
	bg.color = Color("#140F0BF6")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_top = top_pad
	vbox.offset_bottom = -bot_pad
	vbox.offset_left = 26
	vbox.offset_right = -26
	vbox.add_theme_constant_override("separation", 14)
	add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)

	var tbox := VBoxContainer.new()
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tbox)

	var title := Label.new()
	title.text = tr("RELIC_CHAMBER_TITLE")
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color("#F9D896"))
	tbox.add_child(title)

	_progress_lbl = Label.new()
	_progress_lbl.add_theme_font_size_override("font_size", 22)
	_progress_lbl.add_theme_color_override("font_color", Color("#C9B8A4"))
	tbox.add_child(_progress_lbl)

	var close_btn := Button.new()
	close_btn.text = tr("RELIC_CLOSE")
	close_btn.custom_minimum_size = Vector2(140, 74)
	close_btn.add_theme_font_size_override("font_size", 26)
	close_btn.add_theme_stylebox_override("normal", _pill("#32271F", 26, "#6E563B", 1))
	close_btn.add_theme_stylebox_override("pressed", _pill("#47382C", 26, "#9A774F", 1))
	close_btn.add_theme_color_override("font_color", Color("#FFF6EB"))
	close_btn.pressed.connect(func():
		visible = false
		closed.emit()
	)
	hdr.add_child(close_btn)

	# Visual 8-piece Solar Seal Assembly Diagram
	var seal_panel := PanelContainer.new()
	seal_panel.custom_minimum_size = Vector2(0, 340)
	seal_panel.add_theme_stylebox_override("panel", _pill("#1D1510", 30, "#5C452E", 2))
	vbox.add_child(seal_panel)

	_seal_ctrl = Control.new()
	_seal_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_seal_ctrl.draw.connect(_draw_solar_seal)
	seal_panel.add_child(_seal_ctrl)

	# Scrollable list of all 8 Relic Fragments & their unique permanent powers
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(_list_vbox)


func _pill(hex: String, radius: int, border_hex: String = "", border_w: int = 0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(hex)
	st.set_corner_radius_all(radius)
	if border_w > 0 and not border_hex.is_empty():
		st.border_color = Color(border_hex)
		st.set_border_width_all(border_w)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 12
	st.content_margin_bottom = 12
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
	_progress_lbl.text = "%d / %d frammenti ricomposti" % [got, tot]
	if _seal_ctrl:
		_seal_ctrl.queue_redraw()

	for ch in _list_vbox.get_children():
		ch.queue_free()

	for i in range(_state.relic_defs.size()):
		var rd: Dictionary = _state.relic_defs[i]
		var rid := str(rd["id"])
		var owned := _state.has_relic(rid)
		var is_hl := (rid == _highlight_id)

		var card := PanelContainer.new()
		var bg_hex := "#352617" if is_hl else ("#261D15" if owned else "#1A1410")
		var brd_hex := "#FFE082" if is_hl else ("#C79658" if owned else "#382D25")
		card.add_theme_stylebox_override("panel", _pill(bg_hex, 24, brd_hex, 2 if (owned or is_hl) else 1))
		_list_vbox.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var r1 := HBoxContainer.new()
		cv.add_child(r1)

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text = ("%d. %s" % [i + 1, tr(str(rd["name_key"]))]) if owned else ("%d. ???" % (i + 1))
		name_lbl.add_theme_font_size_override("font_size", 26)
		name_lbl.add_theme_color_override("font_color", Color("#F9D896") if owned else Color("#7A6D62"))
		r1.add_child(name_lbl)

		var sec_lbl := Label.new()
		sec_lbl.text = "Settore %d" % (int(rd.get("sector", 0)) + 1)
		sec_lbl.add_theme_font_size_override("font_size", 20)
		sec_lbl.add_theme_color_override("font_color", Color("#B5A391"))
		r1.add_child(sec_lbl)

		var desc_lbl := Label.new()
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.text = tr(str(rd["lore_key"])) if owned else tr("RELIC_MISSING")
		desc_lbl.add_theme_font_size_override("font_size", 21)
		desc_lbl.add_theme_color_override("font_color", Color("#D2C2B0") if owned else Color("#6E6156"))
		cv.add_child(desc_lbl)

		if owned:
			var pow_lbl := Label.new()
			pow_lbl.text = "%s %s" % [tr("RELIC_POWER_PREFIX"), tr(str(rd["power_key"]))]
			pow_lbl.add_theme_font_size_override("font_size", 22)
			pow_lbl.add_theme_color_override("font_color", Color("#75ECD8"))
			cv.add_child(pow_lbl)


func _draw_solar_seal() -> void:
	if _state == null:
		return
	var c := _seal_ctrl.size * 0.5
	var r_outer := minf(_seal_ctrl.size.x, _seal_ctrl.size.y) * 0.41
	var r_inner := r_outer * 0.34
	var n := maxi(1, _state.relic_defs.size())

	# Soft radiant golden halo behind the Seal
	var frac := float(_state.found_relics.size()) / float(n)
	if frac > 0.0:
		_seal_ctrl.draw_circle(c, r_outer * 1.18, Color("#F5B85C", 0.08 + 0.16 * frac))

	# Draw 8 interlocking wedge fragments
	for i in range(n):
		var rd: Dictionary = _state.relic_defs[i]
		var owned := _state.has_relic(str(rd["id"]))
		var a0 := -PI * 0.5 + float(i) * TAU / float(n) + 0.05
		var a1 := -PI * 0.5 + float(i + 1) * TAU / float(n) - 0.05
		var pts := PackedVector2Array()
		for k in range(7):
			var a := lerpf(a0, a1, float(k) / 6.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r_outer)
		for k in range(6, -1, -1):
			var a := lerpf(a0, a1, float(k) / 6.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r_inner)
		var fill := Color("#E8AD4E") if owned else Color("#281F19")
		var rim := Color("#FFF0B8") if owned else Color("#4C3D31")
		_seal_ctrl.draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		_seal_ctrl.draw_polyline(pts, rim, 3.0 if owned else 2.0, true)

		# Glowing quartz crystal inlay on found pieces
		if owned:
			var amid := (a0 + a1) * 0.5
			var cp := c + Vector2(cos(amid), sin(amid)) * ((r_inner + r_outer) * 0.52)
			_seal_ctrl.draw_circle(cp, 8.0, Color("#FFF8DC"))

	# Center medallion
	_seal_ctrl.draw_circle(c, r_inner * 0.88, Color("#3B2A1A") if frac < 1.0 else Color("#F9D276"))
	_seal_ctrl.draw_arc(c, r_inner * 0.88, 0.0, TAU, 24, Color("#F5C16C"), 3.5, true)
	var txt := "%d/%d" % [_state.found_relics.size(), n]
	var tsz := _ui_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 30)
	_seal_ctrl.draw_string(_ui_font, c + Vector2(-tsz.x * 0.5, 10.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#FFF6EB") if frac < 1.0 else Color("#261505"))
