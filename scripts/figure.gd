extends RefCounted
## Builds placeholder low-poly figures (the Night-Bearer, husks and the Scarecrow Lord).
## Hierarchy: owner > roll (pivot at the hips, for dodge-rolls) > model > legs + body > sword

static func mat(c: Color, rough: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


static func part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## kind: "hero", "husk" or "scarecrow"
static func build(owner_node: Node3D, cloth: Color, skin: Color, kind: String) -> Dictionary:
	var roll := Node3D.new()
	roll.position = Vector3(0, 0.9, 0)
	owner_node.add_child(roll)
	var model := Node3D.new()
	model.position = Vector3(0, -0.9, 0)
	roll.add_child(model)

	var cloth_m := mat(cloth)
	var skin_m := mat(skin)
	var dark := mat(Color(0.16, 0.15, 0.22) if kind == "hero" else cloth.darkened(0.45))

	# Legs swing from the hip.
	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.15, 0.8, 0)
	model.add_child(leg_l)
	part(leg_l, box(Vector3(0.22, 0.8, 0.22)), dark, Vector3(0, -0.4, 0))
	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.15, 0.8, 0)
	model.add_child(leg_r)
	part(leg_r, box(Vector3(0.22, 0.8, 0.22)), dark, Vector3(0, -0.4, 0))

	var body := Node3D.new()
	body.position = Vector3(0, 0.85, 0)
	model.add_child(body)

	var skirt := CylinderMesh.new()
	skirt.top_radius = 0.3
	skirt.bottom_radius = 0.52
	skirt.height = 0.8
	skirt.radial_segments = 6
	skirt.rings = 1
	part(body, skirt, cloth_m, Vector3(0, 0.05, 0))
	part(body, box(Vector3(0.66, 0.75, 0.4)), cloth_m, Vector3(0, 0.8, 0))
	part(body, box(Vector3(0.18, 0.62, 0.18)), cloth_m, Vector3(-0.42, 0.78, 0), Vector3(0, 0, 0.2))
	part(body, box(Vector3(0.18, 0.62, 0.18)), cloth_m, Vector3(0.42, 0.78, -0.08), Vector3(-0.4, 0, -0.2))

	var head := SphereMesh.new()
	head.radius = 0.21
	head.height = 0.42
	head.radial_segments = 6
	head.rings = 3
	part(body, head, skin_m, Vector3(0, 1.38, 0))

	var hat := CylinderMesh.new()
	hat.top_radius = 0.02
	hat.bottom_radius = 0.95 if kind == "scarecrow" else 0.72
	hat.height = 0.36 if kind == "scarecrow" else 0.3
	hat.radial_segments = 8
	hat.rings = 1
	part(body, hat, mat(Color(0.84, 0.7, 0.45)), Vector3(0, 1.6, 0))

	# Sword pivot at the right hand. The blade points along -Z (forward).
	var sword := Node3D.new()
	sword.position = Vector3(0.42, 0.55, -0.2)
	body.add_child(sword)
	var blade_m := mat(Color(0.9, 0.9, 0.94), 0.25)
	blade_m.metallic = 0.8
	part(sword, box(Vector3(0.06, 0.05, 1.15)), blade_m, Vector3(0, 0, -0.68))
	part(sword, box(Vector3(0.08, 0.08, 0.28)), mat(Color(0.45, 0.08, 0.08)), Vector3(0, 0, 0.02))
	part(sword, box(Vector3(0.2, 0.03, 0.2)), mat(Color(0.2, 0.17, 0.12)), Vector3(0, 0, -0.12))

	if kind == "hero":
		# The Night Box (Kurobako): black lacquer with a violet seam of night.
		var lacquer := mat(Color(0.05, 0.05, 0.07), 0.15)
		part(body, box(Vector3(0.52, 0.62, 0.28)), lacquer, Vector3(0, 0.85, 0.34))
		var seam := StandardMaterial3D.new()
		seam.albedo_color = Color(0.45, 0.35, 1.0)
		seam.emission_enabled = true
		seam.emission = Color(0.4, 0.3, 1.0)
		seam.emission_energy_multiplier = 2.5
		part(body, box(Vector3(0.54, 0.04, 0.3)), seam, Vector3(0, 0.9, 0.34))
		part(body, box(Vector3(0.06, 0.8, 0.05)), mat(Color(0.6, 0.1, 0.1)), Vector3(-0.16, 0.85, 0.2), Vector3(0, 0, 0.5))
		# A trailing sash that catches the light.
		part(body, box(Vector3(0.1, 0.5, 0.03)), mat(Color(0.75, 0.15, 0.12)), Vector3(0.22, 0.25, 0.24), Vector3(0.3, 0, 0.1))
	elif kind == "scarecrow":
		# The cross-beam a scarecrow hangs from, and straw bursting from the sleeves.
		part(body, box(Vector3(2.2, 0.16, 0.16)), mat(Color(0.36, 0.25, 0.15)), Vector3(0, 1.0, 0.12))
		var straw := mat(Color(0.9, 0.76, 0.38))
		for x in [-1.05, 1.05]:
			part(body, box(Vector3(0.26, 0.4, 0.26)), straw, Vector3(x, 0.92, 0.12), Vector3(0, 0, 0.4 * signf(x)))
		part(body, box(Vector3(0.5, 0.22, 0.42)), straw, Vector3(0, 0.42, 0))

	return {"roll": roll, "model": model, "body": body, "sword": sword, "leg_l": leg_l, "leg_r": leg_r, "blade": blade_m, "mats": [cloth_m, skin_m]}


static func flash(fig: Dictionary, c: Color, energy: float = 1.6) -> void:
	for m in fig.mats:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy


static func unflash(fig: Dictionary) -> void:
	for m in fig.mats:
		m.emission_enabled = false


## World-space base and tip of the blade, for sword trails and hit streaks.
static func blade_points(fig: Dictionary) -> Array:
	var s: Node3D = fig.sword
	var t := s.global_transform
	return [t * Vector3(0, 0, -0.3), t * Vector3(0, 0, -1.25)]
