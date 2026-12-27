extends RefCounted
## Prüfungen der Bäche und Kanäle mit Ufermauern und Stegen: --test --nur-ufer

const STEP := 0.09  # höhere Stufen steigt die Spielfigur nicht

var _test: Node

func run(test: Node) -> void:
	_test = test
	_check_banks()
	_check_things()
	await _check_decks()
	await _check_climb()

## Liegt das Land überall über dem Wasserspiegel? Trägt der Boden bis an die Mauer, und ist dahinter wirklich ein Bett?
func _check_banks() -> void:
	var low := 0
	var points: PackedVector3Array = Quays.surface.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in points:
		if Quays.land(Vector2(p.x, p.z)) < p.y + 0.2:
			low += 1
	_test.check("Das Land am Kanal liegt über dem Wasser", low == 0 and points.size() > 20000, "%d Punkte, %d zu tief" % [points.size(), low])
	var space: PhysicsDirectSpaceState3D = _test.main.get_world_3d().direct_space_state
	var tried := 0
	var wrong := PackedStringArray()
	for line in Quays.lines:
		for i in range(2, line.points.size() - 2, 9):
			var edge: Vector2 = line.points[i] + City.AREA.position
			var inland: Vector2 = line.land[i].normalized()
			for away: float in [0.6, -0.5]:
				var p := edge + inland * away
				if City.AREA.grow(-3.0).has_point(p) and (Quays.depth(p) < -0.3 if away > 0.0 else Quays.depth(p) > 0.3):
					var want := Terrain.height(p.x, p.y)
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, want + 0.4, p.y), Vector3(p.x, want - 0.6, p.y), 1))
					tried += 1
					if hit.is_empty() or absf(hit.position.y - want) > 0.12:
						wrong.append("%.0f/%.0f" % [p.x, -p.y])
	_test.check("Boden bis an die Ufermauer, dahinter das Bett", tried > 600 and wrong.size() < tried * 0.02, "%d Stellen, anders bei %d: %s" % [tried, wrong.size(), ", ".join(wrong.slice(0, 6))])

func _check_things() -> void:
	var data: Dictionary = _test.main.city.data
	var street: Dictionary = (load("res://assets/stadt/strassenraum.json") as JSON).data
	var wet := PackedStringArray()
	var count := 0
	var lanes := 0
	for lane: Array in (load("res://assets/stadt/strassen.json") as JSON).data:
		for i in range(0, lane[4].size(), 2):
			lanes += 1
			if Quays.depth(Vector2(lane[4][i], -lane[4][i + 1])) > -0.8:
				wet.append("Fahrspur bei %.0f/%.0f" % [lane[4][i], lane[4][i + 1]])
	for kind: Array in [["Baum", data.baeume, 0], ["Laterne", data.laternen, 0], ["Möbel", street.moebel, 1], ["Mast", street.masten, 0], ["Auto", data.parkplaetze, 0], ["Ampel", Signals.masts(), 1]]:
		for spot: Array in kind[1]:
			count += 1
			var at := Vector2(spot[kind[2]], -spot[kind[2] + 1])
			if Quays.depth(at) > -0.25 or data.stege.any(func(s: Array): return Geometry2D.get_closest_point_to_segment(at, Vector2(s[0], -s[1]), Vector2(s[2], -s[3])).distance_to(at) < s[4]):
				wet.append("%s bei %.0f/%.0f" % [kind[0], at.x, -at.y])
	_test.check("Nichts steht im Kanal oder auf einem Steg", wet.is_empty() and count > 6000 and lanes > 20000, "%d Dinge und %d Punkte der Fahrspuren, falsch: %d %s" % [count, lanes, wet.size(), ", ".join(wet.slice(0, 6))])

## Über jeden zehnten Steg läuft die Figur, für alle übrigen zählen die Höhen
func _check_decks() -> void:
	var steep := PackedStringArray()
	var free: Array[PackedVector2Array] = []
	var joined := 0
	for entry: Array in _test.main.city.data.stege:
		var a := Vector2(entry[0], -entry[1])
		var b := Vector2(entry[2], -entry[3])
		var way := a.direction_to(b)
		var long := [0.0, 0.0]  # so weit geht es vor und hinter dem Steg an Land weiter
		for end in 2:
			var from := Quays.ashore([a, b][end], [-way, way][end])
			while long[end] < 3.5 and Quays.depth(from + [-way, way][end] * (long[end] + 0.1)) < -0.4:
				long[end] += 0.1
		if minf(long[0], long[1]) < 0.5:
			continue  # endet im Wasser
		a = Quays.ashore(a, -way) - way * long[0]
		b = Quays.ashore(b, way) + way * long[1]
		joined += 1
		var last := Terrain.walk(a.x, a.y).y
		for k in range(1, ceili(a.distance_to(b) / 0.1)):
			var p := a + way * k * 0.1
			var high := Terrain.walk(p.x, p.y).y
			if absf(high - last) > STEP:
				steep.append("%.2f m bei %.0f/%.0f" % [high - last, p.x, -p.y])
			last = high
		if Crowd.is_free(Terrain.walk(a.x, a.y)) and Crowd.is_free(Terrain.walk(b.x, b.y)) and Crowd.clear(Terrain.walk(a.x, a.y), b - a, a.distance_to(b)) > a.distance_to(b) - 0.5:
			free.append(PackedVector2Array([a, b]))
	_test.check("Stege ohne Stufe", steep.is_empty() and joined > 45, "%d von %d Stegen führen ans andere Ufer, %d Stufen: %s" % [joined, _test.main.city.data.stege.size(), steep.size(), ", ".join(steep.slice(0, 5))])
	var stuck := PackedStringArray()
	var tried := 0
	for i in range(0, free.size(), maxi(free.size() / 5, 1)):
		tried += 1
		var end: Vector3 = await _run(free[i][0], free[i][1], false)
		if Vector2(end.x, end.z).distance_to(free[i][1]) > 1.2:
			stuck.append("%.0f/%.0f" % [end.x, -end.z])
	_test.check("Über die Stege kommt man zu Fuß", stuck.is_empty() and tried >= 4, "%d von %d freien Stegen gelaufen, hängen geblieben: %s" % [tried, free.size(), ", ".join(stuck)])

## Wer hineinfällt, kommt mit einem Sprung wieder heraus, auch an hohen Mauern
func _check_climb() -> void:
	var stuck := PackedStringArray()
	var tried := PackedStringArray()
	for tall: float in [0.8, 1.4, 2.0]:
		var best := []
		for line in Quays.lines:
			for i in range(3, line.points.size() - 3, 5):
				var edge: Vector2 = line.points[i] + City.AREA.position
				var inland: Vector2 = line.land[i].normalized()
				var wall: float = line.top[i] - line.level[i] + Quays.DEPTH
				if absf(wall - tall) < 0.15 and best.is_empty() and Quays.depth(edge - inland * 1.2) > 1.0 and City.AREA.grow(-20.0).has_point(edge):
					var target := edge + inland * 2.0
					if Crowd.is_free(Terrain.on(target.x, target.y)) and Crowd.is_outside(Terrain.on(target.x, target.y)):
						best = [edge - inland * 1.2, target, wall]
		if best.is_empty():
			continue
		var end: Vector3 = await _run(best[0], best[1], true)
		tried.append("%.1f m" % best[2])
		if Quays.depth(Vector2(end.x, end.z)) > 0.0:
			stuck.append("%.1f m bei %.0f/%.0f" % [best[2], end.x, -end.z])
	_test.check("Aus dem Kanal springt man wieder heraus", stuck.is_empty() and tried.size() >= 2, "Mauern %s, nicht geschafft: %s" % [", ".join(tried), ", ".join(stuck)])

## Läuft von einer Stelle (Ost, Süd) zur anderen, auf Wunsch mit Sprüngen. Ergebnis: wo die Figur ankommt
func _run(from: Vector2, to: Vector2, hop: bool) -> Vector3:
	var player: Player = _test.main.player
	player.velocity = Vector3.ZERO
	player.position = (Terrain.on(from.x, from.y) if hop else Terrain.walk(from.x, from.y)) + Vector3.UP * 0.1
	await _test.ticks(4)
	var hidden: Array = _test._hide_people(player.position, 60.0)
	_test.main.camera_rig.yaw = atan2(from.x - to.x, from.y - to.y)
	Input.action_press("vor")
	for i in 700:
		await _test.ticks(1)
		if hop and i % 50 == 20:
			Input.action_press("springen")
		elif hop and i % 50 == 24:
			Input.action_release("springen")
		if Vector2(player.position.x, player.position.z).distance_to(to) < 0.6:
			break
	Input.action_release("springen")
	Input.action_release("vor")
	await _test.ticks(15)
	_test._show_people(hidden)
	return player.position
