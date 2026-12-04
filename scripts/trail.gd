extends MeshInstance3D
## A sword trail: a glowing ribbon between the blade's base and tip over the last few frames.
## It freezes during hit-stop, so the arc of a strong hit hangs in the air for a moment.

const Game = preload("res://scripts/game.gd")

var pts: Array = []          # each entry: [base, tip, age]
var color := Color(1.0, 0.86, 0.55)
var life := 0.22
var im := ImmediateMesh.new()
var mat := StandardMaterial3D.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = im
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(2.2, 2.0, 1.7)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func add(base: Vector3, tip: Vector3) -> void:
	pts.append([base, tip, 0.0])
	if pts.size() > 40:
		pts.pop_front()


func _process(delta: float) -> void:
	if Game.hitstop == 0:
		for p in pts:
			p[2] += delta
	while pts.size() > 0 and pts[0][2] > life:
		pts.pop_front()
	im.clear_surfaces()
	if pts.size() < 2:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	var count := pts.size()
	for i in count:
		var p: Array = pts[i]
		var fade := (1.0 - float(p[2]) / life) * (float(i + 1) / count)
		var c := Color(color.r, color.g, color.b, clampf(fade, 0.0, 1.0) * 0.85)
		im.surface_set_color(c)
		im.surface_add_vertex(p[0])
		im.surface_set_color(c)
		im.surface_add_vertex(p[1])
	im.surface_end()
