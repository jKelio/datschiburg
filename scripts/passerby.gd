class_name Passerby
extends AnimatableBody3D
## Mensch auf der Straße: nimmt Platz ein, geht anderen aus dem Weg, lässt Bahnen vorbei und springt vor Autos zur Seite.
## Diese Klasse schlendert auf einem Platz umher, Walker folgt den Fußwegen. Wer zu jemandem gehört (leader), geht
## neben ihm her und stellt sich zum Gespräch mit ihm in den Kreis.

const LAYER := 8           # eigene Kollisionsebene, nur die Spielfigur stößt daran
const GIRTH := 0.28        # Radius des Körpers
const ROOM := 0.62         # Abstand von Mitte zu Mitte, den zwei Leute wahren
const PLAYER_ROOM := 0.64  # dasselbe zur Spielfigur, etwas mehr als beide Körper zusammen
const SIGHT := 170.0       # weiter weg sieht man sie nicht mehr
const RUN := 5.2
const OFF_TRACK := 2.1     # so weit von der Gleismitte hält man keine Bahn auf
const TURNS := [0.0, 0.4, -0.4, 0.8, -0.8, 1.3, -1.3, 1.9, -1.9]  # Umwege im Bogenmaß, plus ist rechts
const FORESIGHT := 2.0     # so viele Sekunden schaut man voraus

static var danger: Array[Car] = []  # Autos, vor denen man sich in Acht nimmt
static var viewer := Vector3.ZERO   # wo der Spieler gerade ist
static var _shape: CapsuleShape3D

var figure := Figure.new()
var center := Vector2.ZERO  # x, z
var radius := 20.0
var waits := false          # steht an der Haltestelle und wartet
var rng := RandomNumberGenerator.new()
var number := 0
var away := false           # vorübergehend ausgeblendet, für den Selbsttest
var knows_way := true       # den kann man nach dem Weg fragen, Leute aus einer Mission nicht
var bold := false           # geht auch vor einer Bahn vorbei, die steht. Wartet sie hinter dem Taxi, käme er sonst nie hin
var turns := INF             # schneller dreht er sich nicht (rad/s)
var led := false            # eine Mission führt ihn gerade Schritt für Schritt, dann entscheidet er nicht selbst
var here := Vector2.ZERO    # x, z
var pace := Vector2.ZERO    # Geschwindigkeit
var leader: Passerby
var mates: Array[Passerby] = []
var _goal := Vector2.ZERO
var _want := Vector2.ZERO   # wohin es im Augenblick gehen soll
var _ahead := Vector2.UP    # Blickrichtung
var _circle := Vector2.ZERO  # Mitte des Gesprächskreises
var _watch := Vector2.ZERO   # dorthin schaut, wer steht
var _pause := 0.0
var _panic := 0.0
var _yield := Vector2.ZERO  # jemand drängelt: so geht es zur Seite
var _yielding := 0.0
var _exit := Vector2.ZERO   # in dieser Richtung geht es gerade aus dem Gleis
var _held := false          # wartet am Bordstein auf Grün
var _showing := 0.0         # so lange zeigt er noch jemandem den Weg
var _there := Vector2.ZERO  # dorthin
var _stuck := 0.0           # so lange kommt man dem Ziel schon nicht mehr näher
var _aim := Vector2.ZERO    # für dieses Ziel gilt _nearest
var _nearest := INF
var _speed := 1.35
var _gait := "Walk"
var _side := 1.0            # beim Ausweichen eingeschlagene Seite
var _others: Array[Passerby] = []
var _vehicles := []
var _rolling := []
var _fountain := []
var _safe := Vector2.ZERO   # hier stand man zuletzt frei
var _off_wall := Vector2.ZERO
var _shape_node := CollisionShape3D.new()
var _beat := randi() % 12
var _every := 1
var _owed := 0.0
var _next := 0.0            # bis zur nächsten Entscheidung
var _since := 0.0           # seit der letzten
var _seen := true
var _placed := false
var _near_player := false

func _ready() -> void:
	sync_to_physics = false
	collision_layer = LAYER
	collision_mask = 0
	if _shape == null:
		_shape = CapsuleShape3D.new()
		_shape.radius = GIRTH
		_shape.height = 1.7
	_shape_node.shape = _shape
	_shape_node.position.y = 0.87
	add_child(_shape_node)
	add_child(figure)
	figure.setup(Figure.random_look(rng))
	figure.scale = Vector3.ONE * rng.randf_range(0.97, 1.03)
	figure.advance(rng.randf() * 2.0, true)
	_speed = rng.randf_range(1.05, 1.45)
	_gait = "Walk_Formal" if rng.randf() < 0.5 else "Walk"
	_wake(false)

func _wake(on: bool) -> void:
	visible = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if on:
		look_up()

## Sich sofort neu umsehen, sonst ginge es bis zu 0,7 s blind in die alte Richtung weiter, auch in ein Auto hinein
func look_up() -> void:
	_want = Vector2.ZERO
	_next = 0.0
	_every = 1

## Ein Takt. Wer weit weg ist, rechnet seltener, dafür in größeren Schritten.
func tick(delta: float, beat: int) -> void:
	if not _placed:
		return
	var gap := position.distance_to(viewer)
	if (gap < SIGHT and not away) != visible:
		_wake(not visible)
	if not visible or led:
		return
	_owed += delta
	if (beat + _beat) % _every > 0:
		return
	if gap < 12.0:  # wer der Kamera direkt vor der Linse steht, verschwindet kurz
		var lens := get_viewport().get_camera_3d()
		figure.visible = lens == null or lens.global_position.distance_squared_to(position + Vector3(0, 1.4, 0)) > 0.8
	else:
		figure.visible = true
	delta = _owed
	_owed = 0.0
	_near_player = gap < 6.0
	_next -= delta
	_since += delta
	if _next <= 0.0:
		var eye := get_viewport().get_camera_3d()
		_seen = gap < 15.0 or eye != null and eye.is_position_in_frustum(position + Vector3.UP)
		_next = 0.7 if not _seen else (0.2 if gap < 50.0 else 0.4)
		_every = 12 if not _seen else (1 if gap < 12.0 else (2 if gap < 28.0 else (4 if gap < 50.0 else 6)))
		figure.cast_shadows(gap < 50.0)
		_shape_node.disabled = gap > 25.0
		_decide()
		_since = 0.0
		if _want == Vector2.ZERO:  # wer nur dasteht, bewegt sich kaum
			_every = maxi(_every, mini(_every * 2, 8))
		if _vehicles and _vehicles.any(func(v): return v[0] is not Car or v[0].motion().length_squared() > 0.2):  # neben fahrenden Bahnen und Autos genau hinsehen
			_every = mini(_every, 2)
			_next = minf(_next, 0.2)
	_move(delta)
	figure.advance(delta, _seen)

# ---------------------------------------------------------------- Aufstellen

## An einen passenden Ort stellen, mitsamt der Begleitung
func settle() -> void:
	if leader:
		return
	if not _placed:
		_pause = rng.randf_range(2.0, 25.0) if waits or not mates.is_empty() or rng.randf() < 0.5 else 0.0
		stand(_spot(center), Vector2.from_angle(rng.randf() * TAU))

func stand(at: Vector2, ahead: Vector2) -> void:
	_put(at, ahead)
	_rest(_pause)
	for m in mates:
		m._join(_beside(m))

## Zum Anführer stellen, wenn es geht an diese Stelle, sonst an die nächste freie. Zwischen beiden darf keine Wand sein.
func _join(spot: Vector2) -> void:
	for i in 13:
		var far := spot.distance_to(leader.here)
		if not Crowd.is_wet(spot) and Crowd.near(spot, 0.5, self).is_empty() and Crowd.clear(leader.position, spot - leader.here, far) > far * 0.97 and Crowd.is_free(Terrain.walk(spot.x, spot.y)) and not Crowd.is_in_way(spot):
			_put(spot, leader._ahead)
			return
		spot = leader.here + Vector2.from_angle(i * 1.05) * (0.9 if i < 6 else 1.6)
	_put(leader.here + Vector2.from_angle(number) * 0.3, leader._ahead)  # sehr eng hier, der Abstand stellt sich von selbst ein

func _put(at: Vector2, ahead: Vector2) -> void:
	here = at
	position = Terrain.walk(at.x, at.y)
	pace = Vector2.ZERO
	_ahead = ahead
	_watch = at + ahead
	rotation.y = atan2(-ahead.x, -ahead.y)
	_goal = at
	_safe = at
	_stuck = 0.0
	_placed = true
	look_up()
	Crowd.enter(self)

## Nächstes Ziel auf dem Platz: frei, in gerader Linie erreichbar und nicht im Gleis
func _spot(from: Vector2) -> Vector2:
	for i in 24 if _placed else 80:
		var p := center + Vector2.from_angle(rng.randf() * TAU) * radius * sqrt(rng.randf())
		if Crowd.track(p) < (2.6 if mates.is_empty() else OFF_TRACK + 2.0 * _round()) or Crowd.on_road(p) or Crowd.is_wet(p) or not Crowd.is_free(Terrain.walk(p.x, p.y)) or not Crowd.near(p, 1.3, self).is_empty():
			continue
		if _placed and Crowd.clear(position, p - from, from.distance_to(p)) < from.distance_to(p) * 0.98:
			continue
		if not _placed and not Crowd.is_outside(Terrain.walk(p.x, p.y)):
			continue
		if (Crowd.FOUNTAINS + Crowd.CAFES).any(func(a): return Geometry2D.get_closest_point_to_segment(a[0], from if _placed else p, p).distance_to(a[0]) < a[1] + 0.8):
			continue
		return p
	return from

# ---------------------------------------------------------------- Gemeinsam unterwegs

## Halbmesser des Gesprächskreises
func _round() -> float:
	return 0.52 + 0.08 * mates.size()

## Platz eines Begleiters: im Stehen im Kreis, im Gehen daneben und wo es eng wird dahinter. Wartet der Anführer an einer
## Ampel, dann nicht auf der Fahrbahn und nicht so nah am Gleis, dass eine Bahn hält.
func _beside(mate: Passerby) -> Vector2:
	var n := mates.find(mate) + 1
	if _pause > 0.0:
		return _circle + (here - _circle).rotated(TAU * n / (mates.size() + 1))
	var aside: float = [0.82, -0.82, 1.64][n - 1]
	var side := Vector2(-_ahead.y, _ahead.x) * aside
	aside = absf(aside) + 0.2
	if Crowd.track(here + side) < 1.9 and Crowd.track(here) > 1.9 or Crowd.on_road(here + side) and not _is_crossing() or Crowd.is_wet(here + side * 1.3) or Crowd.clear(position, side, aside) < aside * 0.98:
		side = -_ahead * 0.85 * n
	var spot := here + side + pace * 0.35
	if pace.length_squared() < 0.1 and not _is_crossing() and (Crowd.track(spot) < OFF_TRACK or Crowd.on_road(spot)):
		for i in 8:
			var p := here + Vector2.from_angle(PI / 4.0 * (i + 3 * n)) * 0.85
			if Crowd.track(p) >= OFF_TRACK and not Crowd.on_road(p) and not Crowd.is_wet(p) and Crowd.clear(position, p - here, 1.0) > 0.98:
				return p
		return here
	return spot

func _is_crossing() -> bool:
	return Crowd.on_road(here)

## Stehen bleiben
func wait(time: float) -> void:
	_rest(time)

## Wer steht, schaut dorthin
func watch(at: Vector2) -> void:
	if _pause > 0.0:
		_watch = at

## Stehen bleiben, sich zum Ziel drehen und hinzeigen. Begleiter warten so lange, und wer ohnehin länger steht, etwa an
## der Haltestelle, bleibt danach stehen
func point(way: Vector2, time: float) -> void:
	_there = way.normalized()
	_showing = time
	_rest(maxf(_pause, time))
	if leader:
		leader.wait(maxf(leader._pause, time))
	look_up()

## Wer geführt wird (led), kommt hierhin, mit dieser Drehung
func lead(at: Vector3, yaw: float) -> void:
	position = at
	rotation.y = yaw
	here = Vector2(at.x, at.z)
	pace = Vector2.ZERO
	_ahead = Vector2(-sin(yaw), -cos(yaw))
	_safe = here

## Auf ein Ziel zugehen
func head_for(at: Vector2) -> void:
	_pause = 0.0
	_goal = at
	_next = 0.0

func is_walking() -> bool:
	return _pause <= 0.0

func is_seen() -> bool:
	return visible and _seen

func _rest(time: float) -> void:
	_pause = time
	_circle = here + _ahead * _round()
	_watch = _circle

## Am Ziel angekommen: weitergehen, kurz stehen bleiben oder ins Gespräch kommen
func _arrive() -> void:
	_goal = _spot(here)
	if waits:
		_rest(rng.randf_range(15.0, 70.0))
	elif mates.is_empty():
		if rng.randf() < 0.45:
			_rest(rng.randf_range(1.5, 9.0))
	elif rng.randf() < 0.75:
		_rest(rng.randf_range(12.0, 45.0))

## Kein Durchkommen: woanders hin
func _give_up() -> void:
	_goal = _spot(here)

# ---------------------------------------------------------------- Entscheiden

func _decide() -> void:
	_others = Crowd.near(here, 3.2 if _seen else 4.6, self)  # wer selten entscheidet, muss weiter schauen
	_vehicles = Crowd.vehicles(here)
	_rolling = Crowd.rolling(here)
	_fountain = Crowd.fountain(here, 4.0)
	if _dodge() or _make_way() or _leave_track() or _back_out():
		return
	if _showing > 0.0:
		_want = Vector2.ZERO
		return
	var speed := _speed
	if leader:
		_goal = leader._beside(self)
		var behind := here.distance_to(_goal)
		if behind > 7.0 and not _held and not _seen and not leader._seen:  # an einer Ecke hängen geblieben
			_join(leader._beside(self))
		speed = maxf(leader.pace.length(), 0.9) * clampf(0.75 + behind * 0.5, 0.5, 1.9)
	var way := _goal - here
	var left := way.length()
	if _pause > 0.0 and leader == null:
		_want = Vector2.ZERO
		return
	if left < (0.12 if leader else 0.5):
		_want = Vector2.ZERO
		if leader == null:
			_arrive()
		return
	var dir := way / left
	if _is_red(dir, speed):
		return
	var coming := _coming_at(here + dir * 1.5)
	_want = Vector2.ZERO if coming else _find_way(dir, minf(speed, left / _span()), left) + _off_wall  # erst vorbeilassen
	if not Crowd.on_road(here) and Signals.barrier(here, _want.normalized(), _want.length() * _span()):
		_want = Vector2.ZERO  # auch beim Ausweichen gerät man bei Rot nicht auf die Fahrbahn
	if leader:
		return
	if _aim != _goal or left < _nearest - 0.2:
		_aim = _goal
		_nearest = left
		_stuck = 0.0
	else:
		_stuck += _since * (0.25 if coming else 1.0)
	if _stuck > 4.0:
		_give_up()
		_stuck = 0.0

## An einer roten Fußgängerampel am Bordstein stehen bleiben. Wer schon auf der Fahrbahn ist, geht weiter und wartet
## drüben auf seine Begleiter.
func _is_red(dir: Vector2, speed: float) -> bool:
	var early := 0.6 + number % 4 * 0.25 if Crowd.track(here) > OFF_TRACK else 0.3
	var g := Signals.barrier(here, dir, early + speed * _span())  # so weit käme er bis zum nächsten Blick
	_held = g != null
	if g:
		g.quiet = 0.0
	elif not mates.any(func(m): return m.visible and m._held) or Crowd.on_road(here) or Crowd.track(here) < OFF_TRACK:
		return false
	_want = _off_wall
	if g and g.depth(here, dir) > 0.2:
		_want = (g.a - g.b).normalized() * signf(dir.dot(g.b - g.a)) * 0.9  # zurück zum Bordstein
	_watch = here + dir * 5.0
	_stuck = 0.0
	return true

## So lange dauert es bis zur nächsten Entscheidung
func _span() -> float:
	return maxf(_next, 0.0) + _every / 60.0

## Freie Richtung suchen: erst geradeaus, dann immer weiter zur Seite, bei gleich guten Wegen rechts vorbei
func _find_way(dir: Vector2, speed: float, left: float) -> Vector2:
	var best := Vector2.ZERO
	var least := 2.3  # so ungern bleibt man stehen
	var side := _side
	for turn: float in TURNS:
		var cost := absf(turn) * 0.7 + (0.3 if turn * _side < 0.0 else 0.0)
		if cost >= least:
			continue
		var v := dir.rotated(turn) * speed
		var span := minf(FORESIGHT, (left + 0.3) / speed)
		var free := span
		for o in _others:
			var room := ROOM if o.leader != self and leader != o and (leader == null or o.leader != leader) else 0.5
			free = minf(free, _meeting(o.here - here, v - o.pace, room))
		if _fountain:
			free = minf(free, _meeting(_fountain[0] - here, v, _fountain[1] + 0.3))
		var step := v.normalized()
		if Crowd.is_wet(here + step * 1.3) or Crowd.is_wet(here + step * 0.6) or _coming_at(here + step):
			free = minf(free, 0.2)
		if free > 0.1:
			free = minf(free, Crowd.clear(position, v, span * speed) / speed)
		cost += (span - free) * 1.3 * FORESIGHT / span
		if cost < least:
			least = cost
			best = v
			side = signf(turn) if turn != 0.0 else _side
		if turn == 0.0 and cost < 0.05:
			_side = 1.0
			return v
	_side = side
	return best

## In wie vielen Sekunden kommt man jemandem näher als room? to = wo er steht, v = eigenes Tempo minus seines
static func _meeting(to: Vector2, v: Vector2, room: float) -> float:
	var closing := to.dot(v)
	if closing <= 0.0:
		return INF
	var c := to.length_squared() - room * room
	if c <= 0.0:
		return 0.0
	var square := v.length_squared()
	var d := closing * closing - square * c
	return INF if d < 0.0 else (closing - sqrt(d)) / square

## Welche Bahn oder welches Auto kommt hier gleich vorbei?
func _coming_at(at: Vector2) -> Node3D:
	for t: Node3D in _rolling:
		if t.way_out(at) != Vector2.ZERO and not (bold and t is Tram and t.motion().length() < 0.5):  # sie lässt ihn durch
			return t
	return null

## Kommt eine Bahn oder ein Auto, geht man aus dem Weg. Die Seite wechselt nur, wer dort nicht hinauskommt, sonst pendelt
## man zwischen Wand und Gleis.
func _leave_track() -> bool:
	var coming := _coming_at(here)
	if coming == null:
		_exit = Vector2.ZERO
		return false
	if _exit == Vector2.ZERO:
		_exit = coming.way_out(here)
	if not _leads_out(_exit) and _leads_out(-_exit):
		_exit = -_exit
	_want = _exit * 2.4
	_safe = here
	return true

## Ist in dieser Richtung bis zur ersten Stelle, an der nichts vorbeikommt, der Weg frei?
func _leads_out(way: Vector2) -> bool:
	for i in range(1, 11):
		if _coming_at(here + way * i * 0.4) == null:
			return Crowd.clear(position, way, i * 0.4) > i * 0.4 - 0.05
	return false

## Beim Ausweichen in eine Hecke, an eine Hauswand oder ins Wasser geraten? Dann erst einmal zurück.
func _back_out() -> bool:
	_off_wall = Crowd.off_wall(position)
	var wet := Crowd.is_wet(here)
	if _off_wall.length() < 0.2 and not wet:  # eine leicht gestreifte Wand stört nicht beim Weitergehen
		_safe = here
		return false
	var back := _safe - here
	if back.length() > 0.1:
		_want = (back / _span()).limit_length(1.5)
	elif wet:
		return false
	else:
		_want = _off_wall.normalized()
	return true

## Vor einem nahenden Auto zur Seite springen
func _dodge() -> bool:
	for car in danger:
		var v := Vector2(car.linear_velocity.x, car.linear_velocity.z)
		var fast := v.length()
		if fast < 1.5:
			continue
		var half := car.size * 0.5
		var d := here - Vector2(car.global_position.x, car.global_position.z)
		var before := d.dot(v) / fast - half.z
		if before < -half.z * 2.0 or before > 3.0 + fast * 1.2:
			continue
		var across := Vector2(-v.y, v.x) / fast
		var off := d.dot(across)
		if absf(off) > half.x + 0.9:
			continue
		var way := across * (1.0 if off >= 0.0 else -1.0)
		if Crowd.clear(position, way, 1.6) < 0.8 and absf(off) < half.x:
			way = -way if Crowd.clear(position, -way, 1.6) > 1.5 else v / fast  # zwischen zwei Mauern läuft man voraus
		_want = way * RUN
		_panic = 0.35
		_next = 0.1
		if leader == null and _pause < 0.8:
			_rest(rng.randf_range(0.8, 2.0))  # danach erst einmal hinterherschauen
		_watch = Vector2(car.global_position.x, car.global_position.z)
		return true
	return false

## Jemand drängelt: zur Seite treten, danach geht es weiter
func _make_way() -> bool:
	if _yielding <= 0.0:
		return false
	_want = _yield * 1.9
	return true

## Die Spielfigur stößt an und drückt in Richtung push
func bumped(push: Vector2) -> void:
	if _yielding > 0.2 or push.length() < 0.5:
		return
	push = push.normalized()
	var right := Vector2(-push.y, push.x)
	var d := here - Vector2(viewer.x, viewer.z)
	var way := right * (1.0 if d.dot(right) >= 0.0 else -1.0)
	var best := 0.0
	for option: Vector2 in [way, (way + push).normalized(), -way, (push - way).normalized(), push]:
		var free := Crowd.clear(position, option, 1.2)
		for o in _others:
			if _meeting(o.here - here, option, 0.55) < 0.8:
				free = minf(free, 0.5)
		if free > best + 0.3:
			best = free
			_yield = option
	_yielding = 0.6
	_next = 0.0

# ---------------------------------------------------------------- Bewegen

func _move(delta: float) -> void:
	_pause = maxf(0.0, _pause - delta)
	_yielding = maxf(0.0, _yielding - delta)
	_panic = maxf(0.0, _panic - delta)
	_showing = maxf(0.0, _showing - delta)
	pace = pace.move_toward(_want, (30.0 if _panic > 0.0 else 6.0) * delta)
	var next := here + pace * delta
	var give := 1.0 if pace.length_squared() > 0.01 else 0.5  # wer geht, weicht dem aus, der steht
	for o in _others:  # niemand steht im anderen
		var d := next - o.here
		var gap := d.length()
		if gap < 0.001:
			next += Vector2.from_angle(number) * 0.02
		elif gap < 0.55:
			next += d * (minf((0.55 - gap) * give, 2.0 * delta) / gap)
	if _near_player:
		next = _keep_from_player(next, delta)
	for v: Array in _vehicles:
		next = _clear_of(v[0], v[1], next, delta)
	if next != here:
		var spot := Terrain.walk(next.x, next.y)
		if absf(spot.y - position.y) < 0.6 or _panic > 0.0:  # keine Mauer hinunter und nicht in den Kanal
			here = next
			position = spot
		else:
			pace = Vector2.ZERO
	_look(delta)

## Nie auf die Spielfigur zugehen, wenn sie schon ganz nah ist. So klemmt niemand sie ein.
func _keep_from_player(next: Vector2, delta: float) -> Vector2:
	var hero := Crowd.player
	if hero == null or not hero.active or absf(hero.global_position.y - position.y) > 2.2:
		return next
	var at := Vector2(hero.global_position.x, hero.global_position.z)
	var d := next - at
	var gap := d.length()
	if gap >= PLAYER_ROOM or gap < 0.001:
		return next
	var before := here.distance_to(at)
	if before < 0.58:  # nur wer schon in ihr steckt, rückt ab
		before += 2.0 * delta
	return at + d / gap * minf(PLAYER_ROOM, maxf(gap, before))

## Körper an Körper mit einem Auto oder einer Bahn: Sie schieben einen vor sich her und zur Seite, aber niemand gleitet
## hindurch
func _clear_of(body: Node3D, half: Vector3, next: Vector2, delta: float) -> Vector2:
	var to := body.global_transform.affine_inverse() * Vector3(next.x, body.global_position.y + 0.4, next.y)
	half += Vector3.ONE * GIRTH
	if absf(to.x) >= half.x or absf(to.z) >= half.z:
		return next
	var fast: float = body.motion().length() if body is Car else 6.0
	if half.x - absf(to.x) < half.z - absf(to.z):
		to.x = half.x * (1.0 if to.x >= 0.0 else -1.0)
	else:
		to.z = half.z * signf(to.z)
		to.x += maxf(3.5, fast * 0.6) * delta * (1.0 if to.x >= 0.0 else -1.0)
	if fast > 1.0:
		_panic = 0.35
	var p := body.global_transform * to
	return Vector2(p.x, p.z)

## Blickrichtung und Bewegung der Figur
func _look(delta: float) -> void:
	var fast := pace.length()
	if fast > 0.3 and _yielding <= 0.0:
		_ahead = pace / fast
	elif _showing > 0.0:
		_ahead = _there.rotated(-Figure.POINT_OUT)  # der Arm zeigt rechts an der Blickrichtung vorbei
	elif _panic <= 0.0:
		var at := leader._circle if leader and leader._pause > 0.0 else _watch
		if at.distance_squared_to(here) > 0.01:
			_ahead = (at - here).normalized()
	var turn := angle_difference(rotation.y, atan2(-_ahead.x, -_ahead.y)) * (1.0 - exp(-(12.0 if _panic > 0.0 else 7.0) * delta))
	rotation.y += clampf(turn, -turns * delta, turns * delta)
	if fast > 2.6:
		figure.play("Jog_Fwd", fast / Figure.PACE.Jog_Fwd / figure.scale.x)
	elif fast > 0.2:
		figure.play(_gait, fast / Figure.PACE[_gait] / figure.scale.x)
	elif _showing > 0.0:
		figure.play("Point", 1.0, 0.25)
	elif _talking():
		figure.play("Idle_Talking", 1.0, 0.3)
	else:
		figure.play("Idle", 1.0, 0.3)

## Im Kreis spricht immer nur einer
func _talking() -> bool:
	var first := leader if leader else self
	if first.mates.is_empty() or first._pause <= 0.0:
		return false
	var turn := (Time.get_ticks_msec() / 4200 + first.number * 7) % (first.mates.size() + 1)
	return turn == (first.mates.find(self) + 1 if leader else 0)
