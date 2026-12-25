extends Node
## Spielt sich selbst durch und meldet das Ergebnis: godot --path . -- --test
## Vergleichsbilder von festen Standpunkten: godot --path . -- --fotos
## Bilder von anderen Stellen: --fotos --blick=Ost,Höhe,Nord,Ost,Höhe,Nord (Kamera, dann Ziel, mehrere mit ; trennen)
## Alle Automodelle auf zwei Bögen: --fotos --autos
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
	if "--autos" in OS.get_cmdline_user_args():
		await _car_sheets(rig.camera)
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
	if "--nur-verkehr" in OS.get_cmdline_user_args():
		await _check_traffic()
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
	var moving: Array = main.trams.map(func(t: Tram): return t.offset)
	await ticks(180)
	var rolled: int = range(moving.size()).filter(func(i): return absf(main.trams[i].offset - moving[i]) > 1.0).size()
	check("Straßenbahnen fahren", rolled > moving.size() / 2, "%d von %d" % [rolled, moving.size()])
	await _people_block()
	await _car_among_people()
	await _people_in_traffic()
	await _people_on_track()
	await _check_traffic()
	await _check_cars()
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

## Leute im Umkreis ausblenden, damit eine Prüfung nicht vom Zufall abhängt
func _hide_people(at: Vector3, room: float) -> Array:
	var hidden := Crowd.people.filter(func(p: Passerby): return p.visible and p.position.distance_to(at) < room)
	for p: Passerby in hidden:
		p.away = true
	return hidden

func _show_people(hidden: Array) -> void:
	for p: Passerby in hidden:
		p.away = false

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
	await ticks(600)
	_fast(1)
	check("Passant geht um die Spielfigur herum", who.here.x < at.x - 2.0 and player.position.distance_to(from) < 0.02, "Spielfigur %.3f m verschoben, Passant %.1f m weiter" % [player.position.distance_to(from), at.x + 5.0 - who.here.x])
	player.position = who.position + Vector3(0.05, 2.2, 0.0)
	await ticks(90)
	check("Niemand steht jemandem auf dem Kopf", player.is_on_floor() and _above_ground(player) < 0.2, "%.2f m" % _above_ground(player))
	_show_people(hidden)

## Ein Auto fährt mitten durch eine Gruppe: Alle weichen aus, das Auto bleibt nicht hängen
func _car_among_people() -> void:
	var car: Car = main.cars[0]
	car.wake()
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), Terrain.on(-58, 5, 0.3))  # Blick nach Osten
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	main.player.position = car.to_global(Vector3(-1.9, 0, 0))
	await ticks(40)
	main.toggle_car()
	var hidden := _hide_people(car.global_position, 90.0)
	var group: Array = Crowd.people.slice(0, 7)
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
	var near: Array = main.trams.filter(func(t: Tram): return t.position_of_head().distance_to(main.player.position) < 260.0)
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
				if space.intersect_shape(query, 4).any(func(hit): return hit.collider is StaticBody3D and hit.collider is not AnimatableBody3D or hit.collider is Car and hit.collider is not Driver):
					tight[Vector2i(at.x / 10.0, -at.y / 10.0) * 10] = true
	check("Fahrspuren sind frei", tight.size() < 4, "eng bei " + str(tight.keys()) if tight else "")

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
				var over := func(next: int) -> bool: return Array(Traffic.lanes[next].points).any(func(q): return q.distance_to(p) < 1.5)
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
	_show_people(hidden)

# ---------------------------------------------------------------- Autos

func _check_cars() -> void:
	_check_car_table()
	await _check_parking()
	_fast(6)
	await _check_driving()
	await _check_boarding()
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
