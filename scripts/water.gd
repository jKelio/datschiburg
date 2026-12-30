class_name Water
## Wasserstand, Strömung und Tiefe der Bäche und Kanäle an jeder Stelle (Ost, Süd). Die Zahlen stehen an den Ecken des Wasserspiegels
## (gerechnet in quays.gd), und wasser.gdshader liest dieselben: Was im Wasser treibt, treibt mit dem, was man sieht.

const DRY := Vector4(-INF, 0.0, 0.0, 0.0)

static var material: ShaderMaterial
static var _corners := {}  # Punkt des Geländerasters -> Wasserstand, Strömung nach Ost und Süd in m/s, Tiefe in Metern

static func build(city: City) -> void:
	var arrays := Quays.surface.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var flow: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var ground: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	for i in points.size():
		_corners[Vector2i(roundi(points[i].x), roundi(points[i].z))] = Vector4(points[i].y, flow[i].x, flow[i].y, ground[i].x)
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/wasser.gdshader")
	material.set_shader_parameter("wellenbild", load("res://assets/material/wasser.png"))
	material.set_shader_parameter("ufer", Quays.texture())
	var part := MeshInstance3D.new()
	part.mesh = Quays.surface
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(part)

## Wasserstand (-INF an Land), Strömung nach Ost und Süd, Tiefe
static func at(p: Vector2) -> Vector4:
	if Quays.depth(p) <= 0.0:
		return DRY
	var cell := Vector2i(p.floor())
	var a := p - p.floor()
	var sum := Vector4.ZERO
	var weight := 0.0
	for corner: Array in [[Vector2i(0, 0), (1.0 - a.x) * (1.0 - a.y)], [Vector2i(1, 0), a.x * (1.0 - a.y)], [Vector2i(0, 1), (1.0 - a.x) * a.y], [Vector2i(1, 1), a.x * a.y]]:
		var value: Variant = _corners.get(cell + corner[0])
		if value != null:
			sum += (value as Vector4) * (corner[1] as float)
			weight += corner[1]
	return sum / weight if weight > 0.0 else DRY

static func flow(p: Vector2) -> Vector2:
	var here := at(p)
	return Vector2(here.y, here.z)

## Wer schwimmt, zieht Wellen hinter sich her: Stelle, Geschwindigkeit (Ost, Süd) und wie stark man ihn sieht (0 bis 1)
static func disturb(p: Vector2, velocity: Vector2, much: float) -> void:
	material.set_shader_parameter("schwimmer", Vector4(p.x, p.y, velocity.x, velocity.y))
	material.set_shader_parameter("aufgewuehlt", much)
