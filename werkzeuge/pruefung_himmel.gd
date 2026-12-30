extends RefCounted
## Prüfungen von Tageszeiten, Himmel und Lampen: --test --nur-himmel

const BLOCK := 32
const NIGHT := 23.5

var _test: Node
var _day: Daylight

func run(test: Node) -> void:
	_test = test
	_day = test.main.daylight
	_sun()
	await _horizon()
	await _key()
	await _lamps()
	await _windows()
	await _beams()
	await _set_time(16.0)

func _set_time(at: float) -> void:
	_day.hour = at
	_day.goal = at
	_day.show_time(at)
	for i in 30:  # so lange braucht das Umgebungslicht
		await _test.get_tree().process_frame

## Stimmen Aufgang, Untergang und Höchststand für Augsburg Ende Juli? Vergleichswerte: 5:43, 21:00 und 62 Grad um 13:23 Uhr
func _sun() -> void:
	var up := 0.0
	var down := 0.0
	var top := Vector2.ZERO
	for i in 24 * 60:
		var at := i / 60.0
		var high := rad_to_deg(asin(Daylight.to_sun(at).y))
		var next := rad_to_deg(asin(Daylight.to_sun(at + 1.0 / 60.0).y))
		if high <= -0.83 and next > -0.83:  # die Luft hebt den Rand der Sonne scheinbar an
			up = at
		if high > -0.83 and next <= -0.83:
			down = at
		if high > top.y:
			top = Vector2(at, high)
	var west := Daylight.to_sun(18.0)
	_test.check("Sonne geht auf und unter wie in Augsburg", absf(up - 5.71) < 0.12 and absf(down - 21.0) < 0.12 and absf(top.x - 13.39) < 0.05 and absf(top.y - 61.8) < 0.5 and west.x < -0.5,
		"Aufgang %s, Untergang %s, um %s steht sie %.1f Grad hoch" % [_clock(up), _clock(down), _clock(top.x), top.y])

func _clock(at: float) -> String:
	return "%d:%02d" % [int(at), int(fposmod(at, 1.0) * 60.0)]

## Der Rand der Karte verschwindet im Dunst. Der muss zu jeder Zeit die Farbe haben, die der Himmel dort am Horizont hat.
func _horizon() -> void:
	var camera := Camera3D.new()
	camera.far = 6000.0
	_test.main.add_child(camera)
	camera.make_current()
	_test.main.hud.visible = false
	_test.main.city.visible = false
	var worst := 0.0
	var info := PackedStringArray()
	var wall := MeshInstance3D.new()  # weiter weg als der Dunst reicht, also ganz darin versunken
	wall.mesh = QuadMesh.new()
	wall.mesh.size = Vector2(9000, 1000)
	wall.material_override = StandardMaterial3D.new()
	camera.add_child(wall)
	wall.position = Vector3(0, -500, -3000)
	for time: Array in Daylight.TIMES:
		await _set_time(time[1])
		var most := 0.0
		for turn: float in [0.0, 45.0, 90.0, 180.0, 270.0]:
			camera.global_position = Vector3(0, 60, 0)
			camera.rotation_degrees = Vector3(0, turn, 0)
			await _test.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image: Image = _test.get_viewport().get_texture().get_image()
			var over := image.get_pixel(image.get_width() / 2, image.get_height() / 2 - 2)
			var under := image.get_pixel(image.get_width() / 2, image.get_height() / 2 + 1)
			most = maxf(most, maxf(absf(over.r - under.r), maxf(absf(over.g - under.g), absf(over.b - under.b))))
		worst = maxf(worst, most)
		info.append("%s %.3f" % [time[0], most])
	camera.queue_free()
	_test.main.city.visible = true
	_test.main.hud.visible = true
	_test.main.camera_rig.camera.make_current()
	_test.check("Dunst und Himmel haben am Horizont dieselbe Farbe", worst < 0.035, "Unterschied " + ", ".join(info))

## [T] stellt die Uhr weiter, und nach fünfmal Drücken ist wieder Nachmittag
func _key() -> void:
	await _set_time(16.0)
	var seen := PackedStringArray()
	var longest := 0.0
	for i in Daylight.TIMES.size():
		Input.action_press("tageszeit")
		var event := InputEventAction.new()
		event.action = "tageszeit"
		event.pressed = true
		_test.main._unhandled_input(event)
		Input.action_release("tageszeit")
		var before := Time.get_ticks_usec()
		var tries := 0
		while _day.hour != _day.goal and tries < 3000:
			tries += 1
			await _test.get_tree().process_frame
			var now := Time.get_ticks_usec()
			longest = maxf(longest, (now - before) / 1000.0)
			before = now
		seen.append("%.1f" % _day.hour)
	var want := PackedStringArray()
	for i in Daylight.TIMES.size():
		want.append("%.1f" % Daylight.TIMES[(i + 1) % Daylight.TIMES.size()][1])
	_test.check("[T] geht alle Tageszeiten durch", seen == want, "%s Uhr, längstes Bild dabei %.0f ms" % [", ".join(seen), longest])

## Tagsüber sind alle Lampen aus, nachts stehen Spielfigur und Straße nirgends weit weg von einer
func _lamps() -> void:
	var lamps: Lamps = _test.main.lamps
	await _set_time(16.0)
	var on := func() -> int: return lamps.bulbs.filter(func(b: Lamps.Bulb): return b.lit).size() + lamps.floods.filter(func(l: Light3D): return l.visible).size()
	var by_day: int = on.call() + lamps._beams.filter(func(l: Light3D): return l.visible).size()
	await _set_time(NIGHT)
	var at_night: int = on.call()
	var places := PackedVector2Array()
	for bulb in lamps.bulbs:
		places.append(Vector2(bulb.at.x, bulb.at.z))
	var dark := 0
	var all := 0
	for lane in Traffic.lanes:
		for p in lane.points:
			if City.AREA.grow(-20.0).has_point(p):
				all += 1
				dark += int(not Array(places).any(func(q: Vector2): return q.distance_squared_to(p) < 1600.0))
	_test.check("Tagsüber sind alle Lampen aus, nachts alle an", by_day == 0 and at_night == lamps.bulbs.size() + lamps.floods.size() and at_night > 900, "%d bei Tag, %d bei Nacht" % [by_day, at_night])
	_test.check("Nachts sind fast alle Fahrspuren beleuchtet", dark < all * 0.12, "%.1f %% der Stellen sind weiter als 40 m von einer Lampe weg" % (100.0 * dark / all))

## Wie bei Tag müssen Fassaden auch nachts von fern so hell sein wie von nah, siehe pruefung_look.gd
func _windows() -> void:
	await _set_time(Daylight.TIMES[2][1])
	var look: RefCounted = load("res://werkzeuge/pruefung_look.gd").new()
	var shader: Shader = _test.main.city.materials.Fassade.shader
	var code := shader.code
	var camera := Camera3D.new()
	camera.fov = 62.0
	_test.main.add_child(camera)
	camera.make_current()
	_test.main.hud.visible = false
	_test.get_tree().paused = true
	var info := PackedStringArray()
	var worst := 0.0
	for id: String in look.STREETS:
		var at: Vector3 = _test.VIEWS[id][0]
		var to: Vector3 = _test.VIEWS[id][1]
		var ground := Vector3.UP * Terrain.height(at.x, -at.z)
		camera.global_transform = Transform3D(Basis(), Vector3(at.x, at.y, -at.z) + ground).looking_at(Vector3(to.x, to.y, -to.z) + ground)
		var light := PackedFloat32Array()
		for far in 2:
			shader.code = code.replace(look.NEAR_LINE, "float fern = %d.0;" % far)
			for i in 10:
				await _test.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var blocks: Image = look._blocks(_test.get_viewport().get_texture().get_image())
			var sum := 0.0
			for y in blocks.get_height():
				for x in blocks.get_width():
					sum += blocks.get_pixel(x, y).get_luminance()
			light.append(sum)
		var more := light[1] / light[0] - 1.0
		worst = maxf(worst, absf(more))
		info.append("%s %+.0f %%" % [id, more * 100.0])
	shader.code = code
	_test.get_tree().paused = false
	_test.main.hud.visible = true
	_test.main.camera_rig.camera.make_current()
	camera.queue_free()
	_test.check("Fassaden sind auch in der Dämmerung fern so hell wie nah", worst < 0.12, ", ".join(info))

## Autos in der Nähe haben nachts Lichtkegel, und jeder gehört zu einem anderen Auto
func _beams() -> void:
	await _set_time(NIGHT)
	var lamps: Lamps = _test.main.lamps
	var player: Player = _test.main.player
	var before := player.global_position
	var at: Vector3 = _test.VIEWS.fuggerstrasse[0]
	player.global_position = Terrain.on(at.x, -at.z, 0.1)
	await _test.ticks(300)
	await _test.shot("scheinwerfer")
	var owners := []
	var off := 0.0
	for i in lamps._beams.size():
		if lamps._beams[i].visible:
			owners.append(lamps._owners[i])
			off = maxf(off, lamps._beams[i].global_position.distance_to((lamps._owners[i] as Node3D).global_position))
	var twice := owners.size()
	for c in owners:
		twice -= int(owners.count(c) == 1)
	var here: Vector3 = _test.get_viewport().get_camera_3d().global_position
	player.global_position = before
	var near: int = Traffic.cars.filter(func(c: Node3D): return c.is_visible_in_tree() and c.global_position.distance_to(here) < 100.0).size()
	_test.check("Autos in der Nähe haben nachts Lichtkegel", twice == 0 and near > 2 and owners.size() >= mini(near, Lamps.BEAMS - 1) and off < 5.0, "%d Lichtkegel, %d Autos im Umkreis von 100 m" % [owners.size(), near])

## Dieselben Orte zu allen Tageszeiten
func sheets(test: Node, camera: Camera3D) -> void:
	_test = test
	_day = test.main.daylight
	for view: String in ["rathausplatz", "maximilianstrasse"]:
		var v: Array = test.VIEWS[view]
		var ground := Vector3.UP * Terrain.height(v[0].x, -v[0].z)
		camera.global_transform = Transform3D(Basis(), Vector3(v[0].x, v[0].y, -v[0].z) + ground).looking_at(Vector3(v[1].x, v[1].y, -v[1].z) + ground)
		for time: Array in Daylight.TIMES:
			await _set_time(time[1])
			await test.shot("himmel_%s_%s" % [view, time[0].to_lower()])
