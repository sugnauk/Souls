extends Camera3D
## Fixed corner camera: a high three-quarter view that never rotates, only follows.
## When locked on, it shifts toward the target so both fighters stay framed.

const Game = preload("res://scripts/game.gd")

var target: Node3D = null
var dir := Vector3(-0.55, 1.0, 1.15).normalized()   # from the focus point toward the camera
var dist := 17.0
var focus := Vector3.ZERO


func _ready() -> void:
	fov = 34.0
	near = 0.5
	far = 500.0
	global_transform.basis = Basis.looking_at(-dir, Vector3.UP)
	if target != null:
		focus = target.global_position


func _process(delta: float) -> void:
	if target == null:
		return
	var want := target.global_position + Vector3(0, 0.8, 0)
	var lt = target.get("lock_target")
	if lt != null and is_instance_valid(lt):
		want = want.lerp(lt.global_position + Vector3(0, 0.8, 0), 0.3)
	focus = focus.lerp(want, clampf(7.0 * delta, 0.0, 1.0))
	var p := focus + dir * dist
	if Game.shake > 0.0:
		p += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * Game.shake * 0.35
		Game.shake = maxf(Game.shake - delta * 1.5, 0.0)
	global_position = p
