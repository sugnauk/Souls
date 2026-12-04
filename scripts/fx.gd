extends Node3D
## One-shot visual effects: sparks, golden light motes, dust rings, slash streaks,
## and the dissolve-into-light that happens when anything dies under the eternal sun.

const Game = preload("res://scripts/game.gd")


func _mat(color: Color, glow: float, lit: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if not lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r * glow, color.g * glow, color.b * glow, 1.0)
	return m


func _fade_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	return g


func _burst(pos: Vector3, color: Color, glow: float, amount: int, life: float, size: float, lit: bool = false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size, size, size)
	mesh.material = _mat(color, glow, lit)
	p.mesh = mesh
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.color_ramp = _fade_ramp()
	add_child(p)
	p.global_position = pos
	get_tree().create_timer(life + 0.6, true, false, true).timeout.connect(p.queue_free)
	return p


## Bright sparks thrown outward from an impact.
func spark(pos: Vector3, color: Color, n: int, speed: float = 1.0) -> void:
	var p := _burst(pos, color, 2.4, n, 0.32, 0.07)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0 * speed
	p.initial_velocity_max = 9.0 * speed
	p.gravity = Vector3(0, -16, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.emitting = true


## Golden motes of light that drift up toward the sun.
func motes(pos: Vector3, color: Color, n: int, life: float = 1.6, radius: float = 0.4) -> void:
	var p := _burst(pos, color, 2.0, n, life, 0.06)
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = (Game.sun_dir + Vector3.UP).normalized()
	p.spread = 35.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.2
	p.gravity = Game.sun_dir * 1.2
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.5
	p.emitting = true


## A ring of dust kicked up from the ground (heavy hits, rolls, slams).
func dust_ring(pos: Vector3, radius: float, n: int, color: Color = Color(0.82, 0.68, 0.48)) -> void:
	var p := _burst(pos + Vector3(0, 0.15, 0), color, 1.0, n, 0.7, 0.22, true)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius * 0.4
	p.emission_ring_inner_radius = 0.0
	p.emission_ring_height = 0.05
	p.direction = Vector3(1, 0.25, 0)
	p.spread = 180.0
	p.flatness = 0.8
	p.initial_velocity_min = radius * 2.0
	p.initial_velocity_max = radius * 3.5
	p.damping_min = radius * 3.0
	p.damping_max = radius * 5.0
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.8
	p.emitting = true


## A bright streak across the point of impact, perpendicular to the swing.
func slash(pos: Vector3, across: Vector3, color: Color, length: float) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(length, 0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(color.r * 3.0, color.g * 3.0, color.b * 3.0, 1.0)
	b.material = m
	mi.mesh = b
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	if across.length() > 0.01:
		mi.look_at(pos + across.cross(Vector3.UP).normalized() + Vector3(0, 0.001, 0), Vector3.UP)
		mi.rotate_object_local(Vector3.FORWARD, randf_range(-0.6, 0.6))
	mi.scale = Vector3(0.2, 1, 1)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(mi, "scale", Vector3(1.2, 1.6, 1.6), 0.06)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.18)
	tw.tween_callback(mi.queue_free)


## Something dies: it comes apart into a column of golden light drifting toward the sun.
func dissolve(pos: Vector3, height: float, color: Color, n: int) -> void:
	var p := _burst(pos + Vector3(0, height * 0.5, 0), color, 2.2, n, 2.4, 0.07)
	p.explosiveness = 0.35
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.35, height * 0.5, 0.35) * (height / 1.8)
	p.direction = (Game.sun_dir * 0.6 + Vector3.UP).normalized()
	p.spread = 25.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.6
	p.gravity = Game.sun_dir * 1.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.8
	p.emitting = true
	spark(pos + Vector3(0, height * 0.5, 0), color, n / 3, 0.6)
