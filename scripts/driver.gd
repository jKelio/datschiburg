class_name Driver
extends Car
## Auto im Verkehr: folgt den Fahrspuren, hält Abstand und bremst vor allem, was im Weg ist. Solange es fährt, wird es
## auf seiner Spur geführt und rechnet keine Federung. Stößt der Spieler mit seinem Auto dagegen, übernimmt die Physik.
## Steht es danach noch nahe einer Spur, fährt es nach einer Schrecksekunde weiter.

const BRAKE := 2.3        # so stark bremst man gewöhnlich, in m/s²
const FIRM := 3.0         # und so stark höchstens, wenn die Ampel gelb wird
const PANIC := 9.0        # und so stark, wenn plötzlich jemand davorsteht
const GAP := 2.2          # Abstand im Stand
const SHOCK := 3.0        # so viele Sekunden steht man nach einem Zusammenstoß
const PATH_STEP := 1.4    # in diesem Abstand wird der Weg voraus geprüft
const NOTICE := 35.0      # so viele Meter vor dem Abbiegen blinkt man

var number := 0
var rng := RandomNumberGenerator.new()
var here := Vector2.ZERO  # x, z
var speed := 0.0
var along := 0.0          # Meter auf der jetzigen Spur
var route: Array[int] = []  # Spuren: einige vergangene, die jetzige, die nächsten
var place_in_route := 0
var lane := PackedVector2Array()  # hier fährt es in den nächsten Sekunden, für die Passanten
var stood := 0.0          # so lange steht es schon
var crashed := false
# Für die Kreuzung, auf die es zufährt
var before := -1          # Spur davor
var arrived := 0
var waited := 0.0
var second := false       # auf derselben Spur steht noch jemand davor
var jammed := false       # dahinter ist kein Platz
var at_red := false       # es steht oder bremst vor einer roten Ampel
var turn := 0.0           # Winkel des Wegs über die Kreuzung in Grad, links negativ
var yielding := false     # hat sich in die Kreuzung getastet und lässt den Gegenverkehr durch
var pause := 0            # so viele Punkte des Wegs liegen vor der Stelle, an der es dazu wartet
var crossing := PackedVector2Array()  # Weg über die Kreuzung
var crossed := 0          # so viele Punkte davon liegen schon hinter ihm
var marks := PackedFloat32Array()  # Meter vom Anfang der Kreuzung bis zu jedem dieser Punkte
var to_line := 0.0        # Meter bis zum Anfang der Kreuzung, danach negativ
var _knot := -1
var _granted := false
var _hold := false        # vor der nächsten Kreuzung warten, bis die vorige ganz verlassen ist
var _back := 0.0          # so viele Meter vor der Kreuzung liegt die Haltlinie
var _ahead := Vector2.UP
var _want := 0.0
var _hard := false
var _blocker: Object
var _drift := Vector2.ZERO  # Versatz neben der Spur nach einem Zusammenstoß, wird unterwegs abgebaut
var _twist := 0.0
var _shock := 0.0
var _pace := 1.0          # manche fahren etwas flotter
var _slowed := 0.0        # so lange leuchtet das Bremslicht noch
var _every := 1
var _owed := 0.0
var _next := 0.0          # bis zum nächsten Blick nach vorn
var _spin := 0.0
var _steer := 0.0

func _ready() -> void:
	super()
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	set_physics_process(false)
	_pace = rng.randf_range(0.88, 1.08)

func lane_id() -> int:
	return route[place_in_route]

## Richtung hinaus, falls die Stelle vor diesem Auto auf seinem Weg liegt, sonst null
func way_out(at: Vector2) -> Vector2:
	var room := size.x / 2.0 + 0.6
	for i in lane.size() - 1:
		var d := at - lane[i]
		if d.length_squared() < room * room:
			var way := lane[i + 1] - lane[i]
			var side := Vector2(-way.y, way.x).normalized()
			return side if d.dot(side) >= 0.0 else -side
	return Vector2.ZERO

func motion() -> Vector3:
	return linear_velocity if crashed else Vector3(_ahead.x, 0, _ahead.y) * speed

# ---------------------------------------------------------------- Kommen und gehen

func enter(id: int, at: float) -> void:
	route = [id]
	place_in_route = 0
	along = at
	Traffic.lanes[id].drivers.append(self)
	speed = Traffic.lanes[id].limits[int(at / Traffic.lanes[id].step)] * 0.8
	for light: Array in Traffic.lanes[id].lights:
		if light[0] > at:  # nicht mit Schwung in eine rote Ampel
			speed = minf(speed, _slowing(light[0] - at - size.z / 2.0 - 1.0))
	_want = speed
	_drift = Vector2.ZERO
	_twist = 0.0
	stood = 0.0
	crashed = false
	_next = 0.0
	_every = 1
	freeze = true
	_hold_wheels()
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_place()

func leave() -> void:
	_forget_knot()
	if not route.is_empty():
		Traffic.lanes[lane_id()].drivers.erase(self)
	route.clear()
	lane.clear()
	speed = 0.0
	crashed = false
	freeze = true
	set_physics_process(false)
	visible = false
	position = Vector3(number * 8.0, -120.0, 0)
	here = Vector2(INF, INF)
	process_mode = Node.PROCESS_MODE_DISABLED

## Am Ende einer Spur angekommen, die aus dem Gebiet hinausführt?
func is_over() -> bool:
	return not crashed and not route.is_empty() and place_in_route == route.size() - 1 and Traffic.lanes[lane_id()].next.is_empty() and along > Traffic.lanes[lane_id()].length - 3.0

func _forget_knot() -> void:
	if _knot >= 0:
		Traffic.clear_knot(self, _knot)
	_knot = -1
	_granted = false
	yielding = false
	pause = 0
	crossing.clear()
	marks.clear()
	crossed = 0

# ---------------------------------------------------------------- Der Weg voraus

## Den Weg so weit verlängern, dass er mindestens reach Meter reicht
func _plan(reach: float) -> void:
	var left := Traffic.lanes[lane_id()].length - along
	for i in range(place_in_route + 1, route.size()):
		left += Traffic.lanes[route[i]].length
	while left < reach or Traffic.lanes[route[-1]].knot >= 0:  # nie mitten auf einer Kreuzung aufhören zu planen
		var choice := Traffic.lanes[route[-1]].next
		if choice.is_empty():
			return
		var total := 0.0
		var weights := []
		for id in choice:
			var after := Traffic.lanes[id]
			weights.append(Traffic.lanes[after.next[0]].weight if after.knot >= 0 and not after.next.is_empty() else after.weight)
			total += weights[-1]
		var dice := rng.randf() * total
		var pick := 0
		while pick < choice.size() - 1 and dice > weights[pick]:
			dice -= weights[pick]
			pick += 1
		route.append(choice[pick])
		left += Traffic.lanes[choice[pick]].length

## Punkt auf dem Weg, so viele Meter vor oder hinter der Wagenmitte
func path(distance: float) -> Vector2:
	var i := place_in_route
	var s := along + distance
	while s < 0.0 and i > 0:
		i -= 1
		s += Traffic.lanes[route[i]].length
	while s > Traffic.lanes[route[i]].length and i < route.size() - 1:
		s -= Traffic.lanes[route[i]].length
		i += 1
	var on := Traffic.lanes[route[i]]
	var k := clampi(int(s / on.step), 0, on.points.size() - 2)
	return on.points[k].lerp(on.points[k + 1], s / on.step - k)  # vor dem ersten und nach dem letzten Punkt geradeaus

func _roll(way: float) -> void:
	along += way
	to_line -= way
	while along > Traffic.lanes[lane_id()].length and place_in_route < route.size() - 1:
		var done := Traffic.lanes[lane_id()]
		along -= done.length
		done.drivers.erase(self)
		place_in_route += 1
		Traffic.lanes[lane_id()].drivers.append(self)
		if place_in_route > 4:  # die letzten Stücke bleiben, dort läuft noch die Hinterachse
			route.remove_at(0)
			place_in_route -= 1
	if way > 0.0:
		var fade := exp(-way / 5.0)
		_drift *= fade
		_twist *= fade
	if _granted:
		while crossed < crossing.size() and to_line + marks[crossed] < -size.z / 2.0 - 1.0:
			crossed += 1
		if crossed >= crossing.size():
			_forget_knot()

# ---------------------------------------------------------------- Fahren

func tick(delta: float, beat: int) -> void:
	if crashed:
		_recover(delta)
		return
	_owed += delta
	if (beat + number) % _every > 0:
		return
	delta = _owed
	_owed = 0.0
	if _is_rammed(delta):
		crash()
		return
	_next -= delta
	if _next <= 0.0:
		var eye := get_viewport().get_camera_3d()
		var gap := here.distance_to(Crowd.flat(Passerby.viewer))
		var seen := gap < 25.0 or eye != null and eye.is_position_in_frustum(global_position + Vector3.UP)
		_every = (1 if gap < 70.0 else 2) if seen else (2 if gap < 40.0 else 5)
		_next = 0.12 if gap < 60.0 else 0.22
		_look_ahead()
	var usual := speed
	speed = move_toward(speed, _want, (PANIC if _hard else (4.5 if _want < speed else _push())) * delta)
	stood = stood + delta if speed < 0.3 else 0.0
	_slowed = 0.3 if speed < usual - 0.8 * delta or speed < 0.3 else _slowed - delta
	braking = _slowed > 0.0
	_show_lights()
	if not _granted and _knot >= 0 and speed < 1.0 and not at_red:
		waited += delta
	_roll(speed * delta)
	_place()
	_turn_wheels(delta)

## Gemächlich anfahren, je schneller, desto weniger
func _push() -> float:
	return minf(2.4, spec.pull * 0.24) * (1.0 - clampf(speed / 22.0, 0.0, 0.8))

## Höchstes Tempo, mit dem man nach so vielen Metern noch auf das Tempo then kommt
static func _slowing(distance: float, then := 0.0) -> float:
	return sqrt(then * then + 2.0 * BRAKE * maxf(distance, 0.0))

func _look_ahead() -> void:
	var nose := size.z / 2.0
	var reach := clampf(speed * speed / (2.0 * BRAKE) + speed * 0.6 + 9.0, 11.0, 48.0)
	_plan(nose + reach + 8.0)
	var want := INF
	# Kurven und Tempolimits
	var i := place_in_route
	var s := -along
	while i < route.size() and s < reach + nose:
		var on := Traffic.lanes[route[i]]
		for k in range(clampi(int(-s / on.step), 0, on.points.size() - 1), on.points.size()):
			var far := s + k * on.step
			if far > reach + nose:
				break
			want = minf(want, _slowing(far - 1.0, on.limits[k] * _pace))
		s += on.length
		i += 1
	# Ampel
	var red := _way_to_red(reach)
	at_red = red < INF
	want = minf(want, _slowing(red - 0.6))
	# Kreuzung
	if yielding:
		Traffic.may_cross(self, _knot)
		if yielding:
			want = minf(want, _slowing(to_line + marks[pause] - nose))
	var line := _way_to_knot()
	if red < line - nose + 2.0:
		if _knot >= 0 and to_line > 0.0:  # erst bei Grün um die Kreuzung bewerben
			Traffic.clear_knot(self, _knot)
			_granted = false
			yielding = false
			waited = 0.0
	elif line < reach + nose:
		if not _granted:
			_granted = Traffic.may_cross(self, _knot)
		if not _granted or _hold:
			var stop := line - nose - _back
			want = minf(want, _slowing((stop if stop > -0.4 else line - nose) - 0.6))
	if _granted:
		want = minf(want, Traffic.behind_others(self, _knot))
	# Alles, was auf dem Weg steht oder ihn gleich kreuzt
	var points := PackedVector2Array()
	for k in ceili(reach / PATH_STEP):
		points.append(path(nose + 0.2 + k * PATH_STEP))
	_blocker = null
	_hard = false
	var free := _way_free(points, reach)
	want = minf(want, free)
	_want = 0.0 if want < 0.35 else want
	_hard = _want < speed - 2.5
	blinker = _signal()
	lane.clear()
	if speed > 0.8 or _want > 0.8:
		lane.append(here)
		for k in mini(points.size(), ceili((2.0 + maxf(speed, 1.5) * 2.4) / PATH_STEP)):
			lane.append(points[k])

## Blinken: vor dem Abbiegen, bis die Kreuzung ganz verlassen ist, und schon beim Wechsel auf die Abbiegespur
func _signal() -> int:
	if not crossing.is_empty() and to_line < NOTICE:
		return int(signf(turn)) if absf(turn) > Traffic.TURN else 0
	var left := -along
	for i in range(place_in_route, route.size()):
		if left > 15.0:
			break
		if Traffic.lanes[route[i]].aim != 0:
			return Traffic.lanes[route[i]].aim
		left += Traffic.lanes[route[i]].length
	return 0

## Meter von der Stoßstange bis zur nächsten Haltlinie, an der es halten muss, sonst INF. Bei Gelb fährt weiter, wer
## sonst scharf bremsen müsste.
func _way_to_red(reach: float) -> float:
	var s := -along - size.z / 2.0
	for i in range(place_in_route, route.size()):
		var on := Traffic.lanes[route[i]]
		for light: Array in on.lights:
			var left: float = s + light[0]
			if left < -0.4 or left > reach:
				continue
			var g: Signals.Group = light[1]
			g.quiet = 0.0
			if g.state != Signals.GREEN and not (g.state == Signals.AMBER and left - 0.6 < speed * speed / (2.0 * FIRM) and left + 0.3 < speed * (Signals.SHOW[Signals.AMBER] - g.since)):
				return left
		s += on.length
	return INF

## Meter bis zum Ende der Kreuzung
func left() -> float:
	return to_line + marks[-1]

## Meter bis zur nächsten Kreuzung. Merkt sich ihren Weg darüber.
func _way_to_knot() -> float:
	_hold = false
	var left := Traffic.lanes[lane_id()].length - along
	for i in range(place_in_route + 1, route.size()):
		var on := Traffic.lanes[route[i]]
		if on.knot >= 0 and Traffic.lanes[route[i - 1]].knot != on.knot:
			_back = Traffic.lanes[route[i - 1]].back
			if _knot != on.knot or before != route[i - 1]:
				if _granted:
					_hold = true
					return left
				_forget_knot()
				_knot = on.knot
				before = route[i - 1]
				to_line = left
				var far := 0.0
				for k in range(i, route.size()):
					var part := Traffic.lanes[route[k]]
					if part.knot != _knot:
						turn = Traffic.bend(Traffic.lanes[before].points, part.points)
						break
					for n in part.points.size():
						crossing.append(part.points[n])
						marks.append(far + n * part.step)
					if part.hold > 0.0:
						pause = marks.size() - part.points.size() + int(part.hold / part.step)
					far += part.length
			return left
		left += on.length
	return INF

## Höchsttempo wegen Leuten, Autos und Bahnen auf dem Weg
func _way_free(points: PackedVector2Array, reach: float) -> float:
	var want := INF
	var half := size.x / 2.0
	var middle := points[points.size() / 2]
	var room := reach / 2.0 + 3.0
	for p in Crowd.near(middle, room):
		var d := _meets(points, p.here, half + 0.55)
		if d == INF:
			d = _meets(points, p.here + p.pace * 0.9, half + 0.4)
		want = minf(want, _slowing(d - 1.3))
	var who := Crowd.player
	if who and who.active and absf(who.global_position.y - global_position.y) < 2.5:
		var at := Crowd.flat(who.global_position)
		want = minf(want, _slowing(minf(_meets(points, at, half + 0.6), _meets(points, at + Crowd.flat(who.velocity) * 0.6, half + 0.4)) - 1.6))
	for c in Crowd.standing_near(middle, room + 3.0):
		want = minf(want, _behind(c, c.linear_velocity, points, half + 0.1))
	if Traffic.hero and Crowd.flat(Traffic.hero.global_position).distance_to(middle) < room + 3.0:
		want = minf(want, _behind(Traffic.hero, Traffic.hero.linear_velocity, points, half + 0.25))
	for d in Traffic.near(middle, room + 3.0):
		if d == self:
			continue
		var oncoming := d._ahead.dot(_ahead) < -0.5
		if d._blocker == self and d.number > number and d.speed < 0.3 and not d.crashed:
			continue  # beide warten aufeinander, einer muss anfangen
		var v := _behind(d, d.motion(), points, half - (0.15 if oncoming else -0.1))
		if v < want:
			want = v
			_blocker = d
	for t in Crowd.trams:
		if t.is_near(middle, room + 22.0):
			want = minf(want, _mind_tram(t, points, half))
	return want

## Erste Stelle des Wegs, die einem Punkt näher kommt als room, in Metern vor der Stoßstange
static func _meets(points: PackedVector2Array, at: Vector2, room: float) -> float:
	room *= room
	for i in points.size():
		if points[i].distance_squared_to(at) < room:
			return i * PATH_STEP
	return INF

## Hinter einem anderen Auto herfahren oder davor halten
func _behind(c: Car, moving: Vector3, points: PackedVector2Array, room: float) -> float:
	var axis := Crowd.flat(-c.global_basis.z).normalized()
	var at := Crowd.flat(c.global_position)
	var wide := c.size.x / 2.0
	var d := INF
	for k in [-1.0, -0.33, 0.33, 1.0]:
		d = minf(d, _meets(points, at + axis * k * (c.size.z / 2.0 - wide), wide * 0.92 + room))
	if d == INF:
		return INF
	var i := clampi(int(d / PATH_STEP), 0, points.size() - 2)
	var pull := maxf(0.0, Crowd.flat(moving).dot((points[i + 1] - points[i]).normalized()))
	return _following(d, pull)

## Tempo hinter jemandem, der in d Metern mit dem Tempo pull vorausfährt
static func _following(d: float, pull: float) -> float:
	return pull * d / GAP if d < GAP else _slowing(d - GAP - pull * 0.7, pull)

## Einer Bahn folgen und vor ihrem Gleis warten, wenn sie kommt. Wer ihr schon im Weg steht, fährt weiter, sonst warten
## beide aufeinander: Sie hält, sobald das Blech näher als 1,3 m an der Gleismitte ist, und lane hat alle 2 m einen Punkt.
func _mind_tram(t: Tram, points: PackedVector2Array, half: float) -> float:
	var want := INF
	for circle: Vector2 in t.circles():
		var d := _meets(points, circle, 1.3 + half + 0.2)
		if d < INF:
			var i := clampi(int(d / PATH_STEP), 0, points.size() - 2)
			var pull := maxf(0.0, t.motion().dot((points[i + 1] - points[i]).normalized()))
			want = minf(want, _following(d, pull))
	want = minf(want, _slowing(_way_to_track(t, half) - 1.4))
	if t.is_waiting() and want == INF:
		return INF
	for i in points.size():
		if t.is_bound_for(points[i], 1.4 + half):
			for p in t.lane:
				if distance_to(Vector3(p.x, global_position.y, p.y)) < 1.7:
					return want
			return minf(want, _slowing(i * PATH_STEP - 1.4))
	return want

## Meter bis zu dem Gleis, vor dem es warten muss, weil diese Bahn weiter hinten auf seinem Weg über die Kreuzung steht,
## sonst INF. Führe es trotzdem, dann bliebe es im Gleis stehen, und kommt sie ihm dort entgegen, wäre beiden der Weg versperrt.
func _way_to_track(t: Tram, half: float) -> float:
	if crossing.is_empty() or not t.is_near(here, 60.0):
		return INF
	var room := 1.4 + half
	var on := 0.0 if Crowd.track(here + _ahead * size.z / 2.0) < room else -INF  # bis hierher reicht das vorige Gleis
	var first := INF
	for k in range(crossed, crossing.size()):
		var far := to_line + marks[k] - size.z / 2.0
		if far < 0.0 or Crowd.track(crossing[k]) >= room:
			continue
		if far - on > size.z + 1.0:  # davor hat es Platz
			first = far
		on = far
		if first < INF:
			for circle in t.circles():
				if circle.distance_squared_to(crossing[k]) < room * room:
					return first
	return INF

# ---------------------------------------------------------------- Auf die Straße stellen

func _place() -> void:
	var front := path(spec.axles[0])
	var rear := path(spec.axles[1])
	_ahead = (front - rear).normalized().rotated(_twist)
	var share: float = -spec.axles[1] / (spec.axles[0] - spec.axles[1])
	here = rear.lerp(front, share) + _drift
	var right: Vector2 = Vector2(-_ahead.y, _ahead.x) * spec.track
	var f: Vector2 = here + _ahead * spec.axles[0]
	var r: Vector2 = here + _ahead * spec.axles[1]
	var a := (Terrain.on(f.x + right.x, f.y + right.y) + Terrain.on(f.x - right.x, f.y - right.y)) / 2.0
	var b := (Terrain.on(r.x + right.x, r.y + right.y) + Terrain.on(r.x - right.x, r.y - right.y)) / 2.0
	var side := Terrain.on(here.x + right.x, here.y + right.y) - Terrain.on(here.x - right.x, here.y - right.y)
	var fore := (a - b).normalized()
	var up := side.cross(fore).normalized()
	global_transform = Transform3D(Basis(fore.cross(up), up, -fore), b.lerp(a, share))

## Die Räder hängen an der Federung, die beim Fahren auf der Spur ruht
func _hold_wheels() -> void:
	for i in _wheels.size():
		_wheels[i].transform = Transform3D(Basis(), Vector3(spec.track * (-1 if i % 2 == 0 else 1), spec.wheel, -spec.axles[i / 2]))

func _turn_wheels(delta: float) -> void:
	_spin = fposmod(_spin + speed * delta / spec.wheel, TAU)
	if _every > 2:
		return
	var to := path(spec.axles[0] + 1.5) - path(spec.axles[0] - 0.5)
	_steer = lerpf(_steer, clampf(-_ahead.angle_to(to) * 1.6, -0.6, 0.6), 1.0 - exp(-10.0 * delta))
	for i in _wheels.size():
		_wheels[i].basis = Basis(Vector3.UP, _steer if i < 2 else 0.0) * Basis(Vector3.RIGHT, -_spin)

# ---------------------------------------------------------------- Zusammenstoß

## Trifft das Auto des Spielers gleich auf dieses? Dann muss vorher die Physik übernehmen, sonst prallte es wie gegen
## eine Wand.
func _is_rammed(delta: float) -> bool:
	var c := Traffic.hero
	if c == null or c.global_position.distance_squared_to(global_position) > 200.0:
		return false
	var closing := c.linear_velocity - motion()
	if closing.length() < 0.8:
		return false
	var to := global_transform.affine_inverse() * c.global_transform
	var half := size / 2.0
	var margin := 0.12 + closing.length() * delta * 1.5
	for x in [-1.0, 0.0, 1.0]:
		for z in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var p := to * Vector3(x * c.size.x / 2.0, 0.5, z * c.size.z / 2.0)
			if absf(p.x) < half.x + margin and absf(p.z) < half.z + margin and absf(p.y - 0.5) < 1.6:
				return true
	return false

func crash() -> void:
	var v := motion()
	_forget_knot()
	Traffic.lanes[lane_id()].drivers.erase(self)
	lane.clear()
	blinker = 0
	crashed = true
	_shock = 0.0
	steering = 0.0
	wake()
	linear_velocity = v
	angular_velocity = Vector3.ZERO

## Nach dem Zusammenstoß: ausrollen, kurz stehen, dann zurück auf eine Spur, wenn eine in der Nähe ist
func _recover(delta: float) -> void:
	here = Crowd.flat(global_position)
	speed = linear_velocity.length()
	_ahead = Crowd.flat(-global_basis.z).normalized()
	stood = stood + delta if speed < 0.5 else 0.0
	if not freeze:
		_shock = 0.0
		return
	_shock += delta
	if _shock < SHOCK or global_basis.y.y < 0.9 or Traffic.hero and Traffic.hero.distance_to(global_position) < 3.2:
		return
	_shock = 0.0  # klappt es nicht, wird es später noch einmal versucht
	var spot := Traffic.lane_near(here, _ahead, 4.0)
	if spot.is_empty():
		return
	var at := here
	var old := _ahead
	var kept := stood
	enter(spot[0], spot[1])
	speed = 0.0
	stood = kept
	_drift = at - here
	_twist = _ahead.angle_to(old)
	_place()
