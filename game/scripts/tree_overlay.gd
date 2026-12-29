extends Control
class_name FondoTreeOverlay

signal closed
signal purchased(node_id: String)

var _state: FondoGameState
var _theme_cfg: Dictionary = {}
var _selected_id: String = "mano"

# Pan & zoom state for the tree canvas
var _canvas_ctrl: Control
var _pan: Vector2 = Vector2.ZERO
var _zoom: float = 1.0
var _dragging: bool = false
var _drag_moved: bool = false
var _last_drag_pos: Vector2 = Vector2.ZERO

# UI refs
var _coins_label: Label
var _info_name: Label
var _info_lv: Label
var _info_desc: Label
var _info_diff: Label
var _buy_btn: Button

const CELL_X := 165.0
const CELL_Y := 148.0
const NODE_R := 42.0


func setup(state: FondoGameState, theme_cfg: Dictionary, top_pad: float, bot_pad: float) -> void:
	_state = state
	_theme_cfg = theme_cfg
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var bg := ColorRect.new()
	bg.color = Color("#181310")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_top = top_pad
	vbox.offset_bottom = -bot_pad
	vbox.offset_left = 18
	vbox.offset_right = -18
	vbox.add_theme_constant_override("separation", 12)
	add_child(vbox)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = tr("TREE_TITLE")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(str(theme_cfg.get("text_primary", "#F7EFE6"))))
	hdr.add_child(title)

	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 32)
	_coins_label.add_theme_color_override("font_color", Color(str(theme_cfg.get("primary", "#F0AD52"))))
	hdr.add_child(_coins_label)

	var close_btn := Button.new()
	close_btn.text = tr("TREE_CLOSE")
	close_btn.custom_minimum_size = Vector2(130, 72)
	close_btn.add_theme_font_size_override("font_size", 26)
	close_btn.add_theme_stylebox_override("normal", _pill("#3A3028", 20))
	close_btn.add_theme_stylebox_override("pressed", _pill("#493C32", 20))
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
	map_frame.add_theme_stylebox_override("panel", _pill("#201A16", 26))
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
		zb.add_theme_stylebox_override("normal", _pill("#3A3028CC", 18))
		zb.add_theme_color_override("font_color", Color("#F7EFE6"))
		var fac: float = pair[1]
		zb.pressed.connect(func():
			_zoom = clampf(_zoom * fac, 0.55, 1.55)
			_canvas_ctrl.queue_redraw()
		)
		zbox.add_child(zb)

	# Bottom Info Card (Material 3 Expressive)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _pill("#2D251F", 28))
	vbox.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	card.add_child(cv)

	var row1 := HBoxContainer.new()
	cv.add_child(row1)

	_info_name = Label.new()
	_info_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_name.add_theme_font_size_override("font_size", 30)
	_info_name.add_theme_color_override("font_color", Color("#F7EFE6"))
	row1.add_child(_info_name)

	_info_lv = Label.new()
	_info_lv.add_theme_font_size_override("font_size", 24)
	_info_lv.add_theme_color_override("font_color", Color("#C5B6A6"))
	row1.add_child(_info_lv)

	_info_desc = Label.new()
	_info_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_desc.add_theme_font_size_override("font_size", 24)
	_info_desc.add_theme_color_override("font_color", Color("#C5B6A6"))
	cv.add_child(_info_desc)

	_info_diff = Label.new()
	_info_diff.add_theme_font_size_override("font_size", 26)
	_info_diff.add_theme_color_override("font_color", Color("#F0AD52"))
	cv.add_child(_info_diff)

	_buy_btn = Button.new()
	_buy_btn.custom_minimum_size = Vector2(0, 86)
	_buy_btn.add_theme_font_size_override("font_size", 28)
	_buy_btn.pressed.connect(_on_buy_pressed)
	cv.add_child(_buy_btn)


func _pill(hex: String, radius: int) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(hex)
	st.set_corner_radius_all(radius)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	return st


func open_tree() -> void:
	visible = true
	if _pan == Vector2.ZERO:
		_pan = Vector2(0.0, 40.0)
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


func _draw_tree() -> void:
	if _state == null:
		return
	var font := ThemeDB.fallback_font
	# Subtle dot grid background
	var step := 44.0 * _zoom
	var sz := _canvas_ctrl.size
	var ox := fmod(_pan.x + sz.x * 0.5, step)
	var oy := fmod(_pan.y + sz.y * 0.5, step)
	var gx := ox
	while gx < sz.x:
		var gy := oy
		while gy < sz.y:
			_canvas_ctrl.draw_circle(Vector2(gx, gy), 2.0, Color("#332A23"))
			gy += step
		gx += step

	# Draw branch edges first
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
		var col := Color(b_hex) if owned else (Color(b_hex, 0.42) if unl else Color("#3E342C", 0.5))
		var width := (8.0 if owned else 4.5) * _zoom
		_canvas_ctrl.draw_line(p0, p1, col, width, true)

	# Draw nodes
	for n in _state.nodes:
		var nid := str(n["id"])
		var pos := _node_screen_pos(n)
		var r := NODE_R * _zoom
		var b_hex := str(_state.branches.get(str(n["branch"]), {}).get("color", "#F0AD52"))
		var bcol := Color(b_hex)
		var cur_lv := _state.lv(nid)
		var max_lv := int(n["max_level"])
		var unl := _state.is_unlocked(nid)
		var aff := _state.can_buy(nid)

		var fill := Color("#2D251F")
		var border := Color("#4C3F35")
		var fg := Color("#9E9082")
		if aff:
			fill = bcol
			border = Color("#FFF4E0")
			fg = Color("#221608")
		elif cur_lv >= max_lv:
			fill = Color("#3D3228")
			border = bcol
			fg = bcol
		elif cur_lv > 0:
			fill = Color("#342A22")
			border = bcol
			fg = bcol
		elif unl:
			fill = Color("#29221C")
			border = Color(b_hex, 0.55)
			fg = Color("#E5D8CA")
		else:
			fill = Color("#221C18", 0.72)
			border = Color("#3A312A", 0.65)
			fg = Color("#6E6257")

		if nid == _selected_id:
			_canvas_ctrl.draw_circle(pos, r + 8.0 * _zoom, Color(bcol, 0.35))
		_canvas_ctrl.draw_circle(pos, r + 3.0 * _zoom, border)
		_canvas_ctrl.draw_circle(pos, r, fill)

		# Node short glyph/initial
		var glyph := _icon_glyph(str(n.get("icon", "")))
		var fsize := maxi(14, int(round(26.0 * _zoom)))
		var tsize := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		_canvas_ctrl.draw_string(font, pos + Vector2(-tsize.x * 0.5, fsize * 0.35), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, fg)

		# Level badge below node
		var lv_txt := "%d/%d" % [cur_lv, max_lv] if max_lv > 1 else ("✓" if cur_lv > 0 else "")
		if not lv_txt.is_empty():
			var bsize := maxi(12, int(round(16.0 * _zoom)))
			var lsz := font.get_string_size(lv_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, bsize)
			var bp := pos + Vector2(0, r + 10.0 * _zoom)
			_canvas_ctrl.draw_rect(Rect2(bp - Vector2(lsz.x * 0.5 + 8, bsize * 0.75), Vector2(lsz.x + 16, bsize + 6)), Color("#14100D", 0.9), true)
			_canvas_ctrl.draw_string(font, bp + Vector2(-lsz.x * 0.5, bsize * 0.2), lv_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, bsize, Color("#F7EFE6"))


func _icon_glyph(icon: String) -> String:
	match icon:
		"hand": return "✋"
		"grain": return "✦"
		"spoon": return "🥄"
		"trowel": return "▲"
		"shovel": return "⛏"
		"bucket": return "🪣"
		"wheelbarrow": return "⛟"
		"grip": return "⇕"
		"bolt": return "⚡"
		"throw": return "⤴"
		"sling": return "➹"
		"series": return "×3"
		"sieve": return "⊞"
		"gold": return "★"
		"gem": return "◆"
		"ant": return "🐜"
		"legs": return "»"
		"pack": return "🎒"
		"mole": return "🐾"
		"claw": return "⫯"
		"conveyor": return "⇉"
		"pump": return "◎"
		"excavator": return "⚙"
		"brush": return "✎"
		"radar": return "◉"
		"clover": return "♣"
	return "●"


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_dragging = true
			_drag_moved = false
			_last_drag_pos = event.position
		else:
			if not _drag_moved:
				_try_select_at(event.position)
			_dragging = false
	elif event is InputEventScreenDrag and _dragging:
		var delta: Vector2 = event.position - _last_drag_pos
		if delta.length() > 4.0:
			_drag_moved = true
		_pan += delta
		_pan = _pan.clamp(Vector2(-750, -950), Vector2(750, 950))
		_last_drag_pos = event.position
		_canvas_ctrl.queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom = clampf(_zoom * 1.12, 0.55, 1.55)
			_canvas_ctrl.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom = clampf(_zoom * 0.88, 0.55, 1.55)
			_canvas_ctrl.queue_redraw()


func _try_select_at(pos: Vector2) -> void:
	var best_id := ""
	var best_d := (NODE_R * 1.35 * _zoom)
	for n in _state.nodes:
		var d := pos.distance_to(_node_screen_pos(n))
		if d < best_d:
			best_d = d
			best_id = str(n["id"])
	if not best_id.is_empty():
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
		_info_diff.text = _state.preview_before_after(_selected_id)
		_info_diff.visible = not _info_diff.text.is_empty()
	else:
		_info_diff.visible = false

	if _state.is_maxed(_selected_id):
		_buy_btn.text = tr("TREE_MAXED")
		_buy_btn.disabled = true
		_buy_btn.add_theme_stylebox_override("disabled", _pill("#3A3028", 20))
		_buy_btn.add_theme_color_override("font_disabled_color", Color("#9E9082"))
	elif not _state.is_unlocked(_selected_id):
		var pname := tr(str(_state.nodes_by_id[str(n["parent"])]["name_key"]))
		_buy_btn.text = tr("TREE_LOCKED") % pname
		_buy_btn.disabled = true
		_buy_btn.add_theme_stylebox_override("disabled", _pill("#261F1A", 20))
		_buy_btn.add_theme_color_override("font_disabled_color", Color("#8A7C6E"))
	else:
		var cost := _state.cost_of(_selected_id)
		_buy_btn.text = tr("TREE_BUY") % FondoGameState.format_int(cost)
		var can := _state.can_buy(_selected_id)
		_buy_btn.disabled = not can
		if can:
			_buy_btn.add_theme_stylebox_override("normal", _pill("#F0AD52", 20))
			_buy_btn.add_theme_stylebox_override("pressed", _pill("#D9943A", 20))
			_buy_btn.add_theme_color_override("font_color", Color("#261706"))
		else:
			_buy_btn.add_theme_stylebox_override("disabled", _pill("#3A3028", 20))
			_buy_btn.add_theme_color_override("font_disabled_color", Color("#9E9082"))


func _on_buy_pressed() -> void:
	if _state.buy(_selected_id):
		purchased.emit(_selected_id)
		refresh()
