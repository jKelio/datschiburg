class_name City
extends Node3D
## Baut die Stadt auf: Gelände, Häuser, Wahrzeichen, Bäume, Laternen, Mauern und Cafés.
## Koordinaten: x = Osten, z = Süden, 1 Einheit = 1 Meter, Ursprung = Rathausplatz auf Höhe 0.

const AREA := Rect2(-1000, -600, 1600, 1600)  # quadratisch, das verlangt die Kollision des Geländes
const LANDMARKS := ["rathaus", "perlachturm", "augustusbrunnen", "merkurbrunnen", "herkulesbrunnen", "dom", "st_ulrich", "hauptbahnhof", "st_moritz", "zeughaus", "michaelsgruppe", "schaezlerpalais", "rotes_tor"]
const CAFES := [[Vector2(-51, -31), "Schirm_gruen"], [Vector2(-43, 13), "Schirm_hell"]]
const TABLE := Vector2(0.95, -0.2)  # so weit (Ost, Süd) steht der Tisch neben seinem Schirm, die Stühle reichen einen Meter um ihn herum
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
	[5.5, Vector3(-898.26, 2.45, 347.38), Vector3(-897.44, 2.87, 348.75), Vector3(-852.31, 2.87, 424.88), Vector3(-851.49, 2.45, 426.26)],  # Hausbahnsteig, darunter liegt im Gelände die Baugrube
	[2.0, Vector3(-37.26, 0.29, 234.94), Vector3(-36.21, 0.58, 234.61), Vector3(-35.93, 0.63, 234.52)],  # St. Moritz, Westportal
	[1.8, Vector3(-16.81, -0.24, 214.09), Vector3(-16.49, 0.35, 215.09), Vector3(-16.30, 0.35, 215.66)],  # St. Moritz, Nordportal
]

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
