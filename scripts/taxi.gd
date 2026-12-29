class_name Taxi
extends Node
## Der erste Beruf: Taxi ohne Navi. Hält man mit einem leeren Taxi, kommt ein Fahrgast, steigt hinten ein und nennt sein
## Ziel beim Namen. Wo das liegt, zeigt nichts. Wer nicht weiterweiß, fragt einen Passanten, der zeigt die Richtung.
## Spielplan: design/game-brief.md, Abnahme: production/epics/datschiburg/story-002-taxi-ohne-navi.md

enum State { FREE, COMING, BOARDING, RIDING, ALIGHTING }  # leer, ein Fahrgast kommt, steigt ein, sitzt drin, steigt aus
## Welcher Zustand auf welchen folgen darf
const NEXT := {State.FREE: [State.COMING], State.COMING: [State.BOARDING, State.FREE], State.BOARDING: [State.RIDING, State.FREE],
	State.RIDING: [State.ALIGHTING, State.FREE], State.ALIGHTING: [State.FREE]}

const HAIL := 2.0        # so lange steht ein leeres Taxi, bis jemand kommt (s)
const PATIENCE := 15.0   # so lange versucht der Fahrgast, die Tür zu erreichen (s)
const HOLD := 1.0        # so lange steht man am Ziel, bis er aussteigt (s)
const PASSING := 3.0     # so lange lässt er beim Ein- und Aussteigen Leute an der Tür erst vorbei, danach müssen sie herum (s)
const STILL := 0.5       # langsamer gilt als Halten (m/s)
const DRIVES := 1.0      # schneller gilt als Wegfahren (m/s)
const ROLLS := 1.0       # so weit darf das Taxi noch rollen, während er kommt (m)
const AROUND := 30.0     # so nah am Grundriss eines Baus ist man da (m)
const ON_STREET := 12.0  # so nah an einem Punkt einer Straße oder eines Platzes ist man darauf, die Punkte liegen 16 m auseinander
const LANE_NEAR := 8.0   # Ziel wird nur eine Straße, an der so nah eine Fahrspur liegt (m)
const AT_LEAST := 200.0  # näher liegt kein Ziel (m)
const FIRST_RIDES := 3   # so viele Fahrten führen nur zu Bauten
const BASE := 4.5        # Grundpreis in Euro
const PER_KM := 2.6      # Euro je Kilometer Luftlinie
const TIP := 0.2         # so viel vom Fahrpreis gibt es als Trinkgeld obendrauf, wenn man ordentlich fährt
const FAULTS := 3        # jeder grobe Fehler kostet ein Drittel davon, ab so vielen gibt es keins
const CRASHES := 3       # beim so vielten Unfall einer Fahrt will der Fahrgast raus
const ASK_ROOM := 3.5    # so nah muss man zum Fragen sein, zu Fuß oder vom Blech des Taxis aus (m)
const SHOW := 4.0        # so lange zeigt der Gefragte (s)

# Ein- und Aussteigen. Stellen neben der hinteren Tür als (Abstand vom Blech oder von der Wagenmitte, Stelle längs, z)
const IN_DOOR := Vector2(0.28, 0.68)      # in der offenen Tür, ab dem Blech
const BEHIND_DOOR := Vector2(0.45, 1.55)  # dahinter wartet er, ab dem Blech: Dort schwenkt die Tür an ihm vorbei
const ON_EDGE := Vector2(0.55, 0.66)      # Becken quer auf der Sitzkante, ab der Wagenmitte. Weiter hinten steckt ein Arm im Radlauf
const GUARD := AABB(Vector3(0, 0, -0.2), Vector3(1.9, 2.0, 2.1))  # darum gehen Passanten herum, solange die Tür offen ist, ab der Wagenmitte und dem Scharnier
const DOOR_TIME := 0.5   # so lange geht die Tür auf oder zu (s)
const TURN := 0.3        # so lange dreht er sich im Stehen (s)
const SWIVEL := 0.8      # so lange schwenkt er auf dem Sitz die Beine herein oder hinaus (s)
const SLIDE := 0.8       # so lange rutscht er auf die andere Seite, wenn er dort aussteigt (s)
const BOOKED_WAY := 30.0 # so weit geht ein gebuchter Fahrgast zum Taxi, sonst stellt er sich unbemerkt näher (m)
const STROLL := 1.0      # so schnell macht er die letzten Schritte (m/s)
const HIPS_BACK := 0.33  # so weit sitzt das Becken hinter den Füßen (figur.glb, Sitting_Idle)
const THIGH := 0.43      # Länge eines Oberschenkels (m)
const LEAN := 0.45       # so weit beugt er sich unter dem Türrahmen vor (Bogenmaß)
const KNEES := 1.1       # so hoch hebt er die Knie über den Schweller (Bogenmaß)

## Bauten mit eigenem Modell: Name, so nennt der Fahrgast das Ziel, Ecken des Grundrisses (x, z). Augustus- und
## Merkurbrunnen fehlen, näher als 30 m führt dort keine Fahrspur heran. Beim Hauptbahnhof gehört der Vorplatz bis kurz
## vor die Viktoriastraße dazu, vom Bau selbst liegt die nächste Spur fast 70 m weit.
const BUILDINGS := [
	["Rathaus", "Zum Rathaus", [Vector2(33, 0), Vector2(68, 0), Vector2(68, 46), Vector2(33, 46)]],
	["Perlachturm", "Zum Perlachturm", [Vector2(20, -37), Vector2(51, -37), Vector2(51, -12), Vector2(20, -12)]],
	["Dom", "Zum Dom", [Vector2(-150, -440), Vector2(-60, -440), Vector2(-60, -400), Vector2(-150, -400)]],
	["St. Ulrich", "Zu St. Ulrich", [Vector2(148, 774), Vector2(166, 774), Vector2(166, 805), Vector2(195, 805), Vector2(195, 840), Vector2(125, 840), Vector2(125, 805), Vector2(148, 805)]],
	["St. Moritz", "Zu St. Moritz", [Vector2(-40, 198), Vector2(33, 198), Vector2(33, 252), Vector2(-40, 252)]],
	["Zeughaus", "Zum Zeughaus", [Vector2(-120, 286), Vector2(-58, 286), Vector2(-58, 336), Vector2(-120, 336)]],
	["Schaezlerpalais", "Zum Schaezlerpalais", [Vector2(-11, 425), Vector2(98, 425), Vector2(98, 457), Vector2(-11, 457)]],
	["Hauptbahnhof", "Zum Hauptbahnhof", [Vector2(-895, 336), Vector2(-840, 429), Vector2(-771, 388), Vector2(-826, 295)]],
	["Rotes Tor", "Zum Roten Tor", [Vector2(345, 981), Vector2(412, 981), Vector2(412, 1031), Vector2(345, 1031)]],
	["Herkulesbrunnen", "Zum Herkulesbrunnen", [Vector2(114, 434)]],
]
## Stehen unter den Ortsnamen, sind aber keine Ziele: Das Parkhaus ist weder Straße noch Platz, die anderen erreicht man
## vom Start aus nur gegen die Einbahnstraße oder von außerhalb des Gebiets. pruefung_taxi.gd rechnet das nach.
const NOT_TARGETS := ["abc-Parkhaus, Bohus Center", "Bei Sankt Max", "Gänsbühl", "Jägergäßchen"]

var main: Node             # main.gd, dort liegen Auto, Figur, Leute und Anzeige
var places: Array[Dictionary] = []  # alle möglichen Ziele: name, ask, spots, building
var rng := RandomNumberGenerator.new()
var state := State.FREE
var cab: Car               # das Taxi, zu dem der Fahrgast geht oder in dem er sitzt
var rider: Passerby        # der Fahrgast, beim Fahren steckt nur seine Figur im Taxi
var target := {}           # wohin er will
var price := 0             # in Cent, steht beim Einsteigen fest
var money := 0             # in Cent
var rides := 0             # bezahlte Fahrten
# Für Missionen, siehe missions.gd. Gebuchte Fahrgäste zahlen nicht, ihr Ziel und ihr Aussteigen bestimmt story
var story: Node             # hat seated(), arrived() -> bool und left_taxi()
var booked: Passerby        # diese Person steigt als Nächste ein, statt eines gewürfelten Fahrgasts
var closed := false         # während einer Mission kommt kein gewöhnlicher Fahrgast
var scripted := false       # der jetzige Fahrgast ist gebucht
var faults := 0             # grobe Fehler dieser Fahrt
var crashes := 0            # Unfälle dieser Fahrt
var soothed := false        # er hat schon ein Stück Datschi bekommen, beim nächsten Unfall steigt er aus
var quitting := false       # er steigt beim nächsten Halt aus und zahlt nicht
var leaving := false        # story hat gesagt, dass er aussteigt
var quest := {}             # dorthin führt eine Mission gerade ohne Fahrgast, auch danach kann man fragen
var loaded := false         # neben dem Fahrgast steht eine Kiste, er kann nicht auf die andere Seite rutschen
var _side := 1.0           # seine Seite am Taxi: 1 rechts, -1 links
var _door := Vector2.ZERO  # hier wartet er hinter der Tür, bis sie aufgeht
var _halt := Vector2.ZERO  # hier stand das Taxi, als er loslief
var _size := 1.0           # so groß ist er draußen, im Wagen gilt Car.SEATED
var _time := 0.0           # je nach Zustand: so lange steht das Taxi, ist der Fahrgast unterwegs oder hält man am Ziel
var _held := 0.0           # so lange wartet er schon hinter der Tür
var _gone: Array[Passerby] = []  # ausgestiegen oder stehen gelassen, sie gehen heim, sobald sie niemand mehr sieht
var _plan: Array = []      # Schritte des Ein- oder Aussteigens, die noch kommen: [Sekunden, Callable(Anteil 0 bis 1)]
var _clock := 0.0          # so lange läuft der erste davon
var _lean := 0.0           # was der laufende Schritt an Figure.bend gibt
var _knees := 0.0
var _exit := Vector2.ZERO  # hier steht er nach dem Aussteigen, wenn man mittendrin anfährt
var _away := Vector2.ZERO  # und in diese Richtung geht er
var _guard := StaticBody3D.new()  # unsichtbare Wand um die offene Tür, nur für Passanten (Furniture.SHY)

## Braucht die Fahrspuren, also erst nach Traffic.setup aufrufen
func setup(game: Node) -> void:
	game.licence.offence.connect(_on_offence)
	main = game
	rng.randomize()  # jede Partie andere Fahrgäste und Ziele, pruefung_taxi.gd setzt den Start selbst
	_load_places(main.city.data.orte)
	main.hud.show_money(money)
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = GUARD.size
	_guard.collision_layer = 0
	_guard.collision_mask = 0
	_guard.add_child(box)
	add_child(_guard)

## Wer gerade im Taxi sitzt, steht nicht im Baum und bliebe beim Beenden liegen
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and state in [State.BOARDING, State.RIDING, State.ALIGHTING]:
		rider.free()

## Alle Ziele: die Bauten und jede Straße und jeder Platz, an dem eine Fahrspur liegt
func _load_places(streets: Array) -> void:
	for b: Array in BUILDINGS:
		places.append({name = b[0], ask = b[1], spots = PackedVector2Array(b[2]), building = true})
	var lanes := {}  # Feld -> Punkte der Fahrspuren darin
	for lane in Traffic.lanes:
		for p in lane.points:
			lanes.get_or_add(Vector2i((p / LANE_NEAR).floor()), []).append(p)
	for entry: Array in streets:
		if entry[0] in NOT_TARGETS:
			continue
		var spots := PackedVector2Array()
		for i in range(0, entry[1].size(), 2):
			spots.append(Vector2(entry[1][i], -entry[1][i + 1]))
		if Array(spots).any(func(p: Vector2): return _near_lane(lanes, p)):
			places.append({name = entry[0], ask = entry[0], spots = spots, building = false})

func _near_lane(lanes: Dictionary, p: Vector2) -> bool:
	var cell := Vector2i((p / LANE_NEAR).floor())
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			if lanes.get(Vector2i(x, y), []).any(func(q: Vector2): return q.distance_to(p) < LANE_NEAR):
				return true
	return false

# ---------------------------------------------------------------- Ziele

## Der Punkt des Ziels, der von hier aus am nächsten liegt, bei einem Bau auf seinem Grundriss
static func nearest(place: Dictionary, from: Vector2) -> Vector2:
	var spots: PackedVector2Array = place.spots
	if place.building and Geometry2D.is_point_in_polygon(from, spots):
		return from
	var best := spots[0]
	for i in spots.size():
		var p := Geometry2D.get_closest_point_to_segment(from, spots[i], spots[(i + 1) % spots.size()]) if place.building else spots[i]
		if from.distance_squared_to(p) < from.distance_squared_to(best):
			best = p
	return best

## Ist man an dieser Stelle da? reach und area gibt es nur bei Zielen aus Missionen. area sagt, wo man außerdem da ist
static func reached(place: Dictionary, at: Vector2) -> bool:
	if place.has("area") and place.area.call(at):
		return true
	return at.distance_to(nearest(place, at)) <= place.get("reach", AROUND if place.building else ON_STREET)

## Dorthin geht die Luftlinie: zur Mitte eines Baus, bei Straßen und Plätzen zum nächsten Punkt
static func aim(place: Dictionary, from: Vector2) -> Vector2:
	if not place.building:
		return nearest(place, from)
	var sum := Vector2.ZERO
	for p: Vector2 in place.spots:
		sum += p
	return sum / place.spots.size()

## Ein Ziel, das weit genug weg ist: erst nur Bauten, nach den ersten Fahrten auch Straßen, Gassen und Plätze
func choose(from: Vector2) -> Dictionary:
	var pool := places.filter(func(p: Dictionary): return (p.building or rides >= FIRST_RIDES) and from.distance_to(nearest(p, from)) > AT_LEAST)
	return pool[rng.randi() % pool.size()]

## Fahrpreis in Cent nach der Luftlinie, auf zehn Cent gerundet
static func price_for(metres: float) -> int:
	return roundi((BASE + PER_KM * metres / 1000.0) * 10.0) * 10

# ---------------------------------------------------------------- Ablauf

func _physics_process(delta: float) -> void:
	var car: Car = main.car
	match state:
		State.FREE:
			var waiting := car != null and car.model == "taxi" and car.linear_velocity.length() < STILL
			_time = _time + delta if waiting and (booked != null or not closed) else 0.0
			if _time >= HAIL:
				_hail(car)
		State.COMING:
			_time += delta
			if car != cab or _drives_off() or _time > PATIENCE * (2.0 if scripted else 1.0):
				_leave_behind()
			elif rider.here.distance_to(_door) < 0.7:
				_held += delta
				if door_fits(cab, _side, rider) and (_held > PASSING or not _someone_at(_side)):
					_board()
				else:
					rider.wait(1.0)  # die Tür hat gerade keinen Platz
		State.BOARDING, State.ALIGHTING:
			if _drives_off() or _play(delta):  # fährt er an, geht die Tür sofort zu und der Rest fällt weg
				if state == State.BOARDING:
					_seated()
				else:
					_step_out()
		State.RIDING:
			if quitting:
				_time = _time + delta if cab.linear_velocity.length() < STILL else 0.0
				if _time >= HOLD:
					_arrive()
				return
			_time = _time + delta if not target.is_empty() and cab.linear_velocity.length() < STILL and reached(target, Crowd.flat(cab.global_position)) else 0.0
			if _time >= HOLD and (_time > HOLD + PASSING or not _someone_at(1.0)):
				if scripted and not leaving:
					leaving = story.arrived()
				if leaving or not scripted:
					_arrive()
				else:
					_time = 0.0

## Fährt das Taxi an oder ist es weggerollt, seit es hielt?
func _drives_off() -> bool:
	return cab.linear_velocity.length() > DRIVES or Crowd.flat(cab.global_position).distance_to(_halt) > ROLLS

func _go(next: State) -> void:
	assert(next in NEXT[state])
	state = next
	_time = 0.0

## Einen Fahrgast dorthin stellen, von wo er geradewegs zur Hintertür kommt. Ein gebuchter, den man schon sieht, geht von
## seinem Platz aus los. Umgestellt wird er nur, wenn niemand hinschaut.
func _hail(car: Car) -> void:
	_time = 0.0
	_held = 0.0
	var way := _way_to(car, booked)
	if way.is_empty():
		return  # hier kommt niemand heran
	var door := _wait_at(car, way[0])
	var walks := false  # er geht von dort los, wo er steht
	if booked and booked.visible:
		var far := booked.here.distance_to(door)
		walks = far < BOOKED_WAY and Crowd.clear(booked.position, door - booked.here, far) > far - 0.5
		if not walks and car.get_viewport().get_camera_3d().is_position_in_frustum(booked.position + Vector3.UP):
			return
	for old: Passerby in _gone.filter(func(p: Passerby): return not p.visible):
		_gone.erase(old)
		main.crowd.remove(old)
		old.queue_free()
	cab = car
	_halt = Crowd.flat(car.global_position)
	_side = way[0]
	_door = door
	scripted = booked != null
	leaving = false
	if scripted:
		rider = booked
		rider.away = false
	else:
		rider = Passerby.new()
		rider.center = way[1]
		rider.radius = 8.0
		main.crowd.add(rider, rng.randi())
	if not walks:
		rider.stand(way[1], (_door - way[1]).normalized())
	rider.head_for(_door)
	_go(State.COMING)

## [Seite, Startplatz] oder leer. Erst an der rechten Seite, dort ist der Bordstein, sonst an der linken. Am liebsten kommt
## er nicht über die Fahrbahn und von dort, wohin die Kamera gerade nicht schaut. Für who, einen gebuchten Fahrgast, sucht
## es weiter, damit er nicht vor den Augen auftaucht. Steht er schon links vom Wagen, kommt diese Seite zuerst: Herum ginge
## er nicht.
func _way_to(car: Car, who: Passerby = null) -> Array:
	var eye := car.get_viewport().get_camera_3d()
	var unseen := who != null
	var sides := [1.0, -1.0]
	if who and who.visible and car.to_local(who.global_position).x < 0.0:
		sides.reverse()
	for side: float in sides:
		if not _side_free(car, side, who):
			continue
		var door := _wait_at(car, side)
		var out := Crowd.flat(car.global_basis.x).normalized() * side
		var back := Crowd.flat(car.global_basis.z).normalized()
		var best := []
		var least := 100
		for turn: float in [0.7, 1.2, 0.35, 0.0, -0.4] + ([1.7, 2.3] if unseen else []):
			for far: float in [5.0, 3.5, 6.5] + ([9.0, 13.0] if unseen else []):
				var p := door + (out * cos(turn) + back * sin(turn)) * far
				if not can_stand(p, car) or Crowd.clear(Terrain.walk(p.x, p.y), door - p, far) < far - 0.1:
					continue
				var score := 2 * int(Crowd.on_road(p)) + (4 if unseen else 1) * int(eye != null and eye.is_position_in_frustum(Terrain.walk(p.x, p.y) + Vector3.UP))
				if score < least:
					least = score
					best = [side, p]
		if best:
			return best
	return []

## Kann er auf dieser Seite ein- und aussteigen? In der offenen Tür und dahinter muss man stehen können, und die Tür
## braucht Platz zum Aufgehen. who steht dabei nicht im Weg.
func _side_free(car: Car, side: float, who: Passerby = null) -> bool:
	return can_stand(_door_at(car, side), car, who) and can_stand(_wait_at(car, side), car, who) and door_fits(car, side, who)

## Stelle in der offenen hinteren Tür, side 1 ist rechts
func _door_at(car: Car, side: float) -> Vector2:
	return Crowd.flat(car.to_global(Vector3(side * (car.size.x / 2.0 + IN_DOOR.x), 0, IN_DOOR.y)))

## Stelle hinter der hinteren Tür
func _wait_at(car: Car, side: float) -> Vector2:
	return Crowd.flat(car.to_global(Vector3(side * (car.size.x / 2.0 + BEHIND_DOOR.x), 0, BEHIND_DOOR.y)))

## Hat die Tür Platz zum Aufgehen? Geprüft wird mit zwei Kästen über dem, was sie überstreicht, die sich überlappen: Eine
## Stütze genau in der Mitte eines Kastens meldet Godot sonst nicht. who steht nicht im Weg, auch nicht die Spielfigur.
func door_fits(car: Car, side: float, who: CollisionObject3D = null) -> bool:
	var door: Vector3 = car.spec.door
	var long := door.z - door.y
	var reach := long * sin(Car.DOOR_ANGLE)  # so weit ragt sie hinaus
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = Vector3(reach * 0.6, 1.0, long)
	query.collision_mask = 1
	query.exclude = [car.get_rid(), who.get_rid()] if who else [car.get_rid()]
	for part: float in [0.3, 0.7]:
		query.transform = car.global_transform * Transform3D(Basis(), Vector3(side * (car.size.x / 2.0 + reach * part), 0.85, door.y + long / 2.0))
		if not car.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return false
	var tip := Crowd.flat(car.to_global(Vector3(side * (door.x + reach), 0, door.y + long * cos(Car.DOOR_ANGLE))))
	return not Crowd.is_in_way(tip) and Crowd.near(tip, 0.4, who as Passerby).is_empty()

## Geht oder steht gerade jemand anders dort, wo die Tür aufgeht und er ein- oder aussteigt?
func _someone_at(side: float) -> bool:
	return not Crowd.near(Crowd.flat(cab.to_global(Vector3(side * 1.4, 0, 0.9))), 1.1, rider).is_empty()

## Kann hier jemand stehen, auf der Höhe des Wagens und ohne Wand dazwischen? who zählt dabei nicht
func can_stand(p: Vector2, car: Car, who: CollisionObject3D = null) -> bool:
	var spot := Terrain.walk(p.x, p.y)
	if absf(spot.y - car.global_position.y) > 1.0 or Crowd.is_wet(p) or not Crowd.is_free(spot, who) or Crowd.is_in_way(p) or not Crowd.near(p, 0.6, who as Passerby).is_empty():
		return false
	var ray := PhysicsRayQueryParameters3D.create(car.to_global(Vector3.UP), spot + Vector3.UP, 1, [car.get_rid(), who.get_rid()] if who else [car.get_rid()])
	return car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

## Das Taxi ist weg: Er bleibt ein Passant wie die anderen
func _leave_behind() -> void:
	rider.head_for(rider.here)
	if scripted:  # ein gebuchter bleibt gebucht, wartet hier und kommt beim nächsten Halt
		rider.center = rider.here
	else:
		_gone.append(rider)
	scripted = false
	_go(State.FREE)

## Eine Mission beginnt an einem anderen Ort neu: Wer mitfährt, ist nicht mehr dabei, wer erst kommt, bleibt zurück. Das
## darf nur sein, wenn ohnehin das Bild springt.
func drop() -> void:
	if state == State.COMING:
		_leave_behind()
	elif state != State.FREE:
		_finish()
		rider.figure.queue_free()
		rider.free()
		rider = null
		scripted = false
		main.hud.show_order("")
		_go(State.FREE)

## Er geht hinter die Tür, sie geht auf, er tritt in die Öffnung, setzt sich quer auf die Kante, schwenkt die Beine herein,
## Tür zu. Erst dann nennt er sein Ziel. Dabei steckt nur seine Figur im Taxi und fährt mit, der Passant steht so lange
## nicht im Baum.
func _board() -> void:
	var figure := rider.figure
	figure.reparent(cab)
	main.crowd.remove(rider)
	_size = figure.scale.x
	figure.visible = true
	figure.cast_shadows(true)
	figure.advance(0.0, true)  # was noch nachzuholen ist, ehe eine neue Bewegung beginnt
	var behind := _ground(_wait_at(cab, _side))  # nicht _door: Seitdem kann das Taxi noch etwas gerollt sein
	var inside := _ground(_door_at(cab, _side))
	_start([_walk(figure.position, behind), _turn(_yaw(inside - behind)), _door_step(0.0, 1.0), _walk(behind, inside), _turn(_outward()),
		_sit(inside), _swivel(inside.y, true), _door_step(1.0, 0.0)])
	_go(State.BOARDING)

## Aussteigen, am liebsten rechts. Steht dort etwas, rutscht er auf die andere Seite. Sind beide Türen versperrt, sagt er
## das und bleibt sitzen, bis eine frei wird.
func _arrive() -> void:
	for side: float in [_side] if loaded else [1.0, -1.0]:
		if not _side_free(cab, side):
			continue
		var slide := [_slide(side)] if side != _side else []
		_side = side
		_halt = Crowd.flat(cab.global_position)
		_exit = _wait_at(cab, side)
		_away = (_exit - _halt).normalized()  # vom Wagen weg
		var behind := _ground(_exit)
		var inside := _ground(_door_at(cab, side))
		rider.figure.cast_shadows(true)
		_start(slide + [_door_step(0.0, 1.0), _swivel(inside.y, false), _stand_up(inside), _turn(_yaw(behind - inside)),
			_walk(inside, behind), _turn(_yaw(behind)), _door_step(1.0, 0.0)])
		_go(State.ALIGHTING)
		return
	_time = 0.0  # gleich noch einmal versuchen
	if main.car == cab:  # ohne Führerschein ist man vielleicht minutenlang fort
		main.hud.say("„Hier komme ich nicht raus.“")

## Er sitzt: Tür zu, und jetzt erst sagt er, wohin er will
func _seated() -> void:
	_finish()
	var figure := rider.figure
	figure.position = _seat()
	figure.rotation = Vector3.ZERO
	figure.scale = Vector3.ONE * Car.SEATED
	figure.cast_shadows(false)
	figure.play("Sitting_Idle", 1.0, 0.0)
	figure.advance(0.0, true)
	figure.animation.seek(0.0, true)
	faults = 0
	crashes = 0
	soothed = false
	quitting = false
	if scripted:
		booked = null
		_go(State.RIDING)
		story.seated()
		return
	var from := Crowd.flat(cab.global_position)
	target = choose(from)
	price = price_for(from.distance_to(aim(target, from)))
	main.hud.show_order(target.name)
	main.hud.say("„%s, bitte.“" % target.ask)
	_go(State.RIDING)

## Er ist draußen: Tür zu, er zahlt und ist wieder ein Passant
func _step_out() -> void:
	_finish()
	var figure := rider.figure
	if absf(figure.position.x) > cab.size.x / 2.0:  # schon draußen: Er bleibt, wo er ist, auch wenn das Taxi noch gerollt ist
		_exit = Crowd.flat(figure.global_position)
	rider.center = _exit
	main.crowd.add(rider)
	figure.reparent(rider, false)
	figure.position = Vector3.ZERO
	figure.rotation = Vector3.ZERO
	figure.scale = Vector3.ONE * _size
	figure.cast_shadows(true)
	rider.stand(_exit, _away)
	rider.head_for(_exit + _away * 6.0)
	if scripted:
		scripted = false
		_go(State.FREE)
		story.left_taxi()
		return
	_gone.append(rider)
	main.hud.show_order("")
	_go(State.FREE)
	if quitting:  # die Fahrt ist verloren
		quitting = false
		main.hud.say("Der Fahrgast ist ausgestiegen, ohne zu zahlen.")
		return
	var tip := tip_for(price, faults)
	money += price + tip
	rides += 1
	main.hud.show_money(money)
	if faults == 0:
		main.hud.say("„Danke!“  Der Fahrgast zahlt %s plus %s Trinkgeld." % [Hud.euro(price), Hud.euro(tip)])
	elif tip > 0:
		main.hud.say("„Sanfter wär schön.“  %s plus %s Trinkgeld statt %s." % [Hud.euro(price), Hud.euro(tip), Hud.euro(tip_for(price))])
	else:
		main.hud.say("„So eine Fahrweise!“  %s, aber kein Trinkgeld." % Hud.euro(price))

# ---------------------------------------------------------------- Grobes Fahren

## Trinkgeld in Cent nach so vielen groben Fehlern, auf zehn Cent gerundet
static func tip_for(fare: int, bad := 0) -> int:
	return roundi(fare * TIP * maxi(0, FAULTS - bad) / FAULTS / 10.0) * 10

## Ein gewöhnlicher Fahrgast merkt es: Es kostet Trinkgeld, beim dritten Unfall will er raus, ein Stück Datschi an Bord
## besänftigt ihn einmal
func _on_offence(kind: String) -> void:
	if state != State.RIDING or scripted or quitting or main.car != cab:
		return
	faults += 1
	if kind != "unfall":
		return
	crashes += 1
	if crashes < CRASHES:
		return
	if not soothed and main.missions.soothe(rider.figure):
		soothed = true
		main.hud.say("„Datschi? Na gut, ich bleib sitzen. Aber ab jetzt anständig!“")
	else:
		quit_ride("„Mir reicht’s, lassen Sie mich raus!“")

## Er will raus, sobald das Taxi steht: Die Fahrt ist verloren. Wen eine Mission gebucht hat, der bleibt
func quit_ride(line: String) -> void:
	if state != State.RIDING or scripted or quitting:
		return
	quitting = true
	main.hud.show_order("")
	main.hud.say(line)

# ---------------------------------------------------------------- Schritte des Ein- und Aussteigens
# Alle Stellen zählen vom Taxi aus. Gerechnet wird nur in _physics_process, im Pausenmenü steht darum alles still.

func _start(plan: Array) -> void:
	_plan = plan
	_clock = 0.0
	shield(cab, _side)

## Passanten gehen um diese Tür herum, solange sie offen ist. unshield hebt das wieder auf
func shield(car: Car, side: float) -> void:
	var middle := GUARD.get_center()
	_guard.global_transform = car.global_transform * Transform3D(Basis(), Vector3(side * middle.x, middle.y, car.spec.door.y + middle.z))
	_guard.collision_layer = Furniture.SHY

func unshield() -> void:
	_guard.collision_layer = 0

## Tür zu und Schluss, auch mittendrin
func _finish() -> void:
	_plan.clear()
	cab.open_door(_side, 0.0)
	unshield()

## Den Ablauf um delta weiterführen, wahr sobald er durch ist
func _play(delta: float) -> bool:
	_lean = 0.0
	_knees = 0.0
	_clock += delta
	while _plan and _clock >= _plan[0][0]:
		_clock -= _plan[0][0]
		_plan.pop_front()[1].call(1.0)
	if _plan:
		_plan[0][1].call(_clock / _plan[0][0])
	rider.figure.advance(delta, true)
	rider.figure.bend(_lean, _knees)
	return _plan.is_empty()

## Stelle am Boden draußen
func _ground(at: Vector2) -> Vector3:
	return cab.to_local(Terrain.walk(at.x, at.y))

## Drehung einer Figur, die in diese Richtung schaut
func _yaw(way: Vector3) -> float:
	return atan2(-way.x, -way.z)

## Drehung, mit der er auf seiner Seite aus der Tür schaut
func _outward() -> float:
	return -_side * PI / 2.0

## Seine Füße auf dem Rücksitz
func _seat() -> Vector3:
	var back: Vector3 = cab.spec.back
	return Vector3(_side * back.x, back.y, back.z)

## So weit sitzt sein Becken hinter seinen Füßen
func _hips() -> float:
	return HIPS_BACK * rider.figure.build() * Car.SEATED

## Seine Füße, wenn er quer auf der Sitzkante sitzt und nach außen schaut
func _on_edge() -> Vector3:
	return Vector3(_side * (ON_EDGE.x + _hips()), cab.spec.back.y, ON_EDGE.y)

## So weit muss er die Knie heben, damit die Füße nicht unter dem Boden draußen (Höhe ground) stecken
func _knees_over(ground: float) -> float:
	return asin(clampf((ground - cab.spec.back.y) / THIGH, 0.0, 1.0))

func _walk(from: Vector3, to: Vector3) -> Array:
	var figure := rider.figure
	var yaw := _yaw(to - from)
	return [maxf(from.distance_to(to) / STROLL, 0.15), func(u: float):
		figure.position = from.lerp(to, u)
		figure.rotation = Vector3(0, lerp_angle(figure.rotation.y, yaw, minf(u * 3.0, 1.0)), 0)
		figure.play("Walk", STROLL / Figure.PACE.Walk / figure.scale.x, 0.2)]

func _turn(yaw: float) -> Array:
	var figure := rider.figure
	return [TURN, func(u: float):
		figure.rotation = Vector3(0, lerp_angle(figure.rotation.y, yaw, u), 0)
		figure.play("Idle", 1.0, 0.2)]

func _door_step(from: float, to: float) -> Array:
	return [DOOR_TIME, func(u: float): cab.open_door(_side, lerpf(from, to, smoothstep(0.0, 1.0, u)))]

## Aus der offenen Tür rückwärts auf die Sitzkante, die Füße bleiben draußen
func _sit(from: Vector3) -> Array:
	var figure := rider.figure
	var edge := _on_edge()
	return [figure.animation.get_animation("Sitting_Enter").length, func(u: float):
		var way := smoothstep(0.25, 0.85, u)
		figure.position = from.lerp(edge, way)
		figure.scale = Vector3.ONE * lerpf(_size, Car.SEATED, u)
		figure.play("Sitting_Enter", figure.build(), 0.2)
		_knees = _knees_over(from.y) * way
		_lean = LEAN * smoothstep(0.55, 0.85, u)]

## Von der Sitzkante aufstehen, hinaus in die offene Tür
func _stand_up(to: Vector3) -> Array:
	var figure := rider.figure
	var edge := _on_edge()
	return [figure.animation.get_animation("Sitting_Exit").length, func(u: float):
		var way := smoothstep(0.15, 0.75, u)
		figure.position = edge.lerp(to, way)
		figure.scale = Vector3.ONE * lerpf(Car.SEATED, _size, u)
		figure.play("Sitting_Exit", figure.build(), 0.2)
		_knees = _knees_over(to.y) * (1.0 - way)
		_lean = LEAN * (1.0 - smoothstep(0.1, 0.5, u))]

## Auf dem Sitz die Beine herein (inward) oder hinaus schwenken, das Becken rückt dabei auf seinen Platz
func _swivel(ground: float, inward: bool) -> Array:
	var figure := rider.figure
	var hips := Vector3(0, 0, _hips())
	var seat := _seat() + hips  # Becken, wenn er nach vorn sitzt
	var edge := Vector3(_side * ON_EDGE.x, seat.y, ON_EDGE.y)  # und quer auf der Kante
	var out := _outward()
	return [SWIVEL, func(u: float):
		var a := smoothstep(0.0, 1.0, u if inward else 1.0 - u)  # 0 quer, 1 nach vorn
		var yaw := lerp_angle(out, 0.0, a)
		figure.position = edge.lerp(seat, a) - Basis(Vector3.UP, yaw) * hips
		figure.rotation = Vector3(0, yaw, 0)
		figure.play("Sitting_Idle")
		_knees = maxf(_knees_over(ground) * (1.0 - a), KNEES * sin(PI * a))
		_lean = LEAN * (1.0 - smoothstep(0.6, 1.0, a))]

## Auf der Rückbank auf die andere Seite rutschen
func _slide(side: float) -> Array:
	var figure := rider.figure
	var from := _seat()
	var to := Vector3(side * cab.spec.back.x, from.y, from.z)
	return [SLIDE, func(u: float): figure.position = from.lerp(to, smoothstep(0.0, 1.0, u))]

# ---------------------------------------------------------------- Nach dem Weg fragen

## Wohin will man gerade? Zum Ziel des Fahrgasts, sonst dorthin, wohin eine Mission führt. Leer heißt nirgendwohin
func _wanted() -> Dictionary:
	return target if state == State.RIDING and not target.is_empty() else quest

## Wen kann man gerade fragen? Den Nächsten in Reichweite, zu Fuß oder aus dem stehenden Taxi, sonst null. In einer
## Mission geht es aus jedem Auto.
func _whom() -> Passerby:
	var car: Car = main.car
	if _wanted().is_empty() or car != null and (car.model != "taxi" and quest.is_empty() or car.linear_velocity.length() > DRIVES):
		return null
	var from: Vector3 = car.global_position if car else main.player.global_position
	var best: Passerby = null
	var least := ASK_ROOM
	for who in Crowd.near(Crowd.flat(from), ASK_ROOM + 3.0):
		var gap: float = car.distance_to(who.position) if car else from.distance_to(who.position)
		if gap < least and who.visible and who.knows_way and absf(who.position.y - from.y) < 1.5 and (who is not Traveller or (who as Traveller).state == Traveller.WAITING):
			least = gap
			best = who
	return best

func can_ask() -> bool:
	return _whom() != null

func ask() -> void:
	var who := _whom()
	if who:
		var place := _wanted()
		who.point(aim(place, who.here) - who.here, SHOW)
		main.hud.say("„%s? Da lang.“" % place.name)
