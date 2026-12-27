class_name Lawn
extends MultiMeshInstance3D
## Grashalme rund um die Kamera. Das Feld wandert in ganzen Schritten mit, alles Weitere entscheidet rasen.gdshader je Karte.

const STEP := 0.2    # Abstand der Karten in m
const REACH := 20.0  # so weit reichen sie, dahinter genügt der gemalte Rasen
const CARD := Vector2(0.44, 0.13)

func _init() -> void:
	name = "Rasen"
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for turn in 2:  # zwei Karten über Kreuz
		var side := Vector3.RIGHT.rotated(Vector3.UP, turn * PI / 2.0) * CARD.x
		for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(k.x, 0))
			tool.set_uv2(Vector2(0, k.y))
			tool.add_vertex(side * (k.x - 0.5) + Vector3.UP * CARD.y * k.y)
	tool.index()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = tool.commit()
	var spots: Array[Vector2] = []
	var count := ceili(REACH / STEP)
	for x in range(-count, count + 1):
		for z in range(-count, count + 1):
			if Vector2(x, z).length() <= count:
				spots.append(Vector2(x, z) * STEP)
	multimesh.instance_count = spots.size()
	for i in spots.size():
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(spots[i].x, 0, spots[i].y)))
	custom_aabb = AABB(Vector3(-REACH, -200, -REACH), Vector3(REACH * 2.0, 400, REACH * 2.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/rasen.gdshader")
	for pair in ["karte", "hoehen", "ufer"]:
		material.set_shader_parameter(pair, Terrain.material.get_shader_parameter(pair))
	material.set_shader_parameter("schritt", STEP)
	material.set_shader_parameter("weite", REACH)
	material_override = material

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		position = (camera.global_position / STEP).round() * STEP * Vector3(1, 0, 1)
