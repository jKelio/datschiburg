class_name Terrain
## Echtes Gelände aus dem amtlichen Höhenmodell (DGM1): Höhe an jeder Stelle, Bodennetz und Kollision.
## Höhe 0 ist der Rathausplatz. Die beiden Raster schreibt werkzeuge/gebiet_bauen.gd.

const SEA := 486.5  # so viele Meter über Normalhöhennull liegt Höhe 0
const FAR := Rect2(-2500, -1900, 3900, 3900)  # grobes Gelände rund um das Spielgebiet
const FAR_STEP := 10.0
const CHUNK := 100   # Kantenlänge eines Bodenstücks in Metern
const SKIRT := 1.5   # Schürze am Rand der Stücke, verdeckt Ritzen zwischen verschieden feinen Nachbarn

static var _near := PackedFloat32Array()
static var _bed := PackedFloat32Array()  # dasselbe mit dem Bett der Bäche und Kanäle, an dem _near das Land fortsetzt
static var _far := PackedFloat32Array()
static var _width := 0  # Rasterpunkte je Zeile
static var _far_width := 0
static var _decks := {}  # Feld von 16 m -> Stege: [Anfang, Ende, halbe Breite]
static var bridge := {}  # Brücke über die Bahn aus gleise.json: from, dir, cuts = [Meter ab from, rechter Rand, linker Rand, Höhe]
static var _bridge_box := Rect2()
static var material: ShaderMaterial
static var body: StaticBody3D  # der Boden für die Physik, samt der unsichtbaren Grenze am Kartenrand

static func load_data() -> void:
	if not _near.is_empty():
		return
	var near: Image = load("res://assets/stadt/gelaende.res")
	var far: Image = load("res://assets/stadt/gelaende_fern.res")
	_near = near.get_data().to_float32_array()
	_far = far.get_data().to_float32_array()
	_width = near.get_width()
	_far_width = far.get_width()
	var grids := Quays.load_data(_near, _width)
	_near = grids[0]
	_bed = grids[1]
	_load_bridge()

static func _load_bridge() -> void:
	var data: Dictionary = Rails.data().bruecke[0]
	bridge = {from = Vector2(data.anfang[0], -data.anfang[1]), dir = Vector2(data.richtung[0], -data.richtung[1]), cuts = data.schnitte, piers = data.pfeiler, ends = data.widerlager, below = data.darunter}
	_bridge_box = Rect2(bridge.from, Vector2.ZERO)
	for cut: Array in bridge.cuts:
		_bridge_box = _bridge_box.expand(bridge_point(cut[0], cut[1])).expand(bridge_point(cut[0], cut[2]))

## Stelle auf der Brücke: Meter entlang der Achse, Meter nach links
static func bridge_point(along: float, left: float) -> Vector2:
	return bridge.from + bridge.dir * along + Vector2(bridge.dir.y, -bridge.dir.x) * left

## Umkehrung davon
static func _on_axis(p: Vector2) -> Vector2:
	var q: Vector2 = p - bridge.from
	return Vector2(q.dot(bridge.dir), q.dot(Vector2(bridge.dir.y, -bridge.dir.x)))

## Querschnitt an dieser Stelle: rechter Rand, linker Rand, Höhe. Davor und dahinter gilt der erste oder letzte.
static func _cut_at(along: float) -> Vector3:
	var cuts: Array = bridge.cuts
	var i := 0
	while i < cuts.size() - 2 and cuts[i + 1][0] < along:
		i += 1
	var t := clampf((along - cuts[i][0]) / (cuts[i + 1][0] - cuts[i][0]), 0.0, 1.0)
	return Vector3(cuts[i][1], cuts[i][2], cuts[i][3]).lerp(Vector3(cuts[i + 1][1], cuts[i + 1][2], cuts[i + 1][3]), t)

## Höhe der Fahrbahn über der Bahn, sonst -INF
static func _bridge_height(p: Vector2) -> float:
	var at := _on_axis(p)
	if at.x < bridge.cuts[0][0] or at.x > bridge.cuts[-1][0]:
		return -INF
	var cut := _cut_at(at.x)
	return cut.z if at.y >= cut.x and at.y <= cut.y else -INF

static func bridge_box() -> Rect2:
	if bridge.is_empty():
		_load_bridge()
	return _bridge_box

static func on_bridge(p: Vector2) -> bool:
	if bridge.is_empty():
		_load_bridge()
	return _bridge_box.has_point(p) and _bridge_height(p) > -INF

## Wo die Straße hinter den Widerlagern weitergeht: Meter bis zur Fahrbahn der Brücke, auf ihr unter null, und ihre Höhe dort.
## Zwischen den Widerlagern liegt unten die Bahn, dort ist der Abstand INF.
static func bridge_ramp(p: Vector2) -> Vector2:
	if bridge.is_empty():
		_load_bridge()
	var at := _on_axis(p)
	if at.x > bridge.ends[0] - 2.0 and at.x < bridge.ends[1] + 2.0:
		return Vector2(INF, 0.0)
	var along := clampf(at.x, bridge.cuts[0][0], bridge.cuts[-1][0])
	var cut := _cut_at(along)
	var aside := maxf(cut.x - at.y, at.y - cut.y)
	return Vector2(aside if along == at.x else Vector2(at.x - along, maxf(aside, 0.0)).length(), cut.z)

## Höhe des Bodens an der Stelle (x, z), auf der Brücke über die Bahn die Höhe der Fahrbahn
static func height(x: float, z: float) -> float:
	if _near.is_empty():
		load_data()
	var u := x - City.AREA.position.x
	var v := z - City.AREA.position.y
	if u >= 0.0 and v >= 0.0 and u <= City.AREA.size.x and v <= City.AREA.size.y:
		var ground := _between(_bed if Quays.shore[int(v) * _width + int(u)] and Quays.water(u, v) > 0.0 else _near, _width, u, v)
		if _bridge_box.has_point(Vector2(x, z)):
			return maxf(ground, _bridge_height(Vector2(x, z)))
		return ground
	return _between(_far, _far_width, (x - FAR.position.x) / FAR_STEP, (z - FAR.position.y) / FAR_STEP)

## Punkt auf dem Boden
static func on(x: float, z: float, above := 0.0) -> Vector3:
	return Vector3(x, height(x, z) + above, z)

## Hier steht ein Fußgänger: auf dem Boden oder auf einem Steg darüber
static func walk(x: float, z: float) -> Vector3:
	var p := on(x, z)
	for deck: Array in _decks.get(Vector2i(floori(x / 16.0), floori(z / 16.0)), []):
		var axis: Vector3 = (deck[1] - deck[0]) * Vector3(1, 0, 1)
		var away: Vector3 = (p - deck[0]) * Vector3(1, 0, 1)
		var t := away.dot(axis) / axis.length_squared()
		if t >= 0.0 and t <= 1.0 and (away - axis * t).length() < deck[2] + 0.5:
			p.y = maxf(p.y, lerpf(deck[0].y, deck[1].y, t))
	return p

static func add_deck(a: Vector3, b: Vector3, half: float) -> void:
	var box := Rect2(a.x, a.z, 0, 0).expand(Vector2(b.x, b.z)).grow(half + 0.5)
	for x in range(floori(box.position.x / 16.0), floori(box.end.x / 16.0) + 1):
		for z in range(floori(box.position.y / 16.0), floori(box.end.y / 16.0) + 1):
			_decks.get_or_add(Vector2i(x, z), []).append([a, b, half])

static func _between(grid: PackedFloat32Array, width: int, u: float, v: float) -> float:
	var i := clampi(int(u), 0, width - 2)
	var j := clampi(int(v), 0, width - 2)
	var a := clampf(u - i, 0.0, 1.0)
	var b := clampf(v - j, 0.0, 1.0)
	var at := j * width + i
	return lerpf(lerpf(grid[at], grid[at + 1], a), lerpf(grid[at + width], grid[at + width + 1], a), b)

## Boden zeichnen und begehbar machen
static func build(city: City) -> void:
	load_data()
	var mat := ShaderMaterial.new()
	material = mat
	mat.shader = load("res://shaders/boden.gdshader")
	mat.set_shader_parameter("karte", load("res://assets/stadt/boden_sdf.png"))
	mat.set_shader_parameter("belag", load("res://assets/stadt/boden_belag.png"))
	mat.set_shader_parameter("hoehen", ImageTexture.create_from_image(Image.create_from_data(_width, _width, false, Image.FORMAT_RF, _near.to_byte_array())))
	mat.set_shader_parameter("ufer", Quays.texture())
	mat.set_shader_parameter("hoehen_fern", ImageTexture.create_from_image(load("res://assets/stadt/gelaende_fern.res")))
	var corners := [bridge_point(bridge.ends[0], -20.0), bridge_point(bridge.ends[1], -20.0), bridge_point(bridge.ends[1], 20.0), bridge_point(bridge.ends[0], 20.0)]
	mat.set_shader_parameter("bruecke", range(4).map(func(i: int): return Vector4(corners[i].x, -corners[i].y, corners[(i + 1) % 4].x - corners[i].x, corners[i].y - corners[(i + 1) % 4].y)))
	var road := bridge_point(bridge.below[0], -16.0)
	var way := (bridge_point(bridge.below[1], 17.0) - road).normalized()
	mat.set_shader_parameter("darunter", Vector4(road.x, -road.y, way.x, -way.y))
	mat.set_shader_parameter("darunter_halb", bridge.below[2])
	mat.set_shader_parameter("schotter_fern", _far_ballast())
	var mesh := _chunk_mesh()
	var area := City.AREA
	for x in range(int(area.position.x), int(area.end.x), CHUNK):
		for z in range(int(area.position.y), int(area.end.y), CHUNK):
			var low := INF
			var high := -INF
			for i in range(0, CHUNK + 1, 4):
				for j in range(0, CHUNK + 1, 4):
					var h := height(x + i, z + j)
					low = minf(low, h)
					high = maxf(high, h)
			_ground(city, mesh, mat, Vector3(x, 0, z), AABB(Vector3(0, low - 5.0, 0), Vector3(CHUNK, high - low + 8.0, CHUNK)))
	# Rundherum reicht ein Punkt alle zehn Meter
	for side: Rect2 in [Rect2(FAR.position.x, FAR.position.y, area.position.x - FAR.position.x, FAR.size.y), Rect2(area.end.x, FAR.position.y, FAR.end.x - area.end.x, FAR.size.y),
			Rect2(area.position.x, FAR.position.y, area.size.x, area.position.y - FAR.position.y), Rect2(area.position.x, area.end.y, area.size.x, FAR.end.y - area.end.y)]:
		var plane := PlaneMesh.new()
		plane.size = side.size
		plane.subdivide_width = int(side.size.x / FAR_STEP) - 1
		plane.subdivide_depth = int(side.size.y / FAR_STEP) - 1
		var c := side.get_center()
		_ground(city, plane, mat, Vector3(c.x, 0, c.y), AABB(Vector3(-side.size.x / 2, -60, -side.size.y / 2), Vector3(side.size.x, 120, side.size.y)))
	var water := MeshInstance3D.new()
	water.mesh = Quays.surface
	water.material_override = ShaderMaterial.new()
	water.material_override.shader = load("res://shaders/wasser.gdshader")
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(water)
	body = StaticBody3D.new()
	var ground := CollisionShape3D.new()
	var shape := HeightMapShape3D.new()  # quadratisch, sonst macht Jolt ein Netz aus Millionen Dreiecken daraus
	shape.map_width = _width
	shape.map_depth = _width
	shape.map_data = _bed
	ground.shape = shape
	var middle := area.get_center()
	ground.position = Vector3(middle.x, 0, middle.y)
	body.add_child(ground)
	for side in [-1, 1]:  # unsichtbare Grenze am Rand der Kartendaten
		for box in [[Vector3(2, 120, area.size.y), Vector3(middle.x + side * (area.size.x / 2 - 3), 20, middle.y)], [Vector3(area.size.x, 120, 2), Vector3(middle.x, 20, middle.y + side * (area.size.y / 2 - 3))]]:
			var wall := CollisionShape3D.new()
			wall.shape = BoxShape3D.new()
			wall.shape.size = box[0]
			wall.position = box[1]
			body.add_child(wall)
	city.add_child(body)

## Schotter rund um die Bodenkarte: je Punkt des groben Rasters der Abstand zum Rand des Schotters, 0.5 = Rand, 1 = 8 m innen
static func _far_ballast() -> ImageTexture:
	const WIDE := 14.0  # so weit reicht er neben dem Gleis
	var data := Rails.data()
	var out := PackedByteArray()
	out.resize(_far_width * _far_width)
	for piece: Array in data.gleise:
		var a := (Vector2(data.knoten[piece[0]][0], -data.knoten[piece[0]][1]) - FAR.position) / FAR_STEP
		var b := (Vector2(data.knoten[piece[1]][0], -data.knoten[piece[1]][1]) - FAR.position) / FAR_STEP
		var box := Rect2(a, Vector2.ZERO).expand(b).grow((WIDE + 8.0) / FAR_STEP).intersection(Rect2(0, 0, _far_width - 1, _far_width - 1))
		for y in range(ceili(box.position.y), floori(box.end.y) + 1):
			for x in range(ceili(box.position.x), floori(box.end.x) + 1):
				var away := Geometry2D.get_closest_point_to_segment(Vector2(x, y), a, b).distance_to(Vector2(x, y)) * FAR_STEP
				var at := y * _far_width + x
				out[at] = maxi(out[at], int(clampf(0.5 + (WIDE - away) / 16.0, 0.0, 1.0) * 255.0))
	return ImageTexture.create_from_image(Image.create_from_data(_far_width, _far_width, false, Image.FORMAT_L8, out))

static func _ground(city: City, mesh: Mesh, mat: Material, at: Vector3, box: AABB) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position = at
	part.custom_aabb = box  # die Höhe kommt erst im Shader dazu
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(part)

## Ebenes Netz mit einem Punkt je Meter. Für die Ferne gibt es dieselben Punkte mit gröberer Verbindung,
## Godot wechselt nach dem Fehler, den man auf dem Bildschirm sähe.
static func _chunk_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	for j in CHUNK + 1:
		for i in CHUNK + 1:
			points.append(Vector3(i, 0, j))
	var rim := points.size()
	var edge := PackedInt32Array()  # Randpunkte einmal rundherum
	for i in CHUNK:
		edge.append(i)
	for j in CHUNK:
		edge.append(j * (CHUNK + 1) + CHUNK)
	for i in CHUNK:
		edge.append(CHUNK * (CHUNK + 1) + CHUNK - i)
	for j in CHUNK:
		edge.append((CHUNK - j) * (CHUNK + 1))
	for i in edge:
		points.append(points[i] + Vector3.DOWN * SKIRT)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = _chunk_index(1, edge, rim)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {0.22: _chunk_index(2, edge, rim), 0.8: _chunk_index(5, edge, rim)})
	return mesh

static func _chunk_index(step: int, edge: PackedInt32Array, rim: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var row := CHUNK + 1
	for j in range(0, CHUNK, step):
		for i in range(0, CHUNK, step):
			var a := j * row + i
			out.append_array([a, a + step, a + step * row, a + step, a + step * row + step, a + step * row])
	for k in range(0, edge.size(), step):
		var n := (k + step) % edge.size()
		out.append_array([edge[k], rim + k, edge[n], edge[n], rim + k, rim + n])
	return out
