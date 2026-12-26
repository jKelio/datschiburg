class_name Catenary
## Oberleitung der Bahn aus gleise.json: Gittermasten, Querträger, Tragseil mit Hängern und Fahrdraht, dazu die Lichtsignale.

const RANGE := 420.0  # weiter weg sind die Drähte zu dünn
const SYSTEM := 1.5   # das Tragseil hängt am Mast so weit über dem Fahrdraht
const STEEL := Color("8b9290")
const WIRE := Color("33373a")
const INSULATOR := Color("7a4a38")
const SHADE := 0.11   # halbe Breite der Balken, die statt der Gitter Schatten werfen: Die 3 cm schmalen Streben sind ab etwa 20 m dünner als ein Punkt der Schattenkarte

static func build(city: City) -> void:
	var data := Rails.data()
	var wires := {}
	var steels := {}
	var shades := {}
	var body := StaticBody3D.new()
	for flat: Array in data.draht:
		_span(wires, Overhead._points(flat))
	for mast: Array in data.masten:
		_mast(_tool(steels, mast), mast)
		var foot := Vector3(mast[0], mast[2], -mast[1])
		Rails.bar(_tool(shades, mast), foot, foot + Vector3.UP * mast[3], SHADE, STEEL)
		Rails._add_box(body, Transform3D(Basis(Vector3.UP, deg_to_rad(mast[4])), Vector3(mast[0], mast[2] + mast[3] / 2.0, -mast[1])), Vector3(0.55, mast[3], 0.55))
	for yoke: Array in data.joche:
		var one: Array = data.masten[yoke[0]]
		_yoke(wires, _tool(steels, one), _tool(shades, one), one, data.masten[yoke[1]], yoke)
	city.add_child(body)
	var thin := ShaderMaterial.new()
	thin.shader = load("res://shaders/draht.gdshader")
	for tool: SurfaceTool in wires.values():
		var part := Overhead._part(city, tool, thin)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = RANGE + City.CELL
		part.extra_cull_margin = 1.0
	for tool: SurfaceTool in steels.values():
		var part := Rails._part(city, tool, city.materials.Requisite)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 900.0
	for tool: SurfaceTool in shades.values():
		var part := Rails._part(city, tool, city.materials.Requisite)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		part.visibility_range_end = 260.0 + City.CELL

static func _tool(cells: Dictionary, at: Array) -> SurfaceTool:
	return Rails._tool(cells, Vector2i((Vector2(at[0], -at[1]) / City.CELL).floor()))

## Ein Feld zwischen zwei Masten: gerader Fahrdraht, durchhängendes Tragseil, dazwischen Hänger
static func _span(wires: Dictionary, line: PackedVector3Array) -> void:
	var total := 0.0
	for i in line.size() - 1:
		total += line[i].distance_to(line[i + 1])
	var sag := minf(SYSTEM - 0.35, total * total * 0.00031)
	var far := 0.0
	var before := line[0] + Vector3.UP * SYSTEM
	for i in line.size() - 1:
		Overhead._wire(wires, line[i], line[i + 1], 0.013, WIRE)
		far += line[i].distance_to(line[i + 1])
		var t := far / total
		var next := line[i + 1] + Vector3.UP * (SYSTEM - sag * 4.0 * t * (1.0 - t))
		Overhead._wire(wires, before, next, 0.012, WIRE)
		if i < line.size() - 2:
			Overhead._wire(wires, next, line[i + 1], 0.006, WIRE)
		before = next

## Gittermast: vier Eckstiele, dazwischen Streben im Zickzack
static func _mast(tool: SurfaceTool, mast: Array) -> void:
	var foot := Transform3D(Basis(Vector3.UP, deg_to_rad(mast[4])), Vector3(mast[0], mast[2] - 0.3, -mast[1]))
	var high: float = mast[3] + 0.3
	Rails.box(tool, foot * Transform3D(Basis(), Vector3(0, 0.25, 0)), Vector3(0.85, 0.6, 0.85), Rails.CONCRETE)
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var at := func(corner: int, t: float) -> Vector3:
		var half := lerpf(0.27, 0.13, t)
		return foot * Vector3(corners[corner % 4].x * half, 0.4 + (high - 0.4) * t, corners[corner % 4].y * half)
	for c in 4:
		Rails.bar(tool, at.call(c, 0.0), at.call(c, 1.0), 0.032, STEEL)
	var steps := roundi(high / 0.95)
	for i in steps:
		for c in 4:
			var flip := (i + c) % 2
			Rails.bar(tool, at.call(c + flip, float(i) / steps), at.call(c + 1 - flip, float(i + 1) / steps), 0.016, STEEL)
	Rails.box(tool, foot * Transform3D(Basis(), Vector3(0, high, 0)), Vector3(0.32, 0.06, 0.32), STEEL)

## Querträger zwischen zwei Masten. Im Bahnhof ein Gitterträger, auf der Strecke Seile. Je Gleis hängt daran ein Isolator mit Tragseil
## und ein Halter für den Fahrdraht.
static func _yoke(wires: Dictionary, tool: SurfaceTool, shade: SurfaceTool, one: Array, two: Array, yoke: Array) -> void:
	var a := Vector3(one[0], 0, -one[1])
	var b := Vector3(two[0], 0, -two[1])
	var top := -INF
	for i in range(3, yoke.size(), 3):
		top = maxf(top, yoke[i + 2])
	var spots: Array[Vector3] = []
	for i in range(3, yoke.size(), 3):
		spots.append(Vector3(yoke[i], yoke[i + 2], -yoke[i + 1]))
	var level := top + SYSTEM + 0.75
	if yoke[2] == 0:
		a.y = level
		b.y = level
		var way := a.direction_to(b)
		var side := way.cross(Vector3.UP) * 0.2
		var rails := [side, -side, side + Vector3.UP * 0.42, Vector3.UP * 0.42 - side]
		for r: Vector3 in rails:
			Rails.bar(tool, a + r, b + r, 0.03, STEEL)
		Rails.bar(shade, a + Vector3.UP * 0.21, b + Vector3.UP * 0.21, SHADE, STEEL)
		var steps := maxi(2, roundi(a.distance_to(b) / 0.8))
		for i in steps:
			var p := a.lerp(b, float(i) / steps)
			var q := a.lerp(b, float(i + 1) / steps)
			for k in 2:
				Rails.bar(tool, p + rails[k + (i % 2) * 2], q + rails[k + 2 - (i % 2) * 2], 0.014, STEEL)
			Rails.bar(tool, p + rails[i % 2], q + rails[1 - i % 2], 0.012, STEEL)
	else:
		var high_a: float = one[2] + one[3] - 0.5
		var high_b: float = two[2] + two[3] - 0.5
		var parts := 8
		var hang := func(t: float) -> Vector3:
			var p := a.lerp(b, t)
			p.y = lerpf(high_a, high_b, t) - (minf(high_a, high_b) - level) * 4.0 * t * (1.0 - t)
			return p
		for i in parts:
			Overhead._wire(wires, hang.call(float(i) / parts), hang.call(float(i + 1) / parts), 0.014, WIRE)
		for y: float in [level, top + 0.45]:
			Overhead._wire(wires, Vector3(a.x, y, a.z), Vector3(b.x, y, b.z), 0.01, WIRE)
	var span := Vector2(b.x - a.x, b.z - a.z)
	for spot in spots:
		var ceiling := Vector3(spot.x, level, spot.z)
		if yoke[2] == 1:
			var t := (Vector2(spot.x, spot.z) - Vector2(a.x, a.z)).dot(span) / span.length_squared()
			var parts := 8
			var high_a: float = one[2] + one[3] - 0.5
			var high_b: float = two[2] + two[3] - 0.5
			Overhead._wire(wires, ceiling, Vector3(spot.x, lerpf(high_a, high_b, t) - (minf(high_a, high_b) - level) * 4.0 * t * (1.0 - t), spot.z), 0.01, WIRE)
		var carrier := spot + Vector3.UP * SYSTEM
		Rails.bar(tool, ceiling, carrier + Vector3.UP * 0.5, 0.02, STEEL)
		Rails.bar(tool, carrier + Vector3.UP * 0.5, carrier + Vector3.UP * 0.05, 0.055, INSULATOR)
		var steady := span.normalized() * 0.95
		Rails.bar(tool, spot + Vector3(steady.x, 0.42, steady.y), spot + Vector3.UP * 0.04, 0.014, STEEL)
		Overhead._wire(wires, spot + Vector3(steady.x, 0.42, steady.y), ceiling + Vector3(steady.x, 0, steady.y), 0.012, WIRE)
