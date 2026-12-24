class_name Barriers
## Mauern, Hecken, Zäune und Stege aus OpenStreetMap. Mauern und Zäune folgen dem Gelände, Stege liegen von Ufer zu Ufer.

const STEP := 2.4  # Abstand der Stützpunkte, bei Zäunen auch der Pfosten
const HOP := 0.85  # Hecken und niedrige Zäune halten nur bis hierhin auf, darüber kann man springen
const LOOK := {  # halbe Dicke, Farben
	mauer = [0.17, ["c9bda6", "d6cdb9", "b9ab94"]], hecke = [0.36, ["4f6b35", "5b7a3c", "476233"]], zaun = [0.03, ["5a6468", "6d5a46", "4d5a50"]],
}

static func build(city: City) -> void:
	var cells := {}  # Feld -> {stein, laub: SurfaceTool, faces: Kollision}
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for entry: Array in city.data.mauern:
		var points := _points(entry[2])
		if points.size() < 2:
			continue
		_line(_cell(cells, points[0]), entry[0], entry[1], points, rng)
	for entry: Array in city.data.stege:
		var a := Terrain.on(entry[0], -entry[1], 0.04)
		var b := Terrain.on(entry[2], -entry[3], 0.04)
		Terrain.add_deck(a, b, entry[4])
		_deck(_cell(cells, a), a, b, entry[4], entry[5] == "holz", rng)
	for cell: Dictionary in cells.values():
		var mesh := ArrayMesh.new()
		cell.stein.index()
		cell.stein.commit(mesh)
		mesh.surface_set_material(0, city.materials.Requisite)
		if cell.leaves > 0:
			cell.laub.index()
			cell.laub.commit(mesh)
			mesh.surface_set_material(1, city.materials.Laub)
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.visibility_range_end = 420.0  # dünne Linien flimmern sonst nur noch
		city.add_child(part)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = ConcavePolygonShape3D.new()
		shape.shape.backface_collision = true
		shape.shape.set_faces(cell.faces)
		body.add_child(shape)
		part.add_child(body)

static func _cell(cells: Dictionary, at: Vector3) -> Dictionary:
	var key := Vector2i((Vector2(at.x, at.z) / City.CELL).floor())
	if not cells.has(key):
		cells[key] = {stein = SurfaceTool.new(), laub = SurfaceTool.new(), faces = PackedVector3Array(), leaves = 0}
		cells[key].stein.begin(Mesh.PRIMITIVE_TRIANGLES)
		cells[key].laub.begin(Mesh.PRIMITIVE_TRIANGLES)
	return cells[key]

## Steg mit Bohlen oder Platten und einem Geländer auf beiden Seiten; a und b liegen auf der Lauffläche
static func _deck(cell: Dictionary, a: Vector3, b: Vector3, half: float, wood: bool, rng: RandomNumberGenerator) -> void:
	const THICK := 0.2
	var side := Vector3(a.z - b.z, 0, b.x - a.x).normalized()
	var boards := ceili(a.distance_to(b) / (0.24 if wood else 1.2))
	for i in boards:
		var tone := Color("8d7355" if wood else "b3a996") * rng.randf_range(0.86, 1.08)
		_strip(cell.stein, a.lerp(b, float(i) / boards) + Vector3.DOWN * THICK, a.lerp(b, (i + 1.0) / boards) + Vector3.DOWN * THICK, side * half, side * half, THICK, Color(tone.r, tone.g, tone.b))
	_block(cell.faces, a + Vector3.DOWN * THICK, b + Vector3.DOWN * THICK, side * half, side * half, THICK)
	var posts := maxi(2, roundi(a.distance_to(b) / 1.5) + 1)
	var metal := Color("4d5a50")
	for hand: float in [-1.0, 1.0]:
		var edge := side * hand * (half - 0.06)
		for level in [0.5, 0.98]:
			_strip(cell.stein, a + edge + Vector3.UP * level, b + edge + Vector3.UP * level, side * 0.025, side * 0.025, 0.05, metal)
		for i in posts:
			var foot := a.lerp(b, i / (posts - 1.0)) + edge
			var along := (b - a).normalized() * 0.03
			_strip(cell.stein, foot - along, foot + along, side * 0.03, side * 0.03, 1.02, metal.darkened(0.15))
		_block(cell.faces, a + edge, b + edge, side * 0.04, side * 0.04, HOP)

## Stützpunkte auf dem Boden, höchstens STEP Meter auseinander
static func _points(flat: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, flat.size(), 2):
		var p := Vector2(flat[i], -flat[i + 1])
		if out.is_empty():
			out.append(Terrain.on(p.x, p.y))
			continue
		var before := Vector2(out[-1].x, out[-1].z)
		var steps := ceili(before.distance_to(p) / STEP)
		for k in range(1, steps + 1):
			var q := before.lerp(p, float(k) / steps)
			out.append(Terrain.on(q.x, q.y))
	return out

static func _line(cell: Dictionary, kind: String, tall: float, points: PackedVector3Array, rng: RandomNumberGenerator) -> void:
	var half: float = LOOK[kind][0]
	var color := Color(LOOK[kind][1][rng.randi() % 3])
	var sides := PackedVector3Array()  # nach rechts zeigend, an Ecken auf Gehrung
	for i in points.size():
		var a := (points[i] - points[maxi(i - 1, 0)]) * Vector3(1, 0, 1)
		var b := (points[mini(i + 1, points.size() - 1)] - points[i]) * Vector3(1, 0, 1)
		var n := Vector3(-a.z, 0, a.x).normalized() + Vector3(-b.z, 0, b.x).normalized()
		var straight := Vector3(-b.z, 0, b.x).normalized() if i < points.size() - 1 else Vector3(-a.z, 0, a.x).normalized()
		n = n.normalized()
		sides.append(n * half / maxf(n.dot(straight), 0.5))
	var stop := tall if kind == "mauer" else minf(tall, HOP)
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var down := Vector3.DOWN * (0.5 + absf(a.y - b.y) * 0.3)
		_block(cell.faces, a + down, b + down, sides[i], sides[i + 1], stop - down.y)
		if kind == "zaun":
			for level in [0.25, 0.95]:
				_strip(cell.stein, a + Vector3.UP * tall * level, b + Vector3.UP * tall * level, sides[i] * 0.6, sides[i + 1] * 0.6, 0.05, color)
			var along := (b - a).normalized() * 0.035
			var across := sides[i].normalized() * 0.035
			for post in [a, b] if i == points.size() - 2 else [a]:
				_strip(cell.stein, post - along + down, post + along + down, across, across, tall + 0.06 - down.y, color.darkened(0.15))
			continue
		_strip(cell.stein, a + down, b + down, sides[i], sides[i + 1], tall - down.y, color if kind == "mauer" else color.darkened(0.45))
		if kind == "mauer":  # Abdeckung mit kleinem Überstand
			_strip(cell.stein, a + Vector3.UP * tall, b + Vector3.UP * tall, sides[i] * 1.35, sides[i + 1] * 1.35, 0.09, Color("a79c8b"))
		else:
			_leaves(cell, a, b, sides[i], tall, color, rng)

## Quader über einer Grundlinie: beide Seiten, Oberseite und Enden
static func _strip(tool: SurfaceTool, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, tall: float, color: Color) -> void:
	var up := Vector3.UP * tall
	var along := (b - a).normalized()
	for quad in [[a + side_a, b + side_b, b + side_b + up, a + side_a + up, side_a.normalized()], [b - side_b, a - side_a, a - side_a + up, b - side_b + up, -side_a.normalized()],
			[a + side_a + up, b + side_b + up, b - side_b + up, a - side_a + up, Vector3.UP], [a - side_a, a + side_a, a + side_a + up, a - side_a + up, -along], [b + side_b, b - side_b, b - side_b + up, b + side_b + up, along]]:
		tool.set_color(color)
		tool.set_normal(quad[4])
		var turned: bool = (quad[1] - quad[0]).cross(quad[2] - quad[0]).dot(quad[4]) > 0.0  # Godot: Vorderseite im Uhrzeigersinn
		for k in [0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]:
			tool.add_vertex(quad[k])

static func _block(faces: PackedVector3Array, a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, tall: float) -> void:
	var up := Vector3.UP * tall
	for quad in [[a + side_a, b + side_b, b + side_b + up, a + side_a + up], [b - side_b, a - side_a, a - side_a + up, b - side_b + up], [a + side_a + up, b + side_b + up, b - side_b + up, a - side_a + up]]:
		for k in [0, 1, 2, 0, 2, 3]:
			faces.append(quad[k])

## Laubflächen auf beiden Seiten und oben, gezeichnet von laub.gdshader
static func _leaves(cell: Dictionary, a: Vector3, b: Vector3, side: Vector3, tall: float, color: Color, rng: RandomNumberGenerator) -> void:
	var along := (b - a).normalized()
	var out := side.normalized()
	for i in ceili(a.distance_to(b) * (5.0 + 7.0 * tall)):
		var around := rng.randf() * (2.0 * tall + 2.0 * side.length())  # einmal die Seite hoch, oben hinüber und wieder hinunter
		var normal := out
		var at := side + Vector3.UP * around
		if around > tall + 2.0 * side.length():
			normal = -out
			at = -side + Vector3.UP * (around - tall - 2.0 * side.length())
		elif around > tall:
			normal = Vector3.UP
			at = side - out * (around - tall) + Vector3.UP * tall
		at += a.lerp(b, rng.randf()) + normal * rng.randf_range(-0.03, 0.07)
		var facing := (normal + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.5, 0.8), rng.randf_range(-1, 1)) * 0.45).normalized()
		var right := facing.cross(Vector3.UP if absf(facing.y) < 0.9 else along).normalized().rotated(facing, rng.randf() * TAU)
		var up := right.cross(facing)
		var size := rng.randf_range(0.24, 0.36)
		var tone := color * rng.randf_range(0.92, 1.2)
		cell.laub.set_normal((normal + Vector3.UP * 0.3).normalized())
		cell.laub.set_color(Color(tone.r, tone.g, tone.b))
		cell.laub.set_uv2(Vector2(rng.randf() * 100.0, 0))
		var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			cell.laub.set_uv(corners[k])
			cell.laub.add_vertex(at + (right * corners[k].x + up * corners[k].y) * size)
		cell.leaves += 1
