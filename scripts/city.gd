class_name City
extends Node3D
## Baut die Stadt auf: Gelände, Häuser, Wahrzeichen, Bäume, Laternen, Mauern und Cafés.
## Koordinaten: x = Osten, z = Süden, 1 Einheit = 1 Meter, Ursprung = Rathausplatz auf Höhe 0.

const AREA := Rect2(-1000, -600, 1600, 1600)  # quadratisch, das verlangt die Kollision des Geländes
const LANDMARKS := ["rathaus", "perlachturm", "augustusbrunnen", "merkurbrunnen", "herkulesbrunnen", "dom", "st_ulrich", "hauptbahnhof", "st_moritz", "zeughaus", "michaelsgruppe", "schaezlerpalais", "rotes_tor"]
const CAFES := [[Vector2(-51, -31), "Schirm_gruen"], [Vector2(-43, 13), "Schirm_hell"]]
const TABLE := Vector2(0.95, -0.2)  # so weit (Ost, Süd) steht der Tisch neben seinem Schirm, die Stühle reichen einen Meter um ihn herum
const FAR_BUNDLES := 120.0  # näher kommt kein Baum, der noch im großen Bündel steckt
const CELL := 160.0  # Bäume und Laternen sind je Feld zusammengefasst, gezeichnet werden nur sichtbare Felder

var data: Dictionary
var materials := {}
var props: Node
var houses := 0  # Zahl der amtlichen Gebäude

## Treppen und Portalstufen, die Passanten benutzen: halbe Breite, dann der Weg darüber (Ost, Höhe, Süd)
const STEPS := [
	[1.0, Vector3(54.9, -0.5, -17.0), Vector3(54.75, -0.51, -20.0), Vector3(54.1, -2.65, -24.98), Vector3(53.98, -2.65, -25.88), Vector3(53.2, -5.65, -31.85)],  # Perlachberg
	[2.0, Vector3(30.2, -0.36, 23.65), Vector3(31.0, -0.08, 23.65), Vector3(32.5, -0.08, 23.65)],  # Rathaus
	[1.9, Vector3(117.4, 7.4, 812.1), Vector3(117.4, 7.7, 812.9), Vector3(117.4, 7.7, 815.4)],  # St. Ulrich, Portal am Turm
	[0.7, Vector3(148.0, 6.2, 771.9), Vector3(149.2, 7.1, 772.0), Vector3(150.4, 7.1, 772.0)],  # St. Ulrich, Nordportal
	[0.7, Vector3(-98.25, 3.25, -451.7), Vector3(-98.0, 3.6, -450.7), Vector3(-97.75, 3.6, -449.7)],  # Dom, Nordportal
	[44.2, Vector3(-847.51, 2.75, 370.39), Vector3(-848.90, 3.56, 371.21), Vector3(-853.07, 3.56, 373.69)],  # Hauptbahnhof, Stufen und Vorhalle
	[2.0, Vector3(-37.26, 0.29, 234.94), Vector3(-36.21, 0.58, 234.61), Vector3(-35.93, 0.63, 234.52)],  # St. Moritz, Westportal
	[1.8, Vector3(-16.81, -0.24, 214.09), Vector3(-16.49, 0.35, 215.09), Vector3(-16.30, 0.35, 215.66)],  # St. Moritz, Nordportal
]

func build() -> void:
	data = (load("res://assets/stadt/stadt.json") as JSON).data
	for pair in [["Fassade", "fassade"], ["Dach", "dach"], ["Stein", "stein"], ["Requisite", "moebel"], ["Scheibe", "scheibe"], ["Rinde", "rinde"], ["Borke", "rinde"]] + TreeMesh.LAYERS.map(func(layer): return [layer, "laub"]):
		materials[pair[0]] = ShaderMaterial.new()
		materials[pair[0]].shader = load("res://shaders/%s.gdshader" % pair[1])
	materials.Requisite.set_shader_parameter("plakate", preload("res://assets/material/plakate.webp"))
	materials.Scheibe.resource_name = "Glas"
	materials.Scheibe.set_shader_parameter("weit", 1e6)  # Vitrinen und Laternen bleiben auch in der Ferne durchsichtig
	materials.Borke.set_shader_parameter("platane", true)
	for i in TreeMesh.LAYERS.size():
		materials[TreeMesh.LAYERS[i]].set_shader_parameter("schicht", i)
	props = load("res://assets/requisiten/requisiten.glb").instantiate()
	Terrain.build(self)
	Quays.build(self)
	Rails.build(self)
	Platforms.build(self)
	Catenary.build(self)
	houses = Lod2Import.run(self)
	for id in LANDMARKS:
		_landmark(id)
	_trees()
	add_child(Lawn.new())
	_scatter("Laterne", data.laternen, 0.13, 4.0)
	Barriers.build(self)
	var street: Dictionary = (load("res://assets/stadt/strassenraum.json") as JSON).data
	RoadMarks.build(self, street)
	Overhead.build(self, street)
	Furniture.build(self, street)
	for steps: Array in STEPS:
		for i in range(1, steps.size() - 1):
			Terrain.add_deck(steps[i], steps[i + 1], steps[0])
	for cafe in CAFES:
		_scatter(cafe[1], umbrellas(cafe), 0.5, 1.0, 0.25)

## Standorte der neun Sonnenschirme eines Straßencafés (Ost, Nord)
static func umbrellas(cafe: Array) -> Array:
	return range(9).map(func(i: int): return [cafe[0].x + (i % 3 - 1) * 4.7, cafe[0].y + (i / 3 - 1) * 4.7])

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
	var level: float = parts[0].position.y  # bis auf die Brunnen bringen alle ihre Höhe mit
	if level == 0.0:
		var ground := PackedFloat32Array()
		for list: Array in surfaces:
			for arrays: Array in list:
				for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
					if p.y < 0.1:
						ground.append(Terrain.height(p.x, p.z))
		ground.sort()
		level = ground[ground.size() * 2 / 3]  # eher etwas höher, damit kein Portal im Boden versinkt
	for n in parts.size():
		var part: MeshInstance3D = parts[n]
		var mesh := ArrayMesh.new()
		for i in surfaces[n].size():
			var arrays: Array = surfaces[n][i]
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for k in points.size():
				if points[k].y < 0.1:
					points[k].y = minf(points[k].y, Terrain.height(points[k].x, points[k].z) - level - 0.4)
			arrays[Mesh.ARRAY_VERTEX] = points
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(i, part.mesh.surface_get_material(i))
		part.mesh = mesh
		part.position.y = level
		paint(part)
		if part.name.ends_with("_fein"):
			part.visibility_range_end = NEAR
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif not part.name.ends_with("_figuren"):
			solid(part)

## Möbeln und Requisiten ihre Shader geben. Die Fläche namens Glas ist durchsichtig, alles andere zeichnet moebel.gdshader.
func dress(mesh: Mesh) -> Mesh:
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, materials.Scheibe if mesh.surface_get_material(i).resource_name == "Glas" else materials.Requisite)
	return mesh

## OpenStreetMap kennt die Arten fast nie. Bäume, die beisammenstehen, sind hier von derselben, wie in Alleen und Parks üblich.
func _trees() -> void:
	var groups := {}
	for i in data.baeume.size():
		var luck := absi(hash(Vector2i((Vector2(data.baeume[i][0], data.baeume[i][1]) / 70.0).floor()))) % 100
		var kind: String = TreeMesh.KINDS[0 if luck < 42 else 1 if luck < 70 else 2 if luck < 82 else 3]
		groups.get_or_add([kind, i % TreeMesh.VARIANTS], []).append(data.baeume[i])
	for key: Array in groups:
		_scatter("Baum%s%d" % key, groups[key], 0.28, 3.0, 0.0, TreeMesh.build(key[0], key[1], materials.Borke if key[0] == "platane" else materials.Rinde, materials[key[0]]), 64.0, 256.0)

## Viele gleiche Gegenstände auf einmal zeichnen; spots = [[Ost, Nord, Größe], ...], die Größe darf fehlen
## Ohne eigenes Netz kommt es aus requisiten.glb. cell = Feld, dessen Gegenstände zusammen gezeichnet werden. Kleine Felder treffen die
## Detailstufe besser, kosten aber Zeichenaufrufe. Mit far > 0 übernehmen weit weg größere Felder.
func _scatter(id: String, spots: Array, radius: float, height: float, wobble := 0.0, mesh: Mesh = null, cell := CELL, far := 0.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var cells := {}
	var body := StaticBody3D.new()
	for spot: Array in spots:
		var s: float = spot[2] if spot.size() > 2 else 1.0
		var pos := Terrain.on(spot[0] + rng.randf_range(-wobble, wobble), -spot[1] + rng.randf_range(-wobble, wobble))
		var turn := rng.randf_range(-0.2, 0.2) if wobble > 0.0 else rng.randf() * TAU
		cells.get_or_add(Vector2i((Vector2(pos.x, pos.z) / cell).floor()), []).append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * s), pos))
		var shape := CollisionShape3D.new()
		shape.shape = CylinderShape3D.new()
		shape.shape.radius = radius * s
		shape.shape.height = height
		shape.position = pos + Vector3.UP * height / 2
		body.add_child(shape)
	add_child(body)
	if mesh == null:
		mesh = dress(props.get_node(id).mesh)
	var wide := {}  # großes Feld -> alles darin, später das Bündel
	if far > 0.0:
		for key: Vector2i in cells:
			wide.get_or_add(Vector2i((Vector2(key) * cell / far).floor()), []).append_array(cells[key])
	for key: Vector2i in wide:
		wide[key] = _bundle(mesh, wide[key])
		wide[key].visibility_range_begin = far * 0.7 + FAR_BUNDLES  # gemessen wird bis zur Mitte des Felds
		wide[key].visibility_range_begin_margin = 8.0
	for key: Vector2i in cells:
		var node := _bundle(mesh, cells[key])
		if far > 0.0:
			node.visibility_parent = node.get_path_to(wide[Vector2i((Vector2(key) * cell / far).floor())])

func _bundle(mesh: Mesh, places: Array) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = places.size()
	for i in places.size():
		multi.set_instance_transform(i, places[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	add_child(node)
	return node
