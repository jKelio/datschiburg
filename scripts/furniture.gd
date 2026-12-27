class_name Furniture
extends RefCounted
## Straßenmöbel: stellt auf, was strassenraum.json an Bänken, Papierkörben, Fahrrädern, Pollern und Ähnlichem nennt, dazu die
## Ampelmasten aus ampeln.json, und mauert die Sitzränder um die Bauminseln am Königsplatz. Die Modelle kommen aus moebel.py,
## die Standorte aus moebel.gd und ampeln.gd.

const SIZES := {  # Breite, Höhe und Tiefe der Modelle über dem Boden
	Bank = Vector3(2.2, 0.88, 0.60), Bank_gruen = Vector3(2.2, 0.88, 0.60), Bank_braun = Vector3(2.2, 0.88, 0.60), Bank_orange = Vector3(2.2, 0.88, 0.60),
	Parkbank = Vector3(2.0, 0.87, 0.54), Hocker = Vector3(1.9, 0.45, 0.44),
	Drahtbank = Vector3(1.8, 0.85, 0.69), Drahtbank_weiss = Vector3(1.8, 0.85, 0.69), Drahthocker = Vector3(1.8, 0.46, 0.40),
	Steinbank = Vector3(1.6, 0.45, 0.48), Steinsitz = Vector3(0.58, 0.86, 0.48), Steinblock = Vector3(0.54, 0.48, 0.54),
	Papierkorb = Vector3(0.43, 0.91, 0.43), Poller = Vector3(0.16, 0.94, 0.16),
	Buegel = Vector3(0.05, 0.84, 1.04), Klemme = Vector3(0.11, 0.37, 1.46),
	Rad_rot = Vector3(0.62, 1.03, 1.79), Rad_blau = Vector3(0.62, 1.03, 1.79), Rad_schwarz = Vector3(0.62, 1.06, 1.79), Rad_mint = Vector3(0.62, 1.06, 1.79),
	Briefkasten = Vector3(0.40, 1.38, 0.33), Schaltkasten = Vector3(1.16, 1.23, 0.38), Wartehaus = Vector3(4.16, 2.57, 1.58), Litfasssaeule = Vector3(1.52, 3.60, 1.52),
	Ampelmast = Vector3(0.38, 3.45, 0.76), Ampelausleger = Vector3(7.96, 6.36, 0.76), Ampelausleger_lang = Vector3(14.76, 6.36, 0.76),
	Fussgaengerampel = Vector3(0.28, 2.88, 0.68),
}
const ROUND := {Litfasssaeule = 0.66, Papierkorb = 0.215, Poller = 0.08, Ampelmast = 0.08, Ampelausleger = 0.11, Ampelausleger_lang = 0.14, Fussgaengerampel = 0.07}  # Radius, wo ein Zylinder reicht
const SHY := 16         # eigene Kollisionsebene für Passanten: Sie prüfen den Weg in Brusthöhe und würden über Bänke laufen
const CHEST := 1.4      # so hoch reicht dort die unsichtbare Wand
const CELL := 50.0      # so große Felder werden gemeinsam gezeichnet
const RANGE := 110.0    # weiter weg sieht man die Möbel nicht mehr
const HIGH := 190.0     # die Ampeln schon
const SLIM := 65.0      # Fahrräder und Bügel sind so dünn, dass sie schon früher nur noch flimmern
const EDGE := 0.42      # Breite der Sitzränder
const STONE := Color("b5b0a402")  # Beton, siehe moebel.gdshader

static func build(city: City, street: Dictionary) -> void:
	var props: Node = (load("res://assets/requisiten/moebel.glb") as PackedScene).instantiate()
	var body := StaticBody3D.new()  # daran stößt jeder
	var shy := StaticBody3D.new()   # und daran nur Passanten
	shy.collision_layer = SHY
	shy.collision_mask = 0
	var cells := {}  # [Modell, Feld] -> Standorte
	for spot: Array in street.moebel + Signals.masts():
		var turn := Basis(Vector3.UP, deg_to_rad(spot[3]))
		var at := Terrain.on(spot[1], -spot[2])
		var place := Transform3D(turn * Basis.from_scale(Vector3(spot[4], 1.0, 1.0)), at)
		cells.get_or_add([spot[0], (Vector2(at.x, at.z) / CELL).floor()], []).append(place)
		if spot[0] not in ["Buegel", "Klemme"]:  # daran stehen meist Räder, und leere sind schmal genug
			_fence(spot[0], body, shy, Transform3D(turn, at), spot[4])
	for key: Array in cells:
		_draw(city, key[0], cells[key], props.get_node(key[0] as String).mesh)
	for wall: Array in street.sitzmauern:
		_edge(city, wall[0], wall[1], shy)
	for part: Node3D in city.find_children("*_scheu", "MeshInstance3D", true, false):  # dieselben Wände um Sitze, die zu einem Wahrzeichen gehören
		part.hide()
		part.get_child(0).collision_layer = SHY
		part.get_child(0).collision_mask = 0
	city.add_child(body)
	city.add_child(shy)
	props.free()

static func _draw(city: City, id: String, list: Array, mesh: Mesh) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = city.dress(mesh)
	multi.instance_count = list.size()
	var middle := Vector3.ZERO
	for place: Transform3D in list:
		middle += place.origin / list.size()
	for i in list.size():
		multi.set_instance_transform(i, Transform3D(list[i].basis, list[i].origin - middle))
	var part := MultiMeshInstance3D.new()
	part.multimesh = multi
	part.position = middle
	part.visibility_range_end = (SLIM if id.begins_with("Rad") or id in ["Buegel", "Klemme"] else HIGH if SignalLamps.HEADS.has(id) else RANGE) + CELL * 0.5
	city.add_child(part)

static func _fence(id: String, body: StaticBody3D, shy: StaticBody3D, place: Transform3D, stretch: float) -> void:
	var size: Vector3 = SIZES[id] * Vector3(stretch, 1.0, 1.0)
	if id == "Wartehaus":  # innen kann man stehen
		for wall: Array in [[Vector3(0, 1.2, 0.645), Vector3(3.9, 2.4, 0.08)], [Vector3(1.92, 1.2, 0.08), Vector3(0.14, 2.4, 1.0)], [Vector3(-1.92, 1.2, 0.08), Vector3(0.08, 2.4, 1.0)],
				[Vector3(0, 2.49, 0), Vector3(size.x, 0.12, size.z)], [Vector3(-0.45, 0.22, 0.31), Vector3(2.0, 0.45, 0.38)]]:
			_box(body, place * Transform3D(Basis.IDENTITY, wall[0]), wall[1])
		return
	if ROUND.has(id):
		var shape := CollisionShape3D.new()
		shape.shape = CylinderShape3D.new()
		shape.shape.radius = ROUND[id]
		shape.shape.height = size.y
		shape.position = place.origin + Vector3.UP * size.y * 0.5
		body.add_child(shape)
		return
	_box(body, place * Transform3D(Basis.IDENTITY, Vector3.UP * size.y * 0.5), size)
	if size.y < 1.0:
		_box(shy, place * Transform3D(Basis.IDENTITY, Vector3.UP * CHEST * 0.5), Vector3(size.x, CHEST, size.z))

static func _box(body: StaticBody3D, place: Transform3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.transform = place
	body.add_child(shape)

## Gemauerter Sitzrand um eine Bauminsel, innen bis knapp unter die Kante mit Erde gefüllt und bepflanzt
static func _edge(city: City, tall: float, flat: Array, shy: StaticBody3D) -> void:
	var ring := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		ring.append(Vector2(flat[i], -flat[i + 1]))
	if Geometry2D.is_polygon_clockwise(ring):
		ring.reverse()
	var level := -INF
	for p in ring:
		level = maxf(level, Terrain.height(p.x, p.y))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner: Array = Geometry2D.offset_polygon(ring, -EDGE)
	var top := level + tall
	_skirt(tool, ring, top, level - 0.5, 1.0)
	if inner.size() == 1:
		_cap(tool, Geometry2D.clip_polygons(ring, PackedVector2Array()), top, STONE.lightened(0.08), inner[0])
		_skirt(tool, inner[0], top, level - 0.5, -1.0)
		_cap(tool, inner, top - 0.12, Color("5c4a3a0b"))
		_plant(city, inner[0], top - 0.12)
	else:
		_cap(tool, [ring], top, STONE.lightened(0.08))
	tool.index()
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	part.material_override = city.materials.Requisite
	city.add_child(part)
	city.solid(part)
	for piece: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(ring):  # damit Passanten außen herum gehen
		var points := PackedVector3Array()
		for p in piece:
			points.append(Vector3(p.x, level - 0.3, p.y))
			points.append(Vector3(p.x, level + CHEST, p.y))
		var shape := CollisionShape3D.new()
		shape.shape = ConvexPolygonShape3D.new()
		shape.shape.points = points
		shy.add_child(shape)

## Niedrige Sträucher auf einem Beet, zur Mitte hin höher
static func _plant(city: City, ring: PackedVector2Array, level: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	for i in ceili(box.get_area() * 26.0):
		var p := box.position + box.size * Vector2(rng.randf(), rng.randf())
		if not Geometry2D.is_point_in_polygon(p, ring):
			continue
		var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1))
		var inside := minf((p - box.get_center()).length() / box.size.x * 2.0, 1.0)
		TreeMesh.sprig(tool, Vector3(p.x, level + rng.randf_range(-0.12, 0.16) * (1.3 - inside), p.y), (Vector3.UP + lean * 0.75).normalized(), (Vector3.UP + lean).normalized(), rng.randf_range(0.34, 0.5), 0.85, rng)
	tool.index()
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	part.material_override = city.materials.hecke
	part.visibility_range_end = 200.0
	city.add_child(part)

## Senkrechte Fläche entlang eines Rings, side = 1 schaut nach außen, -1 nach innen
static func _skirt(tool: SurfaceTool, ring: PackedVector2Array, top: float, foot: float, side: float) -> void:
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var out := Vector3(b.y - a.y, 0.0, a.x - b.x).normalized() * side
		var quad := [Vector3(a.x, top, a.y), Vector3(b.x, top, b.y), Vector3(b.x, foot, b.y), Vector3(a.x, foot, a.y)]
		_face(tool, quad, out, STONE)

static func _face(tool: SurfaceTool, points: Array, out: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.set_normal(out)
	for i in range(1, points.size() - 1):
		var tri := [points[0], points[i], points[i + 1]]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(out) > 0.0:  # vorne ist, wo die Ecken im Uhrzeigersinn laufen
			tri.reverse()
		for p: Vector3 in tri:
			tool.add_vertex(p)

## Waagerechte Fläche, hole bleibt ausgespart
static func _cap(tool: SurfaceTool, rings: Array, height: float, color: Color, hole := PackedVector2Array()) -> void:
	for ring: PackedVector2Array in rings:
		if hole.is_empty():
			var corners := Geometry2D.triangulate_polygon(ring)
			for i in range(0, corners.size(), 3):
				_face(tool, range(3).map(func(k): return Vector3(ring[corners[i + k]].x, height, ring[corners[i + k]].y)), Vector3.UP, color)
			continue
		for i in ring.size():  # Streifen zwischen beiden Rändern
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var c := _nearest(hole, b)
			var d := _nearest(hole, a)
			_face(tool, [Vector3(a.x, height, a.y), Vector3(b.x, height, b.y), Vector3(c.x, height, c.y), Vector3(d.x, height, d.y)], Vector3.UP, color)

static func _nearest(ring: PackedVector2Array, to: Vector2) -> Vector2:
	var best := ring[0]
	for i in ring.size():
		var p := Geometry2D.get_closest_point_to_segment(to, ring[i], ring[(i + 1) % ring.size()])
		if p.distance_squared_to(to) < best.distance_squared_to(to):
			best = p
	return best
