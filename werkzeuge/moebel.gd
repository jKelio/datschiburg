extends RefCounted
## Straßenmöbel: liest Bänke, Papierkörbe, Fahrradständer, Poller und Ähnliches aus OpenStreetMap und sucht für jedes Stück
## einen Platz, an dem es nicht auf der Fahrbahn, am Gleis, im Haus oder in einem Baum steht. Wohin eine Bank schaut, steht
## nur bei jeder vierten dabei, sonst ergibt es sich aus der Hauswand dahinter, dem Rasen oder dem nächsten Weg.
## Die Modelle kommen aus moebel.py, strassenraum.gd schreibt das Ergebnis weg.

const Streets := preload("res://werkzeuge/strassennetz.gd")
const SOURCE := "res://daten/osm/strassenraum.json"
const BIN := 8.0
const PITCH := 0.95     # Abstand der Radbügel
const FILLED := 0.55    # so viele Plätze an den Bügeln sind besetzt
const AIR := 0.3        # Luft zu Bäumen, Laternen und Zäunen
const LEGS := 0.5       # so viel bleibt vor einer Bank frei
const WALKED := ["footway", "path", "pedestrian", "cycleway", "living_street", "service", "track", "residential", "unclassified", "tertiary", "secondary", "primary"]
const WOOD := {green = "Bank_gruen", brown = "Bank_braun", orange = "Bank_orange"}
const BIKES := ["Rad_schwarz", "Rad_blau", "Rad_schwarz", "Rad_mint", "Rad_rot"]
const COMPASS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

var _streets: Streets
var _rng := RandomNumberGenerator.new()
var _paths := {}   # Feld -> [Anfang, Ende] der Wegstücke
var _squares: Array[PackedVector2Array] = []  # Umrisse der Plätze
var _platforms := []  # [Umriss, Anfang und Ende der Achse, Name] der Bahnsteige am Hauptbahnhof
var _lanes := {}   # Feld -> Punkte der Fahrspuren
var _taken := {}   # Feld -> [Mitte, Umriss, Umkreis] von allem, was schon steht
var _rounds := []  # [Mitte, Halbmesser] von Brunnen und Kaffeetischen
var _air := AIR
var _roofs: Array[PackedVector2Array] = []  # Vordächer aus den amtlichen Daten
var _out := []     # [Modell, Ost, Nord, Grad, Streckung in der Breite]
var _edges := []   # [Höhe, [Ost, Nord, Ost, Nord, ...]]
var _lost := {}    # Art -> Zahl der Stücke, für die kein Platz war

func build(streets: Streets, ways: Array[Dictionary], areas: Array[Dictionary], houses: Array, landmarks: Array[PackedVector2Array]) -> Dictionary:
	Terrain.load_data()  # auch für die Ufer in _fits
	_streets = streets
	_rng.seed = 7
	for way in ways:
		if way.tags.get("highway") in WALKED and way.tags.get("tunnel", "no") == "no":
			for i in way.line.size() - 1:
				_note_path(way.line[i], way.line[i + 1])
	for area in areas:
		if area.tags.get("highway") == "pedestrian":
			_squares.append(area.rings[0])
	_squares.sort_custom(func(a, b): return _extent(a) > _extent(b))
	for p: Dictionary in Rails.data().bahnsteige:
		_platforms.append([PackedVector2Array(p.umriss.map(func(q): return Vector2(q[0], -q[1]))), Vector2(p.achse[0], -p.achse[1]), Vector2(p.achse[2], -p.achse[3]), p.name])
	for lane in streets._lanes:
		for p in lane.points:
			_lanes.get_or_add(_bin(p), []).append(p)
	_rounds.append_array(Crowd.FOUNTAINS)
	for cafe: Array in City.CAFES:
		for spot: Array in City.umbrellas(cafe):
			_rounds.append([Vector2(spot[0], -spot[1]), 0.7])
			_rounds.append([Vector2(spot[0], -spot[1]) + City.TABLE, 1.5])
	for deck: Array in streets._decks:  # samt den Rampen an den Enden, in Stücken, denn _fits sucht nur in den Nachbarfeldern
		var a := Vector2(deck[0], -deck[1])
		var way := a.direction_to(Vector2(deck[2], -deck[3]))
		for k in ceili((a.distance_to(Vector2(deck[2], -deck[3])) + 7.0) / 4.0):
			_take(a + way * (k * 4.0 - 1.5), _turn(way), Vector2(deck[4] + 0.15, 2.0))
	for house in houses:
		if house.is_canopy():
			_roofs.append_array(house.plans)
	var kinds := {shelter = _shelter, column = _column, bench = _bench, post_box = _post_box, street_cabinet = _cabinet, bicycle_parking = _bikes, waste_basket = _basket, bollard = _bollard, block = _block}
	var found := {}
	for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(SOURCE)).elements:
		var tags: Dictionary = e.tags
		if tags.get("indoor", "no") != "no" or tags.get("level", "0") != "0":
			continue
		var line := PackedVector2Array()
		for p in [e] if e.type == "node" else e.geometry:
			line.append(Vector2((p.lon - 10.898) * 74092.0, (48.36895 - p.lat) * 111197.5))
		if tags.get("amenity") == "bench" and landmarks.any(func(ring): return Geometry2D.is_point_in_polygon(line[0], ring)):
			continue  # gehört zum Modell, etwa die Steinsitze der Markthalle an St. Moritz
		if City.AREA.grow(-8.0).has_point(line[0]):
			found.get_or_add(tags.get("amenity", tags.get("barrier", tags.get("advertising", tags.get("man_made")))), []).append([line, tags])
	for kind: String in kinds:
		for entry: Array in found.get(kind, []):
			kinds[kind].call(entry[0], entry[1])
	_out.sort_custom(func(a, b): return a[0] < b[0])
	print("         %d Straßenmöbel, %d Sitzränder, kein Platz für %s" % [_out.size(), _edges.size(), _lost])
	return {moebel = _out, sitzmauern = _edges}

static func _extent(ring: PackedVector2Array) -> float:
	var sum := 0.0
	for i in ring.size():
		sum += ring[i].cross(ring[(i + 1) % ring.size()]) / 2.0
	return absf(sum)

static func _bin(p: Vector2) -> Vector2i:
	return Vector2i((p / BIN).floor())

func _note_path(a: Vector2, b: Vector2) -> void:
	var seen := {}
	for k in range(0, ceili(a.distance_to(b) / 4.0) + 1):
		var cell := _bin(a.move_toward(b, k * 4.0))
		if not seen.has(cell):
			seen[cell] = true
			_paths.get_or_add(cell, []).append([a, b])

# ---------------------------------------------------------------- Die einzelnen Arten

func _bench(line: PackedVector2Array, tags: Dictionary) -> void:
	var back: bool = tags.get("backrest", "yes") != "no"
	var ring := line.size() > 4 and line[0].distance_to(line[-1]) < 0.1
	if ring and tags.get("barrier") == "retaining_wall":  # Bauminseln am Königsplatz
		var flat := []
		for p in line.slice(1):
			flat.append_array([snappedf(p.x, 0.01), snappedf(-p.y, 0.01)])
		_edges.append([float(tags.get("height", "0.5")), flat])
		return
	if tags.get("barrier") == "wall":
		return  # steht schon als Mauer da
	var seats := float(tags.seats) if String(tags.get("seats", "")).is_valid_float() else 0.0
	if line.size() == 1:
		var id := _bench_model(tags, back, seats)
		_sit(id, line[0], _facing(line[0], tags), seats * 0.5 if seats > 0.0 else Furniture.SIZES[id].x)
		return
	for i in line.size() - 1:
		var length := line[i].distance_to(line[i + 1])
		if length > 0.9:
			var middle := line[i].lerp(line[i + 1], 0.5)
			var across := Streets._right(line[i].direction_to(line[i + 1]))
			var look: Vector2 = middle - _box_around(line)[0] if ring else _ahead(_facing(middle, tags))  # rund um einen Baum nach außen
			_sit(_bench_model(tags, back, length * 2.0), middle, _turn(across if across.dot(look) >= 0.0 else -across), length)

static func _bench_model(tags: Dictionary, back: bool, seats: float) -> String:
	var material: String = tags.get("material", "wood")
	if "stone" in material or "concrete" in material:
		return "Steinsitz" if back and seats == 1.0 else "Steinbank"
	if "wood" not in material:
		return "Drahthocker" if not back else "Drahtbank_weiss" if tags.get("colour") == "white" else "Drahtbank"
	if not back:
		return "Hocker"
	return "Parkbank" if seats >= 8.0 else WOOD.get(tags.get("colour"), "Bank")

## Bank dieser Länge, lange bestehen aus mehreren Stücken
func _sit(id: String, at: Vector2, turn: float, length: float) -> void:
	var single: float = Furniture.SIZES[id].x
	var count := maxi(roundi(length / single), 1)
	var stretch := clampf(length / count / single, 0.6, 1.4)
	if not _place(id, at, turn, 1.2, stretch, count, LEGS) and not _place(id, at, turn + PI, 1.2, stretch, count, LEGS):
		_lost[id] = _lost.get(id, 0) + 1

func _set_down(id: String, at: Vector2, turn: float, slide: float, stretch := 1.0) -> void:
	if not _place(id, at, turn, slide, stretch):
		_lost[id] = _lost.get(id, 0) + 1

func _basket(line: PackedVector2Array, _tags: Dictionary) -> void:
	_set_down("Papierkorb", line[0], 0.0, 1.2)

func _column(line: PackedVector2Array, _tags: Dictionary) -> void:
	_set_down("Litfasssaeule", line[0], _rng.randf() * TAU, 1.5)

func _post_box(line: PackedVector2Array, tags: Dictionary) -> void:
	_set_down("Briefkasten", line[0], _facing(line[0], tags), 1.5)

func _cabinet(line: PackedVector2Array, tags: Dictionary) -> void:
	_set_down("Schaltkasten", line[0], _facing(line[0], tags), 1.5)

func _block(line: PackedVector2Array, _tags: Dictionary) -> void:
	_set_down("Steinblock", line[0], _turn(_to_path(line[0])), 0.8)

func _bollard(line: PackedVector2Array, _tags: Dictionary) -> void:
	for p in line if line.size() == 1 else Streets._resample(line, 1.6):
		_set_down("Poller", p, 0.0, 0.5)

func _shelter(line: PackedVector2Array, tags: Dictionary) -> void:
	var box := _box_around(line)
	if tags.get("shelter_type") != "public_transport" or _streets._is_house.call(box[0]) or _roofs.any(func(plan): return Geometry2D.is_point_in_polygon(box[0], plan)):
		return  # steht schon als Haus oder Vordach da
	var size: Vector3 = Furniture.SIZES.Wartehaus
	if line.size() == 1:
		_set_down("Wartehaus", box[0], _facing(box[0], tags), 1.5)
		return
	var across := Streets._right(box[1])
	var turn := _turn(across if across.dot(_ahead(_facing(box[0], tags))) >= 0.0 else -across)
	if not _place("Wartehaus", box[0], turn, 1.5, clampf(box[2] * 2.0 / size.x, 0.7, 1.5)):
		_air = 0.05  # auf schmalen Bahnsteigen steht es dicht am Zaun
		_set_down("Wartehaus", box[0], turn, 1.5, 0.8)
		_air = AIR

## Radbügel oder Vorderradhalter in Reihen. An einem Punkt laufen sie an Wand oder Weg entlang, auf einer Fläche längs.
func _bikes(line: PackedVector2Array, tags: Dictionary) -> void:
	if tags.get("bicycle_parking") in ["shed", "building", "two-tier"] or tags.has("building"):
		return
	var places := float(tags.capacity) if String(tags.get("capacity", "")).is_valid_float() else 8.0
	var loops: bool = tags.get("bicycle_parking") in ["wall_loops", "rack"]
	var holder := "" if tags.get("bicycle_parking") in ["informal", "floor"] else "Klemme" if loops else "Buegel"
	var step := 0.55 if loops else PITCH
	var wanted := maxi(roundi(places if loops else places / 2.0), 1)
	if line.size() == 1:
		var wall := _from_wall(line[0])
		var away := wall if wall != Vector2.ZERO else _to_path(line[0])
		if away == Vector2.ZERO:
			away = Vector2.UP
		var row := Streets._right(away)
		wanted = mini(wanted, 14)
		var best := []
		for shift: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6]:
			var spots := range(wanted).map(func(i): return line[0] + away * shift + row * (i - (wanted - 1) / 2.0) * step).filter(func(p): return _fits(p, _turn(away), Vector2(step / 2.0, 0.92)))
			if spots.size() > best.size():
				best = spots
		for p: Vector2 in best:
			_stand(p, away, holder, loops)
		if best.is_empty():
			_lost.bicycle_parking = _lost.get("bicycle_parking", 0) + 1
		return
	var box := _box_around(line)
	var row: Vector2 = box[1]
	var away := Streets._right(row)
	var per_row := maxi(int(box[2] * 2.0 / step), 1)
	var rows := clampi(ceili(float(wanted) / per_row), 1, maxi(int(box[3] * 2.0 / 1.9), 1))
	for r in rows:
		for i in per_row:
			var p: Vector2 = box[0] + away * ((r + 0.5) / rows - 0.5) * box[3] * 2.0 + row * (i - (per_row - 1) / 2.0) * step
			if wanted > 0 and Geometry2D.is_point_in_polygon(p, line) and _fits(p, _turn(away), Vector2(step / 2.0, 0.92)):
				_stand(p, away, holder, loops)
				wanted -= 1

## Ein Bügel mit Rädern links und rechts oder ein Halter mit einem Rad
func _stand(p: Vector2, away: Vector2, holder: String, loops: bool) -> void:
	var turn := _turn(away)
	if holder:
		_put(holder, p, turn)
	for side in [0.0] if loops else [-0.2, 0.2]:
		if _rng.randf() < FILLED:
			var bike: String = BIKES[_rng.randi() % BIKES.size()]
			var back := PI if not loops and _rng.randf() < 0.5 else 0.0
			var jitter := _rng.randf_range(-0.12, 0.12)
			_put(bike, p + Streets._right(away) * side + away * jitter, turn + back + _rng.randf_range(-0.06, 0.06))
	_take(p, turn, Vector2(0.55 / 2.0 if loops else PITCH / 2.0, 0.92))

# ---------------------------------------------------------------- Wohin schaut es?

## Drehung um die senkrechte Achse, bei der -Z in diese Richtung zeigt
static func _turn(ahead: Vector2) -> float:
	return atan2(-ahead.x, -ahead.y)

static func _ahead(turn: float) -> Vector2:
	return Vector2(-sin(turn), -cos(turn))

func _facing(at: Vector2, tags: Dictionary) -> float:
	var named := String(tags.get("direction", "")).split(";")[0].strip_edges()
	if named.is_valid_float():
		return -deg_to_rad(float(named))
	if named in COMPASS:
		return -COMPASS.find(named) * TAU / 8.0
	for cue: Callable in [_down_platform, _from_wall, _to_track, _from_lawn, _to_square, _to_path.bind(0.8, 7.0), _to_road, _to_path]:
		var way: Vector2 = cue.call(at)
		if way != Vector2.ZERO:
			return _turn(way)
	return 0.0

## Am Hauptbahnhof stehen die Bänke quer zum Bahnsteig und schauen zum näheren Ende, so haben alle Platz vor den Dachstützen.
## Auf dem Hausbahnsteig schauen sie zum Gleis.
func _down_platform(at: Vector2) -> Vector2:
	for p: Array in _platforms:
		if Geometry2D.is_point_in_polygon(at, p[0]):
			var axis: Vector2 = p[1].direction_to(p[2])
			return Streets._right(axis) if p[3] == "1" else axis * (-1.0 if at.distance_to(p[1]) < at.distance_to(p[2]) else 1.0)
	return Vector2.ZERO

## Weg von einer Hauswand, die höchstens anderthalb Meter entfernt ist
func _from_wall(at: Vector2) -> Vector2:
	var sum := Vector2.ZERO
	for far: float in [0.5, 1.0, 1.5]:
		for k in 16:
			var way := Vector2.from_angle(k * TAU / 16.0)
			if _streets._is_house.call(at + way * far):
				sum -= way / far
	return sum.normalized() if sum.length() > 1.0 else Vector2.ZERO

## Zum Gleis, an Haltestellen
func _to_track(at: Vector2) -> Vector2:
	if _streets._rail_at(at) > 3.8:
		return Vector2.ZERO
	return -_slope(_streets._rail_at, at).normalized()

static func _slope(map: Callable, at: Vector2) -> Vector2:
	return Vector2(map.call(at + Vector2(0.8, 0)) - map.call(at - Vector2(0.8, 0)), map.call(at + Vector2(0, 0.8)) - map.call(at - Vector2(0, 0.8)))

## In die Mitte des Platzes, an dessen Rand die Bank steht, drinnen oder draußen. Grenzen mehrere an, zählt der größte.
func _to_square(at: Vector2) -> Vector2:
	for ring in _squares:  # nach Größe sortiert
		var best := Vector2.INF
		for i in ring.size():
			var q := Geometry2D.get_closest_point_to_segment(at, ring[i], ring[(i + 1) % ring.size()])
			if q.distance_to(at) < best.distance_to(at):
				best = q
		if best.distance_to(at) < 5.0 and best != at:
			return best.direction_to(at) if Geometry2D.is_point_in_polygon(at, ring) else at.direction_to(best)
	return Vector2.ZERO

## Zur Fahrbahn, wenn sie gleich nebenan ist
func _to_road(at: Vector2) -> Vector2:
	return _slope(_streets._road_at, at).normalized() if _streets._road_at(at) > -3.8 else Vector2.ZERO

## Weg vom Rasen, an dessen Rand die Bank steht
func _from_lawn(at: Vector2) -> Vector2:
	if absf(_green_at(at)) > 1.8:
		return Vector2.ZERO
	var slope := _slope(_green_at, at)
	return -slope.normalized() if slope.length() > 0.5 else Vector2.ZERO

func _green_at(p: Vector2) -> float:
	var q := Vector2i((p - City.AREA.position) * Streets.PX).clamp(Vector2i.ZERO, Vector2i(_streets._side - 1, _streets._side - 1))
	return (_streets._ground[(q.y * _streets._side + q.x) * 4 + 2] - 127.5) * 8.0 / 255.0

## Zum nächsten Weg. Liegt er näher als close, steht die Bank mitten darauf, dann sagt er nichts.
func _to_path(at: Vector2, close := 0.0, reach := 15.0) -> Vector2:
	var best := Vector2.ZERO
	var least := reach
	var cell := _bin(at)
	for x in range(cell.x - 2, cell.x + 3):
		for y in range(cell.y - 2, cell.y + 3):
			for part: Array in _paths.get(Vector2i(x, y), []):
				var q := Geometry2D.get_closest_point_to_segment(at, part[0], part[1])
				if q.distance_to(at) < close:
					return Vector2.ZERO
				if q.distance_to(at) > 0.4 and q.distance_to(at) < least:
					least = q.distance_to(at)
					best = at.direction_to(q)
	return best

# ---------------------------------------------------------------- Ist dort Platz?

## Stellt das Stück an diese Stelle oder, wenn dort etwas im Weg ist, höchstens slide Meter daneben. Manche Fahrbahn ist in
## der Bodenkarte breiter als in Wirklichkeit, von dort geht es bis auf den Gehweg. front bleibt vor dem Stück frei.
func _place(id: String, at: Vector2, turn: float, slide: float, stretch := 1.0, count := 1, front := 0.0) -> bool:
	slide += maxf(_streets._road_at(at), 0.0)
	var size: Vector3 = Furniture.SIZES[id]
	var width := size.x * stretch
	for n in range(count, 0, -1):
		var half := Vector2(width * n / 2.0, size.z / 2.0)
		var far := 0.0
		while far <= slide + 0.01:
			for k in 1 if far == 0.0 else 12:
				var spot := at + _ahead(turn + k * TAU / 12.0) * far
				if _fits(spot + _ahead(turn) * front / 2.0, turn, half + Vector2(0.0, front / 2.0)):
					for i in n:
						_put(id, spot + Streets._right(_ahead(turn)) * (i - (n - 1) / 2.0) * width, turn, stretch)
					_take(spot, turn, half)
					return true
			far += 0.2
	return false

func _put(id: String, at: Vector2, turn: float, stretch := 1.0) -> void:
	_out.append([id, snappedf(at.x, 0.01), snappedf(-at.y, 0.01), roundf(rad_to_deg(wrapf(turn, -PI, PI))), snappedf(stretch, 0.01)])

func _take(at: Vector2, turn: float, half: Vector2) -> void:
	_taken.get_or_add(_bin(at), []).append([at, _outline(at, turn, half), half.length()])

static func _outline(at: Vector2, turn: float, half: Vector2) -> PackedVector2Array:
	var ahead := _ahead(turn) * half.y
	var side := Streets._right(_ahead(turn)) * half.x
	return PackedVector2Array([at + ahead + side, at - ahead + side, at - ahead - side, at + ahead - side])

func _fits(at: Vector2, turn: float, half: Vector2) -> bool:
	var ahead := _ahead(turn)
	var side := Streets._right(ahead)
	var low := INF
	var high := -INF
	var steps := maxi(ceili(half.x / 0.4), 1)
	for i in range(-steps, steps + 1):
		for k in [-1.0, 0.0, 1.0]:
			var p: Vector2 = at + side * half.x * i / steps + ahead * half.y * k
			if _streets._is_house.call(p) or _streets._road_at(p) > -0.1 or _streets._rail_at(p) < 1.6 or Quays.depth(p) > -0.3 or not City.AREA.grow(-6.0).has_point(p):
				return false
			low = minf(low, Terrain.height(p.x, p.y))
			high = maxf(high, Terrain.height(p.x, p.y))
	if high - low > 0.35:
		return false
	for spot: Array in _rounds:
		var to: Vector2 = spot[0] - at
		if Vector2(maxf(absf(to.dot(side)) - half.x, 0.0), maxf(absf(to.dot(ahead)) - half.y, 0.0)).length() < spot[1]:
			return false
	for steps_up: Array in City.STEPS:
		for i in range(1, steps_up.size() - 1):
			if Geometry2D.get_closest_point_to_segment(at, Crowd.flat(steps_up[i]), Crowd.flat(steps_up[i + 1])).distance_to(at) < steps_up[0] + half.x:
				return false
	var outline := _outline(at, turn, half)
	var cell := _bin(at)
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			var key := Vector2i(x, y)
			for list: Array in [[_air, _streets._posts.get(key, [])], [1.2, _lanes.get(key, [])]]:
				for p: Vector2 in list[1]:
					if absf((p - at).dot(side)) < half.x + list[0] and absf((p - at).dot(ahead)) < half.y + list[0]:
						return false
			for other: Array in _taken.get(key, []):
				if other[0].distance_to(at) < other[2] + half.length() and not Geometry2D.intersect_polygons(outline, other[1]).is_empty():
					return false
	return true

## Rechteck um einen Umriss, ausgerichtet an der längsten Kante: [Mitte, Richtung, halbe Länge, halbe Breite]
static func _box_around(line: PackedVector2Array) -> Array:
	if line.size() == 1:
		return [line[0], Vector2.RIGHT, 0.0, 0.0]
	var along := Vector2.RIGHT
	var longest := 0.0
	for i in line.size() - 1:
		if line[i].distance_to(line[i + 1]) > longest:
			longest = line[i].distance_to(line[i + 1])
			along = line[i].direction_to(line[i + 1])
	var box := Rect2(line[0].dot(along), line[0].dot(Streets._right(along)), 0.0, 0.0)
	for p in line:
		box = box.expand(Vector2(p.dot(along), p.dot(Streets._right(along))))
	if box.size.y > box.size.x:
		along = Streets._right(along)
		box = Rect2(box.position.y, -box.end.x, box.size.y, box.size.x)
	return [along * box.get_center().x + Streets._right(along) * box.get_center().y, along, box.size.x / 2.0, box.size.y / 2.0]
