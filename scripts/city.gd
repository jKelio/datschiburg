class_name City
extends Node3D
## Baut die Stadt auf: Gelände, Häuser, Wahrzeichen, Bäume, Laternen, Mauern und Cafés.
## Koordinaten: x = Osten, z = Süden, 1 Einheit = 1 Meter, Ursprung = Rathausplatz auf Höhe 0.

const AREA := Rect2(-1000, -600, 1600, 1600)  # quadratisch, das verlangt die Kollision des Geländes
const LANDMARKS := ["rathaus", "perlachturm", "augustusbrunnen", "merkurbrunnen", "herkulesbrunnen", "dom", "st_ulrich"]
const CELLAR := [[Vector2(66.45, -0.3), Vector2(67.1, 12.0), 4], [Vector2(67.4, 12.0), Vector2(68.4, 32.5), 6], [Vector2(68.12, 32.5), Vector2(68.75, 44.9), 4]]  # Ostwand des Rathauses: von, bis, Fenster
const CAFES := [[Vector2(-51, -31), "Schirm_gruen"], [Vector2(-43, 13), "Schirm_hell"]]
const CELL := 160.0  # Bäume und Laternen sind je Feld zusammengefasst, gezeichnet werden nur sichtbare Felder

var data: Dictionary
var materials := {}
var props: Node
var houses := 0  # Zahl der amtlichen Gebäude

func build() -> void:
	data = (load("res://assets/stadt/stadt.json") as JSON).data
	for pair in [["Fassade", "fassade"], ["Dach", "dach"], ["Stein", "stein"], ["Requisite", "stein"], ["Laub", "laub"]]:
		materials[pair[0]] = ShaderMaterial.new()
		materials[pair[0]].shader = load("res://shaders/%s.gdshader" % pair[1])
	materials.Stein.set_shader_parameter("bauwerk", true)  # Putz, Ziegel und Patina, nur für Unbewegtes
	props = load("res://assets/requisiten/requisiten.glb").instantiate()
	Terrain.build(self)
	houses = Lod2Import.run(self)
	for id in LANDMARKS:
		_landmark(id)
	for kind in 3:  # drei verschiedene Bäume, damit sie sich nicht gleichen
		var spots: Array = range(kind, data.baeume.size(), 3).map(func(i): return data.baeume[i])
		_scatter("Baum%d" % kind, spots, 0.28, 3.0, 0.0, TreeMesh.build(kind, materials.Requisite, materials.Laub))
	_scatter("Laterne", data.laternen, 0.13, 4.0)
	Barriers.build(self)
	for cafe in CAFES:
		var spots := []
		for i in 9:
			spots.append([cafe[0].x + (i % 3 - 1) * 4.7, cafe[0].y + (i / 3 - 1) * 4.7])
		_scatter(cafe[1], spots, 0.5, 1.0, 0.25)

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

## Wahrzeichen auf das Gelände stellen. Die Modelle stehen auf einer Ebene, am Hang wachsen ihre Mauern nach unten.
## Teile namens _figuren sind außer Reichweite und brauchen keine Kollision. Teile namens _fein sind Zierrat, den man nur
## aus der Nähe sieht, auch ohne Schatten.
func _landmark(id: String) -> void:
	const NEAR := 70.0
	var scene: Node3D = load("res://assets/wahrzeichen/%s.glb" % id).instantiate()
	add_child(scene)
	var parts := scene.find_children("*", "MeshInstance3D", true, false)
	var surfaces := parts.map(func(part): return range(part.mesh.get_surface_count()).map(func(i): return part.mesh.surface_get_arrays(i)))
	var ground := PackedFloat32Array()
	for list: Array in surfaces:
		for arrays: Array in list:
			for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				if p.y < 0.1:
					ground.append(Terrain.height(p.x, p.z))
	ground.sort()
	var level := ground[ground.size() * 2 / 3]  # eher etwas höher, damit kein Portal im Boden versinkt
	if parts[0].position.y != 0.0:
		level = parts[0].position.y  # Dom und St. Ulrich bringen ihre amtliche Höhe mit
	for n in parts.size():
		var part: MeshInstance3D = parts[n]
		var mesh := ArrayMesh.new()
		for i in surfaces[n].size():
			var arrays: Array = surfaces[n][i]
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for k in points.size():
				if id == "rathaus" and Terrain.height(points[k].x, points[k].z) < level - 2.0 and arrays[Mesh.ARRAY_COLOR][k].to_html(false) == "bdb294":
					continue  # der Sockel läuft hier als Gesims weiter, darunter liegt noch ein Geschoss
				if points[k].y < 0.1:
					points[k].y = minf(points[k].y, Terrain.height(points[k].x, points[k].z) - level - 0.4)
			arrays[Mesh.ARRAY_VERTEX] = points
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(i, part.mesh.surface_get_material(i))
		if id == "rathaus":
			_cellar(mesh, level)
		part.mesh = mesh
		part.position.y = level
		paint(part)
		if part.name.ends_with("_fein"):
			part.visibility_range_end = NEAR
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif not part.name.ends_with("_figuren"):
			solid(part)

## Ostseite des Rathauses: Der Elias-Holl-Platz liegt ein Geschoss tiefer, dort sitzt noch eine Reihe kleiner Fenster.
func _cellar(mesh: ArrayMesh, level: float) -> void:
	const MIDDLE := -4.3  # Höhe der Fenstermitte unter dem Rathausplatz
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for wall: Array in CELLAR:
		var a := Vector3(wall[0].x, MIDDLE, wall[0].y)
		var b := Vector3(wall[1].x, MIDDLE, wall[1].y)
		var along := a.direction_to(b)
		var out := Vector3(along.z, 0, -along.x)
		for i: int in wall[2]:
			var at := a.lerp(b, (i + 0.5) / wall[2])
			if Terrain.height(at.x + out.x, at.z + out.z) - level > MIDDLE - 0.9:
				continue
			for pane: Array in [[0.78, 0.72, 0.05, "bdb294"], [0.56, 0.50, 0.07, "2f3f52"], [0.03, 0.50, 0.09, "bdb294"], [0.56, 0.03, 0.09, "bdb294"]]:  # Rahmen, Glas, Sprossen
				tool.set_color(Color(pane[3]))
				tool.set_normal(out)
				var spot: Vector3 = at + out * pane[2]
				var side: Vector3 = along * pane[0]
				var up: Vector3 = Vector3.UP * pane[1]
				for corner: Vector3 in [side + up, up - side, -side - up, side + up, -side - up, side - up]:
					tool.add_vertex(spot + corner)
	tool.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mesh.surface_get_material(0))

## Viele gleiche Gegenstände auf einmal zeichnen; spots = [[Ost, Nord, Größe], ...], die Größe darf fehlen
## Ohne eigenes Netz kommt es aus requisiten.glb.
func _scatter(id: String, spots: Array, radius: float, height: float, wobble := 0.0, mesh: Mesh = null) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var cells := {}
	var body := StaticBody3D.new()
	for spot: Array in spots:
		var s: float = spot[2] if spot.size() > 2 else 1.0
		var pos := Terrain.on(spot[0] + rng.randf_range(-wobble, wobble), -spot[1] + rng.randf_range(-wobble, wobble))
		var turn := rng.randf_range(-0.2, 0.2) if wobble > 0.0 else rng.randf() * TAU
		cells.get_or_add(Vector2i((Vector2(pos.x, pos.z) / CELL).floor()), []).append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * s), pos))
		var shape := CollisionShape3D.new()
		shape.shape = CylinderShape3D.new()
		shape.shape.radius = radius * s
		shape.shape.height = height
		shape.position = pos + Vector3.UP * height / 2
		body.add_child(shape)
	add_child(body)
	for list: Array in cells.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh if mesh else props.get_node(id).mesh
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		if mesh == null:
			node.material_override = materials.Requisite
		add_child(node)
