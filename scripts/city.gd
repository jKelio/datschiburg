class_name City
extends Node3D
## Baut die Stadt auf: Boden, Haeuser, Wahrzeichen, Baeume, Laternen und Cafes.
## Koordinaten: x = Osten, z = Sueden, 1 Einheit = 1 Meter, Ursprung = Rathausplatz.

const AREA := Rect2(-195, -592, 495, 1567)
const LANDMARKS := ["rathaus", "perlachturm", "augustusbrunnen", "merkurbrunnen", "herkulesbrunnen", "dom", "st_ulrich"]
const CAFES := [[Vector2(-51, -31), "Schirm_gruen"], [Vector2(-43, 13), "Schirm_hell"]]

var data: Dictionary
var materials := {}
var props: Node

func build() -> void:
	data = (load("res://assets/stadt/stadt.json") as JSON).data
	for pair in [["Fassade", "fassade"], ["Dach", "dach"], ["Stein", "stein"]]:
		materials[pair[0]] = ShaderMaterial.new()
		materials[pair[0]].shader = load("res://shaders/%s.gdshader" % pair[1])
	props = load("res://assets/requisiten/requisiten.glb").instantiate()
	_ground()
	var houses: Node3D = load("res://assets/stadt/stadt.glb").instantiate()
	add_child(houses)
	var official := Lod2Import.run(self)
	for block: MeshInstance3D in houses.get_children():
		var c := block.get_aabb().get_center()
		if _count_in(official, Rect2(c.x - 45, c.z - 45, 90, 90)) >= 5:
			block.queue_free()  # amtliche Gebaeude ersetzen die Naeherung
			continue
		paint(block)
		if AREA.grow(20).has_point(Vector2(c.x, c.z)):
			solid(block)
	for id in LANDMARKS:
		var scene: Node3D = load("res://assets/wahrzeichen/%s.glb" % id).instantiate()
		add_child(scene)
		for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			paint(part)
			solid(part)
	_scatter("Baum", data.baeume, 0.75, 1.25, 0.28, 3.0)
	_scatter("Laterne", data.laternen, 1.0, 1.0, 0.13, 4.0)
	for cafe in CAFES:
		var spots := []
		for i in 9:
			spots.append([cafe[0].x + (i % 3 - 1) * 4.7, cafe[0].y + (i / 3 - 1) * 4.7])
		_scatter(cafe[1], spots, 1.0, 1.0, 0.5, 1.0, 0.25)

func _count_in(points: PackedVector2Array, area: Rect2) -> int:
	var n := 0
	for p in points:
		if area.has_point(p):
			n += 1
	return n

func paint(part: MeshInstance3D) -> void:
	for i in part.mesh.get_surface_count():
		var id := part.mesh.surface_get_material(i).resource_name
		part.set_surface_override_material(i, materials.get(id, materials.Stein))

func solid(part: MeshInstance3D) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = part.mesh.create_trimesh_shape()
	body.add_child(shape)
	part.add_child(body)

func _ground() -> void:
	var plane := MeshInstance3D.new()
	plane.mesh = PlaneMesh.new()
	plane.mesh.size = Vector2(3200, 3600)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/boden.gdshader")
	mat.set_shader_parameter("karte", load("res://assets/stadt/boden_sdf.png"))
	plane.material_override = mat
	plane.position = Vector3(50, 0, 190)
	add_child(plane)
	var body := StaticBody3D.new()
	var boxes := [[Vector3(1400, 4, 2600), Vector3(50, -2, 190)]]
	var c := AREA.get_center()  # unsichtbare Grenze am Rand der Kartendaten
	for side in [-1, 1]:
		boxes.append([Vector3(2, 40, AREA.size.y), Vector3(c.x + side * AREA.size.x / 2, 20, c.y)])
		boxes.append([Vector3(AREA.size.x, 40, 2), Vector3(c.x, 20, c.y + side * AREA.size.y / 2)])
	for b in boxes:
		var s := CollisionShape3D.new()
		s.shape = BoxShape3D.new()
		s.shape.size = b[0]
		s.position = b[1]
		body.add_child(s)
	add_child(body)

## Viele gleiche Gegenstaende auf einmal zeichnen; spots = [[Ost, Nord], ...]
func _scatter(id: String, spots: Array, small: float, big: float, radius: float, height: float, wobble := 0.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = props.get_node(id).mesh
	multi.instance_count = spots.size()
	var body := StaticBody3D.new()
	for i in spots.size():
		var s := rng.randf_range(small, big)
		var pos := Vector3(spots[i][0] + rng.randf_range(-wobble, wobble), 0, -spots[i][1] + rng.randf_range(-wobble, wobble))
		var turn := rng.randf_range(-0.2, 0.2) if wobble > 0.0 else rng.randf() * TAU
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * s), pos))
		var shape := CollisionShape3D.new()
		shape.shape = CylinderShape3D.new()
		shape.shape.radius = radius
		shape.shape.height = height
		shape.position = pos + Vector3.UP * height / 2
		body.add_child(shape)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = materials.Stein
	add_child(node)
	add_child(body)
