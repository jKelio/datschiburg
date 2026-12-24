class_name Tram
extends Node3D
## Strassenbahn auf dem echten Gleisverlauf vom Dom bis zum Ulrichsplatz. Haelt an und bremst vor Hindernissen.

const MODEL := preload("res://assets/fahrzeuge/tram.glb")
const PARTS := [["Kopf", 0.0], ["Balg", 5.1], ["Mitte", 9.05], ["Balg", 12.95], ["Mitte", 16.9], ["Balg", 20.8], ["Kopf", 25.9]]
const LENGTH := 26.0
const STOPS := [Vector2(17, -10), Vector2(24, -186), Vector2(160, -690), Vector2(-34, 300)]
const CRUISE := 8.5

var curve := Curve3D.new()
var obstacles: Array[Node3D] = []
var backwards := false
var offset := 0.0
var _speed := 0.0
var _wait := 0.0
var _stops: Array[float] = []
var _nodes: Array[Node3D] = []

func setup(track: Array, reverse: bool, start: float) -> void:
	backwards = reverse
	var points: Array[Vector2] = []
	for p in track:
		points.append(Vector2(p[0], p[1]))
	for i in points.size():
		var p := points[i]
		if reverse:  # zweites Gleis 3,1 m weiter oestlich
			var d := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
			p += Vector2(-d.y, d.x) * 3.1
		curve.add_point(Vector3(p.x, 0.02, -p.y))
	for s in STOPS:
		_stops.append(curve.get_closest_offset(Vector3(s.x, 0, -s.y)))
	offset = start * curve.get_baked_length()
	var source := MODEL.instantiate()
	for part in PARTS:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		var mesh: MeshInstance3D = source.get_node(part[0]).duplicate()
		mesh.material_override = ShaderMaterial.new()
		mesh.material_override.shader = preload("res://shaders/stein.gdshader")
		body.add_child(mesh)
		if part[0] != "Balg":
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			shape.shape.size = Vector3(2.3, 3.1, 8.6 if part[0] == "Kopf" else 7.0)
			shape.position.y = 1.85
			body.add_child(shape)
		if part[0] == "Kopf":
			var sign := Label3D.new()
			sign.text = "2 Augsburg West" if reverse else "2 Haunstetten"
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

func _physics_process(delta: float) -> void:
	var length := curve.get_baked_length()
	var want := CRUISE
	if _wait > 0.0:
		_wait -= delta
		want = 0.0
	else:
		for s in _stops:
			var d := (offset - s) if backwards else (s - offset)
			if d > 0.0 and d < 26.0:
				want = minf(want, maxf(0.9, d * 0.42))
			if absf(d) < 0.25 and _speed < 1.4:
				_wait = 6.0
				offset += -0.5 if backwards else 0.5
				_speed = 0.0
	var front := curve.sample_baked(offset + (-9.0 if backwards else 9.0))
	for o in obstacles:
		if is_instance_valid(o) and o.is_visible_in_tree():
			var gap := o.global_position - front
			if Vector2(gap.x, gap.z).length() < 6.5:
				want = 0.0
	_speed = move_toward(_speed, want, (5.0 if want < _speed else 1.1) * delta)
	offset += (-_speed if backwards else _speed) * delta
	if backwards and offset < -LENGTH: offset = length + LENGTH
	if not backwards and offset > length + LENGTH: offset = -LENGTH
	_place()

func _place() -> void:
	var length := curve.get_baked_length()
	for i in _nodes.size():
		var s: float = offset + (PARTS[i][1] if backwards else -PARTS[i][1])
		var a := curve.sample_baked(clampf(s - 2.2, 0, length))
		var b := curve.sample_baked(clampf(s + 2.2, 0, length))
		var dir := (a - b if backwards else b - a).normalized()
		if i == _nodes.size() - 1:
			dir = -dir  # hinterer Fuehrerstand
		_nodes[i].visible = s > 0.5 and s < length - 0.5
		if dir.length() > 0.5:
			_nodes[i].global_transform = Transform3D(Basis.looking_at(dir), (a + b) * 0.5 if _nodes[i].visible else Vector3(0, -50, 0))
