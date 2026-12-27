extends RefCounted
## Fahrspuren für den Verkehr: aus den Straßen von OpenStreetMap, der fertigen Bodenkarte und den Parkplätzen entsteht
## assets/stadt/strassen.json. Aufgerufen von gebiet_bauen.gd, einzeln mit
## godot --headless --path . --script werkzeuge/gebiet_bauen.gd -- --nur-strassen
##
## Jede Spur ist eine Zeile [Tempo in m/s, Rang, Kreuzung oder -1, [Nummern der Anschlüsse], [Ost, Nord, Ost, Nord ...],
## Zufahrt oder -1].
## Die Punkte liegen gleich weit auseinander, etwa alle zwei Meter. Bögen über Kreuzungen sind eigene Spuren. Spuren
## ohne Anschluss führen aus dem Gebiet hinaus. Von jeder Spur kommt man zu jeder anderen, wenn man die Welt draußen mitzählt.
## Je Richtung gibt es eine Spur. Vor Kreuzungen mit aufgemalten Pfeilen teilt sie sich in eine je Fahrstreifen, jede führt
## nur in die Richtungen auf ihrem Pfeil weiter. Alle Spuren derselben Zufahrt tragen dieselbe Nummer.

const OUT := "res://assets/stadt/strassen.json"
const RANKS := {primary = 4, primary_link = 4, secondary = 4, secondary_link = 4, tertiary = 3, tertiary_link = 3, unclassified = 2, residential = 2, living_street = 1}
const USUAL := {4: 13.0, 3: 11.0, 2: 8.3, 1: 3.5}  # Tempo in m/s, wo keines angegeben ist
const COBBLES := ["sett", "cobblestone", "unhewn_cobblestone", "paving_stones", "bricks", "concrete:plates"]
const STEP := 2.0      # Abstand der Punkte
const BEYOND := 45.0   # so weit fahren die Autos über den Rand des Spielgebiets hinaus
const LANE := 2.3      # so breit muss eine Spur mindestens sein
const APART := 2.4     # so weit liegen zwei Spuren nebeneinander mindestens auseinander
const PX := 2.5        # Bildpunkte der Bodenkarte je Meter
const BIKE := 1.7      # Breite eines Radstreifens
const GUTTER := 0.2    # Rinne zwischen Bordstein und Fahrbahn
const CROSSING := 2.0  # halbe Breite eines Überwegs
const EARLY := 5       # so viele Punkte vorher ziehen sich neue Fahrstreifen auf
const AIMS := {sharp_left = -130.0, left = -85.0, slight_left = -40.0, through = 0.0, slight_right = 40.0, right = 85.0, sharp_right = 130.0}  # Pfeile in Grad nach rechts
const BESIDE := 70.0   # weiter darf eine Ausfahrt nicht neben der Richtung des Pfeils liegen
const BRANCH := Vector2i.MAX  # Knoten, an dem sich eine Spur in ihre Fahrstreifen teilt

## Querschnitt einer Straße: Fahrstreifen, Radstreifen und Parkstreifen. Bei Paaren steht zuerst, was links liegt oder
## gegen die Richtung der Linie führt.
class Profile:
	var lanes := Vector2i(1, 1)
	var bikes := Vector2i.ZERO     # 1 = Schutzstreifen, gestrichelt, 2 = Radfahrstreifen
	var bike_width := Vector2.ZERO
	var parking := Vector2.ZERO    # Breite in Metern
	var turns := [PackedStringArray(), PackedStringArray()]  # Pfeile je Fahrstreifen, in Fahrtrichtung von links nach rechts
	var marked := false            # hat Fahrbahnmarkierungen
	var split := true              # hat eine Mittellinie

	func turned() -> Profile:
		var out := Profile.new()
		out.lanes = Vector2i(lanes.y, lanes.x)
		out.bikes = Vector2i(bikes.y, bikes.x)
		out.bike_width = Vector2(bike_width.y, bike_width.x)
		out.parking = Vector2(parking.y, parking.x)
		out.turns = [turns[1], turns[0]]
		out.marked = marked
		out.split = split
		return out

class Road:
	var line := PackedVector2Array()
	var oneway := false
	var speed := 8.0
	var rank := 2
	var from := Vector2i.ZERO
	var to := Vector2i.ZERO
	var lanes := [null, null]  # Spur in Richtung der Linie, Spur dagegen
	var width := 0.0  # nutzbare Breite
	var narrow := false  # kein Platz für Gegenverkehr
	var bridge := false
	var parts := []      # [Länge, Querschnitt], der Reihe nach
	var middle := PackedVector2Array()  # Mittellinie mit einem Punkt je STEP
	var plans: Array[Profile] = []      # Querschnitt an jedem dieser Punkte, an den Platz angepasst
	var cuts: Array[PackedFloat32Array] = []  # Grenzen der Fahrstreifen von links nach rechts, gemessen nach rechts
	var curbs := PackedVector2Array()   # Bordsteine links (negativ) und rechts
	var asides := [PackedFloat32Array(), PackedFloat32Array()]  # Abstand der beiden Spuren von der Mittellinie nach rechts
	var free := [[], []]  # rechts und links von Inseln und Hindernissen befahrbar, ebenso gemessen: [Anfang, Ende]
	var ends := [0, 0]   # so viele Punkte vor dem Anfang und dem Ende hören die Spuren auf
	var signals := [false, false]  # Ampel an Anfang und Ende, für den Verkehr dorthin

class Lane:
	var points := PackedVector2Array()
	var speed := 8.0
	var rank := 2
	var knot := -1
	var next: Array[Lane] = []
	var road: Road
	var from := Vector2i.ZERO
	var to := Vector2i.ZERO
	var entry := false  # kommt von draußen
	var exit := false   # führt nach draußen
	var splits := false  # teilt sich in die Fahrstreifen auf, die in next stehen
	var turns := PackedStringArray()  # Pfeile auf diesem Fahrstreifen, leer = in jede Richtung
	var strips: Array[Lane] = []  # alle Fahrstreifen derselben Zufahrt von links nach rechts, auch dieser

var _ground: PackedByteArray
var _side := 0
var _cars: Array = []  # Parkplätze: [Stelle, Richtung]
var _posts := {}  # Feld von 8 m -> Bäume, Laternen und Stücke von Mauern, Zäunen und Stegen
var _decks := []  # Stege wie in stadt.json
var _is_house: Callable
var _beside := {}  # Feld von 8 m -> [Punkt, Richtung, Fahrstreifen, gepflastert] aller Fahrbahnen
var _halts := {}   # Überwege und Ampeln: Punkt -> [Überweg, Ampel, Fahrtrichtung oder null, für die sie gilt]
var _rails: Array[PackedVector2Array] = []
var _roads: Array[Road] = []
var _nodes := {}  # Punkt -> [Straße, ob sie dort beginnt]
var _lanes: Array[Lane] = []
var _approaches := 0  # Zufahrten mit mehreren Fahrstreifen
var _split := 0       # so viele davon haben je Fahrstreifen eine Spur

func build(ways: Array[Dictionary], nodes: Array[Dictionary], is_house: Callable) -> void:
	_is_house = is_house
	var along := {}  # Punkt -> Richtung der Straße
	for way in ways:
		if way.tags.get("highway") in RANKS:
			for i in way.line.size():
				along[key(way.line[i])] = _tangent(way.line, i)
	for node in nodes:
		var kind := crossing_kind(node.tags)
		var signal_here: bool = node.tags.get("highway") == "traffic_signals" or node.tags.get("crossing") == "traffic_signals"
		if kind != "" or signal_here:
			var side: float = {forward = 1.0, backward = -1.0}.get(node.tags.get("traffic_signals:direction", node.tags.get("direction")), 0.0)
			_halts[key(node.at)] = [kind != "", signal_here, along.get(key(node.at), Vector2.ZERO) * side]
	var image := Image.load_from_file(ProjectSettings.globalize_path("res://assets/stadt/boden_sdf.png"))
	image.convert(Image.FORMAT_RGBA8)
	_ground = image.get_data()
	_side = image.get_width()
	var town: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/stadt/stadt.json"))
	for p: Array in town.parkplaetze:
		_cars.append([Vector2(p[0], -p[1]), Vector2.from_angle(deg_to_rad(-90.0 - p[2]))])
	for p: Array in town.baeume + town.laternen:
		_add_post(Vector2(p[0], -p[1]))
	for wall: Array in town.mauern:
		var run: Array = wall[2]
		for p in _resample(PackedVector2Array(range(0, run.size(), 2).map(func(i): return Vector2(run[i], -run[i + 1]))), 0.8):
			_add_post(p)
	_decks = town.stege
	for deck: Array in _decks:  # manche ragen in die Gasse hinein
		var a := Vector2(deck[0], -deck[1])
		var b := Vector2(deck[2], -deck[3])
		for p in _resample(PackedVector2Array([a, b]), 0.8):
			for side in [-1.0, 1.0]:
				_add_post(p + _right((b - a).normalized()) * side * deck[4])
	for line: Dictionary in town.linien:
		_rails.append(_resample(PackedVector2Array(line.punkte.map(func(p): return Vector2(p[0], -p[1]))), 4.0))
	_collect(ways)
	_note_roads(ways)
	_join_up()
	_drop_underpasses()
	for road in _roads:
		_lay_out(road)
	_part_ways()
	_turn_narrow_ones()
	_cross()
	_keep_connected()
	_write()

func _add_post(p: Vector2) -> void:
	_posts.get_or_add(Vector2i((p / 8.0).floor()), []).append(p)

static func key(p: Vector2) -> Vector2i:
	return Vector2i((p * 10.0).round())

static func _right(v: Vector2) -> Vector2:
	return Vector2(-v.y, v.x)

# ---------------------------------------------------------------- Straßen

static func _is_drivable(tags: Dictionary) -> bool:
	if tags.get("highway") not in RANKS or tags.get("tunnel", "no") != "no" or tags.get("covered", "no") != "no" or int(tags.get("layer", "0")) < 0:
		return false
	for who in ["access", "vehicle", "motor_vehicle", "motorcar"]:
		if tags.get(who, "yes") in ["no", "private", "agricultural", "forestry"]:
			return false
	return true

# ---------------------------------------------------------------- Querschnitt

## Breite des Parkstreifens auf dieser Seite, left oder right
static func parking_width(tags: Dictionary, side: String) -> float:
	for which in [side, "both"]:
		if tags.get("parking:" + which, "no") not in ["no", "separate"]:
			return 4.2 if tags.get("parking:%s:orientation" % which) in ["perpendicular", "diagonal"] else 2.0
	return 0.0

## Radstreifen auf der Fahrbahn links oder rechts: 0 keiner, 1 Schutzstreifen, 2 Radfahrstreifen
static func bike_lane(tags: Dictionary, side: String) -> int:
	for which in [":" + side, ":both", ""]:
		if tags.has("cycleway" + which):
			if tags["cycleway" + which] != "lane" or which == "" and side == "left" and tags.get("oneway", "no") != "no":
				return 0
			return 1 if tags.get("cycleway%s:lane" % which) == "advisory" else 2
	return 0

static func _profile(tags: Dictionary) -> Profile:
	var out := Profile.new()
	var all := int(tags.get("lanes", "0"))
	if tags.get("oneway", "no") in ["yes", "-1"] or tags.get("junction") == "roundabout":
		out.lanes = Vector2i(0, maxi(all, 1))
		out.turns[1] = tags.get("turn:lanes", "").split("|", false)
	else:
		var fore := int(tags.get("lanes:forward", "0"))
		var back := int(tags.get("lanes:backward", str(all - fore if fore else all / 2)))
		out.lanes = Vector2i(maxi(back, 1), maxi(fore if fore else all - back, 1))
		out.turns = [tags.get("turn:lanes:backward", "").split("|", false), tags.get("turn:lanes:forward", "").split("|", false)]
		out.split = all != 1
	for i in 2:
		if out.turns[i].size() != out.lanes[i]:
			out.turns[i] = PackedStringArray()
		out.bikes[i] = bike_lane(tags, ["left", "right"][i])
		out.parking[i] = parking_width(tags, ["left", "right"][i])
	# In Wohnstraßen steht es dabei, wenn etwas auf der Fahrbahn aufgemalt ist, auf Pflaster nie
	var usual: bool = RANKS[tags.highway] > 2 and (all > 1 or out.bikes != Vector2i.ZERO) or out.turns[0] or out.turns[1]
	out.marked = tags.get("lane_markings", "yes" if usual else "no") == "yes" and tags.get("surface", "asphalt") not in COBBLES
	return out

## Markierung eines Überwegs: Zebrastreifen, Furt oder keine
static func crossing_kind(tags: Dictionary) -> String:
	if tags.get("highway") != "crossing" or tags.get("crossing:markings") == "no":
		return ""
	if tags.has("crossing:markings"):
		return "zebra" if tags["crossing:markings"] == "zebra" else "furt"
	return {traffic_signals = "furt", uncontrolled = "zebra", zebra = "zebra", marked = "zebra"}.get(tags.get("crossing"), "")

## Alle Fahrbahnen merken, auch gesperrte. Gehen zwei ineinander über, reicht jede nur bis zur Grenze dazwischen.
func _note_roads(ways: Array[Dictionary]) -> void:
	for way in ways:
		var tags: Dictionary = way.tags
		if tags.get("highway") not in RANKS and tags.get("highway") not in ["service", "busway"] or tags.get("tunnel", "no") != "no" or way.line.size() < 2:
			continue
		var line := _resample(way.line, STEP)
		for i in line.size():
			_beside.get_or_add(Vector2i((line[i] / 8.0).floor()), []).append([line[i], _tangent(line, i), maxi(int(tags.get("lanes", "1")), 1), tags.get("surface", "asphalt") in COBBLES])

## Abstand bis zum Bordstein in Richtung out, höchstens 16 m
func _curb(p: Vector2, out: Vector2, along: Vector2, lanes: int) -> float:
	var most := 16.0
	var cell := Vector2i((p / 8.0).floor())
	for x in range(cell.x - 2, cell.x + 3):
		for y in range(cell.y - 2, cell.y + 3):
			for other: Array in _beside.get(Vector2i(x, y), []):
				var aside: float = (other[0] - p).dot(out)
				if aside > 1.5 and absf((other[0] - p).dot(along)) < 2.0 and absf(other[1].dot(along)) > 0.8:
					most = minf(most, aside * lanes / (lanes + other[2]))
	var before := _road_at(p)
	var on := before >= 0.0
	for k in range(1, int(most / 0.2)):
		var here := _road_at(p + out * k * 0.2)
		if on and (here < 0.0 or _is_house.call(p + out * k * 0.2)):
			return (k - 1 + clampf(before / maxf(before - here, 0.01), 0.0, 1.0)) * 0.2
		if not on and here < 0.0 and k > 13:
			return 0.0
		on = on or here >= 0.0
		before = here
	return most

## Fahrstreifen einteilen: was an jedem Punkt der Mittellinie wo liegt
func _divide(road: Road) -> void:
	var total := 0.0
	for part: Array in road.parts:
		total += part[0]
	var bounds := [0]
	var done := 0.0
	for part: Array in road.parts:
		done += part[0]
		bounds.append(maxi(bounds[-1], roundi(done / total * road.middle.size())))
	# Zusätzliche Fahrstreifen beginnen etwas früher als angegeben, dann sind sie bis zum ersten Pfeil ganz da
	for n in range(1, road.parts.size()):
		var gain := _lane_count(road.parts[n][1]) - _lane_count(road.parts[n - 1][1])
		if gain > 0 and bounds[n] - bounds[n - 1] > 2 * EARLY:
			bounds[n] -= EARLY
		elif gain < 0 and bounds[n + 1] - bounds[n] > 2 * EARLY:
			bounds[n] += EARLY
	for n in road.parts.size():
		if bounds[n + 1] > bounds[n]:
			_divide_part(road, road.parts[n][1], bounds[n], bounds[n + 1])

static func _lane_count(profile: Profile) -> int:
	return profile.lanes.x + profile.lanes.y

func _divide_part(road: Road, profile: Profile, first: int, last: int) -> void:
	var sides := [PackedFloat32Array(), PackedFloat32Array()]
	var usual := Vector2.ZERO
	var inner := City.AREA.grow(-1.0)
	for s in 2:
		for i in range(first, last):
			var along := _tangent(road.middle, i)
			sides[s].append(_curb(road.middle[i], _right(along) * (s * 2.0 - 1.0), along, profile.lanes.x + profile.lanes.y) if inner.has_point(road.middle[i]) else 3.2)
		var sorted: PackedFloat32Array = sides[s].duplicate()
		sorted.sort()
		usual[s] = sorted[int(sorted.size() * 0.4)]  # an Einmündungen reicht die Fahrbahn scheinbar weiter
		for i in sides[s].size():
			sides[s][i] = clampf(sides[s][i], usual[s] - 0.8, usual[s] + 0.4)
		sides[s] = _smooth_values(sides[s], 40)
	var plan := _fit(profile, usual.x + usual.y - 2.0 * GUTTER)
	var count := plan.lanes.x + plan.lanes.y
	for i in last - first:
		road.plans.append(plan)
		road.curbs.append(Vector2(-sides[0][i], sides[1][i]))
		var from := road.curbs[-1].x + GUTTER + plan.parking.x + plan.bike_width.x
		var to := road.curbs[-1].y - GUTTER - plan.parking.y - plan.bike_width.y
		road.cuts.append(PackedFloat32Array(range(count + 1).map(func(k): return lerpf(from, to, float(k) / count))))

## Reicht der Platz nicht für alles, fallen erst die Parkstreifen weg, dann einzelne Fahrstreifen, zuletzt die Radstreifen
static func _fit(profile: Profile, room: float) -> Profile:
	var out := profile.turned().turned()
	for s in 2:
		out.bike_width[s] = BIKE if out.bikes[s] else 0.0
	var bikes := out.bike_width.x + out.bike_width.y
	if room - bikes - out.parking.x - out.parking.y < (out.lanes.x + out.lanes.y) * 2.7:
		out.parking = Vector2.ZERO
	if room - bikes < (out.lanes.x + out.lanes.y) * 2.6:
		out.bike_width *= 0.8
		bikes *= 0.8
	while room - bikes - out.parking.x - out.parking.y < (out.lanes.x + out.lanes.y) * 2.4:
		var d := 1 if out.lanes.y >= out.lanes.x else 0
		if out.lanes[d] < 2:
			out.split = false
			if room - bikes < 3.2:
				out.bikes = Vector2i.ZERO
				out.bike_width = Vector2.ZERO
			break
		out.lanes[d] -= 1
		out.turns[d] = PackedStringArray()
	return out

## Mitte des Fahrstreifens, den die Autos benutzen: der rechte, wo Pfeile aufgemalt sind, der rechte von denen, die
## geradeaus führen. d = 0 in Richtung der Linie, NAN ohne Markierung.
static func _drive_at(road: Road, i: int, d: int) -> float:
	if road.plans.is_empty() or not road.plans[i].marked or not road.plans[i].split:
		return NAN
	var plan := road.plans[i]
	var turns: PackedStringArray = plan.turns[1 - d]
	var pick := 0
	for k in turns.size():
		if "through" in turns[turns.size() - 1 - k] or turns[turns.size() - 1 - k] == "none":
			pick = k
			break
	if d == 0:
		pick = plan.lanes.x + plan.lanes.y - 1 - pick
	return (road.cuts[i][pick] + road.cuts[i][pick + 1]) / 2.0

# ---------------------------------------------------------------- Netz

## Straßen an jeder Abzweigung teilen
func _collect(ways: Array[Dictionary]) -> void:
	var used := {}
	var open := ways.filter(func(w): return _is_drivable(w.tags) and w.line.size() > 1)
	for way in open:
		for i in way.line.size():
			var k := key(way.line[i])
			used[k] = used.get(k, 0) + (2 if i in [0, way.line.size() - 1] else 1)
	var world := City.AREA.grow(BEYOND)
	for way in open:
		var tags: Dictionary = way.tags
		var line: PackedVector2Array = way.line.duplicate()
		if tags.get("oneway") == "-1":
			line.reverse()
		var run := PackedVector2Array()
		for i in line.size():
			var inside := world.has_point(line[i])
			if i > 0 and inside != world.has_point(line[i - 1]):  # am Rand abschneiden
				var cut := _border(line[i - 1], line[i], world)
				run.append(cut)
				if not inside:
					_add_road(run, tags)
					run = PackedVector2Array()
			if inside:
				run.append(line[i])
				if used[key(line[i])] > 1 and run.size() > 1:
					_add_road(run, tags)
					run = PackedVector2Array([line[i]])
		_add_road(run, tags)

static func _border(a: Vector2, b: Vector2, box: Rect2) -> Vector2:
	var low := 0.0
	var high := 1.0
	for i in 20:
		var t := (low + high) / 2.0
		if box.has_point(a.lerp(b, t)) == box.has_point(a):
			low = t
		else:
			high = t
	return a.lerp(b, low)

func _add_road(line: PackedVector2Array, tags: Dictionary) -> void:
	if line.size() < 2 or key(line[0]) == key(line[-1]):
		return
	var road := Road.new()
	road.line = line
	road.oneway = tags.get("oneway", "no") in ["yes", "-1"] or tags.get("junction") == "roundabout"
	road.rank = RANKS[tags.highway]
	road.bridge = tags.get("bridge", "no") != "no"
	road.parts = [[_length(line), _profile(tags)]]
	road.speed = USUAL[road.rank]
	if tags.get("maxspeed", "").is_valid_int():
		road.speed = maxf(int(tags.maxspeed) / 3.6 * 0.94, 3.5)
	_enter(road)

func _enter(road: Road) -> void:
	road.from = key(road.line[0])
	road.to = key(road.line[-1])
	_roads.append(road)
	_nodes.get_or_add(road.from, []).append(road)
	_nodes.get_or_add(road.to, []).append(road)

func _leave(road: Road) -> void:
	_roads.erase(road)
	_nodes[road.from].erase(road)
	_nodes[road.to].erase(road)

## Stücke, die ohne Abzweigung aneinanderstoßen, werden eine Straße
func _join_up() -> void:
	for k: Vector2i in _nodes.keys():
		var here: Array = _nodes[k]
		if here.size() != 2 or here[0] == here[1]:
			continue
		var a: Road = here[0]
		var b: Road = here[1]
		if a.oneway != b.oneway or a.from == b.from and a.to == b.to or a.from == b.to and a.to == b.from:
			continue
		if a.oneway:
			if a.to != k:
				var swap := a
				a = b
				b = swap
			if a.to != k or b.from != k:
				continue
		var first := a.line.duplicate()
		var second := b.line.duplicate()
		if a.from == k:
			first.reverse()
			_turn_parts(a)
		if b.to == k:
			second.reverse()
			_turn_parts(b)
		var road := Road.new()
		road.parts = a.parts + b.parts
		road.oneway = a.oneway
		road.line = first + second.slice(1)
		var share := _length(first) / (_length(first) + _length(second))
		road.speed = lerpf(b.speed, a.speed, share)
		road.bridge = a.bridge or b.bridge
		road.rank = a.rank if share > 0.5 else b.rank
		_leave(a)
		_leave(b)
		_enter(road)

static func _turn_parts(road: Road) -> void:
	road.parts.reverse()
	road.parts = road.parts.map(func(part): return [part[0], part[1].turned()])

## Der Boden hat im Spiel nur eine Ebene. Wo eine Straße unter einer anderen hindurchführt, fährt dort niemand.
func _drop_underpasses() -> void:
	var below := {}
	for i in _roads.size():
		for k in range(i + 1, _roads.size()):
			var a := _roads[i]
			var b := _roads[k]
			if a.bridge != b.bridge and _crosses(a.line, b.line):
				below[b if a.bridge else a] = true
	for road: Road in below:
		_leave(road)

static func _crosses(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for i in a.size() - 1:
		for k in b.size() - 1:
			var at: Variant = Geometry2D.segment_intersects_segment(a[i], a[i + 1], b[k], b[k + 1])
			if at != null and [a[0], a[-1], b[0], b[-1]].all(func(end: Vector2): return end.distance_to(at) > 1.0):
				return true
	return false

# ---------------------------------------------------------------- Spuren einer Straße

static func _length(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i in line.size() - 1:
		sum += line[i].distance_to(line[i + 1])
	return sum

## Gleich weit auseinander liegende Punkte, die Enden bleiben
static func _resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var total := _length(line)
	var count := maxi(1, roundi(total / step))
	var out := PackedVector2Array([line[0]])
	var i := 0
	var done := 0.0
	for k in range(1, count):
		var want := total * k / count
		while i < line.size() - 2 and done + line[i].distance_to(line[i + 1]) < want:
			done += line[i].distance_to(line[i + 1])
			i += 1
		out.append(line[i].lerp(line[i + 1], (want - done) / maxf(line[i].distance_to(line[i + 1]), 0.001)))
	out.append(line[-1])
	return out

static func _smooth(line: PackedVector2Array, rounds: int) -> PackedVector2Array:
	var out := line.duplicate()
	for r in rounds:
		var before := out.duplicate()
		for i in range(1, line.size() - 1):
			out[i] = before[i] * 0.5 + (before[i - 1] + before[i + 1]) * 0.25
	return out

static func _smooth_values(list: PackedFloat32Array, rounds: int) -> PackedFloat32Array:
	var out := list.duplicate()
	for r in rounds:
		var before := out.duplicate()
		for i in list.size():
			out[i] = before[i] * 0.5 + (before[maxi(i - 1, 0)] + before[mini(i + 1, list.size() - 1)]) * 0.25
	return out

## Abstand zum Fahrbahnrand in Metern, innen positiv, höchstens 4
func _road_at(p: Vector2) -> float:
	var q := Vector2i((p - City.AREA.position) * PX).clamp(Vector2i.ZERO, Vector2i(_side - 1, _side - 1))
	return (_ground[(q.y * _side + q.x) * 4] - 127.5) * 8.0 / 255.0

## Abstand zur nächsten Gleismitte in Metern, höchstens 4
func _rail_at(p: Vector2) -> float:
	var q := Vector2i((p - City.AREA.position) * PX).clamp(Vector2i.ZERO, Vector2i(_side - 1, _side - 1))
	return _ground[(q.y * _side + q.x) * 4 + 3] / 63.75

static func _tangent(line: PackedVector2Array, i: int) -> Vector2:
	return (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()

## Freier Streifen neben der Straßenmitte: x = Anfang, y = Ende. Er endet am Rand, an einer Hauswand, einem Pfosten oder
## einem parkenden Auto. Liegt mitten auf der Straße eine Verkehrsinsel oder steht dort ein Baum, beginnt er erst dahinter.
func _room(p: Vector2, along: Vector2, side: float, near: Array) -> Vector2:
	var out := _right(along) * side
	var inner := 0.0
	while inner < 2.6 and _road_at(p + out * inner) < 0.0:
		inner += 0.2
	if inner >= 2.6:
		return Vector2.ZERO
	var free := 8.0
	for k in range(roundi(inner / 0.2), 41):
		if _road_at(p + out * k * 0.2) < 0.0:
			free = (k - 0.5) * 0.2
			break
		if _is_house.call(p + out * k * 0.2):
			free = k * 0.2 - 0.4
			break
	var cell := Vector2i((p / 8.0).floor())
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			for post: Vector2 in _posts.get(Vector2i(x, y), []):
				var aside := (post - p).dot(out)
				if absf((post - p).dot(along)) > 1.4 or aside < -0.4:
					continue
				if aside < 1.4:
					inner = maxf(inner, aside + 0.4)
				else:
					free = minf(free, aside - 0.4)
	for car: Array in near:
		var d: Vector2 = car[0] - p
		if absf(d.dot(along)) < 5.0 and d.dot(out) > 0.4:
			free = minf(free, d.dot(out) - 1.15)
	return Vector2(inner, free) if free > inner else Vector2.ZERO

## Engste Stelle im Umkreis von sechs Metern, danach geglättet
static func _narrowest(list: PackedFloat32Array, most: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in list.size():
		var least := most
		for k in range(maxi(0, i - 3), mini(list.size(), i + 4)):
			least = minf(least, list[k])
		out.append(least)
	return _smooth_values(out, 6)

func _lay_out(road: Road) -> void:
	var middle := _smooth(_resample(road.line, STEP), 4)
	var count := middle.size()
	road.middle = middle
	if road.parts.any(func(part): return part[1].marked):
		_divide(road)
	var box := Rect2(middle[0], Vector2.ZERO)
	for p in middle:
		box = box.expand(p)
	var near := _cars.filter(func(c): return box.grow(9.0).has_point(c[0]))
	var inner := [PackedFloat32Array(), PackedFloat32Array()]  # rechts und links, als negative Zahl
	var outer := [PackedFloat32Array(), PackedFloat32Array()]
	for i in count:
		for s in 2:
			var free := Vector2(0.0, 3.2 if road.rank > 1 else 2.6)
			if City.AREA.grow(-1.0).has_point(middle[i]):
				free = _room(middle[i], _tangent(middle, i), 1.0 if s == 0 else -1.0, near)
			inner[s].append(-free.x)
			outer[s].append(free.y)
	for s in 2:
		var sorted: PackedFloat32Array = outer[s].duplicate()
		sorted.sort()
		inner[s] = _narrowest(inner[s], 0.0)
		outer[s] = _narrowest(outer[s], sorted[count / 2] + 0.6)  # an Einmündungen reicht die Fahrbahn scheinbar weiter
	# Streifen für zwei Spuren und für eine einzelne, gemessen nach rechts: [Anfang, Ende]
	var pair := [[], []]
	var alone := []
	road.width = INF
	var both := INF
	for i in count:
		var shift: float = (outer[0][i] - outer[1][i]) / 2.0
		var right := Vector2(maxf(shift, -inner[0][i]), outer[0][i])
		var left := Vector2(-outer[1][i], minf(shift, inner[1][i]))
		pair[0].append(right)
		pair[1].append(left)
		var one := Vector2(left.x, right.y)
		var split: bool = inner[0][i] < -0.3 or inner[1][i] < -0.3
		road.free[0].append(Vector2(-inner[0][i], right.y) if split else one)
		road.free[1].append(Vector2(left.x, inner[1][i]) if split else one)
		if split:
			one = right if right.y - right.x > minf(LANE + 0.2, left.y - left.x) else left
		alone.append(one)
		if i > 1 and i < count - 2 or i == count / 2:
			road.width = minf(road.width, one.y - one.x)
			both = minf(both, 2.0 * minf(right.y - right.x, left.y - left.x))
	road.narrow = both < 2.0 * LANE
	if not road.oneway and not road.narrow:
		road.width = both
	if road.width < LANE:
		return
	for d in 2:
		if d == 1 and road.oneway:
			break
		var asides := PackedFloat32Array()
		var strips: Array = alone if road.oneway or road.narrow else pair[d]
		for i in count:
			var strip: Vector2 = strips[i]
			var width := strip.y - strip.x
			var aside := (strip.x + strip.y) / 2.0
			var wide := 6.0 if road.oneway or road.narrow else 4.5
			if width > wide:  # mehrere Spuren in eine Richtung: rechts fahren
				aside += lerpf(0.0, width / 2.0 - 1.9, clampf((width - wide) / 1.5, 0.0, 1.0)) * (1.0 if d == 0 else -1.0)
			var painted := _drive_at(road, i, d)
			asides.append(aside if is_nan(painted) else painted)
		if not road.plans.is_empty():
			asides = _smooth_values(asides, 18)  # wo die Zahl der Fahrstreifen wechselt, zieht man allmählich hinüber
			for i in count:
				var strip: Vector2 = strips[i]
				asides[i] = clampf(asides[i], strip.x + 1.05, strip.y - 1.05) if strip.y - strip.x > 2.1 else (strip.x + strip.y) / 2.0
		road.asides[d] = _smooth_values(asides, 3)
	if not road.oneway and not road.narrow:
		_spread(road)
	for d in 2:
		if road.asides[d].is_empty():
			continue
		var lane := Lane.new()
		for i in count:
			lane.points.append(middle[i] + _right(_tangent(middle, i)) * road.asides[d][i])
		if d == 1:
			lane.points.reverse()
		lane.speed = road.speed
		lane.rank = road.rank
		lane.road = road
		lane.from = road.from if d == 0 else road.to
		lane.to = road.to if d == 0 else road.from
		var world := City.AREA.grow(BEYOND - 1.0)
		lane.entry = not world.has_point(lane.points[0])
		lane.exit = not world.has_point(lane.points[-1])
		if not _meets_tram(lane.points) and not _leans(lane.points):
			road.lanes[d] = lane

## Spuren beider Richtungen, die sich zu nahe kommen, auseinanderrücken, soweit die Fahrbahn reicht
static func _spread(road: Road) -> void:
	var count := road.middle.size()
	var moves := [PackedFloat32Array(), PackedFloat32Array()]
	for i in count:
		var right := maxf(0.0, road.free[0][i].y - 1.0 - road.asides[0][i])
		var left := maxf(0.0, road.asides[1][i] - 1.0 - road.free[1][i].x)
		# Hat eine Richtung mehrere Fahrstreifen, zählt der innerste
		var first := minf(road.asides[0][i], _painted(road, i, 0, 0))
		var second := maxf(road.asides[1][i], _painted(road, i, 1, 0))
		var lack: float = maxf(0.0, APART - (first - road.asides[1][i]))

		var a := 0.0 if first < road.asides[0][i] else minf(right, maxf(lack / 2.0, lack - left))
		moves[1].append(-minf(left, lack - a))
		if second > road.asides[1][i]:
			a = maxf(a, minf(right, APART - (road.asides[0][i] - second)))
		moves[0].append(maxf(a, 0.0))
	for d in 2:
		var wide := PackedFloat32Array()
		for i in count:
			var near: Array = Array(moves[d].slice(maxi(0, i - 2), i + 3))
			wide.append(near.max() if d == 0 else near.min())
		wide = _smooth_values(wide, 4)
		for i in count:  # nicht näher an parkende Autos heran, als dort Platz ist
			if d == 0:
				road.asides[d][i] += minf(wide[i], maxf(0.0, road.free[d][i].y - 1.05 - road.asides[d][i]))
			else:
				road.asides[d][i] += maxf(wide[i], minf(0.0, road.free[d][i].x + 1.05 - road.asides[d][i]))

## Dasselbe für getrennte Fahrbahnen, die in einem Punkt zusammenkommen: Jede Spur weicht nach rechts aus.
func _part_ways() -> void:
	var there := {}  # Feld von 4 m -> [Punkt, Richtung, Straße]
	var single := _roads.filter(func(r): return r.oneway and r.lanes[0])
	for road: Road in single:
		var points: PackedVector2Array = road.lanes[0].points
		for i in points.size():
			there.get_or_add(Vector2i((points[i] / 4.0).floor()), []).append([points[i], _tangent(points, i), road])
	for road: Road in single:
		var points: PackedVector2Array = road.lanes[0].points
		var asides: PackedFloat32Array = road.asides[0]
		for i in points.size():
			var along := _tangent(points, i)
			var cell := Vector2i((points[i] / 4.0).floor())
			var lack := 0.0
			for x in range(cell.x - 1, cell.x + 2):
				for y in range(cell.y - 1, cell.y + 2):
					for other: Array in there.get(Vector2i(x, y), []):
						var d: Vector2 = other[0] - points[i]
						if other[2] != road and other[1].dot(along) < -0.7 and d.dot(_right(along)) < 0.5:
							lack = maxf(lack, APART - d.length())
			asides[i] += minf(lack / 2.0, maxf(0.0, road.free[0][i].y - 1.0 - asides[i]))
		road.asides[0] = _smooth_values(asides, 3)
		for i in points.size():
			points[i] = road.middle[i] + _right(_tangent(road.middle, i)) * road.asides[0][i]
		road.lanes[0].points = points

## Mitte des Fahrstreifens k, von links gezählt, gemessen nach rechts. Ohne Pfeile in dieser Richtung INF oder -INF.
static func _painted(road: Road, i: int, d: int, k: int) -> float:
	if road.plans.is_empty() or road.plans[i].turns[1 - d].is_empty():
		return INF if d == 0 else -INF
	var cut: int = road.plans[i].lanes.x + (k if d == 0 else -1 - k)
	return (road.cuts[i][cut] + road.cuts[i][cut + 1]) / 2.0

## Läge das Auto hier schief? An manchen Böschungen passt das Gelände nicht zur Straße.
func _leans(points: PackedVector2Array) -> bool:
	var bad := 0
	for i in points.size():
		var side := _right(_tangent(points, i)) * 0.85
		bad += int(absf(Terrain.height(points[i].x + side.x, points[i].y + side.y) - Terrain.height(points[i].x - side.x, points[i].y - side.y)) > 0.4)
	return bad > 1

## Käme auf dieser Spur eine Bahn entgegen?
func _meets_tram(points: PackedVector2Array) -> bool:
	return _against_trams(points) > 18.0

## So viele Meter weit führt diese Linie im Gleis einer Bahn entgegen
func _against_trams(points: PackedVector2Array) -> float:
	var metres := 0.0
	for i in range(1, points.size() - 1):
		if _rail_at(points[i]) < 2.4 and _is_against_tram(points[i], _tangent(points, i)):
			metres += points[i].distance_to(points[i - 1])
	return metres

func _is_against_tram(p: Vector2, along: Vector2) -> bool:
	for rail in _rails:
		for k in rail.size():
			if rail[k].distance_squared_to(p) < 9.0 and _tangent(rail, k).dot(along) < -0.7 and absf((rail[k] - p).dot(_right(along))) < 2.1:
				return true
	return false

## Straßen, in denen keine zwei Autos aneinander vorbeikommen, werden nur in einer Richtung befahren. Welche das ist,
## entscheidet, wie viel vom Netz dadurch zusammenhängt.
func _turn_narrow_ones() -> void:
	var narrow := _roads.filter(func(r): return r.lanes[0] and r.lanes[1] and r.narrow)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for road: Road in narrow:
		road.lanes[1 if rng.randf() < 0.5 else 0] = null
	var flip := func(road: Road) -> void:  # dieselbe Linie andersherum
		var d := 0 if road.lanes[0] else 1
		var lane: Lane = road.lanes[d]
		lane.points.reverse()
		var from := lane.from
		lane.from = lane.to
		lane.to = from
		var entry := lane.entry
		lane.entry = lane.exit
		lane.exit = entry
		road.lanes[d] = null
		road.lanes[1 - d] = lane
	var best := _reach()
	for i in 900 if narrow else 0:
		var pick: Array = [narrow[rng.randi() % narrow.size()]]
		if rng.randf() < 0.4:
			pick.append(narrow[rng.randi() % narrow.size()])
		if pick.size() == 2 and pick[0] == pick[1]:
			continue
		pick.map(flip)
		var now := _reach()
		if now >= best:
			best = now
		else:
			pick.map(flip)
	print("         %d schmale Straßen nur in einer Richtung, %.1f km Spuren hängen zusammen" % [narrow.size(), best / 1000.0])

## Länge aller Spuren, die im größten zusammenhängenden Netz liegen, nur nach den Knoten gerechnet
func _reach() -> float:
	var out := {}
	var into := {}
	var all: Array[Lane] = []
	for road in _roads:
		for lane in road.lanes:
			if lane:
				all.append(lane)
				var a: Vector2i = Vector2i.MAX if lane.entry else lane.from
				var b: Vector2i = Vector2i.MAX if lane.exit else lane.to
				out.get_or_add(a, []).append(b)
				into.get_or_add(b, []).append(a)
	var there := _flood(Vector2i.MAX, out)
	var back := _flood(Vector2i.MAX, into)
	var sum := 0.0
	for lane in all:
		var a: Vector2i = Vector2i.MAX if lane.entry else lane.from
		var b: Vector2i = Vector2i.MAX if lane.exit else lane.to
		if there.has(a) and back.has(b):
			sum += lane.points.size() * STEP
	return sum

static func _flood(start: Variant, links: Dictionary) -> Dictionary:
	var seen := {start: true}
	var open := [start]
	while open:
		for other in links.get(open.pop_back(), []):
			if not seen.has(other):
				seen[other] = true
				open.append(other)
	return seen

# ---------------------------------------------------------------- Kreuzungen

## Spuren vor den Kreuzungen enden lassen und mit Bögen verbinden
func _cross() -> void:
	var group := {}  # Knoten -> Kreuzung. Knoten dicht beieinander sind eine einzige, etwa bei getrennten Fahrbahnen
	var find := func(k: Vector2i) -> Vector2i:
		while group.get(k, k) != k:
			k = group[k]
		return k
	var trims := {}  # [Straße, Knoten] -> so weit vorher endet die Spur
	for k: Vector2i in _nodes:
		var arms: Array = _nodes[k].filter(func(r): return r.lanes[0] or r.lanes[1])
		for road: Road in arms:
			var trim := 2.0
			var mine := _heading(road, k)
			for other: Road in arms:
				if other != road and absf(mine.cross(_heading(other, k))) > 0.35 and arms.size() > 2:
					trim = maxf(trim, clampf(other.width / 2.0, 1.6, 7.0) / absf(mine.cross(_heading(other, k))) + 2.2)
			for lane in road.lanes:
				if lane and lane.to == k:
					trim = maxf(trim, _overlap(lane, arms))
			trims[[road, k]] = minf(minf(trim, 12.0), _length(road.line) * 0.42)
	for road in _roads:
		if road.lanes[0] or road.lanes[1]:
			_mind_crossings(road, trims)
	for road in _roads:
		if (road.lanes[0] or road.lanes[1]) and _length(road.line) - trims[[road, road.from]] - trims[[road, road.to]] < 9.0 and _nodes[road.from].size() > 2 and _nodes[road.to].size() > 2:
			group[find.call(road.from)] = find.call(road.to)
	var ids := {}
	var guided := {}  # Kreuzungen mit Ampel oder Pfeilen: Dort führt von jeder Zufahrt zu jeder Ausfahrt genau ein Bogen
	for road in _roads:
		for d in 2:
			var lane: Lane = road.lanes[d]
			if lane == null:
				continue
			var most: int = maxi(0, (lane.points.size() - 2) / 2)
			var a: int = 0 if lane.entry else mini(roundi(trims[[road, lane.from]] / STEP), most)
			var b: int = 0 if lane.exit else mini(roundi(trims[[road, lane.to]] / STEP), most)
			lane.points = lane.points.slice(a, lane.points.size() - b)
			road.ends = [a, b] if lane.from == road.from else [b, a]
			_lanes.append(lane)
			if find.call(lane.from) == find.call(lane.to):
				lane.knot = ids.get_or_add(find.call(lane.from), ids.size())
				continue
			if not lane.exit:
				var knot := lane.to
				_fan_out(lane, d, a, b)
				if (road.signals[1 - d] or not lane.strips.is_empty()) and _nodes[knot].filter(func(r): return r.lanes[0] or r.lanes[1]).size() > 2:
					guided[find.call(knot)] = true
	var leaving := {}
	for lane in _lanes:
		if not lane.entry and lane.from != BRANCH:
			leaving.get_or_add(lane.from, []).append(lane)
	for lane: Lane in _lanes.duplicate():
		if lane.exit or lane.splits:
			continue
		if guided.has(find.call(lane.to)):
			if lane.knot < 0 and (lane.strips.is_empty() or lane.strips[0] == lane):
				_lead_over(lane, leaving, ids.get_or_add(find.call(lane.to), ids.size()))
			continue
		var plain: bool = _nodes[lane.to].filter(func(r): return r.lanes[0] or r.lanes[1]).size() < 3
		for onward: Lane in leaving.get(lane.to, []):
			if not _follows(lane, onward):
				continue
			var a := lane.points[-1]
			var b := onward.points[0]
			var d0 := _tangent(lane.points, lane.points.size() - 1)
			var d1 := _tangent(onward.points, 0)
			var pull := a.distance_to(b) * (0.36 if d0.dot(d1) > 0.3 else 0.5)
			_connect(lane, onward, _bend(a, a + d0 * pull, b - d1 * pull, b), -1 if plain and lane.knot < 0 and onward.knot < 0 else ids.get_or_add(find.call(lane.to), ids.size()))

## Treffen sich getrennte Fahrbahnen in einem Punkt, liegen die Spuren dort aufeinander. So weit davor muss man warten,
## damit der Gegenverkehr vorbeikommt.
static func _overlap(lane: Lane, arms: Array) -> float:
	for other: Road in arms:
		for onward in other.lanes:
			if other != lane.road and onward and onward.from == lane.to and _heading(other, lane.to).dot(_heading(lane.road, lane.to)) > 0.7:
				for j in mini(7, lane.points.size()):
					if Array(onward.points.slice(0, 12)).all(func(p): return p.distance_to(lane.points[-1 - j]) > APART - 0.2):
						return j * STEP
				return 12.0
	return 0.0

static func _follows(lane: Lane, onward: Lane) -> bool:
	return onward.road != lane.road and _tangent(lane.points, lane.points.size() - 1).dot(_tangent(onward.points, 0)) >= -0.8

static func _bend(a: Vector2, by_a: Vector2, by_b: Vector2, b: Vector2) -> PackedVector2Array:
	if a.distance_to(b) <= STEP:
		return PackedVector2Array([a, b])
	var out := PackedVector2Array()
	for i in 13:
		out.append(a.bezier_interpolate(by_a, by_b, b, i / 12.0))
	return _resample(out, STEP)

func _connect(lane: Lane, onward: Lane, points: PackedVector2Array, knot: int) -> void:
	var turn := Lane.new()
	turn.points = points
	turn.speed = minf(lane.speed, onward.speed)
	turn.rank = lane.rank
	turn.knot = knot
	turn.next = [onward]
	lane.next.append(turn)
	_lanes.append(turn)

## Jeder Fahrstreifen mit Pfeil bekommt eine eigene Spur. Sie zweigt dort ab, wo er beginnt. Ist für einen davon kein Platz,
## bleibt es bei der einen Spur. d = 0 in Richtung der Linie, a und b = so viele Punkte sind vorn und hinten abgeschnitten.
func _fan_out(lane: Lane, d: int, a: int, b: int) -> void:
	var road := lane.road
	var count := road.middle.size()
	var last := count - 1 - b
	var at := func(t: int) -> int: return t if d == 0 else count - 1 - t  # in Fahrtrichtung gezählt -> auf der Linie
	if road.plans.is_empty() or road.narrow and not road.oneway:
		return
	var turns: PackedStringArray = road.plans[at.call(last)].turns[1 - d]
	if turns.is_empty():
		return
	var first := last
	while first > 0 and road.plans[at.call(first - 1)].turns[1 - d] == turns and road.plans[at.call(first - 1)].lanes == road.plans[at.call(last)].lanes:
		first -= 1
	var used := []  # Fahrstreifen, die nicht vorher enden
	for k in turns.size():
		if not turns[k].begins_with("merge"):
			used.append(k)
	lane.strips = [lane]
	for k in turns.size():
		lane.turns.append_array(_meaning(turns, k))
	if used.size() < 2 or last - first < 5:
		return
	_approaches += 1
	var usual := PackedFloat32Array()
	for t in count:
		usual.append(road.asides[d][at.call(t)])
	var asides := []
	var split := last
	for k: int in used:
		var list := PackedFloat32Array()
		for t in count:
			list.append(usual[t] if t < first else _painted(road, at.call(mini(t, last)), d, k))
		list = _smooth_values(list, 18)
		for t in range(first, last + 1):
			var room: Vector2 = road.free[d][at.call(t)]
			if road.lanes[1 - d]:
				var other: float = road.asides[1 - d][at.call(t)]
				room = Vector2(maxf(room.x, other + APART - 1.0), room.y) if d == 0 else Vector2(room.x, minf(room.y, other - APART + 1.0))
			list[t] = clampf(list[t], room.x + 1.0, maxf(room.x + 1.0, room.y - 1.0))
		list = _smooth_values(list, 3)
		asides.append(list)
		for t in range(a, last + 1):
			if absf(list[t] - usual[t]) > 0.05:
				split = mini(split, maxi(t - 1, a))
				break
	if split - a < 4:
		split = a
	var strips: Array[Lane] = []
	var kept := []
	var lost := PackedStringArray()  # Richtungen von Fahrstreifen ohne Platz, die ein Nachbar übernimmt
	var beside := PackedFloat32Array()
	for n in used.size():
		var strip := Lane.new()
		for t in range(split, last + 1):
			var i: int = at.call(t)
			strip.points.append(road.middle[i] + _right(_tangent(road.middle, i)) * asides[n][t])
		strip.turns = _meaning(turns, used[n])
		var tight := not beside.is_empty() and range(mini(first + 8, last), last + 1).any(func(t): return absf(asides[n][t] - beside[t]) < APART - 0.1)
		if tight or not _has_room(strip.points) or _meets_tram(strip.points) or _leans(strip.points):
			(strips[-1].turns if strips else lost).append_array(strip.turns)
			continue
		if split > a:
			strip.points[0] = lane.points[split - a]
		strip.speed = lane.speed
		strip.rank = lane.rank
		strip.road = road
		strip.from = BRANCH if split > a else lane.from
		strip.to = lane.to
		strip.entry = lane.entry and split == a
		strip.turns.append_array(lost)
		lost.clear()
		beside = asides[n]
		strips.append(strip)
		kept.append(n)
	if strips.size() < 2:
		return
	_split += 1
	for strip in strips:
		strip.strips = strips
	for t in range(split, last + 1):
		road.asides[d][at.call(t)] = asides[kept[0]][t]  # daran hält die Gegenrichtung Abstand
	lane.strips = strips
	_lanes.append_array(strips)
	if split == a:
		_lanes.erase(lane)
		return
	lane.points = lane.points.slice(0, split - a + 1)
	lane.next.assign(strips)
	lane.splits = true
	lane.to = BRANCH

## Richtungen eines Fahrstreifens. Ohne Pfeil darf man geradeaus und zu der Seite, auf der kein anderer mehr liegt.
static func _meaning(turns: PackedStringArray, k: int) -> PackedStringArray:
	var out := PackedStringArray()
	for turn in turns[k].split(";"):
		if AIMS.has(turn):
			out.append(turn)
		elif turn in ["none", ""]:
			out.append("through")
			if k == 0:
				out.append("left")
			if k == turns.size() - 1:
				out.append("right")
	return out

## Passt entlang dieser Punkte ein Auto durch, ohne Bordstein, Insel, Pfosten oder parkende Autos zu streifen?
func _has_room(points: PackedVector2Array) -> bool:
	for p in points:
		if not City.AREA.grow(-1.0).has_point(p):
			continue
		if _road_at(p) < 0.8 or _is_house.call(p):
			return false
		var cell := Vector2i((p / 8.0).floor())
		for x in range(cell.x - 1, cell.x + 2):
			for y in range(cell.y - 1, cell.y + 2):
				for post: Vector2 in _posts.get(Vector2i(x, y), []):
					if post.distance_to(p) < 1.25:
						return false
		if _cars.any(func(car): return car[0].distance_to(p) < 2.0):
			return false
	return true

## Bögen über eine Kreuzung mit Ampel oder Pfeilen: von jedem Fahrstreifen dieser Zufahrt zu den Ausfahrten, zu denen sein
## Pfeil zeigt. Große Kreuzungen bestehen aus mehreren Knoten, der Weg darüber ist trotzdem ein einziger Bogen.
func _lead_over(first: Lane, leaving: Dictionary, knot: int) -> void:
	var found := {}  # Ausfahrt -> [Länge, Stücke dazwischen]
	var open := [[first, [], 0.0]]
	while open:
		var here: Array = open.pop_back()
		for onward: Lane in leaving.get(here[0].to, []):
			if not _follows(here[0], onward) or onward in here[1]:
				continue
			var length: float = here[2] + _length(onward.points) + here[0].points[-1].distance_to(onward.points[0])
			if onward.knot >= 0:
				if here[1].size() < 5:
					open.append([onward, here[1] + [onward], length])
			elif not found.has(onward) or length < found[onward][0]:
				found[onward] = [length, here[1]]
	var ways := []  # [Winkel, Ausfahrten nebeneinander von links nach rechts, Stücke dazwischen]
	var ahead := _tangent(first.points, first.points.size() - 1)
	for onward: Lane in found:
		var side_by_side: Array = [onward] if onward.splits or onward.strips.is_empty() else onward.strips
		if side_by_side[0] == onward:
			ways.append([rad_to_deg(ahead.angle_to(onward.points[mini(8, onward.points.size() - 1)] - onward.points[0])), side_by_side, found[onward][1]])
	if ways.any(func(w): return absf(w[0]) < 150.0):
		ways = ways.filter(func(w): return absf(w[0]) < 150.0)  # niemand wendet
	ways.sort_custom(func(v, w): return v[0] < w[0])
	var strips: Array[Lane] = first.strips
	if strips.is_empty():
		strips.append(first)
	var kinds := []
	for strip in strips:
		for turn in strip.turns:
			if turn not in kinds:
				kinds.append(turn)
	kinds.sort_custom(func(v, w): return AIMS[v] < AIMS[w])
	var pick := _assign(ways.map(func(w): return w[0]), kinds.map(func(turn): return AIMS[turn]))
	var done := []  # [Fahrstreifen, Ausfahrt, Stücke dazwischen, Bogen]
	for n in ways.size():
		# Teilt sich die Straße nur, gelten die Pfeile erst der nächsten Kreuzung
		var from: Array = strips.filter(func(strip): return kinds.is_empty() or ways.size() == 1 or kinds[pick[n]] in strip.turns and absf(ways[n][0] - AIMS[kinds[pick[n]]]) < BESIDE)
		var to: Array = ways[n][1]
		for i in maxi(from.size(), to.size()) if from else 0:  # der Reihe nach, damit sich niemand kreuzt
			var strip: Lane = from[i if from.size() >= to.size() else i * from.size() / to.size()]
			var onward: Lane = to[i if to.size() >= from.size() else i * to.size() / from.size()]
			done.append([strip, onward, ways[n][2], PackedVector2Array()])
	for i in 2:  # beim zweiten Mal nimmt auch der erste Bogen Rücksicht auf die anderen
		for one: Array in done:
			one[3] = _over(one[0], one[1], one[2], done.filter(func(other): return other[0] != one[0] and other[1] != one[1]).map(func(other): return other[3]))
	for one: Array in done:
		_connect(one[0], one[1], one[3], knot)

## Ausfahrten den Pfeilen zuordnen, beide von links nach rechts sortiert: je Ausfahrt die Nummer des Pfeils
static func _assign(angles: Array, aims: Array) -> Array:
	var best := []
	var least := INF
	var open := [[]]
	while open and aims:
		var part: Array = open.pop_back()
		if part.size() < angles.size():
			for k in range(part[-1] if part else 0, aims.size()):
				open.append(part + [k])
			continue
		var cost := 0.0
		for k in aims.size():
			cost += 0.0 if k in part else 60.0  # jeder Pfeil soll irgendwohin führen
		for n in part.size():
			cost += absf(angles[n] - aims[part[n]])
		if cost < least:
			least = cost
			best = part
	return best

## Verlauf eines Bogens: am liebsten ein einziger Schwung, wenn der überall auf der Fahrbahn und neben den Bögen beside
## der anderen Fahrstreifen bleibt, sonst den Stücken nach. Der Platz zum Bordstein geht vor.
func _over(lane: Lane, onward: Lane, pieces: Array, beside: Array) -> PackedVector2Array:
	var a := lane.points[-1]
	var b := onward.points[0]
	var d0 := _tangent(lane.points, lane.points.size() - 1)
	var d1 := _tangent(onward.points, 0)
	var far := a.distance_to(b)
	var choice: Array[PackedVector2Array] = []
	var corner = Geometry2D.line_intersects_line(a, d0, b, d1)
	if corner != null and (corner - a).dot(d0) > 1.0 and (b - corner).dot(d1) > 1.0 and absf(d0.cross(d1)) > 0.2:
		for pull: float in [0.6, 0.72, 0.84, 0.95]:
			choice.append(_bend(a, a.lerp(corner, pull), b.lerp(corner, pull), b))
	for pull: float in [0.36, 0.45, 0.55]:
		choice.append(_bend(a, a + d0 * far * pull, b - d1 * far * pull, b))
	var chain := PackedVector2Array()
	for piece: Lane in pieces:
		chain.append_array(piece.points)
	for beyond: float in [1.0, 0.0] if chain else []:  # so weit daneben, wie sein Fahrstreifen liegt, oder darauf
		var line := PackedVector2Array([a - d0 * STEP, a])
		for i in chain.size():
			var out := _right(_tangent(chain, i))
			line.append(chain[i] + out * beyond * lerpf((a - chain[0]).dot(_right(_tangent(chain, 0))), (b - chain[-1]).dot(_right(_tangent(chain, chain.size() - 1))), i / (chain.size() - 1.0)))
		line.append_array([b, b + d1 * STEP])
		line = _resample(line, STEP)
		choice.append(_smooth(line, 8).slice(1, -1))
		choice.append(_smooth(line, 3).slice(1, -1))
	var best := choice[0]
	var most := -INF
	for points in choice:
		var room := 1.1
		var apart := APART
		for p in points.slice(1, -1):
			if City.AREA.grow(-1.0).has_point(p):
				room = minf(room, _road_at(p))
				var cell := Vector2i((p / 8.0).floor())
				for x in range(cell.x - 1, cell.x + 2):
					for y in range(cell.y - 1, cell.y + 2):
						for post: Vector2 in _posts.get(Vector2i(x, y), []):
							room = minf(room, post.distance_to(p) - 0.3)
			for other: PackedVector2Array in beside:
				for i in other.size() - 1:
					apart = minf(apart, Geometry2D.get_closest_point_to_segment(p, other[i], other[i + 1]).distance_to(p))
		room += (apart if room > 0.8 else 0.0) - 0.15 * _against_trams(points)
		if room > most + 0.05:
			most = room
			best = points
	best[0] = a
	best[-1] = b
	return best

## An Ampeln und Zebrastreifen hält man schon vor dem Überweg, die Spur endet dort an der Haltlinie
func _mind_crossings(road: Road, trims: Dictionary) -> void:
	var total := _length(road.line)
	var ends := [road.from, road.to]
	var stops := [trims[[road, road.from]], trims[[road, road.to]]]
	var aimed := [false, false]  # Eine Ampel gilt ausdrücklich dem Verkehr zu diesem Ende
	var shared := false          # Ein Überweg liegt vor beiden Enden
	var far := 0.0
	for i in road.line.size():
		far += road.line[i].distance_to(road.line[maxi(i - 1, 0)])
		var halt: Array = _halts.get(key(road.line[i]), [])
		if halt.is_empty():
			continue
		var near := 0
		for e in 2:
			var away := far if e == 0 else total - far
			var way: float = halt[2].dot(_tangent(road.line, i)) * (e * 2.0 - 1.0)
			aimed[e] = aimed[e] or halt[1] and way > 0.1
			if away > trims[[road, ends[e]]] + (14.0 if halt[0] and halt[1] else 9.0) or _nodes[ends[e]].size() < 3:
				continue
			near += 1
			road.signals[e] = road.signals[e] or halt[1] and way > -0.1  # sonst gilt sie der Gegenrichtung
			if halt[0] and away > 0.5:
				stops[e] = maxf(stops[e], away + CROSSING + 1.2)
		shared = shared or near == 2
	if shared and aimed[0] != aimed[1]:
		road.signals = aimed
	if total - stops[0] - stops[1] > 7.0:
		for e in 2:
			trims[[road, ends[e]]] = stops[e]

## Richtung, in der eine Straße den Knoten verlässt
static func _heading(road: Road, k: Vector2i) -> Vector2:
	var line := road.line
	if road.from != k:
		line = line.duplicate()
		line.reverse()
	var i := 1
	while i < line.size() - 1 and line[0].distance_to(line[i]) < 8.0:
		i += 1
	return (line[i] - line[0]).normalized()

## Nur behalten, was man von draußen erreicht und von wo aus man wieder hinauskommt
func _keep_connected() -> void:
	var out := {}
	var into := {}
	for lane in _lanes:
		var after := []
		after.append_array(lane.next)
		if lane.exit:
			after.append("draußen")
		out[lane] = after
		for other in after:
			into.get_or_add(other, []).append(lane)
		if lane.entry:
			out.get_or_add("draußen", []).append(lane)
			into.get_or_add(lane, []).append("draußen")
	var there := _flood("draußen", out)
	var back := _flood("draußen", into)
	_lanes = _lanes.filter(func(l): return there.has(l) and back.has(l))
	for lane in _lanes:
		lane.next = lane.next.filter(func(l): return there.has(l) and back.has(l))

func _write() -> void:
	var number := {}
	var knots := {}
	var approaches := {}
	for lane in _lanes:
		number[lane] = number.size()
	var rows := []
	var sum := 0.0
	for lane in _lanes:
		var flat := []
		for p in lane.points:
			flat.append_array([snappedf(p.x, 0.01), snappedf(-p.y, 0.01)])
		var approach: int = approaches.get_or_add(lane.strips[0], approaches.size()) if lane.strips.size() > 1 and not lane.splits else -1
		rows.append(JSON.stringify([snappedf(lane.speed, 0.1), lane.rank, knots.get_or_add(lane.knot, knots.size()) if lane.knot >= 0 else -1, lane.next.map(func(l): return number[l]), flat, approach]))
		sum += _length(lane.points)
	FileAccess.open(OUT, FileAccess.WRITE).store_string("[\n" + ",\n".join(rows) + "\n]\n")
	print("         %d Fahrspuren mit %.1f km, %d Kreuzungen, %d Einfahrten von außen, an %d von %d Zufahrten eine Spur je Fahrstreifen" % [rows.size(), sum / 1000.0, knots.size(), _lanes.filter(func(l): return l.entry).size(), _split, _approaches])
