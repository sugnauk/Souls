extends Node3D
## Builds the Ashigara Paddies test level, its light, sound and life; spawns the Night-Bearer,
## the husks and the Scarecrow Lord; and runs the title screen, banners, embers and hit-stop.

const Game = preload("res://scripts/game.gd")
const Figure = preload("res://scripts/figure.gd")
const PlayerScript = preload("res://scripts/player.gd")
const HuskScript = preload("res://scripts/husk.gd")
const CamScript = preload("res://scripts/corner_camera.gd")
const HudScript = preload("res://scripts/hud.gd")
const SfxScript = preload("res://scripts/sfx.gd")
const FxScript = preload("res://scripts/fx.gd")

const SUN_ELEVATION := 24.0   # degrees above the horizon: low, so shadows run long

var player
var cam
var hud
var husks: Array = []
var boss = null
var shrine_pos := Vector3(-11.5, 0, 12.5)
var boss_pos := Vector3(25, 0.1, 25)
var tree := Vector3.ZERO
var toward_sun := Vector3.FORWARD
var web := false
var night_sphere: MeshInstance3D
var night_light: OmniLight3D
var lock_marker: MeshInstance3D
var lo_res := true

# Messages, banners and screen flashes read by the HUD.
var event_text := ""
var event_frames := 0
var banner_text := ""
var banner_sub := ""
var banner_color := Color(1, 0.85, 0.5)
var banner_t := 0.0
var banner_len := 0.0
var flash_color := Color(1, 1, 1)
var flash_a := 0.0
var title_a := 1.0
var boss_bar_on := false
var embers_drop = null      # {"node": Node3D, "amount": int}

# Showcase mode: run with  -- --showcase=/some/folder  to play a scripted fight and save screenshots.
var showcase_dir := ""
var sc_frame := 0
var sc_releases: Array = []
var sc_telegraph_taken := false


func _ready() -> void:
	process_priority = -10   # runs before the fighters, so hit-stop counts down first
	web = OS.has_feature("web")
	Game.main = self
	Game.mode = "title"
	Game.cam_mode = "title"
	Game.hitstop = 0
	Game.night_radius = 0.0
	var sfx = SfxScript.new()
	add_child(sfx)
	Game.sfx = sfx
	var fx = FxScript.new()
	add_child(fx)
	Game.fx = fx
	_setup_input()
	_setup_world()
	_build_level()
	_build_life()

	player = PlayerScript.new()
	player.name = "NightBearer"
	add_child(player)
	player.global_position = shrine_pos + Vector3(1.4, 0.1, 1.2)
	player.spawn = player.global_position
	player.rotation.y = atan2(-toward_sun.x, -toward_sun.z)   # facing the sun

	cam = CamScript.new()
	cam.target = player
	cam.title_pos = shrine_pos - toward_sun * 7.5 + Vector3(0, 1.5, 0) + toward_sun.cross(Vector3.UP) * 2.5
	cam.title_look = shrine_pos + toward_sun * 40.0 + Vector3(0, 9.0, 0)
	add_child(cam)
	cam.global_transform = Transform3D(Basis.looking_at(cam.title_look - cam.title_pos, Vector3.UP), cam.title_pos)
	cam.make_current()
	player.cam = cam

	for spec in [[Vector3(4, 0.1, 6), "husk"], [Vector3(10, 0.1, -3), "husk"], [Vector3(-2, 0.1, -7), "husk"], [Vector3(15, 0.1, 7), "gilded"], [boss_pos, "boss"]]:
		var h = HuskScript.new()
		h.player = player
		h.spawn = spec[0]
		h.kind = spec[1]
		add_child(h)
		husks.append(h)
		if spec[1] == "boss":
			boss = h
			cam.boss = h

	_build_night_visuals()

	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HudScript.new()
	hud.player = player
	hud.main = self
	layer.add_child(hud)

	_set_res(true)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--showcase="):
			showcase_dir = a.trim_prefix("--showcase=")
			DirAccess.make_dir_recursive_absolute(showcase_dir)
			Engine.max_physics_steps_per_frame = 1   # one game step per drawn frame, so shots land on time


func _input(event: InputEvent) -> void:
	if Game.mode != "title" or title_a < 0.99:
		return
	var pressed := (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed()
	if pressed:
		_start_game()
		get_viewport().set_input_as_handled()


func _start_game() -> void:
	Game.mode = "play"
	Game.cam_mode = "play"
	player.stand_up()
	Game.play("rest", -2.0, 0.0, 0.8)
	get_tree().create_timer(1.6).timeout.connect(func(): banner("Ashigara Paddies", "Where the rice never ripens", Color(1.0, 0.86, 0.55), 4.0))


func _physics_process(_delta: float) -> void:
	if Game.hitstop > 0:
		Game.hitstop -= 1
	if showcase_dir != "":
		_showcase_step()


func _process(delta: float) -> void:
	if event_frames > 0:
		event_frames -= 1
	if banner_t > 0.0:
		banner_t = maxf(banner_t - delta, 0.0)
	flash_a = maxf(flash_a - delta * 2.5, 0.0)
	if Game.mode == "play":
		title_a = maxf(title_a - delta * 0.8, 0.0)
	if Input.is_action_just_pressed("toggle_render"):
		_set_res(not lo_res)
	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()

	# Night Box sphere follows the player.
	var r := Game.night_radius
	night_sphere.visible = r > 0.05
	night_light.visible = r > 0.05
	if r > 0.05:
		night_sphere.global_position = player.global_position + Vector3(0, 0.5, 0)
		night_sphere.scale = Vector3.ONE * r
		night_light.global_position = player.global_position + Vector3(0, 2.5, 0)

	# Lock-on marker.
	var t = player.lock_target
	lock_marker.visible = t != null and is_instance_valid(t)
	if lock_marker.visible:
		lock_marker.global_position = t.global_position + Vector3(0, 2.5 * t.size_scale, 0)
		lock_marker.rotate_y(3.0 * delta)

	# Boss music follows the fight.
	Game.sfx.music_on = boss != null and boss.active and boss.is_alive() and player.is_alive()
	boss_bar_on = Game.sfx.music_on

	# Recover dropped embers by walking into them.
	if embers_drop != null and player.is_alive():
		var node: Node3D = embers_drop.node
		if player.global_position.distance_to(node.global_position) < 1.3:
			player.add_embers(int(embers_drop.amount))
			Game.play("embers", 0.0, 0.0)
			Game.fx.motes(node.global_position + Vector3(0, 0.5, 0), Color(1.0, 0.7, 0.35), 30, 1.4, 0.6)
			event("Dusk Embers recovered")
			node.queue_free()
			embers_drop = null


func _set_res(lo: bool) -> void:
	lo_res = lo
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.5 if lo else 1.0


# ---------------- messages and moments ----------------
func event(text: String) -> void:
	event_text = text
	event_frames = 70


func banner(text: String, sub: String, color: Color, seconds: float) -> void:
	banner_text = text
	banner_sub = sub
	banner_color = color
	banner_t = seconds
	banner_len = seconds


func flash(color: Color, alpha: float) -> void:
	flash_color = color
	flash_a = maxf(flash_a, alpha)


func slowmo(scale: float = 0.35, seconds: float = 0.15) -> void:
	Engine.time_scale = scale
	get_tree().create_timer(seconds, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)


func boss_awake(_b) -> void:
	banner("The Scarecrow Lord", "Guardian of the rice that never ripens", Color(1.0, 0.6, 0.35), 3.5)


func on_enemy_killed(e, amount: int) -> void:
	Game.play("embers", -4.0, 0.05)
	if e.kind == "boss":
		Game.play("victory", 2.0, 0.0)
		slowmo(0.25, 1.2)
		flash(Color(1.0, 0.9, 0.7), 0.6)
		get_tree().create_timer(1.2).timeout.connect(func(): banner("At Rest", "The Scarecrow Lord is put to rest  ·  %d Dusk Embers" % amount, Color(1.0, 0.86, 0.5), 5.0))


func on_player_death(pos: Vector3, amount: int) -> void:
	slowmo(0.3, 1.0)
	flash(Color(1.0, 0.85, 0.6), 0.5)
	get_tree().create_timer(1.0).timeout.connect(func(): banner("Dissolved Into Light", "", Color(0.95, 0.55, 0.35), 3.2))
	# The previous drop is lost for good; this death leaves a new one.
	if embers_drop != null:
		embers_drop.node.queue_free()
		embers_drop = null
	if amount > 0:
		_drop_embers(pos, amount)


func _drop_embers(pos: Vector3, amount: int) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = Vector3(pos.x, 0.05, pos.z)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.25)
	l.light_energy = 2.5
	l.omni_range = 3.0
	l.position = Vector3(0, 0.6, 0)
	n.add_child(l)
	var p := CPUParticles3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(2.4, 1.3, 0.5)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.06, 0.06)
	mesh.material = m
	p.mesh = mesh
	p.amount = 24
	p.lifetime = 1.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.4
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0, 0.4, 0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	n.add_child(p)
	embers_drop = {"node": n, "amount": amount}


func reset_world(rested: bool) -> void:
	for h in husks:
		h.reset()
	if rested and boss != null and boss.defeated:
		pass


# ---------------- controls (keyboard + mouse + gamepad) ----------------
func _setup_input() -> void:
	_action("move_left", [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_action("move_right", [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_action("move_forward", [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_action("move_back", [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_action("sprint", [_key(KEY_SHIFT), _joy(JOY_BUTTON_LEFT_STICK)])
	_action("dodge", [_key(KEY_SPACE), _joy(JOY_BUTTON_B)])
	_action("light", [_mouse(MOUSE_BUTTON_LEFT), _key(KEY_J), _joy(JOY_BUTTON_RIGHT_SHOULDER)])
	_action("heavy", [_key(KEY_K), _mouse(MOUSE_BUTTON_XBUTTON1), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_action("block", [_mouse(MOUSE_BUTTON_RIGHT), _key(KEY_L), _joy(JOY_BUTTON_LEFT_SHOULDER)])
	_action("lock", [_key(KEY_TAB), _mouse(MOUSE_BUTTON_MIDDLE), _joy(JOY_BUTTON_RIGHT_STICK)])
	_action("night", [_key(KEY_F), _joy(JOY_BUTTON_Y)])
	_action("rest", [_key(KEY_R), _joy(JOY_BUTTON_X)])
	_action("menu_1", [_key(KEY_1), _joy(JOY_BUTTON_DPAD_LEFT)])
	_action("menu_2", [_key(KEY_2), _joy(JOY_BUTTON_DPAD_UP)])
	_action("menu_3", [_key(KEY_3), _joy(JOY_BUTTON_DPAD_RIGHT)])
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


# ---------------- sky, sun, fog, colour ----------------
func _setup_world() -> void:
	var e := deg_to_rad(SUN_ELEVATION)
	var h := Vector3(-0.92, 0.0, -0.38).normalized()
	Game.sun_dir = (h * cos(e) + Vector3.UP * sin(e)).normalized()
	toward_sun = h

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.26, 0.16, 0.36)
	sm.sky_horizon_color = Color(1.0, 0.6, 0.34)
	sm.sky_curve = 0.12
	sm.ground_horizon_color = Color(0.95, 0.55, 0.34)
	sm.ground_bottom_color = Color(0.3, 0.18, 0.2)
	sm.sun_angle_max = 18.0
	sm.sun_curve = 0.08
	sky.sky_material = sm
	env.sky = sky
	# Shade is filled with cool indigo light: the art direction's rule that blue means safety.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.44, 0.44, 0.72)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	env.glow_enabled = not web
	env.glow_intensity = 0.5
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.04
	env.fog_enabled = true
	env.fog_light_color = Color(1.0, 0.66, 0.42)
	env.fog_density = 0.0022
	env.fog_sun_scatter = 0.5
	if not web:
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 1.6
		env.ssr_enabled = true
		# Volumetric fog turns the low sun into visible beams through the tree, bamboo and gate.
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.005
		env.volumetric_fog_albedo = Color(1.0, 0.88, 0.74)
		env.volumetric_fog_anisotropy = 0.7
		env.volumetric_fog_length = 80.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.72, 0.46)
	sun.light_energy = 1.15 if web else 1.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.light_volumetric_fog_energy = 2.2
	sun.light_angular_distance = 1.5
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


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _cone(r: float, h: float, segs: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


func _fog_volume(pos: Vector3, size: Vector3, density: float) -> void:
	if web:
		return
	var fv := FogVolume.new()
	fv.size = size
	var fm := FogMaterial.new()
	fm.density = density
	fm.albedo = Color(1.0, 0.9, 0.78)
	fm.edge_fade = 0.6
	fv.material = fm
	add_child(fv)
	fv.position = pos


func _build_level() -> void:
	var stone := Color(0.55, 0.51, 0.47)
	var verm := Color(0.85, 0.25, 0.12)

	# Ground, a far horizon plane, and the path (a slab, so it never flickers).
	_block(Vector3(90, 1, 90), Vector3(0, -0.5, 0), Color(0.42, 0.46, 0.2))
	_deco(Figure.box(Vector3(1800, 0.1, 1800)), Vector3(0, -0.12, 0), Color(0.44, 0.44, 0.22))
	_deco(Figure.box(Vector3(3.2, 0.06, 30)), Vector3(0, 0.03, 8), Color(0.74, 0.6, 0.38))
	for i in 9:
		_deco(Figure.box(Vector3(1.2, 0.08, 0.8)), Vector3(randf_range(-0.8, 0.8), 0.05, -5.0 + i * 3.1), Color(0.72, 0.6, 0.45), Vector3(0, randf_range(-0.3, 0.3), 0))

	# Torii gate
	_block(Vector3(0.45, 5.2, 0.45), Vector3(-2.3, 2.6, -2), verm)
	_block(Vector3(0.45, 5.2, 0.45), Vector3(2.3, 2.6, -2), verm)
	_block(Vector3(5.6, 0.25, 0.25), Vector3(0, 4.25, -2), verm)
	_block(Vector3(6.8, 0.35, 0.55), Vector3(0, 5.2, -2), verm)
	_block(Vector3(7.3, 0.22, 0.6), Vector3(0, 5.46, -2), Color(0.14, 0.1, 0.1))
	_fog_volume(Vector3(0, 3.5, -2), Vector3(9, 7, 5), 0.03)

	# The great camphor tree stands toward the sun from the shrine, at exactly the distance where
	# its canopy's long evening shadow lands on the shrine: the Shade Shrine is genuinely shaded.
	var canopy_y := 7.5
	tree = shrine_pos + toward_sun * (canopy_y / tan(deg_to_rad(SUN_ELEVATION)))
	tree.y = 0.0
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.7
	trunk.bottom_radius = 1.2
	trunk.height = 7.5
	trunk.radial_segments = 7
	_deco(trunk, tree + Vector3(0, 3.75, 0), Color(0.33, 0.22, 0.16))
	_solid(Vector3(1.6, 7, 1.6), tree + Vector3(0, 3.5, 0))
	for b in [[2.4, 5.8, 0.8, -0.9], [-2.2, 6.2, -0.6, 0.8], [0.4, 6.6, 2.2, 0.3]]:
		_deco(Figure.box(Vector3(0.35, 3.2, 0.35)), tree + Vector3(b[0] * 0.5, b[1], b[2] * 0.5), Color(0.33, 0.22, 0.16), Vector3(0, b[3], b[0] * -0.25))
	var leaf_spots := [[0, 7.5, 0, 4.8], [3.5, 7.0, 1.5, 3.8], [-3.5, 7.2, -1.5, 3.6], [1, 9.4, -1, 3.4], [-2, 8.8, 2.5, 3.4], [2.5, 8.6, -3, 3.2], [-1, 6.6, 3.5, 3.0], [4, 8.2, -1.5, 2.6]]
	for i in leaf_spots.size():
		var l: Array = leaf_spots[i]
		var s := SphereMesh.new()
		s.radius = l[3]
		s.height = l[3] * 1.6
		s.radial_segments = 7
		s.rings = 3
		var shades := [Color(0.24, 0.36, 0.17), Color(0.3, 0.43, 0.18), Color(0.36, 0.46, 0.2)]
		_deco(s, tree + Vector3(l[0], l[1], l[2]), shades[i % 3], Vector3(0, i, 0))
	_solid(Vector3(11, 3.5, 11), tree + Vector3(0, canopy_y, 0))
	_fog_volume(tree + Vector3(-toward_sun.x * 6.0, 4.0, -toward_sun.z * 6.0), Vector3(18, 9, 16), 0.035)
	var rope := TorusMesh.new()
	rope.inner_radius = 0.98
	rope.outer_radius = 1.22
	_deco(rope, tree + Vector3(0, 2.4, 0), Color(0.88, 0.79, 0.55))
	for i in 5:
		var ang := i * TAU / 5.0
		_deco(Figure.box(Vector3(0.12, 0.35, 0.03)), tree + Vector3(cos(ang) * 1.22, 2.15, sin(ang) * 1.22), Color(0.97, 0.96, 0.92), Vector3(0, -ang, 0))

	# Shade Shrine
	_block(Vector3(1.6, 0.5, 1.4), shrine_pos + Vector3(0, 0.25, 0), stone)
	_deco(Figure.box(Vector3(1.0, 0.9, 0.9)), shrine_pos + Vector3(0, 0.95, 0), Color(0.48, 0.31, 0.22))
	var roof := PrismMesh.new()
	roof.size = Vector3(1.5, 0.6, 1.2)
	_deco(roof, shrine_pos + Vector3(0, 1.7, 0), Color(0.29, 0.2, 0.16))
	var candle := OmniLight3D.new()
	candle.light_color = Color(1.0, 0.65, 0.35)
	candle.light_energy = 1.6
	candle.omni_range = 3.5
	add_child(candle)
	candle.position = shrine_pos + Vector3(0, 1.1, 0.7)
	_deco(Figure.box(Vector3(0.1, 0.18, 0.1)), shrine_pos + Vector3(0.2, 1.0, 0.5), Color(1, 0.9, 0.7)).material_override = _glow(Color(1.0, 0.75, 0.4), 4.0)

	# Stone lanterns and a low wall: cover, and strips of shade to fight in.
	for p in [Vector3(3.5, 0, 3), Vector3(-3.5, 0, 3), Vector3(12, 0, 2.5), Vector3(6, 0, 12)]:
		_block(Vector3(0.9, 0.3, 0.9), p + Vector3(0, 0.15, 0), stone)
		_block(Vector3(0.3, 1.2, 0.3), p + Vector3(0, 0.9, 0), stone)
		_block(Vector3(0.7, 0.55, 0.7), p + Vector3(0, 1.75, 0), Color(0.6, 0.56, 0.5))
		_deco(Figure.box(Vector3(0.4, 0.3, 0.72)), p + Vector3(0, 1.75, 0), Color(1, 0.8, 0.5)).material_override = _glow(Color(1.0, 0.7, 0.38), 2.5)
		_deco(_cone(0.65, 0.45, 4), p + Vector3(0, 2.25, 0), stone, Vector3(0, PI / 4, 0))
	_block(Vector3(0.8, 1.9, 9.0), Vector3(7.5, 0.95, -8.5), stone)

	# Paper lanterns along the path.
	for i in 6:
		for side in [-1.0, 1.0]:
			var lp := Vector3(2.4 * side, 0, 3.0 + i * 3.6)
			_deco(Figure.box(Vector3(0.12, 1.6, 0.12)), lp + Vector3(0, 0.8, 0), Color(0.25, 0.17, 0.12))
			var lantern := CylinderMesh.new()
			lantern.top_radius = 0.18
			lantern.bottom_radius = 0.18
			lantern.height = 0.42
			lantern.radial_segments = 8
			_deco(lantern, lp + Vector3(0, 1.75, 0), Color(1, 0.8, 0.5)).material_override = _glow(Color(1.0, 0.42, 0.18), 2.2)
			if i % 2 == 0 and side > 0:
				var ll := OmniLight3D.new()
				ll.light_color = Color(1.0, 0.6, 0.3)
				ll.light_energy = 0.9
				ll.omni_range = 4.0
				add_child(ll)
				ll.position = lp + Vector3(-2.4 * side, 1.6, 0)

	# Farmhouse
	var house := Vector3(17, 0, -13)
	_block(Vector3(7, 3.4, 6), house + Vector3(0, 1.7, 0), Color(0.7, 0.58, 0.42))
	var thatch := PrismMesh.new()
	thatch.size = Vector3(8.4, 3.0, 7.0)
	_deco(thatch, house + Vector3(0, 4.9, 0), Color(0.55, 0.42, 0.24))
	_solid(Vector3(8, 2.5, 6.5), house + Vector3(0, 4.6, 0))
	_deco(Figure.box(Vector3(1.4, 1.2, 0.1)), house + Vector3(-1.5, 1.6, 3.02), Color(1, 0.75, 0.4)).material_override = _glow(Color(1.0, 0.7, 0.4), 1.5)

	# Rice terraces stepping up behind the arena, with water that mirrors the sky.
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.7, 0.5, 0.34)
	water.roughness = 0.04
	water.metallic = 0.5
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
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _cone(0.13, 0.6, 4)
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, randf() * TAU), spots[i]))
	var rice := MultiMeshInstance3D.new()
	rice.multimesh = mm
	rice.material_override = Figure.mat(Color(0.56, 0.62, 0.23))
	add_child(rice)

	# Bamboo grove: striped shade and shafts of light.
	var grove := Vector3(-30, 0, -8)
	var stalks := MultiMesh.new()
	stalks.transform_format = MultiMesh.TRANSFORM_3D
	var stalk := CylinderMesh.new()
	stalk.top_radius = 0.1
	stalk.bottom_radius = 0.13
	stalk.height = 1.0
	stalk.radial_segments = 6
	stalks.mesh = stalk
	stalks.instance_count = 70
	var tops := MultiMesh.new()
	tops.transform_format = MultiMesh.TRANSFORM_3D
	var leafball := SphereMesh.new()
	leafball.radius = 1.0
	leafball.height = 1.0
	leafball.radial_segments = 6
	leafball.rings = 3
	tops.mesh = leafball
	tops.instance_count = 70
	for i in 70:
		var bp := grove + Vector3(randf_range(-6, 6), 0, randf_range(-9, 9))
		var hgt := randf_range(8.0, 12.5)
		var tilt := Basis(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized(), randf_range(0.0, 0.08))
		stalks.set_instance_transform(i, Transform3D(tilt.scaled(Vector3(1, hgt, 1)), bp + Vector3(0, hgt * 0.5, 0)))
		tops.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(1.6, 0.7, 1.6)), bp + tilt * Vector3(0, hgt, 0)))
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = stalks
	smi.material_override = Figure.mat(Color(0.45, 0.58, 0.26))
	add_child(smi)
	var tmi := MultiMeshInstance3D.new()
	tmi.multimesh = tops
	tmi.material_override = Figure.mat(Color(0.33, 0.47, 0.2))
	add_child(tmi)
	_solid(Vector3(12, 2.5, 18), grove + Vector3(0, 9.5, 0))
	_fog_volume(grove + Vector3(0, 5, 0), Vector3(16, 10, 22), 0.03)

	# The Scarecrow Lord's field: tall unripe rice and leaning scarecrow poles.
	for i in 10:
		var ang := i * TAU / 10.0
		var pp := boss_pos + Vector3(cos(ang) * 9.5, 0, sin(ang) * 9.5)
		_deco(Figure.box(Vector3(0.18, 2.6, 0.18)), pp + Vector3(0, 1.3, 0), Color(0.36, 0.25, 0.15), Vector3(randf_range(-0.15, 0.15), 0, randf_range(-0.15, 0.15)))
		_deco(Figure.box(Vector3(1.4, 0.12, 0.12)), pp + Vector3(0, 2.1, 0), Color(0.36, 0.25, 0.15), Vector3(0, ang, 0))

	# Distant mountains all round, and Mount Hinokura silhouetted against the sun.
	for i in 16:
		var ang := i * TAU / 16.0 + randf_range(-0.1, 0.1)
		var dd := randf_range(330, 430)
		_deco(_cone(randf_range(60, 110), randf_range(60, 140), 6), Vector3(cos(ang) * dd, 20, sin(ang) * dd), Color(0.5, 0.34, 0.42), Vector3(0, randf() * 3, 0))
	var side_dir := toward_sun.cross(Vector3.UP)
	var hk := toward_sun * 360.0 + side_dir * 70.0
	_deco(_cone(120, 230, 7), hk + Vector3(0, 110, 0), Color(0.46, 0.28, 0.38))
	_deco(_cone(38, 72, 7), hk + Vector3(0, 189, 0), Color(1.0, 0.9, 0.84))
	var gold := _glow(Color(1.0, 0.78, 0.3), 1.5)
	_deco(Figure.box(Vector3(22, 6, 16)), hk + Vector3(0, 250, 0), Color(1, 0.8, 0.3)).material_override = gold

	# Invisible boundary
	_solid(Vector3(90, 6, 1), Vector3(0, 3, 40))
	_solid(Vector3(90, 6, 1), Vector3(0, 3, -19))
	_solid(Vector3(1, 6, 90), Vector3(40, 3, 0))
	_solid(Vector3(1, 6, 90), Vector3(-40, 3, 0))


# ---------------- grass, falling leaves, floating light ----------------
const GRASS_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform vec3 base_col : source_color = vec3(0.22, 0.28, 0.10);
uniform vec3 tip_col : source_color = vec3(0.70, 0.62, 0.30);
uniform vec3 tip_col2 : source_color = vec3(0.46, 0.52, 0.20);
varying float h;
varying float hue;
void vertex() {
	h = clamp(VERTEX.y / 0.45, 0.0, 1.0);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hue = 0.5 + 0.5 * sin(wp.x * 0.21 + sin(wp.z * 0.17) * 2.0);
	float w = sin(TIME * 1.6 + wp.x * 0.35 + wp.z * 0.22) * 0.13 + sin(TIME * 3.3 + wp.x * 1.1) * 0.03;
	VERTEX.x += w * h * h;
	VERTEX.z += w * 0.5 * h * h;
}
void fragment() {
	ALBEDO = mix(base_col, mix(tip_col2, tip_col, hue), h);
	BACKLIGHT = vec3(0.35, 0.28, 0.1) * h;
}
"""


func _build_life() -> void:
	# Grass that sways in the evening wind and glows where the sun catches the tips.
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.45)
	quad.center_offset = Vector3(0, 0.22, 0)
	var sh := Shader.new()
	sh.code = GRASS_SHADER
	var gm := ShaderMaterial.new()
	gm.shader = sh
	var pts: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	while pts.size() < 24000:
		var p := Vector3(rng.randf_range(-38, 38), 0, rng.randf_range(-17, 38))
		if absf(p.x) < 2.0 and p.z > -7.0 and p.z < 24.0:
			continue
		if p.distance_to(shrine_pos) < 2.2:
			continue
		pts.append(p)
		for k in 2:
			pts.append(p + Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = pts.size()
	for i in pts.size():
		var s := rng.randf_range(0.8, 1.4)
		var near_boss: bool = pts[i].distance_to(boss_pos) < 12.0
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * (1.7 if near_boss else 1.0), s))
		mm.set_instance_transform(i, Transform3D(b, pts[i]))
	var grass := MultiMeshInstance3D.new()
	grass.multimesh = mm
	grass.material_override = gm
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)

	# Leaves drifting down through the light.
	var leaves := CPUParticles3D.new()
	var lq := QuadMesh.new()
	lq.size = Vector2(0.16, 0.11)
	var lm := StandardMaterial3D.new()
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.vertex_color_use_as_albedo = true
	lm.albedo_color = Color(1, 1, 1)
	lq.material = lm
	leaves.mesh = lq
	leaves.amount = 140
	leaves.lifetime = 11.0
	leaves.preprocess = 11.0
	leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(40, 1, 32)
	leaves.position = Vector3(0, 13, 10)
	leaves.direction = Vector3(0.6, -0.4, 0.3)
	leaves.spread = 30.0
	leaves.initial_velocity_min = 0.3
	leaves.initial_velocity_max = 0.9
	leaves.gravity = Vector3(0.35, -0.55, 0.2)
	leaves.angular_velocity_min = -180.0
	leaves.angular_velocity_max = 180.0
	leaves.particle_flag_rotate_y = true
	var lg := Gradient.new()
	lg.set_color(0, Color(0.95, 0.55, 0.2))
	lg.set_color(1, Color(0.85, 0.7, 0.25))
	lg.add_point(0.5, Color(0.8, 0.3, 0.15))
	leaves.color_initial_ramp = lg
	add_child(leaves)

	# Motes of light hanging in the shade around the shrine.
	var motes := CPUParticles3D.new()
	var mq := BoxMesh.new()
	mq.size = Vector3(0.05, 0.05, 0.05)
	var mmat := StandardMaterial3D.new()
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.vertex_color_use_as_albedo = true
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.albedo_color = Color(2.0, 1.6, 1.0)
	mq.material = mmat
	motes.mesh = mq
	motes.amount = 60
	motes.lifetime = 7.0
	motes.preprocess = 7.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(7, 2, 7)
	motes.position = shrine_pos + Vector3(-2, 2, -1)
	motes.direction = Vector3.UP
	motes.spread = 180.0
	motes.initial_velocity_min = 0.05
	motes.initial_velocity_max = 0.2
	motes.gravity = Vector3(0.05, 0.03, 0)
	var mg := Gradient.new()
	mg.set_color(0, Color(1, 1, 1, 0))
	mg.set_color(1, Color(1, 1, 1, 0))
	mg.add_point(0.5, Color(1, 1, 1, 0.9))
	motes.color_ramp = mg
	add_child(motes)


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
	m.albedo_color = Color(0.66, 0.7, 1.0, 1.0) if web else Color(0.42, 0.48, 1.0, 1.0)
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
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color(1.0, 0.82, 0.4)
	lock_marker.material_override = lmat
	lock_marker.rotation.z = PI
	lock_marker.visible = false
	add_child(lock_marker)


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


func _nearest_husk(max_d: float):
	var best = null
	var bd := max_d
	for h in husks:
		if h.kind == "boss" or not h.is_alive():
			continue
		var d: float = player.global_position.distance_to(h.global_position)
		if d < bd:
			bd = d
			best = h
	return best


func _showcase_step() -> void:
	for a in sc_releases:
		Input.action_release(a)
	sc_releases.clear()
	sc_frame += 1
	var f := sc_frame
	match f:
		40:
			_shot("00-title")
		90:
			_start_game()
		200:
			_shot("01-area-name")
		230:
			_hold("move_right", true)
		300:
			_shot("02-running")
		330:
			_hold("move_right", false)
			player.global_position = Vector3(1.5, 0.1, 9.0)
		340:
			_tap("lock")
		400:
			_tap("light")
		411:
			_shot("03-light-swing")
		425:
			_tap("light")
		450:
			_tap("light")
		462:
			_shot("04-combo-finale")
		520:
			_hold("heavy", true)
		575:
			_shot("05-charging")
		590:
			_hold("heavy", false)
		598:
			_shot("06-charged-strike")
		680:
			_tap("night")
		715:
			_shot("07-night-box")
		800:
			var h = _nearest_husk(6.0)
			if h != null:
				player.lock_target = h
				h._break()
		812:
			_tap("light")
		826:
			_shot("08-finisher")
		900:
			player.global_position = boss_pos + Vector3(-9, 0, -7)
			player.lock_target = null
		970:
			_shot("09-boss-awakens")
		1000:
			_tap("lock")
			boss.hp = boss.max_hp * 0.45
			boss._enter_phase2()
		1080:
			_shot("10-boss-on-fire")
		1120:
			player.hp = 1.0
			player._die()
		1150:
			_shot("11-dissolved")
		1215:
			_shot("12-death-banner")
		1400:
			_tap("rest")
		1470:
			_shot("13-resting")
		1520:
			print("showcase: done")
			get_tree().quit()
	# Catch an enemy telegraph the first time one is clearly winding up.
	if not sc_telegraph_taken and f > 340:
		for h in husks:
			if h.state == 2 and h.frame >= 18.0:
				sc_telegraph_taken = true
				_shot("14-enemy-telegraph")
				break
