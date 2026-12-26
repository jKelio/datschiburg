class_name Departures
extends Node3D
## Zugzielanzeiger unter den Bahnsteigdächern: Gleis, Abfahrt nach der Uhr des Rechners, Zuggattung und Ziel des nächsten Zugs

const SPOTS := [-30.0, 26.0]  # Meter entlang des Bahnsteigs ab der Mitte des Bahnhofs, dort wird die nächste freie Stelle gesucht
const SIZE := Vector3(2.3, 0.72, 0.14)
const HIGH := 3.05            # Mitte der Tafel über dem Bahnsteig
const BLUE := Color("21386c")

class Board:
	var track := 0
	var at := Vector3.ZERO
	var lines: Array[Label3D] = []  # je Seite Gleis, Abfahrt und Ziel

var boards: Array[Board] = []
var _wait := 0.0
var _city: City

func setup(city: City) -> void:
	_city = city

func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or Engine.get_physics_frames() < 6:  # die Kollision der Dächer steht erst nach dem ersten Takt bereit
		return
	_wait = 1.0
	var fresh := boards.is_empty()
	if fresh:
		_build()
	var eye := get_viewport().get_camera_3d()
	for b in boards:
		if fresh or eye and b.at.distance_to(eye.global_position) < 130.0:
			_write(b)

func _build() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var space := get_world_3d().direct_space_state
	for station in Platforms.list:
		var axis: Vector2 = (station.to - station.from).normalized()
		for track: int in station.tracks:
			for spot: float in SPOTS:
				var b := Board.new()
				b.track = track
				for i in 14:
					var there: float = Platforms.along(station, Platforms.MIDDLE) + spot + i * 0.7 * (1 if i % 2 == 0 else -1)
					var p := Platforms.beside(station, there, track, 2.45)
					b.at = Platforms.at(station, p, HIGH)
					var query := PhysicsShapeQueryParameters3D.new()
					query.shape = BoxShape3D.new()
					query.shape.size = SIZE + Vector3(0.1, 0.0, 0.5)
					query.transform = Rails._frame(b.at, axis)
					if space.intersect_shape(query, 1).is_empty():
						break
				_hang(tool, b, axis, space)
				boards.append(b)
	Rails._part(_city, tool, _city.materials.Requisite).visibility_range_end = 260.0

func _hang(tool: SurfaceTool, b: Board, axis: Vector2, space: PhysicsDirectSpaceState3D) -> void:
	var frame := Rails._frame(b.at, axis)
	Rails.box(tool, frame, SIZE, BLUE)
	Rails.box(tool, frame * Transform3D(Basis(), Vector3(0, SIZE.y / 2.0 + 0.02, 0)), Vector3(SIZE.x + 0.06, 0.05, SIZE.z + 0.05), Color("8d9294"))
	for side: float in [-0.8, 0.8]:
		var foot := frame * Vector3(side, SIZE.y / 2.0, 0)
		var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.1, foot + Vector3.UP * 5.0, 1))
		Rails.bar(tool, foot, roof.position if roof else foot + Vector3.UP * 0.3, 0.025, Color("6d7476"))
	for turn: float in [0.0, PI]:
		var face := frame * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		b.lines.append(_label(face, Vector3(-0.92, 0.0, SIZE.z / 2.0 + 0.012), 120, HORIZONTAL_ALIGNMENT_CENTER))
		b.lines.append(_label(face, Vector3(-0.62, 0.17, SIZE.z / 2.0 + 0.012), 58, HORIZONTAL_ALIGNMENT_LEFT))
		b.lines.append(_label(face, Vector3(-0.62, -0.13, SIZE.z / 2.0 + 0.012), 84, HORIZONTAL_ALIGNMENT_LEFT))

func _label(face: Transform3D, at: Vector3, size: int, align: HorizontalAlignment) -> Label3D:
	var l := Label3D.new()
	l.font_size = size
	l.pixel_size = 0.0034
	l.outline_size = 0
	l.modulate = Color("f4f2ea")
	l.horizontal_alignment = align
	l.visibility_range_end = 70.0
	l.transform = face * Transform3D(Basis(), at)
	add_child(l)
	return l

func _write(b: Board) -> void:
	var next := (get_parent() as Railway).departure(b.track)
	for i in 2:
		b.lines[i * 3].text = str(b.track)
		b.lines[i * 3 + 1].text = "" if next.is_empty() else "%s   %s" % [clock_after(next[2]), next[0]]
		b.lines[i * 3 + 2].text = "" if next.is_empty() else next[1]

static func clock_after(seconds: float) -> String:
	var t := Time.get_time_dict_from_system()
	var minutes := int(t.hour * 60 + t.minute + (t.second + seconds) / 60.0) % 1440
	return "%02d:%02d" % [minutes / 60, minutes % 60]
