extends RefCounted
## Leitet aus den Ampeln in OpenStreetMap die Signalanlagen ab: wer wo hält, wer zusammen Grün haben darf und wo die Masten
## stehen. Aufgerufen von strassenraum.gd nach den Fahrspuren, vor Markierungen, Möbeln und Oberleitung. Schreibt
## assets/stadt/ampeln.json, je Zeile eine Anlage:
##
## ort: [Ost, Nord]
## gruppen: Alles, was gemeinsam schaltet. Eine Zufahrt hat halte: [[Fahrspur, Meter der Haltlinie], ...], ein Überweg hat
##   von und nach: die beiden Bordsteinpunkte. Dazu bei beiden:
##   gegen: Nummern der Gruppen, die nicht gleichzeitig Grün haben dürfen. Linksabbieger lassen den Gegenverkehr durch,
##     Abbieger die Fußgänger neben ihnen, solche Paare vertragen sich.
##   gleise: [[Ost, Nord], ...], dort kreuzt der Weg eine Straßenbahn
##   mit: [Ost, Nord], wenn eine Bahn hinter den wartenden Autos steht: So weit fährt sie auf derselben Spur. Sonst leer.
##   warten: [[Bogen, Meter], ...], so weit fährt ein Linksabbieger in die Kreuzung und lässt dort den Gegenverkehr durch
##   masten: [[Modell in moebel.glb, Ost, Nord, Blickrichtung in Grad], ...]
## phasen: [[Nummern der Gruppen mit Grün], ...], die erste ist die Grundstellung

const Streets := preload("res://werkzeuge/strassennetz.gd")
const OUT := "res://assets/stadt/ampeln.json"
const BEFORE := Streets.CROSSING + 1.2  # so weit vor der Mitte eines Überwegs hält man
const ISLAND := 1.8   # auf einer Insel dieser Breite wartet man noch einmal
const HOLD := 20.0    # ein Überweg so dicht hinter einer Ampelkreuzung braucht keine eigene Haltlinie
const FAR := 40.0     # so weit nach der Haltlinie gehört eine Kreuzung noch zu dieser Ampel
const AWAY := 24.0    # so weit in die Ausfahrt hinein zählt der Weg
const QUEUE := 40.0   # so lang ist der Rückstau, mit dem man rechnet
const TURN := Traffic.TURN
const FACING := -0.5   # Zufahrten, die in einem Winkel von mindestens 120 Grad zueinander stehen, sind Gegenrichtungen
const TIGHT := 2.1    # näher kommen sich zwei Wege nicht, ohne dass die Autos aneinanderstoßen
const WALLS := [0.9, 0.45, 0.2]  # Abstand eines Masts zur Hauswand, zur Not ist es weniger
const ASIDE := 5.2    # weiter neben seinem Fahrstreifen sieht man ein Licht von der Haltlinie aus kaum noch
const ARMS := {0.0: "Ampelmast", 3.6: "Ampelausleger", 7.0: "Ampelausleger_lang"}  # so weit über der Fahrbahn hängt das äußerste Licht

class Walk:
	var a := Vector2.ZERO  # Bordstein auf beiden Seiten
	var b := Vector2.ZERO
	var over_track := false  # führt nur über Gleise

class Approach:
	var road: Streets.Road
	var ahead := Vector2.ZERO
	var at := Vector2.ZERO
	var halts := []   # [Fahrspur, Meter, Punkt]
	var paths := []   # [Punkte ab der Haltlinie, Winkel des Bogens, Bogen, Meter bis dorthin]

var _streets: Streets
var _under: Callable  # Fahrbahn an einer Stelle, siehe strassenraum.gd
var _before := {}     # Spur -> Spuren, die auf sie führen
var _walks: Array[Walk] = []
var _approaches: Array[Approach] = []
var _feet := {}       # Feld von 4 m -> Punkte auf Fußwegen, dort steht kein Mast
var _masts := []      # alle bisherigen
var _missing := []

## Gibt die Haltlinien, siehe _halt_line, und die Masten zurück
func build(streets: Streets, ways: Array[Dictionary], nodes: Array[Dictionary], under: Callable) -> Dictionary:
	_streets = streets
	_under = under
	for lane in streets._lanes:
		for onward in lane.next:
			_before.get_or_add(onward, []).append(lane)
			if onward.knot < 0 and onward.road == null:  # Verbindung zweier Straßenstücke
				onward.road = lane.road
	_find_walks(ways, nodes)
	_find_approaches()
	var rows := []
	var lines := []
	var phases := []
	var groups := []
	for plant in _plants():
		var row := _plan(plant)
		if row.gruppen.all(func(g): return g.gegen.is_empty() and g.gleise.is_empty()):
			continue  # niemand kreuzt, da gäbe es nichts zu regeln
		for i in plant.size():
			row.gruppen[i].masten = _masts_for_cars(plant[i]) if plant[i] is Approach else _masts_for_feet(plant[i])
		rows.append(JSON.stringify(row))
		phases.append(row.phasen.size())
		groups.append_array(row.gruppen)
		lines.append_array(plant.filter(func(g): return g is Approach).map(_halt_line))
	FileAccess.open(OUT, FileAccess.WRITE).store_string("[\n" + ",\n".join(rows) + "\n]\n")
	print("         %d Ampelanlagen mit %d Zufahrten und %d Überwegen, %s Phasen, %d Ampelmasten, kein Platz bei %s" % [rows.size(), groups.filter(func(g): return g.has("halte")).size(), groups.filter(func(g): return g.has("von")).size(), range(1, 7).map(func(n): return "%d×%d" % [phases.count(n), n]), _masts.size(), _missing])
	return {haltlinien = lines.filter(func(line): return not line.is_empty()), masten = _masts}

# ---------------------------------------------------------------- Überwege

func _find_walks(ways: Array[Dictionary], nodes: Array[Dictionary]) -> void:
	var feet := {}  # Punkt -> Richtung des Fußwegs
	for way in ways:
		if way.tags.get("highway") in ["footway", "pedestrian", "path", "living_street"]:
			for i in way.line.size():
				feet[Streets.key(way.line[i])] = Streets._tangent(way.line, i)
			for p in Streets._resample(way.line, 1.0):
				_feet.get_or_add(Vector2i((p / 4.0).floor()), []).append(p)
	# Zuerst die Überwege, über die ein Fußweg führt. An den übrigen quert man im rechten Winkel, wenn nicht gleich daneben
	# schon einer liegt.
	var spots := nodes.filter(func(n): return n.tags.get("crossing") == "traffic_signals" and City.AREA.grow(-12.0).has_point(n.at))
	var sure := spots.filter(func(n): return feet.has(Streets.key(n.at)))
	for node in sure + spots.filter(func(n): return n not in sure):
		var at: Vector2 = node.at
		var road: Array = _under.call(at)
		var walk := Walk.new()
		var over: Vector2 = feet.get(Streets.key(at), Vector2.ZERO)
		if over == Vector2.ZERO:
			if road.is_empty() or _walks.any(func(w): return Geometry2D.get_closest_point_to_segment(at, w.a, w.b).distance_to(at) < 8.0):
				continue
			over = Streets._right(road[1])
		if road.is_empty() or _streets._road_at(at) < 0.0:
			if _streets._rail_at(at) > 1.0:
				continue
			walk.over_track = true
			walk.a = at - over * _beside_track(at, -over)
			walk.b = at + over * _beside_track(at, over)
		else:
			var along: Vector2 = road[1]
			if absf(over.cross(along)) < 0.6:
				over = Streets._right(along)
			walk.a = at - over * _streets._curb(at, -over, along, road[2])
			walk.b = at + over * _streets._curb(at, over, along, road[2])
		if walk.a.distance_to(walk.b) > 2.0 and walk.a.distance_to(walk.b) < 26.0:
			_walks.append(walk)
	var i := 0
	while i < _walks.size():  # Mehrere Punkte auf derselben Fahrbahn sind ein Überweg
		var joined := false
		for other in _walks:
			if other != _walks[i] and _gap(_walks[i], other) < 14.0 and not _has_island(_walks[i], other):
				var along := (other.b - other.a).normalized()
				var ends := [_walks[i].a, _walks[i].b, other.a, other.b]
				ends.sort_custom(func(p, q): return p.dot(along) < q.dot(along))
				other.a = ends[0]
				other.b = ends[-1]
				other.over_track = other.over_track and _walks[i].over_track
				joined = true
				break
		if joined:
			_walks.remove_at(i)
			i = 0
		else:
			i += 1
	for walk in _walks:
		var out := (walk.b - walk.a).normalized()
		walk.a = _to_curb(walk.a, -out)
		walk.b = _to_curb(walk.b, out)
		for back in 5:  # Platz für die Wartenden
			for p: Vector2 in [walk.a - out * back * 0.6, walk.b + out * back * 0.6]:
				_feet.get_or_add(Vector2i((p / 4.0).floor()), []).append(p)

## Endet ein Überweg noch auf der Fahrbahn, etwa neben einem Parkstreifen, dann weiter bis zum Bordstein oder zur Hauswand
func _to_curb(from: Vector2, out: Vector2) -> Vector2:
	for k in 45:
		var p := from + out * k * 0.2
		if _streets._is_house.call(p) or _streets._road_at(p) < 0.0 and _streets._rail_at(p) > 1.7:
			return p
	return from

## Liegt zwischen zwei Teilen eines Überwegs eine Insel, auf der man stehen kann?
func _has_island(v: Walk, w: Walk) -> bool:
	var ends := [v.a, v.b, w.a, w.b]
	var along := (w.b - w.a).normalized()
	ends.sort_custom(func(p, q): return p.dot(along) < q.dot(along))
	var solid := 0.0
	for p in Streets._resample(PackedVector2Array([ends[1], ends[2]]), 0.2):
		solid = solid + 0.2 if _streets._road_at(p) < 0.0 and _streets._rail_at(p) > 1.7 else 0.0
		if solid > ISLAND - 0.4:
			return true
	return false

func _beside_track(at: Vector2, out: Vector2) -> float:
	var far := 0.0
	while far < 9.0 and _streets._rail_at(at + out * far) < 1.7:
		far += 0.2
	return far

## Lücke zwischen zwei Überwegen in einer Linie, INF, wenn sie nebeneinander oder quer liegen
static func _gap(v: Walk, w: Walk) -> float:
	var along := (w.b - w.a).normalized()
	if absf((v.b - v.a).normalized().cross(along)) > 0.45 or absf(((v.a + v.b) / 2.0 - w.a).cross(along)) > 2.6:
		return INF
	var from := minf((v.a - w.a).dot(along), (v.b - w.a).dot(along))
	var to := maxf((v.a - w.a).dot(along), (v.b - w.a).dot(along))
	return maxf(from - w.a.distance_to(w.b), -to)

# ---------------------------------------------------------------- Zufahrten

## Punkt so viele Meter nach dem Anfang einer Linie, die alle gleich lange Stücke hat
static func _on(points: PackedVector2Array, metre: float) -> Vector2:
	var step := Streets._length(points) / (points.size() - 1)
	var k := clampi(int(metre / step), 0, points.size() - 2)
	return points[k].lerp(points[k + 1], clampf(metre / step - k, 0.0, 1.0))

## Meter entlang der Linie bis zu der Stelle, die at am nächsten liegt, und ihr Abstand
static func _project(points: PackedVector2Array, at: Vector2) -> Vector2:
	var step := Streets._length(points) / (points.size() - 1)
	var best := Vector2(0.0, INF)
	for i in points.size() - 1:
		var p := Geometry2D.get_closest_point_to_segment(at, points[i], points[i + 1])
		if p.distance_to(at) < best.y:
			best = Vector2(i * step + points[i].distance_to(p), p.distance_to(at))
	return best

## Wo eine Linie über Überwege führt: [Meter, Überweg]
func _cuts(points: PackedVector2Array) -> Array:
	var step := Streets._length(points) / maxi(points.size() - 1, 1)
	var out := []
	for walk in _walks:
		if walk.over_track:
			continue
		var middle := (walk.a + walk.b) / 2.0
		for i in points.size() - 1:
			if points[i].distance_squared_to(middle) < 600.0:
				var hit = Geometry2D.segment_intersects_segment(points[i], points[i + 1], walk.a, walk.b)
				if hit != null:
					out.append([i * step + points[i].distance_to(hit), walk])
					break
	return out

func _find_approaches() -> void:
	var lights := {}  # Straße -> [Punkt, Fahrtrichtung, für die er gilt, oder null] der Ampeln für Autos
	for road in _streets._roads:
		for p in road.line:
			var halt: Array = _streets._halts.get(Streets.key(p), [])
			if halt and halt[1] and not halt[0]:
				lights.get_or_add(road, []).append([p, halt[2]])
	var lit := {}    # Kreuzungen, an deren Zufahrten eine Ampel steht
	var there := {}  # Spur -> Kreuzung, von der sie kommt
	for lane in _streets._lanes:
		if lane.knot < 0 and _ends_lit(lane):
			for arc in lane.next:
				lit[arc.knot] = arc.knot >= 0
		elif lane.knot >= 0 and lane.next:
			there[lane.next[0]] = lane.knot
	var early := []  # Spuren, auf denen man schon vor dem Überweg hält und nicht erst am Ende
	for lane in _streets._lanes:
		if lane.knot >= 0 or lane.exit or lane.points.size() < 2:
			continue
		var length := Streets._length(lane.points)
		var cuts := _cuts(lane.points)
		var halts := []
		for cut: Array in cuts:
			if cut[0] > HOLD or not lit.get(there.get(lane, -1), false):
				halts.append(cut[0] - BEFORE)
		for light: Array in lights.get(lane.road, []):
			var spot := _project(lane.points, light[0])
			var ahead := Streets._tangent(lane.points, clampi(roundi(spot.x / Streets.STEP), 0, lane.points.size() - 1))
			if light[1].dot(ahead) < -0.1 or spot.y > 9.0 or spot.x < 3.0 or spot.x > length - 1.0:
				continue
			if light[1] == Vector2.ZERO and not lane.road.oneway and length - spot.x > 25.0 and not cuts.any(func(c): return c[0] > spot.x and c[0] < spot.x + 15.0):
				continue  # gilt der anderen Richtung
			if not cuts.any(func(c): return c[0] > spot.x - 3.0 and c[0] < spot.x + 15.0) and not (_ends_lit(lane) and length - spot.x < 25.0):
				halts.append(spot.x)
		if _ends_lit(lane):
			# War das Stück zu kurz, um die Spur vor dem Überweg enden zu lassen, dann hält man eben früher
			var beyond := _cuts(PackedVector2Array([lane.points[-1], lane.points[-1] + Streets._tangent(lane.points, lane.points.size() - 1) * BEFORE]))
			var stop: float = beyond.map(func(c): return length + c[0] - BEFORE).min() if beyond else length
			halts.append(stop if stop < length - 0.5 else length)
			if halts.any(func(m): return m < length and m > length - 25.0):
				early.append(lane)
		halts.sort()
		var last := -INF
		for metre: float in halts:
			if metre - last > 25.0:
				_enter(lane, metre)
			last = metre
	for g in _approaches:
		_line_up(g)
	for lane: Streets.Lane in early:
		lane.road.signals[_end_of(lane)] = false
	for road in _streets._roads:
		if road.lanes.any(func(lane): return lane and lane.knot >= 0):
			road.signals = [false, false]  # mitten auf der Kreuzung hält niemand

func _enter(lane: Streets.Lane, metre: float) -> void:
	if metre < 0.5 and _before.get(lane, []).size() == 1 and _before[lane][0].knot < 0:
		_enter(_before[lane][0], Streets._length(_before[lane][0].points) + metre)
	else:
		_halt(lane, maxf(metre, 0.5))

## Alle Fahrstreifen einer Zufahrt halten an derselben gemalten Linie
func _line_up(g: Approach) -> void:
	var line := _halt_line(g)
	if g.halts.size() < 2 or line.is_empty() or line[1] >= 0:
		return
	for halt: Array in g.halts:
		var points: PackedVector2Array = halt[0].points
		for i in points.size() - 1:
			var hit = Geometry2D.segment_intersects_segment(points[i], points[i + 1], line[2][0], line[2][1])
			if hit != null:
				halt[1] = maxf(i * Streets._length(points) / (points.size() - 1) + points[i].distance_to(hit) - 0.3, 0.5)
				halt[2] = _on(points, halt[1])

## Steht am Ende dieser Spur eine Ampel für sie?
func _ends_lit(lane: Streets.Lane) -> bool:
	return not lane.exit and not lane.splits and not lane.next.is_empty() and lane.road.signals[_end_of(lane)]

## 1, wenn die Spur am Ende ihrer Straße endet, 0 am Anfang
static func _end_of(lane: Streets.Lane) -> int:
	var middle := lane.road.middle
	return 1 if lane.points[-1].distance_to(middle[-1]) < lane.points[-1].distance_to(middle[0]) else 0

func _halt(lane: Streets.Lane, metre: float) -> void:
	var at := _on(lane.points, metre)
	if not City.AREA.grow(-12.0).has_point(at):
		return
	var ahead := Streets._tangent(lane.points, clampi(roundi(metre / Streets.STEP), 0, lane.points.size() - 1))
	var mine: Approach
	for a in _approaches:
		if a.road == lane.road and a.ahead.dot(ahead) > 0.7 and a.at.distance_to(at) < 14.0:
			mine = a
	if mine == null:
		mine = Approach.new()
		mine.road = lane.road
		mine.at = at
		mine.ahead = ahead
		_approaches.append(mine)
	for other: Array in mine.halts:  # Hintereinander hält man nur einmal
		if other[0] == lane or lane in other[0].next:
			return
		if other[0] in lane.next:
			mine.halts.erase(other)
			break
	mine.halts.append([lane, metre, at])
	mine.paths.append_array(_paths_from(lane, metre, at))

## Alle Wege nach einer Haltlinie, bis ein Stück in die Ausfahrt hinein
func _paths_from(lane: Streets.Lane, metre: float, at: Vector2) -> Array:
	var first := PackedVector2Array([at])
	first.append_array(lane.points.slice(int(metre / Streets.STEP) + 1))
	var out := []
	var open := [[lane, first, null, 0.0, null]]
	while open:
		var here: Array = open.pop_back()
		var line: PackedVector2Array = here[1]
		var far := Streets._length(line)
		if here[2] == null and far > FAR or here[0].next.is_empty():
			out.append([_cut_off(line, FAR - 10.0), 0.0, null, INF])
			continue
		for onward: Streets.Lane in here[0].next:
			var longer := line + onward.points.slice(1)
			if onward.knot >= 0:
				open.append([onward, longer, onward, far, here[0]] if here[2] == null else [onward, longer, here[2], here[3], here[4]])
			elif here[2] != null:
				out.append([_cut_off(longer, far + AWAY), Traffic.bend(here[4].points, onward.points), here[2], here[3]])
			else:
				open.append([onward, longer, null, 0.0, null])
	return out

static func _cut_off(line: PackedVector2Array, most: float) -> PackedVector2Array:
	var sum := 0.0
	for i in line.size() - 1:
		sum += line[i].distance_to(line[i + 1])
		if sum > most:
			return line.slice(0, i + 2)
	return line

# ---------------------------------------------------------------- Anlagen

## Was an derselben Kreuzung liegt oder sich denselben Überweg teilt, ist eine Anlage
func _plants() -> Array:
	var all: Array = _approaches + _walks
	var group := range(all.size())
	var find := func(i: int) -> int:
		while group[i] != i:
			i = group[i]
		return i
	var knots := {}
	for i in _approaches.size():
		for path: Array in _approaches[i].paths:
			if path[2]:
				group[find.call(i)] = find.call(knots.get_or_add(path[2].knot, i))
			for cut: Array in _cuts(path[0]):
				group[find.call(i)] = find.call(_approaches.size() + _walks.find(cut[1]))
	for i in _walks.size():
		for k in i:
			if _gap(_walks[i], _walks[k]) < 14.0:
				group[find.call(_approaches.size() + i)] = find.call(_approaches.size() + k)
	var plants := {}
	for i in all.size():
		plants.get_or_add(find.call(i), []).append(all[i])
	return plants.values()

func _plan(plant: Array) -> Dictionary:
	var against := plant.map(func(_g): return [])
	for i in plant.size():
		for k in i:
			if _clash(plant[i], plant[k]):
				against[i].append(k)
				against[k].append(i)
	for i in plant.size():
		if plant[i] is Walk and against[i].is_empty():
			var k := _rival(plant[i], plant)
			if k >= 0:
				against[i].append(k)
				against[k].append(i)
	var middle := Vector2.ZERO
	var groups := []
	for i in plant.size():
		var row := {gegen = against[i]}
		var g = plant[i]
		if g is Approach:
			row.halte = g.halts.map(func(h): return [_streets._lanes.find(h[0]), snappedf(h[1], 0.01)])
			row.gleise = _over_tracks(g.paths.map(func(p): return p[0]))
			row.mit = _with_tram(g)
			row.warten = _waiting(g, plant.filter(func(o): return o is Approach and o != g and o.ahead.dot(g.ahead) < FACING))
			middle += g.at
		else:
			row.von = _flat(g.a)
			row.nach = _flat(g.b)
			row.gleise = _over_tracks([Streets._resample(PackedVector2Array([g.a, g.b]), Streets.STEP)])
			middle += (g.a + g.b) / 2.0
		groups.append(row)
	return {ort = _flat(middle / plant.size()), gruppen = groups, phasen = _phases(plant, against)}

static func _flat(p: Vector2) -> Array:
	return [snappedf(p.x, 0.01), snappedf(-p.y, 0.01)]

## Dürfen diese beiden nicht zusammen Grün haben?
func _clash(g: Object, h: Object) -> bool:
	if g is Walk and h is Walk:
		return false
	if g is Approach and h is Approach:
		if g.ahead.dot(h.ahead) < FACING:  # Wer links abbiegt, wartet, die übrigen fahren aneinander vorbei
			return g.paths.any(func(p): return h.paths.any(func(q): return minf(p[1], q[1]) > -TURN and _join(p[0], q[0])))
		return g.paths.any(func(p): return h.paths.any(func(q): return _near(p[0], q[0])))
	var cars: Approach = g if g is Approach else h
	var feet: Walk = h if g is Approach else g
	for path: Array in cars.paths:
		for cut: Array in _cuts(path[0]):
			if cut[1] == feet:
				var there := Streets._tangent(path[0], clampi(roundi(cut[0] / Streets.STEP), 0, path[0].size() - 1))
				if cut[0] < path[3] + 5.0 or absf(rad_to_deg(cars.ahead.angle_to(there))) < TURN:
					return true
	return false

## Über manchen Überweg fahren nur Abbieger. Ohne Gegner wäre er immer grün, darum müssen wenigstens die warten, die am
## wenigsten abbiegen und deshalb am schnellsten kommen.
func _rival(feet: Walk, plant: Array) -> int:
	var best := -1
	var least := INF
	for i in plant.size():
		if plant[i] is Approach:
			for path: Array in plant[i].paths:
				if absf(path[1]) < least and _cuts(path[0]).any(func(cut): return cut[1] == feet):
					least = absf(path[1])
					best = i
	return best

## Schneiden sich zwei Wege, oder münden sie in dieselbe Spur?
static func _join(p: PackedVector2Array, q: PackedVector2Array) -> bool:
	for i in p.size() - 1:
		for k in q.size() - 1:
			if Geometry2D.segment_intersects_segment(p[i], p[i + 1], q[k], q[k + 1]) != null:
				return true
	return p[-1].distance_to(q[-1]) < TIGHT

static func _near(p: PackedVector2Array, q: PackedVector2Array) -> bool:
	for a in p:
		for b in q:
			if a.distance_squared_to(b) < TIGHT * TIGHT:
				return true
	return false

## Phasen: möglichst wenige Bündel von Zufahrten, die sich vertragen. Dazu alle Überwege, die dann frei sind. Was übrig
## bleibt, bekommt eine eigene Phase.
func _phases(plant: Array, against: Array) -> Array:
	var cars := range(plant.size()).filter(func(i): return plant[i] is Approach)
	var feet := range(plant.size()).filter(func(i): return plant[i] is Walk)
	var fits := func(i: int, phase: Array) -> bool: return phase.all(func(k): return k not in against[i])
	var parts := [[]]  # alle Zerlegungen der Zufahrten in verträgliche Bündel
	for i: int in cars:
		var more := []
		for part: Array in parts:
			for k in part.size():
				if fits.call(i, part[k]):
					var other: Array = part.duplicate(true)
					other[k].append(i)
					more.append(other)
			more.append(part + [[i]])
		more.sort_custom(func(p, q): return p.size() < q.size())
		parts = more.slice(0, 3000)
	var best := []
	var least := INF
	for part: Array in parts:
		var left := feet.filter(func(i): return not part.any(func(phase): return fits.call(i, phase)))
		var served := 0
		for phase: Array in part:
			served += feet.filter(func(i): return fits.call(i, phase)).size()
		var cost := part.size() + (0.9 if left else 0.0) + left.size() * 0.01 - served * 0.001
		if cost < least:
			least = cost
			best = part
	var importance := func(phase: Array) -> int: return phase.reduce(func(sum, i): return sum + plant[i].road.rank * 10 + plant[i].halts.size(), 0)
	best.sort_custom(func(p, q): return importance.call(p) > importance.call(q))
	var left := feet.duplicate()
	for phase: Array in best:
		for i: int in feet:
			if fits.call(i, phase):
				phase.append(i)
				left.erase(i)
		for i: int in cars:  # wer niemandem im Weg ist, darf mit
			if i not in phase and fits.call(i, phase):
				phase.append(i)
	if left:
		for i: int in feet + cars:
			if i not in left and fits.call(i, left):
				left.append(i)
		best.append(left)
	for phase: Array in best:
		phase.sort()
	return best

## Kreuzungspunkte mit den Fahrwegen der Bahnen. Wer nur in dieselbe Richtung mitfährt, kreuzt sie nicht.
func _over_tracks(lines: Array) -> Array:
	var found := PackedVector2Array()
	for line: PackedVector2Array in lines:
		for i in line.size() - 1:
			for rail in _streets._rails:
				for k in rail.size() - 1:
					if rail[k].distance_squared_to(line[i]) > 64.0:
						continue
					var way := (rail[k + 1] - rail[k]).normalized()
					var mine := (line[i + 1] - line[i]).normalized()
					var hit = Geometry2D.segment_intersects_segment(line[i], line[i + 1], rail[k], rail[k + 1])
					if hit == null or way.dot(mine) > 0.9:
						continue
					if Array(found).all(func(p): return p.distance_to(hit) > 0.5):  # an Weichen liegen die Gleise dicht beisammen
						found.append(hit)
	return Array(found).map(_flat)

## Steht eine Bahn hinter den Autos, die hier warten? Dann die letzte Stelle, an der sie noch auf derselben Spur fährt.
func _with_tram(g: Approach) -> Array:
	var open := g.halts.map(func(halt): return [0.0, halt[0], halt[1]])
	while open:
		var here: Array = open.pop_front()
		var points: PackedVector2Array = here[1].points
		var step := Streets._length(points) / (points.size() - 1)
		while here[2] >= 0.0 and here[0] < QUEUE:
			var at := _on(points, here[2])
			if _streets._rail_at(at) < 2.2:
				var ahead := Streets._tangent(points, clampi(roundi(here[2] / step), 0, points.size() - 1))
				for rail in _streets._rails:
					for k in rail.size() - 1:
						var p := Geometry2D.get_closest_point_to_segment(at, rail[k], rail[k + 1])
						if p.distance_to(at) < 2.2 and (rail[k + 1] - rail[k]).normalized().dot(ahead) > 0.8:
							return _flat(p)
			here[0] += Streets.STEP
			here[2] -= Streets.STEP
		if here[0] < QUEUE:
			for before: Streets.Lane in _before.get(here[1], []):
				open.append([here[0], before, Streets._length(before.points)])
	return []

## Wie weit Linksabbieger vorfahren: bis kurz vor den Weg des Gegenverkehrs oder ein Gleis, wenn ein Auto davor Platz hat
func _waiting(g: Approach, opposite: Array) -> Array:
	var out := []
	for path: Array in g.paths:
		if path[1] > -TURN or path[2] == null or path[3] > 8.0:
			continue
		var arc: PackedVector2Array = path[2].points
		var step := Streets._length(arc) / (arc.size() - 1)
		var free := 0
		for i in arc.size():
			var crossed := opposite.any(func(o): return o.paths.any(func(q): return Array(q[0]).any(func(p): return p.distance_to(arc[i]) < TIGHT + 0.2)))
			if crossed or _tram_at(arc[i]) < 2.4:
				break
			free = i
		var metre := free * step - 0.8
		var number := _streets._lanes.find(path[2])
		if metre > 6.0 and metre < Streets._length(arc) - 4.0 and not out.any(func(w): return w[0] == number):
			out.append([number, snappedf(metre, 0.1)])
	return out

## Abstand zum nächsten Gleis, auf dem eine Linie fährt. _rail_at kennt auch Betriebsgleise.
func _tram_at(p: Vector2) -> float:
	var least := INF
	for rail in _streets._rails:
		for k in rail.size() - 1:
			if rail[k].distance_squared_to(p) < 64.0:
				least = minf(least, Geometry2D.get_closest_point_to_segment(p, rail[k], rail[k + 1]).distance_to(p))
	return least

# ---------------------------------------------------------------- Haltlinien und Masten

## Haltlinie quer über die Fahrstreifen dieser Zufahrt: [Straße, Ende der Straße, sonst -1, Punkte]
func _halt_line(g: Approach) -> Array:
	if not City.AREA.grow(-6.0).has_point(g.at):
		return []
	var at_end := g.halts.all(func(h): return absf(h[1] - Streets._length(h[0].points)) < 0.1)
	var right := Streets._right(g.ahead)
	for walk in _walks:  # gleichlaufend mit dem Überweg dahinter
		var along := (walk.b - walk.a).normalized()
		if Geometry2D.get_closest_point_to_segment(g.at, walk.a, walk.b).distance_to(g.at) < 6.0 and absf(along.dot(right)) > 0.7:
			right = along * signf(along.dot(right))
	var at := g.at + g.ahead * 0.3
	if at_end:  # hier liegt sie auch schräg hinter dem Ende aller Fahrstreifen
		at += g.ahead * maxf(0.0, g.halts.map(func(h): return right.cross(h[2] - g.at) / right.cross(g.ahead)).max())
	var asides := g.halts.map(func(h): return (h[2] - g.at).dot(right))
	var from: float = asides.min()
	var to: float = asides.max()
	while to < asides.max() + 5.0 and _streets._road_at(at + right * (to + 0.2)) > Streets.GUTTER:
		to += 0.2
	while from > asides.min() - (4.0 if g.road.oneway else 1.4) and _streets._road_at(at + right * (from - 0.2)) > Streets.GUTTER:
		from -= 0.2
	return [g.road, _end_of(g.halts[0][0]) if at_end else -1, [at + right * from, at + right * to]]

## Der Mast steht rechts der Zufahrt. Er bekommt einen Ausleger, wenn Fahrstreifen weit neben ihm liegen und keine Oberleitung
## im Weg ist, sonst hilft ein zweiter links. Ist rechts kein Platz, dann steht er nur links oder an der Hauswand.
func _masts_for_cars(g: Approach) -> Array:
	var right := Streets._right(g.ahead)
	var out := []
	var p := _beside(g, right)
	if p != Vector2.INF:
		var far: float = g.halts.map(func(h): return (p - h[2]).dot(right)).max()
		var reach := 0.0
		for arm: float in ARMS:
			if (far - reach > ASIDE or reach == 0.0 and g.halts.size() > 1) and range(1, int(arm) + 2).all(func(m): return _streets._rail_at(p - right * m) > 2.2):
				reach = arm
		out.append(_mast(ARMS[reach], p, -g.ahead))
		if far - reach <= ASIDE:
			return out
	p = _beside(g, -right)
	if p != Vector2.INF and (out.is_empty() or g.halts.any(func(h): return (h[2] - p).dot(right) < ASIDE + 1.5)):
		out.append(_mast(ARMS[0.0], p, -g.ahead))
	if out.is_empty():
		p = _at_wall(g.at, right)
		if p == Vector2.INF:
			_missing.append(_flat(g.at))
		else:
			out.append(_mast(ARMS[0.0], p, -g.ahead))
	return out

## Der beste freie Platz auf einer Seite der Zufahrt: am Bordstein, kurz hinter der Haltlinie und im Blick der Fahrer
func _beside(g: Approach, side: Vector2) -> Vector2:
	var outer: Vector2 = g.halts[0][2]
	for halt: Array in g.halts:
		if (halt[2] - outer).dot(side) > 0.0:
			outer = halt[2]
	var curb := 0.6
	while curb < 14.0 and _streets._road_at(outer + side * curb) >= 0.0:
		curb += 0.1
	var spots := []
	for aside: float in [0.35, 0.5, 0.8, 1.2, 1.7, 2.3, 3.0]:
		for on: float in [-3.0, -1.8, -0.8, 0.0, 0.7, 1.5, 2.4, 3.4]:
			spots.append([outer + side * (curb + aside) + g.ahead * on, absf(aside - 0.5) + (on - 0.7) * (0.5 if on > 0.7 else -1.5)])
	return _best_of(spots, outer - g.ahead * 3.0)

## Der beste freie Platz für einen Mast, den man von eye aus sehen soll. spots: [Stelle, was gegen sie spricht], ...
func _best_of(spots: Array, eye: Vector2) -> Vector2:
	var best := Vector2.INF
	var least := INF
	for w in WALLS.size():
		for spot: Array in spots:
			var cost: float = spot[1] + w * 0.8
			if cost < least and _is_free(spot[0], WALLS[w]):
				cost += 0.0 if _sees(eye, spot[0]) else 6.0
				if cost < least:
					least = cost
					best = spot[0]
	return best

## Verdecken weder ein Haus noch ein Pfosten den Blick?
func _sees(from: Vector2, to: Vector2) -> bool:
	for p in Streets._resample(PackedVector2Array([from, to]), 0.4):
		if _streets._is_house.call(p) or p.distance_to(to) > 0.7 and _near_post(p) < 0.25:
			return false
	return true

func _near_post(p: Vector2) -> float:
	var least := INF
	var cell := Vector2i((p / 8.0).floor())
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			for post: Vector2 in _streets._posts.get(Vector2i(x, y), []):
				least = minf(least, post.distance_to(p))
	return least

## Letzte Stelle vor einer Hauswand, die ohne Gehweg an der Fahrbahn steht
func _at_wall(from: Vector2, out: Vector2) -> Vector2:
	for k in 90:
		if _streets._is_house.call(from + out * (k * 0.1 + 0.2)):
			return Vector2.INF if k == 0 else from + out * k * 0.1
	return Vector2.INF

## Auf jeder Seite eines Überwegs ein Mast, neben dem Weg. Sein Signal gilt für die, die von gegenüber kommen.
func _masts_for_feet(walk: Walk) -> Array:
	var out := []
	for end: Array in [[walk.a, walk.b], [walk.b, walk.a]]:
		var over: Vector2 = (end[1] - end[0]).normalized()
		var side := Streets._right(over)
		var spots := []
		for back: float in [0.3, 0.5, 0.8, 1.2, 1.7, 2.4]:
			for aside: float in [2.5, -2.5, 2.1, -2.1, 3.0, -3.0, 1.7, -1.7, 3.6, -3.6, 4.4, -4.4, 5.2, -5.2]:
				spots.append([end[0] - over * back + side * aside, absf(back - 0.5) + absf(absf(aside) - 2.5) * 0.7])
		var p := _best_of(spots, end[1] + over * 0.8)
		for aside: float in [2.2, -2.2, 1.7, -1.7, 2.8, -2.8, 3.5, -3.5]:
			if p == Vector2.INF:
				p = _at_wall(end[0] + side * aside + over * 1.5, -over)
		if p == Vector2.INF:
			_missing.append(_flat(end[0]))
		else:
			out.append(_mast("Fussgaengerampel", p, over))
	return out

func _mast(model: String, p: Vector2, front: Vector2) -> Array:
	var mast := [model, snappedf(p.x, 0.01), snappedf(-p.y, 0.01), roundf(rad_to_deg(atan2(-front.x, -front.y)))]
	_masts.append(mast)
	_streets._add_post(p)  # Möbel weichen ihm aus
	return mast

## Steht hier ein Mast auf festem Boden hinter dem Bordstein und niemandem im Weg?
func _is_free(p: Vector2, wall: float) -> bool:
	if _streets._road_at(p) > -0.25 or _streets._rail_at(p) < 1.9:
		return false
	for k in 8:
		if _streets._is_house.call(p + Vector2.from_angle(k * TAU / 8.0) * wall):
			return false
	if _near_post(p) < 0.8:
		return false
	var cell := Vector2i((p / 4.0).floor())
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			for foot: Vector2 in _feet.get(Vector2i(x, y), []):
				if foot.distance_to(p) < 0.75:
					return false
	return true
