class_name Rails
## Gleise der Bahn aus gleise.json: Schotterbett mit Schwellen, Schienen, Prellböcke und die Brücke der Gögginger Straße.
## Bahnsteige baut platforms.gd, Fahrdraht und Signale catenary.gd. Das Gelände darunter liegt etwas tiefer, siehe gebiet_bauen.gd.

const TOP := 0.17      # Schienenoberkante über den Schwellen
const GAUGE := 0.7525  # von der Gleismitte bis zur Mitte des Schienenkopfs
const NEAR := 240.0    # weiter weg malt der Shader die Schienen nur auf
const SLEEPER := 0.62  # Abstand der Schwellen
const BED := [[-1.75, -0.17], [-1.35, 0.0], [1.35, 0.0], [1.75, -0.17]]          # Querschnitt im Spielgebiet
const DAM := [[-3.6, -1.35], [-1.6, 0.0], [1.6, 0.0], [3.6, -1.35]]              # und im groben Umland
const RUST := Color("6b4c3c")
const CONCRETE := Color("bdb7ab")
const DECK := 1.05     # Dicke der Brücke

static var _data := {}

static func data() -> Dictionary:
	if _data.is_empty():
		_data = (load("res://assets/stadt/gleise.json") as JSON).data
	return _data

## Punkte des Gleises zwischen zwei Knoten [Ost, Nord, Höhe, Winkel der Achse], y ist die Oberkante der Schwellen
static func curve(a: Array, b: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for frame in frames(a, b):
		out.append(frame.origin)
	return out

## Dasselbe mit Richtung: -z zeigt entlang des Gleises, x nach rechts
static func frames(a: Array, b: Array) -> Array[Transform3D]:
	var from := Vector2(a[0], -a[1])
	var to := Vector2(b[0], -b[1])
	var way := to - from
	var ends: Array[Vector2] = []
	for node: Array in [a, b]:
		var axis := Vector2.from_angle(-deg_to_rad(node[3]))
		ends.append(axis if axis.dot(way) > 0.0 else -axis)
	var turn := absf(ends[0].angle_to(way)) + absf(ends[1].angle_to(way))
	var parts := maxi(1, ceili(rad_to_deg(turn) / 1.6))
	var out: Array[Transform3D] = []
	for i in parts + 1:
		var t := float(i) / parts
		var p := bend(from, to, ends[0], ends[1], t)
		var dir := bend_direction(from, to, ends[0], ends[1], t)
		out.append(_frame(Vector3(p.x, lerpf(a[2], b[2], t), p.y), dir))
	return out

static func bend(from: Vector2, to: Vector2, a: Vector2, b: Vector2, t: float) -> Vector2:
	var far := from.distance_to(to)
	var t2 := t * t
	var t3 := t2 * t
	return from * (2.0 * t3 - 3.0 * t2 + 1.0) + a * far * (t3 - 2.0 * t2 + t) + to * (3.0 * t2 - 2.0 * t3) + b * far * (t3 - t2)

static func bend_direction(from: Vector2, to: Vector2, a: Vector2, b: Vector2, t: float) -> Vector2:
	var far := from.distance_to(to)
	return ((from - to) * 6.0 * (t * t - t) + a * far * (3.0 * t * t - 4.0 * t + 1.0) + b * far * (3.0 * t * t - 2.0 * t)).normalized()

static func _frame(at: Vector3, dir: Vector2) -> Transform3D:
	return Transform3D(Basis(Vector3(-dir.y, 0, dir.x), Vector3.UP, Vector3(-dir.x, 0, -dir.y)), at)

## Oberkante eines Bahnsteigs. station: from, to (Achse als Vector2) und heights in gleichen Abständen dazwischen
static func platform_height(station: Dictionary, p: Vector2) -> float:
	var axis: Vector2 = station.to - station.from
	var t: float = clampf((p - station.from).dot(axis) / axis.length_squared(), 0.0, 1.0) * (station.heights.size() - 1)
	var i := mini(int(t), station.heights.size() - 2)
	return lerpf(station.heights[i], station.heights[i + 1], t - i)

# ---------------------------------------------------------------- Aufbau

static func build(city: City) -> void:
	var all := data()
	var beds := {}
	var steels := {}
	var faces := {}  # Kollision des Schotterbetts
	for piece: Array in all.gleise:
		var line := frames(all.knoten[piece[0]], all.knoten[piece[1]])
		for i in line.size():
			line[i].origin.y += piece[3] * 0.004
		var key := Vector2i((Vector2(line[0].origin.x, line[0].origin.z) / City.CELL).floor())
		var inside := City.AREA.grow(-1.0).has_point(Vector2(line[0].origin.x, line[0].origin.z)) and City.AREA.grow(-1.0).has_point(Vector2(line[-1].origin.x, line[-1].origin.z))
		_bed(_tool(beds, key), line, BED if inside else DAM, int(piece[2]) & 1, faces.get_or_add(key, PackedVector3Array()) if inside else PackedVector3Array())
		_steel(_tool(steels, key), line)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/gleis.gdshader")
	for tool: SurfaceTool in beds.values():
		var part := _part(city, tool, mat)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for tool: SurfaceTool in steels.values():
		var part := _part(city, tool, city.materials.Requisite)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = NEAR + City.CELL
	var body := StaticBody3D.new()
	for points: PackedVector3Array in faces.values():
		if not points.is_empty():
			_add_faces(body, points)
	_buffers(city, all.prellboecke, body)
	_wall(city, body, all.mauer, mat)
	_bridge(city, body)
	city.add_child(body)

static func _bed(tool: SurfaceTool, line: Array[Transform3D], shape: Array, concrete: int, faces: PackedVector3Array) -> void:
	var far := PackedFloat32Array([0.0])
	for i in line.size() - 1:
		far.append(far[-1] + line[i].origin.distance_to(line[i + 1].origin))
	var count := maxf(1.0, roundf(far[-1] / SLEEPER))
	for i in line.size() - 1:
		for k in shape.size() - 1:
			var corners := [[i, k], [i + 1, k], [i + 1, k + 1], [i, k], [i + 1, k + 1], [i, k + 1]]
			var across := Vector2(shape[k + 1][0] - shape[k][0], shape[k + 1][1] - shape[k][1]).normalized()
			for c: Array in corners:
				var p: Vector3 = line[c[0]] * Vector3(shape[c[1]][0], shape[c[1]][1], 0.0)
				tool.set_normal(line[c[0]].basis * Vector3(-across.y, across.x, 0.0))
				tool.set_uv(Vector2(far[c[0]] / far[-1] * count, shape[c[1]][0]))
				tool.set_color(Color(concrete, 0, 0))
				tool.add_vertex(p)
				faces.append(p)

## Schienen mit Fuß, Steg und Kopf. UV.x = 1 ist blank gefahren, UV.y die Lage quer zum Gleis, siehe moebel.gdshader
static func _steel(tool: SurfaceTool, line: Array[Transform3D]) -> void:
	const RIM := [Vector2(-0.075, 0.0), Vector2(-0.075, 0.012), Vector2(-0.009, 0.032), Vector2(-0.009, 0.122), Vector2(-0.036, 0.134), Vector2(-0.036, 0.160), Vector2(-0.026, TOP),
			Vector2(0.026, TOP), Vector2(0.036, 0.160), Vector2(0.036, 0.134), Vector2(0.009, 0.122), Vector2(0.009, 0.032), Vector2(0.075, 0.012), Vector2(0.075, 0.0)]
	tool.set_color(Color(1.0, 1.0, 1.0, 12.0 / 255.0))
	for i in line.size() - 1:
		for side: float in [-GAUGE, GAUGE]:
			for k in RIM.size() - 1:
				var way: Vector2 = (RIM[k + 1] - RIM[k]).normalized()
				for c: Array in [[i, k], [i + 1, k], [i + 1, k + 1], [i, k], [i + 1, k + 1], [i, k + 1]]:
					var p: Vector2 = RIM[c[1]]
					tool.set_normal(line[c[0]].basis * Vector3(-way.y, way.x, 0.0))
					tool.set_uv(Vector2(float(is_equal_approx(p.y, TOP)), side + p.x))
					tool.add_vertex(line[c[0]] * Vector3(side + p.x, p.y, 0.0))

## Prellböcke: Balken auf zwei schrägen Stützen, davor die rote Haltscheibe
static func _buffers(city: City, list: Array, body: StaticBody3D) -> void:
	var cells := {}
	for b: Array in list:
		var frame := _frame(Vector3(b[0], b[2], -b[1]), Vector2.from_angle(-deg_to_rad(b[3])))
		var tool := _tool(cells, Vector2i((Vector2(b[0], -b[1]) / City.CELL).floor()))
		var red := Color("b3352b")
		box(tool, frame * Transform3D(Basis(), Vector3(0, 1.06, 0.1)), Vector3(2.3, 0.34, 0.2), Color("d9d5cb"))
		for side: float in [-GAUGE, GAUGE]:
			box(tool, frame * Transform3D(Basis(), Vector3(side, 1.06, 0.26)), Vector3(0.42, 0.42, 0.16), Color("3a3c40"))
			box(tool, frame * Transform3D(Basis(), Vector3(side, 0.53, 0.0)), Vector3(0.16, 1.06, 0.18), RUST)
			box(tool, frame * Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(side, 0.58, -0.62)), Vector3(0.14, 1.55, 0.14), RUST)
		box(tool, frame * Transform3D(Basis(), Vector3(0, 1.62, 0.1)), Vector3(0.10, 0.8, 0.06), Color("55585c"))
		box(tool, frame * Transform3D(Basis(), Vector3(0, 1.86, 0.15)), Vector3(0.96, 0.52, 0.04), Color("f0ede4"))
		box(tool, frame * Transform3D(Basis(), Vector3(0, 1.86, 0.175)), Vector3(0.82, 0.38, 0.02), red)
		_add_box(body, frame * Transform3D(Basis(), Vector3(0, 0.7, -0.2)), Vector3(2.3, 1.4, 1.0))
	for tool: SurfaceTool in cells.values():
		_part(city, tool, city.materials.Requisite).visibility_range_end = 260.0 + City.CELL

## Stützmauer neben Gleis 12, die Gütergleise davor liegen bis zu 2,8 m tiefer. Das Gelände fällt erst hinter ihr ab,
## der Schotter bis zum Gleis deckt den Absatz zu. points: Ost, Nord, Höhe oben und unten, von Nord nach Süd
static func _wall(city: City, body: StaticBody3D, points: Array, ballast: Material) -> void:
	const PAINT := Color("a69f92")
	const DEEP := 1.8       # im groben Umland liegt der Boden davor tiefer
	const BACK := 2.9
	var out: Array[Vector2] = []
	for i in points.size():
		var before: Array = points[maxi(i - 1, 0)]
		var after: Array = points[mini(i + 1, points.size() - 1)]
		var way := Vector2(after[0] - before[0], before[1] - after[1]).normalized()
		out.append(Vector2(way.y, -way.x))
	var at := func(i: int, side: float, high: float) -> Vector3:
		return Vector3(points[i][0] + out[i].x * side, high, -points[i][1] + out[i].y * side)
	var stones := {}
	var tops := {}
	var faces := PackedVector3Array()
	for i in points.size() - 1:
		var a: Array = points[i]
		var b: Array = points[i + 1]
		var key := Vector2i((Vector2(a[0], -a[1]) / City.CELL).floor())
		var stone := _tool(stones, key)
		quad(stone, [at.call(i, 0.0, a[3] - DEEP), at.call(i + 1, 0.0, b[3] - DEEP), at.call(i + 1, 0.0, b[2]), at.call(i, 0.0, a[2])], PAINT, faces)
		var from: Vector3 = at.call(i, 0.12, a[2] + 0.05)
		var to: Vector3 = at.call(i + 1, 0.12, b[2] + 0.05)
		box(stone, _frame((from + to) / 2.0, Vector2(to.x - from.x, to.z - from.z).normalized()), Vector3(0.36, 0.16, from.distance_to(to) + 0.03), PAINT.lightened(0.18))
		var top := _tool(tops, key)
		top.set_normal(Vector3.UP)
		top.set_uv(Vector2(0.5, 2.0))  # neben den Schwellen
		top.set_color(Color.BLACK)
		for p: Vector3 in [at.call(i, 0.2, a[2]), at.call(i, BACK, a[2]), at.call(i + 1, BACK, b[2]), at.call(i, 0.2, a[2]), at.call(i + 1, BACK, b[2]), at.call(i + 1, 0.2, b[2])]:
			top.add_vertex(p)
			faces.append(p)
	for i: int in [0, points.size() - 1]:
		var p: Array = points[i]
		var ends := [BACK, 0.0] if i == 0 else [0.0, BACK]
		quad(_tool(stones, Vector2i((Vector2(p[0], -p[1]) / City.CELL).floor())), [at.call(i, ends[0], p[3] - DEEP), at.call(i, ends[1], p[3] - DEEP), at.call(i, ends[1], p[2]), at.call(i, ends[0], p[2])], PAINT, faces)
	for tool: SurfaceTool in stones.values():
		_part(city, tool, city.materials.Stein)
	for tool: SurfaceTool in tops.values():
		_part(city, tool, ballast).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_faces(body, faces)

## Brücke der Gögginger Straße. Die Fahrbahn zeichnet boden.gdshader wie den Boden daneben.
static func _bridge(city: City, body: StaticBody3D) -> void:
	var bridge := Terrain.bridge
	var cuts: Array = bridge.cuts
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	road.set_normal(Vector3.UP)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var at := func(cut: Array, side: int, down: float) -> Vector3:
		var p := Terrain.bridge_point(cut[0], cut[side])
		return Vector3(p.x, cut[3] - down, p.y)
	for i in cuts.size() - 1:
		var a: Array = cuts[i]
		var b: Array = cuts[i + 1]
		var ground: bool = b[0] <= bridge.ends[0] or a[0] >= bridge.ends[1]  # Widerlager: massiv bis in den Boden
		var deep := 9.0 if ground else DECK
		for p: Vector3 in [at.call(a, 1, 0.0), at.call(a, 2, 0.0), at.call(b, 2, 0.0), at.call(a, 1, 0.0), at.call(b, 2, 0.0), at.call(b, 1, 0.0)]:
			road.add_vertex(p)
			faces.append(p)
		quad(stone, [at.call(a, 1, deep), at.call(b, 1, deep), at.call(b, 1, 0.0), at.call(a, 1, 0.0)], CONCRETE, faces)
		quad(stone, [at.call(b, 2, deep), at.call(a, 2, deep), at.call(a, 2, 0.0), at.call(b, 2, 0.0)], CONCRETE, faces)
		if not ground:
			quad(stone, [at.call(a, 2, deep), at.call(b, 2, deep), at.call(b, 1, deep), at.call(a, 1, deep)], CONCRETE.darkened(0.25), faces)
		if is_equal_approx(a[0], bridge.ends[0]):
			quad(stone, [at.call(a, 1, 9.0), at.call(a, 2, 9.0), at.call(a, 2, 0.5), at.call(a, 1, 0.5)], CONCRETE.darkened(0.08), faces)
		if is_equal_approx(b[0], bridge.ends[1]):
			quad(stone, [at.call(b, 2, 9.0), at.call(b, 1, 9.0), at.call(b, 1, 0.5), at.call(b, 2, 0.5)], CONCRETE.darkened(0.08), faces)
		if a[0] in bridge.piers:
			var from := Terrain.bridge_point(a[0], a[1] + 1.4)
			var to := Terrain.bridge_point(a[0], a[2] - 1.4)
			var middle := (from + to) / 2.0
			var high: float = a[3] - DECK
			var frame := _frame(Vector3(middle.x, high / 2.0, middle.y), (to - from).normalized())
			box(stone, frame, Vector3(0.9, high + 0.4, from.distance_to(to)), CONCRETE.lightened(0.05))
			_add_box(body, frame, Vector3(0.9, high + 0.4, from.distance_to(to)))
		for side in [1, 2]:
			_railing(stone, body, at.call(a, side, 0.0), at.call(b, side, 0.0), Vector2(bridge.dir.y, -bridge.dir.x) * (1.0 if side == 2 else -1.0))
	var mat: ShaderMaterial = Terrain.material.duplicate()
	mat.set_shader_parameter("fest", true)
	_part(city, road, mat)
	_part(city, stone, city.materials.Stein)
	_add_faces(body, faces)

## Geländer mit Pfosten alle zwei Meter, aber nur, wo es daneben hinuntergeht. An den Enden münden Straßen ein.
static func _railing(stone: SurfaceTool, body: StaticBody3D, from: Vector3, to: Vector3, out: Vector2) -> void:
	const PAINT := Color("5d666b")
	var aside := Vector3(out.x, 0, out.y)
	var parts := maxi(1, ceili(from.distance_to(to) / 2.0))
	for k in parts:
		var a := from.lerp(to, float(k) / parts)
		var b := from.lerp(to, float(k + 1) / parts)
		var beside := (a + b) / 2.0 + aside
		if Terrain.height(beside.x, beside.z) > beside.y - 0.5:
			continue
		a -= aside * 0.18
		b -= aside * 0.18
		for foot: Vector3 in [a, b]:
			bar(stone, foot, foot + Vector3.UP * 1.1, 0.03, PAINT)
		for high: float in [0.18, 0.62, 1.1]:
			bar(stone, a + Vector3.UP * high, b + Vector3.UP * high, 0.028 if high < 1.0 else 0.04, PAINT)
		_add_box(body, Transform3D(Basis.looking_at(b - a), (a + b) / 2.0 + Vector3.UP * 0.55), Vector3(0.12, 1.1, a.distance_to(b)))

# ---------------------------------------------------------------- Bausteine

static func _tool(cells: Dictionary, key: Vector2i) -> SurfaceTool:
	if not cells.has(key):
		cells[key] = SurfaceTool.new()
		cells[key].begin(Mesh.PRIMITIVE_TRIANGLES)
	return cells[key]

static func _part(city: City, tool: SurfaceTool, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	part.material_override = mat
	city.add_child(part)
	return part

static func _add_faces(body: StaticBody3D, points: PackedVector3Array) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = ConcavePolygonShape3D.new()
	shape.shape.set_faces(points)
	body.add_child(shape)

static func _add_box(body: StaticBody3D, at: Transform3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.transform = at
	body.add_child(shape)

## Ebenes Viereck, von vorn gegen den Uhrzeiger
static func quad(tool: SurfaceTool, p: Array, color: Color, faces: Variant = null) -> void:
	tool.set_color(color)
	tool.set_normal((p[1] - p[0]).cross(p[2] - p[0]).normalized())
	for i in [0, 2, 1, 0, 3, 2]:  # Godot zeigt Dreiecke, die im Uhrzeigersinn laufen
		tool.add_vertex(p[i])
		if faces is PackedVector3Array:
			faces.append(p[i])

static func box(tool: SurfaceTool, at: Transform3D, size: Vector3, color: Color) -> void:
	var h := size / 2.0
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3] * side
			var c := n * h
			quad(tool, [at * (c - u - v), at * (c + u - v), at * (c + u + v), at * (c - u + v)], color)

## Vierkantstab ohne Enden
static func bar(tool: SurfaceTool, a: Vector3, b: Vector3, half: float, color: Color) -> void:
	var way := a.direction_to(b)
	var u := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized() * half
	var v := way.cross(u)
	for side: Array in [[u, v], [v, -u], [-u, -v], [-v, u]]:
		var n: Vector3 = side[0]
		var w: Vector3 = side[1]
		quad(tool, [a + n - w, a + n + w, b + n + w, b + n - w], color)
