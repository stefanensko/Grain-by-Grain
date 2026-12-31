extends Control
class_name FondoEndingParallax

## Dedicated full-screen multi-layer illustrated parallax story player for FONDO:
## - Mounted on its own dedicated CanvasLayer with explicit set_anchors_and_offsets_preset(PRESET_FULL_RECT).
## - Plays BOTH play_lore() (3-slide parallax Lore Intro) and play_ending() (3-slide Pyramid Finale).
## - MarginContainer + VBoxContainer overlay guarantees Top Chapter/Salta bar and Bottom Narrative Card
##   stay 100% inside safe screen bounds on every phone resolution with zero off-screen clipping.

signal finished(chapter: String)

var _chapter: String = "lore"
var _slides: Array = []
var _slide_idx: int = 0
var _prev_slide_idx: int = -1
var _slide_t: float = 0.0
var _ui_font: Font
var _canvas_ctrl: Control
var _dots_ctrl: Control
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


static func _fill_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH


func setup(top_pad: float, bot_pad: float) -> void:
	_rng.randomize()
	_ui_font = load("res://assets/fonts/Fredoka.ttf") as Font
	if _ui_font == null:
		_ui_font = ThemeDB.fallback_font

	_fill_rect(self)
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

	# Full-bleed parallax illustration & particle canvas
	_canvas_ctrl = Control.new()
	_fill_rect(_canvas_ctrl)
	_canvas_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas_ctrl.draw.connect(_draw_parallax)
	_canvas_ctrl.gui_input.connect(_on_canvas_input)
	add_child(_canvas_ctrl)

	# Safe-area MarginContainer -> VBoxContainer so top & bottom UI NEVER go off-screen!
	var safe_margin := MarginContainer.new()
	_fill_rect(safe_margin)
	safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_margin.add_theme_constant_override("margin_left", 26)
	safe_margin.add_theme_constant_override("margin_right", 26)
	safe_margin.add_theme_constant_override("margin_top", int(top_pad + 12.0))
	safe_margin.add_theme_constant_override("margin_bottom", int(bot_pad + 16.0))
	add_child(safe_margin)

	var page_vbox := VBoxContainer.new()
	page_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_vbox.add_theme_constant_override("separation", 14)
	safe_margin.add_child(page_vbox)

	# 1. Top bar: Chapter pill + Salta button
	var top_bar := HBoxContainer.new()
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_vbox.add_child(top_bar)

	var ch_pill := PanelContainer.new()
	ch_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch_pill.add_theme_stylebox_override("panel", FondoUI.plate_dark(14, 20, 10))
	top_bar.add_child(ch_pill)

	_chapter_lbl = Label.new()
	_chapter_lbl.add_theme_font_size_override("font_size", 24)
	_chapter_lbl.add_theme_color_override("font_color", Color("#F9D896"))
	ch_pill.add_child(_chapter_lbl)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(sp)

	_skip_btn = Button.new()
	_skip_btn.text = tr("STORY_SKIP")
	_skip_btn.custom_minimum_size = Vector2(154, 72)
	_skip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skip_btn.add_theme_font_size_override("font_size", 25)
	FondoUI.apply_bronze_button(_skip_btn, 14, 20, 10)
	_skip_btn.pressed.connect(_finish_now)
	top_bar.add_child(_skip_btn)

	# 2. Open middle viewport spacer so the parallax illustrations fill the screen unobstructed
	var mid_spacer := Control.new()
	mid_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_vbox.add_child(mid_spacer)

	# 3. Slide progress dots bar
	_dots_ctrl = Control.new()
	_dots_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dots_ctrl.custom_minimum_size = Vector2(0, 28)
	_dots_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots_ctrl.draw.connect(_draw_dots)
	page_vbox.add_child(_dots_ctrl)

	# 4. Bottom Sculpted Stone Narrative Card
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", FondoUI.plate_dark(20, 28, 24))
	page_vbox.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	card.add_child(vb)

	_caption_lbl = Label.new()
	_caption_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption_lbl.custom_minimum_size = Vector2(0, 132)
	_caption_lbl.add_theme_font_size_override("font_size", 26)
	_caption_lbl.add_theme_color_override("font_color", Color("#FAF0E1"))
	vb.add_child(_caption_lbl)

	_next_btn = Button.new()
	_next_btn.custom_minimum_size = Vector2(0, 94)
	_next_btn.add_theme_font_size_override("font_size", 30)
	FondoUI.apply_gold_button(_next_btn, 18)
	_next_btn.pressed.connect(_on_next)
	vb.add_child(_next_btn)


func play_lore() -> void:
	_chapter = "lore"
	var t_storm := load("res://assets/textures/lore_2.jpg") as Texture2D
	var t_pyr := load("res://assets/textures/ending_1.jpg") as Texture2D
	var t_seal := load("res://assets/textures/ending_2.jpg") as Texture2D
	_slides = [
		{ "tex": t_pyr,   "key": "LORE_SLIDE_1", "s0": 1.18, "s1": 1.06, "p0": Vector2(0.0, -50.0), "p1": Vector2(0.0, 28.0), "seal_crest": false },
		{ "tex": t_storm, "key": "LORE_SLIDE_2", "s0": 1.06, "s1": 1.22, "p0": Vector2(-18.0, 20.0), "p1": Vector2(18.0, -55.0), "seal_crest": false },
		{ "tex": t_seal,  "key": "LORE_SLIDE_3", "s0": 1.16, "s1": 1.05, "p0": Vector2(16.0, 35.0), "p1": Vector2(-12.0, -25.0), "seal_crest": false },
	]
	_chapter_lbl.text = tr("LORE_TITLE")
	_start_playback()


func play_ending() -> void:
	_chapter = "ending"
	var t1 := load("res://assets/textures/ending_1.jpg") as Texture2D
	var t2 := load("res://assets/textures/ending_2.jpg") as Texture2D
	var t3 := load("res://assets/textures/ending_3.jpg") as Texture2D
	_slides = [
		{ "tex": t1, "key": "END_1", "s0": 1.05, "s1": 1.18, "p0": Vector2(0.0, 25.0), "p1": Vector2(0.0, -50.0), "seal_crest": false },
		{ "tex": t2, "key": "END_2", "s0": 1.06, "s1": 1.20, "p0": Vector2(-16.0, 15.0), "p1": Vector2(20.0, -30.0), "seal_crest": false },
		{ "tex": t3, "key": "END_3", "s0": 1.05, "s1": 1.18, "p0": Vector2(0.0, 30.0), "p1": Vector2(0.0, -60.0), "seal_crest": false },
		{ "tex": t3, "key": "END_4", "s0": 1.18, "s1": 1.06, "p0": Vector2(-14.0, -40.0), "p1": Vector2(14.0, 20.0), "seal_crest": true },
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
	if _dots_ctrl:
		_dots_ctrl.queue_redraw()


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


func _draw_dots() -> void:
	var sz := _dots_ctrl.size
	var n := _slides.size()
	for i in range(n):
		var dx := sz.x * 0.5 + (float(i) - float(n - 1) * 0.5) * 34.0
		var active := (i == _slide_idx)
		if active:
			var pill := StyleBoxFlat.new()
			pill.bg_color = Color("#F6B452")
			pill.set_corner_radius_all(8)
			_dots_ctrl.draw_style_box(pill, Rect2(dx - 15.0, sz.y * 0.5 - 7.0, 30.0, 14.0))
		else:
			_dots_ctrl.draw_circle(Vector2(dx, sz.y * 0.5), 6.0, Color("#B59E88", 0.72))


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
	var fade := 1.0 if _prev_slide_idx < 0 else clampf(_slide_t / 0.85, 0.0, 1.0)

	# Layer 1: Full-bleed background painted artwork with smooth crossfade & parallax drift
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
		_canvas_ctrl.draw_colored_polygon(poly, Color("#FFE29C", 0.06))

	# Layer 3: Midground floating golden dust (2.2x parallax)
	for d in _dust_mid:
		var px := float(d["x"]) * sz.x + sin(_slide_t * 1.1 + float(d["phase"])) * 16.0 + pshift.x * 2.2
		var py := float(d["y"]) * sz.y + pshift.y * 1.8
		_canvas_ctrl.draw_circle(Vector2(px, py), float(d["r"]), Color("#FFE08A", 0.45))

	# Layer 3.5: Epilogue Completed Solar Seal floating in golden parallax (Slide 4 Finale!)
	if bool(_slides[_slide_idx].get("seal_crest", false)):
		var sc_pos := Vector2(sz.x * 0.5, sz.y * 0.42) + pshift * 2.4 + Vector2(0.0, sin(_slide_t * 1.8) * 14.0)
		var sr := 165.0
		_canvas_ctrl.draw_circle(sc_pos, sr * 1.45, Color("#FFD66B", 0.14 * fade))
		_canvas_ctrl.draw_circle(sc_pos, sr * 1.15, Color("#FFE294", 0.22 * fade))
		_canvas_ctrl.draw_circle(sc_pos, sr, Color("#2A1B0E", 0.88 * fade))
		for k in range(8):
			var a0 := -PI * 0.5 + float(k) * (TAU / 8.0) + 0.05
			var a1 := -PI * 0.5 + float(k + 1) * (TAU / 8.0) - 0.05
			var wpts := PackedVector2Array()
			for step_i in range(7):
				var a := lerpf(a0, a1, float(step_i) / 6.0)
				wpts.append(sc_pos + Vector2(cos(a), sin(a)) * (sr * 0.90))
			for step_i in range(6, -1, -1):
				var a := lerpf(a0, a1, float(step_i) / 6.0)
				wpts.append(sc_pos + Vector2(cos(a), sin(a)) * (sr * 0.36))
			_canvas_ctrl.draw_colored_polygon(wpts, Color("#F5B84B", 0.96 * fade))
		_canvas_ctrl.draw_arc(sc_pos, sr, 0.0, TAU, 48, Color("#FFF4C2", 0.95 * fade), 5.0, true)
		_canvas_ctrl.draw_circle(sc_pos, sr * 0.34, Color("#FFF0B8", 0.95 * fade))
		var g_txt := "★"
		var gsz := _ui_font.get_string_size(g_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 56)
		_canvas_ctrl.draw_string(_ui_font, sc_pos + Vector2(-gsz.x * 0.5, 20.0), g_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, Color("#3A2006", fade))

	# Layer 4: Foreground bokeh sand/gold motes (3.6x parallax)
	for d in _dust_fg:
		var px := float(d["x"]) * sz.x + cos(_slide_t * 1.5 + float(d["phase"])) * 24.0 + pshift.x * 3.6
		var py := float(d["y"]) * sz.y + pshift.y * 3.0
		var r := float(d["r"])
		_canvas_ctrl.draw_circle(Vector2(px, py), r * 1.9, Color("#F5B85C", 0.16))
		_canvas_ctrl.draw_circle(Vector2(px, py), r, Color("#FFF0B8", 0.55))
