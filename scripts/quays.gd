class_name Quays
## Ufer der Bäche und Kanäle. Das Gelände hat nur einen Punkt je Meter, eine senkrechte Wand wird darin zum Zickzack.
## Darum läuft das Land hier über das Wasser hinweg, und boden.gdshader spart das Wasser entlang der Bodenkarte aus. An der Kante steht eine
## Mauer mit Abdeckplatten. Die Physik bekommt ein zweites Raster mit dem Bett. Stellen (u, v) zählen in Metern ab der Nordwestecke des Spielgebiets.
## Alles bis zu den Netzen rechnet bake() vor, aufgerufen von werkzeuge/gebiet_bauen.gd.

const FILE := "res://assets/stadt/ufer.res"  # Wasserspiegel, in den Metadaten die übrigen Ergebnisse
const UNDER := 1.45  # so weit neben der Kante liegt das Bett noch unter dem Land, sonst ragt eine Zelle des Rasters vor die Mauer
const SHALLOW := 0.7   # Tiefe des Wassers in Metern, schmale Läufe sind flacher als breite. In OpenStreetMap fehlt sie, sie ist geschätzt.
const DEEPEST := 1.9
const SPEED := 1.0    # m/s in der Mitte eines drei Meter breiten Kanals, ebenfalls geschätzt
const REACH := 4.5   # so weit vom Ufer wird das Land geglättet
const TILE := 8      # Kantenlänge der Felder, in denen nach Ufern gesucht wird
const METRE := 31.875  # so viele Stufen der Karte sind ein Meter

static var lines: Array[Dictionary] = []   # je Ufer: points (u, v), land (Richtung zum Land), top (Höhe des Landes), bank (1 = Böschung), level (Wasserstand), foot (Höhe des Betts)
static var mouths: Array[Dictionary] = []  # hier fließt ein Kanal unter die Straße: at (Mitte), out (Richtung hinein), wide, level, top, foot
static var surface := ArrayMesh.new()      # Wasserspiegel, genau dort, wo der Boden ausgespart ist. UV = Strömung (Ost, Süd) in m/s, UV2 = Tiefe in Metern, Anteil Schaum
static var shore := PackedByteArray()      # Zelle des Geländerasters -> 1, wo es ein Bett gibt
static var _map := PackedByteArray()       # Abstand zum Ufer je Bildpunkt wie in boden_belag.png, aber ohne Brunnenbecken
static var _side := 0
static var _scale := 1.0  # Bildpunkte je Meter
static var _tiles := {}
static var _source := PackedByteArray()    # Schotter und Wasser aus boden_belag.png, hier mit den überdeckten Strecken

## Fertige Ufer laden. Ergebnis: das Gelände mit ebenem Land am Ufer und dasselbe mit dem Bett darin
static func load_data(near: PackedFloat32Array, width: int) -> Array[PackedFloat32Array]:
	surface = load(FILE)
	var data: Dictionary = surface.get_meta("ufer")
	_side = data.seite
	_scale = _side / City.AREA.size.x
	_map = (data.karte as PackedByteArray).decompress(_side * _side, FileAccess.COMPRESSION_ZSTD)
	shore = (data.zellen as PackedByteArray).decompress(width * width, FileAccess.COMPRESSION_ZSTD)
	lines.assign(data.linien)
	mouths.assign(data.enden)
	for tile: Vector2 in data.felder:
		_tiles[Vector2i(tile)] = true
	var land := near.duplicate()
	var bed := near.duplicate()
	var spots: PackedInt32Array = data.punkte
	var heights: PackedVector2Array = data.hoehen
	for i in spots.size():
		land[spots[i]] = heights[i].x
		bed[spots[i]] = heights[i].y
	return [land, bed]

## Uferlinien suchen und mit allem, was daraus folgt, ablegen. ground: boden_belag.png, net: wasser.res mit den Wasserständen,
## streams: die Wasserläufe in Fließrichtung, auch die überdeckten Strecken
static func bake(near: PackedFloat32Array, width: int, ground: Image, net: Mesh, streams: Array[PackedVector2Array]) -> void:
	ground.convert(Image.FORMAT_RG8)
	_source = ground.get_data()
	_side = ground.get_width()
	_scale = _side / City.AREA.size.x
	_map.resize(_side * _side)
	shore.resize(width * width)
	var level := {}  # Punkt des Geländerasters -> Wasserstand
	var wet := PackedByteArray()  # hier ist der nächste Kanal keine zwei Meter weit
	wet.resize(width * width)
	var last := width / TILE - 1
	for p: Vector3 in net.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var x := roundi(p.x - City.AREA.position.x)
		var y := roundi(p.z - City.AREA.position.y)
		level[y * width + x] = p.y
		for dy in range(maxi(y - 1, 0), mini(y + 2, width)):
			for dx in range(maxi(x - 1, 0), mini(x + 2, width)):
				wet[dy * width + dx] = 1
		for dy: int in [-4, 4]:
			for dx: int in [-4, 4]:
				_tiles[Vector2i(clampi((x + dx) / TILE, 0, last), clampi((y + dy) / TILE, 0, last))] = true
	for at: int in level:
		if level.has(at + 1) and level.has(at + width) and level.has(at + width + 1):
			wet[at] = 2  # diese Zelle bedeckt das Netz des Wassers
	var size := int(TILE * _scale)
	for tile: Vector2i in _tiles:
		for y in range(tile.y * size, (tile.y + 1) * size):
			for x in range(tile.x * size, (tile.x + 1) * size):
				if wet[int(y / _scale + 0.9) * width + int(x / _scale + 0.9)]:
					var value := _source[(y * _side + x) * 2 + 1]
					_map[y * _side + x] = value if value < 128 or wet[int((y + 0.5) / _scale) * width + int((x + 0.5) / _scale)] == 2 else 112
	for line in _trace():
		_find_mouths(_divide(_straighten(line, 0.07)), level, width)
	while _trace().filter(_drop_scrap).size() > 0:
		pass
	for line in _trace():  # die Enden sind jetzt gerade abgeschnitten
		_survey(line, level, near, width)
	_source = PackedByteArray()
	_measure(streams, level, width)
	var grids := _shape(near, width, level)
	var spots := PackedInt32Array()
	var heights := PackedVector2Array()  # Land und Bett
	for i in near.size():
		if grids[0][i] != near[i] or grids[1][i] != near[i]:
			spots.append(i)
			heights.append(Vector2(grids[0][i], grids[1][i]))
	surface.set_meta("ufer", {seite = _side, karte = _map.compress(FileAccess.COMPRESSION_ZSTD), zellen = shore.compress(FileAccess.COMPRESSION_ZSTD),
			linien = lines, enden = mouths, felder = PackedVector2Array(_tiles.keys()), punkte = spots, hoehen = heights})
	ResourceSaver.save(surface, FILE, ResourceSaver.FLAG_COMPRESS)
	print("         %d Ufer, %d Stirnwände, Strömung an %d Stellen" % [lines.size(), mouths.size(), _runs.size()])

## Karte für boden.gdshader und rasen.gdshader
static func texture() -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(_side, _side, false, Image.FORMAT_R8, _map))

## Abstand zum Ufer in Metern, im Wasser positiv, ab zwei Metern an Land -4
static func water(u: float, v: float) -> float:
	var x := clampf(u * _scale - 0.5, 0.0, _side - 1.001)
	var y := clampf(v * _scale - 0.5, 0.0, _side - 1.001)
	var i := int(y) * _side + int(x)
	var a := x - int(x)
	return (lerpf(lerpf(_map[i], _map[i + 1], a), lerpf(_map[i + _side], _map[i + _side + 1], a), y - int(y)) - 127.5) / METRE

## Dasselbe für eine Stelle im Spiel
static func depth(p: Vector2) -> float:
	return water(p.x - City.AREA.position.x, p.y - City.AREA.position.y)

## Höhe des Landes an dieser Stelle, auch über dem Wasser
static func land(p: Vector2) -> float:
	return Terrain._between(Terrain._near, Terrain._width, p.x - City.AREA.position.x, p.y - City.AREA.position.y)

## Was knapp über dem Wasser oder auf der Kante stünde, rückt so weit zurück, dass es auf den Platten der Ufermauer steht
static func inland(p: Vector2, room: float) -> Vector2:
	var d := depth(p)
	if d < -room or d > 0.9:
		return p
	var slope := Vector2(depth(p + Vector2(0.5, 0)) - depth(p - Vector2(0.5, 0)), depth(p + Vector2(0, 0.5)) - depth(p - Vector2(0, 0.5)))
	return p - slope.normalized() * (d + room)

## Von p aus in Richtung way, bis man sicher an Land steht
static func ashore(p: Vector2, way: Vector2) -> Vector2:
	for k in 31:
		if depth(p + way * k * 0.1) < -0.45:
			return p + way * k * 0.1
	return p  # ein Steg, der im Wasser endet

## Nächste Stelle, die room Meter vom Wasser weg ist. Bäume stehen in OpenStreetMap manchmal im Kanal
static func dry(p: Vector2, room: float) -> Vector2:
	if depth(p) < -room:
		return p
	for far in range(1, 25):
		for turn in 16:
			var q := p + Vector2.from_angle(turn * TAU / 16.0) * far * 0.25
			if depth(q) < -room:
				return q
	return p

## Uferlinien aus der Karte, das Land liegt links
static func _trace() -> Array[PackedVector2Array]:
	var follow := {}  # Kante des Bildrasters -> nächste Kante
	var spot := {}    # Kante -> Stelle, an der das Ufer sie schneidet
	var size := int(TILE * _scale)
	for tile: Vector2i in _tiles:
		for y in range(tile.y * size, mini((tile.y + 1) * size, _side - 1)):
			for x in range(tile.x * size, mini((tile.x + 1) * size, _side - 1)):
				var i := y * _side + x
				var a := _map[i]
				var b := _map[i + 1]
				var c := _map[i + _side + 1]
				var d := _map[i + _side]
				if (a > 127) == (b > 127) and (a > 127) == (c > 127) and (a > 127) == (d > 127):
					continue
				var from := -1
				var first := -1
				for edge: Array in [[a, b, i * 2, Vector2(x, y), Vector2(1, 0)], [b, c, i * 2 + 3, Vector2(x + 1, y), Vector2(0, 1)],
						[c, d, (i + _side) * 2, Vector2(x + 1, y + 1), Vector2(-1, 0)], [d, a, i * 2 + 1, Vector2(x, y + 1), Vector2(0, -1)]]:
					if (edge[0] > 127) == (edge[1] > 127):
						continue
					spot[edge[2]] = (edge[3] + edge[4] * ((edge[0] - 127.5) / (edge[0] - edge[1])) + Vector2(0.5, 0.5)) / _scale
					if edge[0] > 127:
						from = edge[2]
					elif from >= 0:
						follow[from] = edge[2]
						from = -1
					else:
						first = edge[2]
				if from >= 0:
					follow[from] = first
	var starts := follow.duplicate()
	for edge: int in follow.values():
		starts.erase(edge)
	var out: Array[PackedVector2Array] = []
	for edge: int in starts.keys() + follow.keys():
		var line := PackedVector2Array()
		while follow.has(edge):
			line.append(spot[edge])
			var next: int = follow[edge]
			follow.erase(edge)
			edge = next
		if not line.is_empty():
			line.append(spot[edge])
			out.append(line)
	return out

## Vom Abschneiden bleiben manchmal Pfützen übrig
static func _drop_scrap(line: PackedVector2Array) -> bool:
	if line[0].distance_to(line[-1]) > 0.01:
		return false
	var box := Rect2(line[0], Vector2.ZERO)
	var area := 0.0
	for i in line.size() - 1:
		box = box.expand(line[i])
		area += line[i].cross(line[i + 1]) / 2.0
	if absf(area) > 7.0:
		return false
	for y in range(int(box.position.y * _scale) - 1, int(box.end.y * _scale) + 2):
		for x in range(int(box.position.x * _scale) - 1, int(box.end.x * _scale) + 2):
			_map[y * _side + x] = mini(_map[y * _side + x], 96)
	return true

static func _divide(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	for i in range(1, line.size()):
		var parts := ceili(line[i - 1].distance_to(line[i]) / 2.0)
		for k in range(1, parts + 1):
			out.append(line[i - 1].lerp(line[i], float(k) / parts))
	return out

static func _straighten(line: PackedVector2Array, room: float) -> PackedVector2Array:
	var keep := {0: true, line.size() - 1: true}
	var todo: Array[Vector2i] = [Vector2i(0, line.size() - 1)]
	while not todo.is_empty():
		var span: Vector2i = todo.pop_back()
		var most := room
		var worst := -1
		for i in range(span.x + 1, span.y):
			var away := line[i].distance_to(Geometry2D.get_closest_point_to_segment(line[i], line[span.x], line[span.y]))
			if away > most:
				most = away
				worst = i
		if worst >= 0:
			keep[worst] = true
			todo.append(Vector2i(span.x, worst))
			todo.append(Vector2i(worst, span.y))
	var out := PackedVector2Array()
	for i in line.size():
		if keep.has(i):
			out.append(line[i])
	return out

static func _level_at(p: Vector2, level: Dictionary, width: int) -> float:
	var sum := 0.0
	var count := 0
	for y in range(int(p.y) - 1, int(p.y) + 3):
		for x in range(int(p.x) - 1, int(p.x) + 3):
			if level.has(y * width + x):
				sum += level[y * width + x]
				count += 1
	return sum / count if count else NAN

# ---------------------------------------------------------------- Enden

## Wo die offene Strecke eines Kanals endet, fließt er unter einer Straße oder einem Haus weiter. Aus der Karte kommen diese Enden schief oder
## rund. Hier werden sie quer zum Lauf gerade abgeschnitten, damit eine Stirnwand mit Öffnung hineinpasst.
static func _find_mouths(line: PackedVector2Array, level: Dictionary, width: int) -> void:
	var run: Array[Vector2] = []
	for i in line.size():
		var middle := Vector2.ZERO
		var out := Vector2.ZERO
		if i < line.size() - 1:
			middle = (line[i] + line[i + 1]) / 2.0
			var way := (line[i + 1] - line[i]).normalized()
			out = Vector2(way.y, -way.x)
			var deep := 0.5
			while deep < 16.0 and water(middle.x - out.x * deep, middle.y - out.y * deep) > 0.0:
				deep += 0.5
			var back := minf(2.0, deep * 0.5)
			var across := _across(middle - out * back, out)
			var on := middle + out * 1.2
			var goes_on := _source[(int(on.y * _scale) * _side + int(on.x * _scale)) * 2 + 1] > 137  # die Karte kennt die überdeckte Strecke
			if across.z < 1.2 or across.z > 9.0 or (deep < 2.5 if goes_on else deep < maxf(4.0, 1.5 * across.z)):
				out = Vector2.ZERO
		if out != Vector2.ZERO:
			run.append(middle)
			run.append(out)
		elif not run.is_empty():
			_cut(run[(run.size() / 4) * 2], run[(run.size() / 4) * 2 + 1], level, width)
			run.clear()

## Mitte und Breite des Wassers quer zu einer Richtung
static func _across(p: Vector2, out: Vector2) -> Vector3:
	var side := Vector2(-out.y, out.x)
	var ends: Array[float] = [0.0, 0.0]
	for hand in 2:
		var way := side * (hand * 2.0 - 1.0)
		while ends[hand] < 7.0 and water(p.x + way.x * ends[hand], p.y + way.y * ends[hand]) > 0.0:
			ends[hand] += 0.1
	var middle: Vector2 = p + side * (ends[1] - ends[0]) / 2.0
	return Vector3(middle.x, middle.y, ends[0] + ends[1])

static func _cut(p: Vector2, out: Vector2, level: Dictionary, width: int) -> void:
	var a := _across(p - out * 2.0, out)
	var b := _across(p - out * 4.5, out)
	var axis := (Vector2(a.x, a.y) - Vector2(b.x, b.y)).normalized()
	if axis.dot(out) < 0.7:
		axis = out
	a = _across(Vector2(a.x, a.y), axis)
	var at := Vector2(a.x, a.y)
	var side := Vector2(-axis.y, axis.x) * a.z * 0.44
	var full := -0.4  # so weit reicht die volle Breite
	while full < 6.0 and water(at.x + axis.x * full + side.x, at.y + axis.y * full + side.y) > 0.0 and water(at.x + axis.x * full - side.x, at.y + axis.y * full - side.y) > 0.0:
		full += 0.1
	var stand := _level_at(at, level, width)
	at += axis * full
	if is_nan(stand) or full < 0.0 or mouths.any(func(m): return at.distance_to(m.at) < 1.5):
		return
	var near_end := at - axis * 0.8
	if _across(near_end, axis).z > a.z * 1.4:  # hier biegt der Kanal nur ab
		return
	mouths.append({at = at, out = axis, wide = a.z, level = stand, top = NAN})
	var room := a.z / 2.0 + 1.8
	for y in range(maxi(int((at.y - 7.0) * _scale), 0), mini(int((at.y + 7.0) * _scale) + 1, _side)):
		for x in range(maxi(int((at.x - 7.0) * _scale), 0), mini(int((at.x + 7.0) * _scale) + 1, _side)):
			var q := (Vector2(x, y) + Vector2(0.5, 0.5)) / _scale - at
			var along := q.dot(axis)
			if along > -1.0 and along < 5.0 and absf(q.dot(Vector2(-axis.y, axis.x))) < room:
				var i := y * _side + x
				_map[i] = mini(_map[i], clampi(roundi(127.5 - along * METRE), 2, 255))  # null hieße für boden.gdshader: Wasser hier ist ein Brunnenbecken

# ---------------------------------------------------------------- Strömung

const AROUND := 9.0  # so weit prägt ein Lauf das Wasser ringsum. Weiter weg steht es, etwa in einem Teich.
static var _runs: Array[Dictionary] = []  # alle zwei Meter entlang der Läufe: at (u, v), way, wide, fall (Gefälle), pace
static var _near_runs := {}  # Feld von AROUND Metern -> Nummern

## Tempo aus Breite und Gefälle: Durch eine enge Stelle muss dasselbe Wasser schneller hindurch
static func _measure(streams: Array[PackedVector2Array], level: Dictionary, width: int) -> void:
	for stream in streams:
		var first := _runs.size()
		for i in stream.size() - 1:
			var way := stream[i].direction_to(stream[i + 1])
			var parts := maxi(roundi(stream[i].distance_to(stream[i + 1]) / 2.0), 1)
			for k in parts:
				var at := stream[i].lerp(stream[i + 1], (k + 0.5) / parts) - City.AREA.position
				if at.x < 4.0 or at.y < 4.0 or at.x > City.AREA.size.x - 4.0 or at.y > City.AREA.size.y - 4.0:
					continue
				var run := {at = at, way = way, wide = NAN, fall = 0.0}
				if water(at.x, at.y) > 0.2:
					run.wide = _across(at, way).z
					var up := _level_at(at - way * 2.0, level, width)
					var down := _level_at(at + way * 2.0, level, width)
					run.fall = 0.0 if is_nan(up) or is_nan(down) else clampf((up - down) / 4.0, 0.0, 0.25)
				_runs.append(run)
		for i in range(first, _runs.size()):  # entlang des Laufs mitteln, denn das Wasser reagiert träge
			var wide := 0.0
			var fall := 0.0
			var weight := 0.0
			for k in range(maxi(i - 3, first), mini(i + 4, _runs.size())):
				if not is_nan(_runs[k].wide):
					var w := 1.0 / (1.0 + absf(k - i))
					wide += _runs[k].wide * w
					fall += _runs[k].fall * w
					weight += w
			_runs[i].smooth = wide / weight if weight > 0.0 else 3.0
			_runs[i].slope = fall / weight if weight > 0.0 else 0.0
	for i in _runs.size():
		_near_runs.get_or_add(Vector2i((_runs[i].at / AROUND).floor()), []).append(i)

## Wasser an einer Ecke des Rasters: Strömung in m/s, Tiefe, Anteil Schaum
static func _current(p: Vector2) -> Vector4:
	var way := Vector2.ZERO
	var wide := 0.0
	var fall := 0.0
	var weight := 0.0
	var close := INF
	var tile := Vector2i((p / AROUND).floor())
	for y in range(-1, 2):
		for x in range(-1, 2):
			for i: int in _near_runs.get(tile + Vector2i(x, y), []):
				var far: float = p.distance_to(_runs[i].at)
				if far > AROUND:
					continue
				var w := 1.0 / pow(far * far + 1.0, 2.0)
				close = minf(close, far)
				way += _runs[i].way * w
				wide += _runs[i].smooth * w
				fall += _runs[i].slope * w
				weight += w
	if weight == 0.0:  # Teiche und Becken stehen und werden vom Ufer zur Mitte hin tiefer
		return Vector4(0.0, 0.0, 0.35 + 0.36 * clampf(water(p.x, p.y), 0.0, 4.0), 0.0)
	wide /= weight
	fall /= weight
	var rough := smoothstep(0.045, 0.13, fall)
	var bank := water(p.x, p.y)
	var pace := SPEED * pow(3.0 / clampf(wide, 1.6, 14.0), 0.6) * (1.0 + 9.0 * fall) * lerpf(0.4, 1.0, smoothstep(-0.2, 1.0, bank)) * smoothstep(AROUND, AROUND * 0.6, close)
	way = way.normalized()
	var inward := Vector2(water(p.x + 0.7, p.y) - water(p.x - 0.7, p.y), water(p.x, p.y + 0.7) - water(p.x, p.y - 0.7)).normalized()
	if bank < 0.9 and way.dot(inward) < 0.0 and not mouths.any(func(m): return p.distance_to(m.at) < m.wide):  # an der Mauer entlang, nicht hinein
		way = (way - inward * way.dot(inward) * smoothstep(0.9, 0.2, bank)).normalized()
	return Vector4(way.x * pace, way.y * pace, clampf((0.45 + 0.35 * wide) * (1.0 - 0.45 * rough), SHALLOW, DEEPEST), rough)

# ---------------------------------------------------------------- Höhen

## Eine Uferlinie begradigen und an jedem Punkt Wasserstand und Höhe des Landes bestimmen
static func _survey(raw: PackedVector2Array, level: Dictionary, near: PackedFloat32Array, width: int) -> void:
	var points := _divide(_straighten(raw, 0.07))
	var round_trip := points[0].distance_to(points[-1]) < 0.01
	var count := points.size()
	var out := PackedVector2Array()
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	var soft := PackedFloat32Array()
	for i in count:
		var before := (points[i] - points[i - 1 if i > 0 else (count - 2 if round_trip else 0)]).normalized()
		var after := (points[(i + 1) if i < count - 1 else (1 if round_trip else count - 1)] - points[i]).normalized()
		if before == Vector2.ZERO:
			before = after
		if after == Vector2.ZERO:
			after = before
		var way := (before + after).normalized() if before.dot(after) > -0.9 else after
		var inland := Vector2(way.y, -way.x)
		out.append(inland / maxf(way.dot(after), 0.6))
		var stand := _level_at(points[i], level, width)
		low.append((low[-1] if i > 0 else 0.0) if is_nan(stand) else stand)
		# In einer Straße zählt die Höhe ein Stück hinter der Kante, wo das Höhenmodell den Kanal nicht mehr spürt.
		# Steigt es dort steil an, ist es eine Böschung, die am Wasser beginnt.
		var first := _measured(points[i], inland, 1.6, near, width)
		var far := _measured(points[i], inland, 3.2, near, width)
		var steep := 0.0 if is_nan(first) or is_nan(far) else smoothstep(0.5, 1.0, far - first)
		soft.append(steep)
		high.append(far if is_nan(first) or is_nan(far) else lerpf(far, maxf(2.0 * first - far, low[i] + 0.35), steep))
	var top := PackedFloat32Array()
	var bank := PackedFloat32Array()
	for i in count:  # entlang des Ufers mitteln
		var sum := Vector2.ZERO
		var weight := 0.0
		for k in range(-4, 5):
			var j := posmod(i + k, count - 1) if round_trip else i + k
			if j >= 0 and j < count and not is_nan(high[j]):
				var w := 1.0 / (1.0 + points[i].distance_squared_to(points[j]) / 9.0)
				sum += Vector2(high[j], soft[j]) * w
				weight += w
		top.append(maxf(sum.x / weight if weight > 0.0 else low[i] + 0.8, low[i] + 0.35))
		bank.append(sum.y / weight if weight > 0.0 else 0.0)
	lines.append({points = points, land = out, top = top, bank = bank, level = low})

## Gemessene Höhe so viele Meter hinter der Kante, NAN, wo dort schon das nächste Wasser liegt
static func _measured(p: Vector2, inland: Vector2, away: float, near: PackedFloat32Array, width: int) -> float:
	var sum := 0.0
	var count := 0
	for turn: float in [-0.4, 0.0, 0.4]:
		var q := p + inland.rotated(turn) * away
		if water(q.x, q.y) < -1.1:
			sum += Terrain._between(near, width, q.x, q.y)
			count += 1
	return sum / count if count else NAN

static func _shape(near: PackedFloat32Array, width: int, level: Dictionary) -> Array[PackedFloat32Array]:
	var land := near.duplicate()
	var away := PackedFloat32Array()  # Quadrat des Abstands zur nächsten Uferlinie
	away.resize(width * width)
	away.fill(INF)
	var place := PackedFloat32Array()  # welcher Punkt der Linien das ist, dahinter der Anteil bis zum nächsten
	place.resize(width * width)
	var top := PackedFloat32Array()
	var bank := PackedFloat32Array()
	var stand := PackedFloat32Array()
	for line in lines:
		var points: PackedVector2Array = line.points
		for i in points.size() - 1:
			var p := points[i]
			var way := points[i + 1] - p
			var square := maxf(way.length_squared(), 0.0001)
			var box := Rect2(p, Vector2.ZERO).expand(p + way).grow(REACH)
			var number := top.size() + i
			for y in range(maxi(ceili(box.position.y), 0), mini(floori(box.end.y) + 1, width)):
				for x in range(maxi(ceili(box.position.x), 0), mini(floori(box.end.x) + 1, width)):
					var q := Vector2(x, y) - p
					var t := clampf(q.dot(way) / square, 0.0, 0.999)
					var d := q.distance_squared_to(way * t)
					if d < away[y * width + x]:
						away[y * width + x] = d
						place[y * width + x] = number + t
		top.append_array(line.top)
		bank.append_array(line.bank)
		stand.append_array(line.level)
	for tile: Vector2i in _tiles:
		for y in range(tile.y * TILE, (tile.y + 1) * TILE):
			for x in range(tile.x * TILE, (tile.x + 1) * TILE):
				var at := y * width + x
				var under: float = near[at] - level.get(at, -INF)  # unter null: Hier misst das Raster das Bett
				if away[at] == INF:
					if under < 0.1:  # mitten in einem breiten Wasser
						land[at] = level[at] + 0.8
					continue
				var n := int(place[at])
				var t := place[at] - n
				land[at] = lerpf(top[n], top[n + 1], t)
				if water(x, y) < 0.0 and under > 0.1:
					var soft := lerpf(bank[n], bank[n + 1], t)
					land[at] = lerpf(land[at], near[at], smoothstep(lerpf(1.6, 0.3, soft), lerpf(4.4, 1.9, soft), sqrt(away[at])))
	var covered := _fill(land, near, away, width)
	for line in lines:  # die Platten liegen genau auf der Kante des Landes
		for i in line.points.size():
			line.top[i] = Terrain._between(land, width, line.points[i].x, line.points[i].y)
	var bed := land.duplicate()
	var currents := {}  # Punkt des Geländerasters -> Strömung, Tiefe, Schaum
	var current := func(node: int) -> Vector4:
		if not currents.has(node):
			currents[node] = _current(Vector2(node % width, node / width))
		return currents[node]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var number := {}  # Punkt des Geländerasters -> Ecke des Wasserspiegels
	for tile: Vector2i in _tiles:
		for y in range(tile.y * TILE, (tile.y + 1) * TILE):
			for x in range(tile.x * TILE, (tile.x + 1) * TILE):
				var at := y * width + x
				var d := water(x, y)
				var far := away[at] == INF  # mitten in einem breiten Becken
				if far and d <= 0.0:
					continue
				var n := int(place[at])
				var t := place[at] - n
				var stand_here: float = _level_at(Vector2(x, y), level, width) if far else lerpf(stand[n], stand[n + 1], t)
				if (covered.has(at) or maxf(maxf(d, water(x + 1, y)), maxf(water(x, y + 1), water(x + 1, y + 1))) > -0.15) and x < width - 1 and y < width - 1:
					var corners := PackedInt32Array()
					for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var node := (y + k.y) * width + x + k.x
						if not number.has(node):
							number[node] = number.size()
							var m := int(place[node])
							var runs: Vector4 = current.call(node)
							tool.set_uv(Vector2(runs.x, runs.y))
							tool.set_uv2(Vector2(runs.z, runs.w))
							tool.add_vertex(Vector3(x + k.x + City.AREA.position.x, lerpf(stand[m], stand[m + 1], place[node] - m) if away[node] < INF else level.get(node, stand_here), y + k.y + City.AREA.position.y))
						corners.append(number[node])
					for k: int in [0, 1, 2, 0, 2, 3]:
						tool.add_index(corners[k])
				if d > -UNDER:
					bed[at] = minf(land[at], stand_here - current.call(at).z)
					for cell: int in [0, 1, width, width + 1]:
						shore[maxi(at - cell, 0)] = 1
	surface = tool.commit()
	for line in lines:
		line.foot = PackedFloat32Array()
		for i in line.points.size():
			line.foot.append(line.level[i] - _current(line.points[i]).z)
	for mouth in mouths:
		mouth.foot = mouth.level - _current(mouth.at).z
	return [land, bed]

## Über einem überdeckten Kanal zeigt das Höhenmodell oft noch den Graben. Er wird von Seite zu Seite zugeschüttet und geglättet.
## Ergebnis: Zellen, in denen das Wasser hinter der Öffnung im Dunkeln weitergeht
static func _fill(land: PackedFloat32Array, near: PackedFloat32Array, away: PackedFloat32Array, width: int) -> Dictionary:
	const FAR := 12
	var covered := {}
	for mouth in mouths:
		var at: Vector2 = mouth.at
		var side := Vector2(-mouth.out.y, mouth.out.x)
		var half: float = mouth.wide / 2.0
		var high := Terrain._between(land, width, at.x, at.y)
		for y in range(maxi(int(at.y) - FAR, 0), mini(int(at.y) + FAR + 1, width - 1)):
			for x in range(maxi(int(at.x) - FAR, 0), mini(int(at.x) + FAR + 1, width - 1)):
				var i := y * width + x
				var q := Vector2(x, y) - at
				var along := q.dot(mouth.out)
				var across := q.dot(side)
				if along + 0.5 > -1.0 and along < 2.0 and absf(across) < half + 0.8:
					covered[i] = true
				if along < 0.0 or along > FAR or water(x, y) > 0.0:
					continue
				if absf(across) < half + 1.6:
					var middle: Vector2 = at + mouth.out * along
					var left := middle - side * (half + 2.2)
					var right := middle + side * (half + 2.2)
					var plain := lerpf(Terrain._between(near, width, left.x, left.y), Terrain._between(near, width, right.x, right.y), (across / (half + 2.2) + 1.0) / 2.0)
					land[i] = maxf(land[i], lerpf(high, maxf(near[i], lerpf(plain, near[i], smoothstep(8.0, FAR, along))), smoothstep(1.5, 6.0, along)))
		for turn in 2:
			var rough := land.duplicate()
			for y in range(maxi(int(at.y) - 8, 1), mini(int(at.y) + 9, width - 1)):
				for x in range(maxi(int(at.x) - 8, 1), mini(int(at.x) + 9, width - 1)):
					var i := y * width + x
					var weight := smoothstep(1.4, 2.4, sqrt(away[i])) * smoothstep(8.0, 6.0, at.distance_to(Vector2(x, y)))
					if weight > 0.0 and water(x, y) < 0.0:
						land[i] = lerpf(rough[i], (rough[i] * 4.0 + (rough[i - 1] + rough[i + 1] + rough[i - width] + rough[i + width]) * 2.0
								+ rough[i - width - 1] + rough[i - width + 1] + rough[i + width - 1] + rough[i + width + 1]) / 16.0, weight)
	return covered

# ---------------------------------------------------------------- Netze

const FACE := Color("958c7e")
const WET := Color("5f6350")  # dicht über dem Wasser ist der Stein dunkel und grün
const BAND := 0.12            # so weit über dem Wasserspiegel
const FOOT := 0.4             # so tief steht sie im Bett

static func build(city: City) -> void:
	var cells := {}  # Feld -> {mauer: SurfaceTool, faces: Kollision}
	for line in lines:
		_wall(cells, line)
	for mouth in mouths:
		if not is_nan(mouth.top):
			_mouth(cells, mouth)
	_floor(cells)
	for cell: Dictionary in cells.values():
		var part := MeshInstance3D.new()
		cell.mauer.index()
		part.mesh = cell.mauer.commit()
		if part.mesh.get_surface_count() > 0:
			part.mesh.surface_set_material(0, city.materials.Stein)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED  # das Gelände selbst wirft keinen
		city.add_child(part)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = ConcavePolygonShape3D.new()
		shape.shape.backface_collision = true
		shape.shape.set_faces(cell.faces)
		body.add_child(shape)
		part.add_child(body)

static func _cell(cells: Dictionary, p: Vector3) -> Dictionary:
	var key := Vector2i((Vector2(p.x, p.z) / City.CELL).floor())
	if not cells.has(key):
		cells[key] = {mauer = SurfaceTool.new(), faces = PackedVector3Array()}
		cells[key].mauer.begin(Mesh.PRIMITIVE_TRIANGLES)
	return cells[key]

## Boden zum Stehen: in jeder Zelle mit Bett der Teil, der an Land liegt
static func _floor(cells: Dictionary) -> void:
	var width := Terrain._width
	for tile: Vector2i in _tiles:
		for y in range(tile.y * TILE, (tile.y + 1) * TILE):
			for x in range(tile.x * TILE, (tile.x + 1) * TILE):
				if not shore[y * width + x]:
					continue
				var corners := PackedVector3Array()
				var depths := PackedFloat32Array()
				for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					corners.append(Vector3(x + k.x + City.AREA.position.x, Terrain._near[(y + k.y) * width + x + k.x], y + k.y + City.AREA.position.y))
					depths.append(water(x + k.x, y + k.y))
				var points := PackedVector3Array()
				for k in 4:
					var n := (k + 1) % 4
					if depths[k] <= 0.0:
						points.append(corners[k])
					if (depths[k] <= 0.0) != (depths[n] <= 0.0):
						points.append(corners[k].lerp(corners[n], depths[k] / (depths[k] - depths[n])))
				if points.is_empty():
					continue
				var cell := _cell(cells, points[0])
				for k in range(1, points.size() - 1):
					cell.faces.append_array([points[0], points[k], points[k + 1]])

## Mauer bis unter das Wasser, obenauf Platten mit kleinem Überstand
static func _wall(cells: Dictionary, line: Dictionary) -> void:
	const CAP := [Vector2(-0.05, -0.09), Vector2(-0.05, 0.05), Vector2(-0.035, 0.065), Vector2(0.28, 0.065), Vector2(0.28, -0.05)]  # Querschnitt: landeinwärts, hoch
	const STONE := Color("a8a093")
	var points: PackedVector2Array = line.points
	for i in points.size() - 1:
		var a := Vector3(points[i].x + City.AREA.position.x, line.top[i], points[i].y + City.AREA.position.y)
		var b := Vector3(points[i + 1].x + City.AREA.position.x, line.top[i + 1], points[i + 1].y + City.AREA.position.y)
		var out_a := Vector3(line.land[i].x, 0, line.land[i].y)
		var out_b := Vector3(line.land[i + 1].x, 0, line.land[i + 1].y)
		var side := Vector3(b.z - a.z, 0, a.x - b.x).normalized()  # zum Land
		var cell := _cell(cells, a)
		for k in CAP.size() - 1:
			var p: Vector2 = CAP[k]
			var q: Vector2 = CAP[k + 1]
			var normal := (side * (p.y - q.y) + Vector3.UP * (q.x - p.x)).normalized()
			_quad(cell.mauer, [a + out_a * p.x + Vector3.UP * p.y, b + out_b * p.x + Vector3.UP * p.y, b + out_b * q.x + Vector3.UP * q.y, a + out_a * q.x + Vector3.UP * q.y], normal, STONE)
		var foot_a := Vector3(a.x, line.foot[i] - FOOT, a.z)
		var foot_b := Vector3(b.x, line.foot[i + 1] - FOOT, b.z)
		cell.faces.append_array([foot_a, foot_b, b, foot_a, b, a])
		if _at_mouth((points[i] + points[i + 1]) / 2.0, Vector2(side.x, side.z), minf(line.top[i], line.top[i + 1])):
			continue
		var wet_a := Vector3(a.x, line.level[i] + BAND, a.z)
		var wet_b := Vector3(b.x, line.level[i + 1] + BAND, b.z)
		_quad(cell.mauer, [foot_a, foot_b, wet_b, wet_a], -side, WET)
		_quad(cell.mauer, [wet_a, wet_b, b, a], -side, FACE)

## Liegt dieses Stück der Mauer auf der Stirnwand eines Kanals? Dann merkt sie sich, wie hoch das Land hier ist.
static func _at_mouth(p: Vector2, out: Vector2, top: float) -> bool:
	for mouth in mouths:
		var q: Vector2 = p - mouth.at
		if q.length() < mouth.wide and absf(q.dot(mouth.out)) < 0.3 and out.dot(mouth.out) > 0.85:
			mouth.top = top if is_nan(mouth.top) else minf(top, mouth.top)
			return true
	return false

## Stirnwand mit Öffnung: Dahinter geht es gut einen Meter ins Dunkle
static func _mouth(cells: Dictionary, mouth: Dictionary) -> void:
	const DEEP := 1.3
	const DARK := Color("211e1a")
	const IRON := Color("3a3733")
	const PARTS := 8
	var ahead := Vector3(mouth.out.x, 0, mouth.out.y)
	var side := Vector3(-ahead.z, 0, ahead.x)
	var foot := Vector3(mouth.at.x + City.AREA.position.x, mouth.foot - FOOT, mouth.at.y + City.AREA.position.y)
	var tall: float = mouth.top - foot.y
	var under: float = mouth.level - foot.y  # so weit steht sie unter Wasser
	var wide: float = mouth.wide / 2.0 + 0.15
	var gap := maxf(wide - 0.45, 0.4)
	var high := minf(tall - 0.27, under + 1.2)  # Scheitel der Öffnung
	var rise := clampf((high - under - 0.4) * 0.6, 0.0, gap * 0.35)
	var tool: SurfaceTool = _cell(cells, foot).mauer
	var edge := func(x: float) -> Vector3:  # Oberkante: Dort liegen die Platten
		var p: Vector2 = mouth.at + Vector2(side.x, side.z) * x
		return Vector3(foot.x + side.x * x, Terrain._between(Terrain._near, Terrain._width, p.x, p.y), foot.z + side.z * x)
	for hand: float in [-1.0, 1.0]:
		var inner := foot + side * hand * gap
		var outer := foot + side * hand * wide
		var wet := Vector3.UP * (under + BAND)
		_quad(tool, [inner, outer, outer + wet, inner + wet], -ahead, WET)
		_quad(tool, [inner + wet, outer + wet, edge.call(hand * wide), edge.call(hand * gap)], -ahead, FACE)
		var jamb := foot + side * hand * gap
		_quad(tool, [jamb, jamb + ahead * DEEP, jamb + ahead * DEEP + Vector3.UP * (high - rise), jamb + Vector3.UP * (high - rise)], -side * hand, DARK)
	for k in PARTS:
		var x := lerpf(-1.0, 1.0, float(k) / PARTS)
		var y := lerpf(-1.0, 1.0, (k + 1.0) / PARTS)
		var a := foot + side * gap * x + Vector3.UP * (high - rise * x * x)
		var b := foot + side * gap * y + Vector3.UP * (high - rise * y * y)
		_quad(tool, [a, b, edge.call(gap * y), edge.call(gap * x)], -ahead, FACE)
		_quad(tool, [a, b, b + ahead * DEEP, a + ahead * DEEP], Vector3.DOWN, DARK)
		_quad(tool, [Vector3(a.x, foot.y, a.z) + ahead * DEEP, Vector3(b.x, foot.y, b.z) + ahead * DEEP, b + ahead * DEEP, a + ahead * DEEP], -ahead, Color("080706"))
	# Rechen: Er hält Treibgut und Schwimmer auf
	var bars := maxi(roundi(gap * 2.0 / 0.17), 3)
	for k in range(1, bars):
		var x := lerpf(-1.0, 1.0, float(k) / bars)
		var low := foot + side * gap * x - ahead * 0.06
		var up := Vector3.UP * (high - rise * x * x + 0.05)
		for face: Array in [[-ahead, side], [-side, -ahead], [side, ahead]]:
			var out: Vector3 = face[0] * 0.018
			var wide_by: Vector3 = face[1] * 0.018
			_quad(tool, [low + out - wide_by, low + out + wide_by, low + out + wide_by + up, low + out - wide_by + up], face[0], IRON)

static func _quad(tool: SurfaceTool, corners: Array, normal: Vector3, color: Color) -> void:
	var turned: bool = (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(normal) > 0.0  # Godot: Vorderseite im Uhrzeigersinn
	for k: int in [0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]:
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(corners[k])
