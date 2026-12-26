class_name Platforms
## Bahnsteige des Hauptbahnhofs aus gleise.json: Belag, Kanten zum Gleis, weiße Linie und Rillenplatten, Rampen an den Enden.

const PAVING := Color("a9a49a")
const EDGE := Color("cfcabf")
const LINE := Color("f1eee6")
const GROOVES := Color("dedacd")
const WALL := Color("a39d91")
const MIDDLE := Vector2(-853.24, 373.70)  # Mitte des Bahnhofs (x, z), wie MITTE in bahnhof.py
const SPAN := 5.0  # alle so viele Meter ist die Breite des Bahnsteigs bekannt
const STRIPES := [[0.0, 0.34, EDGE, 0.004], [0.92, 1.06, LINE, 0.004], [1.16, 1.46, GROOVES, 0.004]]  # von der Kante nach innen: von, bis, Farbe, Höhe

static var list: Array[Dictionary] = []

static func load_data() -> void:
	if not list.is_empty():
		return
	for p: Dictionary in Rails.data().bahnsteige:
		var ring := PackedVector2Array()
		var box := Rect2(p.umriss[0][0], -p.umriss[0][1], 0, 0)
		for q: Array in p.umriss:
			ring.append(Vector2(q[0], -q[1]))
			box = box.expand(ring[-1])
		var edges: Array[PackedVector2Array] = []
		for flat: Array in p.kanten:
			var edge := PackedVector2Array()
			for q: Array in flat:
				edge.append(Vector2(q[0], -q[1]))
			edges.append(edge)
		list.append({name = p.name, ring = ring, edges = edges, from = Vector2(p.achse[0], -p.achse[1]), to = Vector2(p.achse[2], -p.achse[3]), heights = p.hoehen, rise = p.stufe, box = box,
			tracks = Array(p.name.split("/")).map(func(t: String) -> int: return int(t))})
		list[-1].spans = _spans(list[-1])

## Von wo bis wo der Bahnsteig quer zu seiner Achse reicht, alle SPAN Meter
static func _spans(station: Dictionary) -> PackedVector2Array:
	var axis: Vector2 = (station.to - station.from).normalized()
	var side := Vector2(-axis.y, axis.x)
	var out := PackedVector2Array()
	for i in int(station.from.distance_to(station.to) / SPAN) + 1:
		var foot: Vector2 = station.from + axis * i * SPAN
		var span := Vector2(INF, -INF)
		for k in station.ring.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(station.ring[k], station.ring[(k + 1) % station.ring.size()], foot - side * 40.0, foot + side * 40.0)
			if hit != null:
				var off: float = (hit - foot).dot(side)
				span = Vector2(minf(span.x, off), maxf(span.y, off))
		out.append(span)
	return out

## Wie weit liegt diese Stelle vom Anfang der Achse?
static func along(station: Dictionary, p: Vector2) -> float:
	return (p - station.from).dot((station.to - station.from).normalized())

## Stelle auf dem Bahnsteig: Meter entlang der Achse, dann 0 bis 1 von Kante zu Kante, beide um edge eingerückt
static func spot(station: Dictionary, there: float, across: float, edge := 0.0) -> Vector2:
	var axis: Vector2 = (station.to - station.from).normalized()
	var span: Vector2 = station.spans[clampi(roundi(there / SPAN), 1, station.spans.size() - 2)]
	var low := minf(span.x + edge, (span.x + span.y) / 2.0)
	var high := maxf(span.y - edge, (span.x + span.y) / 2.0)
	return station.from + axis * there + Vector2(-axis.y, axis.x) * lerpf(low, high, across)

## Stelle in diesem Abstand von der Kante am Gleis track
static func beside(station: Dictionary, there: float, track: int, edge: float) -> Vector2:
	var middle := spot(station, there, 0.5)
	for r in Railway.routes:
		if r.track == track:
			var to := Crowd.flat(r.at(r.halt)) - spot(station, along(station, Crowd.flat(r.at(r.halt))), 0.5)
			var axis: Vector2 = (station.to - station.from).normalized()
			return spot(station, there, 0.0 if to.dot(Vector2(-axis.y, axis.x)) < 0.0 else 1.0, edge)
	return middle

## Der Bahnsteig unter dieser Stelle (x, z), leer, wenn dort keiner ist
static func under(p: Vector2) -> Dictionary:
	for station in list:
		if station.box.has_point(p) and Geometry2D.is_point_in_polygon(p, station.ring):
			return station
	return {}

static func at(station: Dictionary, p: Vector2, above := 0.0) -> Vector3:
	return Vector3(p.x, Rails.platform_height(station, p) + above, p.y)

static func build(city: City) -> void:
	load_data()
	var body := StaticBody3D.new()
	for station in list:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var faces := PackedVector3Array()
		_surface(tool, station, faces)
		_walls(tool, station, faces)
		for edge: PackedVector2Array in station.edges:
			_stripes(tool, station, edge)
		_ramps(tool, station, faces)
		var part := Rails._part(city, tool, city.materials.Stein)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Rails._add_faces(body, faces)
		_decks(station)
	city.add_child(body)

## Belag in Streifen quer zum Bahnsteig, denn er folgt der Neigung der Gleise
static func _surface(tool: SurfaceTool, station: Dictionary, faces: PackedVector3Array) -> void:
	var axis: Vector2 = station.to - station.from
	var side := Vector2(-axis.y, axis.x).normalized() * 40.0
	var count: int = station.heights.size() - 1
	tool.set_color(PAVING)
	for i in count:
		var a: Vector2 = station.from + axis * i / count
		var b: Vector2 = station.from + axis * (i + 1) / count
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(station.ring, PackedVector2Array([a - side, b - side, b + side, a + side])):
			var index := Geometry2D.triangulate_polygon(piece)
			for k in range(0, index.size(), 3):
				var tri := [piece[index[k]], piece[index[k + 1]], piece[index[k + 2]]]
				if (tri[1] - tri[0]).cross(tri[2] - tri[0]) < 0.0:  # von oben im Uhrzeigersinn
					tri = [tri[0], tri[2], tri[1]]
				for p: Vector2 in tri:
					tool.set_normal(Vector3.UP)
					tool.add_vertex(at(station, p))
					faces.append(at(station, p))

static func _walls(tool: SurfaceTool, station: Dictionary, faces: PackedVector3Array) -> void:
	var ring: PackedVector2Array = station.ring
	var turn := 1.0 if Geometry2D.is_polygon_clockwise(ring) else -1.0
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		if turn < 0.0:
			var swap := a
			a = b
			b = swap
		var parts := maxi(1, ceili(a.distance_to(b) / 10.0))
		for k in parts:
			var p := a.lerp(b, float(k) / parts)
			var q := a.lerp(b, float(k + 1) / parts)
			Rails.quad(tool, [at(station, p, -1.4), at(station, q, -1.4), at(station, q), at(station, p)], WALL, faces)

## Kantenstein, weiße Linie und Rillenplatten entlang der Kante. Der Bahnsteig liegt links der Punkte (von oben gesehen, Nord oben).
static func _stripes(tool: SurfaceTool, station: Dictionary, edge: PackedVector2Array) -> void:
	var inward := PackedVector2Array()
	for i in edge.size():
		var way := (edge[mini(i + 1, edge.size() - 1)] - edge[maxi(i - 1, 0)]).normalized()
		inward.append(Vector2(way.y, -way.x))
	for stripe: Array in STRIPES:
		tool.set_color(stripe[2])
		for i in edge.size() - 1:
			var a: Vector2 = edge[i] + inward[i] * stripe[0]
			var b: Vector2 = edge[i + 1] + inward[i + 1] * stripe[0]
			var c: Vector2 = edge[i + 1] + inward[i + 1] * stripe[1]
			var d: Vector2 = edge[i] + inward[i] * stripe[1]
			if not Geometry2D.is_point_in_polygon((c + d) / 2.0, station.ring):
				continue
			for p: Vector2 in [a, d, c, a, c, b]:
				tool.set_normal(Vector3.UP)
				tool.add_vertex(at(station, p, stripe[3]))

## An den Enden der Bahnsteige geht es schräg hinunter, so kommt man vom Gleis wieder hinauf
static func _ramps(tool: SurfaceTool, station: Dictionary, faces: PackedVector3Array) -> void:
	var ring: PackedVector2Array = station.ring
	var axis: Vector2 = (station.to - station.from).normalized()
	var turn := 1.0 if Geometry2D.is_polygon_clockwise(ring) else -1.0
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var out := Vector2(-(b - a).y, (b - a).x).normalized() * turn
		var wide := a.distance_to(b)
		if wide < 1.6 or wide > 13.0 or absf(out.dot(axis)) < 0.96:
			continue
		var along: float = (a - station.from).dot(axis)
		var total: float = station.from.distance_to(station.to)
		if minf(along, total - along) > 75.0:
			continue  # Rückseite eines Stumpfgleises
		var middle := (a + b) / 2.0
		var long: float = station.rise * 6.0 + 1.0
		var top := at(station, middle).y
		var foot := Terrain.height(middle.x + out.x * long, middle.y + out.y * long)
		var inset := (b - a).normalized() * 0.25
		var p := [Vector3(a.x + inset.x, top, a.y + inset.y), Vector3(b.x - inset.x, top, b.y - inset.y)]
		var down := Vector3(out.x * long, foot - top - 0.05, out.y * long)
		var q := [p[0] + down, p[1] + down]
		if turn < 0.0:
			p.reverse()
			q.reverse()
		Rails.quad(tool, [q[0], q[1], p[1], p[0]], PAVING, faces)
		Rails.quad(tool, [q[1], q[1] + Vector3.DOWN * 0.5, p[1] + Vector3.DOWN * 1.4, p[1]], WALL, faces)
		Rails.quad(tool, [q[0] + Vector3.DOWN * 0.5, q[0], p[0], p[0] + Vector3.DOWN * 1.4], WALL, faces)

## Passanten gehen auf dem Belag, nicht auf dem Gelände darunter
static func _decks(station: Dictionary) -> void:
	var axis: Vector2 = station.to - station.from
	var side := Vector2(-axis.y, axis.x).normalized()
	var count: int = station.heights.size() - 1
	for i in count:
		var a: Vector2 = station.from + axis * i / count
		var b: Vector2 = station.from + axis * (i + 1) / count
		var low := INF
		var high := -INF
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(station.ring, PackedVector2Array([a - side * 40.0, b - side * 40.0, b + side * 40.0, a + side * 40.0])):
			for p in piece:
				low = minf(low, (p - a).dot(side))
				high = maxf(high, (p - a).dot(side))
		if high > low:
			var shift := side * (low + high) / 2.0
			Terrain.add_deck(at(station, a + shift), at(station, b + shift), maxf(0.1, (high - low) / 2.0 - 0.5))
