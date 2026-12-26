extends RefCounted
## Was auf der Fahrbahn aufgemalt ist: Mittellinien, Fahrstreifen, Radstreifen, Haltlinien, Pfeile und Überwege.
## Aufgerufen von gebiet_bauen.gd nach strassennetz.gd, von dort kommen die Straßen mit ihren Querschnitten. Schreibt
## zusammen mit der Oberleitung und den Straßenmöbeln assets/stadt/strassenraum.json:
##
## linien: [halbe Breite, Strich, Lücke, [Ost, Nord, Ost, Nord ...]], bei Lücke 0 durchgezogen. Ein Zebrastreifen ist eine
## breite gestrichelte Linie quer über die Straße.
## zeichen: [Art, Ost, Nord, Blickrichtung in Grad], die Art ist eine Summe aus 1 geradeaus, 2 links, 4 rechts, 8 nach links
## einordnen, 16 nach rechts einordnen oder 32 für ein Fahrrad.
## fahrdraht, spanndraht, aufhaengung, ausleger: Oberleitung, je Draht oder Rohr [Ost, Nord, Höhe, Ost, Nord, Höhe, ...]
## masten: [Ost, Nord, Höhe des Fußpunkts, Länge]
## moebel: [Modell in moebel.glb, Ost, Nord, Blickrichtung in Grad, Streckung in der Breite]
## sitzmauern: [Höhe, [Ost, Nord, Ost, Nord ...]], geschlossene Ringe

const Streets := preload("res://werkzeuge/strassennetz.gd")
const OUT := "res://assets/stadt/strassenraum.json"
const INNER := Rect2(City.AREA.position + Vector2.ONE * 6.0, City.AREA.size - Vector2.ONE * 12.0)
# Halbe Breite, Strich und Lücke in Metern, nach den Richtlinien für Markierungen innerorts
const DASHED := [0.06, 3.0, 6.0]
const SOLID := [0.06, 1.0, 0.0]
const BIKE_SOLID := [0.125, 1.0, 0.0]
const BIKE_DASHED := [0.06, 1.0, 1.0]
const BLOCKS := [0.125, 0.5, 0.5]    # Radstreifen an Einmündungen
const FORD := [0.06, 0.5, 0.2]       # Ränder einer Furt
const STOP := [0.25, 1.0, 0.0]
const TRACK := 1.0    # näher an der Gleismitte wird nichts aufgemalt
const ARROWS := {through = 1, left = 2, right = 4, slight_left = 2, slight_right = 4, sharp_left = 2, sharp_right = 4, merge_to_left = 8, merge_to_right = 16}

var _streets: Streets
var _lines := []
var _signs := []
var _stops := {}   # Straßenenden, an denen schon eine Haltlinie gemalt ist: [Straße, Ende]

func build(streets: Streets, ways: Array[Dictionary], areas: Array[Dictionary], nodes: Array[Dictionary], houses: Array, landmarks: Array[PackedVector2Array]) -> void:
	_streets = streets
	# Zuerst die Ampeln: Hält man schon vor einem Überweg, dann wird am Ende der Straße keine Haltlinie gemalt
	var lights: Dictionary = preload("res://werkzeuge/ampeln.gd").new().build(streets, ways, nodes, _road_under)
	for stop: Array in lights.haltlinien:
		if stop[0].narrow:  # dort fährt man nicht in der rechten Hälfte, die Linie der Ampel passt besser
			_stops[[stop[0], stop[1]]] = true
	for road in streets._roads:
		if not road.plans.is_empty():
			_mark(road)
	_crossings(ways, nodes)
	for stop: Array in lights.haltlinien:
		if not _stops.has([stop[0], stop[1]]) or stop[0].narrow:
			_line(STOP, PackedVector2Array(stop[2]))
	print("         %d Markierungen, %d Pfeile und Fahrräder" % [_lines.size(), _signs.size()])
	var lists := {linien = _lines, zeichen = _signs}
	lists.merge(preload("res://werkzeuge/moebel.gd").new().build(streets, ways, areas, houses, landmarks))
	lists.merge(preload("res://werkzeuge/oberleitung.gd").new().build(streets, ways, houses, landmarks.slice(2), lists.moebel, lights.masten))
	var text := "{\n"
	for key: String in lists:
		text += "%s\"%s\": [\n%s\n]" % ["" if text == "{\n" else ",\n", key, ",\n".join(lists[key].map(func(row): return JSON.stringify(row)))]
	FileAccess.open(OUT, FileAccess.WRITE).store_string(text + "\n}\n")

static func _right(v: Vector2) -> Vector2:
	return Vector2(-v.y, v.x)

# ---------------------------------------------------------------- Entlang der Straße

func _mark(road: Streets.Road) -> void:
	var count := road.middle.size()
	var ends := [road.ends[0], road.ends[1]]
	var through := [false, false]
	if road.lanes[0] == null and road.lanes[1] == null:
		ends = [3, 3]
	for e in 2:
		var knot: Vector2i = road.from if e == 0 else road.to
		through[e] = _goes_on(road, knot) and not road.signals[e]
		if through[e] or _streets._nodes[knot].size() < 3:
			ends[e] = 0
	var first: int = ends[0]
	var last: int = count - 1 - ends[1]
	if last - first < 3:
		return
	var plans := road.plans
	# In den letzten Metern vor einer Ampel darf man nicht mehr wechseln, dort ist die Linie durchgezogen
	var held := func(i: int, d: int) -> bool: return road.signals[d] and (last - i if d == 1 else i - first) < 11
	_trace(road, first, last, func(i: int) -> float:
		return road.cuts[i][plans[i].lanes.x] if plans[i].marked and plans[i].split and plans[i].lanes.x > 0 else NAN,
		func(i: int) -> Array: return SOLID if plans[i].lanes.x + plans[i].lanes.y > 2 or held.call(i, 0) or held.call(i, 1) else DASHED)
	for d in 2:
		for k in range(1, 5):
			_trace(road, first, last, func(i: int) -> float:
				return road.cuts[i][plans[i].lanes.x + (k if d == 1 else -k)] if plans[i].marked and plans[i].lanes[d] > k else NAN,
				func(i: int) -> Array: return SOLID if held.call(i, d) else DASHED)
		var edge := func(i: int) -> float:  # innerer Rand des Radstreifens
			if plans[i].bikes[d] == 0 or not plans[i].marked:
				return NAN
			var wide: float = Streets.GUTTER + plans[i].parking[d] + plans[i].bike_width[d]
			return road.curbs[i].y - wide if d == 1 else road.curbs[i].x + wide
		_trace(road, first, last, edge, func(i: int) -> Array:
			if through[0] and i < road.ends[0] + 1 or through[1] and i > count - 2 - road.ends[1]:
				return BLOCKS
			return BIKE_SOLID if plans[i].bikes[d] == 2 else BIKE_DASHED)
		for i in range(first + 4, last - 2, 20):
			var at: float = edge.call(i)
			if not is_nan(at):
				_sign(32, road, i, at + plans[i].bike_width[d] / 2.0 * (d * 2.0 - 1.0), d)
		_approach(road, first if d == 0 else last, d)

## Führt diese Straße am Knoten geradeaus weiter, und es münden nur kleinere ein? Dann gehen auch die Linien durch.
func _goes_on(road: Streets.Road, knot: Vector2i) -> bool:
	var arms: Array = _streets._nodes[knot]
	var found := false
	for other: Streets.Road in arms:
		if other == road:
			continue
		if other.rank < road.rank or other.plans.is_empty():
			continue
		if found or _streets._heading(road, knot).dot(_streets._heading(other, knot)) > -0.85:
			return false
		found = true
	return found

## Haltlinie und Pfeile vor einer Kreuzung. d = 1: am Ende der Linie, 0: am Anfang, für die Gegenrichtung
func _approach(road: Streets.Road, i: int, d: int) -> void:
	var plan := road.plans[i]
	if plan.lanes[d] == 0 or not plan.marked or not INNER.has_point(road.middle[i]):
		return
	var way := d * 2.0 - 1.0
	if road.signals[d] and not _stops.has([road, d]):
		_stop_line(road, i, d)
	var turns: PackedStringArray = plan.turns[d]
	for k in turns.size():
		var kind := 0
		for turn in turns[k].split(";"):
			kind |= ARROWS.get(turn, 0)
		if kind == 0:
			continue
		for back in [4, 17]:
			var j := i - int(way) * int(back)
			if j < 0 or j >= road.plans.size() or road.plans[j].turns[d] != turns or road.plans[j].lanes != plan.lanes:
				break
			var lane := plan.lanes.x + k if d == 1 else plan.lanes.x - 1 - k
			_sign(kind, road, j, (road.cuts[j][lane] + road.cuts[j][lane + 1]) / 2.0, d)

func _stop_line(road: Streets.Road, i: int, d: int) -> void:
	_stops[[road, d]] = true
	var plan := road.plans[i]
	var from: float = road.cuts[i][plan.lanes.x] if plan.split else (road.curbs[i].x + road.curbs[i].y) / 2.0
	if plan.lanes[1 - d] == 0:
		from = road.curbs[i].x + Streets.GUTTER if d == 1 else road.curbs[i].y - Streets.GUTTER
	var to: float = road.curbs[i].y - Streets.GUTTER if d == 1 else road.curbs[i].x + Streets.GUTTER
	var along := Streets._tangent(road.middle, i)
	var at := road.middle[i] + along * (d * 2.0 - 1.0) * 0.3
	_line(STOP, PackedVector2Array([at + _right(along) * from, at + _right(along) * to]))

func _sign(kind: int, road: Streets.Road, i: int, aside: float, d: int) -> void:
	var along := Streets._tangent(road.middle, i)
	var at := road.middle[i] + _right(along) * aside
	if not INNER.has_point(at):
		return
	var ahead := along * (d * 2.0 - 1.0)
	_signs.append([kind, snappedf(at.x, 0.01), snappedf(-at.y, 0.01), roundf(rad_to_deg(atan2(-ahead.x, -ahead.y)))])

## Eine Linie entlang der Straße, so weit es sie gibt: where nennt ihren Abstand zur Mittellinie oder NAN, style die Strichart
func _trace(road: Streets.Road, first: int, last: int, where: Callable, style: Callable) -> void:
	var i := first
	while i <= last:
		var start := i
		var asides := PackedFloat32Array()
		while i <= last and INNER.has_point(road.middle[i]) and not is_nan(where.call(i)):
			asides.append(where.call(i))
			i += 1
		if asides.size() < 3:
			i += 1
			continue
		asides = Streets._smooth_values(asides, 10)
		var points := PackedVector2Array()
		for k in asides.size():
			points.append(road.middle[start + k] + _right(Streets._tangent(road.middle, start + k)) * asides[k])
		var a := 0
		while a < points.size() - 1:
			if _streets._rail_at(points[a]) < TRACK or _streets._rail_at(points[a + 1]) < TRACK:
				a += 1
				continue
			var kind: Array = style.call(start + a)
			var b := a + 1
			while b < points.size() - 1 and style.call(start + b) == kind and _streets._rail_at(points[b + 1]) >= TRACK:
				b += 1
			if b > a + 1:
				_line(kind, points.slice(a, b + 1))
			a = b

## Striche und Lücken werden ein wenig gestreckt, damit die Linie mit einer halben Lücke beginnt und aufhört
func _line(kind: Array, points: PackedVector2Array) -> void:
	var stroke: float = kind[1]
	var gap: float = kind[2]
	if gap > 0.0:
		var length := Streets._length(points)
		var share := length / maxf(roundf(length / (stroke + gap)), 1.0) / (stroke + gap)
		stroke *= share
		gap *= share
	var flat := []
	for p in _simple(points):
		flat.append_array([snappedf(p.x, 0.01), snappedf(-p.y, 0.01)])
	_lines.append([kind[0], snappedf(stroke, 0.001), snappedf(gap, 0.001), flat])

## Punkte weglassen, die höchstens zwei Zentimeter neben der Verbindung ihrer Nachbarn liegen
static func _simple(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 3:
		return points
	var worst := 0.02
	var at := -1
	for i in range(1, points.size() - 1):
		var d := Geometry2D.get_closest_point_to_segment(points[i], points[0], points[-1]).distance_to(points[i])
		if d > worst:
			worst = d
			at = i
	if at < 0:
		return PackedVector2Array([points[0], points[-1]])
	return _simple(points.slice(0, at + 1)) + _simple(points.slice(at)).slice(1)

# ---------------------------------------------------------------- Überwege

func _crossings(ways: Array[Dictionary], nodes: Array[Dictionary]) -> void:
	var feet := {}  # Punkt -> Richtung des Fußwegs
	for way in ways:
		if way.tags.get("highway") in ["footway", "path", "cycleway", "pedestrian"]:
			for i in way.line.size():
				feet[Streets.key(way.line[i])] = Streets._tangent(way.line, i)
	for node in nodes:
		var kind := Streets.crossing_kind(node.tags)
		if kind == "" or not City.AREA.grow(-12.0).has_point(node.at):
			continue
		var road := _road_under(node.at)
		if road.is_empty() or road[3] and kind == "furt":
			continue
		var along: Vector2 = road[1]
		var over: Vector2 = feet.get(Streets.key(node.at), _right(along))
		if absf(over.cross(along)) < 0.6:
			over = _right(along)
		for aside in [0.0] if kind == "zebra" else [-Streets.CROSSING, Streets.CROSSING]:
			var at: Vector2 = node.at + _right(over) * aside
			var from := at - over * _streets._curb(at, -over, along, road[2])
			var to := at + over * _streets._curb(at, over, along, road[2])
			if from.distance_to(to) < 2.0 or from.distance_to(to) > 24.0:
				continue
			if kind == "zebra":
				var stripes := roundf(from.distance_to(to))
				var half := from.distance_to(to) / stripes / 2.0
				_line([Streets.CROSSING, half, half], PackedVector2Array([from, to]))
			else:
				_line(FORD, PackedVector2Array([from, to]))

## Die Fahrbahn an dieser Stelle: [Punkt, Richtung, Fahrstreifen, gepflastert], leer, wenn dort keine ist
func _road_under(at: Vector2) -> Array:
	var best := []
	var least := 2.0
	var cell := Vector2i((at / 8.0).floor())
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			for spot: Array in _streets._beside.get(Vector2i(x, y), []):
				if spot[0].distance_to(at) < least:
					least = spot[0].distance_to(at)
					best = spot
	return best
