extends RefCounted
## Builds placeholder low-poly figures (the Night-Bearer and the husks) out of primitive meshes.
## Hierarchy: owner > roll (pivot at the hips, used for dodge-rolls) > model > body > sword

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


static func build(owner_node: Node3D, cloth: Color, skin: Color, hero: bool) -> Dictionary:
	var roll := Node3D.new()
	roll.position = Vector3(0, 0.9, 0)
	owner_node.add_child(roll)
	var model := Node3D.new()
	model.position = Vector3(0, -0.9, 0)
	roll.add_child(model)

	var cloth_m := mat(cloth)
	var skin_m := mat(skin)
	var dark := mat(Color(0.16, 0.15, 0.22))

	part(model, box(Vector3(0.22, 0.8, 0.22)), dark, Vector3(-0.15, 0.4, 0))
	part(model, box(Vector3(0.22, 0.8, 0.22)), dark, Vector3(0.15, 0.4, 0))

	var body := Node3D.new()
	body.position = Vector3(0, 0.85, 0)
	model.add_child(body)

	var skirt := CylinderMesh.new()
	skirt.top_radius = 0.3
	skirt.bottom_radius = 0.5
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
	hat.bottom_radius = 0.72
	hat.height = 0.3
	hat.radial_segments = 8
	hat.rings = 1
	part(body, hat, mat(Color(0.84, 0.7, 0.45)), Vector3(0, 1.6, 0))

	# Sword pivot sits at the right hand. The blade points along -Z (forward).
	var sword := Node3D.new()
	sword.position = Vector3(0.42, 0.55, -0.2)
	body.add_child(sword)
	part(sword, box(Vector3(0.06, 0.05, 1.15)), mat(Color(0.88, 0.88, 0.92), 0.3), Vector3(0, 0, -0.68))
	part(sword, box(Vector3(0.08, 0.08, 0.28)), mat(Color(0.45, 0.08, 0.08)), Vector3(0, 0, 0.02))

	if hero:
		# The Night Box (Kurobako): black lacquer with a violet seam of night.
		var lacquer := mat(Color(0.05, 0.05, 0.07), 0.2)
		part(body, box(Vector3(0.52, 0.62, 0.28)), lacquer, Vector3(0, 0.85, 0.34))
		var seam := StandardMaterial3D.new()
		seam.albedo_color = Color(0.45, 0.35, 1.0)
		seam.emission_enabled = true
		seam.emission = Color(0.4, 0.3, 1.0)
		seam.emission_energy_multiplier = 2.0
		part(body, box(Vector3(0.54, 0.04, 0.3)), seam, Vector3(0, 0.9, 0.34))
		part(body, box(Vector3(0.06, 0.8, 0.05)), mat(Color(0.6, 0.1, 0.1)), Vector3(-0.16, 0.85, 0.2), Vector3(0, 0, 0.5))

	return {"roll": roll, "model": model, "body": body, "sword": sword, "mats": [cloth_m, skin_m]}


static func flash(fig: Dictionary, c: Color) -> void:
	for m in fig.mats:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 1.6


static func unflash(fig: Dictionary) -> void:
	for m in fig.mats:
		m.emission_enabled = false
