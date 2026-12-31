extends Control
class_name FondoTreeOverlay

## Dedicated full-screen Upgrade Tree page (1:1 Nano Banana mockup):
## - Mounted on its own dedicated CanvasLayer with explicit full-rect anchors & zeroed offsets.
## - Clean VBoxContainer layout: Top Header (with gold coin emblem + hairline divider) ->
##   Clipped Interactive Radial Skill-Tree Map -> Bottom Material 3 Expressive Detail Card.
## - Guaranteed zero off-screen elements and zero overlap with gameplay HUD.

signal closed
signal purchased(node_id: String)

var _state: FondoGameState
var _theme_cfg: Dictionary = {}
var _selected_id: String = "grani_1"
var _ui_font: Font

var _canvas_ctrl: Control
var _tut_banner: PanelContainer
var _tut_label: Label
var _pulse_t: float = 0.0
var _pan: Vector2 = Vector2.ZERO
var _zoom: float = 0.90
var _touches: Dictionary = {}
var _drag_moved: bool = false
var _drag_start_pos: Vector2 = Vector2.ZERO
var _last_drag_pos: Vector2 = Vector2.ZERO
var _pinch_prev_dist: float = 0.0
var _pinch_prev_mid: Vector2 = Vector2.ZERO

var _coins_label: Label
var _info_name: Label
var _info_lv: Label
var _info_desc: Label
var _info_diff: Label
var _buy_btn: Button

const CELL_X := 162.0
const CELL_Y := 150.0
const NODE_HALF := 49.0
const TAP_SLOP_PX := 34.0


static func _fill_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH


func setup(state: FondoGameState, theme_cfg: Dictionary, top_pad: float, bot_pad: float) -> void:
	_state = state
	_theme_cfg = theme_cfg
	_ui_font = load("res://assets/fonts/Fredoka.ttf") as Font
	if _ui_font == null:
		_ui_font = ThemeDB.fallback_font

	_fill_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	# 100% Opaque warm-espresso backdrop (dedicated fullscreen page)
	var bg := ColorRect.new()
	bg.color = Color("#120D0A")
	_fill_rect(bg)
	add_child(bg)

	# Master vertical page layout: Header -> Clipped Tree Map -> Bottom Info Card
	var page_vbox := VBoxContainer.new()
	_fill_rect(page_vbox)
	page_vbox.add_theme_constant_override("separation", 0)
	add_child(page_vbox)

	# 1. Top Header Bar with warm bottom hairline divider (1:1 Nano Banana mockup)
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

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_box.add_theme_constant_override("separation", 2)
	hdr.add_child(title_box)

	var title := Label.new()
	title.text = tr("TREE_TITLE")
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color("#FFF6EB"))
	title_box.add_child(title)

	var sub := Label.new()
	sub.text = tr("TREE_SUBTITLE")
	sub.add_theme_font_size_override("font_size", 21)
	sub.add_theme_color_override("font_color", Color("#9E8D7D"))
	title_box.add_child(sub)

	# Gold Coin Emblem Pill matching mockup
	var coin_pill := PanelContainer.new()
	coin_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_pill.add_theme_stylebox_override("panel", _pill("#2B2014", 36, "#8E6937", 2, 16, 20, 12, 12))
	hdr.add_child(coin_pill)

	var coin_row := HBoxContainer.new()
	coin_row.add_theme_constant_override("separation", 10)
	coin_pill.add_child(coin_row)

	var coin_ico := Control.new()
	coin_ico.custom_minimum_size = Vector2(36, 36)
	coin_ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_ico.draw.connect(func():
		var cc := coin_ico.size * 0.5
		coin_ico.draw_circle(cc, 16.0, Color("#F6B64E"))
		coin_ico.draw_arc(cc, 16.0, 0.0, TAU, 20, Color("#FFE5A0"), 2.0, true)
		coin_ico.draw_arc(cc, 11.5, 0.0, TAU, 16, Color("#C68324"), 1.6, true)
		var gsz := _ui_font.get_string_size("€", HORIZONTAL_ALIGNMENT_CENTER, -1, 19)
		coin_ico.draw_string(_ui_font, cc + Vector2(-gsz.x * 0.5, 6.5), "€", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#3A2105"))
	)
	coin_row.add_child(coin_ico)

	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 28)
	_coins_label.add_theme_color_override("font_color", Color("#F8C86E"))
	coin_row.add_child(_coins_label)

	var close_btn := Button.new()
	close_btn.text = tr("TREE_CLOSE")
	close_btn.custom_minimum_size = Vector2(152, 74)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.add_theme_font_size_override("font_size", 26)
	FondoUI.apply_bronze_button(close_btn, 16, 20, 10)
	close_btn.pressed.connect(func():
		reset_input_state()
		visible = false
		closed.emit()
	)
	hdr.add_child(close_btn)

	# Optional Tutorial Step 3 Banner (visible only when tutorial_step == 2)
	var tut_margin := MarginContainer.new()
	tut_margin.add_theme_constant_override("margin_left", 26)
	tut_margin.add_theme_constant_override("margin_right", 26)
	tut_margin.add_theme_constant_override("margin_top", 10)
	tut_margin.add_theme_constant_override("margin_bottom", 0)
	page_vbox.add_child(tut_margin)

	_tut_banner = PanelContainer.new()
	_tut_banner.visible = false
	_tut_banner.add_theme_stylebox_override("panel", _pill("#3A2B14", 14, "#FFD56B", 2, 22, 22, 12, 12))
	tut_margin.add_child(_tut_banner)

	_tut_label = Label.new()
	_tut_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tut_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tut_label.add_theme_font_size_override("font_size", 24)
	_tut_label.add_theme_color_override("font_color", Color("#FFE8A6"))
	_tut_banner.add_child(_tut_label)

	# 2. Clipped Interactive Skill-Tree Canvas (occupies the entire center of the page)
	_canvas_ctrl = Control.new()
	_canvas_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_ctrl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_ctrl.clip_contents = true
	_canvas_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas_ctrl.draw.connect(_draw_tree)
	_canvas_ctrl.gui_input.connect(_on_canvas_input)
	page_vbox.add_child(_canvas_ctrl)

	# 3. Bottom Sculpted Stone Detail Card cleanly padded above Android gesture bar
	var bot_wrap := MarginContainer.new()
	bot_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_wrap.add_theme_constant_override("margin_left", 24)
	bot_wrap.add_theme_constant_override("margin_right", 24)
	bot_wrap.add_theme_constant_override("margin_top", 8)
	bot_wrap.add_theme_constant_override("margin_bottom", int(bot_pad + 14.0))
	page_vbox.add_child(bot_wrap)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", FondoUI.plate_dark(20, 26, 22))
	bot_wrap.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 14)
	card.add_child(cv)

	var row1 := HBoxContainer.new()
	cv.add_child(row1)

	_info_name = Label.new()
	_info_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_name.add_theme_font_size_override("font_size", 38)
	_info_name.add_theme_color_override("font_color", Color("#FFF6EB"))
	row1.add_child(_info_name)

	var lv_pill := PanelContainer.new()
	lv_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lv_pill.add_theme_stylebox_override("panel", _pill("#382A1D", 22, "#8A6638", 1, 18, 18, 8, 8))
	row1.add_child(lv_pill)

	_info_lv = Label.new()
	_info_lv.add_theme_font_size_override("font_size", 24)
	_info_lv.add_theme_color_override("font_color", Color("#F8C86E"))
	lv_pill.add_child(_info_lv)

	_info_desc = Label.new()
	_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_desc.custom_minimum_size = Vector2(0, 64)
	_info_desc.add_theme_font_size_override("font_size", 25)
	_info_desc.add_theme_color_override("font_color", Color("#CFC0AF"))
	cv.add_child(_info_desc)

	var diff_row := HBoxContainer.new()
	cv.add_child(diff_row)
	var diff_pill := PanelContainer.new()
	diff_pill.add_theme_stylebox_override("panel", _pill("#3D2B18", 18, "#8F6734", 1, 18, 18, 8, 8))
	diff_row.add_child(diff_pill)

	_info_diff = Label.new()
	_info_diff.add_theme_font_size_override("font_size", 26)
	_info_diff.add_theme_color_override("font_color", Color("#FAD282"))
	diff_pill.add_child(_info_diff)

	_buy_btn = Button.new()
	_buy_btn.custom_minimum_size = Vector2(0, 96)
	_buy_btn.add_theme_font_size_override("font_size", 32)
	_buy_btn.pressed.connect(_on_buy_pressed)
	cv.add_child(_buy_btn)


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


func reset_input_state() -> void:
	_touches.clear()
	_drag_moved = false
	_pinch_prev_dist = 0.0


func _process(delta: float) -> void:
	if visible:
		_pulse_t += delta * 4.5
		if _state != null and _state.tutorial_step == 2 and _canvas_ctrl != null:
			_canvas_ctrl.queue_redraw()


func open_tree() -> void:
	reset_input_state()
	visible = true
	if _state.tutorial_step == 2 and not _state.is_maxed("svelte_1"):
		_selected_id = "svelte_1"
		_zoom = 0.94
		_pan = Vector2(-50.0, 12.0)
		refresh()
		return

	var pick := ""
	for n in _state.nodes:
		var nid := str(n["id"])
		if nid != "mano" and _state.can_buy(nid):
			pick = nid
			break
	if pick.is_empty():
		for n in _state.nodes:
			var nid := str(n["id"])
			if nid != "mano" and _state.is_unlocked(nid) and not _state.is_maxed(nid):
				pick = nid
				break
	if not pick.is_empty():
		_selected_id = pick
	_zoom = 0.92
	_pan = Vector2(0.0, 20.0)
	refresh()


func refresh() -> void:
	if _state == null:
		return
	_coins_label.text = "%s €" % FondoGameState.format_int(int(_state.coins))
	if _tut_banner != null:
		var show_tut := (_state.tutorial_step == 2 and not _state.is_maxed("svelte_1"))
		_tut_banner.visible = show_tut
		if show_tut:
			_tut_label.text = tr("TUT_TREE_BANNER")
	_update_info_card()
	if _canvas_ctrl:
		_canvas_ctrl.queue_redraw()


func _node_screen_pos(n: Dictionary) -> Vector2:
	var center := _canvas_ctrl.size * 0.5 + _pan
	return center + Vector2(float(n["x"]) * CELL_X, float(n["y"]) * CELL_Y) * _zoom


func _bezier_points(p0: Vector2, p1: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var delta := p1 - p0
	var c0: Vector2
	var c1: Vector2
	if absf(delta.x) > absf(delta.y) * 1.15:
		var mx := (p0.x + p1.x) * 0.5
		c0 = Vector2(mx, p0.y)
		c1 = Vector2(mx, p1.y)
	else:
		var my := (p0.y + p1.y) * 0.5
		c0 = Vector2(p0.x, my)
		c1 = Vector2(p1.x, my)
	for i in range(19):
		var t := float(i) / 18.0
		var u := 1.0 - t
		pts.append(u * u * u * p0 + 3.0 * u * u * t * c0 + 3.0 * u * t * t * c1 + t * t * t * p1)
	return pts


func _draw_dashed_curve(pts: PackedVector2Array, col: Color, width: float) -> void:
	for i in range(0, pts.size() - 1, 2):
		_canvas_ctrl.draw_line(pts[i], pts[i + 1], col, width, true)


func _draw_tree() -> void:
	if _state == null:
		return
	var sz := _canvas_ctrl.size
	var root_pos := sz * 0.5 + _pan

	# Warm golden ambient radial glow behind central FONDO medallion (1:1 Nano Banana mockup)
	for glow_pair in [[560.0, 0.032], [380.0, 0.048], [230.0, 0.060]]:
		_canvas_ctrl.draw_circle(root_pos, float(glow_pair[0]) * _zoom, Color("#C47D32", float(glow_pair[1])))
	_canvas_ctrl.draw_circle(Vector2(sz.x * 0.88, sz.y * 0.08), 380.0, Color("#B5722B", 0.045))

	# Subtle warm espresso dot-matrix grid
	var step := maxf(20.0, 44.0 * _zoom)
	var ox := fmod(_pan.x + sz.x * 0.5, step)
	var oy := fmod(_pan.y + sz.y * 0.5, step)
	if ox < 0.0:
		ox += step
	if oy < 0.0:
		oy += step
	var gx := ox
	while gx < sz.x:
		var gy := oy
		while gy < sz.y:
			_canvas_ctrl.draw_circle(Vector2(gx, gy), 1.9, Color("#2E231A"))
			gy += step
		gx += step

	# 1. Curved luminous Bezier branches (glowing neon when owned/unlocked, dashed dark when locked)
	for n in _state.nodes:
		var pid := str(n.get("parent", ""))
		if pid.is_empty() or not _state.nodes_by_id.has(pid):
			continue
		var p_node: Dictionary = _state.nodes_by_id[pid]
		var p0 := _node_screen_pos(p_node)
		var p1 := _node_screen_pos(n)
		var pts := _bezier_points(p0, p1)
		var b_hex := str(_state.branches.get(str(n["branch"]), {}).get("color", "#F5B85C"))
		var owned := _state.lv(str(n["id"])) > 0
		var unl := _state.is_unlocked(str(n["id"]))
		if owned:
			_canvas_ctrl.draw_polyline(pts, Color(b_hex, 0.13), 24.0 * _zoom, true)
			_canvas_ctrl.draw_polyline(pts, Color(b_hex, 0.30), 13.0 * _zoom, true)
			_canvas_ctrl.draw_polyline(pts, Color(b_hex, 0.96), 5.2 * _zoom, true)
		elif unl:
			_canvas_ctrl.draw_polyline(pts, Color(b_hex, 0.15), 13.0 * _zoom, true)
			_canvas_ctrl.draw_polyline(pts, Color(b_hex, 0.55), 4.4 * _zoom, true)
		else:
			_draw_dashed_curve(pts, Color("#4D4036", 0.62), 3.0 * _zoom)

	# 2. Neon-bloom squircle skill cards matching Nano Banana mockup 1:1
	for n in _state.nodes:
		var nid := str(n["id"])
		var pos := _node_screen_pos(n)
		var is_root := nid == "mano"
		var is_sel := nid == _selected_id
		var h := (NODE_HALF * (1.22 if is_root else 1.0)) * _zoom
		var b_hex := str(_state.branches.get(str(n["branch"]), {}).get("color", "#F5B85C"))
		var bcol := Color(b_hex)
		var cur_lv := _state.lv(nid)
		var max_lv := int(n["max_level"])
		var unl := _state.is_unlocked(nid)
		var aff := _state.can_buy(nid)

		var fill := Color("#1B1511")
		var border := Color("#45382E")
		var fg := Color("#6E6054")
		if is_root:
			fill = Color("#3F2C19")
			border = Color("#F6C36E")
			fg = Color("#FFE6AE")
		elif cur_lv > 0:
			fill = Color(bcol.r * 0.18 + 0.08, bcol.g * 0.18 + 0.06, bcol.b * 0.18 + 0.04, 1.0)
			border = bcol.lightened(0.18)
			fg = bcol.lightened(0.35)
		elif aff:
			fill = Color(bcol.r * 0.22 + 0.08, bcol.g * 0.22 + 0.06, bcol.b * 0.22 + 0.04, 1.0)
			border = bcol.lightened(0.28)
			fg = bcol.lightened(0.40)
		elif unl:
			fill = Color("#211A14")
			border = Color(b_hex, 0.65)
			fg = Color("#E8D8C6")
		else:
			fill = Color("#18130F")
			border = Color("#3A3028")
			fg = Color("#63574D")

		# Multi-layer soft neon outer bloom
		if is_root or cur_lv > 0 or aff or is_sel:
			var base_a := 0.22 if (is_sel or aff) else (0.16 if is_root else 0.12)
			for ring in [[22.0, 0.24], [15.0, 0.42], [9.0, 0.70], [4.5, 1.0]]:
				var gs := StyleBoxFlat.new()
				gs.bg_color = Color(bcol, base_a * float(ring[1]))
				gs.set_corner_radius_all(int(round((28.0 + float(ring[0]) * 0.45) * _zoom)))
				var pad: float = float(ring[0]) * _zoom
				_canvas_ctrl.draw_style_box(gs, Rect2(pos - Vector2(h + pad, h + pad), Vector2((h + pad) * 2.0, (h + pad) * 2.0)))

		# Double outer highlight frame on currently selected node
		if is_sel and not is_root:
			var sel_st := StyleBoxFlat.new()
			sel_st.bg_color = Color(0, 0, 0, 0)
			sel_st.border_color = Color(bcol.lightened(0.35), 0.75)
			sel_st.set_border_width_all(maxi(2, int(round(2.5 * _zoom))))
			sel_st.set_corner_radius_all(int(round(30.0 * _zoom)))
			var spad := 10.0 * _zoom
			_canvas_ctrl.draw_style_box(sel_st, Rect2(pos - Vector2(h + spad, h + spad), Vector2((h + spad) * 2.0, (h + spad) * 2.0)))

		var node_st := StyleBoxFlat.new()
		node_st.bg_color = fill
		node_st.border_color = Color("#FFF6E6") if is_sel else border
		node_st.set_border_width_all(maxi(2, int(round((3.8 if (is_sel or aff or cur_lv > 0 or is_root) else 2.4) * _zoom))))
		node_st.set_corner_radius_all(int(round(24.0 * _zoom)))
		_canvas_ctrl.draw_style_box(node_st, Rect2(pos - Vector2(h, h), Vector2(h * 2.0, h * 2.0)))

		if is_root:
			var sc := pos + Vector2(0, -12.0 * _zoom)
			var sr := 21.0 * _zoom
			_canvas_ctrl.draw_arc(sc, sr, 0.0, TAU, 24, fg, 3.2 * _zoom, true)
			_canvas_ctrl.draw_arc(sc, sr * 0.45, 0.0, TAU, 16, fg, 2.4 * _zoom, true)
			for k in range(8):
				var a := float(k) * TAU / 8.0
				_canvas_ctrl.draw_line(sc + Vector2(cos(a), sin(a)) * (sr * 0.48), sc + Vector2(cos(a), sin(a)) * (sr * 0.96), fg, 2.4 * _zoom, true)
			var fsz := maxi(14, int(round(19.0 * _zoom)))
			var tsz := _ui_font.get_string_size("FONDO", HORIZONTAL_ALIGNMENT_CENTER, -1, fsz)
			_canvas_ctrl.draw_string(_ui_font, pos + Vector2(-tsz.x * 0.5, 34.0 * _zoom), "FONDO", HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, fg)
		else:
			_draw_vector_icon(pos + Vector2(0, -5.0 * _zoom), 23.0 * _zoom, str(n.get("icon", "")), fg)

			# Pulsing tutorial beacon on svelte_1 during Tutorial Step 3!
			if _state.tutorial_step == 2 and nid == "svelte_1" and cur_lv == 0:
				var pulse := 0.5 + 0.5 * sin(_pulse_t)
				_canvas_ctrl.draw_arc(pos, h + (12.0 + 10.0 * pulse) * _zoom, 0.0, TAU, 36, Color("#FFE082", 0.85 - 0.35 * pulse), 4.2 * _zoom, true)

			var tier := int(n.get("tier", 0))
			var tier_rom: String = FondoGameState.ROMAN[tier] if (tier > 0 and tier < FondoGameState.ROMAN.size()) else ""
			var strat_ok := _state.is_stratum_met(nid)
			var lv_txt := ""
			if cur_lv > 0:
				lv_txt = ("%s ✓" % tier_rom) if not tier_rom.is_empty() else "✓"
			elif not strat_ok:
				lv_txt = "Str.%d" % _state.required_stratum(nid)
			elif _state.cost_of(nid) == 0 and unl:
				lv_txt = "GRATIS"
			elif not tier_rom.is_empty():
				lv_txt = "Liv. %s" % tier_rom
			else:
				lv_txt = "%s €" % FondoGameState.format_int(_state.cost_of(nid))

			var bsize := maxi(11, int(round(14.0 * _zoom)))
			var lsz := _ui_font.get_string_size(lv_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, bsize)
			var bp := pos + Vector2(0, h + 1.0 * _zoom)
			var lit := cur_lv > 0 or aff
			var pill_st := StyleBoxFlat.new()
			pill_st.bg_color = bcol if lit else (Color("#4A3114") if not strat_ok else Color("#251D17"))
			pill_st.border_color = Color("#120D0A")
			pill_st.set_border_width_all(maxi(1, int(round(1.5 * _zoom))))
			pill_st.set_corner_radius_all(int(round(10.0 * _zoom)))
			_canvas_ctrl.draw_style_box(pill_st, Rect2(bp - Vector2(lsz.x * 0.5 + 11.0 * _zoom, bsize * 0.68), Vector2(lsz.x + 22.0 * _zoom, bsize + 7.0 * _zoom)))
			var lcol := Color("#1D1206") if lit else (Color("#F5C372") if not strat_ok else Color("#9C8E80"))
			_canvas_ctrl.draw_string(_ui_font, bp + Vector2(-lsz.x * 0.5, bsize * 0.30), lv_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, bsize, lcol)

			if not unl or not strat_ok:
				var lp := pos + Vector2(h - 4.0 * _zoom, -h + 4.0 * _zoom)
				_canvas_ctrl.draw_circle(lp, 13.5 * _zoom, Color("#312720"))
				_canvas_ctrl.draw_arc(lp, 13.5 * _zoom, 0.0, TAU, 16, Color("#7A5A36" if not strat_ok else "#57483C"), 1.6 * _zoom, true)
				_canvas_ctrl.draw_rect(Rect2(lp + Vector2(-5.2 * _zoom, -1.5 * _zoom), Vector2(10.4 * _zoom, 8.2 * _zoom)), Color("#E5B46A" if not strat_ok else "#A59688"), true)
				_canvas_ctrl.draw_arc(lp + Vector2(0, -2.5 * _zoom), 4.0 * _zoom, PI, TAU, 10, Color("#E5B46A" if not strat_ok else "#A59688"), 2.1 * _zoom, true)


func _draw_vector_icon(c: Vector2, r: float, icon: String, col: Color) -> void:
	var w := maxf(2.2, r * 0.13)
	match icon:
		"hand":
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.44, -r * 0.04), Vector2(r * 0.88, r * 0.68)), col, false, w)
			for fx in [-0.32, -0.10, 0.12, 0.34]:
				_canvas_ctrl.draw_line(c + Vector2(r * fx, -r * 0.04), c + Vector2(r * fx, -r * 0.72), col, w, true)
		"jar":
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.34, -r * 0.74), Vector2(r * 0.68, r * 0.24)), col, false, w)
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.50, -r * 0.44), Vector2(r * 1.00, r * 1.12)), col, false, w)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.45, r * 0.24), c + Vector2(r * 0.45, r * 0.24), col, w, true)
		"grip":
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.55, r * 0.55), c + Vector2(r * 0.55, -r * 0.55), col, w * 1.35, true)
			_canvas_ctrl.draw_arc(c + Vector2(r * 0.48, -r * 0.48), r * 0.28, 0.0, TAU, 14, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.20, r * 0.20), c + Vector2(-r * 0.48, -r * 0.08), col, w, true)
		"pulley":
			_canvas_ctrl.draw_arc(c + Vector2(0, -r * 0.36), r * 0.36, 0.0, TAU, 16, col, w, true)
			_canvas_ctrl.draw_circle(c + Vector2(0, -r * 0.36), r * 0.11, col)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.36, -r * 0.36), c + Vector2(-r * 0.36, r * 0.50), col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(r * 0.36, -r * 0.36), c + Vector2(r * 0.36, r * 0.30), col, w, true)
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.58, r * 0.34), Vector2(r * 0.44, r * 0.40)), col, false, w)
		"grain":
			_canvas_ctrl.draw_circle(c + Vector2(-r * 0.35, r * 0.25), r * 0.24, col)
			_canvas_ctrl.draw_circle(c + Vector2(r * 0.38, r * 0.18), r * 0.21, col)
			_canvas_ctrl.draw_circle(c + Vector2(0.0, -r * 0.35), r * 0.27, col)
		"spoon":
			_canvas_ctrl.draw_arc(c + Vector2(r * 0.36, -r * 0.38), r * 0.34, 0.0, TAU, 16, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(r * 0.12, -r * 0.14), c + Vector2(-r * 0.64, r * 0.64), col, w * 1.25, true)
		"trowel":
			var pts := PackedVector2Array([c + Vector2(r * 0.55, -r * 0.65), c + Vector2(r * 0.15, r * 0.22), c + Vector2(-r * 0.32, -r * 0.25), c + Vector2(r * 0.55, -r * 0.65)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.08, r * 0.02), c + Vector2(-r * 0.62, r * 0.58), col, w * 1.25, true)
		"shovel":
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.58, r * 0.58), c + Vector2(r * 0.24, -r * 0.24), col, w * 1.2, true)
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(r * 0.08, -r * 0.66), Vector2(r * 0.54, r * 0.54)), col, false, w)
		"bucket":
			var pts := PackedVector2Array([c + Vector2(-r * 0.58, -r * 0.22), c + Vector2(r * 0.58, -r * 0.22), c + Vector2(r * 0.42, r * 0.64), c + Vector2(-r * 0.42, r * 0.64), c + Vector2(-r * 0.58, -r * 0.22)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
			_canvas_ctrl.draw_arc(c + Vector2(0, -r * 0.22), r * 0.50, PI, TAU, 14, col, w, true)
		"wheelbarrow":
			_canvas_ctrl.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.72, -r * 0.32), c + Vector2(r * 0.55, -r * 0.32), c + Vector2(r * 0.34, r * 0.24), c + Vector2(-r * 0.40, r * 0.24)]), col, w, true)
			_canvas_ctrl.draw_arc(c + Vector2(r * 0.46, r * 0.48), r * 0.24, 0.0, TAU, 14, col, w, true)
		"bolt":
			var pts := PackedVector2Array([c + Vector2(r * 0.16, -r * 0.78), c + Vector2(-r * 0.42, r * 0.06), c + Vector2(r * 0.05, r * 0.06), c + Vector2(-r * 0.18, r * 0.78), c + Vector2(r * 0.46, -r * 0.12), c + Vector2(-r * 0.02, -r * 0.12), c + Vector2(r * 0.16, -r * 0.78)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
		"sling", "throw":
			_canvas_ctrl.draw_arc(c + Vector2(0, -r * 0.14), r * 0.48, 0.0, PI, 14, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(0, r * 0.34), c + Vector2(0, r * 0.76), col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.48, -r * 0.14), c + Vector2(-r * 0.48, -r * 0.66), col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(r * 0.48, -r * 0.14), c + Vector2(r * 0.48, -r * 0.66), col, w, true)
		"series":
			for k in range(3):
				var ox := (float(k) - 1.0) * r * 0.42
				_canvas_ctrl.draw_polyline(PackedVector2Array([c + Vector2(ox - r * 0.18, -r * 0.45), c + Vector2(ox + r * 0.18, 0.0), c + Vector2(ox - r * 0.18, r * 0.45)]), col, w, true)
		"sieve":
			_canvas_ctrl.draw_arc(c + Vector2(0, -r * 0.12), r * 0.64, 0.0, PI, 16, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.68, -r * 0.12), c + Vector2(r * 0.68, -r * 0.12), col, w, true)
			for dx in [-0.26, 0.0, 0.26]:
				_canvas_ctrl.draw_circle(c + Vector2(r * dx, r * 0.24), r * 0.08, col)
		"gold", "gem":
			var pts := PackedVector2Array([c + Vector2(0, -r * 0.70), c + Vector2(r * 0.62, -r * 0.16), c + Vector2(0, r * 0.74), c + Vector2(-r * 0.62, -r * 0.16), c + Vector2(0, -r * 0.70)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.60, -r * 0.16), c + Vector2(r * 0.60, -r * 0.16), col, w * 0.85, true)
		"star":
			var pts := PackedVector2Array()
			for k in range(11):
				var a := -PI * 0.5 + float(k) * TAU / 10.0
				var rad := r * (0.74 if (k % 2 == 0) else 0.34)
				pts.append(c + Vector2(cos(a), sin(a)) * rad)
			_canvas_ctrl.draw_polyline(pts, col, w, true)
		"ant", "legs", "pack":
			_canvas_ctrl.draw_arc(c + Vector2(0, -r * 0.44), r * 0.20, 0.0, TAU, 12, col, w, true)
			_canvas_ctrl.draw_arc(c, r * 0.22, 0.0, TAU, 12, col, w, true)
			_canvas_ctrl.draw_arc(c + Vector2(0, r * 0.48), r * 0.26, 0.0, TAU, 12, col, w, true)
			for dy in [-0.15, 0.15]:
				_canvas_ctrl.draw_line(c + Vector2(-r * 0.62, r * (dy - 0.18)), c + Vector2(-r * 0.22, r * dy), col, w * 0.85, true)
				_canvas_ctrl.draw_line(c + Vector2(r * 0.62, r * (dy - 0.18)), c + Vector2(r * 0.22, r * dy), col, w * 0.85, true)
		"mole", "claw":
			_canvas_ctrl.draw_arc(c + Vector2(0, r * 0.34), r * 0.62, PI, TAU, 16, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.64, r * 0.34), c + Vector2(r * 0.64, r * 0.34), col, w, true)
			_canvas_ctrl.draw_circle(c + Vector2(-r * 0.22, r * 0.02), r * 0.09, col)
			_canvas_ctrl.draw_circle(c + Vector2(r * 0.22, r * 0.02), r * 0.09, col)
		"conveyor":
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.70, r * 0.18), Vector2(r * 1.40, r * 0.34)), col, false, w)
			_canvas_ctrl.draw_circle(c + Vector2(-r * 0.45, r * 0.35), r * 0.10, col)
			_canvas_ctrl.draw_circle(c + Vector2(0.0, r * 0.35), r * 0.10, col)
			_canvas_ctrl.draw_circle(c + Vector2(r * 0.45, r * 0.35), r * 0.10, col)
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.36, -r * 0.48), Vector2(r * 0.56, r * 0.56)), col, false, w)
		"pump":
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.46, -r * 0.20), Vector2(r * 0.92, r * 0.78)), col, false, w)
			_canvas_ctrl.draw_line(c + Vector2(0, -r * 0.72), c + Vector2(0, -r * 0.20), col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.35, -r * 0.72), c + Vector2(r * 0.35, -r * 0.72), col, w, true)
		"excavator":
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.64, r * 0.12), Vector2(r * 0.92, r * 0.42)), col, false, w)
			_canvas_ctrl.draw_polyline(PackedVector2Array([c + Vector2(r * 0.12, r * 0.12), c + Vector2(r * 0.48, -r * 0.58), c + Vector2(r * 0.76, -r * 0.12)]), col, w, true)
		"brush":
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.56, r * 0.56), c + Vector2(r * 0.22, -r * 0.22), col, w * 1.25, true)
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(r * 0.08, -r * 0.66), Vector2(r * 0.54, r * 0.54)), col, false, w)
		"radar":
			_canvas_ctrl.draw_arc(c, r * 0.66, 0.0, TAU, 20, col, w, true)
			_canvas_ctrl.draw_arc(c, r * 0.36, 0.0, TAU, 16, col, w * 0.85, true)
			_canvas_ctrl.draw_line(c, c + Vector2(r * 0.48, -r * 0.48), col, w, true)
		"clover":
			for off in [Vector2(-0.28, -0.28), Vector2(0.28, -0.28), Vector2(-0.28, 0.28), Vector2(0.28, 0.28)]:
				_canvas_ctrl.draw_arc(c + off * r, r * 0.30, 0.0, TAU, 14, col, w, true)
		"flame":
			var pts := PackedVector2Array([c + Vector2(0, -r * 0.78), c + Vector2(r * 0.52, r * 0.14), c + Vector2(r * 0.28, r * 0.72), c + Vector2(-r * 0.28, r * 0.72), c + Vector2(-r * 0.52, r * 0.14), c + Vector2(0, -r * 0.78)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
			_canvas_ctrl.draw_circle(c + Vector2(0, r * 0.24), r * 0.18, col)
		"crucible":
			var pts := PackedVector2Array([c + Vector2(-r * 0.64, -r * 0.34), c + Vector2(r * 0.64, -r * 0.34), c + Vector2(r * 0.40, r * 0.62), c + Vector2(-r * 0.40, r * 0.62), c + Vector2(-r * 0.64, -r * 0.34)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.40, -r * 0.62), c + Vector2(r * 0.40, -r * 0.62), col, w, true)
		"spark":
			for k in range(8):
				var a := float(k) * TAU / 8.0
				var rad := r * (0.72 if k % 2 == 0 else 0.38)
				_canvas_ctrl.draw_line(c, c + Vector2(cos(a), sin(a)) * rad, col, w, true)
		"chisel":
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.56, -r * 0.60), c + Vector2(r * 0.26, r * 0.22), col, w * 1.4, true)
			var tip := PackedVector2Array([c + Vector2(r * 0.14, r * 0.34), c + Vector2(r * 0.38, r * 0.10), c + Vector2(r * 0.68, r * 0.68), c + Vector2(r * 0.14, r * 0.34)])
			_canvas_ctrl.draw_polyline(tip, col, w, true)
		"crystal":
			var pts := PackedVector2Array([c + Vector2(0, -r * 0.78), c + Vector2(r * 0.46, -r * 0.16), c + Vector2(r * 0.34, r * 0.70), c + Vector2(-r * 0.34, r * 0.70), c + Vector2(-r * 0.46, -r * 0.16), c + Vector2(0, -r * 0.78)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
			_canvas_ctrl.draw_line(c, c + Vector2(0, r * 0.70), col, w * 0.85, true)
		"wave":
			for rad_f in [0.24, 0.48, 0.72]:
				_canvas_ctrl.draw_arc(c, r * rad_f, -PI * 0.8, PI * 0.8, 16, col, w * 0.9, true)
		"scale":
			_canvas_ctrl.draw_line(c + Vector2(0, -r * 0.64), c + Vector2(0, r * 0.68), col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.66, -r * 0.32), c + Vector2(r * 0.66, -r * 0.32), col, w, true)
			_canvas_ctrl.draw_arc(c + Vector2(-r * 0.54, r * 0.14), r * 0.24, 0.0, PI, 12, col, w, true)
			_canvas_ctrl.draw_arc(c + Vector2(r * 0.54, r * 0.14), r * 0.24, 0.0, PI, 12, col, w, true)
		"compass":
			_canvas_ctrl.draw_arc(c, r * 0.66, 0.0, TAU, 20, col, w, true)
			var needle := PackedVector2Array([c + Vector2(0, -r * 0.52), c + Vector2(r * 0.18, 0), c + Vector2(0, r * 0.52), c + Vector2(-r * 0.18, 0), c + Vector2(0, -r * 0.52)])
			_canvas_ctrl.draw_polyline(needle, col, w, true)
		_:
			_canvas_ctrl.draw_arc(c, r * 0.52, 0.0, TAU, 18, col, w, true)
			_canvas_ctrl.draw_circle(c, r * 0.16, col)


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			if idx == 0 and _touches.has(0):
				_touches.clear()
			_touches[idx] = event.position
			if _touches.size() == 1:
				_drag_moved = false
				_drag_start_pos = event.position
				_last_drag_pos = event.position
			elif _touches.size() == 2:
				_drag_moved = true
				var pts: Array = _touches.values()
				_pinch_prev_dist = maxf(10.0, (pts[0] as Vector2).distance_to(pts[1] as Vector2))
				_pinch_prev_mid = ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
		else:
			if _touches.size() == 1 and _touches.has(idx) and not _drag_moved:
				_try_select_at(event.position)
			_touches.erase(idx)
			_pinch_prev_dist = 0.0
		_canvas_ctrl.accept_event()
	elif event is InputEventScreenDrag:
		var idx: int = event.index
		_touches[idx] = event.position
		if _touches.size() >= 2:
			_drag_moved = true
			var pts: Array = _touches.values()
			var dist := maxf(10.0, (pts[0] as Vector2).distance_to(pts[1] as Vector2))
			var mid := ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5
			if _pinch_prev_dist > 1.0:
				_zoom = clampf(_zoom * (dist / _pinch_prev_dist), 0.36, 1.45)
			_pan = (_pan + (mid - _pinch_prev_mid)).clamp(Vector2(-1550, -1750), Vector2(1550, 1750))
			_pinch_prev_dist = dist
			_pinch_prev_mid = mid
			_canvas_ctrl.queue_redraw()
		elif _touches.size() == 1:
			if event.position.distance_to(_drag_start_pos) > TAP_SLOP_PX:
				_drag_moved = true
			_pan = (_pan + (event.position - _last_drag_pos)).clamp(Vector2(-1550, -1750), Vector2(1550, 1750))
			_last_drag_pos = event.position
			_canvas_ctrl.queue_redraw()
		_canvas_ctrl.accept_event()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom = clampf(_zoom * 1.12, 0.36, 1.45)
			_canvas_ctrl.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom = clampf(_zoom * 0.88, 0.36, 1.45)
			_canvas_ctrl.queue_redraw()


func _try_select_at(pos: Vector2) -> void:
	var best_id := ""
	var best_d := NODE_HALF * 1.95 * _zoom
	for n in _state.nodes:
		var d := pos.distance_to(_node_screen_pos(n))
		if d < best_d:
			best_d = d
			best_id = str(n["id"])
	if not best_id.is_empty():
		if best_id == _selected_id and _state.can_buy(best_id):
			_on_buy_pressed()
		else:
			_selected_id = best_id
			refresh()


func _update_info_card() -> void:
	if not _state.nodes_by_id.has(_selected_id):
		return
	var n: Dictionary = _state.nodes_by_id[_selected_id]
	var cur := _state.lv(_selected_id)
	var mx := int(n["max_level"])
	_info_name.text = _state.node_display_name(_selected_id)
	if cur >= mx:
		_info_lv.text = tr("TREE_UNLOCKED")
	elif not _state.is_stratum_met(_selected_id):
		_info_lv.text = "Strato %d" % _state.required_stratum(_selected_id)
	else:
		_info_lv.text = tr("TREE_AVAILABLE") if _state.is_unlocked(_selected_id) else "Bloccato"
	_info_desc.text = tr(str(n["desc_key"]))

	if cur < mx:
		var diff_txt := _state.preview_before_after(_selected_id)
		_info_diff.text = diff_txt
		_info_diff.get_parent().visible = not diff_txt.is_empty()
	else:
		_info_diff.get_parent().visible = false

	if _state.is_maxed(_selected_id):
		_buy_btn.text = tr("TREE_UNLOCKED")
		_buy_btn.disabled = true
		FondoUI.apply_disabled_style(_buy_btn, 18, "#223326", "#58A86C", "#A9E8B5")
	elif not _state.is_unlocked(_selected_id):
		var pname := _state.node_display_name(str(n["parent"]))
		_buy_btn.text = tr("TREE_LOCKED") % pname
		_buy_btn.disabled = true
		FondoUI.apply_disabled_style(_buy_btn, 18, "#231B16", "#3E3127", "#8A7D70")
	elif not _state.is_stratum_met(_selected_id):
		var req_s := _state.required_stratum(_selected_id)
		var s_name := tr("STRATUM_%d" % clampi(req_s - 1, 0, 4))
		_buy_btn.text = tr("TREE_REQ_STRATUM") % [req_s, s_name]
		_buy_btn.disabled = true
		FondoUI.apply_disabled_style(_buy_btn, 18, "#3B2814", "#A67638", "#F5C77E")
	else:
		var cost := _state.cost_of(_selected_id)
		_buy_btn.text = tr("TREE_FREE") if cost == 0 else (tr("TREE_BUY") % FondoGameState.format_int(cost))
		var can := _state.can_buy(_selected_id)
		_buy_btn.disabled = not can
		if can:
			if cost == 0:
				FondoUI.apply_jade_button(_buy_btn, 18)
			else:
				FondoUI.apply_gold_button(_buy_btn, 18)
		else:
			FondoUI.apply_disabled_style(_buy_btn, 18, "#2B221C", "#4A3A2E", "#988B7D")


func _on_buy_pressed() -> void:
	var bought_id := _selected_id
	if _state.buy(bought_id):
		purchased.emit(bought_id)
		# Automatically focus the newly unlocked child branch so the player sees the tree grow!
		for n in _state.nodes:
			if str(n.get("parent", "")) == bought_id and not _state.is_maxed(str(n["id"])):
				_selected_id = str(n["id"])
				break
		refresh()
