extends Camera3D
## Corner camera.
##  play  - a fixed, high three-quarter view that never rotates, only follows.
##  title - a low shot looking into the setting sun, for the title screen.
##  rest  - kneeling at a Shade Shrine: low, behind the player, facing the sun.
## Strong hits punch the camera along the blow and zoom it in for a moment.

const Game = preload("res://scripts/game.gd")

var target: Node3D = null
var dir := Vector3(-0.55, 1.0, 1.15).normalized()   # from the focus point toward the camera
var dist := 18.0
var base_fov := 34.0
var focus := Vector3.ZERO
var title_pos := Vector3.ZERO
var title_look := Vector3.ZERO
var boss = null


func _ready() -> void:
	fov = 48.0
	near = 0.3
	far = 900.0
	if target != null:
		focus = target.global_position


func _play_basis() -> Basis:
	return Basis.looking_at(-dir, Vector3.UP)


func _process(delta: float) -> void:
	if target == null:
		return
	var t := Time.get_ticks_msec() / 1000.0
	var want_xf := Transform3D()
	var want_fov := base_fov
	match Game.cam_mode:
		"title":
			var drift := Vector3(sin(t * 0.07) * 1.2, sin(t * 0.11) * 0.3, 0)
			want_xf = Transform3D(Basis.looking_at(title_look - title_pos, Vector3.UP), title_pos + drift)
			want_fov = 50.0
		"rest":
			var toward := Vector3(Game.sun_dir.x, 0, Game.sun_dir.z).normalized()
			var p := target.global_position - toward * 5.8 + Vector3(0, 1.5, 0) + toward.cross(Vector3.UP) * 2.4
			var look := target.global_position + toward * 12.0 + Vector3(0, 1.9, 0)
			want_xf = Transform3D(Basis.looking_at(look - p, Vector3.UP), p)
			want_fov = 46.0
		_:
			var want := target.global_position + Vector3(0, 0.8, 0)
			var lt = target.get("lock_target")
			var d := dist
			if lt != null and is_instance_valid(lt):
				want = want.lerp(lt.global_position + Vector3(0, 0.8, 0), 0.3)
			if boss != null and is_instance_valid(boss) and boss.active and boss.is_alive():
				d = dist + 6.0   # pull back so the giant fits on screen
			focus = focus.lerp(want, clampf(7.0 * delta, 0.0, 1.0))
			want_xf = Transform3D(_play_basis(), focus + dir * d)
	var k := clampf((2.2 if Game.cam_mode == "play" else 1.6) * delta, 0.0, 1.0)
	if Game.cam_mode == "play" and global_transform.basis.is_equal_approx(want_xf.basis):
		k = 1.0
	var xf := global_transform.interpolate_with(want_xf, k)

	# Impact feel: punch and shake on top of the base framing.
	xf.origin += Game.kick
	Game.kick = Game.kick.lerp(Vector3.ZERO, clampf(14.0 * delta, 0.0, 1.0))
	if Game.shake > 0.0:
		xf.origin += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * Game.shake * 0.35
		Game.shake = maxf(Game.shake - delta * 1.6, 0.0)
	global_transform = xf
	fov = lerpf(fov, want_fov - Game.zoom, clampf(10.0 * delta, 0.0, 1.0))
	Game.zoom = move_toward(Game.zoom, 0.0, 20.0 * delta)
