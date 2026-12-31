extends Node2D
class_name FondoFurnace3D

# World-space 3D Furnace rendered via an embedded Godot 4.8 World3D SubViewport.
# Sits physically at the top of the excavation shaft so digging deeper scrolls it naturally off-screen!

const FURNACE_WORLD_W := 432.0
const FURNACE_WORLD_H := 216.0

var _viewport: SubViewport
var _sprite: Sprite2D
var _hearth_light: OmniLight3D
var _rim_light: OmniLight3D
var _coal_mat: StandardMaterial3D
var _flame_outer_mat: StandardMaterial3D
var _flame_core_mat: StandardMaterial3D
var _spark_mat: StandardMaterial3D

var _flames: Array[MeshInstance3D] = []
var _flame_seeds: Array[Vector3] = []
var _sparks: Array[MeshInstance3D] = []
var _spark_data: Array[Dictionary] = []

var _time: float = 0.0
var _burn_boost: float = 0.0 # 0.0 = idle embers, 1.0..1.6 = roaring 3D fire!
var _hover_glow: float = 0.0


func setup(world_width: float, base_y: float) -> void:
	position = Vector2(0.0, base_y - FURNACE_WORLD_H)
	if _viewport != null:
		_fit_sprite(world_width)
		return

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.size = Vector2i(864, 432)
	_viewport.transparent_bg = false
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_build_3d_scene(_viewport)

	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.texture = _viewport.get_texture()
	add_child(_sprite)
	_fit_sprite(world_width)


func _fit_sprite(world_width: float) -> void:
	if _sprite == null or _viewport == null:
		return
	_sprite.scale = Vector2(world_width / float(_viewport.size.x), FURNACE_WORLD_H / float(_viewport.size.y))


func get_mouth_world_pos() -> Vector2:
	return position + Vector2(FURNACE_WORLD_W * 0.5, FURNACE_WORLD_H * 0.60)


func get_world_rect() -> Rect2:
	return Rect2(position, Vector2(FURNACE_WORLD_W, FURNACE_WORLD_H))


func set_drop_hover(active: bool) -> void:
	_hover_glow = 1.0 if active else 0.0


func trigger_burn(grains_count: int) -> void:
	var add := clampf(0.75 + log(float(maxi(1, grains_count)) + 1.0) * 0.22, 0.75, 1.65)
	_burn_boost = clampf(maxf(_burn_boost + add * 0.7, add), 0.0, 1.75)
	# Kick 3D sparks upward from the coal bed!
	for sd in _spark_data:
		if float(sd["t"]) > 0.55:
			sd["t"] = randf() * 0.22


func _build_3d_scene(vp: SubViewport) -> void:
	var root3d := Node3D.new()
	vp.add_child(root3d)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1B120C")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#7A5536")
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	root3d.add_child(we)

	var cam := Camera3D.new()
	cam.fov = 36.0
	root3d.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.38, 5.35), Vector3(0.0, 0.96, 0.0), Vector3.UP)

	# Warm canyon sunlight from top-left casting real 3D shadows across masonry & bronze arch
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#FFE3B3")
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	root3d.add_child(sun)
	sun.look_at_from_position(Vector3(-2.8, 4.4, 3.6), Vector3(0.0, 0.8, 0.0), Vector3.UP)

	# Materials
	var stone_tex: Texture2D = load("res://assets/textures/sandstone_wall.png") if ResourceLoader.exists("res://assets/textures/sandstone_wall.png") else null

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color("#C8945E")
	stone_mat.roughness = 0.86
	if stone_tex != null:
		stone_mat.albedo_texture = stone_tex
		stone_mat.uv1_triplanar = true
		stone_mat.uv1_scale = Vector3(0.42, 0.42, 0.42)

	var dark_stone_mat := StandardMaterial3D.new()
	dark_stone_mat.albedo_color = Color("#7D5636")
	dark_stone_mat.roughness = 0.90
	if stone_tex != null:
		dark_stone_mat.albedo_texture = stone_tex
		dark_stone_mat.uv1_triplanar = true
		dark_stone_mat.uv1_scale = Vector3(0.55, 0.55, 0.55)

	var chamber_mat := StandardMaterial3D.new()
	chamber_mat.albedo_color = Color("#160D09")
	chamber_mat.roughness = 0.95

	var bronze_mat := StandardMaterial3D.new()
	bronze_mat.albedo_color = Color("#B97E3E")
	bronze_mat.metallic = 0.76
	bronze_mat.roughness = 0.34

	var gold_trim_mat := StandardMaterial3D.new()
	gold_trim_mat.albedo_color = Color("#F5BE58")
	gold_trim_mat.metallic = 0.85
	gold_trim_mat.roughness = 0.25

	_coal_mat = StandardMaterial3D.new()
	_coal_mat.albedo_color = Color("#3D1508")
	_coal_mat.emission_enabled = true
	_coal_mat.emission = Color("#FF5E14")
	_coal_mat.emission_energy_multiplier = 2.6
	_coal_mat.roughness = 0.85

	_flame_outer_mat = StandardMaterial3D.new()
	_flame_outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flame_outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flame_outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flame_outer_mat.albedo_color = Color(1.0, 0.42, 0.08, 0.82)

	_flame_core_mat = StandardMaterial3D.new()
	_flame_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flame_core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flame_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flame_core_mat.albedo_color = Color(1.0, 0.86, 0.36, 0.92)

	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_mat.albedo_color = Color(1.0, 0.78, 0.28, 0.95)

	# 1. Cavern Back Masonry Wall & Hearth Floor Sill
	_add_box(root3d, Vector3(8.0, 4.2, 0.6), Vector3(0.0, 1.4, -1.15), dark_stone_mat)
	# Left & Right 3D Stepped Sandstone Pillars flanking the Furnace
	for sgn in [-1.0, 1.0]:
		_add_box(root3d, Vector3(1.85, 3.4, 0.95), Vector3(sgn * 2.55, 1.25, -0.45), stone_mat, Vector3(0.0, -sgn * 0.08, 0.0))
		_add_box(root3d, Vector3(1.35, 2.7, 1.15), Vector3(sgn * 1.95, 1.05, -0.15), stone_mat, Vector3(0.0, -sgn * 0.05, 0.0))
		# Decorative stepped stone corbels
		_add_box(root3d, Vector3(1.55, 0.34, 1.32), Vector3(sgn * 1.92, 2.28, -0.05), dark_stone_mat)
		_add_box(root3d, Vector3(0.75, 0.55, 0.85), Vector3(sgn * 1.55, 0.22, 0.42), stone_mat)
		# Bronze side brazier bowls with glowing embers
		_add_cyl(root3d, 0.26, 0.18, 0.24, Vector3(sgn * 1.65, 0.62, 0.52), bronze_mat)
		_add_sphere(root3d, 0.19, 0.10, Vector3(sgn * 1.65, 0.72, 0.52), _coal_mat)

	# Broad 3D Stepped Hearth Plinth & Golden Hopper Lip at bottom (meets the sand pile!)
	_add_box(root3d, Vector3(7.6, 0.42, 1.65), Vector3(0.0, -0.14, 0.18), dark_stone_mat)
	_add_box(root3d, Vector3(3.4, 0.26, 1.45), Vector3(0.0, 0.12, 0.32), stone_mat)
	# Sloped bronze crucible chute lip in front of the furnace mouth
	_add_box(root3d, Vector3(1.85, 0.14, 0.62), Vector3(0.0, 0.27, 0.64), bronze_mat, Vector3(0.24, 0.0, 0.0))
	_add_box(root3d, Vector3(1.92, 0.07, 0.12), Vector3(0.0, 0.34, 0.92), gold_trim_mat)

	# Upper stone hood / chimney lintel
	_add_box(root3d, Vector3(3.35, 0.52, 1.15), Vector3(0.0, 2.38, -0.12), stone_mat)
	_add_box(root3d, Vector3(2.55, 0.95, 0.90), Vector3(0.0, 2.95, -0.26), dark_stone_mat)

	# 2. Deep Blackened 3D Hearth Chamber & Arch Voussoirs
	# Left/right inner jamb walls + deep dark backplate so the mouth has unmistakable 3D depth
	_add_box(root3d, Vector3(2.1, 1.9, 0.2), Vector3(0.0, 1.10, -0.82), chamber_mat)
	_add_box(root3d, Vector3(0.38, 1.45, 1.15), Vector3(-1.08, 0.85, -0.25), dark_stone_mat)
	_add_box(root3d, Vector3(0.38, 1.45, 1.15), Vector3(1.08, 0.85, -0.25), dark_stone_mat)

	# 11 radial sculpted keystone arch blocks around the semicircular mouth (radius 1.08)
	var arch_center := Vector3(0.0, 1.12, 0.12)
	var num_stones := 11
	for i in range(num_stones):
		var t := float(i) / float(num_stones - 1)
		var ang := lerpf(PI, 0.0, t)
		var r_stone := 1.14
		var pos := arch_center + Vector3(cos(ang) * r_stone, sin(ang) * r_stone, 0.0)
		var is_keystone := (i == num_stones / 2)
		var sz := Vector3(0.40, 0.48, 0.76) if is_keystone else Vector3(0.34, 0.38, 0.68)
		var mat_use := bronze_mat if is_keystone else stone_mat
		_add_box(root3d, sz, pos, mat_use, Vector3(0.0, 0.0, ang - PI * 0.5))

	# Forged-bronze inner arch collar + 9 golden rivets
	for i in range(15):
		var t := float(i) / 14.0
		var ang := lerpf(PI + 0.18, -0.18, t)
		var pos := arch_center + Vector3(cos(ang) * 0.94, sin(ang) * 0.94, 0.28)
		_add_box(root3d, Vector3(0.24, 0.14, 0.32), pos, bronze_mat, Vector3(0.0, 0.0, ang - PI * 0.5))
		if i % 2 == 1:
			var rpos := arch_center + Vector3(cos(ang) * 0.95, sin(ang) * 0.95, 0.45)
			_add_sphere(root3d, 0.045, 0.045, rpos, gold_trim_mat)

	# Forged bronze vertical jamb trims
	_add_box(root3d, Vector3(0.15, 0.95, 0.34), Vector3(-0.94, 0.68, 0.28), bronze_mat)
	_add_box(root3d, Vector3(0.15, 0.95, 0.34), Vector3(0.94, 0.68, 0.28), bronze_mat)

	# 3. Glowing 3D Molten Coal & Slag Bed inside the Chamber
	var coal_positions := [
		Vector3(0.0, 0.34, -0.18),
		Vector3(-0.46, 0.32, -0.12),
		Vector3(0.46, 0.32, -0.12),
		Vector3(-0.24, 0.36, 0.08),
		Vector3(0.26, 0.36, 0.08),
		Vector3(0.0, 0.38, -0.42),
	]
	for cp in coal_positions:
		_add_sphere(root3d, 0.34, 0.16, cp, _coal_mat)

	# 4. Dynamic Hearth OmniLight3D + Rim OmniLight3D
	_hearth_light = OmniLight3D.new()
	_hearth_light.light_color = Color("#FF8426")
	_hearth_light.light_energy = 3.2
	_hearth_light.omni_range = 6.5
	_hearth_light.shadow_enabled = false
	_hearth_light.position = Vector3(0.0, 0.88, 0.12)
	root3d.add_child(_hearth_light)

	_rim_light = OmniLight3D.new()
	_rim_light.light_color = Color("#FFB44C")
	_rim_light.light_energy = 1.6
	_rim_light.omni_range = 5.5
	_rim_light.position = Vector3(0.0, 0.95, 1.35)
	root3d.add_child(_rim_light)

	# 5. Real 3D Layered Flame Tongues (16 3D tapered cones/prisms arranged in 3D depth)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for i in range(16):
		var is_core := (i >= 10)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = rng.randf_range(0.16, 0.28) if not is_core else rng.randf_range(0.11, 0.18)
		cone.height = 1.0
		cone.radial_segments = 10
		cone.rings = 1

		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = _flame_core_mat if is_core else _flame_outer_mat
		var fx := rng.randf_range(-0.62, 0.62) * (0.65 if is_core else 1.0)
		var fz := rng.randf_range(-0.38, 0.22)
		mi.position = Vector3(fx, 0.44, fz)
		root3d.add_child(mi)
		_flames.append(mi)
		_flame_seeds.append(Vector3(fx, fz, rng.randf_range(0.0, TAU)))

	# 6. Rising 3D Glowing Sparks
	var sp_mesh := SphereMesh.new()
	sp_mesh.radius = 0.036
	sp_mesh.height = 0.072
	sp_mesh.radial_segments = 8
	sp_mesh.rings = 4
	for i in range(18):
		var smi := MeshInstance3D.new()
		smi.mesh = sp_mesh
		smi.material_override = _spark_mat
		root3d.add_child(smi)
		_sparks.append(smi)
		_spark_data.append({
			"t": rng.randf(),
			"x0": rng.randf_range(-0.58, 0.58),
			"z0": rng.randf_range(-0.30, 0.28),
			"drift": rng.randf_range(-0.45, 0.45),
			"spd": rng.randf_range(0.55, 1.15),
		})


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = 16
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _add_sphere(parent: Node3D, rxz: float, ry: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 14
	sm.rings = 8
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3(rxz, ry, rxz)
	parent.add_child(mi)
	return mi


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_time += dt
	_burn_boost = maxf(0.0, _burn_boost - dt * 0.88)

	var flicker := 0.5 + 0.5 * sin(_time * 11.3) * cos(_time * 7.1)
	var blaze := clampf(_burn_boost, 0.0, 1.65)
	var hover_add := _hover_glow * 0.35

	if _hearth_light != null:
		_hearth_light.light_energy = 2.8 + flicker * 0.9 + blaze * 7.2 + hover_add * 2.2
	if _rim_light != null:
		_rim_light.light_energy = 1.3 + flicker * 0.4 + blaze * 3.8 + hover_add * 1.4
	if _coal_mat != null:
		_coal_mat.emission_energy_multiplier = 2.2 + flicker * 0.7 + blaze * 4.5 + hover_add * 1.2

	# Animate 3D flame tongues: gentle low coals at idle, roaring 3D fire tongues out of the arch when burning!
	for i in range(_flames.size()):
		var mi := _flames[i]
		var sd := _flame_seeds[i]
		var ph := sd.z
		var wave := sin(_time * (8.5 + float(i % 5) * 1.4) + ph)
		var is_core := (i >= 10)
		var base_h := (0.34 if is_core else 0.46) + 0.12 * sin(_time * 6.2 + ph * 1.3)
		var roar_h := base_h + blaze * (0.95 if is_core else 1.28) * (0.82 + 0.24 * wave) + hover_add * 0.35
		var w_scale := 0.78 + blaze * 0.48 + 0.10 * cos(_time * 9.0 + ph)
		mi.scale = Vector3(w_scale, maxf(0.18, roar_h), w_scale)
		mi.position.x = sd.x + wave * (0.05 + blaze * 0.09)
		mi.position.y = 0.36 + roar_h * 0.44
		mi.position.z = sd.y + blaze * 0.22 * (0.5 + 0.5 * sin(ph))
		mi.rotation.z = -wave * (0.14 + blaze * 0.18)
		mi.rotation.x = 0.10 + blaze * 0.22

	# Animate rising 3D sparks
	for i in range(_sparks.size()):
		var smi := _sparks[i]
		var d: Dictionary = _spark_data[i]
		var spd := float(d["spd"]) * (0.65 + blaze * 1.55)
		var t := float(d["t"]) + dt * spd
		if t >= 1.0:
			t -= floorf(t)
		d["t"] = t
		var active_vis := blaze > 0.06 or (i % 3 == 0)
		smi.visible = active_vis
		if active_vis:
			var swirl := sin(_time * 6.0 + float(i) * 1.7) * 0.18
			var max_rise := 0.85 + blaze * 1.45
			smi.position = Vector3(
				float(d["x0"]) + float(d["drift"]) * t + swirl,
				0.38 + t * max_rise,
				float(d["z0"]) + t * 0.32 * blaze
			)
			var s := (1.0 - t) * (0.75 + blaze * 0.65)
			smi.scale = Vector3.ONE * maxf(0.05, s)
