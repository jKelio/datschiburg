extends Node
## Spielt sich selbst durch und meldet das Ergebnis: godot --path . -- --test
## Vergleichsbilder von festen Standpunkten: godot --path . -- --fotos
## Bilder von anderen Stellen: --fotos --blick=Ost,Höhe,Nord,Ost,Höhe,Nord (Kamera, dann Ziel, mehrere mit ; trennen)
## Alle Automodelle auf zwei Bögen: --fotos --autos
## Andere Uhrzeiten, jede Ansicht zu jeder davon: --fotos --uhr=16,20.1,21.35,23.5
## Prüfungen und Bögen zu einem Thema aus THEMES: --test --nur-ampeln (auch mehrere nacheinander), --fotos --figuren
## Bilder landen in user://test (oder im Ordner hinter --bilder=).

const VIEWS := {  # Kamera (Ost, Höhe, Nord), Blickziel (Ost, Höhe, Nord), beide Höhen ab dem Boden unter der Kamera
	rathausplatz = [Vector3(-46, 2.4, -20), Vector3(40, 17.5, -4)],
	perlachturm = [Vector3(-24, 2.0, -22), Vector3(26, 30, 22)],
	brunnen = [Vector3(-17, 1.9, 3), Vector3(12, 9.5, 16)],
	platz_west = [Vector3(12, 3.0, -8), Vector3(-60, 8, -12)],
	maximilianstrasse = [Vector3(28, 2.6, -168), Vector3(62, 9, -260)],
	merkur = [Vector3(26, 1.9, -199), Vector3(37.5, 6.2, -190)],
	moritz = [Vector3(21.8, 1.7, -170.7), Vector3(8.6, 13, -208.5)],
	rotes_tor = [Vector3(353, 1.7, -981), Vector3(380, 17.5, -1001)],
	herkules = [Vector3(103, 2.4, -415), Vector3(128, 12, -520)],
	ulrich = [Vector3(155, 2.6, -690), Vector3(166, 24, -800)],
	dom = [Vector3(-66, 2.5, 352), Vector3(-106, 22, 420)],
	luftbild = [Vector3(-130, 105, -120), Vector3(40, 5, 10)],
	haeuserzeile = [Vector3(88, 1.7, -384), Vector3(118, 5.5, -398)],
	annastrasse = [Vector3(-126, 1.8, -8), Vector3(-131, 7, 60)],
	perlachberg = [Vector3(118, 1.8, 66), Vector3(36, 26, 40)],
	rathaus_ost = [Vector3(104, 1.8, -30), Vector3(50, 24, -22)],
	koenigsplatz = [Vector3(-262, 2.2, -262), Vector3(-268, 6, -385)],
	theater = [Vector3(-424, 2.2, 60), Vector3(-408, 11, 130)],
	fahrbahn = [Vector3(-445, 4, 40), Vector3(-425, 0, 95)],
	park = [Vector3(-296, 2.2, -283), Vector3(-312, 1.2, -304)],
	fuggerstrasse = [Vector3(-352, 2.6, -40), Vector3(-425, 8, 90)],
	hauptbahnhof = [Vector3(-794.7, 2, -358.7), Vector3(-852.7, 8, -374.6)],
	bahnhof_gleise = [Vector3(-894.1, 13, -453.8), Vector3(-874.5, 6, -377)],
	bahnsteig = [Vector3(-885.7, 2.6, -437.1), Vector3(-932, 3.4, -350.6)],
	gleisvorfeld = [Vector3(-737.2, 4.5, -636.2), Vector3(-828.4, 3, -533.3)],
	lechviertel = [Vector3(231, 2.1, -120), Vector3(212, 2.2, -70)],
	fuggerei = [Vector3(500, 1.8, -33.4), Vector3(447, 3, -28.3)],
	innenstadt = [Vector3(-560, 190, -620), Vector3(0, -40, -40)],
	zeughaus = [Vector3(-38, 1.9, -314), Vector3(-59, 12, -300.5)],
	schaezler = [Vector3(108, 1.8, -410), Vector3(80, 10, -440)],
}

## Jedes Thema hat eine eigene Datei pruefung_<Thema>.gd mit run(test), auf Wunsch auch mit sheets(test, camera)
const THEMES := ["ampeln", "figuren", "haeuser", "look", "ton", "bahnhof", "moritz", "zeughaus", "zuege", "ufer", "wasser", "himmel", "strahlen", "menue", "taxi", "missionen", "punkte", "spielstand"]

var main: Node
var folder := "user://test"
var failed := 0
var _themes := {}  # muss die Prüfungen festhalten, sonst sind sie beim ersten await weg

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
	var hours := PackedFloat64Array([16.0])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nur="):
			only = a.trim_prefix("--nur=")
		elif a.begins_with("--uhr="):
			hours = a.trim_prefix("--uhr=").split_floats(",")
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
	if "--autos" in OS.get_cmdline_user_args():
		await _car_sheets(rig.camera)
		get_tree().quit()
		return
	for theme: String in THEMES:
		if "--" + theme in OS.get_cmdline_user_args():
			await _theme(theme).sheets(self, rig.camera)
			get_tree().quit()
			return
	for id: String in views:
		if only != "" and id not in only.split(","):
			continue
		var v: Array = views[id]
		var ground := Vector3.UP * Terrain.height(v[0].x, -v[0].z)
		rig.camera.global_transform = Transform3D(Basis(), Vector3(v[0].x, v[0].y, -v[0].z) + ground).looking_at(Vector3(v[1].x, v[1].y, -v[1].z) + ground)
		Passerby.viewer = rig.camera.global_position
		main.set_process(false)  # sonst rückt main.gd die Passanten wieder zur Spielfigur
		await ticks(20)
		for hour in hours:
			var file := id if hours.size() == 1 else "%s_%04d" % [id, roundi(hour * 100.0)]
			if hour != main.daylight.hour:
				main.daylight.hour = hour
				main.daylight.goal = hour
				main.daylight.show_time(hour)
				for i in 30:  # so lange braucht das Umgebungslicht
					await get_tree().process_frame
			await shot(file)
			print("Bild %-18s %s" % [file, await _frame_time()])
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

## Die Prüfungen eines Themas, null, solange es keine gibt
func _theme(theme: String) -> RefCounted:
	var file := "res://werkzeuge/pruefung_%s.gd" % theme
	if theme not in _themes and ResourceLoader.exists(file):
		_themes[theme] = load(file).new()
	return _themes.get(theme)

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
	main.taxi.process_mode = Node.PROCESS_MODE_DISABLED  # sonst stiege in den anderen Prüfungen jemand zu, pruefung_taxi.gd stellt es an
	main.missions.process_mode = Node.PROCESS_MODE_DISABLED  # ebenso die Missionen, pruefung_missionen.gd stellt sie an
	main.licence.process_mode = Node.PROCESS_MODE_DISABLED  # ebenso die Strafen, pruefung_punkte.gd stellt sie an
	await ticks(20)
	if "--nur-verkehr" in OS.get_cmdline_user_args() or "--nur-strasse" in OS.get_cmdline_user_args():
		await _check_street()
		if "--nur-verkehr" in OS.get_cmdline_user_args():
			await _check_traffic()
		print("ERGEBNIS: %d Fehler" % failed)
		get_tree().quit(failed)
		return
	if "--nur-leute" in OS.get_cmdline_user_args():
		await _check_people()
		print("ERGEBNIS: %d Fehler" % failed)
		get_tree().quit(failed)
		return
	var some := THEMES.filter(func(theme: String): return "--nur-" + theme in OS.get_cmdline_user_args())
	for theme: String in some:
		await _theme(theme).run(self)
	if some:
		print("ERGEBNIS: %d Fehler" % failed)
		get_tree().quit(failed)
		return
	check("Figur steht auf dem Boden", player.is_on_floor() and absf(_above_ground(player)) < 0.1, "%.2f m" % _above_ground(player))
	check("Häuser geladen", main.city.houses > 8000, "%d Gebäude" % main.city.houses)
	var sources: Label = main.hud.get_node("Quellen")
	check("Quellen genannt", sources.is_visible_in_tree() and "OpenStreetMap" in sources.text and "Vermessungsverwaltung" in sources.text)
	check("Ortsnamen", main.hud.place_at(Vector2(-265, 385)) == "Königsplatz" and main.hud.place_at(Vector2(-20, 14)) == "Rathausplatz", main.hud.place_at(Vector2(-265, 385)))
	await shot("1_start")
	var hidden := _hide_people(player.position, 30.0)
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
	_show_people(hidden)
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
	check("Perlachturm haelt auf", await _blocked(Terrain.on(20, -25, 0.1), Vector3(1, 0, 0)))
	check("Perlachberg liegt unter dem Rathausplatz", Terrain.height(105, -64) < Terrain.height(-20, 14) - 7.0, "%.1f m" % Terrain.height(105, -64))
	player.position = Terrain.on(84, -64.5, 0.1)
	await ticks(2)
	hidden = _hide_people(player.position, 60.0)
	from = player.position
	main.camera_rig.yaw = atan2(34, -8.5)  # die Straße macht einen leichten Bogen
	Input.action_press("vor")
	Input.action_press("rennen")
	await ticks(270)
	Input.action_release("vor")
	Input.action_release("rennen")
	check("Den Perlachberg hinauf", player.position.y > from.y + 1.5 and absf(_above_ground(player)) < 0.4, "%.1f m höher" % (player.position.y - from.y))
	_show_people(hidden)
	await shot("4_perlachberg")
	player.position = Terrain.on(53.1, -33.5, 0.1)
	from = player.position
	main.camera_rig.yaw = atan2(-1.55, -11.85)  # genau in Laufrichtung der Treppe
	Input.action_press("vor")
	await ticks(260)
	Input.action_release("vor")
	check("Die Treppe am Perlachberg hinauf", player.position.y > from.y + 4.5, "%.1f m höher" % (player.position.y - from.y))
	check("Passanten gehen auf den Stufen", _steps_fit().is_empty(), ", ".join(_steps_fit()))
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
	var street: Vector3 = player.position
	player.position = Terrain.on(-580, -590, 0.1)  # die nächste benannte Stelle liegt hier hinter der Wand am Kartenrand
	main._rescue()
	await ticks(45)
	check("Am Kartenrand kommt man dabei nicht hinter die Wand", player.is_on_floor() and City.AREA.grow(-4.0).has_point(Crowd.flat(player.position)), "steht bei %s" % player.position.round())
	player.position = street
	var moving: Array = main.trams.map(func(t: Tram): return t.offset)
	await ticks(180)
	var rolled: int = range(moving.size()).filter(func(i): return absf(main.trams[i].offset - moving[i]) > 1.0).size()
	check("Straßenbahnen fahren", rolled > moving.size() / 2, "%d von %d" % [rolled, moving.size()])
	await _check_people()
	await _check_street()
	await _check_traffic()
	await _check_cars()
	for theme: String in THEMES:
		if _theme(theme):
			await _theme(theme).run(self)
	print("ERGEBNIS: %s" % ("alles in Ordnung" if failed == 0 else "%d Fehler" % failed))
	get_tree().quit(failed)

## Passen die Höhen in City.STEPS noch zu den Modellen der Wahrzeichen? Sonst versinken oder schweben die Leute dort.
func _steps_fit() -> Array[String]:
	var wrong: Array[String] = []
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for steps: Array in City.STEPS:
		for i in range(1, steps.size() - 1):
			for k in 9:
				var p: Vector3 = steps[i].lerp(steps[i + 1], (k + 0.5) / 9.0)
				p.y = Terrain.walk(p.x, p.z).y
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 1.5, 1))
				if hit.is_empty() or absf(hit.position.y - p.y) > 0.3:
					wrong.append("%.1f, %.1f: %.2f m daneben" % [p.x, -p.z, hit.position.y - p.y if hit else INF])
	return wrong

## Zeitraffer: Die Schritte bleiben gleich klein, es laufen nur mehr davon in jeder Sekunde
func _fast(factor: int) -> void:
	Engine.time_scale = factor
	Engine.physics_ticks_per_second = 60 * factor
	Engine.max_physics_steps_per_frame = 8 * factor

## Leute im Umkreis ausblenden, damit eine Prüfung nicht vom Zufall abhängt. Wer auf den Wegen unterwegs ist, taucht nach
## einem Ortswechsel gleich wieder beim Spieler auf und verschwindet deshalb überall.
func _hide_people(at: Vector3, room: float) -> Array:
	var hidden := Crowd.people.filter(func(p: Passerby): return not p.away and (p is Walker or p.leader is Walker or p.position.distance_to(at) < room))
	for p: Passerby in hidden:
		p.away = true
	return hidden

func _show_people(hidden: Array) -> void:
	for p: Passerby in hidden:
		p.away = false

func _check_people() -> void:
	await _people_block()
	await _car_among_people()
	await _people_in_traffic()
	await _people_on_track()

## Die Spielfigur prallt an Leuten ab, und niemand schiebt sie weg
func _people_block() -> void:
	var player: Player = main.player
	var at := Terrain.on(-30, 38, 0.1)  # freie Fläche auf dem Rathausplatz
	player.position = at
	await ticks(2)
	var hidden := _hide_people(at, 45.0)
	var who: Passerby = Crowd.people[0]
	who.away = false
	main.camera_rig.yaw = -PI / 2  # Blick nach Osten
	who.stand(Vector2(at.x + 4.0, at.z), Vector2.LEFT)
	who.wait(60.0)
	await ticks(5)
	Input.action_press("vor")
	var gap := INF
	for i in 75:
		await ticks(1)
		gap = minf(gap, Crowd.flat(player.position).distance_to(who.here))
	check("Stehender Passant hält auf", gap > 0.55, "engster Abstand %.2f m" % gap)
	Input.action_press("rennen")
	player.position = Terrain.on(at.x, at.z, 0.1)
	who.stand(Vector2(at.x + 8.0, at.z), Vector2.LEFT)
	who.head_for(Vector2(at.x - 8.0, at.z))
	gap = INF
	for i in 75:
		await ticks(1)
		gap = minf(gap, Crowd.flat(player.position).distance_to(who.here))
	Input.action_release("vor")
	Input.action_release("rennen")
	check("Gehender Passant hält auf", gap > 0.55, "engster Abstand %.2f m" % gap)
	_fast(8)
	await ticks(60)
	player.position = Terrain.on(at.x, at.z, 0.1)
	await ticks(30)
	var from := player.position
	who.stand(Vector2(at.x + 5.0, at.z), Vector2.LEFT)
	who.head_for(Vector2(at.x - 5.0, at.z))
	for i in 100:
		await ticks(6)
		if who.here.x < at.x - 2.0:  # nicht länger warten, drüben kehrt er bald wieder um
			break
	_fast(1)
	check("Passant geht um die Spielfigur herum", who.here.x < at.x - 2.0 and player.position.distance_to(from) < 0.02, "Spielfigur %.3f m verschoben, Passant %.1f m weiter" % [player.position.distance_to(from), at.x + 5.0 - who.here.x])
	player.position = who.position + Vector3(0.05, 2.2, 0.0)
	await ticks(90)
	check("Niemand steht jemandem auf dem Kopf", player.is_on_floor() and _above_ground(player) < 0.2, "%.2f m" % _above_ground(player))
	_show_people(hidden)

## Wer neu hingestellt wird, läuft nicht blind in der alten Richtung weiter. Es geschieht im Rücken des Spielers, denn dort
## sehen sich die Leute seltener um. Dass jemand im Auto auftauchte, kam sonst nur in jedem hundertsten Lauf ans Licht.
func _fresh_beside_car(car: Car, who: Passerby) -> void:
	var behind := car.to_global(Vector3(0, 0, car.size.z / 2.0 + 0.5))
	var onward := Crowd.flat(-car.global_basis.z).normalized()
	var deep := INF
	who.away = false
	for i in 4:
		who.stand(Crowd.flat(behind) - onward * 12.0, onward)
		who.head_for(Crowd.flat(behind) + onward * 40.0)
		await ticks(70 + i * 9)
		who.stand(Crowd.flat(behind), onward)
		for k in 45:
			await ticks(1)
			deep = minf(deep, car.distance_to(who.position))
	check("Neu Hingestellte sehen sich gleich um", deep > 0.0, "mindestens %.2f m vom Auto entfernt" % deep)

## Ein Auto fährt mitten durch eine Gruppe: Alle weichen aus, das Auto bleibt nicht hängen
func _car_among_people() -> void:
	var car: Car = main.cars[0]
	car.wake()
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), Terrain.on(-47, 5, 0.3))  # Blick nach Osten, zwischen den Bänken hindurch
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	main.player.position = Terrain.on(-18, 5, 0.1)
	var hidden := _hide_people(car.global_position, 90.0)
	var group: Array = Crowd.people.slice(0, 7)
	await _fresh_beside_car(car, group[0])
	main.player.position = car.to_global(Vector3(-1.9, 0, 0))
	await ticks(40)
	main.toggle_car()
	var from := car.global_position
	for i in group.size():
		group[i].away = false
		group[i].stand(Vector2(from.x + 14.0 + i * 1.3, from.z + (i % 3 - 1) * 0.8), Vector2.LEFT)
		group[i].wait(30.0)
	Input.action_press("vor")
	var inside := 0
	var top := 0.0
	for i in 140:
		await ticks(1)
		top = maxf(top, car.forward_speed())
		for p: Passerby in group:
			var to := car.global_transform.affine_inverse() * Vector3(p.here.x, car.global_position.y + 0.4, p.here.y)
			var half := car.size * 0.5
			if absf(to.x) < half.x and absf(to.z) < half.z:
				inside += 1
	Input.action_release("vor")
	Input.action_press("zurueck")
	await ticks(50)
	Input.action_release("zurueck")
	var way := from.distance_to(car.global_position)
	check("Auto fährt durch eine Gruppe", way > 26.0 and inside == 0 and car.global_basis.y.y > 0.95, "%.0f m weit, bis %.0f km/h, %d-mal jemand im Auto" % [way, top * 3.6, inside])
	car.linear_velocity = Vector3.ZERO
	for i in 6:  # ringsum stehen Leute
		var spot := car.to_global([Vector3(-1.65, 0, 0.1), Vector3(1.65, 0, 0.1), Vector3(0, 0, 3.0), Vector3(0, 0, -3.0), Vector3(-1.65, 0, 1.0), Vector3(1.65, 0, 1.0)][i])
		group[i].stand(Crowd.flat(spot), Vector2.LEFT)
		group[i].wait(30.0)
	await ticks(3)
	main.toggle_car()
	await ticks(30)
	var gap: float = group.slice(0, 6).map(func(p): return p.here.distance_to(Crowd.flat(main.player.position))).min()
	check("Aussteigen im Gedränge", main.car == null and _above_ground(main.player) < 0.3 and gap > 0.5, "%.2f m über dem Boden, nächster %.2f m entfernt" % [_above_ground(main.player), gap])
	_show_people(hidden)

## Zeitraffer auf dem Moritzplatz, wo sich zwei Gleise und viele Leute kreuzen
func _people_in_traffic() -> void:
	main.player.position = Terrain.on(20, 202, 0.1)
	main.camera_rig.yaw = -0.97  # Blick zum Merkurbrunnen
	await ticks(10)
	_fast(8)
	var near := []
	for i in 200:  # warten, bis mindestens zwei Bahnen in der Nähe sind
		near = main.trams.filter(func(t: Tram): return t.position_of_head().distance_to(main.player.position) < 260.0)
		if near.size() > 1:
			break
		await ticks(12)
	await ticks(60)  # Gruppen, die bis eben niemand sah, stehen noch dicht beisammen und stellen sich erst auf
	var before: Array = near.map(func(t: Tram): return t.offset)
	var close := 0
	var tight := INF
	var hits := {}
	var stuck := {}
	var seen := 0
	var rounds := 0
	for i in 40 * 10:  # vierzig Sekunden, zehnmal je Sekunde nachgesehen
		await ticks(6)
		rounds += 1
		for p in Crowd.people:
			if not p.visible:
				continue
			seen += 1
			for o in Crowd.near(p.here, 0.5, p):
				close += 1
				if p.is_seen():
					tight = minf(tight, p.here.distance_to(o.here))
			for v: Array in Crowd.vehicles(p.here):
				var to: Vector3 = v[0].global_transform.affine_inverse() * Vector3(p.here.x, v[0].global_position.y + 0.4, p.here.y)
				if absf(to.x) < v[1].x and absf(to.z) < v[1].z:
					hits["Auto" if v[0] is Car else "Bahn"] = true
			if Crowd.fountain(p.here, -0.2) or Crowd.is_wet(p.here) and Crowd.fountain(p.here, 2.0):
				hits["Brunnen"] = true
			if p.leader == null and p.is_walking():
				if p.number not in stuck or stuck[p.number][0].distance_to(p.here) > 0.6:
					stuck[p.number] = [p.here, i, stuck.get(p.number, [0, 0, 0])[2]]
				stuck[p.number][2] = maxi(stuck[p.number][2], i - stuck[p.number][1])
			else:
				stuck.erase(p.number)
	_fast(1)
	var longest: int = stuck.values().reduce(func(a, v): return maxi(a, v[2]), 0)
	var rolled: Array = range(near.size()).map(func(i): return near[i].offset - before[i])
	check("Viele Leute unterwegs", seen / rounds > 60, "im Mittel %d zu sehen" % (seen / rounds))
	check("Niemand läuft durch andere hindurch", tight > 0.3 and close < seen * 0.01, "engster Abstand %.2f m, enger als 0,5 m in %.1f %% der Zeit" % [minf(tight, 0.5), 100.0 * close / seen])
	check("Niemand steckt in Autos, Bahnen oder Brunnen", hits.is_empty(), ", ".join(hits.keys()))
	check("Niemand bleibt hängen", longest < 150, "höchstens %.0f s auf der Stelle" % (longest / 10.0))
	check("Bahnen kommen durch die Leute", near.size() > 1 and rolled.all(func(d): return d > 40.0 or d < 0.0), ", ".join(rolled.map(func(d): return "%.0f m" % d)))
	await shot("6_moritzplatz")

## Eine Bahn kommt: Wer im Gleis steht, geht hinaus. Wer knapp vor ihr hinüber will, wartet. Beide Male fährt sie weiter.
func _people_on_track() -> void:
	var at := Terrain.on(15, 100)  # gerade Strecke nördlich vom Moritzplatz
	var tram: Tram = main.trams[0]
	var s := tram.curve.get_closest_offset(Vector3(at.x, 0, at.z))
	var ahead := tram.curve.sample_baked(s + 1.0) - tram.curve.sample_baked(s - 1.0)
	var along := Crowd.flat(ahead).normalized()
	var side := Vector2(-along.y, along.x)
	main.player.position = Terrain.on(at.x - side.x * 7.0, at.z - side.y * 7.0, 0.1)
	await ticks(5)
	var hidden := _hide_people(at, 90.0)
	var group: Array = Crowd.people.filter(func(p): return p is not Walker and p.leader == null and p.mates.is_empty()).slice(0, 6)
	_fast(8)
	for crossing: bool in [false, true]:
		for t: Tram in main.trams:  # die anderen Bahnen fahren so lange woanders
			if t != tram and t.position_of_head().distance_to(at) < 160.0:
				t.offset = fposmod(t.offset + 500.0, t.curve.get_baked_length())
		tram.offset = s - 36.0
		tram._speed = 8.0
		tram._wait = 0.0
		for i in group.size():
			var row := Crowd.flat(at) + along * (i - 2.5) * 1.1
			group[i].away = false
			group[i].stand(row + side * (3.2 if crossing else (i % 3 - 1) * 0.7), -side)
			group[i].wait(60.0)
		var inside := 0
		var sent := not crossing
		for i in (960 if crossing else 660):
			await ticks(1)
			if not sent and tram.offset > s - 12.0:
				sent = true
				for p: Passerby in group:
					p.head_for(p.here - side * 6.4)
			for p: Passerby in group:
				var parts := []
				tram.parts_near(p.here, parts)
				inside += int(parts.any(func(v: Array) -> bool:
					var to: Vector3 = v[0].global_transform.affine_inverse() * Vector3(p.here.x, v[0].global_position.y + 0.4, p.here.y)
					return absf(to.x) < v[1].x and absf(to.z) < v[1].z))
		var over := group.filter(func(p): return (p.here - Crowd.flat(at)).dot(side) < -1.2).size()
		var good := inside == 0 and tram.offset > s + 20.0 and (not crossing or over >= 5)
		check("Leute warten vor der Bahn" if crossing else "Leute verlassen das Gleis", good, "Bahn %.0f m weiter, %d-mal jemand in der Bahn%s" % [tram.offset - s + 36.0, inside, ", danach %d von 6 drüben" % over if crossing else ""])
	_fast(1)
	_show_people(hidden)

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

# ---------------------------------------------------------------- Straßenraum

func _check_street() -> void:
	var data: Dictionary = (load("res://assets/stadt/strassenraum.json") as JSON).data
	_check_ground()
	_check_marks(data)
	_check_wires(data)
	_check_furniture(data)
	await _people_and_benches()

## Hat der Kartenbau irgendwo auf den Straßen einen Zacken hinterlassen? Die höchsten Böschungen dort fallen auf einen Meter um 4,6 m.
func _check_ground() -> void:
	var map: Image = (load("res://assets/stadt/boden_sdf.png") as Texture2D).get_image()
	if map.is_compressed():
		map.decompress()
	map.convert(Image.FORMAT_RGBA8)
	var bytes := map.get_data()
	var side := map.get_width()
	var heights := Terrain._near
	var width := Terrain._width
	var most := 0.0
	var spot := Vector2.ZERO
	for z in range(0, width - 1):
		for x in range(0, width - 1):
			var i := z * width + x
			var step := maxf(absf(heights[i] - heights[i + 1]), absf(heights[i] - heights[i + width]))
			if step > most and bytes[(z * side / (width - 1) * side + x * side / (width - 1)) * 4] > 160:
				most = step
				spot = City.AREA.position + Vector2(x, z)
	check("Boden springt nirgends auf den Straßen", most < 6.0, "höchstens %.1f m bei %d / %d" % [most, spot.x, -spot.y])

func _check_furniture(data: Dictionary) -> void:
	var props: Node = (load("res://assets/requisiten/moebel.glb") as PackedScene).instantiate()
	var wrong := []
	for id: String in Furniture.SIZES:
		var box: AABB = props.get_node(id).mesh.get_aabb()
		var size := Vector3(maxf(box.end.x, -box.position.x) * 2.0, box.end.y, maxf(box.end.z, -box.position.z) * 2.0)
		if size.distance_to(Furniture.SIZES[id]) > 0.12:
			wrong.append("%s misst %s" % [id, size.snappedf(0.01)])
	props.free()
	check("Möbel passen zu ihrer Kollision", wrong.is_empty(), ", ".join(wrong))
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var map := (load("res://assets/stadt/boden_sdf.png") as Texture2D).get_image()
	var tables := []  # in den Straßencafés, sie haben keine Kollision
	for part: MultiMeshInstance3D in main.city.find_children("*", "MultiMeshInstance3D", true, false):
		if City.CAFES.any(func(cafe): return part.multimesh.mesh == main.city.props.get_node(cafe[1]).mesh):
			for i in part.multimesh.instance_count:
				tables.append(part.multimesh.get_instance_transform(i) * Vector3(City.TABLE.x, 0.0, City.TABLE.y))
	var benches := 0
	for piece: Array in data.moebel:
		var size: Vector3 = Furniture.SIZES[piece[0]]
		var turn := Basis(Vector3.UP, deg_to_rad(piece[3]))
		var at := Terrain.on(piece[1], -piece[2])
		var spot := map.get_pixelv(Vector2i((Crowd.flat(at) - City.AREA.position) * map.get_width() / City.AREA.size.x))
		if spot.r > 0.52 or spot.a * 4.0 < 1.5:
			wrong.append("%s auf Straße oder Gleis bei %d/%d" % [piece[0], piece[1], piece[2]])
		for table: Vector3 in tables:
			var to := (turn.inverse() * (table - at)).abs() - size * Vector3(piece[4], 0.0, 1.0) / 2.0
			if Vector2(maxf(to.x, 0.0), maxf(to.z, 0.0)).length() < 1.0:
				wrong.append("%s im Straßencafé bei %d/%d" % [piece[0], piece[1], piece[2]])
		if "ank" in piece[0] or "ocker" in piece[0] or piece[0] == "Steinsitz":
			benches += 1
			var ahead := -turn.z  # davor muss Platz für die Beine sein
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + ahead * (size.z * 0.5 + 0.05) + Vector3.UP * 0.7, at + ahead * (size.z * 0.5 + 0.5) + Vector3.UP * 0.7, 1))
			if hit:
				wrong.append("%s ohne Platz davor bei %d/%d" % [piece[0], piece[1], piece[2]])
	check("Bänke und andere Möbel stehen frei", benches > 400 and tables.size() == 18 and wrong.is_empty(), "%d Bänke, %d Teile, falsch: %d %s" % [benches, data.moebel.size(), wrong.size(), wrong.slice(0, 12)])

## Am Königsplatz stehen die meisten Bänke. Geht jemand mitten hindurch?
func _people_and_benches() -> void:
	var player: Player = main.player
	var home := player.position
	player.position = Terrain.on(-312, 306, 0.1)
	await ticks(30)
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var query := PhysicsPointQueryParameters3D.new()
	query.collision_mask = Furniture.SHY
	var seen := 0
	var through := {}
	_fast(4)
	for i in 60:
		await ticks(20)
		for who in Crowd.people:
			if who.visible:
				seen += 1
				query.position = who.global_position + Vector3.UP * 0.9
				if space.intersect_point(query, 1):
					through[who] = Vector2i(who.global_position.x, -who.global_position.z)
	_fast(1)
	check("Passanten gehen um Bänke herum", seen > 1000 and through.is_empty(), "%d Blicke, hindurch: %s" % [seen, through.values()])
	player.position = home
	await ticks(30)

func _check_marks(data: Dictionary) -> void:
	var on := 0
	var all := 0
	var stops := []
	for line: Array in data.linien:
		var points := _pairs(line[3])
		if is_equal_approx(line[0], 0.25):
			stops.append(points)
		for i in points.size() - 1:
			all += 1
			on += int(Crowd.on_road(points[i].lerp(points[i + 1], 0.5)))
	check("Markierungen liegen auf der Fahrbahn", data.linien.size() > 600 and on > all * 0.98, "%d Linien, %.1f %% der Stücke" % [data.linien.size(), 100.0 * on / all])
	var past := []  # Spuren, die erst hinter der Haltlinie enden
	for lane in Traffic.lanes:
		if lane.knot != -1 or lane.next.size() == 1 and Traffic.lanes[lane.next[0]].knot == -1:
			continue  # Am Ende wartet nur, wer vor einer Kreuzung steht
		if lane.lights.any(func(light): return light[0] < lane.length - 0.25):
			continue  # und hier hält er schon an der Ampel davor, das prüft pruefung_ampeln.gd
		var way := lane.points
		for stop: PackedVector2Array in stops:
			if stop[0].distance_to(way[-1]) < 12.0:
				for i in range(maxi(0, way.size() - 5), way.size() - 1):
					if Geometry2D.segment_intersects_segment(way[i], way[i + 1], stop[0], stop[1]) != null:
						past.append(way[-1].round())
	check("Autos warten vor der Haltlinie", stops.size() > 60 and past.is_empty(), "%d Haltlinien, überfahren bei %s" % [stops.size(), past])

## Flache Liste Ost, Nord, Ost, Nord ... als Punkte im Spiel
static func _pairs(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		out.append(Vector2(flat[i], -flat[i + 1]))
	return out

func _check_wires(data: Dictionary) -> void:
	var inner := City.AREA.grow(-6.0)  # am Rand steht eine unsichtbare Wand
	var wires: Array = data.fahrdraht.map(Overhead._points)
	var low := INF
	var high := -INF
	var length := 0.0
	for wire: PackedVector3Array in wires:
		for i in wire.size():
			low = minf(low, wire[i].y - Terrain.height(wire[i].x, wire[i].z))
			high = maxf(high, wire[i].y - Terrain.height(wire[i].x, wire[i].z))
			length += wire[i].distance_to(wire[maxi(i - 1, 0)])
	check("Fahrdraht hängt über den Gleisen", length > 10000.0 and low > 5.2 and high < 6.0, "%.1f km in %.2f bis %.2f m Höhe" % [length / 1000.0, low, high])
	var space := main.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	var blocked := []
	for line: PackedVector3Array in wires + data.spanndraht.map(Overhead._points):
		var ends: bool = line not in wires
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			if ends and i == 0:
				a = a.move_toward(b, 0.6)
			if ends and i == line.size() - 2:
				b = b.move_toward(a, 0.6)
			# Wände halten nur von außen auf, darum in beide Richtungen
			var there := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
			var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(b, a, 1))
			if there and back and absf(there.normal.y) < 0.5 and there.position.distance_to(back.position) < 0.25:
				continue  # streift nur die Stütze eines Vordachs
			for hit in [there, back]:
				if hit and inner.has_point(Crowd.flat(hit.position)):
					blocked.append("%s %d/%d/%.1f" % ["Spanndraht" if ends else "Fahrdraht", hit.position.x, -hit.position.z, hit.position.y])
	check("Drähte führen durch nichts hindurch", blocked.is_empty(), "%d Stellen: %s" % [blocked.size(), blocked.slice(0, 40)])
	var map := (load("res://assets/stadt/boden_sdf.png") as Texture2D).get_image()
	var wrong: Array = data.masten.filter(func(m):
		var spot := map.get_pixelv(Vector2i((Vector2(m[0], -m[1]) - City.AREA.position) * map.get_width() / City.AREA.size.x)) if inner.has_point(Vector2(m[0], -m[1])) else Color(0, 0, 0, 1)
		return spot.r > 0.48 or spot.a * 4.0 < 1.6)
	check("Masten stehen neben Straße und Gleis", data.masten.size() > 100 and wrong.is_empty(), "%d Masten, falsch: %s" % [data.masten.size(), wrong.slice(0, 6)])
	var gaps := []
	for tram: Tram in main.trams:
		var arm: Node3D = tram._nodes[2]
		if not arm.visible or not City.AREA.has_point(Crowd.flat(arm.global_position)):
			continue
		var top := arm.to_global(Vector3(0, 5.49, -0.34))
		var best := Vector2(INF, INF)
		for wire: PackedVector3Array in wires:
			for i in wire.size() - 1:
				var q := Geometry3D.get_closest_point_to_segment(top, wire[i], wire[i + 1])
				if q.distance_to(top) < best.length():
					best = Vector2(Crowd.flat(q - top).length(), q.y - top.y)
		gaps.append(best)
	check("Stromabnehmer liegen am Fahrdraht", gaps.size() > 5 and gaps.all(func(g): return g.x < 0.6 and absf(g.y) < 0.35), "%d Bahnen, Abstand quer bis %.2f m, in der Höhe bis %.2f m" % [gaps.size(), gaps.map(func(g): return g.x).max(), gaps.map(func(g): return absf(g.y)).max()])

# ---------------------------------------------------------------- Verkehr

func _check_traffic() -> void:
	await _check_lanes()
	await _cars_in_town()
	main.traffic.limit = 0
	await _car_stops_for_people()
	await _car_waits_for_tram()
	await _cars_collide()
	main.traffic.limit = Traffic.MOST

## Hängen die Fahrspuren zusammen, und passt überall ein Auto durch?
func _check_lanes() -> void:
	var torn := 0
	var length := 0.0
	for lane in Traffic.lanes:
		length += lane.length
		for id in lane.next:
			torn += int(lane.points[-1].distance_to(Traffic.lanes[id].points[0]) > 0.3)
	check("Fahrspuren hängen zusammen", torn == 0 and length > 40000.0, "%d Stück, %.0f km" % [Traffic.lanes.size(), length / 1000.0])
	await ticks(1)
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = Vector3(1.8, 1.0, 1.9)
	query.collision_mask = 1
	var tight := {}
	for lane in Traffic.lanes:
		for i in lane.points.size() - 1:
			var at := (lane.points[i] + lane.points[i + 1]) / 2.0
			if City.AREA.grow(-6.0).has_point(at):
				var a := Terrain.on(lane.points[i].x, lane.points[i].y)
				query.transform = Transform3D(Basis.looking_at(Terrain.on(lane.points[i + 1].x, lane.points[i + 1].y) - a), Terrain.on(at.x, at.y, 1.1))
				for hit in space.intersect_shape(query, 4):
					if hit.collider is StaticBody3D and hit.collider is not AnimatableBody3D or hit.collider is Car and hit.collider is not Driver:
						tight[Vector2i(at.x / 10.0, -at.y / 10.0) * 10] = "Auto" if hit.collider is Car else str(hit.collider.get_parent().name if str(hit.collider.name).begins_with("@") else hit.collider.name)
	check("Fahrspuren sind frei", tight.size() < 4, "eng bei " + str(tight) if tight else "")

## Zeitraffer an zwei Kreuzungen: Der Verkehr fließt, niemand fährt in andere hinein
func _cars_in_town() -> void:
	main.player.set_physics_process(false)
	_fast(8)
	for place: Array in [["Leonhardsberg", Vector3(196, 0, -190)], ["Königsplatz", Vector3(-310, 0, 425)]]:
		main.player.position = Terrain.on(place[1].x, place[1].z, 0.1)
		main.player.position.y += 30.0  # über den Dächern steht die Spielfigur niemandem im Weg
		var count := 0
		var fast := 0.0
		var rounds := 0
		var stood := 0.0
		var bad := {}
		await ticks(30)
		for i in 40 * 5:
			await ticks(12)
			rounds += 1
			for d in Traffic.cars:
				if not d.visible:
					continue
				count += 1
				fast += d.speed
				stood = maxf(stood, d.stood)
				for e in Traffic.near(d.here, 6.0):
					if e != d and _overlap(d, e.global_transform, e.size * 0.45):
						bad["Auto"] = true
				for p in Crowd.near(d.here, 3.0):
					if _overlap(d, p.global_transform, Vector3.ZERO):
						bad["Mensch"] = true
				for t: Tram in main.trams:
					if t.is_near(d.here, 25.0) and Array(t.circles()).any(func(c): return c.distance_to(d.here) < 1.8):
						bad["Bahn"] = true
		check("Verkehr am " + place[0], count / rounds > 12 and fast / count > 3.0 and stood < 60.0, "im Mittel %d Autos mit %.0f km/h, längster Halt %.0f s" % [count / rounds, fast / count * 3.6, stood])
		check("Niemand fährt in andere hinein", bad.is_empty(), ", ".join(bad.keys()))

	_fast(1)
	main.player.set_physics_process(true)

## Ragt ein Gegenstand mit diesen halben Maßen in das Auto?
static func _overlap(c: Car, other: Transform3D, half: Vector3) -> bool:
	var to := c.global_transform.affine_inverse() * other
	for x in [-1.0, 1.0]:
		for z in [-1.0, 0.0, 1.0]:
			var p := to * Vector3(x * half.x, 0.0, z * half.z)
			if absf(p.x) < c.size.x * 0.45 and absf(p.z) < c.size.z * 0.46:
				return true
	return false

## Alle Autos von der Straße nehmen und eines auf die nächste Spur an dieser Stelle setzen
func _lone_car(at: Vector2, ahead: Vector2) -> Driver:
	Passerby.viewer = main.player.position  # sonst hält der Verkehr die Stelle noch für weit weg und räumt sie
	for d in Traffic.cars:
		d.leave()
	var spot := Traffic.lane_near(at, ahead, 9.0)
	var d: Driver = Traffic.cars[0]
	d.enter(spot[0], spot[1])
	return d

func _car_stops_for_people() -> void:
	var player: Player = main.player
	var from := Vector2(60, -186)  # Karlstraße
	var hidden := _hide_people(Terrain.on(from.x, from.y), 160.0)
	player.position = Terrain.on(from.x, from.y - 12.0, 0.1)
	await ticks(10)
	var d := _lone_car(from, Vector2.RIGHT)
	var ahead := d.path(26.0)
	player.position = Terrain.on(ahead.x, ahead.y, 0.05)
	await ticks(420)
	var gap := d.distance_to(player.position)
	check("Auto hält vor der Spielfigur", d.speed == 0.0 and gap > 0.6 and gap < 4.0 and Crowd.flat(player.position).distance_to(ahead) < 0.05, "%.1f m davor" % gap)
	player.position = Terrain.on(ahead.x, ahead.y - 14.0, 0.1)
	var at := d.here
	await ticks(180)
	check("Auto fährt weiter, wenn der Weg frei ist", d.here.distance_to(at) > 4.0, "%.1f m in drei Sekunden" % d.here.distance_to(at))
	d = _lone_car(from, Vector2.RIGHT)
	ahead = d.path(24.0)
	var who: Passerby = Crowd.people.filter(func(p): return p is not Walker and p.leader == null and p.mates.is_empty())[0]
	who.away = false
	who.stand(ahead, Vector2.UP)
	who.wait(60.0)
	var inside := false
	for i in 420:
		await ticks(1)
		inside = inside or _overlap(d, who.global_transform, Vector3.ZERO)
	check("Auto und Passant kommen aneinander vorbei", not inside and (d.here - ahead).dot(Vector2.RIGHT) > 3.0, "Auto %.0f m weiter" % (d.here - ahead).dot(Vector2.RIGHT))
	_show_people(hidden)

## Eine Stelle suchen, an der eine Fahrspur ein Gleis kreuzt, und Bahn und Auto gleichzeitig dort ankommen lassen
func _car_waits_for_tram() -> void:
	var tram: Tram = null
	var id := -1
	var at := Vector2.ZERO
	var s := 0.0
	for t: Tram in main.trams:
		for i in range(60, int(t.curve.get_baked_length()) - 60, 3):
			if t._stops.any(func(stop): return stop > i - 45.0 and stop < i + 26.0):
				continue  # dort hält sie vorher
			var p := Crowd.flat(t.curve.sample_baked(i))
			var way := (Crowd.flat(t.curve.sample_baked(i + 2)) - p).normalized()
			for ahead: Vector2 in [Vector2(-way.y, way.x), Vector2(way.y, -way.x)]:
				var spot := Traffic.lane_near(p - ahead * 22.0, ahead, 4.0)
				if spot.is_empty() or not City.AREA.grow(-150.0).has_point(p):
					continue
				var lane := Traffic.lanes[spot[0]]
				var over := func(next: int) -> bool:  # und das ohne Umweg, damit beide gleichzeitig ankommen
					var points := Traffic.lanes[next].points
					for k in points.size():
						if points[k].distance_to(p) < 1.5:
							return lane.length - spot[1] + k * Traffic.lanes[next].step < 28.0
					return false
				if lane.length - spot[1] > 12.0 and lane.length - spot[1] < 30.0 and lane.length > 16.0 and Array(lane.next).any(over):
					tram = t
					id = spot[0]
					at = p
					s = i
					break
			if tram:
				break
		if tram:
			break
	if tram == null:
		check("Auto wartet vor der Bahn", false, "keine passende Kreuzung gefunden")
		return
	main.player.position = Terrain.on(at.x, at.y, 40.0)
	main.player.set_physics_process(false)
	await ticks(5)
	var hidden := _hide_people(Terrain.on(at.x, at.y), 90.0)
	for t: Tram in main.trams:
		if t != tram and t.position_of_head().distance_to(Terrain.on(at.x, at.y)) < 160.0:
			t.offset = fposmod(t.offset + 500.0, t.curve.get_baked_length())
	var d: Driver
	var aims := false
	for i in 60:  # wohin es abbiegt, würfelt das Auto. Es soll über das Gleis fahren.
		d = _lone_car(Traffic.lanes[id].points[-6], (Traffic.lanes[id].points[-5] - Traffic.lanes[id].points[-6]).normalized())
		await ticks(2)
		for k in range(8, 40):
			aims = aims or d.path(k).distance_to(at) < 1.5
		if aims:
			break
	tram.offset = s - 22.0
	tram._speed = 8.0
	tram._wait = 0.0
	var close := INF
	var crossed := false
	var waited := false
	_fast(4)
	for i in 1500:
		await ticks(1)
		waited = waited or d.speed < 0.3 and d.here.distance_to(at) < 25.0
		for c in tram.circles():
			close = minf(close, d.distance_to(Terrain.on(c.x, c.y)))
			crossed = crossed or c.distance_to(at) < 3.0
	_fast(1)
	check("Auto wartet vor der Bahn", aims and waited and close > 1.0 and crossed and not (d.visible and d.stood > 12.0), "bei %.0f, %.0f, engster Abstand %.1f m%s%s" % [at.x, -at.y, close - 1.15, "" if waited else ", hält nicht an", "" if aims else ", kein Weg über das Gleis"])
	main.player.set_physics_process(true)
	_show_people(hidden)

## Der Spieler fährt auf ein stehendes Auto auf: Es wird weggeschoben, erholt sich und fährt weiter
func _cars_collide() -> void:
	var player: Player = main.player
	var from := Vector2(60, -186)
	player.position = Terrain.on(from.x, from.y - 12.0, 0.1)
	await ticks(5)
	var hidden := _hide_people(Terrain.on(from.x, from.y), 160.0)
	var d := _lone_car(from, Vector2.RIGHT)
	var back := d.path(-16.0)
	var ahead := (d.here - back).normalized()
	var c: Car = main.cars[0]
	var parked := c.global_transform
	c.wake()
	c.global_transform = Transform3D(Basis(Vector3.UP, atan2(-ahead.x, -ahead.y)), Terrain.on(back.x, back.y, 0.2))
	c.linear_velocity = Vector3.ZERO
	c.angular_velocity = Vector3.ZERO
	player.position = d.global_position + Vector3(d._ahead.x, 0.1, d._ahead.y) * 5.0  # damit es stehen bleibt
	await ticks(60)
	player.position = c.to_global(Vector3(-1.9, 0.1, 0))
	await ticks(2)
	main.toggle_car()
	var at := d.here
	Input.action_press("vor")
	var hit := false
	var top := 0.0
	for i in 200:
		await ticks(1)
		top = maxf(top, d.linear_velocity.length() if d.crashed else 0.0)
		hit = hit or d.crashed
	Input.action_release("vor")
	await shot("7_zusammenstoss")
	Input.action_press("zurueck")
	await ticks(150)
	Input.action_release("zurueck")
	check("Zusammenstoß schiebt das andere Auto an", main.car == c and hit and top > 1.0 and d.global_basis.y.y > 0.7, "mit %.0f km/h angestoßen, %.1f m weiter" % [top * 3.6, d.here.distance_to(at)])
	_fast(4)
	await ticks(900)
	_fast(1)
	check("Angefahrenes Auto fährt weiter", not d.crashed, "steht seit %.0f s bei %.0f, %.0f" % [d.stood, d.here.x, -d.here.y] if d.crashed else "")
	c.linear_velocity = Vector3.ZERO
	await ticks(5)
	if main.car:
		main.toggle_car()
	c.global_transform = parked  # auf der Karlstraße stünde es der Prüfung der Hupe im Weg
	_show_people(hidden)

# ---------------------------------------------------------------- Autos

func _check_cars() -> void:
	_check_car_table()
	_check_car_doors()
	await _check_parking()
	_fast(6)
	await _check_driving()
	await _check_boarding()
	await _check_back_on_road()
	_fast(1)

## Passen die Maße in Car.MODELS zu den Netzen, und liegt der Schwerpunkt tief genug, dass kein Wagen umkippt?
func _check_car_table() -> void:
	var wrong: Array[String] = []
	for id: String in Car.MODELS:
		var m: Dictionary = Car.MODELS[id]
		var parts: Node3D = m.scene.instantiate()
		var body: AABB = parts.get_node("Karosserie").get_aabb()
		if parts.has_node("Scheibe"):
			body = body.merge(parts.get_node("Scheibe").get_aabb())
		var tyre: AABB = parts.get_node("Rad").get_aabb()
		parts.free()
		if absf(body.size.z - m.size.z) > 0.03 or absf(body.end.y - m.size.y) > 0.03 or body.size.x < m.size.x - 0.03 or absf(tyre.size.y / 2.0 - m.wheel) > 0.01:
			wrong.append("%s misst %.2v, Rad %.3f" % [id, Vector3(body.size.x, body.end.y, body.size.z), tyre.size.y / 2.0])
		if m.track / m.sway < 1.24 * maxf(m.grip[0], m.grip[1]):
			wrong.append("%s kann kippen" % id)
	check("Automodelle passen zur Tabelle", wrong.is_empty(), ", ".join(wrong) if wrong else "%d Modelle" % Car.MODELS.size())

## An jedem Modell ist auf beiden Seiten eine Tür abgetrennt, mit Fenster, wo es ein Dach gibt. Ihre Ecken tragen das
## Scharnier aus Car.MODELS in UV2, und sie sitzt vor dem Platz, zu dem sie gehört
func _check_car_doors() -> void:
	var wrong: Array[String] = []
	for id: String in Car.MODELS:
		var m: Dictionary = Car.MODELS[id]
		var parts: Node3D = m.scene.instantiate()
		var mesh: Mesh = parts.get_node("Karosserie").mesh
		parts.free()
		var low := Vector3.INF
		var high := -Vector3.INF
		var sides := {}
		var hinged := true
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			if arrays[Mesh.ARRAY_TEX_UV2] == null:
				continue
			for n in arrays[Mesh.ARRAY_VERTEX].size():
				var mark: Vector2 = arrays[Mesh.ARRAY_TEX_UV2][n]
				if mark.x > 0.5:
					var v: Vector3 = arrays[Mesh.ARRAY_VERTEX][n]
					sides[signf(v.x)] = true
					hinged = hinged and mark.distance_to(Vector2(m.door.x, m.door.y)) < 0.001
					low = low.min(v)
					high = high.max(v)
		var seat: Vector3 = m.get("back", m.seat)
		var tall: float = m.cabin[0] if "open" in m else m.size.y - 0.25
		if sides.size() < 2 or not hinged or absf(low.z - m.door.y) > 0.02 or absf(high.z - m.door.z) > 0.02 or low.y > m.wheel + 0.05 or high.y < tall \
				or seat.z < low.z or seat.z > high.z:
			wrong.append("%s längs %.2f bis %.2f, Höhe %.2f bis %.2f, %d Seiten%s" % [id, low.z, high.z, low.y, high.y, sides.size(), "" if hinged else ", anderes Scharnier"])
	check("An jedem Automodell sind zwei Türen abgetrennt", wrong.is_empty(), "; ".join(wrong) if wrong else "%d Modelle" % Car.MODELS.size())

func _check_parking() -> void:
	var kinds := {}
	var touching: Array[String] = []
	await ticks(1)  # der Raum lässt sich nur im Physiktakt abfragen
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for c: Car in main.cars:
		kinds[c.model] = kinds.get(c.model, 0) + 1
		for box: AABB in Car.boxes(c.model):
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = BoxShape3D.new()
			query.shape.size = box.size
			query.transform = c.global_transform * Transform3D(Basis(), box.get_center())
			query.exclude = [c.get_rid()]
			for hit in space.intersect_shape(query):
				if hit.collider is Car or hit.collider is StaticBody3D and hit.collider is not AnimatableBody3D:  # Bahnen fahren weiter
					touching.append("%s bei %.0f, %.0f" % [c.model, c.position.x, -c.position.z])
		if _walled_in(c.position):
			touching.append("%s im Haus bei %.0f, %.0f" % [c.model, c.position.x, -c.position.z])
	check("Verschiedene Autos geparkt", kinds.size() >= 5, "%d Autos: %s" % [main.cars.size(), str(kinds).trim_prefix("{ ").trim_suffix(" }").replace("\"", "")])
	check("Geparkte Autos stehen frei", touching.is_empty(), ", ".join(touching))

## Alle Modelle nebeneinander auf einer Platte hoch über der Stadt: stehen, anfahren, lenken, bremsen, aufrichten
func _check_driving() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(900, 2, 900)
	ground.add_child(shape)
	ground.position.y = 299.0
	main.add_child(ground)
	var row: Array[Car] = []
	for id: String in Car.MODELS:
		var c := Car.new()
		c.model = id
		c.position = Vector3(row.size() * 45.0 - 180.0, 300.05, 200)
		main.add_child(c)
		row.append(c)
	var names := func(bad: Array) -> String: return ", ".join(bad.map(func(c: Car): return c.model))
	await ticks(110)
	var bad := row.filter(func(c: Car): return not c.stands() or c.global_basis.y.y < 0.9995 or absf(c.position.y - 300.0) > 0.08 or not c.freeze)
	check("Jedes Auto steht ruhig auf vier Rädern", bad.is_empty(), names.call(bad))
	main.player.set_physics_process(false)  # sonst läuft die Figur mit denselben Tasten los
	for c in row:
		c.driven = true
		c.wake()
	Input.action_press("vor")
	await ticks(150)
	var speeds := row.map(func(c: Car): return c.forward_speed() * 3.6)
	check("Jedes Auto fährt an", speeds.min() > 30.0, "nach 2,5 s %.0f bis %.0f km/h" % [speeds.min(), speeds.max()])
	var turned := []
	var upright := 1.0
	for key in ["links", "rechts"]:
		var before := row.map(func(c: Car): return c.global_rotation.y)
		Input.action_press(key)
		for i in 60:
			await ticks(1)
			for c in row:
				upright = minf(upright, c.global_basis.y.y)
		Input.action_release(key)
		for i in row.size():
			turned.append(wrapf(row[i].global_rotation.y - before[i], -PI, PI) * (1.0 if key == "links" else -1.0))
	check("Jedes Auto lenkt", turned.min() > 0.25, "in einer Sekunde %.0f bis %.0f°" % [rad_to_deg(turned.min()), rad_to_deg(turned.max())])
	Input.action_release("vor")
	Input.action_press("zurueck")
	var stopped := {}  # nach so vielen Takten
	for i in 240:
		await ticks(1)
		for c in row:
			upright = minf(upright, c.global_basis.y.y)
			if c not in stopped and c.forward_speed() < 0.8:
				stopped[c] = i + 1
		if stopped.size() == row.size():
			break
	Input.action_release("zurueck")
	bad = row.filter(func(c: Car): return c not in stopped)
	check("Jedes Auto bremst", bad.is_empty(), names.call(bad) if bad else "steht nach %.1f bis %.1f s" % [stopped.values().min() / 60.0, stopped.values().max() / 60.0])
	check("Kein Auto kippt um", upright > 0.97, "größte Neigung %.0f°" % rad_to_deg(acos(upright)))
	for c in row:
		c.linear_velocity = Vector3.ZERO
		c.angular_velocity = Vector3.ZERO
		c.global_transform = Transform3D(Basis(Vector3.BACK, PI), c.position + Vector3.UP * (c.size.y + 0.2))
	await ticks(150)
	bad = row.filter(func(c: Car): return not c.stands() or c.global_basis.y.y < 0.99)
	check("Jedes Auto richtet sich wieder auf", bad.is_empty(), names.call(bad))
	main.player.set_physics_process(true)
	for c in row:
		c.free()
	ground.free()

## Bei jedem Modell einsteigen und wieder aussteigen, danach die Ausstiege aller geparkten Autos prüfen
func _check_boarding() -> void:
	var player: Player = main.player
	var bad: Array[String] = []
	for id: String in Car.MODELS:
		var c: Car = main.cars.filter(func(x: Car): return x.model == id)[-1]
		var door := c.to_global(Vector3(-c.size.x / 2 - 0.8, 0, 0))
		player.position = Terrain.on(door.x, door.z, 0.05)
		await ticks(8)
		var hidden := _hide_people(player.position, 12.0)  # wer an der Tür steht, gehört nicht zu dieser Prüfung
		main.toggle_car()
		var inside: bool = main.car == c and not player.visible and player.figure.is_visible_in_tree() == c.spec.has("seat")
		await ticks(20)
		main.toggle_car()
		await ticks(20)
		if not inside or main.car or not player.visible or not player.is_on_floor() or not player.figure.is_visible_in_tree() or player.figure.global_position.distance_to(player.global_position) > 0.01 or c.distance_to(player.position) > 1.8 or _walled_in(player.position):
			bad.append(id)
		_show_people(hidden)
	check("Bei jedem Modell ein- und aussteigen", bad.is_empty(), ", ".join(bad))
	bad.clear()
	for c: Car in main.cars:
		main.car = c
		var p: Vector3 = main._exit_spot()
		main.car = null
		if p.y > c.position.y + 1.0 or _walled_in(p):
			bad.append("%s bei %.0f, %.0f" % [c.model, c.position.x, -c.position.z])
	check("Neben jedem geparkten Auto ist Platz", bad.is_empty(), ", ".join(bad))

## Taste R im Auto: Von diesen Stellen kam man einmal nicht mehr weg. Danach muss der Wagen in Fahrtrichtung auf einer Fahrspur
## stehen und losfahren können. Die Taste kommt wie im Spiel zwischen zwei Takten an, deshalb hier kein flush_buffered_events:
## Nur so fällt auf, wenn die Physik den Wagen gleich wieder zurücksetzt.
func _check_back_on_road() -> void:
	var c: Car = main.cars.filter(func(x: Car): return x.model == "kompakt")[0]
	var home := c.global_transform
	main.player.position = c.to_global(Vector3(-c.size.x / 2 - 0.8, 0, 0))
	await ticks(8)
	main.toggle_car()
	var bad: Array[String] = []
	for from: Vector2 in [Vector2(-789, 944), Vector2(402, 699), Vector2(-250, 239), Vector2(-979, 628)]:  # zwei Kanäle, Königsplatz, Kartenrand
		c.global_transform = Transform3D(Basis(), Terrain.on(from.x, from.y, 0.3))
		c.force_update_transform()
		c.linear_velocity = Vector3.ZERO
		await ticks(90)
		for down: bool in [true, false]:
			var event := InputEventKey.new()
			event.physical_keycode = KEY_R
			event.pressed = down
			Input.parse_input_event(event)
			await get_tree().process_frame
		await ticks(60)
		var at := Crowd.flat(c.global_position)
		var on_lane := not Traffic.lane_near(at, -Crowd.flat(c.global_basis.z).normalized(), 2.5).is_empty()  # kennt nur jeden zweiten Punkt
		var stands := c.stands() and Quays.depth(at) < 0.0
		Input.action_press("vor")
		await ticks(90)
		Input.action_release("vor")
		if not on_lane or not stands or at.distance_to(Crowd.flat(c.global_position)) < 3.0:
			bad.append("von %.0f, %.0f nach %.0f, %.0f, dann %.1f m gefahren" % [from.x, -from.y, at.x, -at.y, at.distance_to(Crowd.flat(c.global_position))])
	check("Mit R steht ein festgefahrenes Auto wieder auf der Straße", bad.is_empty(), "; ".join(bad))
	c.linear_velocity = Vector3.ZERO
	main.toggle_car()
	c.global_transform = home
	c.force_update_transform()
	await ticks(20)

## Liegt über dieser Stelle ein Dach? Dann steckt sie in einem Haus.
func _walled_in(place: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(place + Vector3.UP * 60.0, place + Vector3.UP * 2.5, 1)
	return not main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

## Alle Automodelle auf dem Rathausplatz von vorn, von der Seite und von hinten, fünf auf einem Bogen: --fotos --autos
func _car_sheets(camera: Camera3D) -> void:
	main.crowd.hide()
	main.player.hide()
	await ticks(100)  # bis die Autos stehen
	camera.fov = 34.0
	camera.global_position = Terrain.on(-44.5, 12.5, 1.75)
	var place := Terrain.on(-37, 11)
	camera.look_at(place + Vector3.UP * 0.72)
	var sheet: Image
	var id := 0
	for model: String in Car.MODELS:
		if id % 5 == 0:
			sheet = Image.create(1920, 360 * mini(5, Car.MODELS.size() - id), false, Image.FORMAT_RGB8)
		var c: Car = main.cars.filter(func(x: Car): return x.model == model)[0]
		for view in 3:
			c.global_transform = Transform3D(Basis(Vector3.UP, PI / 2 + [0.62, -PI / 2, PI - 0.62][view]), place)
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			image.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(image, Rect2i(0, 0, 640, 360), Vector2i(view * 640, id % 5 * 360))
		c.global_position += Vector3.UP * 500.0
		id += 1
		if id % 5 == 0 or id == Car.MODELS.size():
			sheet.save_png("%s/autos_%d.png" % [folder, ceili(id / 5.0)])
