extends RefCounted
## Prüfungen der Spiegelungen mit Raytracing: --test --nur-strahlen, Bilder davon: --fotos --strahlen

const VIEWS := ["maximilianstrasse", "fuggerstrasse", "hauptbahnhof", "platz_west"]
const SHOP := [Vector3(273.5, 1.6, -405.5), Vector3(279.0, 1.4, -406.5), Vector2(275.6, -406.6)]  # Kamera und Ziel (Ost, Höhe, Nord), Spielfigur (Ost, Nord)
const DEEP := 0.17  # so tief sitzt das Glas in der Wand, LAIBUNG in fassade.gdshader

var _test: Node
var _rays: Reflections
var _day: Daylight
var _camera: Camera3D

func run(test: Node) -> void:
	_test = test
	_rays = test.main.reflections
	_day = test.main.daylight
	if not _rays.active:
		_test.check("Ohne Raytracing spiegelt Godot wie bisher", _day.env.ssr_enabled and _day.world.compositor == null, "kann die Grafikkarte es? %s" % Reflections.possible())
		return
	_camera = Camera3D.new()
	_camera.fov = 62.0
	_camera.near = 0.08
	_camera.far = 5000.0
	_test.main.add_child(_camera)
	_camera.make_current()
	_test.main.hud.visible = false
	await _key()
	await _same_city()
	await _player_in_glass()
	_test.main.hud.visible = true
	_test.main.camera_rig.camera.make_current()
	_camera.queue_free()

func _frames(n: int) -> void:
	for i in n:
		await _test.get_tree().process_frame

func _look(from: Vector3, to: Vector3) -> void:
	_camera.look_at_from_position(Terrain.on(from.x, -from.z, from.y), Terrain.on(to.x, -to.z, to.y))

func _set_time(at: float) -> void:
	_day.hour = at
	_day.goal = at
	_day.show_time(at)

## Das Bild, das der Shader zuletzt gerechnet hat
func _picture() -> Image:
	await RenderingServer.frame_post_draw
	return Image.create_from_data(_rays._size.x, _rays._size.y, false, Image.FORMAT_RGBAH, _rays.rd.texture_get_data(_rays._picture.texture_rd_rid, 0))

## [V] schaltet um. Beides zugleich darf nie an sein, sonst sähe man Spiegelbilder doppelt.
func _key() -> void:
	var seen := PackedStringArray()
	for i in 2:
		var event := InputEventAction.new()
		event.action = "strahlen"
		event.pressed = true
		_test.main._unhandled_input(event)
		await _frames(3)
		seen.append("Strahlen %s, Bildraum %s" % ["an" if _rays.shown else "aus", "an" if _day.env.ssr_enabled else "aus"])
	_test.check("[V] schaltet die Strahlen aus und an", seen == PackedStringArray(["Strahlen aus, Bildraum an", "Strahlen an, Bildraum aus"]), "; ".join(seen))

## Zeichnet dieselben Blicke mit Godot und mit Strahlen und vergleicht Abstand und Helligkeit Punkt für Punkt
func _same_city() -> void:
	_rays.check = 2
	_rays._effect.effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	_rays._effect.access_resolved_color = true
	for hour: float in [23.5, 16.0]:
		_set_time(hour)
		var info := PackedStringArray()
		var least := 1.0
		var most := 0.0
		for id: String in VIEWS:
			var v: Array = _test.VIEWS[id]
			var ground := Vector3.UP * Terrain.height(v[0].x, -v[0].z)
			_camera.look_at_from_position(Vector3(v[0].x, v[0].y, -v[0].z) + ground, Vector3(v[1].x, v[1].y, -v[1].z) + ground)
			await _frames(45)
			var picture: Image = await _picture()
			var light := PackedFloat32Array()
			var wrong := 0
			for y in range(4, picture.get_height(), 8):
				for x in range(4, picture.get_width(), 8):
					var c := picture.get_pixel(x, y)
					if c.a >= 0.0:
						light.append(c.g)
					elif c.g < 4000.0:  # dahinter ist nur noch Himmel
						wrong += 1
			light.sort()
			var fits := float(light.size()) / maxi(light.size() + wrong, 1)
			var middle := light[light.size() / 2] if light else 9.0
			least = minf(least, fits)
			most = maxf(most, absf(middle))
			info.append("%s %.0f %%, Faktor %.2f" % [id, fits * 100.0, pow(2.0, middle)])
		_test.check("Strahlen sehen dieselbe Stadt wie Godot, %s" % ("nachts" if hour > 20.0 else "am Tag"), least > 0.72 and most < 0.25, "; ".join(info))
	_rays.check = 0
	_rays._effect.effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_OPAQUE
	_rays._effect.access_resolved_color = false

func _to_shop() -> void:
	var player: Player = _test.main.player
	_look(SHOP[0], SHOP[1])
	player.set_physics_process(false)
	player.global_position = Terrain.on(SHOP[2].x, -SHOP[2].y, 0.05)
	player.rotation.y = deg_to_rad(-80.0)

## Vor dem Schaufenster steht der rote Pullover der Spielfigur genau dort im Glas, wo er nach den Regeln der Spiegelung hingehört
func _player_in_glass() -> void:
	var player: Player = _test.main.player
	var before := player.global_transform
	_to_shop()
	await _frames(60)
	var from := _camera.global_position
	var hit: Dictionary = _camera.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - _camera.global_basis.z * 20.0, 1))
	if hit.is_empty():
		_test.check("Die Spielfigur spiegelt sich im Schaufenster", false, "keine Wand vor der Kamera")
		return
	var chest := player.global_position + Vector3.UP * 1.25
	var glass: Vector3 = hit.position - hit.normal * DEEP
	var double: Vector3 = chest - hit.normal * 2.0 * (chest - glass).dot(hit.normal)
	var at := Vector2i(_camera.unproject_position(double) / _camera.get_viewport().get_visible_rect().size * Vector2(_rays._size))
	var tones: Array[Color] = []
	for shown: bool in [true, false]:
		player.figure.visible = shown
		await _frames(30)
		tones.append((await _picture()).get_pixelv(at))
	player.figure.visible = true
	player.set_physics_process(true)
	player.global_transform = before
	var there := tones[0].a > 0.9 and tones[0].r > tones[0].g * 2.0
	var gone := tones[1].r < tones[1].g * 1.6
	_test.check("Die Spielfigur spiegelt sich im Schaufenster", there and gone, "Farbe im Glas %.2f %.2f %.2f, ohne sie %.2f %.2f %.2f, %d Leute und %d Fahrzeugteile in den Strahlen" % [tones[0].r, tones[0].g, tones[0].b, tones[1].r, tones[1].g, tones[1].b, _rays.counts.leute, _rays.counts.bewegt - _rays.counts.leute])

## Dieselben Stellen mit und ohne Strahlen
func sheets(test: Node, camera: Camera3D) -> void:
	_test = test
	_rays = test.main.reflections
	_day = test.main.daylight
	_camera = camera
	for on: bool in [true, false]:
		_rays.turn(on)
		var word := "mit" if on else "ohne"
		_to_shop()
		await _frames(60)
		await test.shot("strahlen_laden_" + word)
		_look(Vector3(271, 3.2, -419), Vector3(265, 1.2, -398))
		await _frames(60)
		await test.shot("strahlen_kanal_" + word)
		_look(Vector3(-120, 1.8, -20), Vector3(-150, 4, -45))
		await _frames(60)
		await test.shot("strahlen_fenster_" + word)
