extends RefCounted
## Prüfungen von Licht, Shadern und Materialien: --test --nur-look

const NEAR_LINE := "float fern = smoothstep(0.30, 0.65, max(punkt.x, punkt.y));"  # steht so in fassade.gdshader
const STREETS := ["maximilianstrasse", "haeuserzeile", "fuggerstrasse", "koenigsplatz"]  # aus VIEWS, dort sind viele Fassaden einige Häuser weit weg
const BLOCK := 32  # Bildpunkte, über die beim Vergleich gemittelt wird

func run(test: Node) -> void:
	_shaders(test)
	_layers(test)
	_numbers(test)
	_bundles(test)
	_fonts(test)
	await _far_houses(test)

## Lassen sich alle Shader übersetzen? Bei einem Fehler zeichnet Godot die Fläche ohne Hinweis im Spiel. Dann kennt es auch keine
## Einstellungen des Shaders, darum bekommt jeder probeweise eine dazu.
func _shaders(test: Node) -> void:
	var broken := PackedStringArray()
	var count := 0
	for file in DirAccess.get_files_at("res://shaders"):
		if file.get_extension() != "gdshader":
			continue
		count += 1
		if not _compiles((load("res://shaders/" + file) as Shader).code):
			broken.append(file)
	test.check("Alle Shader lassen sich übersetzen", broken.is_empty() and count > 15, "%d Shader %s" % [count, ", ".join(broken)])

func _compiles(code: String) -> bool:
	var probe := Shader.new()
	probe.code = code.replace("#include \"", "#include \"res://shaders/") + "\nuniform float pruefung;\n"
	return probe.get_shader_uniform_list().any(func(u: Dictionary): return u.name == "pruefung")

## Die Bilder haben Schichten, die Shader kennen sie nur als Zahl. Stimmt die Zahl der Schichten noch, und sind alle Bilder da?
func _layers(test: Node) -> void:
	var wrong := PackedStringArray()
	var layers := {}
	for setting in ProjectSettings.get_property_list():
		if not setting.name.begins_with("shader_globals/"):
			continue
		var entry: Dictionary = ProjectSettings.get_setting(setting.name)
		if entry.type != "sampler2DArray":
			continue
		var id: String = setting.name.get_file()
		var image := load(entry.value) as TextureLayered
		if image == null or not image.has_mipmaps():
			wrong.append("%s fehlt oder hat keine Bildstufen" % id)
			continue
		layers[id] = image.get_layers()
	var numbers := PackedInt32Array()
	for hit in RegEx.create_from_string("const vec3 \\w+ = vec3\\((\\d+)\\.0, ").search_all(FileAccess.get_file_as_string("res://shaders/material.gdshaderinc")):
		numbers.append(int(hit.get_string(1)))
	if numbers != PackedInt32Array(range(numbers.size())):
		wrong.append("Nummern in material.gdshaderinc haben Lücken")
	for want: Array in [["mat_farbe", numbers.size()], ["mat_relief", numbers.size()], ["laub_farbe", TreeMesh.LAYERS.size()], ["laub_relief", TreeMesh.LAYERS.size()],
			["figur_relief", layers.get("figur_farbe", -1)], ["raum_auslagen", layers.get("raum_laeden", -1)], ["raum_schilder", layers.get("raum_laeden", -1)]]:
		if layers.get(want[0], 0) != want[1]:
			wrong.append("%s hat %d Schichten statt %d" % [want[0], layers.get(want[0], 0), want[1]])
	test.check("Materialbilder passen zu den Shadern", wrong.is_empty() and layers.size() >= 10, ", ".join(wrong) if wrong else "%d Bilder, %d Materialien" % [layers.size(), numbers.size()])

## Was eine Fläche ist, sagt eine Nummer im Alphakanal ihrer Ecken. Kennt der Shader jede davon?
func _numbers(test: Node) -> void:
	var wrong := PackedStringArray()
	var count := 0
	var known := {}
	for shader: String in ["fahrzeug", "moebel"]:
		known[shader] = {255: true}
		for hit in RegEx.create_from_string("[A-Z] = (0x[0-9A-F]+|\\d+)[,;]").search_all(FileAccess.get_file_as_string("res://shaders/%s.gdshader" % shader)):
			known[shader][hit.get_string(1).hex_to_int() if hit.get_string(1).begins_with("0x") else int(hit.get_string(1))] = true
	known.figur = {255: true}
	for i in (load("res://assets/figur/farbe.webp") as TextureLayered).get_layers():
		known.figur[i] = true
	var files := [["moebel", "requisiten/moebel"], ["moebel", "requisiten/requisiten"], ["fahrzeug", "fahrzeuge/tram"]]
	files.append_array(Car.MODELS.keys().filter(func(id: String): return id != "taxi").map(func(id: String): return ["fahrzeug", "fahrzeuge/" + id]))
	files.append_array(Figure.people().keys().map(func(id: String): return ["figur", "figur/" + id]))
	for file: Array in files:
		var scene: Node = (load("res://assets/%s.glb" % file[1]) as PackedScene).instantiate()
		for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			for i in part.mesh.get_surface_count():
				var material := part.mesh.surface_get_material(i)
				if material and material.resource_name == "Glas" or part.name == "Balg":
					continue
				var used := {}
				for c: Color in part.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
					used[roundi(c.a * 255.0)] = true
				for n: int in used:
					count += 1
					if not known[file[0]].has(n):
						wrong.append("%s/%s: %d" % [file[1], part.name, n])
		scene.free()
	test.check("Shader kennen die Stoffe aller Modelle", wrong.is_empty() and count > 300, "%d Flächen, unbekannt: %d %s" % [count, wrong.size(), ", ".join(wrong.slice(0, 5))])

## Ferne Bäume werden in großen Bündeln gezeichnet, nahe in kleinen. In beiden muss jeder Baum genau einmal stecken.
func _bundles(test: Node) -> void:
	var near := 0
	var far := 0
	var lost := 0
	for node: MultiMeshInstance3D in test.main.city.find_children("*", "MultiMeshInstance3D", false, false):
		if node.visibility_range_begin > 0.0:
			far += node.multimesh.instance_count
		elif not node.visibility_parent.is_empty():
			near += node.multimesh.instance_count
			var wide: MultiMeshInstance3D = node.get_node(node.visibility_parent)
			var here := {}
			for i in wide.multimesh.instance_count:
				here[wide.multimesh.get_instance_transform(i).origin] = true
			for i in node.multimesh.instance_count:
				lost += int(wide.multimesh.mesh != node.multimesh.mesh or not here.has(node.multimesh.get_instance_transform(i).origin))
	var all: int = test.main.city.data.baeume.size()
	test.check("Nah und fern stehen dieselben Bäume", near == all and far == all and lost == 0, "%d, nah %d, fern %d, an anderer Stelle %d" % [all, near, far, lost])

func _fonts(test: Node) -> void:
	var files := DirAccess.get_files_at("res://assets/schrift")
	var fonts := Array(files).filter(func(f: String): return f.get_extension() in ["ttf", "otf"])
	var bare := fonts.filter(func(f: String): return "%s-OFL.txt" % f.get_basename().trim_suffix("-Regular") not in files)
	test.check("Jede Schrift hat ihren Lizenztext dabei", bare.is_empty() and fonts.size() >= 3, "%d Schriften %s" % [fonts.size(), ", ".join(bare)])

## Ferne Fenster und Läden zeichnet der Shader nur noch als Mittelwert. Der muss so hell sein wie das Fenster aus der Nähe, sonst sieht
## man beim Näherkommen, wie die Fassade umspringt. Verglichen wird dieselbe Straße, einmal ganz nah und einmal ganz fern gerechnet.
func _far_houses(test: Node) -> void:
	var shader: Shader = test.main.city.materials.Fassade.shader
	var code := shader.code
	var tree := test.get_tree()
	var camera := Camera3D.new()
	camera.fov = 62.0
	test.main.add_child(camera)
	camera.make_current()
	test.main.hud.visible = false
	test.main.daylight.drift_to(0.0)
	for i in 40:  # so lange braucht Godot für das neue Umgebungslicht
		await tree.process_frame
	tree.paused = true
	var off := PackedFloat32Array()  # Unterschied je Bildfeld, nur wo es einen gibt
	var light := PackedFloat32Array()
	var info := PackedStringArray()
	var worst := 0.0
	for id: String in STREETS:
		var at: Vector3 = test.VIEWS[id][0]
		var to: Vector3 = test.VIEWS[id][1]
		var ground := Vector3.UP * Terrain.height(at.x, -at.z)
		camera.global_transform = Transform3D(Basis(), Vector3(at.x, at.y, -at.z) + ground).looking_at(Vector3(to.x, to.y, -to.z) + ground)
		var views: Array[Image] = []
		for far in 2:
			shader.code = code.replace(NEAR_LINE, "float fern = %d.0;" % far)
			for i in 10:
				await tree.process_frame
			await RenderingServer.frame_post_draw
			views.append(_blocks(test.get_viewport().get_texture().get_image()))
		var sum := Vector2.ZERO
		for y in views[0].get_height():
			for x in views[0].get_width():
				var a := views[0].get_pixel(x, y).get_luminance()
				var b := views[1].get_pixel(x, y).get_luminance()
				light.append(a)
				if absf(a - b) > 0.001:
					sum += Vector2(a, b)
					off.append(absf(a - b) / maxf(maxf(a, b), 0.02))
		var more := sum.y / maxf(sum.x, 0.001) - 1.0
		worst = maxf(worst, absf(more))
		info.append("%s %+.0f %%" % [id, 100.0 * more])
	shader.code = code
	tree.paused = false
	test.main.hud.visible = true
	test.main.camera_rig.camera.make_current()
	camera.queue_free()
	off.sort()
	light.sort()
	var at_share := func(list: PackedFloat32Array, share: float) -> float: return list[int(list.size() * share)]
	test.check("Fassaden sind fern so hell wie nah", code.contains(NEAR_LINE) and off.size() > 600 and worst < 0.08 and at_share.call(off, 0.5) < 0.10 and at_share.call(off, 0.9) < 0.25,
		"%s, ein Bildfeld im Mittel %.0f %% anders, neun von zehn unter %.0f %%" % [", ".join(info), 100.0 * at_share.call(off, 0.5), 100.0 * at_share.call(off, 0.9)])
	# Die Grenzen gehören zum Licht in daylight.gd. Mit doppelter Sonne sind es 0,37 und 0,67, mit einem Drittel 0,21 und 0,47.
	test.check("Straßen sind weder zu dunkel noch überstrahlt", at_share.call(light, 0.05) > 0.02 and absf(at_share.call(light, 0.5) - 0.30) < 0.05 and absf(at_share.call(light, 0.95) - 0.57) < 0.07,
		"dunkle Stellen %.3f, Mitte %.2f, helle %.2f" % [at_share.call(light, 0.05), at_share.call(light, 0.5), at_share.call(light, 0.95)])

## Mittlere Helligkeit in Feldern von BLOCK × BLOCK Bildpunkten, linear gerechnet
func _blocks(image: Image) -> Image:
	image.convert(Image.FORMAT_RGB8)
	image.srgb_to_linear()  # kann nur Bilder mit acht Bit
	image.convert(Image.FORMAT_RGBAF)
	image.crop(image.get_width() / BLOCK * BLOCK, image.get_height() / BLOCK * BLOCK)
	for i in int(log(BLOCK) / log(2.0) + 0.5):
		image.shrink_x2()
	return image
