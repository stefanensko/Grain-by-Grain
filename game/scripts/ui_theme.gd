extends RefCounted
class_name FondoUI

## Unified Editorial Cartouche Design System for FONDO ("Papyrus & Obsidian Lithograph").
## Bold, tactile, zero-slop architectural style used everywhere across the app:
## - Razor-crisp 4px chamfered blocks (never generic dark-brown rounded pills)
## - Warm Ivory Papyrus (#F4ECE1), Deep Obsidian (#181411), Terracotta Vermilion (#C84B31),
##   Lapis Lazuli (#1E5F74), and Malachite (#1F6F5C)
## - Hard 3D lithograph block bevel (solid 6px obsidian bottom/right stamp edge that depresses on press)

const COL_BG_DEEP := Color("#14110E")
const COL_PAPYRUS := Color("#F4ECE1")
const COL_PAPYRUS_DIM := Color("#E2D5C3")
const COL_STONE_DARK := Color("#1C1814")
const COL_STONE_MID := Color("#2B251F")
const COL_INK := Color("#14110E")
const COL_TERRACOTTA := Color("#C84B31")
const COL_TERRACOTTA_HI := Color("#E26347")
const COL_TERRACOTTA_DARK := Color("#8F2E1A")
const COL_GOLD_BODY := Color("#D99B26")
const COL_GOLD_HI := Color("#F7D47A")
const COL_GOLD_LIP := Color("#784E0A")
const COL_LAPIS := Color("#1E5F74")
const COL_JADE_BODY := Color("#1F6F5C")
const COL_JADE_HI := Color("#6EE7C8")
const COL_TEXT := Color("#F4ECE1")
const COL_TEXT_SUB := Color("#B8AA98")
const COL_TEXT_DARK := Color("#14110E")


static func plate_dark(radius: int = 4, pad_x: int = 20, pad_y: int = 12) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#1B1713FA")
	st.set_corner_radius_all(mini(radius, 6))
	st.border_width_top = 2
	st.border_width_left = 2
	st.border_width_right = 4
	st.border_width_bottom = 6
	st.border_color = Color("#D4C4AD")
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	st.shadow_size = 0
	st.shadow_offset = Vector2(4, 5)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


static func plate_papyrus(radius: int = 4, pad_x: int = 22, pad_y: int = 14) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = COL_PAPYRUS
	st.set_corner_radius_all(mini(radius, 6))
	st.border_width_top = 3
	st.border_width_left = 3
	st.border_width_right = 5
	st.border_width_bottom = 7
	st.border_color = COL_INK
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	st.shadow_size = 0
	st.shadow_offset = Vector2(5, 6)
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


static func plate_inset(radius: int = 3, pad_x: int = 14, pad_y: int = 8) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#120F0CF5")
	st.set_corner_radius_all(mini(radius, 4))
	st.border_width_top = 2
	st.border_width_left = 2
	st.border_width_right = 2
	st.border_width_bottom = 2
	st.border_color = Color("#635749")
	st.content_margin_left = pad_x
	st.content_margin_right = pad_x
	st.content_margin_top = pad_y
	st.content_margin_bottom = pad_y
	return st


## Secondary Architectural Button: Crisp Warm Ivory Papyrus slab with Obsidian stamp border
static func apply_bronze_button(btn: Button, radius: int = 4, pad_x: int = 16, pad_y: int = 10) -> void:
	var r := mini(radius, 6)
	var n := StyleBoxFlat.new()
	n.bg_color = COL_PAPYRUS
	n.set_corner_radius_all(r)
	n.border_width_top = 2
	n.border_width_left = 2
	n.border_width_right = 4
	n.border_width_bottom = 6
	n.border_color = COL_INK
	n.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	n.shadow_size = 0
	n.shadow_offset = Vector2(3, 4)
	n.content_margin_left = pad_x
	n.content_margin_right = pad_x
	n.content_margin_top = pad_y
	n.content_margin_bottom = pad_y

	var p := StyleBoxFlat.new()
	p.bg_color = COL_PAPYRUS_DIM
	p.set_corner_radius_all(r)
	p.border_width_top = 3
	p.border_width_left = 3
	p.border_width_right = 2
	p.border_width_bottom = 2
	p.border_color = COL_INK
	p.content_margin_left = pad_x + 2
	p.content_margin_right = pad_x
	p.content_margin_top = pad_y + 3
	p.content_margin_bottom = pad_y

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", n)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", COL_INK)
	btn.add_theme_color_override("font_hover_color", COL_INK)
	btn.add_theme_color_override("font_pressed_color", COL_TERRACOTTA_DARK)


## Primary CTA Button: Bold Terracotta Vermilion lithograph block with crisp ivory text & obsidian stamp edge
static func apply_gold_button(btn: Button, radius: int = 4, pad_x: int = 22, pad_y: int = 12) -> void:
	var r := mini(radius, 6)
	var n := StyleBoxFlat.new()
	n.bg_color = COL_TERRACOTTA
	n.set_corner_radius_all(r)
	n.border_width_top = 2
	n.border_width_left = 2
	n.border_width_right = 5
	n.border_width_bottom = 7
	n.border_color = COL_INK
	n.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	n.shadow_size = 0
	n.shadow_offset = Vector2(4, 5)
	n.content_margin_left = pad_x
	n.content_margin_right = pad_x
	n.content_margin_top = pad_y
	n.content_margin_bottom = pad_y

	var p := StyleBoxFlat.new()
	p.bg_color = COL_TERRACOTTA_DARK
	p.set_corner_radius_all(r)
	p.border_width_top = 3
	p.border_width_left = 3
	p.border_width_right = 2
	p.border_width_bottom = 2
	p.border_color = COL_INK
	p.content_margin_left = pad_x + 2
	p.content_margin_right = pad_x
	p.content_margin_top = pad_y + 3
	p.content_margin_bottom = pad_y

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", n)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", COL_PAPYRUS)
	btn.add_theme_color_override("font_hover_color", COL_PAPYRUS)
	btn.add_theme_color_override("font_pressed_color", COL_GOLD_HI)


## Accent / Free-Tutorial Action Button: Deep Malachite Green with crisp Ivory text
static func apply_jade_button(btn: Button, radius: int = 4, pad_x: int = 22, pad_y: int = 12) -> void:
	var r := mini(radius, 6)
	var n := StyleBoxFlat.new()
	n.bg_color = COL_JADE_BODY
	n.set_corner_radius_all(r)
	n.border_width_top = 2
	n.border_width_left = 2
	n.border_width_right = 5
	n.border_width_bottom = 7
	n.border_color = COL_INK
	n.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	n.shadow_size = 0
	n.shadow_offset = Vector2(4, 5)
	n.content_margin_left = pad_x
	n.content_margin_right = pad_x
	n.content_margin_top = pad_y
	n.content_margin_bottom = pad_y

	var p := StyleBoxFlat.new()
	p.bg_color = Color("#134A3D")
	p.set_corner_radius_all(r)
	p.border_width_top = 3
	p.border_width_left = 3
	p.border_width_right = 2
	p.border_width_bottom = 2
	p.border_color = COL_INK
	p.content_margin_left = pad_x + 2
	p.content_margin_right = pad_x
	p.content_margin_top = pad_y + 3
	p.content_margin_bottom = pad_y

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", n)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", COL_PAPYRUS)
	btn.add_theme_color_override("font_hover_color", COL_PAPYRUS)
	btn.add_theme_color_override("font_pressed_color", COL_JADE_HI)


## Destructive Action Button: Dark Crimson Ink block
static func apply_danger_button(btn: Button, radius: int = 4, pad_x: int = 20, pad_y: int = 10) -> void:
	var r := mini(radius, 6)
	var n := StyleBoxFlat.new()
	n.bg_color = Color("#7A1F1B")
	n.set_corner_radius_all(r)
	n.border_width_top = 2
	n.border_width_left = 2
	n.border_width_right = 4
	n.border_width_bottom = 6
	n.border_color = COL_INK
	n.content_margin_left = pad_x
	n.content_margin_right = pad_x
	n.content_margin_top = pad_y
	n.content_margin_bottom = pad_y

	var p := StyleBoxFlat.new()
	p.bg_color = Color("#541310")
	p.set_corner_radius_all(r)
	p.border_width_top = 3
	p.border_width_left = 3
	p.border_width_right = 2
	p.border_width_bottom = 2
	p.border_color = COL_INK
	p.content_margin_left = pad_x + 2
	p.content_margin_right = pad_x
	p.content_margin_top = pad_y + 2
	p.content_margin_bottom = pad_y

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", n)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", COL_PAPYRUS)


static func apply_disabled_style(btn: Button, radius: int = 4, bg_hex: String = "#2A241F", brd_hex: String = "#4B423A", fg_hex: String = "#8E8173") -> void:
	var d := StyleBoxFlat.new()
	d.bg_color = Color(bg_hex)
	d.set_corner_radius_all(mini(radius, 6))
	d.border_width_top = 2
	d.border_width_left = 2
	d.border_width_right = 3
	d.border_width_bottom = 4
	d.border_color = Color(brd_hex)
	d.content_margin_left = 20
	d.content_margin_right = 20
	d.content_margin_top = 12
	d.content_margin_bottom = 12
	btn.add_theme_stylebox_override("disabled", d)
	btn.add_theme_color_override("font_disabled_color", Color(fg_hex))


## Draws 8 distinct Egyptian Pyramid Deity Relic Emblems (used in BOTH the buried sand world AND the Relics Chamber!):
## 0: Occhio di Horus | 1: Scarabeo di Khepri | 2: Ankh di Iside | 3: Maschera di Anubi
## 4: Bilancia di Ma'at | 5: Scettro di Osiride | 6: Piuma di Thoth | 7: Disco Solare di Ra
static func draw_deity_emblem(ctrl: CanvasItem, c: Vector2, r: float, idx: int, col: Color, bg_col: Color = Color("#1B1713")) -> void:
	var lw := maxf(1.8, r * 0.13)
	match idx % 8:
		0: # Occhio di Horus (Wadjet)
			ctrl.draw_arc(c + Vector2(0.0, -r * 0.25), r * 0.92, PI + 0.45, TAU - 0.45, 16, col, lw * 1.1, true) # Brow
			var eye_pts := PackedVector2Array([
				c + Vector2(-r * 0.85, 0.0),
				c + Vector2(-r * 0.35, -r * 0.36),
				c + Vector2(r * 0.35, -r * 0.36),
				c + Vector2(r * 0.88, 0.0),
				c + Vector2(r * 0.35, r * 0.34),
				c + Vector2(-r * 0.35, r * 0.34),
			])
			ctrl.draw_colored_polygon(eye_pts, col)
			ctrl.draw_circle(c, r * 0.26, bg_col)
			ctrl.draw_circle(c, r * 0.12, col)
			# Teardrop & spiral tail
			ctrl.draw_line(c + Vector2(-r * 0.06, r * 0.34), c + Vector2(-r * 0.06, r * 0.84), col, lw, true)
			ctrl.draw_line(c + Vector2(r * 0.18, r * 0.32), c + Vector2(r * 0.56, r * 0.78), col, lw, true)
			ctrl.draw_arc(c + Vector2(r * 0.62, r * 0.64), r * 0.18, 0.0, PI * 1.4, 10, col, lw, true)
		1: # Scarabeo di Khepri (Winged Scarab + Solar Orb)
			ctrl.draw_circle(c + Vector2(0.0, -r * 0.68), r * 0.22, col) # Sun orb
			# Wings
			var lw_pts := PackedVector2Array([c + Vector2(-r * 0.32, -r * 0.12), c + Vector2(-r * 0.96, -r * 0.32), c + Vector2(-r * 0.82, r * 0.26), c + Vector2(-r * 0.32, r * 0.22)])
			var rw_pts := PackedVector2Array([c + Vector2(r * 0.32, -r * 0.12), c + Vector2(r * 0.96, -r * 0.32), c + Vector2(r * 0.82, r * 0.26), c + Vector2(r * 0.32, r * 0.22)])
			ctrl.draw_colored_polygon(lw_pts, col)
			ctrl.draw_colored_polygon(rw_pts, col)
			# Oval beetle carapace
			var body := PackedVector2Array()
			for k in range(14):
				var a := float(k) * TAU / 14.0
				body.append(c + Vector2(cos(a) * r * 0.36, sin(a) * r * 0.52 + r * 0.14))
			ctrl.draw_colored_polygon(body, col)
			ctrl.draw_line(c + Vector2(0.0, -r * 0.18), c + Vector2(0.0, r * 0.64), bg_col, lw * 0.9, true)
			ctrl.draw_line(c + Vector2(-r * 0.32, -r * 0.14), c + Vector2(r * 0.32, -r * 0.14), bg_col, lw * 0.9, true)
		2: # Ankh di Iside (Key of Life)
			ctrl.draw_arc(c + Vector2(0.0, -r * 0.44), r * 0.34, 0.0, TAU, 18, col, lw * 1.45, true)
			ctrl.draw_line(c + Vector2(-r * 0.62, -r * 0.02), c + Vector2(r * 0.62, -r * 0.02), col, lw * 1.55, true)
			ctrl.draw_line(c + Vector2(0.0, -r * 0.08), c + Vector2(0.0, r * 0.86), col, lw * 1.65, true)
		3: # Maschera di Anubi (Jackal Deity)
			# Tall pointed ears
			ctrl.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.46, -r * 0.12), c + Vector2(-r * 0.34, -r * 0.92), c + Vector2(-r * 0.10, -r * 0.20)]), col)
			ctrl.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.46, -r * 0.12), c + Vector2(r * 0.34, -r * 0.92), c + Vector2(r * 0.10, -r * 0.20)]), col)
			# Angular jackal head & collar
			var head := PackedVector2Array([
				c + Vector2(-r * 0.56, -r * 0.14),
				c + Vector2(r * 0.56, -r * 0.14),
				c + Vector2(r * 0.44, r * 0.36),
				c + Vector2(r * 0.16, r * 0.78),
				c + Vector2(-r * 0.16, r * 0.78),
				c + Vector2(-r * 0.44, r * 0.36),
			])
			ctrl.draw_colored_polygon(head, col)
			# Glowing eyes
			ctrl.draw_circle(c + Vector2(-r * 0.20, r * 0.08), r * 0.10, bg_col)
			ctrl.draw_circle(c + Vector2(r * 0.20, r * 0.08), r * 0.10, bg_col)
			ctrl.draw_line(c + Vector2(-r * 0.30, r * 0.48), c + Vector2(r * 0.30, r * 0.48), bg_col, lw * 0.9, true)
		4: # Bilancia di Ma'at (Scales of Truth)
			ctrl.draw_line(c + Vector2(0.0, -r * 0.72), c + Vector2(0.0, r * 0.78), col, lw * 1.3, true)
			ctrl.draw_line(c + Vector2(-r * 0.48, r * 0.78), c + Vector2(r * 0.48, r * 0.78), col, lw * 1.4, true)
			ctrl.draw_line(c + Vector2(-r * 0.76, -r * 0.42), c + Vector2(r * 0.76, -r * 0.42), col, lw * 1.25, true)
			# Left & right pans
			for s in [-1.0, 1.0]:
				var px: float = c.x + float(s) * r * 0.66
				ctrl.draw_line(Vector2(px, c.y - r * 0.42), Vector2(px - r * 0.20, c.y + r * 0.18), col, lw * 0.75, true)
				ctrl.draw_line(Vector2(px, c.y - r * 0.42), Vector2(px + r * 0.20, c.y + r * 0.18), col, lw * 0.75, true)
				ctrl.draw_arc(Vector2(px, c.y + r * 0.18), r * 0.24, 0.0, PI, 10, col, lw * 1.25, true)
		5: # Scettro di Osiride (Crossed Crook & Flail)
			# Crook
			ctrl.draw_line(c + Vector2(-r * 0.56, r * 0.74), c + Vector2(r * 0.34, -r * 0.44), col, lw * 1.35, true)
			ctrl.draw_arc(c + Vector2(r * 0.46, -r * 0.52), r * 0.24, -PI * 0.85, PI * 0.55, 12, col, lw * 1.35, true)
			# Flail
			ctrl.draw_line(c + Vector2(r * 0.56, r * 0.74), c + Vector2(-r * 0.34, -r * 0.44), col, lw * 1.35, true)
			for k in range(-1, 2):
				ctrl.draw_line(c + Vector2(-r * 0.34, -r * 0.44), c + Vector2(-r * 0.68 + float(k) * r * 0.16, -r * 0.04), col, lw * 0.9, true)
		6: # Piuma di Thoth (Crescent Moon & Sacred Quill)
			ctrl.draw_arc(c + Vector2(0.0, r * 0.34), r * 0.58, 0.18, PI - 0.18, 16, col, lw * 1.35, true)
			var feather := PackedVector2Array([
				c + Vector2(-r * 0.14, r * 0.42),
				c + Vector2(-r * 0.30, -r * 0.22),
				c + Vector2(r * 0.10, -r * 0.86),
				c + Vector2(r * 0.34, -r * 0.30),
				c + Vector2(r * 0.10, r * 0.42),
			])
			ctrl.draw_colored_polygon(feather, col)
			ctrl.draw_line(c + Vector2(-r * 0.02, r * 0.48), c + Vector2(r * 0.08, -r * 0.76), bg_col, lw * 0.85, true)
		7: # Disco Solare di Ra (Solar Disk + Horns + Rays)
			ctrl.draw_circle(c + Vector2(0.0, -r * 0.08), r * 0.40, col)
			ctrl.draw_circle(c + Vector2(0.0, -r * 0.08), r * 0.16, bg_col)
			# Twin Hathor/Ra crescent horns cradling the sun
			ctrl.draw_arc(c + Vector2(0.0, -r * 0.14), r * 0.74, 0.25, PI - 0.25, 18, col, lw * 1.35, true)
			# Top rays
			for k in range(5):
				var a := -PI + 0.35 + float(k) * (PI - 0.70) / 4.0
				ctrl.draw_line(c + Vector2(0.0, -r * 0.08) + Vector2(cos(a), sin(a)) * (r * 0.52), c + Vector2(0.0, -r * 0.08) + Vector2(cos(a), sin(a)) * (r * 0.88), col, lw * 0.95, true)
