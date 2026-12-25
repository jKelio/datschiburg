extends RefCounted
## Prüfungen der Menschen (--test --nur-figuren) und Bögen zum Ansehen (--fotos --figuren)

const TALL := Vector2(1.55, 1.95)  # so groß sind Erwachsene hier, in Metern
const TRIANGLES := 12000
const FLOOR := 0.03  # so weit dürfen die Sohlen im Stand über oder unter dem Boden sein
const DRIFT := 0.07  # so weit darf ein aufgesetzter Fuß wandern, solange er flach steht
const TWINS := 0.04  # Anteil der Leute, die einen Doppelgänger haben dürfen
const PLAYER := {skin = "eebd99", hair = "3a261b", top = "c4312b", accent = "f4f1e6", pants = "2f4468", shoes = "f3f2ee"}  # wie in player.gd
const BASE := {skin = "eebd99", hair = "3a261b", top = "7288a6", accent = "f4f1e6", pants = "4a4a4e"}

func run(test: Node) -> void:
	await _bodies(test)
	_moves(test)
	_steps(test)
	await _player_steps(test)
	_crowd(test)

func _figure(test: Node, look: Dictionary) -> Figure:
	var figure := Figure.new()
	test.main.add_child(figure)
	figure.setup(look)
	return figure

func _meshes(figure: Figure) -> Array:
	return figure._skeleton.find_children("*", "MeshInstance3D", true, false)

## Eine Haltung einstellen und festhalten
func _pose(figure: Figure, anim: String, time: float) -> void:
	figure.play(anim, 1.0, 0.0)
	figure.animation.seek(time, true)
	figure.animation.pause()

## Größe, Sohlen, Knochen, Teile, Dreiecke und Materialien jedes Körpers
func _bodies(test: Node) -> void:
	var people := Figure.people()
	var bones: Skeleton3D = Figure.MOVES.instantiate().get_node("Armature/Skeleton3D")
	var sizes: Array[String] = []
	var wrong := {size = [], floor = [], bones = [], parts = [], load = []}
	var heaviest := 0
	var worst := 0.0
	for id: String in people:
		var who: Dictionary = people[id]
		var figure := _figure(test, BASE.merged({body = id}))
		_pose(figure, "Idle", 0.0)
		await test.get_tree().process_frame
		var low := INF
		var high := -INF
		for mesh: MeshInstance3D in _meshes(figure):
			var box := mesh.bake_mesh_from_current_skeleton_pose().get_aabb()
			low = minf(low, box.position.y)
			high = maxf(high, box.end.y)
		sizes.append("%s %.2f" % [id, who.groesse])
		if who.groesse < TALL.x or who.groesse > TALL.y or high - low < who.groesse - 0.03 or high - low > who.groesse + 0.12 or who.jahre < 25:  # Haare, Sohlen und der etwas größere Kopf kommen dazu
			wrong.size.append("%s %.2f statt %.2f m" % [id, high - low, who.groesse])
		if absf(low) > FLOOR:
			wrong.floor.append("%s %.3f m" % [id, low])
		worst = maxf(worst, absf(low))
		for b in bones.get_bone_count():
			if figure._skeleton.find_bone(bones.get_bone_name(b)) < 0:
				wrong.bones.append("%s: %s" % [id, bones.get_bone_name(b)])
		figure.free()
		# Dreiecke je Teil, dann die schwerste erlaubte Zusammenstellung
		var count := {}
		var body: Node = load("res://assets/figur/%s.glb" % id).instantiate()
		for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			count[String(mesh.name)] = mesh.mesh.surface_get_array_index_len(0) / 3
			if mesh.mesh.get_surface_count() != 1:
				wrong.load.append("%s/%s hat %d Materialien" % [id, mesh.name, mesh.mesh.get_surface_count()])
		body.free()
		for top: String in who.oben:
			for bottom: String in who.oben[top].unten:
				for head: String in who.oben[top].koepfe:
					var parts := ["oben_" + top, "unten_" + bottom, "kopf_" + head]
					var missing := parts.filter(func(p): return not count.has(p))
					if missing:
						wrong.parts.append("%s: %s" % [id, ", ".join(missing)])
						continue
					var sum: int = parts.reduce(func(n, p): return n + count[p], 0)
					heaviest = maxi(heaviest, sum)
					if sum > TRIANGLES:
						wrong.load.append("%s: %d Dreiecke" % [id, sum])
	bones.owner = null
	bones.get_parent().get_parent().free()
	test.check("Körper sind erwachsen und so groß wie angegeben", people.size() == 11 and wrong.size.is_empty(), ", ".join(wrong.size if wrong.size else sizes))
	test.check("Sohlen stehen auf dem Boden", wrong.floor.is_empty(), ", ".join(wrong.floor) if wrong.floor else "höchstens %.1f cm daneben" % (worst * 100))
	test.check("Jeder Körper hat alle Knochen", wrong.bones.is_empty(), ", ".join(wrong.bones.slice(0, 5)))
	test.check("Jede Zusammenstellung hat Kopf, Oberteil und Hose oder Rock", wrong.parts.is_empty(), ", ".join(wrong.parts.slice(0, 5)))
	test.check("Figuren bleiben unter %d Dreiecken und drei Materialien" % TRIANGLES, wrong.load.is_empty(), ", ".join(wrong.load.slice(0, 5)) if wrong.load else "höchstens %d" % heaviest)

## Alle Animationen da, und jede Spur findet ihren Knochen
func _moves(test: Node) -> void:
	var figure := _figure(test, BASE)
	var wrong: Array[String] = []
	for id: String in Figure.UPRIGHT:
		if not figure.animation.has_animation(id):
			wrong.append(id)
			continue
		var clip := figure.animation.get_animation(id)
		if clip.get_track_count() < 20:
			wrong.append("%s hat nur %d Spuren" % [id, clip.get_track_count()])
		for i in clip.get_track_count():
			if figure._skeleton.find_bone(clip.track_get_path(i).get_concatenated_subnames()) < 0:
				wrong.append("%s: %s" % [id, clip.track_get_path(i)])
	figure.free()
	test.check("Animationen vollständig", wrong.is_empty(), ", ".join(wrong.slice(0, 5)))

## Stelle unter dem Ballen (ahead weiter vorn die Zehen) im Raum der Figur
func _sole(figure: Figure, side: String, ahead := 0.0) -> Vector3:
	var s := figure._skeleton
	var b := s.find_bone("ball" + side)
	var rest := s.get_bone_global_rest(b)
	return s.global_transform * s.get_bone_global_pose(b) * (rest.affine_inverse() * Vector3(rest.origin.x, 0, rest.origin.z + ahead))

## Bei dem Tempo aus Figure.PACE muss der Fuß stehen bleiben, solange er flach auf dem Boden ist
func _steps(test: Node) -> void:
	const PARTS := 80
	var worst := {}
	for id: String in Figure.people():
		var figure := _figure(test, BASE.merged({body = id}))
		for gait: String in Figure.PACE:
			figure.play(gait, 1.0, 0.0)
			var length := figure.animation.get_animation(gait).length
			var step: float = Figure.PACE[gait] * length / figure.animation.speed_scale / PARTS  # Weg der Figur zwischen zwei Haltungen
			var heights := []
			var places := []
			for k in PARTS + 1:
				figure.animation.seek(length * k / PARTS, true)
				for side: String in ["_l", "_r"]:
					var ball := _sole(figure, side) - figure.global_position
					heights.append(ball.y if absf(_sole(figure, side, 0.06).y - figure.global_position.y - ball.y) < 0.012 else INF)
					places.append(ball.z - step * k)
			var low: float = heights.min()
			for foot in 2:
				var start := INF
				for k in PARTS + 1:
					var i := k * 2 + foot
					if heights[i] > low + 0.03:
						start = INF
						continue
					if start == INF:
						start = places[i]
					if absf(places[i] - start) > worst.get(gait, [0.0])[0]:
						worst[gait] = [absf(places[i] - start), id]
		figure.free()
	var list: Array[String] = []
	for gait: String in worst:
		list.append("%s %.1f cm (%s)" % [gait, worst[gait][0] * 100, worst[gait][1]])
	test.check("Aufgesetzter Fuß rutscht nicht", worst.size() == Figure.PACE.size() and worst.values().all(func(w): return w[0] < DRIFT), ", ".join(list))

## Dasselbe im Spiel: Die Spielfigur läuft und rennt über den Platz
func _player_steps(test: Node) -> void:
	var player: Player = test.main.player
	var before := player.global_transform
	player.position = Terrain.on(-36, 40, 0.1)
	await test.ticks(3)
	var hidden: Array = test._hide_people(player.position, 60.0)
	test.main.camera_rig.yaw = 0.0
	var drift := {}
	Input.action_press("vor")
	for run: String in ["Laufen", "Rennen"]:
		if run == "Rennen":
			Input.action_press("rennen")
		await test.ticks(30)
		var start := [Vector3.INF, Vector3.INF]
		drift[run] = 0.0
		for i in 90:
			await test.get_tree().physics_frame
			for foot in 2:
				var side: String = ["_l", "_r"][foot]
				var ball := _sole(player.figure, side)
				var above := ball.y - player.global_position.y
				if above > 0.02 or absf(_sole(player.figure, side, 0.06).y - ball.y) > 0.012:
					start[foot] = Vector3.INF
				elif start[foot] == Vector3.INF:
					start[foot] = ball
				else:
					drift[run] = maxf(drift[run], Crowd.flat(ball).distance_to(Crowd.flat(start[foot])))
	Input.action_release("vor")
	Input.action_release("rennen")
	await test.ticks(20)
	test._show_people(hidden)
	player.global_transform = before
	await test.ticks(5)
	# Haltung und Ort der Figur rücken nicht im selben Takt vor, das macht schon ein paar Zentimeter aus
	test.check("Auch die Spielfigur rutscht nicht", drift.values().all(func(d): return d > 0.0 and d < 0.1), "Laufen %.0f cm, Rennen %.0f cm" % [drift.Laufen * 100, drift.Rennen * 100])

## Sehen die Leute in der Stadt verschieden aus?
func _crowd(test: Node) -> void:
	var seen := {}
	var bodies := {}
	var bare := 0
	for p: Passerby in Crowd.people:
		var meshes := _meshes(p.figure)
		var names := meshes.map(func(m): return String(m.name))
		if meshes.size() != 3 or not ["kopf_", "oben_", "unten_"].all(func(k): return names.any(func(n): return n.begins_with(k))):
			bare += 1
		var mat: ShaderMaterial = meshes[0].material_override
		var body := roundi(mat.get_shader_parameter("jahre"))
		bodies[body] = bodies.get(body, 0) + 1
		var key := "%d %s %s %s %s" % [body, names, mat.get_shader_parameter("oberteil"), mat.get_shader_parameter("hose"), mat.get_shader_parameter("haar")]
		seen[key] = seen.get(key, 0) + 1
	var twins: int = seen.values().reduce(func(n, k): return n + (k if k > 1 else 0), 0)
	var total := Crowd.people.size()
	test.check("Alle Leute sind angezogen", bare == 0 and total > 200, "%d Leute" % total)
	test.check("Die Leute sehen verschieden aus", bodies.size() == 10 and bodies.values().min() > total / 40 and twins <= total * TWINS, "%d von %d haben einen Doppelgänger, jeder Körper kommt %d- bis %d-mal vor" % [twins, total, bodies.values().min(), bodies.values().max()])

# ---------------------------------------------------------------- Bögen

func sheets(test: Node, camera: Camera3D) -> void:
	test.main.crowd.hide()
	test.main.player.hide()
	await test.ticks(60)
	var place := Terrain.on(-37, 11)
	var all: Array[Dictionary] = []
	for id: String in Figure.people():
		all.append({} if id == "spieler" else _someone(id, 4))
	var fields := []
	for turn: float in [-0.35, PI - 0.35]:
		for look in all:
			fields.append([look, "Idle", 0.0, turn, Vector3(0, 0.94, 0), 2.1])
	await _sheet(test, camera, place, "figuren", fields, all.size(), Vector2i(200, 400))
	fields = []
	for round in 3:
		for id: String in Figure.people():
			if id != "spieler":
				fields.append([_someone(id, 20 + round), "Walk", 0.2 + 0.35 * round, [-0.5, 0.4, PI + 0.5][round], Vector3(0, 0.94, 0), 2.1])
	await _sheet(test, camera, place, "leute", fields, 10, Vector2i(200, 400))
	fields = []
	for look in all:
		fields.append([look, "Idle", 0.0, -0.45, Vector3(0, Figure.people()[look.get("body", "spieler")].groesse - 0.10, 0), 0.42])
	fields.append([{}, "Idle", 0.0, PI / 2, Vector3(0, 1.73, 0), 0.42])
	await _sheet(test, camera, place, "gesichter", fields, 6, Vector2i(400, 400))
	fields = []
	for move: Array in [["Idle", 0.0], ["Walk", 0.05], ["Walk", 0.4], ["Jog_Fwd", 0.1], ["Jog_Fwd", 0.35], ["Sprint", 0.05], ["Sprint", 0.25], ["Jump", 0.4], ["Driving", 0.0]]:
		for turn: float in [-0.5, PI / 2, PI]:
			fields.append([{}, move[0], move[1], turn, Vector3(0, 0.95, 0), 2.3])
	var by_view := []
	for view in 3:
		for i in fields.size() / 3:
			by_view.append(fields[i * 3 + view])
	await _sheet(test, camera, place, "spielfigur", by_view, 9, Vector2i(220, 400))
	await _at_the_wheel(test, camera, place)

## Die Spielfigur im offenen Auto: von vorn, von der Seite, von hinten
func _at_the_wheel(test: Node, camera: Camera3D, place: Vector3) -> void:
	var car: Car = test.main.cars.filter(func(c: Car): return c.spec.has("seat"))[0]
	car.freeze = true
	var figure := _figure(test, PLAYER)
	figure.reparent(car, false)
	figure.position = car.spec.seat
	_pose(figure, "Driving", 0.0)
	car.global_transform = Transform3D(Basis(), place)
	var sheet := Image.create(1800, 450, false, Image.FORMAT_RGB8)
	for view in 3:
		var from: Vector3 = [Vector3(-1.9, 1.9, -2.2), Vector3(-2.7, 1.5, -0.1), Vector3(1.1, 2.0, 2.2)][view]
		camera.look_at_from_position(car.to_global(from), car.to_global(car.spec.seat + Vector3(0.05, 0.98, -0.1)))
		for k in 3:
			await test.get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = test.get_viewport().get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image = image.get_region(Rect2i((image.get_width() - image.get_height() * 4 / 3) / 2, 0, image.get_height() * 4 / 3, image.get_height()))
		image.resize(600, 450, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(image, Rect2i(0, 0, 600, 450), Vector2i(view * 600, 0))
	sheet.save_png("%s/cabrio.png" % test.folder)

func _someone(id: String, start: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = start * 7919 + hash(id)
	while true:
		var look := Figure.random_look(rng)
		if look.body == id:
			return look
	return {}

## Je Feld eine Figur: [Aussehen, Animation, Zeit, Drehung, Blickpunkt über dem Standort, Bildhöhe in Metern]
func _sheet(test: Node, camera: Camera3D, place: Vector3, id: String, fields: Array, columns: int, size: Vector2i) -> void:
	var sheet := Image.create(columns * size.x, ceili(fields.size() / float(columns)) * size.y, false, Image.FORMAT_RGB8)
	camera.fov = 26.0
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	var toward := (Terrain.on(-44.5, 12.5) - place).normalized() * Vector3(1, 0, 1)
	for i in fields.size():
		var f: Array = fields[i]
		var figure := _figure(test, f[0] if f[0] else PLAYER)
		figure.position = place
		figure.rotation.y = atan2(-toward.x, -toward.z) + f[3]
		_pose(figure, f[1], f[2])
		var at: Vector3 = place + f[4]
		var far: float = f[5] / 2.0 / tan(deg_to_rad(camera.fov) / 2.0)
		camera.look_at_from_position(at + toward * far, at)
		for k in 3:
			await test.get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = test.get_viewport().get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		var wide := mini(image.get_width(), roundi(image.get_height() * size.x / float(size.y)))
		image = image.get_region(Rect2i((image.get_width() - wide) / 2, 0, wide, image.get_height()))
		image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(i % columns * size.x, i / columns * size.y))
		figure.free()
	sheet.save_png("%s/%s.png" % [test.folder, id])
