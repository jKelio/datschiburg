extends Node
## Spielt sich selbst durch und meldet das Ergebnis: godot --path . -- --test
## Vergleichsbilder von festen Standpunkten: godot --path . -- --fotos
## Bilder von anderen Stellen: --fotos --blick=Ost,Höhe,Nord,Ost,Höhe,Nord (Kamera, dann Ziel, mehrere mit ; trennen)
## Bilder landen in user://test (oder im Ordner hinter --bilder=).

const VIEWS := {  # Kamera (Ost, Höhe, Nord), Blickziel (Ost, Höhe, Nord), beide Höhen ab dem Boden unter der Kamera
	rathausplatz = [Vector3(-46, 2.4, -20), Vector3(40, 17.5, -4)],
	perlachturm = [Vector3(-24, 2.0, -22), Vector3(26, 30, 22)],
	brunnen = [Vector3(-17, 1.9, 3), Vector3(12, 9.5, 16)],
	platz_west = [Vector3(12, 3.0, -8), Vector3(-60, 8, -12)],
	maximilianstrasse = [Vector3(28, 2.6, -168), Vector3(62, 9, -260)],
	merkur = [Vector3(26, 1.9, -199), Vector3(37.5, 6.2, -190)],
	herkules = [Vector3(103, 2.4, -415), Vector3(128, 12, -520)],
	ulrich = [Vector3(155, 2.6, -690), Vector3(166, 24, -800)],
	dom = [Vector3(-66, 2.5, 352), Vector3(-106, 22, 420)],
	luftbild = [Vector3(-130, 105, -120), Vector3(40, 5, 10)],
	haeuserzeile = [Vector3(88, 1.7, -384), Vector3(118, 5.5, -398)],
	annastrasse = [Vector3(-126, 1.8, -8), Vector3(-131, 7, 60)],
	perlachberg = [Vector3(118, 1.8, 66), Vector3(36, 26, 40)],
	rathaus_ost = [Vector3(104, 1.8, -30), Vector3(50, 24, -22)],
	koenigsplatz = [Vector3(-262, 2.2, -262), Vector3(-268, 6, -385)],
	theater = [Vector3(-432, 2.2, 62), Vector3(-412, 11, 130)],
	fuggerstrasse = [Vector3(-352, 2.6, -40), Vector3(-425, 8, 90)],
	hauptbahnhof = [Vector3(-792, 2.2, -318), Vector3(-868, 8, -362)],
	lechviertel = [Vector3(233, 1.8, -127), Vector3(207, 3.2, -68)],
	fuggerei = [Vector3(500, 1.8, -33.4), Vector3(447, 3, -28.3)],
	innenstadt = [Vector3(-560, 190, -620), Vector3(0, -40, -40)],
}

var main: Node
var folder := "user://test"
var failed := 0

func _ready() -> void:
	main = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bilder="):
			folder = a.trim_prefix("--bilder=")
	DirAccess.make_dir_recursive_absolute(folder)
	if "--fotos" in OS.get_cmdline_user_args():
		_photos.call_deferred()
	else:
		_run.call_deferred()

func _photos() -> void:
	var only := ""
	var views := VIEWS.duplicate()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nur="):
			only = a.trim_prefix("--nur=")
		elif a.begins_with("--blick="):
			views.clear()
			for text in a.trim_prefix("--blick=").split(";"):
				var n := text.split_floats(",")
				views["blick_%d" % (views.size() + 1)] = [Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5])]
	await ticks(10)
	main.hud.visible = false
	var rig: CameraRig = main.camera_rig
	rig.set_physics_process(false)
	rig.camera.reparent(main)
	for id: String in views:
		if only != "" and id not in only.split(","):
			continue
		var v: Array = views[id]
		var ground := Vector3.UP * Terrain.height(v[0].x, -v[0].z)
		rig.camera.global_transform = Transform3D(Basis(), Vector3(v[0].x, v[0].y, -v[0].z) + ground).looking_at(Vector3(v[1].x, v[1].y, -v[1].z) + ground)
		Passerby.viewer = rig.camera.global_position
		main.set_process(false)  # sonst rückt main.gd die Passanten wieder zur Spielfigur
		await ticks(20)
		await shot(id)
		print("Bild %-18s %s" % [id, await _frame_time()])
	await ticks(3)
	get_tree().quit()

## Rechenzeit je Bild in Millisekunden bei voller Last, dazu die Anteile von Grafikkarte und Physik.
## Mit VSync taktet die Grafikkarte herunter und misst falsch.
func _frame_time() -> String:
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < 400_000:  # hochtakten lassen
		await get_tree().process_frame
	start = Time.get_ticks_usec()
	var frames := 0
	var shares := Vector2.ZERO
	while Time.get_ticks_usec() - start < 400_000:
		await get_tree().process_frame
		frames += 1
		shares += Vector2(RenderingServer.viewport_get_measured_render_time_gpu(view), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var spent := (Time.get_ticks_usec() - start) / 1000.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	shares /= frames
	return "%.1f ms (Grafikkarte %.1f, Physik %.1f je Takt), %.1f Mio. Dreiecke" % [spent / frames, shares.x, shares.y, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6]

func check(label: String, ok: bool, info := "") -> void:
	print("%s  %s  %s" % ["OK    " if ok else "FEHLER", label, info])
	if not ok:
		failed += 1

func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func shot(id: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, id])

func _run() -> void:
	var player: Player = main.player
	await ticks(20)
	check("Figur steht auf dem Boden", player.is_on_floor() and absf(_above_ground(player)) < 0.1, "%.2f m" % _above_ground(player))
	check("Häuser geladen", main.city.houses > 8000, "%d Gebäude" % main.city.houses)
	var sources: Label = main.hud.get_node("Quellen")
	check("Quellen genannt", sources.is_visible_in_tree() and "OpenStreetMap" in sources.text and "Vermessungsverwaltung" in sources.text)
	check("Ortsnamen", main.hud.place_at(Vector2(-265, 385)) == "Königsplatz" and main.hud.place_at(Vector2(-20, 14)) == "Rathausplatz", main.hud.place_at(Vector2(-265, 385)))
	await shot("1_start")
	var from := player.position
	Input.action_press("vor")
	await ticks(60)
	var walked := from.distance_to(player.position)
	Input.action_press("rennen")
	await ticks(60)
	await shot("2_rennen")
	check("Laufen und Rennen", walked > 2.5 and from.distance_to(player.position) > walked + 4.0, "%.1f m, dann %.1f m" % [walked, from.distance_to(player.position)])
	Input.action_release("vor")
	Input.action_release("rennen")
	Input.action_press("springen")
	await ticks(4)
	Input.action_release("springen")
	await ticks(10)
	check("Springen", _above_ground(player) > 0.5, "%.2f m" % _above_ground(player))
	await ticks(60)
	var car: Car = main.cars[0]
	player.position = car.to_global(Vector3(-1.9, 0, 0))
	player.position = Terrain.on(player.position.x, player.position.z, 0.05)
	await ticks(10)
	main.toggle_car()
	check("Einsteigen", main.car == car and not player.visible)
	Input.action_press("vor")
	await ticks(150)
	var v := car.forward_speed()
	check("Auto faehrt vorwaerts", v > 6.0, "%.0f km/h" % (v * 3.6))
	await shot("3_auto")
	Input.action_release("vor")
	Input.action_press("zurueck")
	await ticks(150)
	Input.action_release("zurueck")
	await ticks(100)
	check("Auto bremst", absf(car.forward_speed()) < 4.0, "%.0f km/h" % (car.forward_speed() * 3.6))
	check("Auto steht auf den Raedern", car.global_basis.y.y > 0.9)
	car.linear_velocity = Vector3.ZERO
	main.toggle_car()
	await ticks(20)
	check("Aussteigen", main.car == null and player.visible and player.is_on_floor(), "Abstand %.1f m" % player.global_position.distance_to(car.global_position))
	check("Haus haelt auf", await _blocked(Terrain.on(20, 25, 0.1), Vector3(1, 0, 0)))
	check("Perlachberg liegt unter dem Rathausplatz", Terrain.height(105, -64) < Terrain.height(-20, 14) - 7.0, "%.1f m" % Terrain.height(105, -64))
	player.position = Terrain.on(84, -64.5, 0.1)
	from = player.position
	main.camera_rig.yaw = atan2(34, -8.5)  # die Straße macht einen leichten Bogen
	Input.action_press("vor")
	Input.action_press("rennen")
	await ticks(270)
	Input.action_release("vor")
	Input.action_release("rennen")
	check("Den Perlachberg hinauf", player.position.y > from.y + 1.5 and absf(_above_ground(player)) < 0.4, "%.1f m höher" % (player.position.y - from.y))
	await shot("4_perlachberg")
	player.position = Terrain.on(-265, 372, 0.1)
	await ticks(30)
	check("Königsplatz ist begehbar", player.is_on_floor() and absf(_above_ground(player)) < 0.15, "%.2f m" % _above_ground(player))
	var deck: Array = main.city.data.stege.filter(func(s): return Vector2(s[0], s[1]).distance_to(Vector2(229, -127)) < 8.0)[0]
	player.position = Terrain.on(deck[0], -deck[1]).lerp(Terrain.on(deck[2], -deck[3]), 0.5) + Vector3.UP * 0.3
	await ticks(40)
	check("Steg trägt über den Kanal", player.is_on_floor() and _above_ground(player) > 0.5 and absf(player.position.y - Terrain.walk(player.position.x, player.position.z).y) < 0.1, "%.2f m über dem Kanalbett" % _above_ground(player))
	await shot("5_steg")
	main._rescue()
	await ticks(20)
	check("Zurück auf die Straße", player.is_on_floor() and player.position.distance_to(main.hud.street_near(player.position)) < 1.0)
	var moving: Array = main.trams.map(func(t: Tram): return t.offset)
	await ticks(180)
	var rolled: int = range(moving.size()).filter(func(i): return absf(main.trams[i].offset - moving[i]) > 1.0).size()
	check("Straßenbahnen fahren", rolled > moving.size() / 2, "%d von %d" % [rolled, moving.size()])
	print("ERGEBNIS: %s" % ("alles in Ordnung" if failed == 0 else "%d Fehler" % failed))
	get_tree().quit(failed)

func _above_ground(who: Node3D) -> float:
	return who.position.y - Terrain.height(who.position.x, who.position.z)

## Laeuft die Figur in Richtung Rathaus wirklich gegen die Wand?
func _blocked(at: Vector3, dir: Vector3) -> bool:
	var player: Player = main.player
	player.position = at
	main.camera_rig.yaw = atan2(-dir.x, -dir.z)
	Input.action_press("vor")
	Input.action_press("rennen")
	await ticks(240)
	Input.action_release("vor")
	Input.action_release("rennen")
	return player.position.distance_to(at) < 14.0
