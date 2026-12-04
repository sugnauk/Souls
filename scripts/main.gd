extends Node3D
## Builds the test level (a corner of the Ashigara Paddies), lighting, controls,
## the Night-Bearer, three husks, the corner camera and the HUD. Also owns hit-stop.

const Game = preload("res://scripts/game.gd")
const Figure = preload("res://scripts/figure.gd")
const PlayerScript = preload("res://scripts/player.gd")
const HuskScript = preload("res://scripts/husk.gd")
const CamScript = preload("res://scripts/corner_camera.gd")
const HudScript = preload("res://scripts/hud.gd")

const SUN_ELEVATION := 24.0   # degrees above the horizon: low, so shadows run long

var player   # the Night-Bearer
var cam   # the corner camera (untyped so the showcase can change its distance)
var husks: Array = []
var shrine_pos := Vector3(-11.5, 0, 12.5)
var night_sphere: MeshInstance3D
var night_light: OmniLight3D
var lock_marker: MeshInstance3D
var event_text := ""
var event_frames := 0
var lo_res := true

# Showcase mode: run with  -- --showcase=/some/folder  to play a scripted fight and save screenshots.
var showcase_dir := ""
var sc_frame := 0
var sc_releases: Array = []
var sc_telegraph_taken := false


func _ready() -> void:
	process_priority = -10   # runs before the fighters, so hit-stop counts down first
	Game.main = self
	_setup_input()
	_setup_world()
	_build_level()
	# The web renderer has no volumetric fog. Drawn shafts (_build_fake_beams) read as solid slabs
	# with a sun this low, so they're switched off until they're reworked.

	player = PlayerScript.new()
	player.name = "NightBearer"
	add_child(player)
	player.global_position = shrine_pos + Vector3(1.6, 0.1, 1.4)
	player.spawn = player.global_position
	player.rotation.y = PI * 0.75

	cam = CamScript.new()
	cam.target = player
	add_child(cam)
	cam.make_current()
	player.cam = cam

	for spec in [[Vector3(4, 0.1, 6), false], [Vector3(10, 0.1, -3), false], [Vector3(15, 0.1, 7), true]]:
		var h = HuskScript.new()
		h.player = player
		h.spawn = spec[0]
		h.gilded = spec[1]
		add_child(h)
		husks.append(h)

	_build_night_visuals()

	var layer := CanvasLayer.new()
	add_child(layer)
	var hud = HudScript.new()
	hud.player = player
	hud.main = self
	layer.add_child(hud)

	_set_res(true)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--showcase="):
			showcase_dir = a.trim_prefix("--showcase=")
			Engine.max_physics_steps_per_frame = 1   # one game step per drawn frame, so shots land on time
			DirAccess.make_dir_recursive_absolute(showcase_dir)


func _physics_process(_delta: float) -> void:
	if Game.hitstop > 0:
		Game.hitstop -= 1
	if showcase_dir != "":
		_showcase_step()


func _process(_delta: float) -> void:
	if event_frames > 0:
		event_frames -= 1
	if Input.is_action_just_pressed("toggle_render"):
		_set_res(not lo_res)
	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()
	# Night Box sphere follows the player
	var r := Game.night_radius
	night_sphere.visible = r > 0.05
	night_light.visible = r > 0.05
	if r > 0.05:
		night_sphere.global_position = player.global_position + Vector3(0, 0.5, 0)
		night_sphere.scale = Vector3.ONE * r
		night_light.global_position = player.global_position + Vector3(0, 2.5, 0)
	# Lock-on marker
	var t = player.lock_target
	lock_marker.visible = t != null and is_instance_valid(t)
	if lock_marker.visible:
		lock_marker.global_position = t.global_position + Vector3(0, 2.5, 0)
		lock_marker.rotate_y(0.05)


func _set_res(lo: bool) -> void:
	lo_res = lo
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.5 if lo else 1.0


# ---------------- feedback helpers used by the fighters ----------------
func spark(pos: Vector3, color: Color, n: int) -> void:
	var p := CPUParticles3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.08, 0.08, 0.08)
	mesh.material = m
	p.mesh = mesh
	p.amount = n
	p.lifetime = 0.35
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 8.0
	p.gravity = Vector3(0, -14, 0)
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


func slowmo() -> void:
	Engine.time_scale = 0.35
	get_tree().create_timer(0.15, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)


func event(text: String) -> void:
	event_text = text
	event_frames = 70


func reset_husks() -> void:
	for h in husks:
		h.reset()


# ---------------- controls (keyboard + mouse + gamepad) ----------------
func _setup_input() -> void:
	_action("move_left", [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_action("move_right", [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_action("move_forward", [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_action("move_back", [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_action("sprint", [_key(KEY_SHIFT), _joy(JOY_BUTTON_LEFT_STICK)])
	_action("dodge", [_key(KEY_SPACE), _joy(JOY_BUTTON_B)])
	_action("light", [_mouse(MOUSE_BUTTON_LEFT), _key(KEY_J), _joy(JOY_BUTTON_RIGHT_SHOULDER)])
	_action("heavy", [_key(KEY_K), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_action("block", [_mouse(MOUSE_BUTTON_RIGHT), _key(KEY_L), _joy(JOY_BUTTON_LEFT_SHOULDER)])
	_action("lock", [_key(KEY_TAB), _mouse(MOUSE_BUTTON_MIDDLE), _joy(JOY_BUTTON_RIGHT_STICK)])
	_action("night", [_key(KEY_F), _joy(JOY_BUTTON_Y)])
	_action("rest", [_key(KEY_R), _joy(JOY_BUTTON_X)])
	_action("toggle_render", [_key(KEY_F1)])
	_action("toggle_debug", [_key(KEY_F2)])
	_action("toggle_help", [_key(KEY_H)])
	_action("restart", [_key(KEY_F5)])


func _action(action_name: String, events: Array) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.25)
	for e in events:
		InputMap.action_add_event(action_name, e)


func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	return e


func _mouse(b: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b
	return e


func _joy(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e


func _axis(a: JoyAxis, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	return e


# ---------------- sky, sun, fog and sunbeams ----------------
func _setup_world() -> void:
	var e := deg_to_rad(SUN_ELEVATION)
	var h := Vector3(-0.92, 0.0, -0.38).normalized()
	Game.sun_dir = (h * cos(e) + Vector3.UP * sin(e)).normalized()

	var web := OS.has_feature("web")   # the web renderer is brighter and has no volumetric fog
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.33, 0.18, 0.34)
	sm.sky_horizon_color = Color(1.0, 0.62, 0.36)
	sm.ground_horizon_color = Color(0.92, 0.56, 0.36)
	sm.ground_bottom_color = Color(0.3, 0.18, 0.2)
	sm.sun_angle_max = 25.0
	sky.sky_material = sm
	env.sky = sky
	# Shade is filled with cool indigo light: the art direction's rule that blue means safety.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.44, 0.44, 0.72)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = not web
	env.glow_intensity = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color(1.0, 0.66, 0.42)
	env.fog_density = 0.0025
	env.fog_sun_scatter = 0.4
	# Volumetric fog is what turns the low sun into visible beams through the tree, gate and walls.
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color(1.0, 0.88, 0.74)
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 64.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.72, 0.46)
	sun.light_energy = 1.15 if web else 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.light_volumetric_fog_energy = 1.8
	add_child(sun)
	sun.global_transform = Transform3D(Basis.looking_at(-Game.sun_dir, Vector3.UP), Vector3.ZERO)


# ---------------- level geometry ----------------
func _block(size: Vector3, pos: Vector3, color: Color, rough: float = 1.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	body.position = pos
	var mi := MeshInstance3D.new()
	mi.mesh = Figure.box(size)
	mi.material_override = Figure.mat(color, rough)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	return body


func _solid(size: Vector3, pos: Vector3) -> void:
	# Invisible collider: blocks movement or casts gameplay shade.
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	body.position = pos
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)


func _deco(mesh: Mesh, pos: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Figure.mat(color)
	add_child(mi)
	mi.position = pos
	mi.rotation = rot
	return mi


func _cone(r: float, h: float, segs: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


func _build_level() -> void:
	var stone := Color(0.55, 0.51, 0.47)
	var verm := Color(0.85, 0.25, 0.12)

	# Ground and the path (the path is a thick slab, not a flat plane, so it never flickers)
	_block(Vector3(90, 1, 90), Vector3(0, -0.5, 0), Color(0.42, 0.46, 0.2))
	_deco(Figure.box(Vector3(3.2, 0.06, 30)), Vector3(0, 0.03, 8), Color(0.74, 0.6, 0.38))

	# Torii gate
	_block(Vector3(0.45, 5.2, 0.45), Vector3(-2.3, 2.6, -2), verm)
	_block(Vector3(0.45, 5.2, 0.45), Vector3(2.3, 2.6, -2), verm)
	_block(Vector3(5.6, 0.25, 0.25), Vector3(0, 4.25, -2), verm)
	_block(Vector3(6.8, 0.35, 0.55), Vector3(0, 5.2, -2), verm)
	_block(Vector3(7.3, 0.22, 0.6), Vector3(0, 5.46, -2), Color(0.14, 0.1, 0.1))

	# Great camphor tree. Its canopy has a hidden collider so it casts gameplay shade.
	# The tree stands toward the sun from the shrine, at exactly the distance where its canopy's
	# long evening shadow lands on the shrine. That makes the Shade Shrine genuinely shaded.
	var canopy_y := 7.5
	var toward_sun := Vector3(Game.sun_dir.x, 0, Game.sun_dir.z).normalized()
	var tree := shrine_pos + toward_sun * (canopy_y / tan(deg_to_rad(SUN_ELEVATION)))
	tree.y = 0.0
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.7
	trunk.bottom_radius = 1.1
	trunk.height = 7.0
	trunk.radial_segments = 6
	_deco(trunk, tree + Vector3(0, 3.5, 0), Color(0.35, 0.23, 0.16))
	_solid(Vector3(1.6, 7, 1.6), tree + Vector3(0, 3.5, 0))
	var leaf_spots := [[0, 7.5, 0, 4.8], [3.5, 7.0, 1.5, 3.8], [-3.5, 7.2, -1.5, 3.6], [1, 9.4, -1, 3.4], [-2, 8.8, 2.5, 3.4], [2.5, 8.6, -3, 3.2], [-1, 6.6, 3.5, 3.0]]
	for i in leaf_spots.size():
		var l: Array = leaf_spots[i]
		var s := SphereMesh.new()
		s.radius = l[3]
		s.height = l[3] * 1.7
		s.radial_segments = 7
		s.rings = 3
		_deco(s, tree + Vector3(l[0], l[1], l[2]), Color(0.24, 0.36, 0.17) if i % 2 == 0 else Color(0.3, 0.42, 0.18), Vector3(0, i, 0))
	_solid(Vector3(11, 3.5, 11), tree + Vector3(0, canopy_y, 0))
	var rope := TorusMesh.new()
	rope.inner_radius = 0.95
	rope.outer_radius = 1.2
	_deco(rope, tree + Vector3(0, 2.4, 0), Color(0.88, 0.79, 0.55))

	# Shade Shrine
	_block(Vector3(1.6, 0.5, 1.4), shrine_pos + Vector3(0, 0.25, 0), stone)
	_deco(Figure.box(Vector3(1.0, 0.9, 0.9)), shrine_pos + Vector3(0, 0.95, 0), Color(0.48, 0.31, 0.22))
	var roof := PrismMesh.new()
	roof.size = Vector3(1.5, 0.6, 1.2)
	_deco(roof, shrine_pos + Vector3(0, 1.7, 0), Color(0.29, 0.2, 0.16))
	var candle := OmniLight3D.new()
	candle.light_color = Color(1.0, 0.7, 0.4)
	candle.light_energy = 1.2
	candle.omni_range = 3.0
	add_child(candle)
	candle.position = shrine_pos + Vector3(0, 1.2, 0.6)

	# Stone lanterns and a low wall: cover, and strips of shade to fight in
	for p in [Vector3(3.5, 0, 3), Vector3(-3.5, 0, 3), Vector3(12, 0, 2.5), Vector3(6, 0, 12)]:
		_block(Vector3(0.9, 0.3, 0.9), p + Vector3(0, 0.15, 0), stone)
		_block(Vector3(0.3, 1.2, 0.3), p + Vector3(0, 0.9, 0), stone)
		_block(Vector3(0.7, 0.55, 0.7), p + Vector3(0, 1.75, 0), Color(0.6, 0.56, 0.5))
		_deco(_cone(0.65, 0.45, 4), p + Vector3(0, 2.25, 0), stone, Vector3(0, PI / 4, 0))
	_block(Vector3(0.8, 1.9, 9.0), Vector3(7.5, 0.95, -8.5), stone)

	# Farmhouse
	var house := Vector3(17, 0, -13)
	_block(Vector3(7, 3.4, 6), house + Vector3(0, 1.7, 0), Color(0.7, 0.58, 0.42))
	var thatch := PrismMesh.new()
	thatch.size = Vector3(8.4, 3.0, 7.0)
	_deco(thatch, house + Vector3(0, 4.9, 0), Color(0.55, 0.42, 0.24))
	_solid(Vector3(8, 2.5, 6.5), house + Vector3(0, 4.6, 0))

	# Rice terraces stepping up behind the arena, with water that catches the sun
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.78, 0.55, 0.33)
	water.roughness = 0.08
	water.metallic = 0.3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _cone(0.13, 0.6, 4)
	var spots: Array = []
	for i in 5:
		var top := 0.8 + i * 1.3
		var zc := -22.0 - i * 6.0
		_block(Vector3(70, top, 6), Vector3(0, top / 2.0, zc), Color(0.45, 0.32, 0.2))
		var wm := MeshInstance3D.new()
		wm.mesh = Figure.box(Vector3(68, 0.06, 5))
		wm.material_override = water
		add_child(wm)
		wm.position = Vector3(0, top + 0.03, zc)
		var x := -33.0
		while x <= 33.0:
			var z := -2.0
			while z <= 2.0:
				spots.append(Vector3(x + randf_range(-0.2, 0.2), top + 0.3, zc + z))
				z += 1.0
			x += 1.2
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, randf() * TAU), spots[i]))
	var rice := MultiMeshInstance3D.new()
	rice.multimesh = mm
	rice.material_override = Figure.mat(Color(0.56, 0.62, 0.23))
	add_child(rice)

	# Distant mountains and Mount Hinokura
	for i in 8:
		_deco(_cone(randf_range(30, 55), randf_range(30, 70), 6), Vector3(-160 + i * 45, 15, -150 + randf_range(-20, 20)), Color(0.57, 0.36, 0.42))
	_deco(_cone(70, 130, 7), Vector3(70, 65, -220), Color(0.54, 0.31, 0.41))
	_deco(_cone(22, 42, 7), Vector3(70, 109, -220), Color(1.0, 0.9, 0.84))

	# Invisible boundary
	_solid(Vector3(90, 6, 1), Vector3(0, 3, 40))
	_solid(Vector3(90, 6, 1), Vector3(0, 3, -19))
	_solid(Vector3(1, 6, 90), Vector3(40, 3, 0))
	_solid(Vector3(1, 6, 90), Vector3(-40, 3, 0))


func _build_night_visuals() -> void:
	night_sphere = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 24
	s.rings = 12
	night_sphere.mesh = s
	var m := StandardMaterial3D.new()
	# Multiply blending darkens and tints everything inside the sphere: moonlight, not a bubble.
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_BACK
	m.no_depth_test = false
	m.albedo_color = Color(0.66, 0.7, 1.0, 1.0) if OS.has_feature("web") else Color(0.42, 0.48, 1.0, 1.0)
	night_sphere.material_override = m
	night_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	night_sphere.visible = false
	add_child(night_sphere)

	night_light = OmniLight3D.new()
	night_light.light_color = Color(0.5, 0.55, 1.0)
	night_light.light_energy = 3.0
	night_light.omni_range = 7.0
	night_light.visible = false
	add_child(night_light)

	lock_marker = MeshInstance3D.new()
	var mk := PrismMesh.new()
	mk.size = Vector3(0.35, 0.35, 0.1)
	lock_marker.mesh = mk
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.0, 0.82, 0.4)
	lock_marker.material_override = mm
	lock_marker.rotation.z = PI
	lock_marker.visible = false
	add_child(lock_marker)


# ---------------- web build: drawn light shafts instead of volumetric fog ----------------
const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.74, 0.44, 1.0);
uniform float strength = 0.06;
void fragment() {
	float along = smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.65, UV.y);
	float core = pow(abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = tint.rgb * along * core * strength;
}
"""


func _build_fake_beams() -> void:
	var sh := Shader.new()
	sh.code = BEAM_SHADER
	# Ground points where a beam lands: through the camphor canopy, the torii and the open field.
	var spots := [
		[Vector3(-11.0, 0, 9.5), 1.1], [Vector3(-12.5, 0, 6.0), 0.8], [Vector3(-9.5, 0, 12.0), 0.7],
		[Vector3(1.0, 0, -1.0), 1.2], [Vector3(6.0, 0, 4.0), 1.5], [Vector3(11.0, 0, -6.0), 1.3],
		[Vector3(-4.0, 0, 9.0), 1.0], [Vector3(15.0, 0, 3.0), 1.1],
	]
	for spot in spots:
		var beam_len := 22.0
		var c := CylinderMesh.new()
		c.top_radius = spot[1] * 1.1
		c.bottom_radius = spot[1] * 0.6
		c.height = beam_len
		c.radial_segments = 10
		c.rings = 1
		var m := ShaderMaterial.new()
		m.shader = sh
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		# Point the cylinder's long axis along the sunlight, with its foot on the ground.
		var up := Game.sun_dir
		var side := up.cross(Vector3.FORWARD).normalized()
		var fwd := side.cross(up).normalized()
		mi.global_transform = Transform3D(Basis(side, up, fwd), spot[0] + up * (beam_len * 0.5))


# ---------------- showcase: a scripted fight that saves screenshots ----------------
func _tap(action: String) -> void:
	Input.action_press(action)
	sc_releases.append(action)


func _hold(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(showcase_dir.path_join(shot_name + ".png"))
	print("showcase: saved ", shot_name)


func _showcase_step() -> void:
	for a in sc_releases:
		Input.action_release(a)
	sc_releases.clear()
	sc_frame += 1
	var f := sc_frame
	if f == 100:
		_shot("01-shade-shrine")
	elif f == 110:
		# Walk out of the shade toward the husks.
		_hold("move_right", true)
	elif f == 200:
		_shot("02-into-the-sun")
	elif f == 230:
		_hold("move_right", false)
		player.global_position = Vector3(1.5, 0.1, 9.0)
	elif f == 240:
		_tap("lock")
	elif f == 300:
		_shot("03-locked-on")
	elif f == 320:
		_tap("light")
	elif f == 331:
		_shot("04-light-attack")
	elif f == 345:
		_tap("light")
	elif f == 370:
		_tap("heavy")
	elif f == 390:
		_shot("05-heavy-attack")
	elif f == 430:
		_tap("night")
	elif f == 470:
		_shot("06-night-box")
	elif f == 560:
		_tap("dodge")
	elif f == 566:
		_shot("07-dodge-roll")
	elif f == 640:
		_hold("block", true)
	elif f == 700:
		_shot("08-blocking")
		_hold("block", false)
	elif f == 760:
		cam.dist = 42.0
		_set_res(false)
	elif f == 830:
		_shot("09-overview-full-res")
	elif f == 850:
		cam.dist = 21.0
		_set_res(true)
	elif f == 1400:
		print("showcase: done")
		get_tree().quit()
	# Catch an enemy telegraph the first time one is clearly winding up.
	if not sc_telegraph_taken and f > 240:
		for h in husks:
			if h.state == 2 and h.frame >= 16.0:
				sc_telegraph_taken = true
				_shot("10-enemy-telegraph")
				break
