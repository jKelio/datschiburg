class_name Traffic
extends Node3D
## Der Verkehr: kennt die Fahrspuren aus strassen.json, setzt rund um den Spieler Autos darauf und regelt die Kreuzungen.
## Wie ein einzelnes Auto fährt, steht in driver.gd.

const MOST := 44          # höchstens so viele Autos fahren gleichzeitig
const PEOPLE := 9  # so viele verschiedene Leute sitzen am Steuer
const SPACING := 58.0     # im Mittel ein Auto auf so vielen Metern Hauptstraße
const SHARES := [0.0, 0.25, 0.5, 0.9, 1.0]  # so viel davon je Rang der Straße
const NEAR := 95.0        # näher taucht niemand auf, solange man es sehen könnte
const FAR := 230.0        # so weit reicht der Verkehr, danach fährt das Auto anderswo weiter
const CELL := 40.0
const BEND := 2.4         # Querbeschleunigung, die man in Kurven in Kauf nimmt, in m/s²
const PATIENCE := 7.0     # so lange wartet man höchstens auf Vorfahrtsberechtigte
const TURN := 30.0        # ab diesem Winkel in Grad biegt man ab
const OVER := 5.5         # so weit hinter der Haltlinie ist auch der Überweg zu Ende
const LEAD := 6.0         # mit so viel Vorsprung darf jemand aus einer anderen Zufahrt in dieselbe Ausfahrt vorausfahren

class Lane:
	var points := PackedVector2Array()
	var limits := PackedFloat32Array()  # Tempo an jedem Punkt, in Kurven langsamer
	var step := 2.0    # Abstand der Punkte
	var length := 0.0
	var rank := 2
	var knot := -1     # Nummer der Kreuzung, auf der dieses Stück liegt
	var next := PackedInt32Array()
	var weight := 1.0  # so gern biegt man hierhin ab, verglichen mit den anderen Möglichkeiten
	var lights := []   # Haltlinien mit Ampel: [Meter, Signals.Group]
	var light: Signals.Group  # die Ampel für die Kreuzung am Ende
	var back := 0.0    # so viele Meter davor liegt ihre Haltlinie, dort wartet man auch auf freie Fahrt
	var hold := 0.0    # so weit fährt man auf diesem Bogen vor, um den Gegenverkehr durchzulassen
	var aim := 0       # reine Abbiegespur: links -1, rechts 1
	var drivers: Array[Driver] = []

static var lanes: Array[Lane] = []
static var cars: Array[Driver] = []
static var hero: Car       # das Auto, das der Spieler fährt
static var _cells := {}    # Feld -> [[Spur, Punkt], ...]
static var _spots := {}    # Feld -> Autos darin, für die Suche nach Nachbarn
static var _knots := {}    # Kreuzung -> wer gerade darüberfährt
static var _queues := {}   # Kreuzung -> wer davor wartet oder gleich ankommt

static var people: Array[ArrayMesh] = []  # wer am Steuer sitzt

var limit := MOST:  # im Selbsttest auch einmal weniger. Gilt sofort, gezählt wird sonst nur einmal in der Sekunde
	set(most):
		limit = most
		_wanted = mini(_wanted, most)
var rng := RandomNumberGenerator.new()
var _beat := 0
var _last := Vector3.INF
var _wanted := 0

func setup() -> void:
	rng.seed = 24
	_load()
	cars.clear()
	_knots.clear()
	_queues.clear()
	hero = null
	if people.is_empty():
		var looks := RandomNumberGenerator.new()
		looks.seed = 11
		for i in PEOPLE:
			people.append(Figure.still(self, Figure.random_look(looks), "Driving"))
	var deck: Array[String] = []
	for model: String in Car.MODELS:
		if not Car.MODELS[model].has("open"):  # im offenen Wagen sähe man, dass sich am Steuer niemand rührt
			for i in ceili((4 if model == "taxi" else Car.MODELS[model].share) * MOST / 100.0):
				deck.insert(rng.randi_range(0, deck.size()), model)
	for i in MOST:
		var d := Driver.new()
		d.model = deck[i]
		var colors: Array = Car.MODELS[d.model].colors
		d.color = Color(colors[rng.randi_range(0, colors.size() - 1)])
		d.plate = "A %s %d" % [["KW", "BX", "HT", "DN", "GL"][i % 5], 118 + i * 53]
		d.number = i
		d.rng.seed = 500 + i
		add_child(d)
		d.seat_driver(people[i % PEOPLE])
		d.leave()
		cars.append(d)
	add_child(Signals.new())

static func _load() -> void:
	if not lanes.is_empty():
		for lane in lanes:
			lane.drivers.clear()
		return
	var approaches := {}  # Nummer der Zufahrt -> ihre Fahrstreifen
	for row: Array in (load("res://assets/stadt/strassen.json") as JSON).data:
		var lane := Lane.new()
		lane.rank = row[1]
		lane.knot = row[2]
		lane.next = PackedInt32Array(row[3])
		var flat := PackedFloat32Array(row[4])
		for i in range(0, flat.size(), 2):
			lane.points.append(Vector2(flat[i], -flat[i + 1]))
		var count := lane.points.size()
		for i in count - 1:
			lane.length += lane.points[i].distance_to(lane.points[i + 1])
		lane.step = lane.length / (count - 1)
		for i in count:
			var a := lane.points[maxi(i - 2, 0)]
			var b := lane.points[mini(i + 2, count - 1)]
			var turn := absf((lane.points[i] - a).angle_to(b - lane.points[i])) if i > 0 and i < count - 1 else 0.0
			var radius := a.distance_to(b) / 2.0 / maxf(turn, 0.001)
			lane.limits.append(clampf(sqrt(BEND * radius), 2.4, row[0]))
		if row[5] >= 0:
			approaches.get_or_add(int(row[5]), []).append(lane)
		lanes.append(lane)
	_weigh(approaches)
	for strips: Array in approaches.values():
		for strip: Lane in strips:
			var turns := Array(strip.next).map(func(id): return bend(strip.points, lanes[lanes[id].next[0]].points))
			if turns.all(func(angle): return angle > TURN):
				strip.aim = 1
			elif turns.all(func(angle): return angle < -TURN):
				strip.aim = -1
	_set_lights()
	for id in lanes.size():
		if lanes[id].knot < 0 and lanes[id].length > 16.0:
			for i in range(3, lanes[id].points.size() - 4, 2):
				_cells.get_or_add(Vector2i((lanes[id].points[i] / CELL).floor()), []).append([id, i])

## So viel Grad liegen zwischen dem Ende einer Spur und dem Anfang einer anderen, links negativ. Am Bogen dazwischen sieht
## man es nicht immer, manche knicken erst auf den letzten Metern.
static func bend(from: PackedVector2Array, to: PackedVector2Array) -> float:
	return rad_to_deg((from[-1] - from[-2]).angle_to(to[1] - to[0]))

## Wie oft man wohin fährt: Große Straßen ziehen mehr an. Von den Fahrstreifen einer Zufahrt bekommt jeder so viel, wie
## die Straßen hinter ihm wert sind.
static func _weigh(approaches: Dictionary) -> void:
	for lane in lanes:
		lane.weight = lane.rank * lane.rank
	for strips: Array in approaches.values():
		var leading := {}  # Ausfahrt -> so viele Fahrstreifen führen dorthin
		var goals := strips.map(func(strip): return Array(strip.next).map(func(arc): return lanes[arc].next[0] if lanes[arc].next else arc))
		for list: Array in goals:
			for goal: int in list:
				leading[goal] = leading.get(goal, 0) + 1
		var sum := 0.0
		for i in strips.size():
			strips[i].weight = goals[i].reduce(func(so_far, goal): return so_far + float(lanes[goal].rank * lanes[goal].rank) / leading[goal], 0.01)
			sum += strips[i].weight
		for strip: Lane in strips:
			strip.weight *= strip.rank * strip.rank / sum

static func _set_lights() -> void:
	Signals.prepare()
	for plant in Signals.plants:
		for g in plant.groups:
			for halt: Array in g.halts:
				var lane := lanes[halt[0]]
				lane.lights.append([float(halt[1]), g])
				var left: float = lane.length - halt[1]
				while left < 40.0 and lane.next and lanes[lane.next[0]].knot < 0:  # die Kreuzung kommt erst nach dem nächsten Stück
					lane = lanes[lane.next[0]]
					left += lane.length
				if left < 40.0:
					lane.light = g
					lane.back = left if left < 10.4 else 0.0  # von weiter weg bewirbt sich niemand um die Kreuzung
			for spot: Array in g.waits:
				lanes[spot[0]].hold = spot[1]

func _physics_process(delta: float) -> void:
	_beat += 1
	if _beat < 4:  # wie bei den Passanten: Die Kollision der Stadt steht erst nach dem ersten Takt bereit
		return
	var jumped := _last.distance_squared_to(Passerby.viewer) > 3600.0
	_last = Passerby.viewer
	if jumped or _beat % 60 == 0:
		_wanted = _count_wanted()
	_spots.clear()
	for d in cars:
		if d.visible:
			_spots.get_or_add(Vector2i((d.here / 16.0).floor()), []).append(d)
	for d in cars:
		if d.visible:
			d.tick(delta, _beat)
			if (jumped or (_beat + d.number) % 20 == 0) and _is_done(d):
				d.leave()
		if not d.visible and (jumped or (_beat + d.number * 7) % 30 == 0) and cars.filter(func(c): return c.visible).size() < _wanted:
			_appear(d, 12.0 if jumped else NEAR)

## Weit weg, am Rand der Karte angekommen oder hoffnungslos eingekeilt? Dann darf das Auto anderswo weiterfahren.
func _is_done(d: Driver) -> bool:
	var gap := d.here.distance_to(Crowd.flat(Passerby.viewer))
	if gap > FAR + 30.0 or d.is_over():
		return true
	return gap > 40.0 and not d.at_red and d.stood > (25.0 if gap > 90.0 else 60.0) and not _is_seen(d.global_position)

## Könnte man diese Stelle gerade sehen? Häuser verdecken vieles.
func _is_seen(at: Vector3) -> bool:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return false
	at += Vector3.UP
	if not eye.is_position_in_frustum(at):
		return false
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye.global_position, at, 1)).get("position", at).distance_to(at) < 4.0

## So viele Autos passen zu den Straßen in der Umgebung
func _count_wanted() -> int:
	var at := Crowd.flat(Passerby.viewer)
	var sum := 0.0
	for cell: Vector2i in _around(at, FAR):
		for spot: Array in _cells.get(cell, []):
			var lane := lanes[spot[0]]
			if lane.points[spot[1]].distance_squared_to(at) < FAR * FAR:
				sum += 2.0 * lane.step * SHARES[lane.rank]
	return mini(limit, roundi(sum / SPACING))

static func _around(at: Vector2, reach: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var a := Vector2i(((at - Vector2(reach, reach)) / CELL).floor())
	var b := Vector2i(((at + Vector2(reach, reach)) / CELL).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			out.append(Vector2i(x, y))
	return out

## Eine freie Stelle auf einer Fahrspur suchen, außer beim Start immer dort, wo man es nicht sieht
func _appear(d: Driver, closest: float) -> void:
	var middle := Crowd.flat(Passerby.viewer)
	for i in 40 if closest < NEAR else 10:
		var at := middle + Vector2.from_angle(rng.randf() * TAU) * lerpf(closest, FAR, sqrt(rng.randf()))
		var choice: Array = _cells.get(Vector2i((at / CELL).floor()), [])
		if choice.is_empty():
			continue
		var pick: Array = choice[rng.randi() % choice.size()]
		var lane := lanes[pick[0]]
		var spot := lane.points[pick[1]]
		var gap := spot.distance_to(middle)
		if rng.randf() > SHARES[lane.rank] or gap < closest or gap > FAR or not near(spot, 18.0).is_empty():
			continue
		if hero and Crowd.flat(hero.global_position).distance_to(spot) < 30.0 or not Crowd.near(spot, 4.0).is_empty():
			continue
		var place := Terrain.on(spot.x, spot.y)
		if closest >= NEAR and _is_seen(place) or Crowd.trams.any(func(t: Tram): return t.touches(place, 3.5)):
			continue
		d.enter(pick[0], pick[1] * lane.step)
		_spots.get_or_add(Vector2i((d.here / 16.0).floor()), []).append(d)
		for p in Crowd.near(spot, 25.0):
			p.look_up()  # sonst bemerkt mancher das Auto erst nach 0,7 s
		return

## Autos des Verkehrs im Umkreis
static func near(at: Vector2, room: float) -> Array[Driver]:
	var found: Array[Driver] = []
	var a := Vector2i(((at - Vector2(room, room)) / 16.0).floor())
	var b := Vector2i(((at + Vector2(room, room)) / 16.0).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for d: Driver in _spots.get(Vector2i(x, y), []):
				if d.here.distance_squared_to(at) < room * room:
					found.append(d)
	return found

## Die nächste Stelle auf einer Fahrspur, die in etwa in diese Richtung führt: [Spur, Meter], leer, wenn keine nah genug ist
static func lane_near(at: Vector2, ahead: Vector2, reach: float) -> Array:
	var best := []
	for cell in _around(at, reach):
		for spot: Array in _cells.get(cell, []):
			var lane := lanes[spot[0]]
			var far := lane.points[spot[1]].distance_to(at)
			if far < reach and (lane.points[spot[1] + 1] - lane.points[spot[1]]).normalized().dot(ahead) > 0.6:
				reach = far
				best = [spot[0], spot[1] * lane.step]
	return best

# ---------------------------------------------------------------- Kreuzungen

## Darf das Auto jetzt über die Kreuzung? Wer hineinfährt, hat seinen Weg für sich allein. Um freie Kreuzungen bewirbt
## man sich beim Heranfahren, die größere Straße geht vor, sonst wer zuerst da war. An einer Ampel bewirbt sich nur, wer
## Grün hat. Dort lassen Linksabbieger den Gegenverkehr durch und fahren dazu schon halb in die Kreuzung (yielding).
static func may_cross(d: Driver, knot: int) -> bool:
	var inside: Array = _knots.get_or_add(knot, [])
	if d in inside and not d.yielding:
		return true
	var queue: Array = _queues.get_or_add(knot, [])
	if not d.yielding:
		if d not in queue:
			queue.append(d)
			d.arrived = Time.get_ticks_msec()
			d.waited = 0.0
		d.second = lanes[d.before].drivers.any(func(other): return other != d and not other.crossing.is_empty() and other.before == d.before and other not in inside and (d.lane_id() != d.before or other.along > d.along))
		if d.second:  # der Reihe nach
			return false
	if d.turn < -TURN and lanes[d.before].light and lanes[d.before].light.since < 0.4:
		return false  # erst müssen sich bei Grün auch die von gegenüber gemeldet haben
	d.jammed = not _has_room_behind(d, knot) or not d.yielding and not _has_room_inside(d, inside)
	if d.jammed:
		return false
	var free := not inside.any(func(other): return other != d and _in_conflict(d, other))
	for other: Driver in queue:
		if other.second and lanes[other.before].light:
			continue  # bei Grün bewerben sich alle auf einmal, da zählt nur, wer vorn steht
		if free and other != d and not other.jammed and other.before != d.before and _goes_first(other, d) and (_in_conflict(d, other) or _awaits(d, other)):
			free = false
	if free:
		d.yielding = false
	elif d.yielding or d.pause == 0 or lanes[d.before].light == null or inside.any(func(other): return _in_conflict(d, other, true)):
		return false
	else:
		d.yielding = true
	queue.erase(d)
	if d not in inside:
		inside.append(d)
	return true

static func _goes_first(a: Driver, b: Driver) -> bool:
	var light := lanes[a.before].light
	if b.yielding and light and (light.state == Signals.RED or light == lanes[b.before].light or light in lanes[b.before].light.against):
		return false  # der Gegenverkehr hat schon Rot oder a steht noch neben ihm an der Haltlinie, erst wird die Kreuzung geräumt
	var rank_a := _standing(a)
	var rank_b := _standing(b)
	if rank_a != rank_b:
		return rank_a > rank_b
	return a.arrived < b.arrived or a.arrived == b.arrived and a.number < b.number

## Wer hat Vorfahrt? Bei Grün zählt nur, ob jemand links abbiegt.
static func _standing(d: Driver) -> int:
	if d.waited > PATIENCE:
		return 10
	return (5 if d.turn < -TURN else 6) if lanes[d.before].light else lanes[d.before].rank

## Kommen sich zwei Wege über die Kreuzung in die Quere? Wer aus derselben Straße kommt, fährt hinterher. Das geht nur
## schief, wenn einer davon in einer Schleife zurückkommt. part: nur bis zu der Stelle, an der a den Gegenverkehr abwartet
static func _in_conflict(a: Driver, b: Driver, part := false) -> bool:
	if _merge(a, b):  # nur nebeneinander geht es nicht, und wer schon vorn auf der Kreuzung wartet, fährt voraus
		var lead := a.left() - b.left()
		return (lead > 0.0 or not a.yielding) and absf(lead) < (a.size.z + b.size.z) / 2.0 + Driver.GAP + 2.0 * maxf(0.0, (a.speed - b.speed) * signf(lead))
	var ahead := b if b.left() < a.left() else a
	if _join(a, b) and not ahead.yielding and absf(a.left() - b.left()) > (a.size.z + b.size.z) / 2.0 + Driver.GAP + LEAD:
		return false  # einer ist weit genug voraus, der andere fährt hinterher
	var together := a.before == b.before
	var stays := b.yielding and (lanes[b.before].light.state == Signals.GREEN or b.arrived > a.arrived)  # sonst räumt es jetzt
	for k in range(a.crossed, a.pause + 1 if part else a.crossing.size()):
		for i in range(b.crossed, b.pause + 1 if stays else b.crossing.size()):
			if a.crossing[k].distance_squared_to(b.crossing[i]) < 4.4 and not (together and absi(k - i) < 5):
				return true
	return false

## Münden an einer Ampel zwei Wege in dieselbe Ausfahrt?
static func _join(a: Driver, b: Driver) -> bool:
	return a.before != b.before and lanes[a.before].light and lanes[b.before].light and a.crossing[-1].distance_squared_to(b.crossing[-1]) < 1.0

## Kommen sie dabei aus zwei Fahrstreifen einer Zufahrt? Dann fädelt sich einer hinter dem anderen ein.
static func _merge(a: Driver, b: Driver) -> bool:
	return lanes[a.before].light == lanes[b.before].light and _join(a, b)

## Will other, das noch an der Haltlinie steht, vor d in dieselbe Ausfahrt? Darauf, dass es gleich weit genug voraus ist,
## kann sich d erst verlassen, wenn es rollt.
static func _awaits(d: Driver, other: Driver) -> bool:
	return _join(d, other) and not _merge(d, other) and other.left() < d.left()

## Höchsttempo hinter allen, hinter denen es sich einfädelt. Sie fahren noch daneben, zählen aber schon wie davor.
static func behind_others(d: Driver, knot: int) -> float:
	var want := INF
	for other: Driver in _knots.get(knot, []):
		if other != d and _join(d, other) and (not other.yielding or _merge(d, other)) and other.left() < d.left():
			want = minf(want, Driver._following(maxf(d.left() - other.left() - (d.size.z + other.size.z) / 2.0, 0.0), other.speed))
	return want

## Ist hinter der Kreuzung Platz? Sonst bliebe man mitten darauf stehen.
static func _has_room_behind(d: Driver, knot: int) -> bool:
	for id in d.route.slice(d.place_in_route):
		if lanes[id].knot != knot and id != d.lane_id():
			for other in lanes[id].drivers:
				if other != d and other.along - other.size.z / 2.0 < d.size.z + 2.5 and other.speed < 2.0:
					return false
			return true
	return true

## Wartet vor ihm ein Linksabbieger mitten auf der Kreuzung? Dann fährt nur hinein, wer an ihm vorbeikommt oder hinter ihm
## so viel Platz hat, dass der Überweg frei bleibt.
static func _has_room_inside(d: Driver, inside: Array) -> bool:
	var ahead := inside.filter(func(other): return other != d and (other.before == d.before or _merge(d, other)))
	for first: Driver in ahead:
		if not first.yielding:
			continue
		var place := first.marks[first.pause]
		var room := place
		for other: Driver in ahead:
			if -other.to_line - other.size.z / 2.0 < place:
				room -= other.size.z + Driver.GAP
		var tail := first.crossing[first.marks.bsearch(maxf(room, 0.0))]
		if room < d.size.z + OVER and Array(d.crossing).any(func(p): return p.distance_squared_to(tail) < 4.4):
			return false
	return true

static func clear_knot(d: Driver, knot: int) -> void:
	if _knots.has(knot):
		_knots[knot].erase(d)
	if _queues.has(knot):
		_queues[knot].erase(d)
