extends CharacterBody3D
## A husk: a sun-bleached undead farmer. A sparring partner with readable, fair attacks.
## Gold flash = normal attack (block, deflect or dodge). Red flash and "!" = perilous (dodge only).

const Game = preload("res://scripts/game.gd")
const Figure = preload("res://scripts/figure.gd")

enum S { IDLE, CHASE, WINDUP, ACTIVE, RECOVER, STAGGER, BROKEN, FINISHED, DEAD }

# Every wind-up is at least 400 ms (24 frames) so it can be read at a glance.
const MOVES := {
	"slash": [
		{"windup": 30, "active": 5, "recover": 30, "dmg": 15.0, "range": 2.1, "arc": 100.0, "lunge": 2.5, "perilous": false},
	],
	"double": [
		{"windup": 26, "active": 5, "recover": 10, "dmg": 12.0, "range": 2.1, "arc": 100.0, "lunge": 2.5, "perilous": false},
		{"windup": 16, "active": 5, "recover": 34, "dmg": 14.0, "range": 2.2, "arc": 100.0, "lunge": 3.5, "perilous": false},
	],
	"thrust": [
		{"windup": 38, "active": 7, "recover": 42, "dmg": 25.0, "range": 3.4, "arc": 40.0, "lunge": 9.0, "perilous": true},
	],
}

var player = null   # the Night-Bearer
var spawn := Vector3.ZERO
var gilded := false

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


func _ready() -> void:
	add_to_group("husks")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	if gilded:
		max_hp = 120.0
		max_posture = 140.0
		speed = 3.6
	var cloth := Color(1.0, 0.76, 0.28) if gilded else Color(0.9, 0.86, 0.76)
	fig = Figure.build(self, cloth, Color(0.95, 0.91, 0.82), false)
	warn = Label3D.new()
	warn.text = "!"
	warn.font_size = 120
	warn.pixel_size = 0.01
	warn.outline_size = 24
	warn.modulate = Color(1.0, 0.15, 0.1)
	warn.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	warn.no_depth_test = true
	warn.position = Vector3(0, 2.7, 0)
	warn.visible = false
	add_child(warn)
	idle_t = randf() * TAU
	reset()


func reset() -> void:
	global_position = spawn
	velocity = Vector3.ZERO
	hp = max_hp
	posture = 0.0
	cooldown = 60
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
	if Game.hitstop > 0:
		return
	# Inside the Night Box, husks are slowed to 60% speed.
	var slow := 0.6 if Game.in_night(global_position) else 1.0
	frame += slow
	if flash_frames > 0:
		flash_frames -= 1
		if flash_frames == 0:
			Figure.unflash(fig)
	if posture_delay > 0:
		posture_delay -= 1
	elif state != S.BROKEN:
		posture = maxf(posture - 15.0 * delta, 0.0)

	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	var dist := to.length()

	match state:
		S.IDLE:
			_halt(delta)
			if dist < 12.0 and player.is_alive():
				_enter(S.CHASE)
		S.CHASE:
			if not player.is_alive():
				_enter(S.IDLE)
			_turn(to, 8.0 * delta)
			cooldown -= 1
			if dist > 2.0:
				_move(to.normalized() * speed * slow, delta)
			else:
				_move(Vector3(-to.z, 0.0, to.x).normalized() * strafe * 1.2 * slow, delta)
			if cooldown <= 0:
				if dist < 2.6:
					_start_move("slash" if randf() < 0.55 else ("double" if randf() < 0.6 else "thrust"))
				elif dist < 5.5 and randf() < 0.02:
					_start_move("thrust")
		S.WINDUP:
			var w: int = cur.windup
			if frame < w - 6:
				_turn(to, 7.0 * delta)   # tracks until the last 6 frames, then commits
			_halt(delta)
			if frame >= w:
				did_hit = false
				warn.visible = false
				_enter(S.ACTIVE)
		S.ACTIVE:
			_set_h(_fwd() * float(cur.lunge) * slow)
			if not did_hit and player.is_alive() and _player_in_arc(float(cur.range), float(cur.arc)):
				did_hit = true
				player.take_hit(self, float(cur.dmg), 0.0, bool(cur.perilous))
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
					cooldown = randi_range(40, 90)
					strafe = -strafe
					_enter(S.CHASE)
		S.STAGGER:
			_halt(delta)
			if frame >= stagger_len:
				_enter(S.CHASE)
		S.BROKEN:
			_halt(delta)
			if frame >= 120.0:
				posture = max_posture * 0.5
				Figure.unflash(fig)
				_enter(S.CHASE)
		S.FINISHED:
			_halt(delta)
		S.DEAD:
			_halt(delta)
			if frame >= 200.0:
				reset()

	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 25.0 * delta
	move_and_slide()
	_animate(delta)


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
		Figure.flash(fig, Color(1.0, 0.1, 0.05))
	else:
		Figure.flash(fig, Color(1.0, 0.75, 0.2))
	flash_frames = 8


# ---------------- being hit ----------------
func take_hit(_attacker, dmg: float, pdmg: float, kind: String) -> String:
	if state == S.DEAD or state == S.FINISHED:
		return "none"
	if Game.in_night(global_position):
		dmg *= 1.5    # husks are mortal under night
		pdmg *= 1.3
	hp -= dmg
	posture += pdmg
	posture_delay = 90
	Figure.flash(fig, Color(1, 1, 1))
	flash_frames = 4
	if hp <= 0.0:
		_die()
		return "kill"
	if posture >= max_posture and state != S.BROKEN:
		_break()
		return "break"
	# Wind-ups and swings have armour: you can't interrupt a committed attack by trading hits.
	if state == S.IDLE or state == S.CHASE or state == S.RECOVER or state == S.STAGGER:
		stagger_len = 20 if kind == "heavy" else 10
		var away: Vector3 = global_position - player.global_position
		away.y = 0.0
		_set_h(away.normalized() * (4.0 if kind == "heavy" else 2.0))
		_enter(S.STAGGER)
	return "hit"


func on_deflected(pdmg: float) -> void:
	posture += pdmg
	posture_delay = 90
	if posture >= max_posture and state != S.BROKEN:
		_break()


func _break() -> void:
	posture = max_posture
	warn.visible = false
	_enter(S.BROKEN)
	Figure.flash(fig, Color(1.0, 0.85, 0.3))
	flash_frames = 0
	Game.hitstop = maxi(Game.hitstop, 8)
	Game.main.slowmo()
	Game.main.spark(global_position + Vector3(0, 1.3, 0), Color(1.0, 0.85, 0.3), 30)
	Game.main.event("Posture broken - press attack to finish")


func begin_finish() -> void:
	Figure.unflash(fig)
	_enter(S.FINISHED)


func finish() -> void:
	_die()


func _die() -> void:
	hp = 0.0
	warn.visible = false
	Figure.unflash(fig)
	shape.set_deferred("disabled", true)
	_enter(S.DEAD)
	Game.main.spark(global_position + Vector3(0, 1.0, 0), Color(1.0, 0.75, 0.4), 24)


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
	if d < 0.6:
		return true
	return rad_to_deg(_fwd().angle_to(to / d)) <= arc * 0.5


# ---------------- procedural animation ----------------
func _animate(delta: float) -> void:
	var roll: Node3D = fig.roll
	var body: Node3D = fig.body
	var sword: Node3D = fig.sword
	roll.rotation = Vector3.ZERO
	roll.position = Vector3(0, 0.9, 0)
	body.rotation = Vector3.ZERO
	body.position = Vector3(0, 0.85, 0)
	var sx := -0.9
	var sy := 0.0

	match state:
		S.IDLE:
			# Repeating its old life: bent over, planting rice that will never ripen.
			idle_t += delta * 1.3
			body.rotation.x = 0.6 + sin(idle_t) * 0.18
			sx = -1.2
		S.CHASE:
			body.rotation.x = 0.25
		S.WINDUP:
			var t := clampf(frame / float(cur.windup), 0.0, 1.0)
			if cur.perilous:
				sx = 0.0
				sy = 0.0
				body.rotation.x = lerpf(0.0, -0.35, t)   # leans back, sword drawn in for a thrust
				body.position.z = lerpf(0.0, 0.3, t)
			else:
				sx = lerpf(-0.9, 2.4, t)                 # sword raised high: a slash is coming
				body.rotation.x = lerpf(0.1, -0.2, t)
		S.ACTIVE:
			var t := clampf(frame / float(cur.active), 0.0, 1.0)
			if cur.perilous:
				sx = 0.0
				body.rotation.x = 0.4
			else:
				sx = lerpf(2.4, -1.0, t)
				body.rotation.x = 0.35
		S.RECOVER:
			sx = -1.0
			body.rotation.x = 0.3
		S.STAGGER:
			body.rotation.x = -0.4
		S.BROKEN:
			body.rotation.x = 0.7
			body.position.y = 0.6
			sx = -1.4
		S.FINISHED:
			body.rotation.x = -0.5
		S.DEAD:
			roll.rotation.z = 1.5
			roll.position.y = maxf(0.3 - frame * 0.004, -0.6)
	sword.rotation = Vector3(sx, sy, 0.0)
