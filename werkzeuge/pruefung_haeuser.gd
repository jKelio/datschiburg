extends RefCounted
## Prüfungen der vermessenen Dächer: --test --nur-haeuser. Drei Blicke senkrecht von oben, wie im Luftbild: --fotos --haeuser

const ROOFS := {  # Dächer, deren Farbe im Luftbild eindeutig ist, von Häusern ohne Foto: Gebäudenummer, Ost, Nord
	rot = ["2516531", -627.9, 363.4],
	dunkel = ["2565953", 439.4, 391.1],
}
const FROM_ABOVE := {altstadt = Vector2(180, -150), bahnhofstrasse = Vector2(-420, -230), dom = Vector2(-90, 330)}  # Ost, Nord
const CELL := 4.0  # Raster für die Suche nach dem Dach unter einem Punkt

var _faces := {}       # Rasterfeld -> Dachdreiecke [a, b, c, Normale, Farbe]
var _dormers := []     # Dreiecke der Gauben
var _chimneys := []    # Deckel der Kamine

func run(test: Node) -> void:
	var tiles: Array = test.main.city.get_children().filter(func(n): return n.has_meta("vermessen"))
	var large := 0
	var seen := 0
	var hits := PackedInt32Array()
	for tile: Node in tiles:
		large += tile.get_meta("gross")
		seen += tile.get_meta("vermessen")
		hits.append_array(tile.get_meta("gauben"))
	test.check("Dächer der größeren Häuser sind vermessen", seen > large * 0.95 and large > 2000, "%d von %d" % [seen, large])
	var near := 0
	var shown := 0  # Häuser mit Gauben auf dem Foto
	var found := 0
	for i in range(0, hits.size(), 2):
		near += int(absi(hits[i] - hits[i + 1]) <= 1)
		shown += int(hits[i] > 0)
		found += int(hits[i] > 0 and hits[i + 1] > 0)
	# Auch die Zahl vom Foto ist nur gezählt: Wo beide nicht zusammenpassen, liegt das Luftbild etwa ebenso oft richtig. Die Prüfung
	# merkt deshalb nur, ob Häuser oder Dachflächen vertauscht sind. Dann fände das Luftbild nur bei gut der Hälfte Gauben.
	test.check("Gauben im Luftbild passen zu den Fotos", near > hits.size() / 2 * 0.55 and found > shown * 0.68 and hits.size() > 400,
		"höchstens eine daneben bei %d von %d Häusern, welche gefunden bei %d von %d" % [near, hits.size() / 2, found, shown])
	for tile: Node in tiles:
		for part: MeshInstance3D in tile.get_children():
			_collect(part)
	for kind: Array in [["Keine Gaube ragt über ihr Dach hinaus", _dormers, 0.02, 0.06], ["Kein Kamin ragt über sein Dach hinaus", _chimneys, 0.05, 5.0]]:
		var wrong: Array = kind[1].filter(func(t): return not _on_roof(t, kind[2], kind[3]))
		test.check(kind[0], wrong.is_empty() and kind[1].size() > 2000, "%d Dreiecke%s" % [kind[1].size(), "" if wrong.is_empty() else ", %d falsch, zum Beispiel bei %.1f, %.1f" % [wrong.size(), wrong[0][0].x, -wrong[0][0].z]])
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Lod2Import.MEASURED))
	for name: String in ROOFS:
		var roof: Array = ROOFS[name]
		var want: Array = data.palette[int(data.haeuser[roof[0]].f)]
		var here := _below(Vector3(roof[1], 200, -roof[2]), 0.0, 400.0)
		here.sort_custom(func(a, b): return a[1] > b[1])
		var got: Color = here[0][2] if not here.is_empty() else Color.BLACK
		var fits := got.r - got.b > 0.25 if name == "rot" else got.v < 0.45 and got.s < 0.25
		test.check("Dach in der Farbe aus dem Luftbild: " + name, got.to_html(false) == want[1] and fits, "%s, gemessen %s (%s)" % [got.to_html(false), want[1], want[0]])

## Dreiecke der Dächer, Gauben und Kamine aus einem fertigen Netz
func _collect(part: MeshInstance3D) -> void:
	for i in part.mesh.get_surface_count():
		var id := part.mesh.surface_get_material(i).resource_name
		if id not in ["Dach", "Stein"]:
			continue
		var arrays := part.mesh.surface_get_arrays(i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for k in range(0, index.size(), 3):
			var color := colors[index[k]]
			var up := normals[index[k]].y
			if id == "Stein" and (up < 0.99 or color.to_html(false) != "8d8a86"):
				continue
			var t := [points[index[k]], points[index[k + 1]], points[index[k + 2]], normals[index[k]], color]
			if id == "Stein":
				_chimneys.append(t)
				continue
			var marks := roundi(255.0 * (1.0 - color.a))
			if marks & 8:
				_dormers.append(t)
			elif marks & 16 == 0:  # der Dachüberstand zählt nicht mit
				var box := Rect2(t[0].x, t[0].z, 0, 0).expand(Vector2(t[1].x, t[1].z)).expand(Vector2(t[2].x, t[2].z))
				for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
					for y in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
						_faces.get_or_add(Vector2i(x, y), []).append(t)

## Dachflächen unter einem Punkt: [Normale, Höhe, Farbe]. margin = so weit darf er neben der Kante liegen
func _below(p: Vector3, margin: float, deepest: float) -> Array:
	var out := []
	for t: Array in _faces.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		var height: float = t[0].y - (t[3].x * (p.x - t[0].x) + t[3].z * (p.z - t[0].z)) / t[3].y
		if height > p.y + 0.06 or height < p.y - deepest:
			continue
		var turn := signf((t[1].x - t[0].x) * (t[2].z - t[0].z) - (t[1].z - t[0].z) * (t[2].x - t[0].x))
		var inside := true
		for i in 3:
			var a: Vector3 = t[i]
			var b: Vector3 = t[(i + 1) % 3]
			var side := ((b.x - a.x) * (p.z - a.z) - (b.z - a.z) * (p.x - a.x)) * turn
			if side < -margin * Vector2(b.x - a.x, b.z - a.z).length():
				inside = false
				break
		if inside:
			out.append([t[3], height, t[4]])
	return out

## Steht das Dreieck mit allen Ecken über derselben Dachfläche? Seine höchste Ecke darf nur um rise darüber liegen. Bei Gauben muss
## sie die Fläche berühren, dann endet die Gaube unter dem First.
func _on_roof(t: Array, margin: float, rise: float) -> bool:
	var corners := [t[0], t[1], t[2]]
	var top := maxf(t[0].y, maxf(t[1].y, t[2].y))
	for peak: Vector3 in corners.filter(func(p): return p.y > top - 0.01):
		for roof: Array in _below(peak, margin, rise):
			if corners.all(func(p): return _below(p, margin, 5.0).any(func(other): return other[0].dot(roof[0]) > 0.9995 and absf(other[1] - _height(roof, peak, p)) < 0.06)):
				return true
	return false

## Höhe der Dachfläche, die bei from bekannt ist, an der Stelle p
func _height(roof: Array, from: Vector3, p: Vector3) -> float:
	return roof[1] - (roof[0].x * (p.x - from.x) + roof[0].z * (p.z - from.z)) / roof[0].y

func sheets(test: Node, camera: Camera3D) -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 130.0
	for id: String in FROM_ABOVE:
		camera.global_position = Vector3(FROM_ABOVE[id].x, 160, -FROM_ABOVE[id].y)
		camera.rotation = Vector3(-PI / 2, 0, 0)
		await test.ticks(20)
		await test.shot("oben_" + id)
