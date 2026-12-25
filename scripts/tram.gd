class_name Tram
extends Node3D
## Straßenbahn auf dem echten Gleisverlauf ihrer Linie. Sie hält an Haltestellen, bremst vor Hindernissen
## und lässt anderen Bahnen den Vortritt. An Ampeln hat sie Vorrang, siehe signals.gd.

const MODEL := preload("res://assets/fahrzeuge/tram.glb")
const PARTS := [["Kopf", 0.0], ["Balg", 5.1], ["Mitte", 9.05], ["Balg", 12.95], ["Mitte", 16.9], ["Balg", 20.8], ["Kopf", 25.9]]
const SIZES := {Kopf = Vector3(2.3, 3.1, 8.6), Mitte = Vector3(2.3, 3.1, 7.0), Balg = Vector3(2.0, 3.1, 1.5)}
const LENGTH := 26.0
const NOSE := 4.3     # vom Bezugspunkt bis zur Stoßstange
const CRUISE := 8.5
const PULL := 1.1     # Beschleunigung in m/s²
const STOP := 7.0     # Aufenthalt an einer Haltestelle in Sekunden
const DEPTH := -90.0  # hier warten Wagen, die gerade nicht im Spielgebiet sind

var curve := Curve3D.new()
var obstacles: Array[Node3D] = []
var fleet: Array[Tram] = []  # alle Bahnen, auch diese
var offset := 0.0
var lane := PackedVector2Array()  # Gleis vor dem Wagen (x, z), auf dem gleich diese Bahn kommt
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

func setup(line: Dictionary, start: float) -> void:
	for p in line.punkte:
		curve.add_point(Vector3(p[0], 0, -p[1]))
	for s in line.halte:
		_stops.append(curve.get_closest_offset(Vector3(s[0], 0, -s[1])))
	offset = start * curve.get_baked_length()
	_tick = randi() % 5
	_look = randf() * 0.17
	_patience = randf_range(12.0, 24.0)
	var source := MODEL.instantiate()
	for part in PARTS:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		var mesh: MeshInstance3D = source.get_node(part[0]).duplicate()
		mesh.material_override = ShaderMaterial.new()
		mesh.material_override.shader = preload("res://shaders/stein.gdshader")
		body.add_child(mesh)
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = SIZES[part[0]]
		shape.position.y = 1.85
		body.add_child(shape)
		if _nodes.size() == 2:  # der Stromabnehmer sitzt auf dem dritten Wagenteil
			var arm: MeshInstance3D = source.get_node("Buegel").duplicate()
			arm.material_override = mesh.material_override
			arm.visibility_range_end = 220.0
			body.add_child(arm)
		if part[0] == "Kopf":
			var sign := Label3D.new()
			var goal: String = line.ziel
			sign.text = "%s %s" % [line.linie, goal if goal.length() < 21 else goal.get_slice(" ", goal.get_slice_count(" ") - 1)]
			sign.font_size = 48
			sign.pixel_size = 0.0034
			sign.modulate = Color("ffb23e")
			sign.outline_size = 0
			sign.position = Vector3(0, 2.69, -(9.4 / 2 - 1.7 + 1.075))
			sign.rotation.y = PI
			body.add_child(sign)
		add_child(body)
		_nodes.append(body)
	source.free()
	_place()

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
		for i in 6:
			if i < lane.size() - 1 and not Crowd.near(lane[i + 1], 1.6).is_empty():
				return false
	var way: Array[Vector3] = []
	for d in [6.5, 9.5, 12.5, 15.5]:
		way.append(_rail(offset + d))
	for o in obstacles:
		if is_instance_valid(o) and o.is_visible_in_tree() and o.global_position.distance_squared_to(way[1]) < 400.0:
			for p in way:
				if (o.distance_to(p) < 1.3 if o is Car else o.global_position.distance_to(p) < 1.9):
					return false
	for t in fleet:
		if t != self and way.slice(0, 3).any(func(p: Vector3): return t.touches(p, 0.5)):
			_held += 0.17
			return _held > _patience
	_held = 0.0 if _held < _patience or _held > _patience + 6.0 else _held + 0.17
	return true

## Richtung hinaus, falls die Stelle im Gleis vor dieser Bahn liegt, sonst null
func way_out(at: Vector2) -> Vector2:
	for i in lane.size():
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
			dir = -dir  # hinterer Führerstand
		_nodes[i].global_transform = Transform3D(Basis.looking_at(dir), (a + b) * 0.5)
