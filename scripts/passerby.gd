class_name Passerby
extends Node3D
## Passant: schlendert zwischen zufälligen Punkten auf einem Platz und weicht schnellen Autos aus.

static var danger: Array[Car] = []  # Autos, vor denen man sich in Acht nimmt
static var viewer := Vector3.ZERO   # wo der Spieler gerade ist

var figure := Figure.new()
var center := Vector2.ZERO  # x, z
var radius := 20.0
var avoid: Array = []       # [[Vector2, Radius], ...]
var rng := RandomNumberGenerator.new()
var _goal := Vector2.ZERO
var _pause := 0.0
var _panic := 0.0
var _speed := 1.35
var _beat := randi() % 12

func _ready() -> void:
	add_child(figure)
	figure.setup(Figure.random_look(rng))
	scale = Vector3.ONE * rng.randf_range(0.92, 1.05)
	_speed = rng.randf_range(1.15, 1.6)
	_goal = _spot(center)
	position = Terrain.walk(_goal.x, _goal.y)
	_pause = rng.randf_range(0.0, 5.0)

func _spot(from: Vector2) -> Vector2:
	for i in 24:
		var p := center + Vector2.from_angle(rng.randf() * TAU) * radius * sqrt(rng.randf())
		var ok := true
		for a in avoid:
			if Geometry2D.get_closest_point_to_segment(a[0], from, p).distance_to(a[0]) < a[1]:
				ok = false
		if ok:
			return p
	return from

## Am Ziel angekommen: weitergehen oder kurz stehen bleiben
func _arrive(here: Vector2) -> void:
	_goal = _spot(here)
	_pause = rng.randf_range(1.5, 8.0) if rng.randf() < 0.45 else 0.0

## Weit weg oder außerhalb des Bildes reicht es, das Skelett seltener zu bewegen
func _animate(delta: float) -> void:
	_beat += 1
	var eye := get_viewport().get_camera_3d()
	var every := 12
	if eye and eye.is_position_in_frustum(position + Vector3.UP):
		var gap := position.distance_to(eye.global_position)
		every = 1 if gap < 22.0 else (2 if gap < 45.0 else 4)
	figure.advance(delta, _beat % every == 0)

func _process(delta: float) -> void:
	var near := position.distance_squared_to(viewer) < 40000.0
	if near != visible:  # in der Ferne spart sich die Figur jede Bewegung
		visible = near
		figure.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	if not near:
		return
	_animate(delta)
	var here := Vector2(position.x, position.z)
	for t in danger:
		var v := t.linear_velocity
		var d := here - Vector2(t.global_position.x, t.global_position.z)
		if v.length() > 4.0 and d.length() < 4.0 + v.length() * 0.7 and d.dot(Vector2(v.x, v.z)) > 0.0 and _panic <= 0.0:
			var side := Vector2(v.z, -v.x).normalized()
			_goal = here + side * signf(side.dot(d) + 0.01) * 7.0
			_panic = 1.6
			_pause = 0.0
	_panic -= delta
	if _pause > 0.0:
		_pause -= delta
		return
	var way := _goal - here
	if way.length() < 0.3:
		_arrive(here)
		if _pause > 0.0:
			figure.play("Idle_Talking" if rng.randf() < 0.4 else "Idle")
		return
	var speed := 5.2 if _panic > 0.0 else _speed
	figure.play("Jog_Fwd" if _panic > 0.0 else "Walk", speed / (4.2 if _panic > 0.0 else 1.35))
	var step := way.normalized() * minf(speed * delta, way.length())
	position = Terrain.walk(here.x + step.x, here.y + step.y)
	rotation.y = lerp_angle(rotation.y, atan2(-way.x, -way.y), 1.0 - exp(-8.0 * delta))
