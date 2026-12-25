class_name TreeMesh
## Laubbaum aus Stamm, Ästen und vielen kleinen Laubflächen. Die Blätter zeichnet laub.gdshader.

const TRUNK := Color("6b5a4a")
const LEAVES := [Color("7d9a4e"), Color("6b8f4a"), Color("8a9c52")]
const CARDS := 48     # Laubflächen je Büschel
const FAR_CARDS := 9  # aus der Ferne reichen wenige große

static func build(kind: int, bark: Material, foliage: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + kind
	var middle := Vector3(0, 4.9 + 0.3 * kind, 0)
	var tufts: Array[Vector4] = [Vector4(middle.x, middle.y + 0.5, middle.z, 1.55)]  # Büschel: Mitte und Radius
	for i in 7:
		var angle := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
		var out := rng.randf_range(1.15, 1.6)
		tufts.append(Vector4(cos(angle) * out, middle.y + rng.randf_range(-1.0, 0.9), sin(angle) * out, rng.randf_range(0.95, 1.3)))
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_limb(wood, Vector3.ZERO, Vector3(0.05, 2.5, 0.02), 0.21, 0.14)
	_limb(wood, Vector3(0.05, 2.5, 0.02), middle + Vector3.UP * 0.8, 0.14, 0.05)
	for i in range(1, tufts.size()):
		var t := tufts[i]
		_limb(wood, Vector3(0.05, 2.3 + 0.16 * i, 0.02), Vector3(t.x, t.y, t.z), 0.075, 0.025)
	var leaves := []
	leaves.resize(Mesh.ARRAY_MAX)
	for pair in [[Mesh.ARRAY_VERTEX, PackedVector3Array()], [Mesh.ARRAY_NORMAL, PackedVector3Array()], [Mesh.ARRAY_COLOR, PackedColorArray()], [Mesh.ARRAY_TEX_UV, PackedVector2Array()], [Mesh.ARRAY_TEX_UV2, PackedVector2Array()]]:
		leaves[pair[0]] = pair[1]
	var indices: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]  # nah, fern
	for t in tufts:
		var centre := Vector3(t.x, t.y, t.z)
		for i in CARDS + FAR_CARDS:
			var far := i >= CARDS
			var height := rng.randf_range(-0.75, 1.0)
			var angle := rng.randf() * TAU
			var dir := Vector3(cos(angle) * sqrt(1.0 - height * height), height, sin(angle) * sqrt(1.0 - height * height))
			var at := centre + dir * t.w * (0.55 if far else rng.randf_range(0.7, 1.0)) * Vector3(1.0, 0.85, 1.0)
			var facing := (dir + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.9), rng.randf_range(-1, 1)) * 0.55).normalized()
			var right := facing.cross(Vector3.UP if absf(facing.y) < 0.9 else Vector3.RIGHT).normalized().rotated(facing, rng.randf() * TAU)
			var up := right.cross(facing)
			var size := rng.randf_range(0.42, 0.62) * (2.1 if far else 1.0)
			var normal := (dir * 0.55 + (at - middle).normalized() * 0.6 + Vector3.UP * 0.25).normalized()
			# Innen und unten kommt weniger Licht an
			var depth := clampf((at - middle).length() / 2.4 * 0.7 + (at.y - middle.y) * 0.12 + 0.36, 0.55, 1.05)
			var tone := (LEAVES[kind] as Color) * depth * rng.randf_range(0.88, 1.08)
			var luck := Vector2(rng.randf() * 100.0, at.y)
			var first: int = leaves[Mesh.ARRAY_VERTEX].size()
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				leaves[Mesh.ARRAY_VERTEX].append(at + (right * corner.x + up * corner.y) * size)
				leaves[Mesh.ARRAY_NORMAL].append(normal)
				leaves[Mesh.ARRAY_COLOR].append(Color(tone.r, tone.g, tone.b))
				leaves[Mesh.ARRAY_TEX_UV].append(corner)
				leaves[Mesh.ARRAY_TEX_UV2].append(luck)
			for k in [0, 1, 2, 0, 2, 3]:
				indices[int(far)].append(first + k)
	leaves[Mesh.ARRAY_INDEX] = indices[0]
	var mesh := ArrayMesh.new()
	wood.index()
	wood.commit(mesh)
	mesh.surface_set_material(0, bark)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves, [], {0.10: indices[1]})
	mesh.surface_set_material(1, foliage)
	return mesh

## Sechseckiges Aststück von a nach b, das sich verjüngt
static func _limb(tool: SurfaceTool, a: Vector3, b: Vector3, thick: float, thin: float) -> void:
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.UP).normalized()
	var other := dir.cross(side)
	for i in 6:
		var p := side * cos(TAU * i / 6.0) + other * sin(TAU * i / 6.0)
		var q := side * cos(TAU * (i + 1) / 6.0) + other * sin(TAU * (i + 1) / 6.0)
		for pair in [[a, p, thick], [b, q, thin], [b, p, thin], [a, p, thick], [a, q, thick], [b, q, thin]]:
			tool.set_color(TRUNK)
			tool.set_normal(pair[1])
			tool.add_vertex(pair[0] + pair[1] * pair[2])
