class_name Lod2Import
## Liest amtliche 3D-Gebaeude (CityGML, LoD2) der Bayerischen Vermessungsverwaltung ein.
## Einfach .gml-Dateien nach res://daten/lod2 legen. Das Ergebnis wird in user://lod2 zwischengespeichert.

const FOLDER := "res://daten/lod2"
const CACHE := "user://lod2"
# ETRS89/UTM32 -> Spielkoordinaten (Ursprung Rathausplatz, inklusive Meridiankonvergenz)
const E0 := 640566.823
const N0 := 5359049.318
const M := [0.99798338, 0.02471939, -0.02478216, 0.99981858]
const COLORS := ["f1e3c2", "e9c98b", "ebc0a0", "e8c4b8", "cdd6b4", "c3ccd2", "f3efe6", "dccba6", "e2a96b", "f0ddb0"]
const ROOFS := ["c4532f", "b84c2c", "a9472f", "cb5f38", "b25436"]
const CELL := 100.0

## Gibt die Mittelpunkte (x, z) aller eingelesenen Gebaeude zurueck; leer, wenn keine Dateien vorhanden sind.
static func run(city: City) -> PackedVector2Array:
	var covered := PackedVector2Array()
	if not DirAccess.dir_exists_absolute(FOLDER):
		return covered
	for file in DirAccess.get_files_at(FOLDER):
		if file.get_extension().to_lower() not in ["gml", "xml"]:
			continue
		var path := FOLDER + "/" + file
		var cache := "%s/%s_%d.scn" % [CACHE, file.get_basename(), FileAccess.get_modified_time(path)]
		var scene: Node3D
		if FileAccess.file_exists(cache):
			scene = load(cache).instantiate()
		else:
			scene = _read(path, city.data.auslassen)
			DirAccess.make_dir_recursive_absolute(CACHE)
			var packed := PackedScene.new()
			packed.pack(scene)
			ResourceSaver.save(packed, cache)
		city.add_child(scene)
		covered.append_array(scene.get_meta("orte"))
		for part: MeshInstance3D in scene.get_children():
			city.paint(part)
			city.solid(part)
		print("LoD2: %s mit %d Gebaeuden geladen" % [file, scene.get_meta("orte").size()])
	return covered

static func to_local(e: float, n: float) -> Vector2:
	var de := e - E0
	var dn := n - N0
	return Vector2(M[0] * de + M[1] * dn, M[2] * de + M[3] * dn)  # Ost, Nord

static func _read(path: String, skip: Array) -> Node3D:
	var root := Node3D.new()
	root.name = path.get_file().get_basename()
	var cells := {}
	var xml := XMLParser.new()
	if xml.open(path) != OK:
		push_error("LoD2: %s laesst sich nicht oeffnen" % path)
		return root
	var walls := []
	var roofs := []
	var kind := ""
	var outer := PackedVector3Array()
	var holes := []
	var ring := PackedVector3Array()
	var in_hole := false
	var reading := ""
	var centres := PackedVector2Array()
	while xml.read() == OK:
		match xml.get_node_type():
			XMLParser.NODE_ELEMENT:
				var tag := xml.get_node_name().get_slice(":", xml.get_node_name().get_slice_count(":") - 1)
				match tag:
					"Building", "BuildingPart":
						if tag == "Building":
							walls = []
							roofs = []
					"WallSurface", "RoofSurface", "GroundSurface", "OuterCeilingSurface", "ClosureSurface": kind = tag
					"Polygon":
						outer = PackedVector3Array()
						holes = []
					"interior": in_hole = true
					"LinearRing": ring = PackedVector3Array()
					"posList", "pos": reading = tag
			XMLParser.NODE_TEXT:
				if reading != "":
					var f := xml.get_node_data().split_floats(" ", false)
					for i in range(0, f.size() - 2, 3):
						var p := to_local(f[i], f[i + 1])
						ring.append(Vector3(p.x, f[i + 2], -p.y))
			XMLParser.NODE_ELEMENT_END:
				var tag := xml.get_node_name().get_slice(":", xml.get_node_name().get_slice_count(":") - 1)
				match tag:
					"posList", "pos": reading = ""
					"interior": in_hole = false
					"LinearRing":
						if ring.size() > 1 and ring[0].distance_to(ring[-1]) < 0.002:
							ring.remove_at(ring.size() - 1)
						if in_hole: holes.append(ring)
						else: outer = ring
					"Polygon":
						if outer.size() >= 3:
							if kind == "WallSurface": walls.append([outer, holes])
							elif kind == "RoofSurface": roofs.append([outer, holes])
					"Building":
						var centre := _building(cells, walls, roofs, skip)
						if centre != Vector2.INF:
							centres.append(centre)
						walls = []
						roofs = []
	for key in cells:
		var mesh := ArrayMesh.new()
		for id in ["Fassade", "Dach"]:
			var tool: SurfaceTool = cells[key][id]
			tool.index()
			tool.commit(mesh)
			var mat := StandardMaterial3D.new()
			mat.resource_name = id
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		var part := MeshInstance3D.new()
		part.name = "Block_%d_%d" % [key.x, key.y]
		part.mesh = mesh
		root.add_child(part)
		part.owner = root
	root.set_meta("orte", centres)
	return root

static func _building(cells: Dictionary, walls: Array, roofs: Array, skip: Array) -> Vector2:
	if roofs.is_empty() or walls.is_empty():
		return Vector2.INF
	var ground := INF
	var eaves := INF
	var centre := Vector3.ZERO
	var n := 0
	for w in walls:
		for p in w[0]:
			ground = minf(ground, p.y)
	for r in roofs:
		for p in r[0]:
			eaves = minf(eaves, p.y)
			centre += p
			n += 1
	centre /= n
	var at := Vector2(centre.x, centre.z)
	for area in skip:  # von Hand gebaute Wahrzeichen nicht doppelt zeigen
		var poly := PackedVector2Array()
		for p in area:
			poly.append(Vector2(p[0], -p[1]))
		if Geometry2D.is_point_in_polygon(at, poly):
			return Vector2.INF
	var key := Vector2i((at / CELL).floor())
	if not cells.has(key):
		cells[key] = {}
		for id in ["Fassade", "Dach"]:
			cells[key][id] = SurfaceTool.new()
			cells[key][id].begin(Mesh.PRIMITIVE_TRIANGLES)
	var seed := absi(hash(Vector2i(at * 10.0)))
	var tint := Color(COLORS[seed % COLORS.size()])
	var style := 2 if seed % 7 < 3 else 1
	if eaves - ground < 4.5:
		style = 0  # Garagen und Schuppen
	for w in walls:
		_wall(cells[key].Fassade, w[0], w[1], ground, eaves - ground, tint, style)
	for r in roofs:
		_roof(cells[key].Dach, r[0], r[1], ground, Color(ROOFS[(seed / 7) % ROOFS.size()]))
	return at

static func _normal(p: PackedVector3Array) -> Vector3:
	var n := Vector3.ZERO
	for i in p.size():
		n += p[i].cross(p[(i + 1) % p.size()])
	return n.normalized()

## Loecher ueber eine schmale Bruecke mit dem Aussenring verbinden
static func _bridge(outer: PackedVector2Array, map: PackedInt32Array, holes: Array, start: int) -> Array:
	for hole: PackedVector2Array in holes:
		var best := [0, 0, INF]
		for i in outer.size():
			for k in hole.size():
				var d := outer[i].distance_squared_to(hole[k])
				if d < best[2]: best = [i, k, d]
		var ring := PackedVector2Array()
		var ids := PackedInt32Array()
		for i in outer.size():
			ring.append(outer[i])
			ids.append(map[i])
			if i == best[0]:
				var shift := (hole[best[1]] - outer[i]).orthogonal().normalized() * 0.002
				for k in hole.size() + 1:
					var h: int = (best[1] + k) % hole.size()
					ring.append(hole[h] + (shift if k == hole.size() else Vector2.ZERO))
					ids.append(start + h)
				ring.append(outer[i] + shift)
				ids.append(map[i])
		outer = ring
		map = ids
		start += hole.size()
	return [outer, map]

static func _faces(points: PackedVector3Array, holes: Array, flat: Callable) -> Array:
	var all := points.duplicate()
	var outer := PackedVector2Array()
	var ids := PackedInt32Array()
	for i in points.size():
		outer.append(flat.call(points[i]))
		ids.append(i)
	var inner := []
	for h: PackedVector3Array in holes:
		var ring := PackedVector2Array()
		for p in h:
			ring.append(flat.call(p))
		inner.append(ring)
		all.append_array(h)
	var joined := _bridge(outer, ids, inner, points.size())
	var tri := Geometry2D.triangulate_polygon(joined[0])
	var out := PackedVector3Array()
	for i in tri:
		out.append(all[joined[1][i]])
	return [out]

static func _add(tool: SurfaceTool, tris: PackedVector3Array, n: Vector3, ground: float, color: Color, uv: Callable, uv2: Vector2) -> void:
	for i in range(0, tris.size(), 3):
		var t := [tris[i], tris[i + 1], tris[i + 2]]
		if (t[1] - t[0]).cross(t[2] - t[0]).dot(n) > 0.0:  # Godot: Vorderseite im Uhrzeigersinn
			t = [t[0], t[2], t[1]]
		for p: Vector3 in t:
			tool.set_color(color)
			tool.set_normal(n)
			tool.set_uv(uv.call(p))
			tool.set_uv2(uv2)
			tool.add_vertex(p - Vector3.UP * ground)

static func _wall(tool: SurfaceTool, points: PackedVector3Array, holes: Array, ground: float, eaves: float, tint: Color, style: int) -> void:
	var n := _normal(points)
	if absf(n.y) > 0.5:
		return
	var along := Vector3.UP.cross(n).normalized()
	var a := INF
	var b := -INF
	for p in points:
		a = minf(a, p.dot(along))
		b = maxf(b, p.dot(along))
	tint.a = ((style if b - a > 1.6 else 0) * 16 + 8) / 255.0
	var tris: Array = _faces(points, holes, func(p: Vector3): return Vector2(p.dot(along), p.y))
	_add(tool, tris[0], n, ground, tint, func(p: Vector3): return Vector2(p.dot(along) - a, p.y - ground), Vector2(b - a, eaves))

static func _roof(tool: SurfaceTool, points: PackedVector3Array, holes: Array, ground: float, color: Color) -> void:
	var n := _normal(points)
	if n.y < 0.0:
		n = -n
	if n.y < 0.02:
		return
	if n.y > 0.985:
		color = Color("8f9499")
	var tris: Array = _faces(points, holes, func(p: Vector3): return Vector2(p.x, p.z))
	_add(tool, tris[0], n, ground, color, func(_p: Vector3): return Vector2.ZERO, Vector2.ZERO)
