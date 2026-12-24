class_name Walker
extends Passerby
## Passant, der den echten Fußwegen folgt. Wer dem Spieler zu fern ist, taucht in seiner Nähe wieder auf,
## so ist überall in der Stadt jemand unterwegs.

const GRID := 40.0
const CLOSE := 45.0
const FAR := 125.0

static var _paths: Array[PackedVector2Array] = []
static var _ends := {}   # Endpunkt -> Nummern der Wege, die dort beginnen oder enden
static var _cells := {}  # Feld -> [[Weg, Punkt], ...]

var _path := 0
var _step := 0
var _dir := 1
var _aside := 0.0  # jeder geht etwas anders neben der Wegmitte
var _tired := 0.0

static func load_paths(list: Array) -> void:
	_paths.clear()
	_ends.clear()
	_cells.clear()
	for flat: Array in list:
		var line := PackedVector2Array()
		for i in range(0, flat.size(), 2):
			line.append(Vector2(flat[i], -flat[i + 1]))
			_cells.get_or_add(Vector2i((line[-1] / GRID).floor()), []).append([_paths.size(), i / 2])
		for p in [line[0], line[-1]]:
			_ends.get_or_add(Vector2i(p * 10.0), []).append(_paths.size())
		_paths.append(line)

func _ready() -> void:
	super()
	_aside = rng.randf_range(0.3, 0.9)
	_pause = 0.0
	position = Vector3(0, -1000, 0)  # weit weg, bis sich ein Weg findet
	_appear(20.0)

func _process(delta: float) -> void:
	super(delta)
	_tired -= delta
	if _tired <= 0.0:
		_tired = 0.7
		if position.distance_to(viewer) > FAR:
			_appear(CLOSE)

## Einen Weg in der Nähe des Spielers suchen, möglichst außerhalb des Bildes
func _appear(closest: float) -> void:
	var eye := get_viewport().get_camera_3d()
	for i in 12:
		var at := Vector2(viewer.x, viewer.z) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(closest, FAR - 15.0)
		var choice: Array = _cells.get(Vector2i((at / GRID).floor()), [])
		if choice.is_empty():
			continue
		var pick: Array = choice[rng.randi() % choice.size()]
		var p: Vector2 = _paths[pick[0]][pick[1]]
		var spot := Terrain.walk(p.x, p.y)
		var gap := spot.distance_to(viewer)
		if gap < closest or gap > FAR or eye and i < 8 and gap < 90.0 and eye.is_position_in_frustum(spot + Vector3.UP):
			continue
		_path = pick[0]
		_step = pick[1]
		_dir = 1 if _step == 0 or _step < _paths[_path].size() - 1 and rng.randf() < 0.5 else -1
		position = spot
		_arrive(p)
		return

func _arrive(_here: Vector2) -> void:
	var line := _paths[_path]
	_step += _dir
	if _step < 0 or _step >= line.size():  # Ende des Wegs, an der Kreuzung geht es woanders weiter
		var end := line[0] if _step < 0 else line[-1]
		var next: Array = _ends[Vector2i(end * 10.0)].filter(func(id): return id != _path)
		if not next.is_empty():
			_path = next[rng.randi() % next.size()]
			line = _paths[_path]
		_dir = 1 if line[0].distance_to(end) < line[-1].distance_to(end) else -1
		_step = 1 if _dir > 0 else line.size() - 2
	var before := line[_step - _dir]
	var along := (line[_step] - before).normalized()
	_goal = line[_step] + Vector2(-along.y, along.x) * _aside
	_pause = rng.randf_range(2.0, 6.0) if rng.randf() < 0.03 else 0.0
