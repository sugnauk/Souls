extends CharacterBody3D
## Enemies: husks (sun-bleached undead farmers), gilded husks, and the Scarecrow Lord boss.
## Gold flash = a normal attack (block, deflect or dodge). Red flash and "!" = perilous (dodge only).

const Game = preload("res://scripts/game.gd")
const Figure = preload("res://scripts/figure.gd")

enum S { IDLE, CHASE, WINDUP, ACTIVE, RECOVER, STAGGER, BROKEN, FINISHED, DEAD }

# Every wind-up is at least 400 ms (24 frames) so it can be read at a glance.
const MOVES := {
	"slash": [
		{"windup": 30, "active": 5, "recover": 30, "dmg": 15.0, "range": 2.1, "arc": 100.0, "lunge": 2.5, "perilous": false, "style": "slash"},
	],
	"double": [
		{"windup": 26, "active": 5, "recover": 10, "dmg": 12.0, "range": 2.1, "arc": 100.0, "lunge": 2.5, "perilous": false, "style": "slash"},
		{"windup": 16, "active": 5, "recover": 34, "dmg": 14.0, "range": 2.2, "arc": 100.0, "lunge": 3.5, "perilous": false, "style": "slash"},
	],
	"thrust": [
		{"windup": 38, "active": 7, "recover": 42, "dmg": 25.0, "range": 3.4, "arc": 40.0, "lunge": 9.0, "perilous": true, "style": "thrust"},
	],
	# The Scarecrow Lord
	"sweep": [
		{"windup": 34, "active": 7, "recover": 36, "dmg": 24.0, "range": 4.4, "arc": 200.0, "lunge": 2.0, "perilous": false, "style": "slash"},
	],
	"triple": [
		{"windup": 30, "active": 6, "recover": 8, "dmg": 18.0, "range": 4.2, "arc": 160.0, "lunge": 3.0, "perilous": false, "style": "slash"},
		{"windup": 16, "active": 6, "recover": 8, "dmg": 18.0, "range": 4.2, "arc": 160.0, "lunge": 3.0, "perilous": false, "style": "slash"},
		{"windup": 22, "active": 7, "recover": 44, "dmg": 26.0, "range": 4.6, "arc": 180.0, "lunge": 4.0, "perilous": false, "style": "slash"},
	],
	"slam": [
		{"windup": 46, "active": 6, "recover": 56, "dmg": 34.0, "range": 5.2, "arc": 360.0, "lunge": 0.0, "perilous": true, "style": "slam"},
	],
	"charge": [
		{"windup": 40, "active": 14, "recover": 48, "dmg": 30.0, "range": 3.0, "arc": 70.0, "lunge": 14.0, "perilous": true, "style": "thrust"},
	],
}

var player = null   # the Night-Bearer
var spawn := Vector3.ZERO
var kind := "husk"  # "husk", "gilded" or "boss"
var boss_name := "The Scarecrow Lord"

var max_hp := 80.0
var max_posture := 100.0
var speed := 3.0
var hp := 80.0
var posture := 0.0
var posture_delay := 0
var state: int = S.IDLE
var frame := 0.0
var combo: Array = []
var step := 0
var cur: Dictionary = {}
var did_hit := false
var cooldown := 60
var stagger_len := 10
var strafe := 1.0
var flash_frames := 0
var fig: Dictionary
var warn: Label3D
var shape: CollisionShape3D
var idle_t := 0.0
var radius := 0.4
var size_scale := 1.0
var embers_reward := 40
var defeated := false     # bosses stay dead once beaten
var active := false       # bosses wake when the player comes close
var phase2 := false
var fire: CPUParticles3D = null
var speed_mult := 1.0


func _ready() -> void:
	add_to_group("husks")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	var holder := Node3D.new()
	add_child(holder)
	var cloth := Color(0.9, 0.86, 0.76)
	var fig_kind := "husk"
	match kind:
		"gilded":
			max_hp = 120.0
			max_posture = 140.0
			speed = 3.6
			cloth = Color(1.0, 0.76, 0.28)
			embers_reward = 120
		"boss":
			max_hp = 700.0
			max_posture = 320.0
			speed = 2.7
			size_scale = 2.3
			radius = 0.95
			cloth = Color(0.78, 0.6, 0.32)
			fig_kind = "scarecrow"
			embers_reward = 1500
	holder.scale = Vector3.ONE * size_scale
	fig = Figure.build(holder, cloth, Color(0.95, 0.91, 0.82), fig_kind)
	shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38 * size_scale * (1.1 if kind == "boss" else 1.0)
	cap.height = 1.8 * size_scale
	shape.shape = cap
	shape.position.y = 0.9 * size_scale
	add_child(shape)
	warn = Label3D.new()
	warn.text = "!"
	warn.font_size = 120
	warn.pixel_size = 0.01 * (1.5 if kind == "boss" else 1.0)
	warn.outline_size = 24
	warn.modulate = Color(1.0, 0.15, 0.1)
	warn.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	warn.no_depth_test = true
	warn.position = Vector3(0, 2.7 * size_scale, 0)
	warn.visible = false
	add_child(warn)
	if kind == "boss":
		fire = CPUParticles3D.new()
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.vertex_color_use_as_albedo = true
		fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fm.albedo_color = Color(2.6, 1.3, 0.4)
		var fmesh := BoxMesh.new()
		fmesh.size = Vector3(0.14, 0.14, 0.14)
		fmesh.material = fm
		fire.mesh = fmesh
		fire.amount = 60
		fire.lifetime = 0.8
		fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		fire.emission_box_extents = Vector3(1.6, 1.2, 0.5)
		fire.direction = Vector3.UP
		fire.spread = 20.0
		fire.initial_velocity_min = 1.5
		fire.initial_velocity_max = 3.5
		fire.gravity = Vector3(0, 2.0, 0)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 0.8, 1))
		g.set_color(1, Color(1, 0.3, 0.1, 0))
		fire.color_ramp = g
		fire.position = Vector3(0, 2.6, 0)
		fire.emitting = false
		add_child(fire)
	idle_t = randf() * TAU
	reset()


func reset() -> void:
	if defeated:
		return
	global_position = spawn
	velocity = Vector3.ZERO
	hp = max_hp
	posture = 0.0
	cooldown = 60
	active = false
	phase2 = false
	speed_mult = 1.0
	if fire != null:
		fire.emitting = false
	shape.set_deferred("disabled", false)
	visible = true
	warn.visible = false
	Figure.unflash(fig)
	_enter(S.IDLE)


func is_alive() -> bool:
	return state != S.DEAD


func is_broken() -> bool:
	return state == S.BROKEN


# ======================================================================
func _physics_process(delta: float) -> void:
	if Game.mode != "play":
		_animate(delta)   # husks keep tending the fields behind the title screen
		return
	if Game.hitstop > 0:
		return
	# Inside the Night Box, enemies are slowed to 60% speed.
	var slow := 0.6 if Game.in_night(global_position) else 1.0
	frame += slow * speed_mult
	if flash_frames > 0:
		flash_frames -= 1
		if flash_frames == 0 and state != S.BROKEN:
			Figure.unflash(fig)
	if posture_delay > 0:
		posture_delay -= 1
	elif state != S.BROKEN:
		posture = maxf(posture - (8.0 if kind == "boss" else 15.0) * delta, 0.0)

	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var reach := 2.6 if kind != "boss" else 4.6

	match state:
		S.IDLE:
			_halt(delta)
			var wake := 13.0 if kind == "boss" else 12.0
			if dist < wake and player.is_alive():
				if kind == "boss" and not active:
					active = true
					Game.play("roar", 2.0, 0.0)
					Game.shake = 0.4
					Game.main.boss_awake(self)
				_enter(S.CHASE)
		S.CHASE:
			if not player.is_alive():
				_enter(S.IDLE)
			_turn(to, (5.0 if kind == "boss" else 8.0) * delta)
			cooldown -= 1
			if dist > reach - 0.6:
				_move(to.normalized() * speed * slow * speed_mult, delta)
			else:
				_move(Vector3(-to.z, 0.0, to.x).normalized() * strafe * 1.2 * slow, delta)
			if cooldown <= 0:
				if dist < reach:
					_start_move(_choose_close())
				elif dist < (9.0 if kind == "boss" else 5.5) and randf() < 0.02:
					_start_move("charge" if kind == "boss" else "thrust")
		S.WINDUP:
			var w: int = cur.windup
			if frame < w - 8:
				_turn(to, 7.0 * delta)   # tracks until the last frames, then commits
			_halt(delta)
			if frame >= w:
				did_hit = false
				warn.visible = false
				_enter(S.ACTIVE)
				Game.play("enemy_swing", 0.0 if kind == "boss" else -4.0, 0.06, 0.6 if kind == "boss" else 1.0)
				if cur.style == "slam":
					_slam_impact()
		S.ACTIVE:
			_set_h(_fwd() * float(cur.lunge) * slow)
			if not did_hit and player.is_alive() and _player_in_arc(float(cur.range), float(cur.arc)):
				did_hit = true
				var mult := 1.2 if phase2 else 1.0
				player.take_hit(self, float(cur.dmg) * mult, 10.0, bool(cur.perilous))
			if frame >= int(cur.active):
				_enter(S.RECOVER)
		S.RECOVER:
			_halt(delta)
			if frame >= int(cur.recover):
				step += 1
				if step < combo.size():
					cur = combo[step]
					_begin_windup()
				else:
					cooldown = randi_range(30, 70) if kind == "boss" else randi_range(40, 90)
					strafe = -strafe
					_enter(S.CHASE)
		S.STAGGER:
			_halt(delta)
			if frame >= stagger_len:
				_enter(S.CHASE)
		S.BROKEN:
			_halt(delta)
			if frame >= 150.0:
				posture = max_posture * 0.5
				Figure.unflash(fig)
				_enter(S.CHASE)
		S.FINISHED:
			_halt(delta)
			if frame >= 50.0:
				_enter(S.CHASE)   # a boss survives a finisher until its health runs out
		S.DEAD:
			_halt(delta)

	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 25.0 * delta
	move_and_slide()
	_animate(delta)


func _choose_close() -> String:
	if kind == "boss":
		var r := randf()
		if phase2 and r < 0.3:
			return "slam"
		if r < 0.4:
			return "sweep"
		if r < 0.75:
			return "triple"
		return "slam"
	var r2 := randf()
	if r2 < 0.5:
		return "slash"
	if r2 < 0.82:
		return "double"
	return "thrust"


func _enter(s: int) -> void:
	state = s
	frame = 0.0


func _start_move(key: String) -> void:
	combo = MOVES[key]
	step = 0
	cur = combo[0]
	_begin_windup()


func _begin_windup() -> void:
	_enter(S.WINDUP)
	if cur.perilous:
		warn.visible = true
		Figure.flash(fig, Color(1.0, 0.1, 0.05), 2.2)
		Game.play("warn", -2.0 if kind == "boss" else -6.0, 0.03)
	else:
		Figure.flash(fig, Color(1.0, 0.75, 0.2))
	flash_frames = 8


func _slam_impact() -> void:
	var p := global_position + _fwd() * 1.5
	Game.shake = 0.7
	Game.punch(Vector3(1, 0, 1), 0.6, 4.0)
	Game.rumble(0.6, 1.0, 0.35)
	Game.play("hit_heavy", 4.0, 0.0, 0.6)
	Game.fx.dust_ring(p, 3.5, 40)
	Game.fx.spark(p + Vector3(0, 0.4, 0), Color(1.0, 0.6, 0.25), 30, 1.2)


# ---------------- being hit ----------------
func take_hit(_attacker, dmg: float, pdmg: float, hit_kind: String) -> String:
	if state == S.DEAD or state == S.FINISHED:
		return "none"
	if Game.in_night(global_position):
		dmg *= 1.5    # mortal under night
		pdmg *= 1.3
	hp -= dmg
	posture += pdmg
	posture_delay = 90
	Figure.flash(fig, Color(1, 1, 1), 2.5)
	flash_frames = 5
	if kind == "boss" and not active:
		active = true
		Game.main.boss_awake(self)
	if hp <= 0.0:
		_die()
		return "kill"
	if kind == "boss" and not phase2 and hp < max_hp * 0.5:
		_enter_phase2()
	if posture >= max_posture and state != S.BROKEN:
		_break()
		return "break"
	# Wind-ups and swings have armour: you can't interrupt a committed attack by trading hits.
	var interruptible := state == S.IDLE or state == S.CHASE or state == S.RECOVER or state == S.STAGGER
	if interruptible and (kind != "boss" or hit_kind == "charged"):
		var heavy := hit_kind == "heavy" or hit_kind == "charged" or hit_kind == "finale"
		stagger_len = 22 if heavy else 12
		var away: Vector3 = global_position - player.global_position
		away.y = 0.0
		_set_h(away.normalized() * ((5.0 if heavy else 2.5) / size_scale))
		if state != S.IDLE:
			_enter(S.STAGGER)
	return "hit"


func _enter_phase2() -> void:
	phase2 = true
	speed_mult = 1.2
	if fire != null:
		fire.emitting = true
	Game.play("roar", 4.0, 0.0, 0.8)
	Game.shake = 0.5
	Game.main.event("The Scarecrow Lord catches fire")


func on_deflected(pdmg: float) -> void:
	posture += pdmg
	posture_delay = 90
	if posture >= max_posture and state != S.BROKEN:
		_break()


func _break() -> void:
	posture = max_posture
	warn.visible = false
	_enter(S.BROKEN)
	Figure.flash(fig, Color(1.0, 0.85, 0.3), 2.0)
	flash_frames = 0
	Game.hitstop = maxi(Game.hitstop, 12)
	Game.shake = 0.4
	Game.play("posture_break", 2.0, 0.0)
	Game.rumble(0.7, 0.9, 0.3)
	Game.main.slowmo(0.3, 0.25)
	Game.main.flash(Color(1.0, 0.9, 0.6), 0.16)
	Game.fx.spark(global_position + Vector3(0, 1.3 * size_scale, 0), Color(1.0, 0.85, 0.3), 40, 1.3)
	Game.main.event("Posture broken - strike now")


func begin_finish() -> void:
	Figure.unflash(fig)
	_enter(S.FINISHED)


func finish(dmg: float) -> void:
	if kind == "boss":
		hp -= dmg * 2.0
		posture = max_posture * 0.3
		if hp <= 0.0:
			_die()
		elif not phase2 and hp < max_hp * 0.5:
			_enter_phase2()
		return
	_die()


func _die() -> void:
	hp = 0.0
	warn.visible = false
	Figure.unflash(fig)
	shape.set_deferred("disabled", true)
	_enter(S.DEAD)
	visible = false
	if fire != null:
		fire.emitting = false
	Game.fx.dissolve(global_position, 1.8 * size_scale, Color(1.0, 0.75, 0.4), 45 if kind != "boss" else 160)
	player.add_embers(embers_reward)
	Game.main.on_enemy_killed(self, embers_reward)
	if kind == "boss":
		defeated = true


# ---------------- helpers ----------------
func _fwd() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


func _set_h(v: Vector3) -> void:
	velocity.x = v.x
	velocity.z = v.z


func _halt(delta: float) -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, 30.0 * delta)
	_set_h(h)


func _move(v: Vector3, delta: float) -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z).move_toward(v, 20.0 * delta)
	_set_h(h)


func _turn(dir: Vector3, w: float) -> void:
	if dir.length() < 0.05:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(w, 0.0, 1.0))


func _player_in_arc(reach: float, arc: float) -> bool:
	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	var d := to.length()
	if d > reach + 0.35:
		return false
	if d < 0.6 * size_scale or arc >= 360.0:
		return true
	return rad_to_deg(_fwd().angle_to(to / d)) <= arc * 0.5


# ---------------- procedural animation ----------------
func _animate(delta: float) -> void:
	var roll: Node3D = fig.roll
	var body: Node3D = fig.body
	var sword: Node3D = fig.sword
	var leg_l: Node3D = fig.leg_l
	var leg_r: Node3D = fig.leg_r
	roll.rotation = Vector3.ZERO
	roll.position = Vector3(0, 0.9, 0)
	body.rotation = Vector3.ZERO
	body.position = Vector3(0, 0.85, 0)
	leg_l.rotation = Vector3.ZERO
	leg_r.rotation = Vector3.ZERO
	var sx := -0.9
	var sy := 0.0

	match state:
		S.IDLE:
			# Repeating its old life: bent over, planting rice that will never ripen.
			idle_t += delta * 1.3
			if kind == "boss":
				body.rotation.z = sin(idle_t * 0.5) * 0.05   # hanging, swaying on its pole
				sx = -1.4
			else:
				body.rotation.x = 0.6 + sin(idle_t) * 0.18
				sx = -1.2
		S.CHASE:
			idle_t += delta * 6.0 * speed_mult
			body.rotation.x = 0.25
			leg_l.rotation.x = sin(idle_t) * 0.5
			leg_r.rotation.x = -sin(idle_t) * 0.5
		S.WINDUP:
			var t := clampf(frame / float(cur.windup), 0.0, 1.0)
			match String(cur.style):
				"thrust":
					sx = 0.0
					body.rotation.x = lerpf(0.0, -0.35, t)   # leans back: a thrust is coming
					body.position.z = lerpf(0.0, 0.3, t)
				"slam":
					sx = lerpf(-0.9, 2.9, t)                 # both arms high overhead
					body.rotation.x = lerpf(0.0, -0.45, t)
					roll.position.y = 0.9 + 0.15 * t
				_:
					sx = lerpf(-0.9, 2.3, t)                 # sword raised high: a slash is coming
					sy = lerpf(0.0, -0.9, t)
					body.rotation.x = lerpf(0.1, -0.2, t)
					body.rotation.y = lerpf(0.0, -0.5, t)
			# A shiver just before release makes the timing readable.
			if t > 0.8:
				body.position.x = sin(frame * 3.0) * 0.03
		S.ACTIVE:
			var t := clampf(frame / float(cur.active), 0.0, 1.0)
			match String(cur.style):
				"thrust":
					sx = 0.0
					body.rotation.x = 0.4
					leg_l.rotation.x = -0.8
				"slam":
					sx = lerpf(2.9, -1.4, t)
					body.rotation.x = 0.6
				_:
					sx = 0.1
					sy = lerpf(-1.6, 1.6, t)
					body.rotation.x = 0.3
					body.rotation.y = lerpf(-0.5, 0.6, t)
		S.RECOVER:
			sx = -1.0
			body.rotation.x = 0.3
		S.STAGGER:
			body.rotation.x = -0.45
			leg_l.rotation.x = 0.3
		S.BROKEN:
			body.rotation.x = 0.75
			body.position.y = 0.55
			leg_l.rotation.x = -1.2
			sx = -1.5
		S.FINISHED:
			body.rotation.x = -0.5
	sword.rotation = Vector3(sx, sy, 0.0)
