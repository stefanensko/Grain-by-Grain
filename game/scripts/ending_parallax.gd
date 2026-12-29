extends Control
class_name FondoEndingParallax

## Multi-slide parallax illustrated ending sequence for FONDO:
## Shows the unearthed Pyramid, the 8-fragment Solar Seal unlocking the slot,
## and the monumental doors opening onto the dawn sky.

signal finished

var _slides: Array = []
var _slide_idx: int = 0
var _slide_t: float = 0.0
var _ui_font: Font
var _canvas_ctrl: Control
var _caption_lbl: Label
var _next_btn: Button
var _dust: Array = []
var _rng := RandomNumberGenerator.new()

const SLIDE_DUR := 7.0


func setup(top_pad: float, bot_pad: float) -> void:
	_rng.randomize()
	_ui_font = load("res://assets/fonts/Fredoka.ttf") as Font
	if _ui_font == null:
		_ui_font = ThemeDB.fallback_font

	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_slides = [
		{ "tex": load("res://assets/textures/ending_1.jpg") as Texture2D, "key": "END_1", "pan": Vector2(0.0, -45.0) },
		{ "tex": load("res://assets/textures/ending_2.jpg") as Texture2D, "key": "END_2", "pan": Vector2(22.0, -25.0) },
		{ "tex": load("res://assets/textures/ending_3.jpg") as Texture2D, "key": "END_3", "pan": Vector2(0.0, -55.0) },
	]
	for _i in range(42):
		_dust.append({
			"x": _rng.randf(),
			"y": _rng.randf(),
			"spd": _rng.randf_range(0.02, 0.07),
			"r": _rng.randf_range(2.0, 5.5),
		})

	_canvas_ctrl = Control.new()
	_canvas_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas_ctrl.draw.connect(_draw_parallax)
	add_child(_canvas_ctrl)

	var card := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#1A120CE8")
	st.border_color = Color("#E8B45E88")
	st.set_border_width_all(2)
	st.set_corner_radius_all(32)
	st.content_margin_left = 26
	st.content_margin_right = 26
	st.content_margin_top = 22
	st.content_margin_bottom = 22
	card.add_theme_stylebox_override("panel", st)
	card.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	card.offset_left = 28
	card.offset_right = -28
	card.offset_top = -(bot_pad + 330)
	card.offset_bottom = -bot_pad
	add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	card.add_child(vb)

	_caption_lbl = Label.new()
	_caption_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_lbl.add_theme_font_size_override("font_size", 27)
	_caption_lbl.add_theme_color_override("font_color", Color("#FFF6EB"))
	vb.add_child(_caption_lbl)

	_next_btn = Button.new()
	_next_btn.custom_minimum_size = Vector2(0, 86)
	_next_btn.add_theme_font_size_override("font_size", 28)
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color("#F4B254")
	bs.border_color = Color("#FFE2A6")
	bs.set_border_width_all(2)
	bs.set_corner_radius_all(28)
	_next_btn.add_theme_stylebox_override("normal", bs)
	_next_btn.add_theme_stylebox_override("pressed", bs)
	_next_btn.add_theme_color_override("font_color", Color("#261505"))
	_next_btn.pressed.connect(_on_next)
	vb.add_child(_next_btn)


func play_ending() -> void:
	visible = true
	_slide_idx = 0
	_slide_t = 0.0
	_refresh_caption()


func _refresh_caption() -> void:
	var s: Dictionary = _slides[_slide_idx]
	_caption_lbl.text = tr(str(s["key"]))
	_next_btn.text = tr("END_FREE_MODE") if _slide_idx >= _slides.size() - 1 else "Continua →"


func _on_next() -> void:
	if _slide_idx < _slides.size() - 1:
		_slide_idx += 1
		_slide_t = 0.0
		_refresh_caption()
	else:
		visible = false
		finished.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	_slide_t += delta
	for d in _dust:
		d["y"] = fmod(float(d["y"]) - float(d["spd"]) * delta + 1.0, 1.0)
	if _slide_t >= SLIDE_DUR and _slide_idx < _slides.size() - 1:
		_slide_idx += 1
		_slide_t = 0.0
		_refresh_caption()
	_canvas_ctrl.queue_redraw()


func _draw_parallax() -> void:
	var sz := _canvas_ctrl.size
	_canvas_ctrl.draw_rect(Rect2(Vector2.ZERO, sz), Color("#100B08"), true)
	var s: Dictionary = _slides[_slide_idx]
	var tex: Texture2D = s["tex"]
	var frac := clampf(_slide_t / SLIDE_DUR, 0.0, 1.0)
	if tex != null:
		# Smooth Ken-Burns zoom + parallax drift
		var sc := lerpf(1.04, 1.16, frac)
		var pan: Vector2 = (s["pan"] as Vector2) * frac
		var draw_sz := sz * sc
		var origin := (sz - draw_sz) * 0.5 + pan
		var fade := clampf(_slide_t / 0.65, 0.0, 1.0)
		_canvas_ctrl.draw_texture_rect(tex, Rect2(origin, draw_sz), false, Color(1, 1, 1, fade))

	# Floating golden parallax dust layer in foreground
	for d in _dust:
		var px := float(d["x"]) * sz.x + sin(_slide_t * 1.4 + float(d["x"]) * 10.0) * 18.0
		var py := float(d["y"]) * sz.y
		_canvas_ctrl.draw_circle(Vector2(px, py), float(d["r"]), Color("#FFE08A", 0.45))
