extends Control
class_name FondoTreeOverlay

signal closed
signal purchased(node_id: String)

var _state: FondoGameState
var _theme_cfg: Dictionary = {}
var _selected_id: String = "grani"

# Pan & zoom state for the tree canvas
var _canvas_ctrl: Control
var _pan: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _dragging: bool = false
var _drag_moved: bool = false
var _drag_start_pos: Vector2 = Vector2.ZERO
var _last_drag_pos: Vector2 = Vector2.ZERO

# UI refs
var _coins_label: Label
var _info_name: Label
var _info_lv: Label
var _info_desc: Label
var _info_diff: Label
var _buy_btn: Button

const CELL_X := 172.0
const CELL_Y := 156.0
const NODE_HALF := 42.0
const TAP_SLOP_PX := 34.0


func setup(state: FondoGameState, theme_cfg: Dictionary, top_pad: float, bot_pad: float) -> void:
	_state = state
	_theme_cfg = theme_cfg
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var bg := ColorRect.new()
	bg.color = Color("#14100D")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_top = top_pad
	vbox.offset_bottom = -bot_pad
	vbox.offset_left = 22
	vbox.offset_right = -22
	vbox.add_theme_constant_override("separation", 14)
	add_child(vbox)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	hdr.add_child(title_box)

	var title := Label.new()
	title.text = tr("TREE_TITLE")
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color("#F7EFE6"))
	title_box.add_child(title)

	var coin_pill := PanelContainer.new()
	coin_pill.add_theme_stylebox_override("panel", _pill("#2C2217", 24, "#6E5230", 2))
	hdr.add_child(coin_pill)

	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 28)
	_coins_label.add_theme_color_override("font_color", Color("#F5B85C"))
	coin_pill.add_child(_coins_label)

	var close_btn := Button.new()
	close_btn.text = tr("TREE_CLOSE")
	close_btn.custom_minimum_size = Vector2(138, 72)
	close_btn.add_theme_font_size_override("font_size", 25)
	close_btn.add_theme_stylebox_override("normal", _pill("#2E2620", 24, "#4A3E35", 1))
	close_btn.add_theme_stylebox_override("pressed", _pill("#3F342B", 24, "#5E4F43", 1))
	close_btn.add_theme_color_override("font_color", Color("#F7EFE6"))
	close_btn.pressed.connect(func():
		visible = false
		closed.emit()
	)
	hdr.add_child(close_btn)

	# Tree interactive map container
	var map_frame := PanelContainer.new()
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.clip_contents = true
	map_frame.add_theme_stylebox_override("panel", _pill("#1A1410", 28, "#312720", 1))
	vbox.add_child(map_frame)

	_canvas_ctrl = Control.new()
	_canvas_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas_ctrl.draw.connect(_draw_tree)
	_canvas_ctrl.gui_input.connect(_on_canvas_input)
	map_frame.add_child(_canvas_ctrl)

	# Zoom +/- floating buttons
	var zbox := HBoxContainer.new()
	zbox.position = Vector2(18, 18)
	zbox.add_theme_constant_override("separation", 10)
	_canvas_ctrl.add_child(zbox)
	for pair in [["−", 0.85], ["+", 1.18]]:
		var zb := Button.new()
		zb.text = pair[0]
		zb.custom_minimum_size = Vector2(68, 68)
		zb.add_theme_font_size_override("font_size", 32)
		zb.add_theme_stylebox_override("normal", _pill("#2C241ED8", 20, "#4B3E34", 1))
		zb.add_theme_stylebox_override("pressed", _pill("#3F332A", 20, "#665547", 1))
		zb.add_theme_color_override("font_color", Color("#F7EFE6"))
		var fac: float = pair[1]
		zb.pressed.connect(func():
			_zoom = clampf(_zoom * fac, 0.55, 1.50)
			_canvas_ctrl.queue_redraw()
		)
		zbox.add_child(zb)

	# Bottom Material 3 Expressive Info Card
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _pill("#241D18", 30, "#473A30", 2))
	vbox.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	card.add_child(cv)

	var row1 := HBoxContainer.new()
	cv.add_child(row1)

	_info_name = Label.new()
	_info_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_name.add_theme_font_size_override("font_size", 30)
	_info_name.add_theme_color_override("font_color", Color("#F7EFE6"))
	row1.add_child(_info_name)

	var lv_pill := PanelContainer.new()
	lv_pill.add_theme_stylebox_override("panel", _pill("#32271D", 16, "#6B5235", 1))
	row1.add_child(lv_pill)

	_info_lv = Label.new()
	_info_lv.add_theme_font_size_override("font_size", 22)
	_info_lv.add_theme_color_override("font_color", Color("#F0B45A"))
	lv_pill.add_child(_info_lv)

	_info_desc = Label.new()
	_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_desc.add_theme_font_size_override("font_size", 23)
	_info_desc.add_theme_color_override("font_color", Color("#C9BAAA"))
	cv.add_child(_info_desc)

	var diff_row := HBoxContainer.new()
	cv.add_child(diff_row)
	var diff_pill := PanelContainer.new()
	diff_pill.add_theme_stylebox_override("panel", _pill("#36281A", 14, "#705330", 1))
	diff_row.add_child(diff_pill)

	_info_diff = Label.new()
	_info_diff.add_theme_font_size_override("font_size", 24)
	_info_diff.add_theme_color_override("font_color", Color("#F5BE69"))
	diff_pill.add_child(_info_diff)

	_buy_btn = Button.new()
	_buy_btn.custom_minimum_size = Vector2(0, 88)
	_buy_btn.add_theme_font_size_override("font_size", 28)
	_buy_btn.pressed.connect(_on_buy_pressed)
	cv.add_child(_buy_btn)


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


func open_tree() -> void:
	visible = true
	# Smart auto-selection: first affordable node, else first unlocked non-maxed node
	var pick := ""
	for n in _state.nodes:
		var nid := str(n["id"])
		if _state.can_buy(nid):
			pick = nid
			break
	if pick.is_empty():
		for n in _state.nodes:
			var nid := str(n["id"])
			if _state.is_unlocked(nid) and not _state.is_maxed(nid):
				pick = nid
				break
	if not pick.is_empty():
		_selected_id = pick
	if _pan == Vector2.ZERO:
		_pan = Vector2(0.0, 60.0)
	refresh()


func refresh() -> void:
	if _state == null:
		return
	_coins_label.text = "%s €" % FondoGameState.format_int(int(_state.coins))
	_update_info_card()
	if _canvas_ctrl:
		_canvas_ctrl.queue_redraw()


func _node_screen_pos(n: Dictionary) -> Vector2:
	var center := _canvas_ctrl.size * 0.5 + _pan
	return center + Vector2(float(n["x"]) * CELL_X, float(n["y"]) * CELL_Y) * _zoom


func _draw_curved_edge(p0: Vector2, p1: Vector2, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	var mid_y := (p0.y + p1.y) * 0.5
	var c0 := Vector2(p0.x, mid_y)
	var c1 := Vector2(p1.x, mid_y)
	if absf(p0.y - p1.y) < 10.0:
		var mid_x := (p0.x + p1.x) * 0.5
		c0 = Vector2(mid_x, p0.y)
		c1 = Vector2(mid_x, p1.y)
	for i in range(13):
		var t := float(i) / 12.0
		var u := 1.0 - t
		var pt := u * u * u * p0 + 3.0 * u * u * t * c0 + 3.0 * u * t * t * c1 + t * t * t * p1
		pts.append(pt)
	_canvas_ctrl.draw_polyline(pts, col, width, true)


func _draw_tree() -> void:
	if _state == null:
		return
	var font: Font = load("res://assets/fonts/Fredoka.ttf") as Font
	if font == null:
		font = ThemeDB.fallback_font
	var sz := _canvas_ctrl.size

	# Subtle dot grid background
	var step := 44.0 * _zoom
	var ox := fmod(_pan.x + sz.x * 0.5, step)
	var oy := fmod(_pan.y + sz.y * 0.5, step)
	var gx := ox
	while gx < sz.x:
		var gy := oy
		while gy < sz.y:
			_canvas_ctrl.draw_circle(Vector2(gx, gy), 1.8, Color("#2E251E"))
			gy += step
		gx += step

	# Draw curved glowing branch edges
	for n in _state.nodes:
		var pid := str(n.get("parent", ""))
		if pid.is_empty() or not _state.nodes_by_id.has(pid):
			continue
		var p_node: Dictionary = _state.nodes_by_id[pid]
		var p0 := _node_screen_pos(p_node)
		var p1 := _node_screen_pos(n)
		var b_hex := str(_state.branches.get(str(n["branch"]), {}).get("color", "#F0AD52"))
		var owned := _state.lv(str(n["id"])) > 0
		var unl := _state.is_unlocked(str(n["id"]))
		if owned:
			_draw_curved_edge(p0, p1, Color(b_hex, 0.22), 14.0 * _zoom)
			_draw_curved_edge(p0, p1, Color(b_hex, 0.95), 5.5 * _zoom)
		elif unl:
			_draw_curved_edge(p0, p1, Color(b_hex, 0.40), 4.0 * _zoom)
		else:
			_draw_curved_edge(p0, p1, Color("#3B312A", 0.55), 3.0 * _zoom)

	# Draw tactile squircle nodes with custom vector icons
	for n in _state.nodes:
		var nid := str(n["id"])
		var pos := _node_screen_pos(n)
		var h := NODE_HALF * _zoom
		var b_hex := str(_state.branches.get(str(n["branch"]), {}).get("color", "#F0AD52"))
		var bcol := Color(b_hex)
		var cur_lv := _state.lv(nid)
		var max_lv := int(n["max_level"])
		var unl := _state.is_unlocked(nid)
		var aff := _state.can_buy(nid)

		var fill := Color("#231C17")
		var border := Color("#453930")
		var fg := Color("#8A7C6F")
		if aff:
			fill = Color(bcol.r * 0.28, bcol.g * 0.28, bcol.b * 0.28, 1.0)
			border = bcol
			fg = bcol.lightened(0.25)
		elif cur_lv >= max_lv:
			fill = Color("#31271F")
			border = bcol
			fg = bcol
		elif cur_lv > 0:
			fill = Color("#2A221B")
			border = bcol
			fg = bcol
		elif unl:
			fill = Color("#211A15")
			border = Color(b_hex, 0.55)
			fg = Color("#D8C9B8")
		else:
			fill = Color("#1B1512")
			border = Color("#362D27")
			fg = Color("#5B5046")

		# Outer glow for affordable or selected node
		if aff or nid == _selected_id:
			var glow_st := StyleBoxFlat.new()
			glow_st.bg_color = Color(bcol, 0.26 if nid == _selected_id else 0.16)
			glow_st.set_corner_radius_all(int(round(24.0 * _zoom)))
			var pad := 10.0 * _zoom if nid == _selected_id else 7.0 * _zoom
			_canvas_ctrl.draw_style_box(glow_st, Rect2(pos - Vector2(h + pad, h + pad), Vector2((h + pad) * 2.0, (h + pad) * 2.0)))

		var node_st := StyleBoxFlat.new()
		node_st.bg_color = fill
		node_st.border_color = Color("#FFF4E0") if nid == _selected_id else border
		node_st.set_border_width_all(maxi(2, int(round((3.5 if (aff or nid == _selected_id) else 2.2) * _zoom))))
		node_st.set_corner_radius_all(int(round(20.0 * _zoom)))
		_canvas_ctrl.draw_style_box(node_st, Rect2(pos - Vector2(h, h), Vector2(h * 2.0, h * 2.0)))

		# Custom vector icon (zero emojis!)
		_draw_vector_icon(pos, 18.0 * _zoom, str(n.get("icon", "")), fg, unl)

		# Level pill below node
		var lv_txt := "Liv. %d/%d" % [cur_lv, max_lv] if max_lv > 1 else ("OK" if cur_lv > 0 else "0/1")
		var bsize := maxi(12, int(round(15.0 * _zoom)))
		var lsz := font.get_string_size(lv_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, bsize)
		var bp := pos + Vector2(0, h + 11.0 * _zoom)
		var pill_st := StyleBoxFlat.new()
		pill_st.bg_color = Color(bcol, 0.92) if (aff or cur_lv > 0) else Color("#241D18")
		pill_st.set_corner_radius_all(int(round(9.0 * _zoom)))
		var pr := Rect2(bp - Vector2(lsz.x * 0.5 + 9.0, bsize * 0.72), Vector2(lsz.x + 18.0, bsize + 7.0))
		_canvas_ctrl.draw_style_box(pill_st, pr)
		var lcol := Color("#1C1308") if (aff or cur_lv > 0) else Color("#9C8E80")
		_canvas_ctrl.draw_string(font, bp + Vector2(-lsz.x * 0.5, bsize * 0.25), lv_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, bsize, lcol)


func _draw_vector_icon(c: Vector2, r: float, icon: String, col: Color, unlocked: bool) -> void:
	var w := maxf(2.0, r * 0.14)
	if not unlocked:
		# Crisp padlock icon
		_canvas_ctrl.draw_arc(c + Vector2(0, -r * 0.25), r * 0.36, PI, TAU, 12, col, w, true)
		_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.52, -r * 0.15), Vector2(r * 1.04, r * 0.85)), col, false, w)
		_canvas_ctrl.draw_circle(c + Vector2(0, r * 0.25), r * 0.12, col)
		return
	match icon:
		"hand":
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.45, -r * 0.05), Vector2(r * 0.9, r * 0.72)), col, false, w)
			for fx in [-0.32, -0.1, 0.12, 0.34]:
				_canvas_ctrl.draw_line(c + Vector2(r * fx, -r * 0.05), c + Vector2(r * fx, -r * 0.72), col, w, true)
		"jar":
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.34, -r * 0.72), Vector2(r * 0.68, r * 0.24)), col, false, w)
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(-r * 0.50, -r * 0.42), Vector2(r * 1.0, r * 1.12)), col, false, w)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.46, r * 0.25), c + Vector2(r * 0.46, r * 0.25), col, w, true)
		"grain":
			_canvas_ctrl.draw_circle(c + Vector2(-r * 0.35, r * 0.25), r * 0.25, col)
			_canvas_ctrl.draw_circle(c + Vector2(r * 0.38, r * 0.18), r * 0.22, col)
			_canvas_ctrl.draw_circle(c + Vector2(0.0, -r * 0.35), r * 0.28, col)
		"spoon":
			_canvas_ctrl.draw_circle(c + Vector2(r * 0.35, -r * 0.38), r * 0.36, col)
			_canvas_ctrl.draw_line(c + Vector2(r * 0.1, -r * 0.12), c + Vector2(-r * 0.65, r * 0.65), col, w * 1.3, true)
		"trowel":
			var pts := PackedVector2Array([c + Vector2(0, -r * 0.75), c + Vector2(r * 0.52, r * 0.15), c + Vector2(-r * 0.52, r * 0.15), c + Vector2(0, -r * 0.75)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(0, r * 0.15), c + Vector2(0, r * 0.75), col, w * 1.2, true)
		"shovel":
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.55, -r * 0.55), c + Vector2(r * 0.25, r * 0.25), col, w * 1.2, true)
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(r * 0.05, r * 0.05), Vector2(r * 0.58, r * 0.58)), col, false, w)
		"bucket":
			var pts := PackedVector2Array([c + Vector2(-r * 0.6, -r * 0.25), c + Vector2(r * 0.6, -r * 0.25), c + Vector2(r * 0.42, r * 0.65), c + Vector2(-r * 0.42, r * 0.65), c + Vector2(-r * 0.6, -r * 0.25)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
			_canvas_ctrl.draw_arc(c + Vector2(0, -r * 0.25), r * 0.52, PI, TAU, 14, col, w, true)
		"wheelbarrow":
			_canvas_ctrl.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, -r * 0.35), c + Vector2(r * 0.55, -r * 0.35), c + Vector2(r * 0.35, r * 0.25), c + Vector2(-r * 0.4, r * 0.25)]), col, w, true)
			_canvas_ctrl.draw_circle(c + Vector2(r * 0.45, r * 0.5), r * 0.24, col)
		"bolt":
			var pts := PackedVector2Array([c + Vector2(r * 0.15, -r * 0.78), c + Vector2(-r * 0.42, r * 0.06), c + Vector2(r * 0.05, r * 0.06), c + Vector2(-r * 0.18, r * 0.78), c + Vector2(r * 0.46, -r * 0.12), c + Vector2(-r * 0.02, -r * 0.12), c + Vector2(r * 0.15, -r * 0.78)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
		"throw", "sling":
			_canvas_ctrl.draw_arc(c + Vector2(0, -r * 0.15), r * 0.52, 0.0, PI, 14, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(0, r * 0.37), c + Vector2(0, r * 0.78), col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.52, -r * 0.15), c + Vector2(-r * 0.52, -r * 0.68), col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(r * 0.52, -r * 0.15), c + Vector2(r * 0.52, -r * 0.68), col, w, true)
		"sieve":
			_canvas_ctrl.draw_arc(c + Vector2(0, -r * 0.1), r * 0.65, 0.0, PI, 16, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.68, -r * 0.1), c + Vector2(r * 0.68, -r * 0.1), col, w, true)
			for dx in [-0.25, 0.0, 0.25]:
				_canvas_ctrl.draw_circle(c + Vector2(r * dx, r * 0.22), r * 0.08, col)
		"gold", "gem":
			var pts := PackedVector2Array([c + Vector2(0, -r * 0.72), c + Vector2(r * 0.62, -r * 0.15), c + Vector2(0, r * 0.75), c + Vector2(-r * 0.62, -r * 0.15), c + Vector2(0, -r * 0.72)])
			_canvas_ctrl.draw_polyline(pts, col, w, true)
		"ant", "legs", "pack":
			_canvas_ctrl.draw_circle(c + Vector2(0, -r * 0.45), r * 0.22, col)
			_canvas_ctrl.draw_circle(c, r * 0.24, col)
			_canvas_ctrl.draw_circle(c + Vector2(0, r * 0.48), r * 0.28, col)
			for dy in [-0.12, 0.12]:
				_canvas_ctrl.draw_line(c + Vector2(-r * 0.62, r * (dy - 0.2)), c + Vector2(r * 0.62, r * (dy + 0.2)), col, w * 0.85, true)
		"mole", "claw":
			_canvas_ctrl.draw_arc(c + Vector2(0, r * 0.35), r * 0.62, PI, TAU, 16, col, w, true)
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.65, r * 0.35), c + Vector2(r * 0.65, r * 0.35), col, w, true)
			_canvas_ctrl.draw_circle(c + Vector2(-r * 0.22, r * 0.02), r * 0.09, col)
			_canvas_ctrl.draw_circle(c + Vector2(r * 0.22, r * 0.02), r * 0.09, col)
		"brush":
			_canvas_ctrl.draw_line(c + Vector2(-r * 0.55, r * 0.55), c + Vector2(r * 0.25, -r * 0.25), col, w * 1.2, true)
			_canvas_ctrl.draw_rect(Rect2(c + Vector2(r * 0.1, -r * 0.68), Vector2(r * 0.55, r * 0.55)), col, false, w)
		"radar":
			_canvas_ctrl.draw_arc(c, r * 0.65, 0.0, TAU, 20, col, w, true)
			_canvas_ctrl.draw_arc(c, r * 0.35, 0.0, TAU, 16, col, w * 0.85, true)
			_canvas_ctrl.draw_line(c, c + Vector2(r * 0.48, -r * 0.48), col, w, true)
		_:
			_canvas_ctrl.draw_arc(c, r * 0.52, 0.0, TAU, 18, col, w, true)
			_canvas_ctrl.draw_circle(c, r * 0.16, col)


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_dragging = true
			_drag_moved = false
			_drag_start_pos = event.position
			_last_drag_pos = event.position
		else:
			if _dragging and not _drag_moved:
				_try_select_at(event.position)
			_dragging = false
		_canvas_ctrl.accept_event()
	elif event is InputEventScreenDrag and _dragging:
		if event.position.distance_to(_drag_start_pos) > TAP_SLOP_PX:
			_drag_moved = true
		var delta: Vector2 = event.position - _last_drag_pos
		_pan += delta
		_pan = _pan.clamp(Vector2(-780, -980), Vector2(780, 980))
		_last_drag_pos = event.position
		_canvas_ctrl.queue_redraw()
		_canvas_ctrl.accept_event()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom = clampf(_zoom * 1.12, 0.55, 1.50)
			_canvas_ctrl.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom = clampf(_zoom * 0.88, 0.55, 1.50)
			_canvas_ctrl.queue_redraw()


func _try_select_at(pos: Vector2) -> void:
	var best_id := ""
	var best_d := NODE_HALF * 1.75 * _zoom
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
	_info_name.text = tr(str(n["name_key"]))
	_info_lv.text = tr("TREE_LV") % [cur, mx]
	_info_desc.text = tr(str(n["desc_key"]))

	if cur < mx:
		var diff_txt := _state.preview_before_after(_selected_id)
		_info_diff.text = diff_txt
		_info_diff.get_parent().visible = not diff_txt.is_empty()
	else:
		_info_diff.get_parent().visible = false

	if _state.is_maxed(_selected_id):
		_buy_btn.text = tr("TREE_MAXED")
		_buy_btn.disabled = true
		_buy_btn.add_theme_stylebox_override("disabled", _pill("#322923", 24))
		_buy_btn.add_theme_color_override("font_disabled_color", Color("#8F8275"))
	elif not _state.is_unlocked(_selected_id):
		var pname := tr(str(_state.nodes_by_id[str(n["parent"])]["name_key"]))
		_buy_btn.text = tr("TREE_LOCKED") % pname
		_buy_btn.disabled = true
		_buy_btn.add_theme_stylebox_override("disabled", _pill("#261F1A", 24))
		_buy_btn.add_theme_color_override("font_disabled_color", Color("#7C7064"))
	else:
		var cost := _state.cost_of(_selected_id)
		_buy_btn.text = tr("TREE_BUY") % FondoGameState.format_int(cost)
		var can := _state.can_buy(_selected_id)
		_buy_btn.disabled = not can
		if can:
			_buy_btn.add_theme_stylebox_override("normal", _pill("#F0AD52", 26))
			_buy_btn.add_theme_stylebox_override("pressed", _pill("#D9943A", 26))
			_buy_btn.add_theme_color_override("font_color", Color("#221406"))
		else:
			_buy_btn.add_theme_stylebox_override("disabled", _pill("#322923", 24))
			_buy_btn.add_theme_color_override("font_disabled_color", Color("#988B7D"))


func _on_buy_pressed() -> void:
	if _state.buy(_selected_id):
		purchased.emit(_selected_id)
		refresh()
