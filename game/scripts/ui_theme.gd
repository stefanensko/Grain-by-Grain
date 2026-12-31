extends RefCounted
class_name FondoUI

## Unified Architectural Design System for FONDO ("Desert Reliquary — Chiseled Sandstone & Forged Bronze").
## Replaces generic translucent web pills with cohesive physical stone/bronze/gold plates:
## - Crisp architectural corners (12-20px, never inflated jelly ovals)
## - Physical 3D bevels (bright top highlight, heavy 5-6px bottom lip that depresses on press)
## - Consistent warm sandstone, obsidian basalt, forged gold, and verdigris jade palette

const COL_BG_DEEP := Color("#120D0A")
const COL_STONE_DARK := Color("#241B14")
const COL_STONE_MID := Color("#33251B")
const COL_BRONZE_BODY := Color("#4B331E")
const COL_BRONZE_LIGHT := Color("#C99658")
const COL_GOLD_BODY := Color("#E59F3B")
const COL_GOLD_HI := Color("#FFE39C")
const COL_GOLD_LIP := Color("#8F5312")
const COL_JADE_BODY := Color("#1C4B44")
const COL_JADE_HI := Color("#5EEAD4")
const COL_TEXT := Color("#FAF0E1")
const COL_TEXT_SUB := Color("#D5C2AA")
const COL_TEXT_DARK := Color("#231204")


static func slab(
	bg_hex: String,
	top_rim_hex: String,
	bot_lip_hex: String,
	radius: int = 16,
	lip_px: int = 5,
	pad_x: int = 20,
	pad_y: int = 12,
	shadow_px: int = 8
) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(bg_hex)
	st.set_corner_radius_all(radius)
	st.border_width_top = 2
	st.border_width_left = 2
	st.border_width_right = 2
	st.border_width_bottom = lip_px
	st.border_color = Color(top_rim_hex)
	if lip_px >= 4:
		# Bottom lip gives tactile raised-slab depth; subtle shadow grounds it on stone/sand
		st.border_color = Color(bot_lip_hex)
		st.border_blend = true
	if shadow_px > 0:
		st.shadow_color = Color(0.0, 0.0, 0.0, 0.52)
		st.shadow_size = shadow_px
		st.shadow_offset = Vector2(0, 4)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y + maxi(0, lip_px - 2)
	return st


static func plate_dark(radius: int = 16, pad_x: int = 22, pad_y: int = 12) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#201711F4")
	st.set_corner_radius_all(radius)
	st.border_width_top = 2
	st.border_width_left = 2
	st.border_width_right = 2
	st.border_width_bottom = 5
	st.border_color = Color("#5A422C")
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	st.shadow_size = 10
	st.shadow_offset = Vector2(0, 4)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y + 2
	return st


static func plate_inset(radius: int = 12, pad_x: int = 16, pad_y: int = 10) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#140E0AF2")
	st.set_corner_radius_all(radius)
	st.border_width_top = 3
	st.border_width_left = 2
	st.border_width_right = 2
	st.border_width_bottom = 1
	st.border_color = Color("#3F2E20")
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


static func apply_bronze_button(btn: Button, radius: int = 16, pad_x: int = 18, pad_y: int = 10) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color("#35261AF5")
	n.set_corner_radius_all(radius)
	n.border_width_top = 2
	n.border_width_left = 2
	n.border_width_right = 2
	n.border_width_bottom = 6
	n.border_color = Color("#A87944")
	n.shadow_color = Color(0.0, 0.0, 0.0, 0.50)
	n.shadow_size = 8
	n.shadow_offset = Vector2(0, 4)
	n.content_margin_left = pad_x
	n.content_margin_right = pad_x
	n.content_margin_top = pad_y
	n.content_margin_bottom = pad_y + 2

	var p := StyleBoxFlat.new()
	p.bg_color = Color("#4B3522FA")
	p.set_corner_radius_all(radius)
	p.border_width_top = 3
	p.border_width_left = 2
	p.border_width_right = 2
	p.border_width_bottom = 2
	p.border_color = Color("#F2C274")
	p.content_margin_left = pad_x
	p.content_margin_right = pad_x
	p.content_margin_top = pad_y + 2
	p.content_margin_bottom = pad_y

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", n)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_pressed_color", COL_GOLD_HI)


static func apply_gold_button(btn: Button, radius: int = 18, pad_x: int = 24, pad_y: int = 12) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color("#E59F3B")
	n.set_corner_radius_all(radius)
	n.border_width_top = 3
	n.border_width_left = 2
	n.border_width_right = 2
	n.border_width_bottom = 7
	n.border_color = Color("#9A5B14")
	n.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	n.shadow_size = 10
	n.shadow_offset = Vector2(0, 5)
	n.content_margin_left = pad_x
	n.content_margin_right = pad_x
	n.content_margin_top = pad_y
	n.content_margin_bottom = pad_y + 3

	var p := StyleBoxFlat.new()
	p.bg_color = Color("#C98528")
	p.set_corner_radius_all(radius)
	p.border_width_top = 3
	p.border_width_left = 2
	p.border_width_right = 2
	p.border_width_bottom = 2
	p.border_color = Color("#FFE39C")
	p.content_margin_left = pad_x
	p.content_margin_right = pad_x
	p.content_margin_top = pad_y + 3
	p.content_margin_bottom = pad_y

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", n)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", COL_TEXT_DARK)
	btn.add_theme_color_override("font_pressed_color", COL_TEXT_DARK)


static func apply_jade_button(btn: Button, radius: int = 18, pad_x: int = 24, pad_y: int = 12) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color("#45D5BE")
	n.set_corner_radius_all(radius)
	n.border_width_top = 3
	n.border_width_left = 2
	n.border_width_right = 2
	n.border_width_bottom = 7
	n.border_color = Color("#1B776A")
	n.shadow_color = Color(0.0, 0.0, 0.0, 0.50)
	n.shadow_size = 10
	n.shadow_offset = Vector2(0, 5)
	n.content_margin_left = pad_x
	n.content_margin_right = pad_x
	n.content_margin_top = pad_y
	n.content_margin_bottom = pad_y + 3

	var p := StyleBoxFlat.new()
	p.bg_color = Color("#2FA896")
	p.set_corner_radius_all(radius)
	p.border_width_top = 3
	p.border_width_left = 2
	p.border_width_right = 2
	p.border_width_bottom = 2
	p.border_color = Color("#C2FFF5")
	p.content_margin_left = pad_x
	p.content_margin_right = pad_x
	p.content_margin_top = pad_y + 3
	p.content_margin_bottom = pad_y

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", n)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", Color("#0B2420"))
	btn.add_theme_color_override("font_pressed_color", Color("#0B2420"))


static func apply_danger_button(btn: Button, radius: int = 16, pad_x: int = 20, pad_y: int = 10) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color("#5A2420")
	n.set_corner_radius_all(radius)
	n.border_width_top = 2
	n.border_width_left = 2
	n.border_width_right = 2
	n.border_width_bottom = 5
	n.border_color = Color("#A84B44")
	n.content_margin_left = pad_x
	n.content_margin_right = pad_x
	n.content_margin_top = pad_y
	n.content_margin_bottom = pad_y + 2

	var p := StyleBoxFlat.new()
	p.bg_color = Color("#742E29")
	p.set_corner_radius_all(radius)
	p.border_width_top = 2
	p.border_width_left = 2
	p.border_width_right = 2
	p.border_width_bottom = 2
	p.border_color = Color("#F59A92")
	p.content_margin_left = pad_x
	p.content_margin_right = pad_x
	p.content_margin_top = pad_y + 2
	p.content_margin_bottom = pad_y

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", n)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", COL_TEXT)


static func apply_disabled_style(btn: Button, radius: int = 18, bg_hex: String = "#271F19", brd_hex: String = "#423429", fg_hex: String = "#8A7B6D") -> void:
	var d := StyleBoxFlat.new()
	d.bg_color = Color(bg_hex)
	d.set_corner_radius_all(radius)
	d.border_width_top = 2
	d.border_width_left = 2
	d.border_width_right = 2
	d.border_width_bottom = 4
	d.border_color = Color(brd_hex)
	d.content_margin_left = 20
	d.content_margin_right = 20
	d.content_margin_top = 12
	d.content_margin_bottom = 14
	btn.add_theme_stylebox_override("disabled", d)
	btn.add_theme_color_override("font_disabled_color", Color(fg_hex))
