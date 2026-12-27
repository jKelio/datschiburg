class_name Walker
extends Passerby
## Passant, der den echten Fußwegen folgt. Wer dem Spieler zu fern ist, taucht in seiner Nähe wieder auf,
## so ist überall in der Stadt jemand unterwegs. An Ampeln geht er bis zum Bordstein und dann gerade hinüber.

const GRID := 40.0
const CLOSE := 45.0
const FAR := 125.0
const AWAY := Vector3(0, -1000, 0)  # hier warten alle, die gerade nicht gebraucht werden

static var _paths: Array[PackedVector2Array] = []
static var _ends := {}   # Endpunkt -> Nummern der Wege, die dort beginnen oder enden
static var _cells := {}  # Feld -> [[Weg, Punkt davor, Stelle], ...], alle vier Meter eine
static var _lit := {}    # [Weg, Punkt davor] -> Überweg mit Ampel, über den dieses Stück führt

var _path := 0
var _step := 0
var _dir := 1
var _aside := 0.0  # so weit rechts der Wegmitte geht man am liebsten
var _tired := 0.0
var _lost := 0     # so oft ging es zuletzt nicht weiter
var _over: Signals.Group      # dieser Überweg liegt vor ihm oder wird gerade begangen
var _far := Vector2.INF       # Ziel am Bordstein gegenüber, solange er noch auf seiner Seite ist

static func load_paths(list: Array) -> void:
	_paths.clear()
	_ends.clear()
	_cells.clear()
	_lit.clear()
	Signals.prepare()
	for flat: Array in list:
		var line := PackedVector2Array()
		for i in range(0, flat.size(), 2):
			line.append(Vector2(flat[i], -flat[i + 1]))
		for p in [line[0], line[-1]]:
			_ends.get_or_add(Vector2i(p * 10.0), []).append(_paths.size())
		for i in line.size() - 1:
			var g := Signals.walk_along(line[i], line[i + 1])
			if g:
				_lit[Vector2i(_paths.size(), i)] = g
		_paths.append(line)
	var done := {}
	for id in _paths.size():  # zusammenhängende Netze, auf kleinen Inseln ginge man nur im Kreis
		if done.has(id):
			continue
		var net := [id]
		var spots := []
		done[id] = true
		for one: int in net:  # wächst beim Durchgehen
			spots.append_array(_spots_on(one))
			for p in [_paths[one][0], _paths[one][-1]]:
				for other: int in _ends[Vector2i(p * 10.0)]:
					if not done.has(other):
						done[other] = true
						net.append(other)
		if spots.size() * 4.0 > 100.0:
			for s: Array in spots:
				_cells.get_or_add(Vector2i((s[2] / GRID).floor()), []).append(s)

static func _spots_on(id: int) -> Array:
	var line := _paths[id]
	var found := []
	var along := 2.0
	for i in line.size() - 1:
		var length := line[i].distance_to(line[i + 1])
		while along < length:
			found.append([id, i, line[i].lerp(line[i + 1], along / length)])
			along += 4.0
		along -= length
	return found

func _ready() -> void:
	super()
	_aside = rng.randf_range(0.3, 1.2) if rng.randf() < 0.45 else rng.randf_range(-4.5, 6.5)
	_tired = rng.randf() * 0.7
	position = AWAY

func tick(delta: float, beat: int) -> void:
	super(delta, beat)
	_tired -= delta
	if _tired <= 0.0:
		_tired = 0.7
		if position.distance_to(viewer) > FAR:
			_appear(CLOSE)

func settle() -> void:
	if position.distance_to(viewer) > FAR:
		_appear(7.0)

## Einen Weg in der Nähe des Spielers suchen, möglichst außerhalb des Bildes. In ruhigen Straßen bleiben einige ganz weg.
func _appear(closest: float) -> void:
	if number % Crowd.WALKERS >= Crowd.wanted():
		_leave()
		return
	var eye := get_viewport().get_camera_3d()
	for i in 14:
		var at := Vector2(viewer.x, viewer.z) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(closest, FAR - 15.0)
		var choice: Array = _cells.get(Vector2i((at / GRID).floor()), [])
		if choice.is_empty() or rng.randf() > 0.3 + Crowd.bustle(at):
			continue
		var pick: Array = choice[rng.randi() % choice.size()]
		var line := _paths[pick[0]]
		var way := 1 if rng.randf() < 0.5 else -1
		var along := (line[pick[1] + 1] - line[pick[1]]).normalized() * way
		var p: Vector2 = pick[2] + along * rng.randf_range(-1.5, 1.5)
		p += Vector2(-along.y, along.x) * _beside_path(p, along)
		var spot := Terrain.walk(p.x, p.y)
		var gap := spot.distance_to(viewer)
		if gap < closest or gap > FAR or closest >= CLOSE and eye and i < 9 and gap < 95.0 and eye.is_position_in_frustum(spot + Vector3.UP):
			continue
		if Crowd.is_wet(p) or Crowd.fountain(p, 0.5) or not Crowd.is_free(spot) or not Crowd.is_outside(spot) or not Crowd.near(p, 1.5, self).is_empty() or Signals.walk_at(p) or Crowd.is_in_way(p):
			continue
		_lost = 0
		_over = null
		_path = pick[0]
		_dir = way
		_step = pick[1] + maxi(way, 0)
		_pause = rng.randf_range(8.0, 40.0) if not mates.is_empty() and rng.randf() < 0.3 and not Crowd.on_road(p) and Crowd.track(p) > OFF_TRACK + 2.0 * _round() else 0.0
		stand(p, along)
		_head_for()
		return
	_leave()

func _leave() -> void:
	for p: Passerby in [self] + mates:
		p.position = AWAY
		p.here = Vector2(AWAY.x, AWAY.z)

func _arrive() -> void:
	if _far != Vector2.INF:
		_goal = _far
		_far = Vector2.INF
		return
	for i in 5:  # mitten im Gleis bleibt niemand stehen, solche Punkte überspringt man
		_advance()
		if Crowd.track(_goal) > 1.9:
			break
	if _stuck <= 0.0:
		_lost = 0
	if rng.randf() < 0.03 and not Crowd.on_road(here) and Crowd.track(here) > OFF_TRACK + 2.0 * _round():
		_rest(rng.randf_range(2.0, 6.0) if mates.is_empty() else rng.randf_range(10.0, 30.0))

func _advance() -> void:
	_step += _dir
	var line := _paths[_path]
	if _step < 0 or _step >= line.size():  # Ende des Wegs, an der Kreuzung geht es weiter, möglichst nicht zurück
		var end := line[0] if _step < 0 else line[-1]
		var came := (end - line[1 if _step < 0 else -2]).normalized()
		var next: Array = _ends[Vector2i(end * 10.0)].filter(func(id): return id != _path)
		var onward := next.filter(func(id): return _leaving(id, end).dot(came) > -0.3)
		if not next.is_empty():
			next = next if onward.is_empty() else onward
			_path = next[rng.randi() % next.size()]
			line = _paths[_path]
		elif _cross_over(end, came):
			return
		_dir = 1 if line[0].distance_to(end) < line[-1].distance_to(end) else -1
		_step = 1 if _dir > 0 else line.size() - 2
	_head_for()

## In diese Richtung führt ein Weg von seinem Ende fort
static func _leaving(id: int, end: Vector2) -> Vector2:
	var line := _paths[id]
	return (line[1] - end if line[0].distance_to(end) < line[-1].distance_to(end) else line[-2] - end).normalized()

## Sackgasse: Führt in der Nähe ein anderer Weg weiter und ist dazwischen frei, geht man dort hinüber
func _cross_over(end: Vector2, came: Vector2) -> bool:
	var best := []
	var least := 9.0
	for x in range(floori((end.x - 9.0) / GRID), floori((end.x + 9.0) / GRID) + 1):
		for y in range(floori((end.y - 9.0) / GRID), floori((end.y + 9.0) / GRID) + 1):
			for s: Array in _cells.get(Vector2i(x, y), []):
				var far: float = s[2].distance_to(end)
				if far < least and s[0] != _path:
					least = far
					best = s
	if best.is_empty() or Crowd.clear(Terrain.walk(end.x, end.y), best[2] - end, least) < least * 0.95:
		return false
	_path = best[0]
	_dir = 1 if (_paths[_path][best[1] + 1] - _paths[_path][best[1]]).dot(came) >= 0.0 else -1
	_step = best[1] + int(_dir < 0)
	_goal = best[2]
	return true

func _head_for() -> void:
	var line := _paths[_path]
	var along := (line[_step] - line[_step - _dir]).normalized()
	_goal = line[_step] + Vector2(-along.y, along.x) * _beside_path(line[_step], along)
	_far = Vector2.INF
	var g: Signals.Group = _lit.get(Vector2i(_path, mini(_step, _step - _dir)))
	if g and g != _over:
		var over := (g.b - g.a).normalized() * signf((g.b - g.a).dot(along))
		var near := g.a if (g.b - g.a).dot(along) > 0.0 else g.b
		if (here - near).dot(over) < (0.3 if g.state == Signals.GREEN else Signals.BARELY):  # sonst ist er schon darauf
			var side := Vector2(-over.y, over.x) * clampf(_aside * 0.4, -1.5, 1.5)
			if Crowd.on_road(near - over * 0.55 + side):  # an engen Ecken beginnt dort schon die nächste Fahrbahn
				side = Vector2.ZERO if Crowd.on_road(near - over * 0.55 - side) else -side
			_goal = near - over * 0.55 + side
			_far = near + over * (g.a.distance_to(g.b) + 0.6) + side
	_over = g

## Vor der Ampel stehen schon andere: Dann wartet man daneben oder dahinter. Auf der Fahrbahn trödelt man nicht.
func _decide() -> void:
	if _far != Vector2.INF and _over.state != Signals.GREEN and here.distance_to(_goal) < 1.8 and not Crowd.near(_goal, 0.8, self).is_empty():
		_arrive()
	var usual := _speed
	if _over and _far == Vector2.INF and Crowd.on_road(here):
		_speed = maxf(_speed, 1.3)
	super()
	_speed = usual

## Wer am Bordstein wartet, geht noch nicht hinüber, auch wenn er mit einem Fuß auf der Fahrbahn steht
func _is_crossing() -> bool:
	return super() and _far == Vector2.INF

## Seitlicher Abstand zur Wegmitte. In breiten Fußgängerzonen verteilen sich die Leute, auf schmalen Gehwegen und vor
## Ampeln rücken sie zusammen. Wo Gleise in der Mitte liegen, geht man daneben.
func _beside_path(at: Vector2, along: Vector2) -> float:
	var right := Vector2(-along.y, along.x)
	var road := Crowd.on_road(at)
	var middle := Terrain.walk(at.x, at.y)
	if middle.y > Terrain.height(at.x, at.y) + 0.1:
		return clampf(_aside, -0.4, 0.4)  # auf einem Steg
	var most := 1.5 if road and Signals.walk_at(at) else 8.0
	for i in 14:
		var d := _aside + (i + 1) / 2 * (1.0 if i % 2 else -1.0) * (-1.0 if _aside < 0.0 else 1.0)
		if absf(d) > most:
			continue
		var p := at + right * d
		if Crowd.track(p) < 2.3 or Crowd.on_road(p) and not road or Crowd.is_wet(p) or Crowd.fountain(p, 0.5) or absf(Terrain.height(p.x, p.y) - middle.y) > 0.35:
			continue
		if absf(d) > 0.5 and Crowd.clear(middle, p - at, absf(d) + 0.5) < absf(d) + 0.45:
			continue
		return d
	return 0.4

## Kein Durchkommen: umkehren, oder ganz woanders weitergehen
func _give_up() -> void:
	_lost += 1
	if _lost > 2 and not _seen and mates.all(func(m): return not m._seen):
		_appear(CLOSE)
		return
	_dir = -_dir
	_arrive()
