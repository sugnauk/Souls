extends CharacterBody3D
## The Night-Bearer. Everything that decides how combat and movement FEEL lives here.
## All timings are in frames at 60 fps, matching the frame data in the design doc.

const Game = preload("res://scripts/game.gd")
const Figure = preload("res://scripts/figure.gd")

enum S { FREE, DODGE, ATTACK, BLOCK, HITSTUN, FINISHER, REST, DEAD }

# ---------------- TUNING: movement ----------------
const RUN_SPEED := 5.5
const SPRINT_SPEED := 8.0
const BLOCK_SPEED := 2.0
const ACCEL := 55.0        # reaches run speed in about 0.1 s
const DECEL := 90.0        # near-instant stops
const TURN_RATE := 22.0
const GRAVITY := 25.0
const SPRINT_COST := 14.0  # stamina per second

# ---------------- TUNING: dodge-roll ----------------
const DODGE_FRAMES := 20
const IFRAME_START := 2
const IFRAME_END := 13
const DODGE_FAST := 11.0   # m/s for the first 14 frames (about 3 m total)
const DODGE_SLOW := 3.0
const DODGE_COST := 18.0

# ---------------- TUNING: defence, input, resources ----------------
const DEFLECT_WINDOW := 10 # frames after pressing block (about 170 ms)
const BUFFER_FRAMES := 11  # input buffer, about 180 ms
const ST_REGEN := 45.0     # stamina per second
const ST_DELAY := 30       # frames before stamina starts recovering
const HEAT_SUN := 5.0      # heat per second in direct sunlight (about 20 s to sunstroke)
const HEAT_SHADE := 30.0   # heat lost per second in shade
const NIGHT_FRAMES := 240  # Night Box lasts 4 s
const NIGHT_RADIUS := 5.0

# ---------------- TUNING: katana frame data ----------------
const ATTACKS := {
	"light1": {"startup": 8, "active": 4, "recovery": 14, "stamina": 12.0, "dmg": 10.0, "posture": 12.0, "range": 2.3, "arc": 110.0, "lunge": 3.0, "kind": "light", "next": "light2"},
	"light2": {"startup": 7, "active": 4, "recovery": 16, "stamina": 12.0, "dmg": 10.0, "posture": 12.0, "range": 2.3, "arc": 110.0, "lunge": 3.0, "kind": "light", "next": "light3"},
	"light3": {"startup": 7, "active": 4, "recovery": 16, "stamina": 12.0, "dmg": 13.0, "posture": 16.0, "range": 2.4, "arc": 120.0, "lunge": 3.5, "kind": "light", "next": "light1"},
	"heavy": {"startup": 18, "active": 6, "recovery": 24, "stamina": 25.0, "dmg": 24.0, "posture": 30.0, "range": 2.7, "arc": 130.0, "lunge": 2.0, "kind": "heavy", "next": "heavy"},
}

var max_hp := 100.0
var max_st := 100.0
var hp := 100.0
var st := 100.0
var st_delay := 0
var heat := 0.0
var in_shade := false
var night_frames := 0
var night_charges := 3

var state: int = S.FREE
var frame := 0
var atk := "light1"
var atk_hit: Array = []
var stun_len := 18
var dodge_dir := Vector3.FORWARD
var dodge_slow := false
var buffer_action := ""
var buffer_frames := 0
var lock_target = null   # a husk, or null
var fin_target = null
var cam: Camera3D = null
var spawn := Vector3.ZERO
var fig: Dictionary
var flash_frames := 0
var bob_t := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	floor_snap_length = 0.3
	fig = Figure.build(self, Color(0.42, 0.28, 0.2), Color(0.85, 0.66, 0.53), true)


# ======================================================================
func _physics_process(delta: float) -> void:
	_read_inputs()
	if Game.hitstop > 0:
		return
	frame += 1
	if flash_frames > 0:
		flash_frames -= 1
		if flash_frames == 0:
			Figure.unflash(fig)
	_validate_lock()
	_update_heat(delta)
	_update_night()

	match state:
		S.FREE:
			_state_free(delta)
		S.DODGE:
			_state_dodge(delta)
		S.ATTACK:
			_state_attack(delta)
		S.BLOCK:
			_state_block(delta)
		S.HITSTUN:
			_accelerate(Vector3.ZERO, delta)
			if frame >= stun_len:
				_enter(S.FREE)
		S.FINISHER:
			_state_finisher(delta)
		S.REST:
			_accelerate(Vector3.ZERO, delta)
			if frame >= 60:
				_enter(S.FREE)
		S.DEAD:
			_accelerate(Vector3.ZERO, delta)
			if frame >= 120:
				_respawn()

	_regen_stamina(delta)
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	_animate(delta)


# ---------------- input ----------------
func _read_inputs() -> void:
	for a in ["light", "heavy", "dodge"]:
		if Input.is_action_just_pressed(a):
			buffer_action = a
			buffer_frames = BUFFER_FRAMES
	if Input.is_action_just_pressed("lock"):
		_toggle_lock()
	if Input.is_action_just_pressed("night"):
		_open_box()
	if Input.is_action_just_pressed("rest"):
		_try_rest()
	# The buffer only drains while the game is running, so presses during hit-stop are never lost.
	if Game.hitstop == 0 and buffer_frames > 0:
		buffer_frames -= 1
		if buffer_frames == 0:
			buffer_action = ""


func _consume() -> void:
	buffer_action = ""
	buffer_frames = 0


func _move_dir() -> Vector3:
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if v == Vector2.ZERO or cam == null:
		return Vector3.ZERO
	var b := cam.global_transform.basis
	var f := -b.z
	f.y = 0.0
	f = f.normalized()
	var r := b.x
	r.y = 0.0
	r = r.normalized()
	return r * v.x - f * v.y   # keeps analog magnitude: light push = walk


# Tries to start whatever is in the input buffer. chain = the next combo attack, if chaining.
func _try_actions(chain: String = "") -> bool:
	if buffer_action == "":
		return false
	match buffer_action:
		"dodge":
			_consume()
			_start_dodge()
			return true
		"light":
			var ft = _finisher_target()
			if ft != null:
				_consume()
				_start_finisher(ft)
				return true
			if st <= 0.0:
				return false
			_consume()
			_start_attack(chain if chain != "" else "light1")
			return true
		"heavy":
			if st <= 0.0:
				return false
			_consume()
			_start_attack("heavy")
			return true
	return false


# ---------------- states ----------------
func _enter(s: int) -> void:
	state = s
	frame = 0


func _state_free(delta: float) -> void:
	if _try_actions():
		return
	if Input.is_action_pressed("block"):
		_enter(S.BLOCK)
		return
	var d := _move_dir()
	var sprint := Input.is_action_pressed("sprint") and st > 0.0 and d.length() > 0.5
	if sprint:
		st -= SPRINT_COST * delta
		st_delay = ST_DELAY
	_accelerate(d * (SPRINT_SPEED if sprint else RUN_SPEED), delta)
	if lock_target != null and not sprint:
		_face(lock_target.global_position - global_position, delta)
	else:
		_face(d, delta)


func _start_dodge() -> void:
	var d := _move_dir()
	if d.length() < 0.1:
		d = -_fwd()   # no stick input: backstep
	dodge_dir = d.normalized()
	dodge_slow = st < DODGE_COST
	st = maxf(st - DODGE_COST, 0.0)
	st_delay = ST_DELAY
	rotation.y = atan2(-dodge_dir.x, -dodge_dir.z)
	_enter(S.DODGE)


func _state_dodge(delta: float) -> void:
	var spd := DODGE_FAST if frame <= 14 else DODGE_SLOW
	if dodge_slow:
		spd *= 0.6
	_set_h(dodge_dir * spd)
	if frame >= 16 and _try_actions():
		return
	if frame >= DODGE_FRAMES:
		_enter(S.FREE)


func is_invulnerable() -> bool:
	var end := 8 if dodge_slow else IFRAME_END
	return state == S.DODGE and frame >= IFRAME_START and frame <= end


func _start_attack(key: String) -> void:
	atk = key
	atk_hit.clear()
	st = maxf(st - float(ATTACKS[key].stamina), 0.0)
	st_delay = ST_DELAY
	_enter(S.ATTACK)


func _state_attack(delta: float) -> void:
	var a: Dictionary = ATTACKS[atk]
	var s: int = a.startup
	var act: int = a.active
	var rec: int = a.recovery
	if frame <= s:
		# Tracking during wind-up: turn toward the lock-on target or the stick.
		if lock_target != null:
			_face(lock_target.global_position - global_position, delta * 0.6)
		else:
			_face(_move_dir(), delta * 0.6)
		_set_h(_fwd() * float(a.lunge))
	elif frame <= s + act:
		_set_h(_fwd() * float(a.lunge) * 0.5)
		_do_hits(a)
	else:
		_accelerate(Vector3.ZERO, delta)
		# Cancel windows: dodge any time after the swing, chain attacks 4 frames into recovery.
		if buffer_action == "dodge" and _try_actions():
			return
		if frame >= s + act + 4 and _try_actions(a.next if buffer_action == "light" else ""):
			return
	if frame >= s + act + rec:
		_enter(S.FREE)


func _do_hits(a: Dictionary) -> void:
	for e in _husks():
		if atk_hit.has(e) or not e.is_alive():
			continue
		if _in_arc(e.global_position, float(a.range), float(a.arc)):
			atk_hit.append(e)
			var res: String = e.take_hit(self, float(a.dmg), float(a.posture), String(a.kind))
			if res == "none":
				continue
			var heavy: bool = a.kind == "heavy"
			Game.hitstop = maxi(Game.hitstop, 6 if heavy else 3)
			Game.shake = maxf(Game.shake, 0.22 if heavy else 0.1)
			Game.main.spark(e.global_position + Vector3(0, 1.2, 0), Color(1.0, 0.55, 0.25), 18 if heavy else 10)


func _state_block(delta: float) -> void:
	if not Input.is_action_pressed("block"):
		_enter(S.FREE)
		return
	if _try_actions():
		return
	var d := _move_dir()
	_accelerate(d * BLOCK_SPEED, delta)
	if lock_target != null:
		_face(lock_target.global_position - global_position, delta)
	else:
		_face(d, delta)


func _finisher_target():
	for e in _husks():
		if e.is_broken() and global_position.distance_to(e.global_position) < 2.8:
			return e
	return null


func _start_finisher(e) -> void:
	fin_target = e
	e.begin_finish()
	rotation.y = atan2(-(e.global_position.x - global_position.x), -(e.global_position.z - global_position.z))
	_enter(S.FINISHER)


func _state_finisher(delta: float) -> void:
	_accelerate(Vector3.ZERO, delta)
	if frame == 12 and is_instance_valid(fin_target):
		fin_target.finish()
		Game.hitstop = 10
		Game.shake = 0.45
		Game.main.spark(fin_target.global_position + Vector3(0, 1.2, 0), Color(1.0, 0.85, 0.35), 40)
		Game.main.slowmo()
		Game.main.event("Todome")
	if frame >= 36:
		_enter(S.FREE)


# ---------------- being hit ----------------
func take_hit(attacker, dmg: float, _posture: float, perilous: bool) -> String:
	if state == S.DEAD:
		return "none"
	if is_invulnerable():
		return "dodged"
	var to: Vector3 = attacker.global_position - global_position
	to.y = 0.0
	var facing := _fwd().angle_to(to.normalized()) < deg_to_rad(100.0)
	if state == S.BLOCK and facing and not perilous:
		if frame <= DEFLECT_WINDOW:
			attacker.on_deflected(25.0)
			Game.hitstop = 8
			Game.shake = 0.12
			Game.main.spark(_chest() + _fwd() * 0.5, Color(1.0, 0.85, 0.3), 26)
			Game.main.event("Deflect")
			return "deflect"
		st -= dmg * 1.3
		st_delay = ST_DELAY
		Game.hitstop = 3
		Game.main.spark(_chest() + _fwd() * 0.5, Color(0.9, 0.9, 0.95), 8)
		_set_h(-to.normalized() * 3.0)
		if st <= 0.0:
			st = 0.0
			_stun(40)
			Game.main.event("Guard broken")
		return "block"
	hp -= dmg
	Game.hitstop = 5
	Game.shake = 0.3
	Game.main.spark(_chest(), Color(0.9, 0.2, 0.15), 14)
	_flash(Color(1.0, 0.3, 0.2))
	if hp <= 0.0:
		_die()
		return "hit"
	_set_h(-to.normalized() * 4.0)
	_stun(18)
	return "hit"


func _stun(frames: int) -> void:
	stun_len = frames
	_enter(S.HITSTUN)


func _die() -> void:
	hp = 0.0
	lock_target = null
	_enter(S.DEAD)
	Game.main.event("You dissolve into light")


func _respawn() -> void:
	global_position = spawn
	velocity = Vector3.ZERO
	hp = max_hp
	st = max_st
	heat = 0.0
	night_charges = 3
	night_frames = 0
	_enter(S.FREE)
	Game.main.reset_husks()


func is_alive() -> bool:
	return state != S.DEAD


# ---------------- heat, night, rest, lock-on ----------------
func _update_heat(delta: float) -> void:
	if state == S.DEAD:
		return
	if Game.in_night(global_position):
		in_shade = true
		heat = maxf(heat - 60.0 * delta, 0.0)
		return
	in_shade = _check_shade()
	heat = clampf(heat + (-HEAT_SHADE if in_shade else HEAT_SUN) * delta, 0.0, 100.0)
	if heat >= 100.0:
		heat = 60.0
		hp -= 15.0
		Game.shake = 0.25
		Game.main.spark(_chest(), Color(1.0, 0.9, 0.5), 20)
		Game.main.event("Sunstruck")
		if hp <= 0.0:
			_die()
		else:
			_stun(30)


# In shade if anything solid lies between the player's chest and the sun.
func _check_shade() -> bool:
	var from := _chest()
	var q := PhysicsRayQueryParameters3D.create(from, from + Game.sun_dir * 80.0, 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _open_box() -> void:
	if night_frames > 0 or night_charges <= 0 or state == S.DEAD:
		return
	night_charges -= 1
	night_frames = NIGHT_FRAMES
	Game.main.event("The Night Box opens")


func _update_night() -> void:
	if night_frames > 0:
		night_frames -= 1
	Game.night_center = global_position
	Game.night_radius = move_toward(Game.night_radius, NIGHT_RADIUS if night_frames > 0 else 0.0, 0.4)


func near_shrine() -> bool:
	return global_position.distance_to(Game.main.shrine_pos) < 3.2


func _try_rest() -> void:
	if state != S.FREE or not near_shrine():
		return
	hp = max_hp
	st = max_st
	heat = 0.0
	night_charges = 3
	spawn = global_position
	_enter(S.REST)
	Game.main.reset_husks()
	Game.main.event("Rested at the Shade Shrine")


func _toggle_lock() -> void:
	if lock_target != null:
		lock_target = null
		return
	var best = null
	var bd := 14.0
	for e in _husks():
		if not e.is_alive():
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d < bd:
			bd = d
			best = e
	lock_target = best


func _validate_lock() -> void:
	if lock_target == null:
		return
	if not is_instance_valid(lock_target) or not lock_target.is_alive() or global_position.distance_to(lock_target.global_position) > 18.0:
		lock_target = null


func _regen_stamina(delta: float) -> void:
	if st_delay > 0:
		st_delay -= 1
		return
	if state == S.ATTACK or state == S.DODGE:
		return
	var rate := ST_REGEN
	if heat >= 70.0:
		rate *= 0.5
	if state == S.BLOCK:
		rate *= 0.4
	st = minf(st + rate * delta, max_st)


# ---------------- helpers ----------------
func _husks() -> Array:
	return get_tree().get_nodes_in_group("husks")


func _fwd() -> Vector3:
	return Vector3(-sin(rotation.y), 0.0, -cos(rotation.y))


func _chest() -> Vector3:
	return global_position + Vector3(0, 1.2, 0)


func _set_h(v: Vector3) -> void:
	velocity.x = v.x
	velocity.z = v.z


func _accelerate(target: Vector3, delta: float) -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z)
	var rate := ACCEL if target.length() > h.length() else DECEL
	_set_h(h.move_toward(target, rate * delta))


func _face(dir: Vector3, delta: float) -> void:
	dir.y = 0.0
	if dir.length() < 0.05:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clampf(TURN_RATE * delta, 0.0, 1.0))


func _in_arc(p: Vector3, reach: float, arc: float) -> bool:
	var to := p - global_position
	to.y = 0.0
	var d := to.length()
	if d > reach + 0.4:
		return false
	if d < 0.6:
		return true
	return rad_to_deg(_fwd().angle_to(to / d)) <= arc * 0.5


func _flash(c: Color) -> void:
	Figure.flash(fig, c)
	flash_frames = 4


# Phase name for the debug readout on screen.
func phase_text() -> String:
	match state:
		S.ATTACK:
			var a: Dictionary = ATTACKS[atk]
			var s: int = a.startup
			var act: int = a.active
			var ph := "startup"
			if frame > s + act:
				ph = "recovery"
			elif frame > s:
				ph = "ACTIVE"
			return "%s  frame %d  (%s)" % [atk, frame, ph]
		S.DODGE:
			return "dodge  frame %d  %s" % [frame, "(invincible)" if is_invulnerable() else ""]
		S.BLOCK:
			return "block  frame %d  %s" % [frame, "(DEFLECT WINDOW)" if frame <= DEFLECT_WINDOW else "(guarding)"]
	return S.keys()[state].to_lower()


# ---------------- procedural animation ----------------
func _animate(delta: float) -> void:
	var roll: Node3D = fig.roll
	var body: Node3D = fig.body
	var sword: Node3D = fig.sword
	roll.rotation = Vector3.ZERO
	roll.position = Vector3(0, 0.9, 0)
	body.rotation = Vector3.ZERO
	body.position = Vector3(0, 0.85, 0)
	var sx := -0.5
	var sy := -0.25

	match state:
		S.FREE:
			var sp := Vector2(velocity.x, velocity.z).length()
			bob_t += sp * delta * 2.2
			body.position.y = 0.85 + absf(sin(bob_t)) * 0.07 * minf(sp / RUN_SPEED, 1.0)
			body.rotation.x = -0.12 * minf(sp / RUN_SPEED, 1.4)
		S.ATTACK:
			var a: Dictionary = ATTACKS[atk]
			var s: int = a.startup
			var act: int = a.active
			var rec: int = a.recovery
			if a.kind == "light":
				if frame <= s:
					var t := float(frame) / s
					sy = lerpf(-0.25, -1.8, t)
					sx = lerpf(-0.5, 0.0, t)
				elif frame <= s + act:
					sy = lerpf(-1.8, 1.6, float(frame - s) / act)
					sx = 0.0
				else:
					var t := minf(float(frame - s - act) / rec, 1.0)
					sy = lerpf(1.6, -0.25, t)
					sx = lerpf(0.0, -0.5, t)
				body.rotation.y = sy * 0.3
			else:
				sy = 0.0
				if frame <= s:
					sx = lerpf(-0.5, 2.6, float(frame) / s)
					body.rotation.x = 0.15
				elif frame <= s + act:
					sx = lerpf(2.6, -1.0, float(frame - s) / act)
					body.rotation.x = -0.3
				else:
					sx = lerpf(-1.0, -0.5, minf(float(frame - s - act) / rec, 1.0))
					body.rotation.x = -0.2
		S.DODGE:
			roll.rotation.x = -TAU * clampf(float(frame) / 15.0, 0.0, 1.0)
			roll.position.y = 0.6
		S.BLOCK:
			sx = 0.9
			sy = 1.0
			body.rotation.x = -0.1
		S.HITSTUN:
			body.rotation.x = 0.35
		S.FINISHER:
			sx = 0.0
			sy = 0.0
			body.rotation.x = -0.35 if frame >= 10 else 0.2
		S.REST:
			body.rotation.x = 0.5
			body.position.y = 0.6
		S.DEAD:
			roll.rotation.z = 1.5
			roll.position.y = 0.3
	sword.rotation = Vector3(sx, sy, 0.0)
