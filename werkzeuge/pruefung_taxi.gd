extends RefCounted
## Prüfungen des Taxis: godot --path . -- --test --nur-taxi
## Abnahmekriterien: production/epics/datschiburg/story-002-taxi-ohne-navi.md
## Gefahren wird nicht: Das Taxi wird auf die Fahrspur gestellt, wo es halten soll.

const CELL := 40.0

var test: Node
var main: Node
var taxi: Taxi
var cab: Car
var _lanes := {}  # Feld -> [Punkt, Richtung] auf den Fahrspuren, selbst gelesen und nicht aus Traffic
var _open := {}   # ebenso, aber nur Spuren, die man vom Start aus den Anschlüssen nach erreicht
var _count := Vector2i.ZERO  # erreichte und alle Spuren

func run(node: Node) -> void:
	test = node
	main = test.main
	taxi = main.taxi
	cab = main.cars[0]
	var mode := taxi.process_mode
	taxi.process_mode = Node.PROCESS_MODE_INHERIT
	taxi.rng.seed = 1524  # fester Start nur hier, im Spiel würfelt Taxi.setup
	await _home()
	_read_lanes()
	_check_start()
	_check_chance()
	await _check_door_picture()
	_check_places()
	_check_order_of_places()
	_check_roof()
	await _check_boarding()
	await _check_asking()
	await _check_arrival()
	await _check_street()
	await _check_drive_off()
	await _check_tram_behind()
	await _check_left_side()
	await _check_passing()
	await _check_left_behind()
	taxi.process_mode = mode

func check(label: String, ok: bool, info := "") -> void:
	test.check(label, ok, info)

# ---------------------------------------------------------------- Start und Ziele

## Figur und erstes Auto dorthin, wo das Spiel beginnt: Im vollen Lauf stehen sie nach den anderen Prüfungen irgendwo
func _home() -> void:
	test.get_tree().paused = false
	main.set_process(true)
	main.camera_rig.set_physics_process(true)
	main.player.set_physics_process(true)
	if main.car:
		main.car.linear_velocity = Vector3.ZERO
		main.toggle_car()
	main.player.position = Terrain.on(-37, 13, 0.1)
	main.camera_rig.yaw = -PI / 2 + 0.14
	cab.wake()
	cab.global_transform = main._parked(Vector2(-27, 21), -78.0, cab.size.z)
	cab.linear_velocity = Vector3.ZERO
	cab.angular_velocity = Vector3.ZERO
	await test.ticks(60)

func _check_start() -> void:
	var away: float = cab.global_position.distance_to(main.player.global_position)
	var nearest: bool = main.cars.all(func(c: Car): return c == cab or c.global_position.distance_to(main.player.global_position) > away)
	check("Zu Beginn steht neben der Figur ein Taxi", cab.model == "taxi" and nearest and away < 15.0, "%s, %.1f m" % [cab.model, away])

## Im Spiel würfelt jede Partie neu: Zwei frisch eingerichtete Taxis führen nicht zu denselben Zielen
func _check_chance() -> void:
	var from := Crowd.flat(cab.global_position)
	var games := []
	for i in 2:
		var other := Taxi.new()
		other.setup(main)
		other.rides = Taxi.FIRST_RIDES
		games.append(range(8).map(func(_n: int): return other.choose(from).name))
		other.free()
	check("Jede Partie bekommt andere Ziele", games[0] != games[1], "%s und %s" % [games[0][0], games[1][0]])

## Die Türen gehen auch im Bild auf, nicht nur in Car.doors: dieselbe Ansicht zweimal geschlossen, offen, wieder zu
func _check_door_picture() -> void:
	test.get_tree().paused = true
	for side: float in [1.0, -1.0]:
		var from := cab.to_global(Vector3(side * 4.2, 1.5, 0.6))
		var at := cab.to_global(Vector3(side * 0.9, 0.8, 0.6))
		var shut := await _picture(from, at)
		var calm := _differs(shut, await _picture(from, at))
		cab.open_door(side, 1.0)
		var opened := _differs(shut, await _picture(from, at))
		cab.open_door(side, 0.0)
		var after := _differs(shut, await _picture(from, at))
		check("Die %s hintere Tür geht auch im Bild auf und wieder zu" % ("rechte" if side > 0.0 else "linke"), opened > 0.03 and calm < 0.005 and after < 0.005,
			"offen %.1f Prozent des Bildes anders, wieder zu %.1f" % [opened * 100.0, after * 100.0])
	test.get_tree().paused = false

## Was eine eigene Kamera sieht, verkleinert zum Vergleichen
func _picture(from: Vector3, at: Vector3) -> Image:
	var camera := _camera(from, at)
	await _frames(3)
	await RenderingServer.frame_post_draw
	var picture: Image = test.get_viewport().get_texture().get_image()
	main.camera_rig.camera.make_current()
	camera.queue_free()
	picture.resize(160, 90, Image.INTERPOLATE_BILINEAR)
	return picture

## Anteil der Bildpunkte, die sichtbar anders sind
func _differs(a: Image, b: Image) -> float:
	var count := 0
	for x in a.get_width():
		for y in a.get_height():
			var gap := a.get_pixel(x, y) - b.get_pixel(x, y)
			count += int(maxf(absf(gap.r), maxf(absf(gap.g), absf(gap.b))) > 0.04)
	return count / float(a.get_width() * a.get_height())

func _check_places() -> void:
	var lost := taxi.places.filter(func(place: Dictionary): return _on_lane(place.spots, func(p: Vector2): return Taxi.reached(place, p)).is_empty())
	var buildings := taxi.places.filter(func(p: Dictionary): return p.building).size()
	check("Jedes mögliche Ziel ist mit dem Auto erreichbar", lost.is_empty() and buildings == Taxi.BUILDINGS.size() and taxi.places.size() > 150,
		"%d Bauten, %d Straßen und Plätze, vom Start aus %d von %d Spuren%s" % [buildings, taxi.places.size() - buildings, _count.x, _count.y,
			", unerreichbar: " + ", ".join(lost.map(func(p: Dictionary): return p.name)) if lost else ""])
	var stand := Vector2(-792, 318)  # hier warten am Bahnhof die Taxis, siehe CAR_WISHES in main.gd
	var station: Dictionary = taxi.places.filter(func(p: Dictionary): return p.name == "Hauptbahnhof")[0]
	check("Am Taxistand ist man am Hauptbahnhof", Taxi.reached(station, stand), "%.0f m vor dem Vorplatz" % stand.distance_to(Taxi.nearest(station, stand)))

func _check_order_of_places() -> void:
	var from := Crowd.flat(cab.global_position)
	var early := []
	var late := []
	for i in 600:
		taxi.rides = i % Taxi.FIRST_RIDES if i < 300 else Taxi.FIRST_RIDES
		(early if i < 300 else late).append(taxi.choose(from))
	taxi.rides = 0
	taxi.rng.seed = 1515
	var lanes := late.filter(func(p: Dictionary): return p.name.to_lower().contains("gass") or p.name.contains("gäßchen")).size()
	var far := (early + late).all(func(p: Dictionary): return from.distance_to(Taxi.nearest(p, from)) > Taxi.AT_LEAST)
	check("Die ersten Fahrten führen zu Bauten, später auch auf Straßen und Gassen",
		early.all(func(p: Dictionary): return p.building) and late.any(func(p: Dictionary): return not p.building) and lanes > 0 and far,
		"nach %d Fahrten %d von 300 in Gassen" % [Taxi.FIRST_RIDES, lanes])

## Auch der Größte sitzt hinten unter dem Dach, mit jeder Frisur und Mütze
func _check_roof() -> void:
	var folk := Figure.people()
	var tall := _tallest()
	var hull := _hull()
	var over := -INF
	var tops: Dictionary = folk[tall].oben
	for top: String in tops:
		for head: String in tops[top].koepfe:
			var look := {body = tall, parts = ["kopf_" + head, "oben_" + top, "unten_" + tops[top].unten[0]], skin = "c89a80", hair = "404040", top = "404040", pants = "404040"}
			var mesh := Figure.still(test, look, "Sitting_Idle")
			for i in mesh.get_surface_count():
				for v: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					var p: Vector3 = cab.spec.back + v * Car.SEATED
					if p.y > 1.1:
						var hit := hull.intersect_ray(Vector3(p.x, 4.0, p.z), Vector3.DOWN)
						over = maxf(over, p.y - hit.position.y if hit else INF)
	check("Auch der Größte sitzt unter dem Dach", over < -0.02 and over > -0.5, "%s, %.1f cm Luft" % [tall, over * -100.0])

func _tallest() -> String:
	var folk := Figure.people()
	return folk.keys().reduce(func(a: String, b: String): return b if folk[b].groesse > folk[a].groesse else a)

## Die Karosserie mit geschlossenen Türen, zum Treffen mit Strahlen
func _hull() -> TriangleMesh:
	var body: Node = Car.MODELS.taxi.scene.instantiate()
	var hull := TriangleMesh.new()
	hull.create_from_faces((body.find_child("Karosserie", true, false) as MeshInstance3D).mesh.get_faces())
	body.free()
	return hull

# ---------------------------------------------------------------- Zusehen

## Jeden Takt hinsehen, bis das Ein- oder Aussteigen durch ist. Alle Stellen zählen vom Taxi aus.
##   widest   so weit gingen die Türen rechts und links auf (0 bis 1)
##   through  [Tür, Stelle längs] jedes Mal, wenn sein Becken durch die Seitenwand ging
##   near     so nah kam ihm eine Tür, die sich gerade bewegte (m)
##   passing  so nah kam ein Passant der offenen Tür oder ihm, solange er draußen war (m)
##   above    so weit ragte sein Kopf über das Dach (m, unter null: darunter)
##   step     so weit rückte sein Becken höchstens in einem Takt, auch beim letzten Schritt auf den Platz (m)
##   shown    er war die ganze Zeit zu sehen
##   moves    diese Bewegungen liefen dabei
##   quiet    solange er unterwegs war, stand kein neuer Auftrag da
func _watch(running: Taxi.State, picture := "") -> Dictionary:
	var seen := {widest = Vector2.ZERO, through = [], near = INF, passing = INF, above = -INF, step = 0.0, shown = true, moves = {}, quiet = true, ticks = 0}
	if taxi.state != running:
		return seen
	var figure := taxi.rider.figure
	var skeleton: Skeleton3D = figure.find_children("*", "Skeleton3D", true, false)[0]
	var hips := skeleton.find_bone("pelvis")
	var door: Vector3 = cab.spec.door
	var hull := _hull()
	var last := _bone(skeleton, hips)
	var inside := absf(last.x) < cab.size.x / 2.0
	while taxi.state == running and seen.ticks < 900:
		await test.ticks(1)
		seen.ticks += 1
		seen.widest = seen.widest.max(cab.doors)
		var at := _bone(skeleton, hips)
		seen.step = maxf(seen.step, at.distance_to(last))
		last = at
		seen.shown = seen.shown and figure.is_visible_in_tree()
		if taxi.state != running:
			break
		seen.moves[figure.animation.current_animation] = true
		var open := maxf(cab.doors.x, cab.doors.y)
		if (absf(at.x) < cab.size.x / 2.0) != inside:
			inside = not inside
			seen.through.append([open, at.z])
			if picture:
				var side_seen := signf(at.x)
				await _still(cab.to_global(Vector3(side_seen * 3.3, 1.7, 2.7)), cab.to_global(Vector3(side_seen * 0.7, 0.8, 0.6)), picture)
				last = _bone(skeleton, hips)  # dabei vergeht noch ein Takt
		var side := 1.0 if cab.doors.x > 0.0 else -1.0
		var from := Vector2(side * door.x, door.y)
		var to := from + Vector2(side * sin(open * Car.DOOR_ANGLE), cos(open * Car.DOOR_ANGLE)) * (door.z - door.y)
		for who in Crowd.near(Crowd.flat(cab.global_position), 5.0, taxi.rider):
			var spot := cab.to_local(who.position)
			var flat := Vector2(spot.x, spot.z)
			if open > 0.0:
				seen.passing = minf(seen.passing, flat.distance_to(Geometry2D.get_closest_point_to_segment(flat, from, to)))
			if not inside:
				seen.passing = minf(seen.passing, flat.distance_to(Vector2(at.x, at.z)))
		if open > 0.0 and open < 1.0:
			for i in skeleton.get_bone_count():
				var p := _bone(skeleton, i)
				if p.y > 0.25 and p.y < 1.35:
					var flat := Vector2(p.x, p.z)
					seen.near = minf(seen.near, flat.distance_to(Geometry2D.get_closest_point_to_segment(flat, from, to)))
		if seen.ticks % 3 == 0:
			seen.above = maxf(seen.above, _over_roof(hull, figure, skeleton))
		if running == Taxi.State.BOARDING and main.hud._order.text != "":
			seen.quiet = false
	return seen

## Alles zu sehen und nirgends ein Sprung? Beim Aufstehen sind es gut 3 cm je Takt, mit 5 wäre er 3 m/s schnell
func _is_smooth(seen: Dictionary, moves: Array) -> bool:
	return seen.shown and seen.step > 0.0 and seen.step < 0.05 and moves.all(func(id: String): return id in seen.moves)

func _smoothness(seen: Dictionary) -> String:
	return "höchstens %.1f cm je Takt, %s" % [seen.step * 100.0, ", ".join(seen.moves.keys())]

## Sitzt er richtig auf der Rückbank, side 1 ist rechts?
func _sits(side: float) -> bool:
	var figure := taxi.rider.figure
	var back: Vector3 = cab.spec.back
	return figure.get_parent() == cab and figure.is_visible_in_tree() and figure.position.is_equal_approx(Vector3(side * back.x, back.y, back.z)) \
		and figure.rotation.is_zero_approx() and is_equal_approx(figure.scale.x, Car.SEATED) and figure.animation.current_animation == "Sitting_Idle"

func _bone(skeleton: Skeleton3D, bone: int) -> Vector3:
	return cab.to_local(skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin)

## So weit ragt der Kopf gerade über das Dach, von oben gesehen
func _over_roof(hull: TriangleMesh, figure: Figure, skeleton: Skeleton3D) -> float:
	var over := -INF
	skeleton.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)  # sonst bäckt er die Haltung vom letzten Bild
	for part: MeshInstance3D in figure.find_children("kopf_*", "MeshInstance3D", true, false):
		var mesh := part.bake_mesh_from_current_skeleton_pose()
		for i in mesh.get_surface_count():
			for v: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var p := cab.to_local(part.global_transform * v)
				if p.y > 1.0:
					var hit := hull.intersect_ray(Vector3(p.x, 4.0, p.z), Vector3.DOWN)
					if hit and hit.position.y > 1.2:
						over = maxf(over, p.y - hit.position.y)
	return over

## Ein Bild bei angehaltenem Spiel, damit der Ablauf derweil nicht weitergeht
func _still(from: Vector3, at: Vector3, id: String) -> void:
	test.get_tree().paused = true
	await _view(from, at, id)
	test.get_tree().paused = false

## Für die schwerste Prüfung steigt der Größte ein, mit seinem höchsten Kopf und so groß wie ein Passant werden kann
func _make_tall(rider: Passerby) -> void:
	var tall := _tallest()
	var body: Node = (load("res://assets/figur/%s.glb" % tall) as PackedScene).instantiate()
	var heads := body.find_children("kopf_*", "MeshInstance3D", true, false)
	var tops: Dictionary = Figure.people()[tall].oben
	var usable := func(head: Node): return tops.keys().any(func(top: String): return String(head.name).trim_prefix("kopf_") in tops[top].koepfe)
	heads = heads.filter(usable)
	heads.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D): return a.mesh.get_aabb().end.y > b.mesh.get_aabb().end.y)
	var head := String(heads[0].name).trim_prefix("kopf_")
	body.free()
	var top: String = tops.keys().filter(func(id: String): return head in tops[id].koepfe)[0]
	rider.figure.free()
	rider.figure = Figure.new()
	rider.add_child(rider.figure)
	rider.figure.setup({body = tall, parts = ["kopf_" + head, "oben_" + top, "unten_" + tops[top].unten[0]], skin = "c89a80", hair = "404040", top = "404040", pants = "404040"})
	rider.figure.scale = Vector3.ONE * 1.03

# ---------------------------------------------------------------- Einsteigen

func _check_boarding() -> void:
	var door := cab.to_global(Vector3(-1.9, 0, 0))
	main.player.position = Terrain.on(door.x, door.z, 0.05)
	await test.ticks(10)
	main.toggle_car()
	var tree: SceneTree = test.get_tree()
	tree.paused = true
	await test.ticks(360)
	var waited := taxi.state == Taxi.State.FREE and taxi.rider == null
	tree.paused = false
	check("Bei angehaltenem Spiel kommt niemand", waited)
	var ticks := await _wait(func(): return taxi.state == Taxi.State.COMING, 10.0)
	var rider := taxi.rider
	if rider == null:
		check("Nach wenigen Sekunden kommt ein Fahrgast", false, "niemand in Sicht")
		return
	_make_tall(rider)
	var from := rider.here
	check("Nach wenigen Sekunden kommt ein Fahrgast", ticks > 60 and ticks < 300 and rider in Crowd.people,
		"nach %.1f s, %.1f m von der Tür" % [ticks / 60.0, from.distance_to(Crowd.flat(cab.global_position))])
	# Die Minikarte vor und nach dem Auftrag: Wagen und Kamera stehen dafür fest. main.gd weckte den Wagen sonst wieder
	main.set_process(false)
	cab.linear_velocity = Vector3.ZERO
	cab.freeze = true
	main.camera_rig.set_physics_process(false)
	var before := await _minimap()
	var walked := await _wait(func(): return rider.here.distance_to(from) > 1.5, 6.0)
	var visible := rider.visible
	ticks = walked + await _wait(func(): return taxi.state == Taxi.State.BOARDING, 15.0)
	await _wait(func(): return cab.doors.x > 0.2, 5.0)
	var held := [cab.doors, rider.figure.position]
	tree.paused = true
	await test.ticks(60)
	var stood: bool = taxi.state == Taxi.State.BOARDING and cab.doors == held[0] and rider.figure.position == held[1]
	tree.paused = false
	check("Im Pausenmenü bleiben Tür und Fahrgast stehen", stood and held[0].x > 0.0 and held[0].x < 1.0, "Tür bei %.0f Prozent" % (held[0].x * 100.0))
	var seen := await _watch(Taxi.State.BOARDING, "taxi_einsteigen")
	var hinge: Vector3 = cab.spec.door  # Scharnier (x, z) und Hinterkante (z)
	check("Die hintere Tür geht auf und wieder zu", seen.widest.x == 1.0 and seen.widest.y == 0.0 and cab.doors == Vector2.ZERO, "bis %.0f Grad" % rad_to_deg(seen.widest.x * Car.DOOR_ANGLE))
	check("Er kommt durch die offene Tür hinein", seen.through.size() == 1 and seen.through[0][0] == 1.0 and seen.through[0][1] > hinge.y and seen.through[0][1] < hinge.z, str(seen.through))
	check("Beim Einsteigen schwenkt die Tür nicht durch ihn hindurch", seen.near > 0.15 and seen.near < INF, "nächster Knochen %.0f cm" % (seen.near * 100.0))
	check("Beim Einsteigen bleibt auch der Größte unter dem Dach", seen.above < 0.0 and seen.above > -0.5, "%.1f cm Luft" % (seen.above * -100.0))
	check("Den Auftrag gibt es erst bei geschlossener Tür", seen.quiet and taxi.state == Taxi.State.RIDING, "%.1f s Einsteigen" % (seen.ticks / 60.0))
	check("Beim Einsteigen setzt er sich sichtbar hin, ohne Sprung", _is_smooth(seen, ["Sitting_Enter", "Sitting_Idle"]), _smoothness(seen))
	check("Er läuft sichtbar zum Taxi und sitzt dann hinten", visible and taxi.state == Taxi.State.RIDING and _sits(1.0) and rider not in Crowd.people and not rider.is_inside_tree(),
		"%.1f s Weg" % (ticks / 60.0))
	if taxi.state != Taxi.State.RIDING:
		main.set_process(true)
		cab.freeze = false
		main.camera_rig.set_physics_process(true)
		return
	var changed := _changed(before, await _minimap())  # zeichnet die Anzeige auch neu
	var said: String = main.hud._speech.text
	var order: String = main.hud._order.text
	check("Er nennt sein Ziel beim Namen", main.hud._speech.visible and said == "„%s, bitte.“" % taxi.target.ask and taxi.target.building, said)
	check("Die Minikarte zeigt nichts vom Ziel", changed == 0, "%d Bildpunkte anders" % changed)
	main.set_process(true)
	cab.freeze = false
	main.camera_rig.set_physics_process(true)
	await test.ticks(30)
	await test.shot("taxi_auftrag")
	await _view(cab.to_global(Vector3(2.7, 1.45, 1.6)), cab.to_global(Vector3(0.3, 0.9, 0.45)), "taxi_fahrgast")
	await test.ticks(300)
	check("Der Auftrag bleibt auf dem Bildschirm", order == "Auftrag: " + taxi.target.name and main.hud._order.text == order and main.hud._order.is_visible_in_tree()
		and not main.hud._speech.visible, main.hud._order.text)

## Ausschnitt des Bildes, den die Minikarte belegt, frisch gezeichnet für denselben Stand des Wagens
func _minimap() -> Image:
	main.hud.update(cab, main.camera_rig.yaw, 0.0, "")
	await _frames(3)
	await RenderingServer.frame_post_draw
	var picture := test.get_viewport().get_texture().get_image()
	return picture.get_region(Rect2i(test.get_viewport().get_final_transform() * main.hud._map.get_global_rect()))

## So viele Bildpunkte im Kreis der Karte sind anders. Die Ecken daneben sind durchsichtig, dahinter lebt die Stadt
func _changed(before: Image, after: Image) -> int:
	var count := 0
	for x in before.get_width():
		for y in before.get_height():
			if (Vector2(x, y) / Vector2(before.get_size()) * 2.0 - Vector2.ONE).length() < 0.93:
				count += int(before.get_pixel(x, y) != after.get_pixel(x, y))
	return count

# ---------------------------------------------------------------- Nach dem Weg fragen

func _check_asking() -> void:
	if taxi.state != Taxi.State.RIDING:
		check("Aus dem stehenden Taxi und zu Fuß kann man fragen", false, "kein Fahrgast im Wagen")
		return
	await _wait(func(): return cab.linear_velocity.length() < 0.3, 5.0)
	if not taxi.can_ask():
		_someone(cab)
		await test.ticks(20)  # bis er sichtbar ist
	await _frames(3)
	var who := taxi._whom()
	var hint: String = main.hud._hint.text
	await _key(KEY_F)
	await test.ticks(90)
	var in_cab := who != null and "[F] Nach dem Weg fragen" in hint and who._showing > 0.0
	check("Aus dem stehenden Taxi kann man fragen", in_cab, hint)
	if who == null:
		return
	var way := Taxi.aim(taxi.target, who.here) - who.here
	var arm := _arm(who)
	var off := rad_to_deg(absf(Vector2(arm.x, arm.z).angle_to(way)))
	var up := rad_to_deg(asin(arm.y / arm.length()))
	var turned := rad_to_deg(absf(Crowd.flat(-who.global_basis.z).angle_to(way)))
	var said: String = main.hud._speech.text
	check("Der Gefragte bleibt stehen, dreht sich zum Ziel und zeigt hin", who.pace.length() < 0.1 and off < 10.0 and up > 0.0 and turned < 30.0,
		"Tempo %.2f, Arm %.0f Grad neben der Luftlinie und %.0f Grad nach oben, Körper %.0f Grad" % [who.pace.length(), off, up, turned])
	check("Er sagt einen kurzen Satz", main.hud._speech.visible and said == "„%s? Da lang.“" % taxi.target.name, said)
	var side := Vector3(-way.y, 0.0, way.x).normalized()
	var chest := who.position + Vector3.UP * 1.25
	var ray := PhysicsRayQueryParameters3D.create(chest, chest + side * 3.6, 1)
	if main.get_world_3d().direct_space_state.intersect_ray(ray):
		side = -side
	await _view(chest + side * 3.0 + Vector3(way.x, 0.0, way.y).normalized() * 1.2 + Vector3.UP * 0.35, chest, "taxi_zeigen")
	await test.ticks(200)
	check("Danach geht es weiter wie vorher", who._showing == 0.0)
	# zu Fuß, mit dem Gamepad
	main.toggle_car()
	await test.ticks(20)
	var other := _someone(cab)
	await test.ticks(20)
	var stand: Vector3 = other.position + (main.player.position - other.position).normalized() * 1.6
	main.player.position = Terrain.on(stand.x, stand.z, 0.05)
	await test.ticks(10)
	await _frames(3)
	who = taxi._whom()
	hint = main.hud._hint.text
	main.hud._speech.text = ""
	await _pad(JOY_BUTTON_X)
	await test.ticks(30)
	check("Zu Fuß ebenso, auch mit dem Gamepad", main.car == null and who != null and "[F] Nach dem Weg fragen" in hint and who._showing > 0.0 and "Da lang" in main.hud._speech.text, hint)
	check("Wer ohnehin länger wartet, bleibt danach stehen", other._pause > 60.0, "noch %.0f s" % other._pause)
	main.player.position = Terrain.on(600, 600, 0.05)
	await test.ticks(5)
	var lonely := Crowd.near(Vector2(600, 600), 6.0).is_empty()
	await _frames(3)
	check("Ohne jemanden in Reichweite steht kein Hinweis da", lonely and "[F]" not in main.hud._hint.text, main.hud._hint.text)
	_door_again()
	await test.ticks(20)
	main.toggle_car()

## Die Figur wieder neben das Taxi stellen
func _door_again() -> void:
	var door := cab.to_global(Vector3(-1.9, 0, 0))
	main.player.position = Terrain.on(door.x, door.z, 0.05)

## Jemand, der neben dem Wagen stehen bleibt
func _someone(beside: Car) -> Passerby:
	var at := Vector2.ZERO
	for side: float in [-1.0, 1.0]:
		at = Crowd.flat(beside.to_global(Vector3(side * (beside.size.x / 2.0 + 1.4), 0, -0.3)))
		if taxi.can_stand(at, beside):
			break
	return _stand_at(at)

func _stand_at(at: Vector2) -> Passerby:
	var p := Passerby.new()
	p.center = at
	p.radius = 4.0
	main.crowd.add(p)
	p.stand(at, Vector2.DOWN)
	p.wait(120.0)
	return p

## Richtung von der rechten Schulter zur Hand
func _arm(who: Passerby) -> Vector3:
	var skeleton: Skeleton3D = who.figure.find_children("*", "Skeleton3D", true, false)[0]
	var at := func(bone: String) -> Vector3: return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
	return at.call("hand_r") - at.call("upperarm_r")

# ---------------------------------------------------------------- Ankommen und zahlen

func _check_arrival() -> void:
	if taxi.state != Taxi.State.RIDING:
		check("Am Ziel steigt er aus und zahlt", false, "kein Fahrgast im Wagen")
		return
	var target := taxi.target
	var pickup := Crowd.flat(cab.global_position)
	var price := taxi.price
	var spot := Taxi.aim(target, pickup)
	# ein Umweg, dann knapp daneben
	await _stop_at(_place(Vector2(-300, 318), func(p: Vector2): return not Taxi.reached(target, p)))
	var near := _place(spot, func(p: Vector2): var gap := p.distance_to(Taxi.nearest(target, p)); return gap > Taxi.AROUND + 4.0 and gap < Taxi.AROUND + 60.0, 160.0)
	await _stop_at(near)
	check("Mehr als 30 m vor dem Bau bleibt er sitzen", not near.is_empty() and taxi.state == Taxi.State.RIDING,
		"%s, %.0f m" % [target.name, near[0].distance_to(Taxi.nearest(target, near[0]))] if near else "keine Stelle gefunden")
	var there := _place(spot, func(p: Vector2): return Taxi.reached(target, p), 160.0)
	_stop_at(there)  # ohne await: beim Aussteigen zusehen
	await _wait(func(): return taxi.state == Taxi.State.ALIGHTING, 8.0)
	var unpaid := taxi.money == 0
	var seen := await _watch(Taxi.State.ALIGHTING, "taxi_aussteigen")
	_check_alighting("Beim Aussteigen", seen, 1.0)
	var rider := taxi.rider
	var gone := rider in Crowd.people and rider.visible and rider.figure.get_parent() == rider and rider.position.distance_to(cab.global_position) < 8.0
	await _frames(3)
	check("Im Umkreis von 30 m steigt er aus und zahlt", taxi.state == Taxi.State.FREE and unpaid and gone and taxi.money == price + Taxi.tip_for(price) and price > 0, target.name)
	check("Das Geld steht auf dem Bildschirm, der Auftrag ist weg",
		main.hud._money.is_visible_in_tree() and main.hud._money.text == Hud.euro(price + Taxi.tip_for(price)) and main.hud._order.text == "" and "zahlt" in main.hud._speech.text, main.hud._speech.text)
	check("Der Preis folgt der Luftlinie, Umwege bringen nichts", price == Taxi.price_for(pickup.distance_to(spot)),
		"%s für %.0f m Luftlinie" % [Hud.euro(price), pickup.distance_to(spot)])

## Zweite Fahrt: eine Straße als Ziel
func _check_street() -> void:
	var ticks := await _wait(func(): return taxi.state == Taxi.State.RIDING, 25.0)
	if taxi.state != Taxi.State.RIDING:
		check("Auf der genannten Straße steigt er aus", false, "kein neuer Fahrgast nach %.0f s" % (ticks / 60.0))
		return
	var target: Dictionary = taxi.places.filter(func(p: Dictionary): return p.name == "Maximilianstraße")[0]
	taxi.target = target
	var money := taxi.money
	var price := taxi.price
	var spot: Vector2 = target.spots[target.spots.size() / 2]
	var beside := _place(spot, func(p: Vector2): var gap := p.distance_to(Taxi.nearest(target, p)); return gap > Taxi.ON_STREET + 6.0 and gap < 80.0)
	await _stop_at(beside)
	check("Neben der Straße bleibt er sitzen", not beside.is_empty() and taxi.state == Taxi.State.RIDING)
	main.traffic.limit = 0  # sonst weichen die beiden vor den Türen einem Auto aus
	for d in Traffic.cars:
		d.leave()
	_stop_at(_place(spot, func(p: Vector2): return Taxi.reached(target, p)))  # ohne await: gleich jemanden vor beide Türen
	var crowded := [1.0, -1.0].map(func(side: float): return _stand_at(taxi._door_at(cab, side)))
	await _wait(func(): return "nicht raus" in main.hud._speech.text, 2.5 + Taxi.HOLD + Taxi.PASSING)
	await test.ticks(80)
	check("Sind beide Türen versperrt, sagt er das und bleibt sitzen", taxi.state == Taxi.State.RIDING and main.hud._speech.visible and "nicht raus" in main.hud._speech.text, main.hud._speech.text)
	for p: Passerby in crowded:
		main.crowd.remove(p)
		p.queue_free()
	await _wait(func(): return taxi.state == Taxi.State.FREE, 15.0)
	main.traffic.limit = Traffic.MOST
	check("Auf der genannten Straße steigt er aus und zahlt", taxi.state == Taxi.State.FREE and taxi.money == money + price + Taxi.tip_for(price) and taxi.rides == 2, Hud.euro(taxi.money))

## Was beim Aussteigen auf dieser Seite gilt, side 1 ist rechts
func _check_alighting(when: String, seen: Dictionary, side: float) -> void:
	var door: Vector3 = cab.spec.door
	var widest: float = seen.widest.x if side > 0.0 else seen.widest.y
	check(when + " geht die Tür auf und wieder zu", widest == 1.0 and seen.widest.x + seen.widest.y == 1.0 and cab.doors == Vector2.ZERO, "%.1f s" % (seen.ticks / 60.0))
	check(when + " kommt er durch die offene Tür heraus", seen.through.size() == 1 and seen.through[0][0] == 1.0 and seen.through[0][1] > door.y and seen.through[0][1] < door.z, str(seen.through))
	check(when + " schwenkt die Tür nicht durch ihn hindurch", seen.near > 0.15 and seen.near < INF, "nächster Knochen %.0f cm" % (seen.near * 100.0))
	check(when + " steht er sichtbar auf, ohne Sprung", _is_smooth(seen, ["Sitting_Exit", "Walk"]), _smoothness(seen))
	check(when + " bleibt er unter dem Dach", seen.above < 0.0 and seen.above > -0.5, "%.1f cm Luft" % (seen.above * -100.0))

## Fährt man während des Ein- oder Aussteigens an, geht die Tür sofort zu und der Rest fällt weg
func _check_drive_off() -> void:
	main.traffic.limit = 0  # sonst steht an der Tür einmal ein Auto
	for d in Traffic.cars:
		d.leave()
	await _wait(func(): return taxi.state == Taxi.State.BOARDING and maxf(cab.doors.x, cab.doors.y) > 0.5, 25.0)
	if taxi.state != Taxi.State.BOARDING:
		check("Fährt man beim Einsteigen an, ist die Tür sofort zu", false, "kein Fahrgast beim Einsteigen")
		return
	cab.linear_velocity = -cab.global_basis.z * 4.0
	await test.ticks(3)
	check("Fährt man beim Einsteigen an, ist die Tür sofort zu und er sitzt", taxi.state == Taxi.State.RIDING and cab.doors == Vector2.ZERO
		and _sits(taxi._side) and main.hud._order.text == "Auftrag: " + taxi.target.name)
	cab.linear_velocity = Vector3.ZERO
	await test.ticks(30)
	var money := taxi.money
	var price := taxi.price
	_arrive_here()
	await _wait(func(): return taxi.state == Taxi.State.ALIGHTING and maxf(cab.doors.x, cab.doors.y) > 0.5, 8.0)
	var was := taxi.state
	cab.linear_velocity = -cab.global_basis.z * 4.0
	await test.ticks(3)
	var rider := taxi.rider
	check("Fährt man beim Aussteigen an, ist die Tür sofort zu, und er steht draußen und zahlt", was == Taxi.State.ALIGHTING and taxi.state == Taxi.State.FREE
		and cab.doors == Vector2.ZERO and taxi.money == money + price + Taxi.tip_for(price) and rider in Crowd.people and rider.figure.get_parent() == rider)
	cab.linear_velocity = Vector3.ZERO

## Wer auf dem Gleis hält, hat bald eine Bahn hinter sich. Weiter kommt sie nicht, also kann man neben dem Taxi einsteigen
func _check_tram_behind() -> void:
	const TRACK := Vector2(-5, -137)
	taxi.closed = true  # erst soll die Bahn dastehen
	cab.global_transform = main._parked(Vector2(-27, 21), -78.0, cab.size.z)  # von der Straße, solange TRACK noch nicht frei ist
	await _stop_at(await _spot(TRACK, 4.0))
	var tram := await _tram_behind()
	var ends := tram != null and tram.way_out(Crowd.flat(cab.global_position)) == Vector2.ZERO
	taxi.closed = false
	await _wait(func(): return taxi.state == Taxi.State.RIDING, 45.0)
	var sits := taxi.state == Taxi.State.RIDING
	_arrive_here()
	await _wait(func(): return taxi.state == Taxi.State.FREE, 15.0)
	check("Auch wenn hinter dem Taxi eine Bahn wartet, steigt jemand ein und wieder aus", ends and sits and taxi.state == Taxi.State.FREE and _waits_behind(tram),
		"Bahn %.1f m dahinter, ihr Weg endet %s, %s" % [_gap(tram), "vor ihm" if ends else "nicht vor ihm", "eingestiegen" if sits else "nicht eingestiegen"])

## Die nächste Bahn auf diesem Gleis kommt mit vollem Tempo heran und hält hinter dem Taxi
func _tram_behind() -> Tram:
	var at := Crowd.flat(cab.global_position)
	var best: Tram
	var least := INF
	for t: Tram in main.trams:
		var s := t.curve.get_closest_offset(Vector3(at.x, 0.0, at.y))
		var behind := fposmod(s - t.offset, t.curve.get_baked_length())
		if Crowd.flat(t._rail(s)).distance_to(at) < 3.0 and behind < least:
			least = behind
			best = t
	if best:
		best.offset = fposmod(best.offset + least - 55.0, best.curve.get_baked_length())
		best._speed = Tram.CRUISE
		best._wait = 0.0
		await _wait(func(): return _waits_behind(best), 30.0)
	return best

## Weiter als 19 m hinter der Mitte des Taxis sähe sie es noch gar nicht
func _waits_behind(tram: Tram) -> bool:
	return tram != null and tram.motion().length() < 0.1 and _gap(tram) < 20.0

func _gap(tram: Tram) -> float:
	return Crowd.flat(tram.position_of_head()).distance_to(Crowd.flat(cab.global_position)) if tram else INF

## Ein Ziel dort, wo das Taxi gerade steht: Er steigt aus, sobald es hält
func _arrive_here() -> void:
	taxi.target = {name = "hier", ask = "Hier", spots = PackedVector2Array([Crowd.flat(cab.global_position)]), building = false}

## Steht rechts etwas, steigt er links ein. Am Ziel ist rechts wieder frei, dafür rutscht er hinüber
func _check_left_side() -> void:
	cab.global_transform = main._parked(Vector2(-27, 21), -78.0, cab.size.z)
	cab.linear_velocity = Vector3.ZERO
	cab.angular_velocity = Vector3.ZERO
	var post := _stand_at(taxi._door_at(cab, 1.0))
	await _wait(func(): return taxi.state == Taxi.State.COMING, 10.0)
	cab.global_position += cab.global_basis.z * 0.8
	await _wait(func(): return taxi.state == Taxi.State.BOARDING, 25.0)
	var seen := await _watch(Taxi.State.BOARDING)
	check("Ist rechts versperrt, steigt er links ein", taxi.state == Taxi.State.RIDING and _sits(-1.0) and seen.widest.x == 0.0 and seen.widest.y == 1.0 and seen.through.size() == 1
		and seen.through[0][0] == 1.0 and seen.above < 0.0 and _is_smooth(seen, ["Sitting_Enter"]), "Kopf %.1f cm unter dem Dach" % (seen.above * -100.0))
	check("Rollt das Taxi noch zurück, während er kommt, wartet er trotzdem hinter der Tür", seen.near > 0.15 and seen.near < INF, "nächster Knochen %.0f cm" % (seen.near * 100.0))
	main.crowd.remove(post)
	post.queue_free()
	_arrive_here()
	await _wait(func(): return taxi.state == Taxi.State.ALIGHTING, 8.0)
	cab.global_position += cab.global_basis.z * 0.5  # auch jetzt rollt es noch, er darf am Ende nicht zurückspringen
	seen = await _watch(Taxi.State.ALIGHTING)
	check("Am Ziel rutscht er hinüber und steigt rechts aus", taxi.state == Taxi.State.FREE, "%.1f s" % (seen.ticks / 60.0))
	_check_alighting("Nach dem Hinüberrutschen", seen, 1.0)
	main.traffic.limit = Traffic.MOST

## Beim Ein- und beim Aussteigen will jemand genau durch die offene Tür: Er muss einen Bogen machen
func _check_passing() -> void:
	main.traffic.limit = 0
	for state: Taxi.State in [Taxi.State.BOARDING, Taxi.State.ALIGHTING]:
		if state == Taxi.State.ALIGHTING:
			_arrive_here()
		await _wait(func(): return taxi.state == state, 25.0)
		var line := taxi._side * 1.5
		var from := cab.to_global(Vector3(line, 0, 4.0))
		var to := cab.to_global(Vector3(line, 0, -6.0))
		var walker := _stand_at(Crowd.flat(from))
		walker.radius = 20.0
		walker.head_for(Crowd.flat(to))
		var seen := await _watch(state)
		await test.ticks(180)
		var gone := cab.to_local(walker.position).z
		check("Beim %s geht ein Passant um die offene Tür herum" % ("Einsteigen" if state == Taxi.State.BOARDING else "Aussteigen"),
			seen.passing > 0.3 and seen.passing < 3.0 and gone < 0.0, "nie näher als %.0f cm, danach %.1f m weiter" % [seen.passing * 100.0, 4.0 - gone])
		main.crowd.remove(walker)
		walker.queue_free()
	main.traffic.limit = Traffic.MOST

## Rollt das Taxi weiter oder fährt man weg, bevor er eingestiegen ist, bleibt er zurück
func _check_left_behind() -> void:
	for rolling: bool in [true, false]:
		var label := "Rollt das Taxi weiter, steigt er nicht aus der Ferne ein" if rolling else "Fährt man vorher weg, bleibt er ein Passant"
		await _wait(func(): return taxi.state == Taxi.State.COMING, 15.0)
		if taxi.state != Taxi.State.COMING:
			check(label, false, "kein Fahrgast gekommen")
			return
		var rider := taxi.rider
		if rolling:
			cab.global_position -= cab.global_basis.z * 1.5
		else:
			cab.linear_velocity = -cab.global_basis.z * 4.0
		await test.ticks(3)
		check(label, taxi.state == Taxi.State.FREE and rider in Crowd.people and rider.is_inside_tree())
	await test.ticks(30)
	cab.linear_velocity = Vector3.ZERO
	main.toggle_car()

# ---------------------------------------------------------------- Fahrspuren

## Alle Spuren, und davon die, die man von der Spur neben dem Startplatz aus den Anschlüssen nach erreicht (Spalte 4 in
## strassen.json), also ohne zu wenden, gegen die Einbahnstraße zu fahren oder das Gebiet zu verlassen
func _read_lanes() -> void:
	var rows: Array = (load("res://assets/stadt/strassen.json") as JSON).data
	var start := Crowd.flat(cab.global_position)
	var first := 0
	var least := INF
	for n in rows.size():
		for entry: Array in _entries(rows[n][4]):
			_lanes.get_or_add(Vector2i((entry[0] / CELL).floor()), []).append(entry)
			if start.distance_to(entry[0]) < least:
				least = start.distance_to(entry[0])
				first = n
	var seen := {first: true}
	var todo := [first]
	while todo:
		for next: float in rows[todo.pop_back()][3]:
			if int(next) not in seen:
				seen[int(next)] = true
				todo.append(int(next))
	for n: int in seen:
		for entry: Array in _entries(rows[n][4]):
			_open.get_or_add(Vector2i((entry[0] / CELL).floor()), []).append(entry)
	_count = Vector2i(seen.size(), rows.size())

## [Punkt, Richtung] je Punkt einer Spur
func _entries(p: Array) -> Array:
	var found := []
	for i in range(0, p.size() - 2, 2):
		var at := Vector2(p[i], -p[i + 1])
		found.append([at, (Vector2(p[i + 2], -p[i + 3]) - at).normalized()])
	return found

## Stellen auf erreichbaren Spuren rund um die Punkte, für die fits gilt: die erste genügt
func _on_lane(spots: PackedVector2Array, fits: Callable) -> Array:
	for s in spots:
		var cell := Vector2i((s / CELL).floor())
		for x in range(cell.x - 2, cell.x + 3):
			for y in range(cell.y - 2, cell.y + 3):
				for entry: Array in _open.get(Vector2i(x, y), []):
					if fits.call(entry[0]):
						return entry
	return []

## Die nächste Stelle bei near auf einer Fahrspur, für die fits gilt und an der das Taxi Platz hat: [Punkt, Richtung]
func _place(near: Vector2, fits: Callable, reach := 100.0) -> Array:
	var found := []
	var cells := ceili(reach / CELL)
	var cell := Vector2i((near / CELL).floor())
	for x in range(cell.x - cells, cell.x + cells + 1):
		for y in range(cell.y - cells, cell.y + cells + 1):
			found.append_array(_lanes.get(Vector2i(x, y), []).filter(func(e: Array): return fits.call(e[0])))
	found.sort_custom(func(a: Array, b: Array): return near.distance_squared_to(a[0]) < near.distance_squared_to(b[0]))
	for e: Array in found:
		if main._fits("taxi", [e[0].x, -e[0].y, _degrees(e[1])]) and not _tram_comes(e[0]):
			return e
	return []

## Die nächste Stelle dort, an der Platz ist. Ist gerade eine Straßenbahn im Weg, wartet die Prüfung, bis sie vorbei ist
func _spot(at: Vector2, reach: float) -> Array:
	var found := []
	var look := func() -> bool:
		found.assign(_place(at, func(p: Vector2): return p.distance_to(at) < reach, maxf(reach, 60.0)))
		return not found.is_empty()
	test._fast(8)
	await _wait(look, 90.0)
	test._fast(1)
	if found.is_empty():
		print("      keine Fahrspur mit Platz im Umkreis von %.0f m um %s" % [reach, at])
	return found

## Steht hier eine Straßenbahn, oder kommt gleich eine? Vor einem Auto, das plötzlich dasteht, kann sie nicht mehr bremsen
## und schiebt es weg
func _tram_comes(at: Vector2) -> bool:
	for t in Crowd.trams:
		if Crowd.flat(t._rail(t.offset)).distance_to(at) < 60.0:
			for d in range(-28, 28, 2):
				if Crowd.flat(t._rail(t.offset + d)).distance_to(at) < 3.5:
					return true
	return false

func _degrees(way: Vector2) -> float:
	return -90.0 - rad_to_deg(way.angle())

## Das Taxi dorthin stellen und dort halten
func _stop_at(spot: Array) -> void:
	if spot.is_empty():
		return
	cab.wake()
	cab.global_transform = main._parked(spot[0], _degrees(spot[1]), cab.size.z)
	cab.linear_velocity = Vector3.ZERO
	cab.angular_velocity = Vector3.ZERO
	await test.ticks(150)

# ---------------------------------------------------------------- Warten, Bilder, Eingaben

## Takte, bis done gilt, höchstens so viele Sekunden lang
func _wait(done: Callable, seconds: float) -> int:
	var count := 0
	while count < seconds * 60.0 and not done.call():
		await test.ticks(1)
		count += 1
	return count

func _frames(count: int) -> void:
	for i in count:
		await test.get_tree().process_frame

## Bild mit einer eigenen Kamera
func _view(from: Vector3, at: Vector3, id: String) -> void:
	var camera := _camera(from, at)
	await test.ticks(3)
	await test.shot(id)
	main.camera_rig.camera.make_current()
	camera.queue_free()

func _camera(from: Vector3, at: Vector3) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = 45.0
	main.add_child(camera)
	camera.global_position = from
	camera.look_at(at)
	camera.make_current()
	return camera

func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		_send(event)
		await test.ticks(2)

func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		_send(event)
		await test.ticks(2)
