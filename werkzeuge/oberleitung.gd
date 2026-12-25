extends RefCounted
## Oberleitung der Straßenbahn: über jedem sichtbaren Gleis ein Fahrdraht, gehalten von Spanndrähten zwischen Hauswänden
## oder Masten. OpenStreetMap kennt nur einzelne Masten, darum werden die Standorte aus Gleisen, Häusern und Fahrbahnen
## hergeleitet. Fotos zeigen: In der Altstadt hängen die Drähte an den Fassaden, notfalls quer über den Platz, am Rathaus
## an diesem selbst. strassenraum.gd schreibt das Ergebnis weg.

const Streets := preload("res://werkzeuge/strassennetz.gd")
const WIRE := 5.55       # Höhe des Fahrdrahts über dem Gleis
const HANG := 0.45       # so viel höher läuft der Spanndraht
const SPAN := 27         # größter Abstand der Aufhängungen in Metern
const CLOSE := 6         # näher beieinander braucht es keine zwei
const SLACK := 0.25      # so weit darf der Draht neben der Gleismitte liegen
const OLD_TOWN := Rect2(-140, -560, 270, 830)   # hier gibt es kaum Masten
const SQUARE := Rect2(-70, -45, 105, 85)        # Rathausplatz, hier gar keine
const MAST_REACH := 15.0
const STATUES := [Vector2(-5.4, -9.9), Vector2(36.8, 190.4), Vector2(114.1, 433.5)]
const ARM := 6.5         # längster Ausleger, wenn es nur auf einer Seite Halt gibt
const ANGLES := [0.0, 0.17, -0.17, 0.35, -0.35, 0.52, -0.52]
const BIN := 8.0

class Track:
	var points := PackedVector2Array()  # ein Punkt je Meter
	var holds := {}                     # Punktnummer -> Spanner

class Spanner:
	var ends := [null, null]  # Anker auf beiden Seiten: Vector3 oder null
	var masts := [false, false]  # steht dort ein Mast?
	var middle := Vector2.ZERO
	var hangers := []         # [Stelle am Spanndraht, Stelle am Fahrdraht]

var _streets: Streets
var _tracks: Array[Track] = []
var _near := {}    # Feld -> [Gleis, Punktnummer]
var _walls := {}   # Feld -> [Anfang, Ende, Umriss der Wand]
var _roofs := {}   # Feld -> [Umriss, Normale, Abstand, Unterkante, Oberkante]
var _faces := {}   # Feld -> Dreiecke der fertigen Häuser
var _in_way := {}  # Feld -> [Baum, Laterne oder Mast, Abstand dazu]
var _masts := []   # Fußpunkte (Vector2)
var _tops := []    # Höhe der Mastspitzen
var _ray := [Vector2.INF, Vector2.ZERO, []]  # zuletzt gefragt: Standpunkt, Richtung, Abstände der Gleise darauf
var _loose := 0

## bare: Umrisse von Wahrzeichen, an denen keine Drähte hängen dürfen, weil Pfeiler vor den amtlichen Wänden stehen
## furniture, signals: Straßenmöbel und Ampelmasten, denen die Masten ausweichen
func build(streets: Streets, ways: Array[Dictionary], houses: Array, bare: Array[PackedVector2Array], furniture: Array, signals: Array) -> Dictionary:
	_streets = streets
	_lay_tracks(ways)
	_note_walls(houses, bare)
	var city: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/stadt/stadt.json"))
	for spot: Array in city.baeume + city.laternen:
		_in_way.get_or_add(_bin(Vector2(spot[0], -spot[1])), []).append([Vector2(spot[0], -spot[1]), 1.3])
	for mast: Array in signals:
		_in_way.get_or_add(_bin(Vector2(mast[1], -mast[2])), []).append([Vector2(mast[1], -mast[2]), 0.9])
	for piece: Array in furniture:
		var side := Vector2.RIGHT.rotated(-deg_to_rad(piece[3]))
		var half: float = maxf(Furniture.SIZES[piece[0]].x * piece[4] / 2.0 - 0.4, 0.0)
		for aside in [-half, 0.0, half] if half > 0.3 else [0.0]:
			var p: Vector2 = Vector2(piece[1], -piece[2]) + side * aside
			_in_way.get_or_add(_bin(p), []).append([p, 0.7 if half > 0.3 else 0.5])
	for lane in streets._lanes:  # an Einmündungen reichen sie über den Rand der Fahrbahn hinaus
		for p in lane.points:
			_in_way.get_or_add(_bin(p), []).append([p, 1.7])
	var spanners: Array[Spanner] = []
	for track in _tracks:
		_hold(track, spanners)
	var wires := []
	for track in _tracks:
		var wire := _wire(track)
		if wire.size() > 1:
			wires.append(wire)
	_join_ends(wires)
	var out := {fahrdraht = wires.map(_flat), spanndraht = [], aufhaengung = [], ausleger = [], masten = []}
	for spanner in spanners:
		_write(spanner, out)
	for i in _masts.size():
		var ground := Terrain.height(_masts[i].x, _masts[i].y)
		out.masten.append([snappedf(_masts[i].x, 0.01), snappedf(-_masts[i].y, 0.01), snappedf(ground, 0.01), snappedf(_tops[i] - ground, 0.01)])
	print("         %.1f km Fahrdraht, %d Spanndrähte, %d Ausleger, %d Masten, %d Stellen ohne Halt" % [_tracks.reduce(func(sum, track): return sum + track.points.size(), 0) / 1000.0, out.spanndraht.size(), out.ausleger.size() / 2, _masts.size(), _loose])
	return out

static func _bin(p: Vector2) -> Vector2i:
	return Vector2i((p / BIN).floor())

# ---------------------------------------------------------------- Gleise

## Gleisstücke zu langen Zügen verbinden. An Weichen geht es dort weiter, wo der Knick am kleinsten ist.
func _lay_tracks(ways: Array[Dictionary]) -> void:
	var open: Array[PackedVector2Array] = []
	for way in ways:
		var tags: Dictionary = way.tags
		if tags.get("railway") == "tram" and tags.get("tunnel", "no") == "no" and tags.get("covered", "no") == "no" and int(tags.get("layer", "0")) >= 0:
			open.append(way.line.duplicate())
	while _join(open):
		pass
	for line in open:
		var run := Track.new()
		for p in Streets._resample(line, 1.0):
			if City.AREA.grow(40.0).has_point(p):
				run.points.append(p)
			elif run.points.size() > 0:
				_keep(run)
				run = Track.new()
		_keep(run)
	_tracks.sort_custom(func(a, b): return a.points.size() > b.points.size())
	for n in _tracks.size():
		for i in _tracks[n].points.size():
			_near.get_or_add(_bin(_tracks[n].points[i]), []).append([_tracks[n], i])

func _keep(run: Track) -> void:
	if run.points.size() > 3:
		_tracks.append(run)

static func _join(open: Array[PackedVector2Array]) -> bool:
	var ends := {}
	for i in open.size():
		for e in [0, -1]:
			ends.get_or_add(Streets.key(open[i][e]), []).append([i, e])
	for list: Array in ends.values():
		var best := []
		var least := -0.8
		for a: Array in list:
			for b: Array in list:
				if a[0] < b[0]:
					var bend := _leaving(open[a[0]], a[1]).dot(_leaving(open[b[0]], b[1]))
					if bend < least:
						least = bend
						best = [a, b]
		if best:
			var first := open[best[0][0]]
			var second := open[best[1][0]]
			if best[0][1] == 0:
				first.reverse()
			if best[1][1] == -1:
				second.reverse()
			open[best[0][0]] = first + second.slice(1)
			open.remove_at(best[1][0])
			return true
	return false

static func _leaving(line: PackedVector2Array, e: int) -> Vector2:
	return (line[1] - line[0]).normalized() if e == 0 else (line[-2] - line[-1]).normalized()

func _off_track(p: Vector2) -> float:
	var least := INF
	var cell := _bin(p)
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			for spot: Array in _near.get(Vector2i(x, y), []):
				least = minf(least, spot[0].points[spot[1]].distance_to(p))
	return least

# ---------------------------------------------------------------- Hauswände

func _note_walls(houses: Array, bare: Array[PackedVector2Array]) -> void:
	var wanted := {}
	for cell: Vector2i in _near:
		var wide := ceili(_reach(Vector2(cell) * BIN) / BIN) + 1
		for x in range(cell.x - wide, cell.x + wide + 1):
			for y in range(cell.y - wide, cell.y + wide + 1):
				wanted[Vector2i(x, y)] = true
	for house in houses:
		for roof: Array in house.roofs:
			_note_roof(roof[0], wanted)
			if house.is_canopy():  # Vordächer haben auch eine Unterseite
				var below := PackedVector3Array()
				for p: Vector3 in roof[0]:
					below.append(p + Vector3.DOWN * 0.45)
				_note_roof(below, wanted)
		if house.is_canopy():  # an der Kante eines Bahnsteigdachs hält ein Draht auch
			var top: float = house.roofs[0][0][0].y
			for roof: Array in house.roofs:
				for p: Vector3 in roof[0]:
					top = minf(top, p.y)
			for plan: PackedVector2Array in house.plans:
				if wanted.has(_bin(plan[0])):
					for i in plan.size():
						_note_wall(plan[i], plan[(i + 1) % plan.size()], Vector2(top - 0.6, top + 0.2))
			continue
		if not house.is_building:
			continue
		var box := Rect2(house.walls[0][0][0].x, house.walls[0][0][0].z, 0.0, 0.0)
		for wall: Array in house.walls:
			for p: Vector3 in wall[0]:
				box = box.expand(Vector2(p.x, p.z))
		var holds := bare.all(func(plan): return not Geometry2D.is_point_in_polygon(box.get_center(), plan))
		for wall: Array in house.walls:
			var ring: PackedVector3Array = wall[0]
			if not wanted.has(_bin(Vector2(ring[0].x, ring[0].z))):
				continue
			var a := Vector2(ring[0].x, ring[0].z)
			var b := a
			for p in ring:
				if Vector2(p.x, p.z).distance_to(a) > b.distance_to(a):
					b = Vector2(p.x, p.z)
			for p in ring:  # jetzt noch das andere Ende
				if Vector2(p.x, p.z).distance_to(b) > a.distance_to(b):
					a = Vector2(p.x, p.z)
			_note_wall(a, b, ring if holds else null)
	for file in ResourceLoader.list_directory(Lod2Import.BAKED):  # nur dort gibt es die Erker, die amtlichen Wände kennen keine
		var scene: Node = (load(Lod2Import.BAKED + "/" + file) as PackedScene).instantiate()
		for part: MeshInstance3D in scene.get_children():
			var faces := part.mesh.get_faces()
			for i in range(0, faces.size(), 3):
				var cell := _bin(Vector2(faces[i].x, faces[i].z))
				if wanted.has(cell):
					_faces.get_or_add(cell, []).append(faces.slice(i, i + 3))
		scene.free()

## shape: Umriss der Wand, nur ihre Unter- und Oberkante oder null, wenn sie nichts halten darf
func _note_wall(a: Vector2, b: Vector2, shape: Variant) -> void:
	if a.distance_to(b) < 0.5:
		return
	var entry := [a, b, shape]
	var before := Vector2i.MAX
	for k in range(0, ceili(a.distance_to(b)) + 1):
		var cell := _bin(a.lerp(b, minf(k / a.distance_to(b), 1.0)))
		if cell != before:
			_walls.get_or_add(cell, []).append(entry)
		before = cell

func _note_roof(ring: PackedVector3Array, wanted: Dictionary) -> void:
	var flat := PackedVector2Array()
	var box := Rect2(ring[0].x, ring[0].z, 0.0, 0.0)
	for p in ring:
		flat.append(Vector2(p.x, p.z))
		box = box.expand(flat[-1])
	if not wanted.has(_bin(box.get_center())):
		return
	var normal := Lod2Import._normal_raw(ring).normalized()
	if absf(normal.y) < 0.05:
		return
	var heights := Array(ring).map(func(p): return p.y)
	var entry := [flat, normal, normal.dot(ring[0]), heights.min(), heights.max()]
	for x in range(_bin(box.position).x, _bin(box.end).x + 1):
		for y in range(_bin(box.position).y, _bin(box.end).y + 1):
			_roofs.get_or_add(Vector2i(x, y), []).append(entry)

## Über den Gleisen läuft ein Spanndraht waagerecht. Hier, über dem letzten auf dem Weg von p nach to, steigt er an.
func _start(p: Vector2, to: Vector2) -> Vector3:
	var way := p.direction_to(to)
	if p != _ray[0] or not way.is_equal_approx(_ray[1]):  # in dieselbe Richtung wird oft hintereinander gefragt
		_ray = [p, way, _crossing(p, p + way * _reach(p)).map(func(spot): return spot[2].distance_to(p))]
	var last := 0.0
	for away: float in _ray[2]:
		if away < p.distance_to(to):
			last = maxf(last, away)
	return Terrain.on(p.x + way.x * last, p.y + way.y * last, WIRE + HANG)

## Höhe eines Ankers, bei dem der Draht weder zu flach noch zu steil liegt
func _anchor(p: Vector2, to: Vector2) -> float:
	var from := _start(p, to)
	return from.y + _rise(Vector2(from.x, from.z).distance_to(to))

## Führt ein Spanndraht vom Gleis an der Stelle p bis zu diesem Anker durch ein Dach oder knapp darüber hinweg?
func _is_barred(p: Vector2, end: Vector3) -> bool:
	var from := _start(p, Vector2(end.x, end.z))
	var over := Terrain.on(p.x, p.y, WIRE + HANG)
	for low in [Vector3.ZERO, Vector3.DOWN * 1.4]:
		if _pierces(over + low, from + low) or _pierces(from + low, end + low):
			return true
	return false

## Alle Gleise zwischen zwei Punkten: [Gleis, Punktnummer, Stelle]
func _crossing(from: Vector2, to: Vector2) -> Array:
	var out := []
	var seen := {}
	var way := from.direction_to(to)
	for k in range(0, int(from.distance_to(to) / 4.0) + 2):
		var cell := _bin(from.move_toward(to, k * 4.0))
		for x in range(cell.x - 1, cell.x + 2):
			for y in range(cell.y - 1, cell.y + 2):
				if seen.has(Vector2i(x, y)):
					continue
				seen[Vector2i(x, y)] = true
				for spot: Array in _near.get(Vector2i(x, y), []):
					var points: PackedVector2Array = spot[0].points
					var n: int = spot[1]
					if n + 1 >= points.size() or absf(way.cross(Streets._tangent(points, n))) < 0.7:
						continue
					var hit = Geometry2D.segment_intersects_segment(from, to, points[n], points[n + 1])
					if hit != null:
						out.append([spot[0], n, hit])
	return out

## Stößt die Strecke durch ein Dach?
func _pierces(a: Vector3, b: Vector3) -> bool:
	var from := Vector2(a.x, a.z)
	var to := Vector2(b.x, b.z)
	var low := minf(a.y, b.y)
	var high := maxf(a.y, b.y)
	var before := Vector2i.MAX
	for k in int(from.distance_to(to)) + 1:
		var cell := _bin(from.move_toward(to, k))
		if cell == before:
			continue
		before = cell
		for roof: Array in _roofs.get(cell, []):
			if roof[3] > high or roof[4] < low:
				continue
			var u: float = roof[1].dot(a) - roof[2]
			var v: float = roof[1].dot(b) - roof[2]
			if (u > 0.0) != (v > 0.0):
				var at := a.lerp(b, u / (u - v))
				if Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), roof[0]):
					return true
	return false

## So weit darf ein Anker vom Gleis entfernt sein
static func _reach(p: Vector2) -> float:
	return 85.0 if SQUARE.has_point(p) else 45.0 if OLD_TOWN.has_point(p) else 20.0

## Höhe eines Ankers über dem Spanndraht am Gleis
static func _rise(away: float) -> float:
	return 0.35 + 0.16 * minf(away, 30.0) + 0.05 * maxf(away - 30.0, 0.0)

## Erste Hauswand in dieser Richtung, über die der Draht nicht hinweggeht: [Abstand, Höhe des Ankers oder -INF, wenn dort keiner hält]
func _wall(p: Vector2, way: Vector2, level: float) -> Array:
	var reach := _reach(p)
	var best := [INF, -INF]
	var before := Vector2i.MAX
	for k in int(reach):
		var cell := _bin(p + way * k)
		if cell == before:
			continue
		if best[0] < k - BIN:
			break
		before = cell
		for wall: Array in _walls.get(cell, []):
			var hit = Geometry2D.segment_intersects_segment(p, p + way * reach, wall[0], wall[1])
			if hit != null and hit.distance_to(p) < best[0]:
				var away: float = hit.distance_to(p)
				var tall := _extent(wall, hit)
				if tall.y < level + 0.35 + 0.05 * away:
					continue  # niedrig genug, der Draht geht darüber
				var square := absf(way.dot((wall[1] - wall[0]).normalized())) < 0.8  # nicht zu schräg
				var inside: bool = minf(hit.distance_to(wall[0]), hit.distance_to(wall[1])) > 0.3
				var height := minf(_anchor(p, hit), tall.y - 0.5)
				if wall[2] is Vector2 and tall.x > height:
					continue  # unter dem Bahnsteigdach hindurch
				best = [away, height if square and inside and tall.x < height + 0.05 and height > level + (0.05 if wall[2] is Vector2 else 0.3) else -INF]
	if best[1] > -INF:
		var end: Vector2 = p + way * (best[0] - 0.25)
		if _is_barred(p, Vector3(end.x, best[1], end.y)) or _meets_bay(p, p + way * best[0], best[1]):
			best[1] = -INF
	if best[1] > -INF:
		for statue: Vector2 in STATUES:
			if Geometry2D.get_closest_point_to_segment(statue, p, p + way * best[0]).distance_to(statue) < 3.0:
				best[1] = -INF
	return best

## Ragt dem Draht vor diesem Anker etwas entgegen, das mehr als einen halben Meter vor der Wand steht?
func _meets_bay(p: Vector2, hook: Vector2, height: float) -> bool:
	var end := Vector3(hook.x, height, hook.y)
	var from := end.move_toward(_start(p, hook), 2.5)
	end = end.move_toward(from, 0.5)
	var cell := _bin(hook)
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			for face: PackedVector3Array in _faces.get(Vector2i(x, y), []):
				if Geometry3D.segment_intersects_triangle(from, end, face[0], face[1], face[2]) != null:
					return true
	return false

## Unterkante und Oberkante der Wand an dieser Stelle
static func _extent(wall: Array, at: Vector2) -> Vector2:
	if wall[2] is Vector2:
		return wall[2]
	if wall[2] == null:
		return Vector2(INF, INF)
	var low := INF
	var high := -INF
	var axis: Vector2 = (wall[1] - wall[0]).normalized()
	var u: float = (at - wall[0]).dot(axis)
	var ring: PackedVector3Array = wall[2]
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var ua: float = (Vector2(a.x, a.z) - wall[0]).dot(axis)
		var ub: float = (Vector2(b.x, b.z) - wall[0]).dot(axis)
		if (ua <= u) != (ub <= u):
			var y := lerpf(a.y, b.y, (u - ua) / (ub - ua))
			low = minf(low, y)
			high = maxf(high, y)
	return Vector2(low, high)

# ---------------------------------------------------------------- Aufhängung

## Aufhängungen entlang eines Gleises verteilen. Wo schon ein Spanndraht des Nachbargleises kreuzt, wird er mitbenutzt.
func _hold(track: Track, spanners: Array[Spanner]) -> void:
	var last := track.points.size() - 1
	var here := 0
	while here < last:
		var far := here + 1
		while far < mini(here + SPAN, last) and _straight(track, here, far + 1):
			far += 1
		var shared := -1
		for i in range(mini(far, last - 1), here + mini(CLOSE, far - here) - 1, -1):
			if track.holds.has(i):
				shared = i
				break
		if shared > 0 and (shared - here > (far - here) * 0.55 or far >= last):
			here = shared
			continue
		if far >= last:
			break
		var best: Spanner = null
		var least := INF
		var spot := far
		for i in range(far, here + maxi(int((far - here) * 0.6), mini(CLOSE, far - here)) - 1, -2):
			var found := _span_at(track, i)
			if found[0] + (far - i) * 0.35 < least:
				least = found[0] + (far - i) * 0.35
				best = found[1]
				spot = i
		if best:
			for side in 2:
				_settle(best, side)
			spanners.append(best)
			_cross(best, track, spot)
		elif shared > 0:
			spot = shared
		else:
			track.holds[spot] = null
			_loose += 1
		here = spot
	for i: int in track.holds.keys():
		if i < 2 or i > last - 2:
			track.holds.erase(i)

## Bleibt der gerade Draht zwischen diesen Punkten nah genug am Gleis?
static func _straight(track: Track, a: int, b: int) -> bool:
	var from := Vector3(track.points[a].x, Terrain.height(track.points[a].x, track.points[a].y), track.points[a].y)
	var to := Vector3(track.points[b].x, Terrain.height(track.points[b].x, track.points[b].y), track.points[b].y)
	for i in range(a + 1, b, 2):
		var p := track.points[i]
		var q := from.lerp(to, float(i - a) / (b - a))
		if Vector2(q.x, q.z).distance_to(p) > 2.0 * SLACK or absf(Terrain.height(p.x, p.y) - q.y) > 0.3:
			return false
	return true

## Bester Spanndraht an dieser Stelle: [Aufwand, Spanner], ohne Halt [INF, null]
func _span_at(track: Track, i: int) -> Array:
	var p := track.points[i]
	var side := Streets._right(Streets._tangent(track.points, i))
	var level := Terrain.height(p.x, p.y) + WIRE + HANG
	var effort := INF if SQUARE.has_point(p) else 14.0 if OLD_TOWN.has_point(p) else 5.0  # für einen Mast
	var choice := [[INF, null, 0.0, false], [INF, null, 0.0, false]]
	for s in 2:
		for angle: float in ANGLES:
			var way := (side * (s * 2.0 - 1.0)).rotated(angle * (s * 2.0 - 1.0))
			var wall := _wall(p, way, level)
			var cost := absf(angle) * 4.0
			if wall[1] > -INF and wall[0] > 1.6 and wall[0] * 0.35 + cost < choice[s][0]:
				var at: Vector2 = p + way * wall[0]
				choice[s] = [wall[0] * 0.35 + cost, Vector3(at.x, wall[1], at.y), angle, false]
			if effort + 0.7 + cost > choice[s][0]:
				continue
			var away := _mast(p, way, wall[0] - 0.7)
			if away > 0.0 and effort + away * 0.35 + cost < choice[s][0]:
				var at := p + way * away
				choice[s] = [effort + away * 0.35 + cost, Vector3(at.x, _anchor(p, at), at.y), angle, true]
		for mast: Vector2 in _masts:
			var away := mast.distance_to(p)
			if away > 1.8 and away < MAST_REACH and (mast - p).dot(side * (s * 2.0 - 1.0)) > away * 0.8 and 1.5 + away * 0.35 < choice[s][0]:
				var end := Vector3(mast.x, _anchor(p, mast), mast.y)
				if not _is_barred(p, end):
					choice[s] = [1.5 + away * 0.35, end, 0.0, true]
	var out := Spanner.new()
	out.middle = p
	out.ends = [choice[0][1], choice[1][1]]
	out.masts = [choice[0][3], choice[1][3]]
	if choice[0][1] and choice[1][1]:
		return [choice[0][0] + choice[1][0] + absf(choice[0][2] - choice[1][2]) * 3.0, out]
	for s in 2:  # nur auf einer Seite: Ausleger
		if choice[s][1] and Vector2(choice[s][1].x, choice[s][1].z).distance_to(p) < ARM:
			return [choice[s][0] + 7.0, out]
	return [INF, null]

## Abstand der ersten Stelle, an der ein Mast stehen kann: nicht auf der Fahrbahn oder am Gleis, frei von Häusern und Bäumen
func _mast(p: Vector2, way: Vector2, reach: float) -> float:
	var level := Terrain.height(p.x, p.y)
	var away := 1.9
	while away < minf(reach, MAST_REACH):
		var q := p + way * away
		if _streets._is_house.call(q):
			return -1.0
		var foot := Terrain.on(q.x, q.y)
		if absf(foot.y - level) < 1.6 and _is_free(q) and _off_track(q) > 1.85:
			var tip := Vector3(q.x, _anchor(p, q), q.y)
			if not _pierces(foot, tip + Vector3.UP * 0.5) and not _is_barred(p, tip):
				return away
		away += 0.3
	return -1.0

func _is_free(q: Vector2) -> bool:
	for x in [-0.6, 0.6]:
		for y in [-0.6, 0.6]:
			if _streets._is_house.call(q + Vector2(x, y)) or absf(Terrain.height(q.x + x, q.y + y) - Terrain.height(q.x, q.y)) > 0.3:
				return false
			if _streets._road_at(q + Vector2(x, y) * 0.4) > -0.3 or _streets._rail_at(q + Vector2(x, y) * 0.4) < 1.7:
				return false
	var cell := _bin(q)
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			for spot: Array in _in_way.get(Vector2i(x, y), []):
				if spot[0].distance_to(q) < spot[1]:
					return false
	return true

## Mast aufstellen oder einen vorhandenen verlängern
func _settle(spanner: Spanner, s: int) -> void:
	if not spanner.masts[s]:
		return
	var at := Vector2(spanner.ends[s].x, spanner.ends[s].z)
	for i in _masts.size():
		if _masts[i].distance_to(at) < 0.1:
			_tops[i] = maxf(_tops[i], spanner.ends[s].y + 0.3)
			return
	_masts.append(at)
	_tops.append(spanner.ends[s].y + 0.3)
	_in_way.get_or_add(_bin(at), []).append([at, 2.5])

## Der Spanndraht hält auch alle anderen Gleise, über die er führt
func _cross(spanner: Spanner, track: Track, i: int) -> void:
	track.holds[i] = spanner
	for end in spanner.ends:
		if end != null:
			for spot: Array in _crossing(spanner.middle, Vector2(end.x, end.z)):
				if spot[0] != track and not spot[0].holds.has(spot[1]):
					spot[0].holds[spot[1]] = spanner

# ---------------------------------------------------------------- Drähte

## Verlauf des Fahrdrahts. In Kurven hängt er außen, auf Geraden im Zickzack, damit er den Bügel gleichmäßig abnutzt.
func _wire(track: Track) -> PackedVector3Array:
	var last := track.points.size() - 1
	var stops := track.holds.keys()
	stops.sort()
	stops = [0] + stops + [last]
	var out := PackedVector3Array()
	for k in stops.size():
		var i: int = stops[k]
		var p := track.points[i]
		var side := Streets._right(Streets._tangent(track.points, i))
		var bend := 0.0
		for other in [k - 1, k + 1]:
			if other >= 0 and other < stops.size():
				var half: int = (i + stops[other]) / 2
				bend += (track.points[half] - (p + track.points[stops[other]]) / 2.0).dot(side) / 4.0
		var aside := clampf(bend, -SLACK, SLACK) if absf(bend) > 0.04 else 0.18 * (1.0 if k % 2 else -1.0)
		if k == 0 or k == stops.size() - 1:
			aside = 0.0
		var at := p + side * aside
		var hold := Vector3(at.x, Terrain.height(p.x, p.y) + WIRE, at.y)
		out.append(hold)
		if track.holds.get(i) != null:
			track.holds[i].hangers.append([Vector3(at.x, hold.y + HANG, at.y), hold])
	return out

## Beginnt ein Draht an einer Weiche, liegt sein Ende am Draht des anderen Gleises
static func _join_ends(wires: Array) -> void:
	for wire: PackedVector3Array in wires.duplicate():
		var n := wires.find(wire)
		for e in [0, wire.size() - 1]:
			var best := wire[e]
			var least := 1.2
			for other: PackedVector3Array in wires:
				if other == wire:
					continue
				for i in other.size() - 1:
					var q := Geometry3D.get_closest_point_to_segment(wire[e], other[i], other[i + 1])
					if q.distance_to(wire[e]) < least:
						least = q.distance_to(wire[e])
						best = q
			wire[e] = best
		wires[n] = wire

func _write(spanner: Spanner, out: Dictionary) -> void:
	if spanner.hangers.is_empty():
		return
	for hanger: Array in spanner.hangers:
		out.aufhaengung.append(_flat(PackedVector3Array(hanger)))
	if spanner.ends[0] != null and spanner.ends[1] != null:
		var from: Vector3 = spanner.ends[0]
		var line := [from]
		var inner := spanner.hangers.map(func(hanger): return hanger[0])
		inner.sort_custom(func(a, b): return a.distance_to(from) < b.distance_to(from))
		line.append_array(inner)
		line.append(spanner.ends[1])
		out.spanndraht.append(_flat(PackedVector3Array(line)))
		return
	# Ausleger: ein Rohr zum Fahrdraht und eine Strebe, die es vom Mast aus hält
	var end: Vector3 = spanner.ends[0] if spanner.ends[0] != null else spanner.ends[1]
	var tip: Vector3 = spanner.hangers[0][0]
	for hanger: Array in spanner.hangers:
		if hanger[0].distance_to(end) > tip.distance_to(end):
			tip = hanger[0]
	var root := Vector3(end.x, tip.y + 0.05, end.z)
	out.ausleger.append(_flat(PackedVector3Array([root, tip])))
	out.ausleger.append(_flat(PackedVector3Array([Vector3(end.x, end.y + 0.2, end.z), root.lerp(tip, 0.75)])))

static func _flat(line: PackedVector3Array) -> Array:
	var out := []
	for p in line:
		out.append_array([snappedf(p.x, 0.01), snappedf(-p.z, 0.01), snappedf(p.y, 0.01)])
	return out
