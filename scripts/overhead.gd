class_name Overhead
## Oberleitung der Straßenbahn aus strassenraum.json: Fahrdraht, Spanndrähte mit Isolatoren, Ausleger und Masten.

const RANGE := 320.0   # weiter weg sind die Drähte zu dünn
const SAG := 0.00013   # Durchhang des Fahrdrahts je Meter Spannweite im Quadrat
const WIRE := Color("2a2d30")
const INSULATOR := Color("6a4a3a")
const METAL := Color("88938f")

static func build(city: City, data: Dictionary) -> void:
	var wires := {}
	var tubes := {}
	for flat: Array in data.fahrdraht:
		var line := _points(flat)
		for i in line.size() - 1:
			var span := line[i].distance_to(line[i + 1])
			var parts := 1 if span < 9.0 else 4
			var before := line[i]
			for k in range(1, parts + 1):
				var t := float(k) / parts
				var next := line[i].lerp(line[i + 1], t) + Vector3.DOWN * span * span * SAG * 4.0 * t * (1.0 - t)
				_wire(wires, before, next, 0.014, WIRE)
				before = next
	for flat: Array in data.spanndraht:
		var line := _points(flat)
		for i in line.size() - 1:
			_wire(wires, line[i], line[i + 1], 0.009, WIRE)
		for pair in [[line[0], line[1]], [line[-1], line[-2]]]:  # Isolatoren am Anker und vor dem ersten Gleis
			var way: Vector3 = pair[0].direction_to(pair[1])
			_wire(wires, pair[0], pair[0] + way * 0.16, 0.05, METAL)
			for at in [0.7, pair[0].distance_to(pair[1]) - 0.9]:
				_wire(wires, pair[0] + way * at, pair[0] + way * (at + 0.22), 0.032, INSULATOR)
	for flat: Array in data.aufhaengung:
		var line := _points(flat)
		_wire(wires, line[0], line[1], 0.012, WIRE)
	for flat: Array in data.ausleger:
		var line := _points(flat)
		_tube(_tool(tubes, line[0]), line[0], line[1], 0.035, 0.03, METAL)
	var body := StaticBody3D.new()
	for mast: Array in data.masten:
		var foot := Vector3(mast[0], mast[2], -mast[1])
		var tool := _tool(tubes, foot)
		_tube(tool, foot + Vector3.DOWN * 0.4, foot + Vector3.UP * 0.35, 0.17, 0.16, METAL.darkened(0.2))
		_tube(tool, foot + Vector3.UP * 0.35, foot + Vector3.UP * mast[3], 0.12, 0.075, METAL)
		_tube(tool, foot + Vector3.UP * mast[3], foot + Vector3.UP * (mast[3] + 0.07), 0.09, 0.02, METAL.darkened(0.2))
		var shape := CollisionShape3D.new()
		shape.shape = CylinderShape3D.new()
		shape.shape.radius = 0.16
		shape.shape.height = mast[3]
		shape.position = foot + Vector3.UP * mast[3] / 2.0
		body.add_child(shape)
	city.add_child(body)
	var thin := ShaderMaterial.new()
	thin.shader = load("res://shaders/draht.gdshader")
	for tool: SurfaceTool in wires.values():
		var part := _part(city, tool, thin)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = RANGE + City.CELL
		part.extra_cull_margin = 1.0
	for tool: SurfaceTool in tubes.values():
		_part(city, tool, city.materials.Requisite)

static func _points(flat: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, flat.size(), 3):
		out.append(Vector3(flat[i], flat[i + 2], -flat[i + 1]))
	return out

static func _part(city: City, tool: SurfaceTool, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	part.material_override = mat
	city.add_child(part)
	return part

static func _tool(cells: Dictionary, at: Vector3) -> SurfaceTool:
	var key := Vector2i((Vector2(at.x, at.z) / City.CELL).floor())
	if not cells.has(key):
		cells[key] = SurfaceTool.new()
		cells[key].begin(Mesh.PRIMITIVE_TRIANGLES)
		cells[key].set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	return cells[key]

static func _wire(cells: Dictionary, a: Vector3, b: Vector3, half: float, color: Color) -> void:
	var tool := _tool(cells, a)
	var way := a.direction_to(b)
	tool.set_custom(0, Color(way.x, way.y, way.z, half))
	tool.set_color(color)
	for corner: Array in [[a, -1.0], [b, -1.0], [b, 1.0], [a, -1.0], [b, 1.0], [a, 1.0]]:
		tool.set_uv(Vector2(corner[1], 0.0))
		tool.add_vertex(corner[0])

## Rohr mit acht Ecken, an beiden Enden offen
static func _tube(tool: SurfaceTool, a: Vector3, b: Vector3, thick_a: float, thick_b: float, color: Color) -> void:
	const SIDES := 8
	var way := a.direction_to(b)
	var right := way.cross(Vector3.RIGHT if absf(way.x) < 0.7 else Vector3.FORWARD).normalized()
	tool.set_color(color)
	tool.set_custom(0, Color())
	for i in SIDES:
		var n := right.rotated(way, TAU * i / SIDES)
		var m := right.rotated(way, TAU * (i + 1) / SIDES)
		for corner: Array in [[a, n, thick_a], [b, n, thick_b], [b, m, thick_b], [a, n, thick_a], [b, m, thick_b], [a, m, thick_a]]:
			tool.set_normal(corner[1])
			tool.add_vertex(corner[0] + corner[1] * corner[2])
