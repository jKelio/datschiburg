extends RefCounted
## Prüfungen von Führerschein, Trinkgeld, Fahrgast und Datschi: godot --path . -- --test --nur-punkte
## Abnahmekriterien: production/epics/datschiburg/story-004-fuehrerschein-punkte.md
## Gefahren wird mit echter Physik: Der Wagen bekommt einmal Schwung und rollt dann von selbst.

var test: Node
var main: Node
var licence: Licence
var taxi: Taxi
var story: Missions
var cab: Car
var drive: RefCounted  # pruefung_taxi.gd: Fahrspuren, Halten, Warten, Tasten und Bilder
var _offences: Array[String] = []
var _pace := [0.0, 0.0]  # so schnell war das Taxi vor und nach dem letzten Takt (m/s)

func run(node: Node) -> void:
	test = node
	main = test.main
	licence = main.licence
	taxi = main.taxi
	story = main.missions
	cab = main.cars[0]
	drive = load("res://werkzeuge/pruefung_taxi.gd").new()
	drive.test = test
	drive.main = main
	drive.taxi = taxi
	drive.cab = cab
	var modes := [licence.process_mode, taxi.process_mode, story.process_mode]
	var step := story.step
	var clock: Callable = main.sound.clock
	main.sound.clock = func(): return {hour = 10, minute = 20, second = 0}
	licence.process_mode = Node.PROCESS_MODE_INHERIT
	licence.offence.connect(_note)
	var signals: Node = main.traffic.get_children().filter(func(n: Node): return n is Signals)[0]
	signals.process_mode = Node.PROCESS_MODE_DISABLED  # die Farben stellt die Prüfung selbst
	main.traffic.limit = 0
	for d in Traffic.cars:
		d.leave()
	for t: Tram in main.trams:
		t.process_mode = Node.PROCESS_MODE_DISABLED
	taxi.drop()  # nach den Missionen kommt vielleicht noch ein Fahrgast
	await drive._home()
	drive._read_lanes()
	await _board()
	check("Die Figur sitzt am Steuer", main.car == cab)

	var halts := _halts().filter(_free)
	check("Es gibt eine freie Haltlinie zum Prüfen", not halts.is_empty())
	var strip := _strip(80.0)
	check("Es gibt eine lange gerade Fahrspur zum Prüfen", not strip.is_empty())
	await _check_red(halts)
	await _check_lanes(strip[0] + strip[1] * 40.0, strip[1])
	await _check_crashes(strip[0] + strip[1] * 25.0, strip[1])
	await _check_braking(strip[0] + strip[1] * 6.0, strip[1])
	await _check_decay_and_missions(halts[0])
	await _check_revoked(halts[0])
	await _check_datschi()
	await _check_passengers()
	await _check_third_mission()

	if main.car:
		main.car.linear_velocity = Vector3.ZERO
		main.toggle_car()
	licence.reset()
	licence.offence.disconnect(_note)
	story.step = step
	licence.process_mode = modes[0]
	taxi.process_mode = modes[1]
	story.process_mode = modes[2]
	signals.process_mode = Node.PROCESS_MODE_INHERIT
	for t: Tram in main.trams:
		t.process_mode = Node.PROCESS_MODE_INHERIT
	main.traffic.limit = Traffic.MOST
	main.sound.clock = clock

func check(label: String, ok: bool, info := "") -> void:
	test.check(label, ok, info)

func _note(kind: String) -> void:
	_offences.append(kind)

# ---------------------------------------------------------------- Hilfen

## Neben das Taxi stellen und einsteigen
func _board() -> void:
	var door := cab.to_global(Vector3(-1.9, 0, 0))
	main.player.position = Terrain.on(door.x, door.z, 0.05)
	await test.ticks(10)
	main.toggle_car()
	await test.ticks(10)

## Haltlinien an Anlagen ohne Straßenbahn: [Anlage, Gruppe, Punkt, Richtung]
func _halts() -> Array:
	var found := []
	for plant in Signals.plants:
		if not plant.groups.all(func(g: Signals.Group): return g.rails.is_empty()):
			continue
		for g in plant.groups:
			for halt: Array in g.halts:
				var lane := Traffic.lanes[halt[0]]
				var metres: float = halt[1]
				if metres < 13.0:
					continue
				var k := clampi(int(metres / lane.step), 0, lane.points.size() - 2)
				var way := (lane.points[k + 1] - lane.points[k]).normalized()
				var line := lane.points[k] + way * (metres - k * lane.step)
				if lane.points[int((metres - 12.0) / lane.step)].distance_to(line - way * 12.0) < 1.5:
					found.append([plant, g, line, way])
	return found

## Passt das Taxi von 12 m davor bis 6 m dahinter auf die Spur?
func _free(halt: Array) -> bool:
	var line: Vector2 = halt[2]
	var way: Vector2 = halt[3]
	return [-12.0, -6.0, 0.0, 6.0].all(func(d: float):
		var p := line + way * d
		return main._fits("taxi", [p.x, -p.y, drive._degrees(way)], cab) and not drive._tram_comes(p))

## Eine lange, gerade, ebene und freie Fahrspur: [Anfang, Richtung]
func _strip(long: float) -> Array:
	for lane in Traffic.lanes:
		if lane.knot >= 0 or lane.length < long:
			continue
		var a := lane.points[0]
		var b := lane.points[lane.points.size() - 1]
		var way := (b - a).normalized()
		if a.distance_to(b) < lane.length - 0.1:
			continue
		var fine := range(0, int(long) - 4, 6).all(func(d: int):
			var p := a + way * (d + 4.0)
			return absf(Terrain.height(p.x, p.y) - Terrain.height(a.x, a.y)) < 0.6 \
				and main._fits("taxi", [p.x, -p.y, drive._degrees(way)], cab) and not drive._tram_comes(p))
		if fine:
			return [a, way]
	return []

## Den Wagen mit der Front bei at hinstellen, Blick entlang way
func _put(car: Car, at: Vector2, way: Vector2) -> void:
	car.wake()
	car.global_transform = main._parked(at - way * car.size.z / 2.0, drive._degrees(way), car.size.z)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.forget_jolt()

## Hinstellen, ausfedern lassen, einmal anschieben und zusehen. fresh: mit leerem Führerschein
func _roll(at: Vector2, way: Vector2, speed: float, seconds: float, fresh := true, other: Car = null) -> void:
	_put(cab, at, way)
	await test.ticks(45)
	if fresh:
		licence.reset()
		await test.ticks(2)
	if other:
		other.wake()
	cab.linear_velocity = -cab.global_basis.z * speed
	cab.forget_jolt()  # das Anschieben ist kein Stoß, sonst verdeckt es einen gleich danach
	await _follow(int(seconds * 60.0))
	cab.linear_velocity = Vector3.ZERO
	cab.forget_jolt()

## So viele Takte abwarten und das Tempo des Taxis mitschreiben
func _follow(count: int) -> void:
	for i in count:
		await test.ticks(1)
		_pace = [_pace[1], Crowd.flat(cab.linear_velocity).length()]

## Aus 1 m Abstand mit etwa diesem Tempo gegen das, was vor der Front steht. Gibt [größter Stoß, Tempo davor]
func _bump(at: Vector2, way: Vector2, kmh: float, fresh := true, other: Car = null) -> Array:
	var v := kmh / 3.6
	return await _feel(func(): await _roll(at, way, sqrt(v * v + 1.6), 1.5, fresh, other))

## Was das Taxi währenddessen an Stößen spürt: [größter Stoß, Tempo vor dem ersten]
func _feel(what: Callable) -> Array:
	var seen := [0.0, 0.0]
	var listen := func(blow: float, _was: float):
		if seen[0] == 0.0:
			seen[1] = _pace[0]
		seen[0] = maxf(seen[0], blow)
	cab.jolted.connect(listen)
	await what.call()
	cab.jolted.disconnect(listen)
	return seen

func _block(size: Vector3) -> StaticBody3D:
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	block.add_child(shape)
	main.add_child(block)
	return block

## Eine Mauer, 5 m lang und 2 m hoch, die Vorderseite bei at quer zu way
func _wall(at: Vector2, way: Vector2) -> StaticBody3D:
	var wall := _block(Vector3(5.0, 2.0, 0.5))
	var mid := at + way * 0.25
	wall.global_transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), Terrain.on(mid.x, mid.y, 1.0))
	return wall

func _colour(plant: Signals.Plant, state: int) -> void:
	for g in plant.groups:
		g.state = state
		g.since = 60.0

## So weit ist die Wagenmitte über der Linie
func _past(line: Vector2, way: Vector2) -> float:
	return (Crowd.flat(cab.global_position) - line).dot(way)

## Stehen die Vorderräder schon hinter der Linie?
func _over(line: Vector2, way: Vector2) -> bool:
	return _past(line, way) + cab.spec.axles[0] > Licence.PAINT

# ---------------------------------------------------------------- Rot

func _check_red(halts: Array) -> void:
	var plant: Signals.Plant = halts[0][0]
	var line: Vector2 = halts[0][2]
	var way: Vector2 = halts[0][3]
	var states := {"Rot": Signals.RED, "Rot-Gelb": Signals.READY, "Gelb": Signals.AMBER, "Grün": Signals.GREEN}
	for colour: String in states:
		_colour(plant, states[colour])
		await _roll(line - way * 8.0, way, 8.0, 2.5)
		var expected := 2 if colour.begins_with("Rot") else 0
		check("Bei %s über die Haltlinie: %d Punkte" % [colour, expected], licence.points == expected and _over(line, way), "%d Punkte" % licence.points)
		if colour == "Rot":
			await test.ticks(5)
			check("Punktestand und Grund stehen auf dem Bildschirm", main.hud._licence.text == "Punkte: 2 von 8" and main.hud._report.is_visible_in_tree()
				and main.hud._report.text == "+2 Punkte: bei Rot über die Haltlinie", "%s | %s" % [main.hud._licence.text, main.hud._report.text])
			await test.shot("punkte_meldung")
			await _roll(line - way * 8.0, way, 8.0, 2.5, false)
			check("Eine Kreuzung zählt nur einmal", licence.points == 2, "%d Punkte" % licence.points)
	_colour(plant, Signals.RED)
	await _roll(line - way * 1.2, way, 0.0, 3.0)
	check("Warten vor Rot gibt keine Punkte", licence.points == 0 and not _over(line, way))
	await _roll(line + way * 3.0, way, -5.0, 2.0)
	check("Rückwärts über die Linie gibt keine Punkte", licence.points == 0 and not _over(line, way), "%d Punkte" % licence.points)
	var nose := cab.size.z / 2.0
	await _roll(line - way, way, 0.0, 0.1)
	cab.linear_velocity = -cab.global_basis.z * 2.5
	await drive._wait(func(): return _past(line, way) + nose > 0.6, 3.0)
	cab.linear_velocity = Vector3.ZERO
	await test.ticks(40)
	check("Wer nur mit der Nase über der Linie hält, bekommt keine Punkte", licence.points == 0 and _past(line, way) + nose > 0.5 and not _over(line, way),
		"%.1f m darüber, %d Punkte" % [_past(line, way) + nose, licence.points])
	cab.linear_velocity = -cab.global_basis.z * 4.0
	await test.ticks(40)
	check("Fährt er dann bei Rot los, bekommt er sie", licence.points == 2 and _over(line, way), "%d Punkte" % licence.points)
	await _roll(line - way, way, 0.0, 0.1)
	for i in 40:  # so langsam, dass die Linie noch nicht zählt
		cab.global_position += Vector3(way.x, 0.0, way.y) * 0.065
		await test.ticks(4)
	var crept := licence.points == 0 and _over(line, way)
	cab.linear_velocity = -cab.global_basis.z * 4.0
	await test.ticks(20)
	check("Auch wer über die Linie kriecht, bekommt sie beim Losfahren", crept and licence.points == 2, "%d Punkte" % licence.points)

## Zwei Spuren nebeneinander, jede mit eigener Ampel, zum Prüfen auf die lange gerade Fahrspur gelegt
func _check_lanes(at: Vector2, way: Vector2) -> void:
	var plant := Signals.Plant.new()
	plant.at = at
	var side := way.orthogonal() * 3.2
	for i in 2:
		var lane := Traffic.Lane.new()
		for k in 17:
			lane.points.append(at + way * (k * 2.0 - 16.0) + side * i)
		lane.length = 32.0
		Traffic.lanes.append(lane)
		var group := Signals.Group.new()
		group.plant = plant
		group.halts = [[Traffic.lanes.size() - 1, 16.0]]
		plant.groups.append(group)
	Signals.plants.append(plant)
	var mine := plant.groups[0]
	var theirs := plant.groups[1]
	mine.state = Signals.GREEN
	theirs.state = Signals.RED
	await _roll(at - way * 8.0, way, 8.0, 2.5)
	check("Rot auf der Spur daneben, selbst Grün: keine Punkte", licence.points == 0 and _over(at, way), "%d Punkte" % licence.points)
	mine.state = Signals.RED
	theirs.state = Signals.GREEN
	await _roll(at - way * 8.0, way, 8.0, 2.5)
	check("Selbst Rot, nur daneben Grün: 2 Punkte", licence.points == 2, "%d Punkte" % licence.points)
	await _roll(at - way * 8.0 + side / 2.0, way, 8.0, 2.5)
	check("Zwischen zwei Spuren, eine davon Grün: keine Punkte", licence.points == 0 and _over(at, way), "%d Punkte" % licence.points)
	theirs.state = Signals.RED
	await _roll(at - way * 8.0 + side / 2.0, way, 8.0, 2.5)
	check("Zwischen zwei Spuren, beide Rot: 2 Punkte", licence.points == 2, "%d Punkte" % licence.points)
	Signals.plants.erase(plant)
	Traffic.lanes.resize(Traffic.lanes.size() - 2)
	print("      Haltlinien, auf denen man zugleich fahren kann: %s" % _stagger())

## Liegen solche Linien in den echten Anlagen so weit versetzt, dass licence.gd sie nicht mehr zusammen sieht?
func _stagger() -> String:
	var lines := []
	for plant in Signals.plants:
		for g in plant.groups:
			for halt: Array in g.halts:
				var lane := Traffic.lanes[halt[0]]
				var k := clampi(int(halt[1] / lane.step), 0, lane.points.size() - 2)
				var way := (lane.points[k + 1] - lane.points[k]).normalized()
				lines.append([plant, g, lane.points[k] + way * (float(halt[1]) - k * lane.step), way])
	var level := 0
	var beyond := 0
	for a: Array in lines:
		for b: Array in lines:
			var rel: Vector2 = b[2] - a[2]
			if a[0] == b[0] and a[1] != b[1] and a[3].dot(b[3]) > 0.9 and absf(a[3].cross(rel)) < Licence.OVERLAP:
				var along := absf(rel.dot(a[3]))
				level += int(along <= Licence.LEVEL)
				beyond += int(along > Licence.LEVEL and along < 20.0)
	return "%d Paare auf gleicher Höhe, %d weiter als %.0f m versetzt" % [level, beyond, Licence.LEVEL]

# ---------------------------------------------------------------- Unfälle

func _check_crashes(at: Vector2, way: Vector2) -> void:
	await _check_empty_plain()
	var wall := _wall(at + way, way)
	var seen := await _bump(at, way, 8.0)
	check("8 km/h gegen eine Wand ist leichtes Anstoßen", licence.points == 0 and seen[0] > 0.0, "Stoß %.2f m/s bei %.1f km/h" % [seen[0], seen[1] * 3.6])
	seen = await _bump(at, way, 13.0)
	check("13 km/h gegen eine Wand ist ein Unfall", licence.points == 2, "%d Punkte, Stoß %.2f m/s bei %.1f km/h" % [licence.points, seen[0], seen[1] * 3.6])
	await _bump(at, way, 13.0, false)
	check("Gleich noch einmal dagegen: derselbe Unfall", licence.points == 2, "%d Punkte" % licence.points)
	await test.ticks(240)
	await _bump(at, way, 13.0, false)
	check("Ein paar Sekunden später ist es ein neuer", licence.points == 4, "%d Punkte" % licence.points)
	wall.free()
	await _check_ground(at, way)
	var other: Car = main.cars[1]
	var home := other.global_transform
	for kmh: float in [8.0, 13.0]:
		_put(other, at + way * (1.0 + other.size.z), way)
		seen = await _bump(at, way, kmh, true, other)
		check("%d km/h gegen ein geparktes Auto: %d Punkte" % [kmh, 2 if kmh > 10.0 else 0], licence.points == (2 if kmh > 10.0 else 0) and seen[0] > 0.0,
			"%d Punkte, Stoß %.2f m/s bei %.1f km/h" % [licence.points, seen[0], seen[1] * 3.6])
	await _check_driver(at, way, other)
	await _check_tram()
	await _check_crossing(at, way, other)
	_put(cab, at, way)
	_put(other, at - way * (cab.size.z + 1.0), way)
	await test.ticks(45)
	licence.reset()
	await test.ticks(2)
	var hit := [0.0]
	var listen := func(blow: float, _was: float): hit[0] = maxf(hit[0], blow)
	cab.jolted.connect(listen)
	other.wake()
	other.linear_velocity = -other.global_basis.z * 7.0
	await test.ticks(90)
	cab.jolted.disconnect(listen)
	check("Wer stehend gerammt wird, bekommt keine Punkte", licence.points == 0 and hit[0] > 1.0, "Stoß %.2f m/s" % hit[0])
	other.global_transform = home
	other.linear_velocity = Vector3.ZERO
	other.angular_velocity = Vector3.ZERO
	other.forget_jolt()
	_put(cab, at, way)
	cab.global_position.y += 1.2
	licence.reset()
	await test.ticks(1)
	cab.linear_velocity = -cab.global_basis.z * 9.0
	await test.ticks(120)
	check("Ein Sprung ist kein Unfall", licence.points == 0, "%d Punkte" % licence.points)
	cab.linear_velocity = -cab.global_basis.z * 8.0
	await test.ticks(10)
	cab._stand_up()
	await test.ticks(60)
	cab.linear_velocity = Vector3.ZERO
	main.put_on_road(cab, at + Vector2(30, 30))
	await test.ticks(60)
	check("Aufrichten und Versetzen sind kein Unfall", licence.points == 0, "%d Punkte" % licence.points)

## Auf ein Auto des Verkehrs auffahren, das hinter einem anderen wartet. Es wird sonst auf seiner Spur geführt, erst kurz
## vor dem Stoß übernimmt die Physik
func _check_driver(at: Vector2, way: Vector2, other: Car) -> void:
	var d: Driver = Traffic.cars[0]
	for kmh: float in [8.0, 13.0]:
		_put(cab, at - way * 12.0, way)
		_put(other, at + way * (d.size.z + other.size.z + 8.0), way)
		await test.ticks(70)  # so lange dauert es, bis der Verkehr abgestellte Autos kennt
		var spot := Traffic.lane_near(at + way * d.size.z / 2.0, way, 4.0)
		d.enter(spot[0], spot[1])
		await drive._wait(func(): return d.stood > 0.5, 8.0)
		var waits := d.stood > 0.5 and not d.crashed
		var seen := await _bump(d.here - way * (d.size.z / 2.0 + 1.0), way, kmh)
		var expected := 2 if kmh > 10.0 else 0
		check("%d km/h auf ein Auto des Verkehrs, das gerade wartet: %d Punkte" % [kmh, expected], waits and d.crashed and licence.points == expected and seen[0] > 0.0,
			"%d Punkte, Stoß %.2f m/s bei %.1f km/h" % [licence.points, seen[0], seen[1] * 3.6])
		d.leave()

## Volle Lenkung und Gas auf einer leeren Fläche hoch über der Stadt: Dort ist nichts, was man rammen könnte. Der Wagen
## spürt die Kurve trotzdem fast wie einen Stoß. Zuletzt fährt er schräg an eine lange Mauer und schrammt daran entlang
func _check_empty_plain() -> void:
	var ground := _block(Vector3(800, 2, 800))
	ground.global_position = Vector3(0, 299, 0)
	_offences.clear()
	var most := 0.0
	for kmh: float in [30.0, 50.0, 80.0]:
		await _launch(0.0, kmh)
		Input.action_press("links")
		Input.action_press("vor")
		for i in 150:
			await test.ticks(1)
			most = maxf(most, cab.jolt)
		Input.action_release("links")
		Input.action_release("vor")
	check("Scharfe Kurven auf freier Fläche sind kein Unfall", _offences.is_empty() and licence.points == 0 and most > Car.CALM, "so heftig wie ein Stoß mit %.2f m/s, gemeldet: %s" % [most, ", ".join(_offences)])
	var wall := _block(Vector3(0.5, 2, 700))
	wall.global_position = Vector3(4.0, 301, 0)
	await _launch(-20.0, 45.0)
	var state := PhysicsServer3D.body_get_direct_state(cab.get_rid())
	var rubs := 0
	for i in 420:
		var into := -cab.global_basis.z.x  # so schräg zeigt die Nase zur Mauer
		for key: Array in [["rechts", into < 0.08], ["links", into > 0.14], ["vor", cab.linear_velocity.length() < 12.0]]:
			if key[1]:
				Input.action_press(key[0])
			else:
				Input.action_release(key[0])
		await test.ticks(1)
		rubs += int(state.get_contact_count() > 0)
	for key in ["rechts", "links", "vor"]:
		Input.action_release(key)
	check("An einer Mauer entlangschrammen ist ein einziger Unfall", licence.points == 2 and _offences.count("unfall") == 1 and rubs > 200, "%d Punkte, %.1f s an der Mauer" % [licence.points, rubs / 60.0])
	wall.free()
	ground.free()

## Hoch über der Stadt hinstellen und mit leerem Führerschein losschicken, degrees nach links gedreht
func _launch(degrees: float, kmh: float) -> void:
	cab.wake()
	cab.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)), Vector3(0, 300.05, 0))
	cab.linear_velocity = Vector3.ZERO
	cab.angular_velocity = Vector3.ZERO
	cab.forget_jolt()
	await test.ticks(45)
	licence.reset()
	await test.ticks(2)
	cab.linear_velocity = -cab.global_basis.z * kmh / 3.6
	cab.forget_jolt()

## Mit 12 km/h rechtwinklig auf ein Auto, das selbst schnell fährt. Es reißt den Wagen zur Seite mit, trotzdem zählt nur,
## wer in den anderen hineinfährt. Und wen einer an eine Mauer drückt, der hat sie nicht gerammt
func _check_crossing(at: Vector2, way: Vector2, other: Car) -> void:
	var across := way.orthogonal()
	for mine: bool in [true, false]:
		var pace := 14.0 if mine else 16.0
		var time := 0.5 if mine else 0.4  # bis zum Stoß
		var spot := at + way * 3.4 * time  # dort ist dann die Front des Taxis
		var nose := spot + (way * other.size.x + across * other.size.z) / 2.0 if mine else spot - (way * cab.size.z + across * cab.size.x) / 2.0
		_put(other, nose - across * pace * time, across)
		_put(cab, at, way)
		var wall := null if mine else _wall(spot - way * cab.size.z / 2.0 + across * (cab.size.x / 2.0 + 0.2), across)
		await test.ticks(45)
		licence.reset()
		await test.ticks(2)
		other.wake()
		other.linear_velocity = -other.global_basis.z * pace
		cab.linear_velocity = -cab.global_basis.z * 3.4
		await test.ticks(1)
		cab.forget_jolt()
		var hit := await _feel(func(): await _follow(60))
		check("In die Seite eines Autos, das schnell vorbeifährt: 2 Punkte" if mine else "Wen einer von der Seite an eine Mauer drückt, der bekommt keine",
			licence.points == (2 if mine else 0) and hit[0] > 1.0, "%d Punkte, Stoß %.2f m/s bei %.1f km/h" % [licence.points, hit[0], hit[1] * 3.6])
		if wall:
			wall.free()
		cab.linear_velocity = Vector3.ZERO
		other.linear_velocity = Vector3.ZERO

## Einer Straßenbahn in die Seite, dort, wo das Taxi quer dazu Platz hat
func _check_tram() -> void:
	for t: Tram in main.trams:
		var wagon := t._nodes[2]
		if not City.AREA.grow(-20.0).has_point(Crowd.flat(wagon.global_position)):
			continue  # Bahnen fahren über den Kartenrand hinaus, dort zählt kein Unfall
		for side: float in [1.0, -1.0]:
			var way := Crowd.flat(-wagon.global_basis.x * side).normalized()
			var at := Crowd.flat(wagon.global_position) - way * (Tram.SIZES.Mitte.x / 2.0 + 1.0)
			var mid := at - way * cab.size.z / 2.0
			if not wagon.visible or not main._fits("taxi", [mid.x, -mid.y, drive._degrees(way)], cab):
				continue
			t.set_physics_process(false)
			t.process_mode = Node.PROCESS_MODE_INHERIT  # abgeschaltet wäre sie für die Physik nicht da
			t.offset += 0.02  # erst wenn sie sich rührt, vergisst die Physik, wie schnell sie beim Abschalten war
			t._place()
			await test.ticks(3)
			var seen := await _bump(at, way, 13.0)
			check("13 km/h gegen eine Straßenbahn ist ein Unfall", licence.points == 2, "%d Punkte, Stoß %.2f m/s bei %.1f km/h" % [licence.points, seen[0], seen[1] * 3.6])
			t.process_mode = Node.PROCESS_MODE_DISABLED
			t.set_physics_process(true)
			return
	check("Neben einer Straßenbahn ist Platz zum Prüfen", false)

## Rampen, eine schräge Mauer und die unsichtbare Grenze am Kartenrand
func _check_ground(at: Vector2, way: Vector2) -> void:
	for bank: Array in [["Über einen Buckel mit 45 km/h: kein Unfall", 0.4, 0.8, 45.0, 0], ["Mit 60 km/h auf eine steile Rampe: kein Unfall", 0.5, 1.0, 60.0, 0],
			["Mit 45 km/h gegen eine schräge Mauer: 2 Punkte", 2.0, 1.4, 45.0, 2]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = ConvexPolygonShape3D.new()
		var corners := PackedVector3Array()
		for x: float in [-3.0, 3.0]:
			for p: Vector2 in [Vector2(0.0, -0.5), Vector2(0.0, 0.0), Vector2(bank[2] / bank[1], bank[2]), Vector2(9.0, bank[2]), Vector2(9.0, -0.5)]:
				corners.append(Vector3(x, p.y, -p.x))
		shape.shape.points = corners
		body.add_child(shape)
		main.add_child(body)
		var foot := at + way
		body.global_transform = Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), Terrain.on(foot.x, foot.y))
		var seen := await _bump(at, way, bank[3])
		check(bank[0], licence.points == bank[4] and seen[0] > 1.0, "%d Punkte, Stoß %.2f m/s bei %.1f km/h" % [licence.points, seen[0], seen[1] * 3.6])
		body.free()
	var rim := _rim()
	check("Eine Fahrspur führt aus der Karte hinaus", not rim.is_empty())
	if rim:
		var hit := await _bump(rim[0], rim[1], 40.0)
		check("Gegen die unsichtbare Grenze am Kartenrand: kein Unfall", licence.points == 0 and hit[0] > 4.0, "%d Punkte, Stoß %.2f m/s bei %.1f km/h" % [licence.points, hit[0], hit[1] * 3.6])

## Kurz vor dem Kartenrand auf einer Fahrspur, die geradewegs hinausführt: [Punkt, Richtung]
func _rim() -> Array:
	var inside := City.AREA.grow(-4.0)
	for lane in Traffic.lanes:
		for i in lane.points.size() - 1:
			var way := (lane.points[i + 1] - lane.points[i]).normalized()
			var p := lane.points[i] - way * 2.5
			if maxf(absf(way.x), absf(way.y)) > 0.95 and inside.has_point(lane.points[i]) and not inside.has_point(lane.points[i + 1]) \
					and main._fits("taxi", [p.x - way.x * 2.4, -p.y + way.y * 2.4, drive._degrees(way)], cab):
				return [p, way]
	return []

# ---------------------------------------------------------------- Bremsen

func _check_braking(at: Vector2, way: Vector2) -> void:
	for kmh: float in [50.0, 80.0]:
		_put(cab, at, way)
		await test.ticks(45)
		licence.reset()
		await test.ticks(2)
		_offences.clear()
		cab.linear_velocity = -cab.global_basis.z * (kmh / 3.6)
		await test.ticks(12)
		var from := cab.forward_speed()
		Input.action_press("zurueck")
		var count := 0
		while cab.forward_speed() > 1.0 and count < 600:
			await test.ticks(1)
			count += 1
		Input.action_release("zurueck")
		var rate := (from - cab.forward_speed()) / (count / 60.0)
		cab.linear_velocity = Vector3.ZERO
		cab.forget_jolt()
		var expected := 1 if kmh > 60.0 else 0
		check("Voll bremsen aus %d km/h: %s" % [kmh, "grob" if expected else "gewöhnliches Anhalten"], _offences.count("bremsen") == expected and licence.points == 0,
			"%.1f m/s², gemeldet: %s" % [rate, ", ".join(_offences)])
		await test.ticks(20)

# ---------------------------------------------------------------- Verfall, Missionen, Entzug

func _check_decay_and_missions(halt: Array) -> void:
	licence.reset()
	licence.points = 4
	licence.clean = Licence.CLEAN - 0.5
	await test.ticks(60)
	check("Nach fünf Minuten sauber am Steuer verfällt ein Punkt", licence.points == 3, "%d Punkte" % licence.points)
	var wrong: Array[String] = []
	for id: String in Missions.Step.keys():
		story.step = Missions.Step[id]
		if licence.in_mission() == (id in ["EXAM_WAIT", "BAKER_WAIT", "STATION_WAIT", "FAILED", "DONE"]):
			wrong.append(id)
	check("Laufende Mission: alle Schritte dazwischen", wrong.is_empty(), ", ".join(wrong))
	story.step = Missions.Step.DRIVE
	licence.reset()
	licence.points = 6
	_colour(halt[0], Signals.RED)
	await _roll(halt[2] - halt[3] * 8.0, halt[3], 8.0, 2.5, false)
	await test.ticks(60)
	check("In der Mission bleibt man bei acht Punkten am Steuer", licence.points == 8 and licence.pending and not licence.is_revoked() and main.car == cab,
		"%d Punkte" % licence.points)
	story.step = Missions.Step.STATION_WAIT
	await test.ticks(60)
	check("Nach der Mission ist der Führerschein weg", licence.banned > 170.0 and main.car == null and not licence.pending)
	licence.reset()
	main.toggle_car()
	await test.ticks(10)
	story.step = Missions.Step.EXAM_WAIT

func _check_revoked(halt: Array) -> void:
	var way: Vector2 = halt[3]
	var line: Vector2 = halt[2]
	_colour(halt[0], Signals.RED)
	_put(cab, line - way * 8.0, way)
	await test.ticks(45)
	licence.reset()
	licence.points = 6
	await test.ticks(2)
	cab.linear_velocity = -cab.global_basis.z * 11.0
	await drive._wait(func(): return licence.seizing, 3.0)
	var moving := cab.linear_velocity.length()
	var count := 0
	var last := moving
	while main.car != null and count < 600:
		last = cab.linear_velocity.length()
		await test.ticks(1)
		count += 1
	check("Bei acht Punkten bremst der Wagen bis zum Stand, dann steigt man aus", moving > 5.0 and main.car == null and count > 30 and last < 0.6,
		"aus %.0f km/h in %.1f s, beim Aussteigen %.2f m/s" % [moving * 3.6, count / 60.0, last])
	await test.ticks(30)
	main.toggle_car()
	await test.ticks(5)
	check("Ohne Führerschein kommt man nicht ans Steuer", main.car == null and licence.banned > 175.0 and licence.banned <= 180.0)
	var kept := taxi.money
	taxi.money = Licence.PRICE - 1
	await drive._key(KEY_E)
	await drive._frames(3)
	check("Die Restzeit steht auf dem Bildschirm", main.hud._licence.text.begins_with("Führerschein weg: noch ") and main.hud._licence.is_visible_in_tree(), main.hud._licence.text)
	check("Ohne genug Geld kann man ihn nicht zurückkaufen", main.car == null and licence.banned > 170.0 and taxi.money == Licence.PRICE - 1
		and main.hud._hint.text == "Ohne Führerschein darfst du nicht ans Steuer. Zurückkaufen kostet 3,00 €", main.hud._hint.text)
	licence.banned = 0.5
	await test.ticks(60)
	var cleared := licence.points == 0 and not licence.is_revoked()
	await drive._key(KEY_E)
	await test.ticks(10)
	check("Nach drei Minuten stehen die Punkte auf 0 und man fährt wieder", cleared and main.car == cab)
	main.toggle_car()
	licence.points = Licence.LIMIT
	licence._ban()
	taxi.money = Licence.PRICE + 450
	main.hud.show_money(taxi.money)
	await drive._frames(3)
	var offer: String = main.hud._hint.text
	await test.shot("punkte_weg")
	await drive._key(KEY_E)
	await drive._frames(3)
	check("Für 3 € bekommt man ihn sofort zurück, die Punkte stehen auf 0", offer == "[E] Führerschein zurückkaufen, 3,00 €" and taxi.money == 450 and main.hud._money.text == "4,50 €"
		and not licence.is_revoked() and licence.points == 0 and main.car == null and main.hud._hint.text.begins_with("[E] Einsteigen"), "%s | danach %s, %s" % [offer, main.hud._money.text, main.hud._hint.text])
	await drive._key(KEY_E)
	await test.ticks(10)
	check("Danach steigt man mit derselben Taste wieder ein", main.car == cab)
	taxi.money = kept
	main.hud.show_money(kept)

# ---------------------------------------------------------------- Datschi

func _check_datschi() -> void:
	story.process_mode = Node.PROCESS_MODE_INHERIT
	await test.ticks(10)
	taxi.booked = null
	story.step = Missions.Step.STATION_WAIT
	if story.baker == null:
		story.baker = story._person(Missions.LOOKS.baker, story.bakery_spot)
	story.baker.stand(story.bakery_spot, Vector2.DOWN)
	licence.reset()
	cab.linear_velocity = Vector3.ZERO
	if main.car:
		main.toggle_car()
	var p := story.bakery_spot + Vector2(-1.1, 0.3)
	main.player.position = Terrain.on(p.x, p.y, 0.05)
	main.player.rotation.y = atan2(-1.1, 0.3)
	await test.ticks(40)
	taxi.money = 200
	var hint: String = main.hud._hint.text
	await drive._key(KEY_E)
	check("Ohne genug Geld gibt es keinen Datschi, nur einen Satz", hint == "[E] Datschi kaufen, 3,00 €" and story.snack == null and taxi.money == 200
		and "kostet" in main.hud._speech.text, "%s | %s" % [hint, main.hud._speech.text])
	story.step = Missions.Step.FAILED
	check("Auch nach einer misslungenen Mission verkauft sie ein Stück", story.sells())
	story.step = Missions.Step.STATION_WAIT
	taxi.money = 1000
	await drive._key(KEY_E)
	await test.ticks(90)
	var held: float = story.snack.global_position.distance_to(story._hands(main.player).origin) if story.snack else INF
	check("Bei der Bäckerin kauft man ein Stück für 3 €", story.snack != null and taxi.money == 700 and held < 0.1 and story.snack.visible, "%.2f m von den Händen" % held)
	await drive._key(KEY_E)
	check("Mehr als eines verkauft sie nicht", not story.sells() and taxi.money == 700)
	await drive._view(main.player.to_global(Vector3(1.1, 1.6, -2.3)), main.player.to_global(Vector3(0, 1.1, 0)), "punkte_datschi")

# ---------------------------------------------------------------- Fahrgäste

## Zum Taxi, einsteigen und auf den nächsten Fahrgast warten
func _fare() -> bool:
	if main.car == null:
		await drive._home()
		await _board()
	test._fast(3)
	await drive._wait(func(): return taxi.state == Taxi.State.RIDING, 45.0)
	test._fast(1)
	await test.ticks(20)
	return taxi.state == Taxi.State.RIDING

func _leaves() -> void:
	test._fast(3)
	await drive._wait(func(): return taxi.state == Taxi.State.FREE, 20.0)
	test._fast(1)

func _check_passengers() -> void:
	taxi.process_mode = Node.PROCESS_MODE_INHERIT
	taxi.rng.seed = 1524
	if not await _fare():
		check("Ein Fahrgast steigt ein", false)
		return
	var seat: float = story.snack.global_position.distance_to(story._carried().origin) if story.snack else INF
	check("Im Wagen liegt der Datschi auf dem Beifahrersitz", seat < 0.05, "%.2f m" % seat)
	var money := taxi.money
	var rider := taxi.rider
	licence.offence.emit("unfall")
	licence.offence.emit("unfall")
	var calm := not taxi.quitting and story.snack != null
	licence.offence.emit("unfall")
	await test.ticks(90)
	check("Beim dritten Unfall besänftigt ihn der Datschi, das Stück wandert zu ihm", calm and taxi.soothed and not taxi.quitting and story.snack == null
		and rider.figure.find_child("Datschi*", true, false) != null and taxi.state == Taxi.State.RIDING, main.hud._speech.text)
	var piece: Node3D = rider.figure.find_child("Datschi*", true, false)
	var hip := _joint(rider.figure, "thigh_l")
	var knee := _joint(rider.figure, "calf_l")
	var lies := piece.position if piece else Vector3.INF
	check("Es liegt auf seinem Schoß", lies.z > knee.z + 0.08 and lies.z < hip.z - 0.08 and lies.y - maxf(hip.y, knee.y) > 0.03 and lies.y - maxf(hip.y, knee.y) < 0.16,
		"%.0f cm hinter dem Knie, %.0f cm über den Gelenken" % [(lies.z - knee.z) * 100.0, (lies.y - maxf(hip.y, knee.y)) * 100.0])
	await test.ticks(int(Missions.EATS * 60.0))
	check("Er isst es auf", rider.figure.find_child("Datschi*", true, false) == null)
	licence.offence.emit("unfall")
	await _leaves()
	check("Beim nächsten Unfall steigt er aus, es gibt kein Geld", taxi.state == Taxi.State.FREE and taxi.money == money and "ohne zu zahlen" in main.hud._speech.text,
		main.hud._speech.text)
	story.process_mode = Node.PROCESS_MODE_DISABLED  # sonst begänne am Bahnhof die dritte Mission
	if not await _fare():
		check("Ein zweiter Fahrgast steigt ein", false)
		return
	money = taxi.money
	var price := taxi.price
	licence.offence.emit("rot")
	var target := taxi.target
	var there: Array = drive._place(Taxi.aim(target, Crowd.flat(cab.global_position)), func(q: Vector2): return Taxi.reached(target, q), 160.0)
	drive._stop_at(there)  # ohne await: beim Aussteigen zusehen
	await drive._wait(func(): return taxi.state == Taxi.State.FREE, 20.0)
	await test.ticks(10)
	check("Grobe Fahrweise senkt das Trinkgeld, die Abrechnung sagt es", taxi.money == money + price + Taxi.tip_for(price, 1) and Taxi.tip_for(price, 1) < Taxi.tip_for(price)
		and "statt" in main.hud._speech.text, main.hud._speech.text)
	await test.shot("punkte_abrechnung")
	if not await _fare():
		check("Ein dritter Fahrgast steigt ein", false)
		return
	money = taxi.money
	licence.reset()
	await test.ticks(2)
	var spare := Missions._datschi()  # noch ein Stück, die Geschichte ruht hier
	main.add_child(spare)
	story.snack = spare
	taxi.crashes = Taxi.CRASHES - 1
	licence.points = 6
	licence._punish("unfall")
	check("Kostet der dritte Unfall den Führerschein, isst er den Datschi nicht noch auf", taxi.quitting and not taxi.soothed and story.snack == spare, main.hud._speech.text)
	story.snack = null
	spare.queue_free()
	await _leaves()
	await test.ticks(60)
	check("Ist der Führerschein weg, steigt der Fahrgast mit aus, es gibt kein Geld", taxi.state == Taxi.State.FREE and taxi.money == money and main.car == null
		and licence.banned > 0.0)
	licence.reset()
	taxi.process_mode = Node.PROCESS_MODE_DISABLED

## Ein Gelenk, vom Fuß der Figur aus gemessen
func _joint(figure: Figure, bone: String) -> Vector3:
	var bones: Skeleton3D = figure._skeleton
	return figure.to_local(bones.global_transform * bones.get_bone_global_pose(bones.find_bone(bone)).origin)

func _check_third_mission() -> void:
	story.process_mode = Node.PROCESS_MODE_INHERIT
	story.step = Missions.Step.STATION_WAIT
	if main.car:
		main.car.linear_velocity = Vector3.ZERO
		main.toggle_car()
	licence.banned = 60.0
	main.player.position = Terrain.on(Missions.STAND.x, Missions.STAND.y, 0.1)
	await test.ticks(60)
	var waited := story.step == Missions.Step.STATION_WAIT
	licence.banned = 0.0
	await test.ticks(5)
	check("Mission 3 beginnt erst wieder mit Führerschein", waited and story.step == Missions.Step.TRAIN)
	await _check_failed_mission()
	story.step = Missions.Step.STATION_WAIT
	main.hud.show_order("")

## Acht Punkte und dann misslungen: Der Führerschein ist weg, bis man die Mission wiederholt, und nach ihr wieder
func _check_failed_mission() -> void:
	licence.reset()
	await drive._home()
	await _board()
	story.item = Missions._crate()
	main.add_child(story.item)
	story.step = Missions.Step.LOAD
	story._load(cab)
	licence.points = Licence.LIMIT
	licence.pending = true
	await test.ticks(30)
	var drives: bool = main.car == cab and not licence.is_revoked()
	story._fail("Die Zeit ist um.")
	await drive._wait(func(): return licence.banned > 0.0, 3.0)
	check("Misslingt die Mission, ist der Führerschein weg", drives and licence.banned > 0.0 and main.car == null and story.step == Missions.Step.FAILED)
	await drive._key(KEY_N)
	await test.ticks(30)
	check("Mit N darf man für sie noch einmal ans Steuer", main.car == cab and story.step == Missions.Step.DRIVE and not licence.is_revoked() and licence.points == Licence.LIMIT
		and cab.global_position.distance_to(Terrain.on(Missions.STAND.x, Missions.STAND.y)) < 40.0, main.hud._report.text)
	cab.linear_velocity = -cab.global_basis.z * 4.0
	await test.ticks(20)
	var rolls := cab.linear_velocity.length()
	cab.jolted.disconnect(story._on_jolt)
	story._put_down = true
	story.step = Missions.Step.DONE
	await drive._wait(func(): return licence.banned > 0.0, 5.0)
	check("Danach ist er wieder drei Minuten weg", rolls > 2.0 and licence.banned > Licence.BAN - 1.0 and main.car == null, "%.0f s" % licence.banned)
	story.item.queue_free()
	story.item = null
