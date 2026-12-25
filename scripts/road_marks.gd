class_name RoadMarks
## Fahrbahnmarkierungen aus strassenraum.json: Linien als Bänder, Pfeile und Fahrräder als kleine Vierecke auf der
## Fahrbahn. Gezeichnet werden sie von markierung.gdshader.

const STEP := 1.0      # so oft folgt eine Linie dem Gelände
const RANGE := 260.0   # weiter weg sieht man sie nicht mehr
const SIGNS := {32: Vector2(0.62, 1.0)}  # halbe Größe je Art
const ARROW := Vector2(0.85, 2.65)

static func build(city: City, data: Dictionary) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/markierung.gdshader")
	mat.set_shader_parameter("karte", load("res://assets/stadt/boden_sdf.png"))
	var cells := {}
	for line: Array in data.linien:
		_line(cells, line)
	for sign: Array in data.zeichen:
		_sign(cells, sign)
	for tool: SurfaceTool in cells.values():
		var part := MeshInstance3D.new()
		part.mesh = tool.commit()
		part.material_override = mat
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = RANGE + City.CELL
		part.extra_cull_margin = 2.0
		city.add_child(part)

static func _tool(cells: Dictionary, at: Vector2) -> SurfaceTool:
	var key := Vector2i((at / City.CELL).floor())
	if not cells.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		tool.set_custom_format(1, SurfaceTool.CUSTOM_RGB_FLOAT)
		cells[key] = tool
	return cells[key]

static func _line(cells: Dictionary, line: Array) -> void:
	var points := PackedVector2Array()
	var flat: Array = line[3]
	for i in range(0, flat.size(), 2):
		var p := Vector2(flat[i], -flat[i + 1])
		if points.is_empty():
			points.append(p)
			continue
		var from := points[-1]
		var steps := ceili(from.distance_to(p) / STEP)
		for k in range(1, steps + 1):
			points.append(from.lerp(p, float(k) / steps))
	var sides := PackedVector2Array()  # quer zur Linie, an Knicken auf Gehrung
	for i in points.size():
		var way := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		sides.append(Vector2(-way.y, way.x))
	var kind := Color(line[0], line[1], line[2], 0.0)
	var far := 0.0
	for i in points.size() - 1:
		var next := far + points[i].distance_to(points[i + 1])
		_quad(_tool(cells, points[i]), points[i], points[i + 1], sides[i], sides[i + 1], far, next, kind)
		far = next

static func _sign(cells: Dictionary, sign: Array) -> void:
	var at := Vector2(sign[1], -sign[2])
	var ahead := Vector2.from_angle(deg_to_rad(-90.0 - sign[3]))
	var side := Vector2(-ahead.y, ahead.x)
	var half: Vector2 = SIGNS.get(int(sign[0]), ARROW)
	var steps := ceili(half.y * 2.0 / STEP)
	for i in steps:
		var a := lerpf(-half.y, half.y, float(i) / steps)
		var b := lerpf(-half.y, half.y, (i + 1.0) / steps)
		_quad(_tool(cells, at), at + ahead * a, at + ahead * b, side, side, a, b, Color(half.x, 1.0, 0.0, sign[0]))

## Stück eines Bandes, breite wie der Zebrastreifen quer noch einmal geteilt
static func _quad(tool: SurfaceTool, a: Vector2, b: Vector2, side_a: Vector2, side_b: Vector2, from: float, to: float, kind: Color) -> void:
	tool.set_custom(0, kind)
	var columns := ceili(kind.r * 2.0 / STEP)
	for k in columns:
		var left := lerpf(-1.0, 1.0, float(k) / columns)
		var right := lerpf(-1.0, 1.0, (k + 1.0) / columns)
		for corner: Array in [[a, side_a, left, from], [b, side_b, left, to], [b, side_b, right, to], [a, side_a, left, from], [b, side_b, right, to], [a, side_a, right, from]]:
			var side: Vector2 = corner[1]
			# Die Höhe gilt am Rand des Bandes, der Shader schiebt den Punkt erst später dorthin
			var p: Vector2 = corner[0] + side * corner[2] * kind.r
			var slope := (Terrain.height(p.x + side.x, p.y + side.y) - Terrain.height(p.x - side.x, p.y - side.y)) / 2.0
			tool.set_uv(Vector2(corner[2], corner[3]))
			tool.set_normal(Vector3(Terrain.height(p.x - 1.0, p.y) - Terrain.height(p.x + 1.0, p.y), 2.0, Terrain.height(p.x, p.y - 1.0) - Terrain.height(p.x, p.y + 1.0)).normalized())
			tool.set_custom(1, Color(side.x, slope, side.y))
			tool.add_vertex(Vector3(corner[0].x, Terrain.height(p.x, p.y) - slope * corner[2] * kind.r, corner[0].y))
