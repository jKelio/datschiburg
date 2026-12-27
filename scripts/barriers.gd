class_name Barriers
## Mauern, Hecken, Zäune und Stege aus OpenStreetMap. Mauern und Zäune folgen dem Gelände, Stege liegen von Ufer zu Ufer.

const STEP := 2.4  # Abstand der Stützpunkte, bei Zäunen auch der Pfosten
const HOP := 0.85  # Hecken und niedrige Zäune halten nur bis hierhin auf, darüber kann man springen
const LOOK := {  # halbe Dicke, Farben, dahinter bei Zäunen der Stoff für moebel.gdshader (03 = Holz)
	mauer = [0.17, ["c9bda6", "d6cdb9", "b9ab94"]], hecke = [0.36, ["4f6b35", "5b7a3c", "476233"]], zaun = [0.03, ["5a6468ff", "6d5a4603", "4d5a50ff"]],
}

static func build(city: City) -> void:
	var cells := {}  # Feld -> {Stein, Requisite, hecke: SurfaceTool, faces: Kollision}
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var decks := []  # [Anfang, Ende, halbe Breite, Höhe der Lauffläche an beiden Enden]
	for entry: Array in city.data.stege:
		var a := Vector2(entry[0], -entry[1])
		var b := Vector2(entry[2], -entry[3])
		a = Quays.ashore(a, b.direction_to(a))
		b = Quays.ashore(b, a.direction_to(b))
		var rise := 0.04
		for k in 41:  # der Steg liegt auf den Platten der Ufermauern auf
			for side: float in [-1.0, 0.0, 1.0]:
				var p := a.lerp(b, k / 40.0)
				var q: Vector2 = p + (b - a).orthogonal().normalized() * side * entry[4]
				if absf(Quays.depth(q)) < 0.4:
					rise = maxf(rise, Quays.land(q) + 0.08 - lerpf(Quays.land(a), Quays.land(b), k / 40.0))
		decks.append([a, b, entry[4], Quays.land(a) + rise, Quays.land(b) + rise])
	for entry: Array in city.data.mauern:
		var stage := _stage(entry, decks)
		for piece in _pieces(entry[2], decks):
			var points := _points(piece, LOOK[entry[0]][0])
			if stage > -INF:
				points = PackedVector3Array(Array(piece).map(func(p: Vector2): return Vector3(p.x, stage, p.y)))
			if points.size() > 1:
				_line(_cell(cells, points[0]), entry[0], entry[1], points, rng)
		if stage > -INF:
			_platform(_cell(cells, Vector3(entry[2][0], 0.0, -entry[2][1])), entry[2], stage, rng)
	for i in decks.size():
		var a: Vector2 = decks[i][0]
		var b: Vector2 = decks[i][1]
		var from := Vector3(a.x, decks[i][3], a.y)
		var to := Vector3(b.x, decks[i][4], b.y)
		var wood: bool = city.data.stege[i][5] == "holz"
		Terrain.add_deck(from, to, decks[i][2])
		_deck(_cell(cells, from), from, to, decks[i][2], wood, rng)
		for end: Array in [[from, b.direction_to(a)], [to, a.direction_to(b)]]:  # schräg hinunter, denn über mehr als 9 cm kommt man nur mit einem Sprung
			if Quays.depth(Vector2(end[0].x, end[0].z)) > -0.45:
				continue  # endet auf einer Plattform im Wasser
			var foot := _ramp(end[0], end[1])
			Terrain.add_deck(foot, end[0], decks[i][2])
			_boards(_cell(cells, from), foot, end[0], decks[i][2], wood, rng)
	for cell: Dictionary in cells.values():
		var mesh := ArrayMesh.new()
		for id: String in ["Stein", "Requisite", "hecke"]:
			var before := mesh.get_surface_count()
			cell[id].index()
			cell[id].commit(mesh)
			if mesh.get_surface_count() > before:
				mesh.surface_set_material(before, city.materials[id])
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
		cells[key] = {Stein = SurfaceTool.new(), Requisite = SurfaceTool.new(), hecke = SurfaceTool.new(), faces = PackedVector3Array()}
		for id: String in ["Stein", "Requisite", "hecke"]:
			cells[key][id].begin(Mesh.PRIMITIVE_TRIANGLES)
	return cells[key]

## Fuß der Rampe am Ende eines Stegs
static func _ramp(top: Vector3, way: Vector2) -> Vector3:
	var foot := top
	var long := 0.4
	for k in 4:
		foot = Terrain.on(top.x + way.x * long, top.z + way.y * long, -0.01)
		long = clampf((top.y - foot.y) * 5.0, 0.4, 3.0)
	return foot

static func _boards(cell: Dictionary, a: Vector3, b: Vector3, half: float, wood: bool, rng: RandomNumberGenerator) -> void:
	const THICK := 0.2
	var side := Vector3(a.z - b.z, 0, b.x - a.x).normalized()
	var boards := ceili(a.distance_to(b) / (0.24 if wood else 1.2))
	for i in boards:
		var tone := Color("8d7355" if wood else "b3a996") * rng.randf_range(0.86, 1.08)
		_strip(cell.Requisite if wood else cell.Stein, a.lerp(b, float(i) / boards) + Vector3.DOWN * THICK, a.lerp(b, (i + 1.0) / boards) + Vector3.DOWN * THICK, side * half, side * half, THICK,
				Color(tone.r, tone.g, tone.b, 3.0 / 255.0))
	_block(cell.faces, a + Vector3.DOWN * THICK, b + Vector3.DOWN * THICK, side * half, side * half, THICK)

## Ein Zaun, der ganz im Wasser steht, umgibt eine Plattform am Ende eines Stegs. Ergebnis: ihre Höhe, sonst -INF
static func _stage(entry: Array, decks: Array) -> float:
	var ring := _ring(entry[2])
	if entry[0] != "zaun" or ring.size() < 5 or Array(ring).any(func(p: Vector2): return Quays.depth(p) < 0.3):
		return -INF
	for deck: Array in decks:
		for end in 2:
			if Geometry2D.is_point_in_polygon(deck[end], ring):
				return deck[3 + end]
	return -INF

static func _ring(flat: Array) -> PackedVector2Array:
	return PackedVector2Array(range(0, flat.size(), 2).map(func(i: int): return Vector2(flat[i], -flat[i + 1])))

## Bohlen quer über den ganzen Ring, darunter Pfähle
static func _platform(cell: Dictionary, flat: Array, high: float, rng: RandomNumberGenerator) -> void:
	const BOARD := 0.24
	const THICK := 0.14
	var ring := _ring(flat)
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
		_strip(cell.Requisite, Vector3(p.x - 0.07, high - 2.2, p.y), Vector3(p.x + 0.07, high - 2.2, p.y), Vector3(0, 0, 0.07), Vector3(0, 0, 0.07), 2.2 - THICK, Color(0.30, 0.25, 0.20, 3.0 / 255.0))
	for i in ceili(box.size.y / BOARD):
		var y := box.position.y + (i + 0.5) * BOARD
		for board in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(box.position.x - 1.0, y), Vector2(box.end.x + 1.0, y)]), ring):
			var tone := Color("8d7355") * rng.randf_range(0.86, 1.08)
			var a := Vector3(minf(board[0].x, board[-1].x) - 0.08, high - THICK, y)
			var b := Vector3(maxf(board[0].x, board[-1].x) + 0.08, high - THICK, y)
			_strip(cell.Requisite, a, b, Vector3(0, 0, BOARD / 2.0), Vector3(0, 0, BOARD / 2.0), THICK, Color(tone.r, tone.g, tone.b, 3.0 / 255.0))
			_block(cell.faces, a, b, Vector3(0, 0, BOARD / 2.0), Vector3(0, 0, BOARD / 2.0), THICK)
	var middle := Vector3(box.get_center().x, high, box.get_center().y)
	Terrain.add_deck(middle - Vector3(box.size.x * 0.45, 0, 0), middle + Vector3(box.size.x * 0.45, 0, 0), box.size.y * 0.45 - 0.5)

## Steg mit Bohlen oder Platten und einem Geländer auf beiden Seiten; a und b liegen auf der Lauffläche
static func _deck(cell: Dictionary, a: Vector3, b: Vector3, half: float, wood: bool, rng: RandomNumberGenerator) -> void:
	_boards(cell, a, b, half, wood, rng)
	var side := Vector3(a.z - b.z, 0, b.x - a.x).normalized()
	var posts := maxi(2, roundi(a.distance_to(b) / 1.5) + 1)
	var metal := Color("4d5a50")
	for hand: float in [-1.0, 1.0]:
		var edge := side * hand * (half - 0.06)
		for level in [0.5, 0.98]:
			_strip(cell.Requisite, a + edge + Vector3.UP * level, b + edge + Vector3.UP * level, side * 0.025, side * 0.025, 0.05, metal)
		for i in posts:
			var foot := a.lerp(b, i / (posts - 1.0)) + edge
			var along := (b - a).normalized() * 0.03
			_strip(cell.Requisite, foot - along, foot + along, side * 0.03, side * 0.03, 1.02, metal.darkened(0.15))
		_block(cell.faces, a + edge, b + edge, side * 0.04, side * 0.04, HOP)

## Linie einer Mauer. Wo ein Steg hindurchführt, bleibt sie offen, dann sind es mehrere Stücke.
static func _pieces(flat: Array, decks: Array) -> Array[PackedVector2Array]:
	var line := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		line.append(Vector2(flat[i], -flat[i + 1]))
	var out: Array[PackedVector2Array] = [PackedVector2Array([line[0]])]
	for i in range(1, line.size()):
		var a := line[i - 1]
		var b := line[i]
		var gaps: Array[Vector2] = []  # Anteile der Strecke von a nach b
		for deck: Array in decks:
			var from: Vector2 = deck[0]
			var axis := from.direction_to(deck[1])
			var gap := Vector2(0, 1)
			for limit: Array in [[axis, -1.0, from.distance_to(deck[1]) + 1.0], [axis.orthogonal(), -deck[2] - 0.1, deck[2] + 0.1]]:
				var s: float = (a - from).dot(limit[0])
				var way: float = (b - a).dot(limit[0])
				if absf(way) < 0.001:
					gap = gap if s > limit[1] and s < limit[2] else Vector2(1, 0)
				else:
					gap = Vector2(maxf(gap.x, minf((limit[1] - s) / way, (limit[2] - s) / way)), minf(gap.y, maxf((limit[1] - s) / way, (limit[2] - s) / way)))
			if gap.x < gap.y:
				gaps.append(gap)
		gaps.sort()
		for gap in gaps:
			out[-1].append(a.lerp(b, gap.x))
			out.append(PackedVector2Array([a.lerp(b, gap.y)]))
		out[-1].append(b)
	return out.filter(func(piece: PackedVector2Array): return piece[0].distance_to(piece[-1]) > 0.3 or piece.size() > 2)

## Stützpunkte auf dem Boden, höchstens STEP Meter auseinander. An den Kanälen steht alles auf der Ufermauer.
static func _points(line: PackedVector2Array, half: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in line.size():
		var before := line[maxi(i - 1, 0)]
		var steps := ceili(before.distance_to(line[i]) / STEP) if i > 0 else 1
		for k in range(1, steps + 1):
			var p := Quays.inland(before.lerp(line[i], float(k) / steps), half + 0.02)
			out.append(Terrain.on(p.x, p.y))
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
				_strip(cell.Requisite, a + Vector3.UP * tall * level, b + Vector3.UP * tall * level, sides[i] * 0.6, sides[i + 1] * 0.6, 0.05, color)
			var along := (b - a).normalized() * 0.035
			var across := sides[i].normalized() * 0.035
			for post in [a, b] if i == points.size() - 2 else [a]:
				_strip(cell.Requisite, post - along + down, post + along + down, across, across, tall + 0.06 - down.y, color.darkened(0.15))
			continue
		if kind == "mauer":  # Abdeckung mit kleinem Überstand
			_strip(cell.Stein, a + down, b + down, sides[i], sides[i + 1], tall - down.y, color)
			_strip(cell.Stein, a + Vector3.UP * tall, b + Vector3.UP * tall, sides[i] * 1.35, sides[i + 1] * 1.35, 0.09, Color("a79c8b"))
		else:  # dunkler Kern, damit man nicht hindurchsieht
			_strip(cell.Requisite, a + down, b + down, sides[i] * 0.55, sides[i + 1] * 0.55, tall * 0.86 - down.y, Color("1f2616"))
			_leaves(cell, a, b, sides[i], tall, rng)
			for tip: Array in [[i == 0, a, a - b, sides[i]], [i == points.size() - 2, b, b - a, sides[i + 1]]]:
				if tip[0]:  # Stirnseiten
					var out := (tip[2] as Vector3).normalized()
					for n in ceili(34.0 * tall):
						var flat := n % 2 == 0
						var grow: Vector3 = ((Vector3.ZERO if flat else out * 0.6) + Vector3.UP * 0.7 + tip[3] * rng.randf_range(-1.2, 1.2)).normalized()
						var at: Vector3 = tip[1] + tip[3] * rng.randf_range(-0.9, 0.9) + Vector3.UP * tall * rng.randf()
						TreeMesh.sprig(cell.hecke, at - grow * (0.25 if flat else 0.36) + out * (0.05 if flat else 0.0), grow, out, 0.5, 0.6 if flat else 0.85, rng, 0.12 if flat else 0.6)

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

## Laub auf beiden Seiten und oben: erst flache Karten dicht an dicht, damit kein Kern durchscheint, davor abstehende Zweige.
## Ihre Spitzen enden dort, wo die Hecke geschnitten ist.
static func _leaves(cell: Dictionary, a: Vector3, b: Vector3, side: Vector3, tall: float, rng: RandomNumberGenerator) -> void:
	const SIZE := 0.5  # Kante einer Karte in m, wie in baeume.py
	const TILE := 0.33
	var along := (b - a).normalized()
	var way := 2.0 * tall + 2.0 * side.length()  # einmal die Seite hoch, oben hinüber und wieder hinunter
	var rows := ceili(way / TILE)
	var columns := ceili(a.distance_to(b) / TILE)
	for i in rows * columns:
		var spot := _outline(side, tall, (i % rows + rng.randf()) / rows * way)
		var normal := spot.basis.y
		var grow := (Vector3.UP * (1.0 - normal.y) + along * rng.randf_range(-1.0, 1.0) + spot.basis.x * rng.randf_range(-0.6, 0.6)).slide(normal).normalized()
		var at := a.lerp(b, (floorf(float(i) / rows) + rng.randf()) / columns) + spot.origin - normal * 0.11
		TreeMesh.sprig(cell.hecke, at - grow * SIZE * 0.5, grow, normal, SIZE * 1.1, 0.45, rng, 0.12)
	for i in ceili(a.distance_to(b) * (10.0 + 16.0 * tall)):
		var spot := _outline(side, tall, rng.randf() * way)
		var normal := spot.basis.y
		var at := a.lerp(b, rng.randf()) + spot.origin
		var grow := (normal * 0.55 + Vector3.UP * 0.75 + along * rng.randf_range(-0.7, 0.7) + side.normalized() * rng.randf_range(-0.3, 0.3)).normalized()
		var size := SIZE * rng.randf_range(0.75, 1.1)
		TreeMesh.sprig(cell.hecke, at - grow * size * rng.randf_range(0.82, 1.0), grow, normal, size, lerpf(0.5, 1.0, clampf((at.y - a.y) / tall, 0.0, 1.0)), rng)

## Stelle auf dem Umriss einer Hecke, way Meter weit außen hoch, oben hinüber und hinunter. basis.y zeigt nach außen.
static func _outline(side: Vector3, tall: float, way: float) -> Transform3D:
	var out := side.normalized()
	var wide := 2.0 * side.length()
	if way < tall:
		return Transform3D(Basis(Vector3.UP, out, Vector3.UP.cross(out)), side + Vector3.UP * way)
	if way < tall + wide:
		return Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), side - out * (way - tall) + Vector3.UP * tall)
	return Transform3D(Basis(Vector3.UP, -out, Vector3.UP.cross(-out)), -side + Vector3.UP * (2.0 * tall + wide - way))
