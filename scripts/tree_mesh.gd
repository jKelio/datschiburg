class_name TreeMesh
## Bäume aus assets/baeume, gebaut von werkzeuge/baeume.py. Holz und Laub gibt es dort in mehreren Stufen. Hier kommen sie in ein Netz,
## damit Godot je nach Größe im Bild die passende zeichnet.

const KINDS := ["linde", "ahorn", "platane", "hainbuche"]
const LAYERS := ["linde", "ahorn", "platane", "hainbuche", "hecke", "rasen"]  # Schichten in laub.webp
const VARIANTS := 3
const WOOD := [0.07, 0.20]          # ab welcher Größe eines Bildpunkts (m) die nächste Stufe reicht
const LEAVES := [0.07, 0.18, 0.42]  # 0.07 sind bei 1600 Bildpunkten Breite etwa 40 m

static func build(kind: String, variant: int, bark: Material, foliage: Material) -> ArrayMesh:
	var scene: Node = (load("res://assets/baeume/%s%d.glb" % [kind, variant]) as PackedScene).instantiate()
	var mesh := ArrayMesh.new()
	_merge(mesh, scene, "holz", WOOD, bark)
	_merge(mesh, scene, "laub", LEAVES, foliage)
	scene.free()
	return mesh

## Ein Zweig auf einer Karte, für Hecken und Beete: root = Ansatz, grow = Wuchsrichtung, normal = weg vom Inneren der Pflanze,
## wild = wie sehr sich die Karte daraus verdreht
static func sprig(tool: SurfaceTool, root: Vector3, grow: Vector3, normal: Vector3, size: float, light: float, rng: RandomNumberGenerator, wild := 0.6) -> void:
	var facing := normal + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.8), rng.randf_range(-1, 1)) * wild
	facing = (facing - grow * facing.dot(grow)).normalized()
	var right := grow.cross(facing)
	var tone := 0.8 * rng.randf_range(0.88, 1.10)
	var corner := Vector2(rng.randi() % 2, rng.randi() % 2) * 0.5
	var luck := rng.randf()
	for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		tool.set_normal((normal + Vector3.UP * 0.35 + right * (k.x - 0.5) * 0.5).normalized())
		tool.set_color(Color(tone, tone, tone, light * lerpf(0.55, 1.0, k.y)))
		tool.set_uv(corner + Vector2(k.x, 1.0 - k.y) * 0.5)
		tool.set_uv2(Vector2(luck, k.y * 0.4))
		tool.add_vertex(root + right * (k.x - 0.5) * size + grow * k.y * size)

static func _merge(mesh: ArrayMesh, scene: Node, part: String, sizes: Array, material: Material) -> void:
	var all: Array = (scene.get_node(part + "_0") as MeshInstance3D).mesh.surface_get_arrays(0)
	all[Mesh.ARRAY_TANGENT] = null  # legt der Import an, die Shader rechnen selbst
	var coarser := {}
	for level in sizes.size():
		var more: Array = (scene.get_node("%s_%d" % [part, level + 1]) as MeshInstance3D).mesh.surface_get_arrays(0)
		var first: int = all[Mesh.ARRAY_VERTEX].size()
		for list in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if all[list] != null:
				all[list].append_array(more[list])
		var indices: PackedInt32Array = more[Mesh.ARRAY_INDEX]
		for i in indices.size():
			indices[i] += first
		coarser[sizes[level]] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all, [], coarser)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
