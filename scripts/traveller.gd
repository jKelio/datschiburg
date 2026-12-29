class_name Traveller
extends Passerby
## Reisende am Hauptbahnhof: Sie warten auf ihrem Bahnsteig, steigen in einen Zug und kommen mit einem späteren wieder.
## Durch die Tür geht es auf einem festen Weg, denn für die Wegsuche ist der Zug eine Wand. Drinnen tritt man zur Seite,
## dort verdeckt einen der Wagen.

enum {WAITING, BOARDING, PASSING, RIDING}

const EDGE := 1.9     # so weit bleiben Wartende von den Kanten weg
const PACE := 1.15    # Tempo in der Tür
const KEEN := 0.6     # Anteil der Wartenden, die einen Zug nehmen

var station: Dictionary
var state := WAITING
var train: Train
var along := 0.0      # wartet um diese Stelle herum, in Metern auf der Achse des Bahnsteigs
var _door := 0
var _path := PackedVector3Array()
var _inward := false
var _left := 0.0      # so lange ist er noch unterwegs
var _passed: Train    # über diesen Zug hat er schon entschieden

static func make(at: Dictionary, spot: float) -> Traveller:
	var t := Traveller.new()
	t.station = at
	t.along = spot
	t.center = Platforms.spot(at, spot, 0.5)
	t.radius = 9.0
	t.waits = true
	return t

func tick(delta: float, beat: int) -> void:
	if state == RIDING:
		_left -= delta
		if _left <= 0.0:
			_come_back()
		return
	super(delta, beat)
	if state == PASSING and not visible:  # es sieht niemand zu
		_finish()

## Warteplatz auf dem Bahnsteig, mit Abstand zu beiden Kanten
func _spot(from: Vector2) -> Vector2:
	for i in 24 if _placed else 60:
		var p := Platforms.spot(station, along + rng.randf_range(-radius, radius), rng.randf(), EDGE)
		if not Crowd.is_free(Terrain.walk(p.x, p.y)) or not Crowd.near(p, 1.1, self).is_empty():
			continue
		if _placed and Crowd.clear(position, p - from, from.distance_to(p)) < from.distance_to(p) * 0.98:
			continue
		if not _placed and not Crowd.is_outside(Terrain.walk(p.x, p.y)):
			continue
		return p
	return from

func _arrive() -> void:
	if state == WAITING:
		super()

func _give_up() -> void:
	state = WAITING
	super()

func _decide() -> void:
	if state == PASSING:
		return
	if state == WAITING:
		_look_for_train()
	elif not is_instance_valid(train) or not train.is_boarding() or train.wait < 1.0 and train.busy == 0:
		state = WAITING
		_goal = _spot(here)
	elif here.distance_squared_to(_goal) < 0.4:
		_want = Vector2.ZERO
		_stuck = 0.0
		var door: Array = train.exits()[_door]
		_watch = Crowd.flat(door[0])
		if train.take_door(_door):
			_pass(door, true)
		return
	super()

## Steht am eigenen Bahnsteig ein Zug, der noch eine Weile bleibt? Dann zur nächsten Tür.
func _look_for_train() -> void:
	for t in Railway.trains:
		if t == _passed or not t.is_boarding() or t.wait < 12.0 or t.route.track not in station.tracks:
			continue
		_passed = t
		if rng.randf() > KEEN:
			continue
		var best := 40.0
		var doors := t.exits()
		for i in doors.size():
			var far := Crowd.flat(doors[i][0]).distance_to(here)
			if far < best:
				best = far
				_door = i
		if best < 40.0:
			var out: Vector2 = doors[_door][1]
			train = t
			state = BOARDING
			_pause = 0.0
			_goal = Crowd.flat(doors[_door][0]) + out * 1.5 + Vector2(-out.y, out.x) * (1.0 if number % 2 == 0 else -1.0)
		return

## Für Missionen: aus diesem Zug steigen, ohne vorher irgendwo gewartet zu haben. door ist eine Tür aus Train.exits()
func alight(from: Train, door: Array) -> void:
	train = from
	_passed = from
	_placed = true
	_wake(true)
	_pass(door, false)

## Durch die Tür: hinein oder heraus
func _pass(door: Array, inward: bool) -> void:
	state = PASSING
	_inward = inward
	train.busy += 1
	var out := Vector3(door[1].x, 0, door[1].y)
	var aside := Vector3(-out.z, 0, out.x) * (1.0 if number % 2 == 0 else -1.0)
	var sill: Vector3 = door[0]
	var front := Crowd.flat(sill + out * 0.6)
	_path = PackedVector3Array([Vector3(front.x, Rails.platform_height(station, front), front.y), sill - out * 0.34, sill - out * 0.34 + aside * 1.1])
	if not inward:
		_path.reverse()
		position = _path[0]
		here = Crowd.flat(position)
		_ahead = -Crowd.flat(aside)
		rotation.y = atan2(-_ahead.x, -_ahead.y)
		var target: Vector2 = here + door[1] * 3.4
		_path.append(Vector3(target.x, _path[2].y, target.y))

func _move(delta: float) -> void:
	if state != PASSING:
		super(delta)
		return
	var left := PACE * delta
	while left > 0.0 and not _path.is_empty():
		var to := _path[0] - position
		var far := Crowd.flat(to).length()
		if far <= left:
			position = _path[0]
			_path.remove_at(0)
			left -= far
		else:
			position += to * left / far
			pace = Crowd.flat(to) / far * PACE
			left = 0.0
	here = Crowd.flat(position)
	_look(delta)
	if _path.is_empty():
		_finish()

func _finish() -> void:
	if is_instance_valid(train):
		train.busy -= 1
	_path.clear()
	if _inward:
		state = RIDING
		away = true
		_left = rng.randf_range(40.0, 260.0)
		_wake(false)
	else:
		state = WAITING
		_safe = here
		_goal = _spot(here)
		_pause = 0.0

## Mit dem nächsten Zug zurück. Ist niemand in der Nähe, steht er einfach wieder da.
func _come_back() -> void:
	if Vector2(viewer.x, viewer.z).distance_to(center) > SIGHT + 40.0:
		away = false
		state = WAITING
		_placed = false
		settle()
		return
	for t in Railway.trains:
		if t == train or not t.is_boarding() or t.wait < Train.KINDS[t.kind].dwell - 9.0 or t.route.track not in station.tracks:
			continue
		var doors := t.exits()
		_door = rng.randi() % maxi(doors.size(), 1)
		if doors.is_empty() or absf(Platforms.along(station, Crowd.flat(doors[_door][0])) - along) > 70.0 or not t.take_door(_door):
			continue
		train = t
		_passed = t
		away = false
		_wake(true)
		_pass(doors[_door], false)
		return
