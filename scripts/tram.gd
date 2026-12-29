class_name Tram
extends Node3D
## Straßenbahn auf dem echten Gleisverlauf ihrer Linie. Sie hält an Haltestellen, bremst vor Hindernissen
## und lässt anderen Bahnen den Vortritt. An Ampeln hat sie Vorrang, siehe signals.gd.

const MODEL := preload("res://assets/fahrzeuge/tram.glb")
const PLACES := "res://assets/fahrzeuge/tram.json"  # Sitze und Zielanzeige, beides aus strassenbahn.py
const PARTS := [["Kopf", 0.0], ["Balg", 5.1], ["Mitte", 9.05], ["Balg", 12.95], ["Mitte", 16.9], ["Balg", 20.8], ["Heck", 25.9]]
const SIZES := {Kopf = Vector3(2.3, 3.1, 8.6), Heck = Vector3(2.3, 3.1, 8.6), Mitte = Vector3(2.3, 3.1, 7.0), Balg = Vector3(2.0, 3.1, 1.5)}
const ENDS := {Kopf = 4.66, Heck = 4.66, Mitte = 3.46}  # hier setzen die Faltenbälge an
const RIDERS := {Sitting_Idle = 8, Idle = 6}  # so viele verschiedene Fahrgäste
const TAKEN := 0.42   # Anteil der besetzten Plätze
const LENGTH := 26.0
const NOSE := 4.3     # vom Bezugspunkt bis zur Stoßstange
const CRUISE := 8.5
const PULL := 1.1     # Beschleunigung in m/s²
const STOP := 7.0     # Aufenthalt an einer Haltestelle in Sekunden
const DEPTH := -90.0  # hier warten Wagen, die gerade nicht im Spielgebiet sind
const FLOOR := 0.36   # Boden im Wagen
const LED := preload("res://assets/schrift/led.tres")

var curve := Curve3D.new()
var obstacles: Array[Node3D] = []
var fleet: Array[Tram] = []  # alle Bahnen, auch diese
var offset := 0.0
var lane := PackedVector2Array()  # Gleis vor dem Wagen (x, z), auf dem gleich diese Bahn kommt
var _open := 0        # so viele Punkte davon erreicht sie: Vor einem Wagen, der im Gleis steht, ist Schluss
var _speed := 0.0
var _wait := 0.0
var _stops: Array[float] = []
var _nodes: Array[Node3D] = []
var _clear := true
var _look := 0.0      # bis zum nächsten Blick nach vorn
var _held := 0.0      # so lange steht schon eine andere Bahn im Weg
var _patience := 15.0  # danach geht es trotzdem weiter, sonst blockieren sich zwei Bahnen für immer
var _tick := 0
var _still := 0.0     # so lange steht sie schon, ohne an einer Haltestelle zu sein
var _circles := PackedVector2Array()
var _drawn := -1
var _owed := 0.0  # Zeit, die eine ferne Bahn noch nachzuholen hat

static var _meshes := {}   # Name -> Netz
static var _places := {}   # Teil -> sitze, plaetze, anzeige und so weiter
static var _paints := {}
static var _riders := {}   # Haltung -> unbewegte Abbilder, alle Bahnen teilen sie sich

func setup(line: Dictionary, start: float) -> void:
	for p in line.punkte:
		curve.add_point(Vector3(p[0], 0, -p[1]))
	for s in line.halte:
		_stops.append(curve.get_closest_offset(Vector3(s[0], 0, -s[1])))
	offset = start * curve.get_baked_length()
	_tick = randi() % 5
	_look = randf() * 0.17
	_patience = randf_range(12.0, 24.0)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([line.linie, line.ziel, start])
	var fleet_number := str(501 + dice.randi() % 90)
	for part in PARTS:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		body.add_child(wagon(part[0], dice, self))
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = SIZES[part[0]]
		shape.position.y = 1.85
		body.add_child(shape)
		if _nodes.size() == 2:  # der Stromabnehmer sitzt auf dem dritten Wagenteil
			var arm := MeshInstance3D.new()
			arm.mesh = _meshes.Buegel
			arm.material_override = _paint(false)
			arm.visibility_range_end = 220.0
			body.add_child(arm)
		if part[0] in ["Kopf", "Heck"]:
			_signs(body, part[0], line, fleet_number)
		add_child(body)
		_nodes.append(body)
	_place()

## Ein Wagenteil mit Scheiben, Innenraum und Fahrgästen, ohne Schilder. Unter host stehen die Leute kurz Modell.
static func wagon(kind: String, dice: RandomNumberGenerator, host: Node) -> Node3D:
	if _meshes.is_empty():
		var source := MODEL.instantiate()
		for mesh: MeshInstance3D in source.get_children():
			_meshes[String(mesh.name)] = mesh.mesh
		source.free()
		_places = JSON.parse_string(FileAccess.get_file_as_string(PLACES))
		var looks := RandomNumberGenerator.new()
		looks.seed = 23
		for pose: String in RIDERS:
			_riders[pose] = range(RIDERS[pose]).map(func(i): return Figure.still(host, Figure.random_look(looks), pose, i * 0.4))
		_riders.Driving = [Figure.still(host, Figure.random_look(looks), "Driving"), Figure.still(host, Figure.random_look(looks), "Driving")]
	var out := MeshInstance3D.new()
	out.mesh = _meshes[kind]
	if kind == "Balg":
		out.material_override = _paint(false, "faltenbalg")
		out.extra_cull_margin = 1.0
		return out
	for i in out.mesh.get_surface_count():
		out.set_surface_override_material(i, Car.glass() if out.mesh.surface_get_material(i).resource_name == "Glas" else _paint(false))
	if kind != "Mitte":
		out.set_instance_shader_parameter("leuchten", Vector4(0, 0, 2.0 if kind == "Kopf" else 0.3, 0))  # vorn Scheinwerfer, hinten Schlusslichter
	var cabin := MeshInstance3D.new()
	cabin.mesh = _meshes[kind + "Innen"]
	cabin.material_override = _paint(true)
	cabin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cabin.visibility_range_end = Car.FAR
	out.add_child(cabin)
	for p: Array in _places[kind].sitze:
		if dice.randf() < TAKEN:
			_seat(out, _riders.Sitting_Idle[dice.randi() % RIDERS.Sitting_Idle], Vector3(p[0], FLOOR, -p[1] - 0.09 * p[2]), 0.0 if p[2] > 0.0 else PI)
	for p: Array in _places[kind].plaetze:
		if dice.randf() < TAKEN:
			_seat(out, _riders.Idle[dice.randi() % RIDERS.Idle], Vector3(p[0], FLOOR, -p[1]), -deg_to_rad(p[2]))
	if _places[kind].has("fahrer"):
		var p: Array = _places[kind].fahrer
		_seat(out, _riders.Driving[dice.randi() % 2], Vector3(p[0], p[2], -p[1]), 0.0)
	return out

static func _seat(wagon_: Node3D, who: Mesh, at: Vector3, turn: float) -> void:
	var rider := MeshInstance3D.new()
	rider.mesh = who
	rider.position = at
	rider.rotation.y = turn
	rider.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rider.visibility_range_end = Car.FAR * 0.7
	wagon_.add_child(rider)

static func _paint(inside: bool, shader := "fahrzeug") -> ShaderMaterial:
	var id := shader + str(inside)
	if not _paints.has(id):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % shader)
		if shader == "fahrzeug":
			m.set_shader_parameter("lack", Color.WHITE)
			m.set_shader_parameter("innenseite", Vector3(0.42, 0.43, 0.42))
			m.set_shader_parameter("raumlicht", 0.3)
			m.set_shader_parameter("innenraum", inside)
		_paints[id] = m
	return _paints[id]

## Zielanzeige aus Leuchtpunkten: vorn Linie und Ziel, neben der Tür dasselbe kleiner, hinten nur die Linie, dazu die Wagennummer
func _signs(body: Node3D, kind: String, line: Dictionary, number: String) -> void:
	var a: Array = _places[kind].anzeige
	var tilt := deg_to_rad(a[3])
	var front := Transform3D(Basis.looking_at(Vector3(0, -sin(tilt), cos(tilt))), Vector3(a[0], a[2], -a[1]))
	var goal: String = line.ziel.to_upper()
	if kind == "Heck":
		body.add_child(label(str(line.linie), LED, 0.30, front, 140.0))
	else:
		body.add_child(label(str(line.linie), LED, 0.30, front * Transform3D(Basis(), Vector3(-0.55, 0, 0)), 140.0))
		var words := goal.split(" ")
		var half := 0
		if goal.length() > 11 and words.size() > 1:  # auf zwei Zeilen, möglichst gleich lang
			half = range(1, words.size()).reduce(func(best, i): return i if absi(" ".join(words.slice(0, i)).length() * 2 - goal.length()) < absi(" ".join(words.slice(0, best)).length() * 2 - goal.length()) else best, 1)
		var rows := [" ".join(words.slice(0, half)), " ".join(words.slice(half))] if half else [goal]
		var longest: int = rows.map(func(r: String): return r.length()).max()
		body.add_child(label("\n".join(rows), LED, minf(0.13 if half else 0.20, 0.98 / 0.6 / longest), front * Transform3D(Basis(), Vector3(0.14, 0, 0)), 90.0))
		var side := Transform3D(Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.RIGHT, -0.017), Vector3(1.150, 2.21, -0.81))
		body.add_child(label("%s %s" % [line.linie, goal], LED, minf(0.15, 0.94 / 0.6 / (goal.length() + 2)), side, 40.0))
	var b: Array = _places[kind].nummer
	var lean := deg_to_rad(b[3])
	var plate := label(number, preload("res://assets/schrift/BebasNeue-Regular.ttf"), 0.17, Transform3D(Basis.looking_at(Vector3(0, -sin(lean), cos(lean))), Vector3(b[0], b[2], -b[1])), 45.0)
	plate.modulate = Color("20262a")
	body.add_child(plate)

static func label(text: String, font: Font, size: float, at: Transform3D, far: float) -> Label3D:
	var out := Label3D.new()
	out.text = text
	out.font = font
	out.font_size = 64
	out.pixel_size = size / 64.0
	out.line_spacing = -10.0
	out.modulate = Color("ffae34")
	out.outline_size = 0
	out.transform = at
	out.visibility_range_end = far
	return out

## Vor dem Losfahren eine freie Stelle suchen
func find_room() -> void:
	for i in 30:
		if not fleet.any(func(t: Tram): return t != self and _nodes.any(func(n: Node3D): return n.visible and t.touches(n.global_position, 9.0))):
			return
		offset = fposmod(offset + 34.0, curve.get_baked_length())
		_place()

func _physics_process(delta: float) -> void:
	_tick += 1
	_owed += delta
	var eye := get_viewport().get_camera_3d()
	if _tick % 5 > 0 and eye and _nodes[2].global_position.distance_to(eye.global_position) > 160.0:
		return
	_drive(_owed)
	_owed = 0.0

func _drive(delta: float) -> void:
	var length := curve.get_baked_length()
	var want := CRUISE
	if _wait > 0.0:
		_wait -= delta
		want = 0.0
	else:
		for s in _stops:
			var d := s - offset
			if d > 0.0 and d < 26.0:
				want = minf(want, maxf(0.9, d * 0.42))
			if absf(d) < 0.25 and _speed < 1.4:
				_wait = STOP
				offset += 0.5
				_speed = 0.0
	_look -= delta
	if _look <= 0.0:
		_look = 0.17
		_clear = _look_ahead()
	if not _clear:
		want = 0.0
	_speed = move_toward(_speed, want, (5.0 if want < _speed else PULL) * delta)
	_still = _still + delta if _speed < 0.1 and _wait <= 0.0 else 0.0
	offset += _speed * delta
	if offset > length + LENGTH + 40.0:
		offset = -5.0
	_place()

## Ist das Gleis auf den nächsten Metern frei?
func _look_ahead() -> bool:
	lane.clear()
	if _wait < 2.0 and _nodes[0].visible and _nodes[0].global_position.distance_squared_to(Passerby.viewer) < 75000.0:
		for i in int(6.0 + _speed * 1.75):
			var p := _rail(offset + 2.5 + i * 2.0)
			lane.append(Vector2(p.x, p.z))
	_open = lane.size()
	var way: Array[Vector3] = []
	for d in [6.5, 9.5, 12.5, 15.5]:
		way.append(_rail(offset + d))
	var blocked := false
	for o in obstacles:
		if is_instance_valid(o) and o.is_visible_in_tree() and o.global_position.distance_squared_to(way[1]) < 400.0:
			if way.any(func(p: Vector3): return o.distance_to(p) < 1.3 if o is Car else o.global_position.distance_to(p) < 1.9):
				blocked = true
				if o is Car:  # neben ihm kommt sie nicht vorbei, dort kann man ein- und aussteigen
					_open = mini(_open, _until(o))
	if blocked:
		return false
	for i in 6:
		if i < lane.size() - 1 and not Crowd.near(lane[i + 1], 1.6).is_empty():
			return false
	for t in fleet:
		if t != self and way.slice(0, 3).any(func(p: Vector3): return t.touches(p, 0.5)):
			_held += 0.17
			return _held > _patience
	_held = 0.0 if _held < _patience or _held > _patience + 6.0 else _held + 0.17
	return true

## So viele Punkte von lane liegen vor diesem Wagen
func _until(car: Car) -> int:
	for i in lane.size():
		if car.distance_to(Vector3(lane[i].x, car.global_position.y, lane[i].y)) < 1.3:
			return i
	return lane.size()

## Richtung hinaus, falls die Stelle im Gleis vor dieser Bahn liegt, sonst null
func way_out(at: Vector2) -> Vector2:
	for i in _open:
		var d := at - lane[i]
		if d.length_squared() < 3.8:
			var along := lane[mini(i + 1, lane.size() - 1)] - lane[maxi(i - 1, 0)]
			var side := Vector2(-along.y, along.x).normalized()
			return side if d.dot(side) >= 0.0 else -side
	return Vector2.ZERO

## Kommt diese Bahn gleich hier vorbei?
func is_bound_for(at: Vector2, room: float) -> bool:
	for p in lane:
		if p.distance_squared_to(at) < room * room:
			return true
	return false

## Sekunden, bis der Bug diese Stelle der Strecke erreicht, wenn nichts dazwischenkommt
func time_to(at: float) -> float:
	var way := at - offset - NOSE
	if way <= 0.0:
		return 0.0
	var time := maxf(_wait, 0.0)
	for s in _stops:
		if s > offset - 0.25 and s < at - NOSE:  # bis sie hält, siehe _drive
			time += STOP + 4.0  # dazu das Bremsen und Anfahren
	var grow := (CRUISE - _speed) / PULL  # so lange dauert es bis zum vollen Tempo
	var far := (_speed + CRUISE) / 2.0 * grow
	return time + ((sqrt(_speed * _speed + 2.0 * PULL * way) - _speed) / PULL if way < far else grow + (way - far) / CRUISE)

## Muss sie selbst gerade warten? Dann darf man vor ihr noch vorbei, sonst stünde man mitten auf der Kreuzung anderen im Weg.
func is_waiting() -> bool:
	return _still > 2.0

## Kommt sie schon länger nicht mehr weiter?
func is_stuck() -> bool:
	return _still > 10.0

func motion() -> Vector2:
	return Crowd.flat(-_nodes[0].global_basis.z).normalized() * _speed

func is_near(at: Vector2, room: float) -> bool:
	return Crowd.flat(_nodes[3].global_position).distance_squared_to(at) < room * room

## Grundriss der Wagen als Kreise von einem Meter dreißig
func circles() -> PackedVector2Array:
	if _drawn != Engine.get_physics_frames():
		_drawn = Engine.get_physics_frames()
		_circles.clear()
		for i in _nodes.size():
			if _nodes[i].visible:
				var axis := Crowd.flat(_nodes[i].global_basis.z)
				var reach: float = SIZES[PARTS[i][0]].z / 2.0 - 1.0
				for k in ([-1.0, -0.35, 0.35, 1.0] if reach > 1.0 else [0.0]):
					_circles.append(Crowd.flat(_nodes[i].global_position) + axis * k * reach)
	return _circles

func position_of_head() -> Vector3:
	return _nodes[0].global_position

func is_coming(to: Vector3) -> bool:
	return (_speed > 0.0 or not lane.is_empty()) and _nodes[3].global_position.distance_squared_to(to) < 50000.0

## Wagenteile in der Nähe an die Liste hängen: [Knoten, halbe Größe]
func parts_near(at: Vector2, found: Array) -> void:
	var p := Vector3(at.x, _nodes[3].global_position.y, at.y)
	if _nodes[3].global_position.distance_squared_to(p) < 900.0:
		for i in _nodes.size():
			if _nodes[i].visible and _nodes[i].global_position.distance_squared_to(p) < 200.0:
				found.append([_nodes[i], SIZES[PARTS[i][0]] * 0.5])

## Steht ein Wagen dieser Bahn an der Stelle?
func touches(at: Vector3, room: float) -> bool:
	if _nodes[3].global_position.distance_squared_to(at) > 900.0:
		return false
	for n in _nodes:
		if n.visible:
			var q := n.to_local(at)
			if absf(q.x) < 1.3 + room and absf(q.z) < 4.2 + room:
				return true
	return false

func _rail(s: float) -> Vector3:
	var p := curve.sample_baked(clampf(s, 0.0, curve.get_baked_length()))
	return Terrain.on(p.x, p.z, 0.02)

func _place() -> void:
	var length := curve.get_baked_length()
	for i in _nodes.size():
		var s: float = offset - PARTS[i][1]
		_nodes[i].visible = s > 0.5 and s < length - 0.5
		if not _nodes[i].visible:
			_nodes[i].position = Vector3(0, DEPTH, 0)
			continue
		var a := _rail(s - 2.2)
		var b := _rail(s + 2.2)
		var dir := (b - a).normalized()
		if i == _nodes.size() - 1:
			dir = -dir  # das Heck schaut nach hinten
		_nodes[i].global_transform = Transform3D(Basis.looking_at(dir), (a + b) * 0.5)
	if Crowd.flat(_nodes[3].global_position).distance_squared_to(Crowd.flat(Passerby.viewer)) < 32400.0:
		for i in range(1, _nodes.size(), 2):  # die Faltenbälge folgen den Enden ihrer Nachbarn
			var folds: MeshInstance3D = _nodes[i].get_child(0)
			for side in [-1, 1]:
				var mate := _nodes[i + side]
				if mate.visible:
					var turned: bool = i + side == _nodes.size() - 1
					var end := mate.global_transform * Vector3(0, 0, ENDS[PARTS[i + side][0]] * (-side if not turned else 1))
					var o: Vector3 = _nodes[i].to_local(end)
					var d: Vector3 = _nodes[i].global_basis.inverse() * mate.global_basis.z * (1.0 if turned else -1.0)
					folds.set_instance_shader_parameter("vorn" if side < 0 else "hinten", Vector4(o.x, o.y, o.z, atan2(-d.x, -d.z)))
