extends Control
class_name FondoEndingParallax

## Multi-layer illustrated parallax story player for FONDO.
## Plays BOTH:
##   - play_lore(): 3-slide parallax Lore Intro telling the myth of the Buried Pyramid & 8-fragment Solar Seal.
##   - play_ending(): 3-slide parallax Ending sequence when inserting the assembled Relic into the Pyramid.
## Uses Ken-Burns camera motion + live phone tilt/drag parallax + drifting golden sunbeams + 2-depth dust motes.

signal finished(chapter: String)

var _chapter: String = "lore"
var _slides: Array = []
var _slide_idx: int = 0
var _prev_slide_idx: int = -1
var _slide_t: float = 0.0
var _ui_font: Font
var _canvas_ctrl: Control
var _chapter_lbl: Label
var _caption_lbl: Label
var _next_btn: Button
var _skip_btn: Button
var _dust_mid: Array = []
var _dust_fg: Array = []
var _tilt_offset: Vector2 = Vector2.ZERO
var _drag_offset: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _last_drag: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()

const SLIDE_DUR := 7.5


func setup(top_pad: float, bot_pad: float) -> void:
	_rng.randomize()
	_ui_font = load("res://assets/fonts/Fredoka.ttf") as Font
	if _ui_font == null:
		_ui_font = ThemeDB.fallback_font

	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	for _i in range(36):
		_dust_mid.append({
			"x": _rng.randf(),
			"y": _rng.randf(),
			"spd": _rng.randf_range(0.015, 0.045),
			"r": _rng.randf_range(2.2, 4.5),
			"phase": _rng.randf_range(0.0, TAU),
		})
	for _i in range(22):
		_dust_fg.append({
			"x": _rng.randf(),
			"y": _rng.randf(),
			"spd": _rng.randf_range(0.045, 0.095),
			"r": _rng.randf_range(4.5, 9.5),
			"phase": _rng.randf_range(0.0, TAU),
		})

	_canvas_ctrl = Control.new()
	_canvas_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas_ctrl.draw.connect(_draw_parallax)
	_canvas_ctrl.gui_input.connect(_on_canvas_input)
	add_child(_canvas_ctrl)

	# Top bar: Chapter pill + Salta button
	var top_bar := HBoxContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 28
	top_bar.offset_right = -28
	top_bar.offset_top = top_pad + 6
	top_bar.offset_bottom = top_pad + 86
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_bar)

	var ch_pill := PanelContainer.new()
	ch_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch_pill.add_theme_stylebox_override("panel", _pill("#1C140DD8", 24, "#C7965888", 2, 18, 18, 10, 10))
	top_bar.add_child(ch_pill)

	_chapter_lbl = Label.new()
	_chapter_lbl.add_theme_font_size_override("font_size", 22)
	_chapter_lbl.add_theme_color_override("font_color", Color("#F9D896"))
	ch_pill.add_child(_chapter_lbl)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(sp)

	_skip_btn = Button.new()
	_skip_btn.text = tr("STORY_SKIP")
	_skip_btn.custom_minimum_size = Vector2(130, 66)
	_skip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skip_btn.add_theme_font_size_override("font_size", 23)
	_skip_btn.add_theme_stylebox_override("normal", _pill("#261C14D8", 28, "#7D624588", 1))
	_skip_btn.add_theme_stylebox_override("pressed", _pill("#3F3023EE", 28, "#C79658", 1))
	_skip_btn.add_theme_color_override("font_color", Color("#EFE2D2"))
	_skip_btn.pressed.connect(_finish_now)
	top_bar.add_child(_skip_btn)

	# Bottom Glass Narrative Card
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _pill("#17100BEC", 34, "#D9A96C99", 2, 28, 28, 24, 24))
	card.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	card.offset_left = 26
	card.offset_right = -26
	card.offset_top = -(bot_pad + 356)
	card.offset_bottom = -bot_pad
	add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	card.add_child(vb)

	_caption_lbl = Label.new()
	_caption_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_caption_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption_lbl.add_theme_font_size_override("font_size", 27)
	_caption_lbl.add_theme_color_override("font_color", Color("#FFF6EB"))
	vb.add_child(_caption_lbl)

	_next_btn = Button.new()
	_next_btn.custom_minimum_size = Vector2(0, 90)
	_next_btn.add_theme_font_size_override("font_size", 29)
	_next_btn.add_theme_stylebox_override("normal", _pill("#F6B452", 32, "#FFE5A8", 2))
	_next_btn.add_theme_stylebox_override("pressed", _pill("#DC9638", 32, "#F5BE69", 2))
	_next_btn.add_theme_color_override("font_color", Color("#261505"))
	_next_btn.pressed.connect(_on_next)
	vb.add_child(_next_btn)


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


func play_lore() -> void:
	_chapter = "lore"
	var t_storm := load("res://assets/textures/lore_2.jpg") as Texture2D
	var t_pyr := load("res://assets/textures/ending_1.jpg") as Texture2D
	var t_seal := load("res://assets/textures/ending_2.jpg") as Texture2D
	_slides = [
		{ "tex": t_pyr,   "key": "LORE_SLIDE_1", "s0": 1.18, "s1": 1.06, "p0": Vector2(0.0, -50.0), "p1": Vector2(0.0, 28.0) },
		{ "tex": t_storm, "key": "LORE_SLIDE_2", "s0": 1.06, "s1": 1.22, "p0": Vector2(-18.0, 20.0), "p1": Vector2(18.0, -55.0) },
		{ "tex": t_seal,  "key": "LORE_SLIDE_3", "s0": 1.16, "s1": 1.05, "p0": Vector2(16.0, 35.0), "p1": Vector2(-12.0, -25.0) },
	]
	_chapter_lbl.text = tr("LORE_TITLE")
	_start_playback()


func play_ending() -> void:
	_chapter = "ending"
	var t1 := load("res://assets/textures/ending_1.jpg") as Texture2D
	var t2 := load("res://assets/textures/ending_2.jpg") as Texture2D
	var t3 := load("res://assets/textures/ending_3.jpg") as Texture2D
	_slides = [
		{ "tex": t1, "key": "END_1", "s0": 1.05, "s1": 1.18, "p0": Vector2(0.0, 25.0), "p1": Vector2(0.0, -50.0) },
		{ "tex": t2, "key": "END_2", "s0": 1.06, "s1": 1.20, "p0": Vector2(-16.0, 15.0), "p1": Vector2(20.0, -30.0) },
		{ "tex": t3, "key": "END_3", "s0": 1.05, "s1": 1.18, "p0": Vector2(0.0, 30.0), "p1": Vector2(0.0, -60.0) },
	]
	_chapter_lbl.text = tr("END_CHAPTER_TITLE")
	_start_playback()


func _start_playback() -> void:
	visible = true
	_slide_idx = 0
	_prev_slide_idx = -1
	_slide_t = 0.0
	_drag_offset = Vector2.ZERO
	_dragging = false
	_refresh_caption()


func _refresh_caption() -> void:
	if _slides.is_empty():
		return
	var s: Dictionary = _slides[_slide_idx]
	_caption_lbl.text = tr(str(s["key"]))
	if _slide_idx >= _slides.size() - 1:
		_next_btn.text = tr("LORE_START") if _chapter == "lore" else tr("END_FREE_MODE")
	else:
		_next_btn.text = tr("STORY_NEXT")


func _on_next() -> void:
	if _slide_idx < _slides.size() - 1:
		_prev_slide_idx = _slide_idx
		_slide_idx += 1
		_slide_t = 0.0
		_refresh_caption()
	else:
		_finish_now()


func _finish_now() -> void:
	visible = false
	_dragging = false
	finished.emit(_chapter)


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_dragging = event.pressed
		_last_drag = event.position
	elif event is InputEventScreenDrag and _dragging:
		var d: Vector2 = event.position - _last_drag
		_drag_offset = (_drag_offset + d * 0.25).clamp(Vector2(-45.0, -35.0), Vector2(45.0, 35.0))
		_last_drag = event.position


func _process(delta: float) -> void:
	if not visible or _slides.is_empty():
		return
	var dt := minf(delta, 0.05)
	_slide_t += dt

	# Live gyroscope/gravity tilt parallax on mobile + spring return on drag
	var g := Input.get_gravity()
	if g.length() < 0.1:
		g = Input.get_accelerometer()
	var target_tilt := Vector2(clampf(g.x * 3.8, -32.0, 32.0), clampf((-g.y - 7.0) * 2.4, -22.0, 22.0)) if g.length() > 0.5 else Vector2.ZERO
	_tilt_offset = _tilt_offset.lerp(target_tilt, minf(1.0, dt * 4.5))
	if not _dragging:
		_drag_offset = _drag_offset.lerp(Vector2.ZERO, minf(1.0, dt * 3.0))

	for d in _dust_mid:
		d["y"] = fmod(float(d["y"]) - float(d["spd"]) * dt + 1.0, 1.0)
	for d in _dust_fg:
		d["y"] = fmod(float(d["y"]) - float(d["spd"]) * dt + 1.0, 1.0)

	if _slide_t >= SLIDE_DUR and _slide_idx < _slides.size() - 1:
		_prev_slide_idx = _slide_idx
		_slide_idx += 1
		_slide_t = 0.0
		_refresh_caption()
	_canvas_ctrl.queue_redraw()


func _draw_slide(idx: int, alpha: float, frac: float, parallax_shift: Vector2) -> void:
	if idx < 0 or idx >= _slides.size():
		return
	var sz := _canvas_ctrl.size
	var s: Dictionary = _slides[idx]
	var tex: Texture2D = s["tex"]
	if tex == null:
		return
	var sc := lerpf(float(s["s0"]), float(s["s1"]), frac)
	var pan: Vector2 = (s["p0"] as Vector2).lerp(s["p1"] as Vector2, frac) + parallax_shift
	var tex_aspect := float(tex.get_width()) / maxf(1.0, float(tex.get_height()))
	var vp_aspect := sz.x / maxf(1.0, sz.y)
	var draw_sz := sz
	if tex_aspect > vp_aspect:
		draw_sz = Vector2(sz.y * tex_aspect, sz.y)
	else:
		draw_sz = Vector2(sz.x, sz.x / maxf(0.01, tex_aspect))
	draw_sz *= sc
	var origin := (sz - draw_sz) * 0.5 + pan
	_canvas_ctrl.draw_texture_rect(tex, Rect2(origin, draw_sz), false, Color(1.0, 1.0, 1.0, alpha))


func _draw_parallax() -> void:
	var sz := _canvas_ctrl.size
	_canvas_ctrl.draw_rect(Rect2(Vector2.ZERO, sz), Color("#0E0906"), true)
	if _slides.is_empty():
		return

	var frac := clampf(_slide_t / SLIDE_DUR, 0.0, 1.0)
	var pshift := _tilt_offset + _drag_offset
	var fade := clampf(_slide_t / 0.85, 0.0, 1.0)

	# Layer 1: Background painted artwork with smooth crossfade & parallax drift
	if _prev_slide_idx >= 0 and fade < 1.0:
		_draw_slide(_prev_slide_idx, 1.0 - fade, 1.0, pshift * 0.65)
	_draw_slide(_slide_idx, fade, frac, pshift * 0.65)

	# Layer 2: Midground diagonal golden sunbeams shifting at 1.6x parallax speed
	for b in range(3):
		var bx := sz.x * (0.20 + float(b) * 0.30) + pshift.x * 1.6 + sin(_slide_t * 0.4 + float(b)) * 28.0
		var poly := PackedVector2Array([
			Vector2(bx - 60.0, -40.0),
			Vector2(bx + 110.0, -40.0),
			Vector2(bx - 160.0, sz.y + 40.0),
			Vector2(bx - 330.0, sz.y + 40.0),
		])
		_canvas_ctrl.draw_colored_polygon(poly, Color("#FFE29C", 0.055))

	# Layer 3: Midground floating golden dust (2.2x parallax)
	for d in _dust_mid:
		var px := float(d["x"]) * sz.x + sin(_slide_t * 1.1 + float(d["phase"])) * 16.0 + pshift.x * 2.2
		var py := float(d["y"]) * sz.y + pshift.y * 1.8
		_canvas_ctrl.draw_circle(Vector2(px, py), float(d["r"]), Color("#FFE08A", 0.42))

	# Layer 4: Foreground bokeh sand/gold motes (3.6x parallax)
	for d in _dust_fg:
		var px := float(d["x"]) * sz.x + cos(_slide_t * 1.5 + float(d["phase"])) * 24.0 + pshift.x * 3.6
		var py := float(d["y"]) * sz.y + pshift.y * 3.0
		var r := float(d["r"])
		_canvas_ctrl.draw_circle(Vector2(px, py), r * 1.9, Color("#F5B85C", 0.14))
		_canvas_ctrl.draw_circle(Vector2(px, py), r, Color("#FFF0B8", 0.52))

	# Slide progress dots centered above the narrative card
	var dot_y := sz.y - 432.0
	var n := _slides.size()
	for i in range(n):
		var dx := sz.x * 0.5 + (float(i) - float(n - 1) * 0.5) * 30.0
		var active := (i == _slide_idx)
		_canvas_ctrl.draw_circle(Vector2(dx, dot_y), 8.5 if active else 5.5, Color("#F6B452") if active else Color("#7A6756", 0.7))
