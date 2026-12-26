extends RefCounted
## Prüfungen des Hauptbahnhofs: --test --nur-bahnhof. Blicke rundherum: --fotos --bahnhof
## Gerechnet wird wie in bahnhof.py: a zählt nach Süden und n zur Stadt, beide ab der Mitte der Schauseite, z über dem Rathausplatz.

const CENTRE := Vector2(-853.24, 373.70)  # Ost, Süd
const ALONG := Vector2(0.50994, 0.86021)
const OUT := Vector2(0.86021, -0.50994)

const ROOFS := {  # Dachhöhen: a, n, z. Das Gebäude nach dem amtlichen Modell, die Bahnsteigdächer nach dem Oberflächenmodell (Luftbild Mai 2026)
	"Mittelbau nach Süden" = [4.5, -9.7, 20.68], "Mittelbau zur Stadt" = [0, -3, 20.31], "Rinne Nordflügel" = [-22, -7.95, 13.87], "Rinne Südflügel" = [22, -7.95, 13.70],
	"Aufbau Südflügel" = [38.2, -7, 15.40], "First Nordkopf" = [-50.3, -6, 17.77], "First Südkopf" = [50.4, -6, 17.85], "Vorhalle Süd" = [20.3, 2.5, 9.86],
	"Vorhalle Nord" = [-20.3, 2.5, 9.86], "Hausbahnsteig Süd" = [60, -23, 8.93], "Bahnsteig 1" = [10.5, -39.5, 8.43], "Bahnsteig 1 Nord" = [-70, -39.5, 7.08],
	"Bahnsteig 2" = [10.5, -55, 8.35], "Bahnsteig 3" = [10.5, -70.5, 8.24], "Bahnsteig 4" = [10.5, -86, 8.36], "Bahnsteig 4 Süd" = [60, -86, 7.08],
}
const WALLS := {  # Wände aus dem amtlichen Grundriss, getroffen auf dem Weg von a, n nach a, n in der Höhe z. Zuletzt, wo sie stehen
	"Mittelbau" = [3.5, 9, 3.5, -3, 12, 3.5, 0], "Südflügel" = [24.92, 9, 24.92, -3, 12, 24.92, 0], "Nordflügel" = [-24.82, 9, -24.82, -3, 12, -24.82, 0],
	"Südkopf vorn" = [52.1, 9, 52.1, 3, 12, 52.1, 5.93], "Nordkopf vorn" = [-52, 9, -52, 3, 12, -52, 5.93], "Südende" = [58, 2.3, 53, 2.3, 13.5, 56.05, 2.3],
	"Nordende" = [-58, 2.3, -53, 2.3, 13.5, -55.93, 2.3], "Gleisseite" = [24.92, -23, 24.92, -16, 12, 24.92, -19.35],
}
const EMPTY := [  # hier steht nichts Amtliches mehr: a von bis, n von bis. Dazwischen liegen die Kioske, die geblieben sind
	[-55, 55.5, -19, -0.5], [-44, 44, 0.5, 4.5], [46, 55, 0.5, 5], [-55, -46, 0.5, 5], [-55, 70, -30, -20], [72, 82, -30, -24], [-9, 118, -45, -39], [-9, 118, -60.5, -54.5],
	[-9, 118, -76, -70], [-9, 78, -91, -85.5], [-142, -17, -45, -39], [-142, -17, -60.5, -54.5], [-142, -17, -76, -70], [-130, -17, -91, -85.5],
]
const NEIGHBOURS := [  # Nachbarn und Kioske, die bleiben: a, n und die amtliche Dachhöhe
	[-84, -8, 18.95], [-57.8, -17.7, 7.72], [-76.5, -9.1, 7.03], [-68, -10.2, 13.91], [70.8, -9.4, 12.39], [78.8, 4.4, 6.10], [-72.2, -23.2, 7.26],
	[-12.9, -41.5, 7.01], [-12.9, -57.1, 6.80], [-12.8, -73.1, 7.00], [-12.8, -88.5, 8.30], [106.2, -113.2, 6.80],
]
const TRACKS := {  # Gleisachsen aus OpenStreetMap: n bei a = -100, 0 und 100
	1: [-32.9, -32.8, -32.6], 2: [-37.6, -37.6, -37.1], 3: [-48.8, -48.5, -48.3], 4: [-53.3, -53.3, -52.8], 5: [-64.3, -64.0, -63.9], 6: [-68.8, -68.4, -68.4],
	7: [-79.7, -79.5, -79.3], 8: [-84.3, -83.9, -83.8], 9: [-95.1, -94.9, -94.8], 10: [-100.1, -100.3, -99.9], 12: [-110.6, -111.5, -111.5],
}
const VIEWS := {  # Kamera a, n, z, Ziel a, n, z
	vorn = [0, 55, 6, 0, 0, 10], sued = [66, 40, 7, 30, 0, 9], nord = [-64, 24, 10, -50, 4, 12], vorhalle = [25, 2.6, 5.2, -5, 1.5, 6], eingang = [4, 13, 5, -1, 0, 6.5],
	turm = [22, 40, 24, 0, -9, 19], oben = [60, 75, 60, 0, -15, 5], hausbahnsteig = [-34, -26, 4.6, 0, -25, 5], gleisseite = [48, -45, 5, -10, -20, 9], bahnsteige = [-70, -140, 40, 0, -40, 3],
}

var _space: PhysicsDirectSpaceState3D

func run(test: Node) -> void:
	_space = test.main.get_world_3d().direct_space_state
	var off := {}
	for id: String in ROOFS:
		var r: Array = ROOFS[id]
		var hit := _ray(_at(r[0], r[1], 45), _at(r[0], r[1], 0))
		off[id] = hit.position.y - r[2] if hit and _is_ours(hit.collider) else INF
	_report(test, "Dächer des Bahnhofs in richtiger Höhe", off, 0.25)
	off = {}
	for id: String in WALLS:
		var w: Array = WALLS[id]
		var hit := _ray(_at(w[0], w[1], w[4]), _at(w[2], w[3], w[4]))
		off[id] = Crowd.flat(hit.position).distance_to(Crowd.flat(_at(w[5], w[6], 0))) if hit and _is_ours(hit.collider) else INF
	_report(test, "Wände des Bahnhofs auf dem amtlichen Grundriss", off, 0.12)
	_check_doubles(test)
	_check_tracks(test)
	_check_paths(test)
	await _check_walk(test)

func _at(a: float, n: float, z: float) -> Vector3:
	var p := CENTRE + ALONG * a + OUT * n
	return Vector3(p.x, z, p.y)

func _ray(from: Vector3, to: Vector3, but: Array[RID] = []) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, but))

func _is_ours(body: Node) -> bool:
	return String(body.get_parent().name).begins_with("Bahn")

func _report(test: Node, label: String, off: Dictionary, most: float) -> void:
	var wrong := off.keys().filter(func(id): return absf(off[id]) > most)
	var worst: String = off.keys().reduce(func(x, y): return x if absf(off[x]) > absf(off[y]) else y)
	test.check(label, wrong.is_empty(), "%d Stellen, größte Abweichung %.2f m (%s)%s" % [off.size(), off[worst], worst, "" if wrong.is_empty() else ", falsch: " + ", ".join(wrong)])

## Die amtlichen Häuser und Dächer an dieser Stelle müssen weg sein, die Nachbarn nicht
func _check_doubles(test: Node) -> void:
	var doubles := {}
	var looked := 0
	for box: Array in EMPTY:
		for i in ceili((box[1] - box[0]) / 2.0):
			for k in ceili((box[3] - box[2]) / 1.5):
				looked += 1
				var spot := Vector2(box[0] + 1.0 + i * 2.0, box[2] + 0.75 + k * 1.5)
				for found: Array in _houses_below(spot.x, spot.y):
					doubles[Vector2i(spot)] = found[0]
	test.check("Kein amtliches Haus im Bahnhof", doubles.is_empty() and looked > 2000, "%d Stellen, doppelt: %s" % [looked, doubles.keys().slice(0, 8)])
	var gone := []
	for n: Array in NEIGHBOURS:
		if not _houses_below(n[0], n[1]).any(func(found): return absf(found[0] - n[2]) < 0.3):
			gone.append(Vector2(n[0], n[1]))
	test.check("Nachbarn und Kioske am Bahnhof stehen noch", gone.is_empty(), "%d Bauten, es fehlen: %s" % [NEIGHBOURS.size(), gone])

## Alle amtlichen Häuser unter einem Punkt: [Höhe]
func _houses_below(a: float, n: float) -> Array:
	var out := []
	var but: Array[RID] = []
	while true:
		var hit := _ray(_at(a, n, 45), _at(a, n, 0), but)
		if hit.is_empty():
			return out
		but.append(hit.rid)
		if hit.collider.get_parent().get_parent().has_meta("vermessen"):
			out.append([hit.position.y])
	return out

## Auf den Gleisen muss ein Zug Platz haben, 3 m breit und bis 4 m über den Schienen. Straßen und Straßenbahnen liegen weiter weg.
## Die Kästen überlappen sich: Steht eine Stütze genau in der Mitte eines Kastens, sieht er nur ihre Rückseiten und meldet nichts.
func _check_tracks(test: Node) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = Vector3(3.0, 3.6, 5.0)
	query.collision_mask = 1
	var blocked := {}
	for track: int in TRACKS:
		var n: Array = TRACKS[track]
		for a in range(-140, 121, 2):
			var there: float = lerpf(n[1], n[2] if a > 0 else n[0], minf(absf(a) / 100.0, 1.0))
			query.transform = Transform3D(Basis(Vector3.UP, atan2(ALONG.x, ALONG.y)), _at(a, there, 4.75))
			if _space.intersect_shape(query, 16).any(func(hit): return _is_ours(hit.collider)):
				blocked.get_or_add(track, []).append(a)
	test.check("Gleise am Bahnhof sind frei", blocked.is_empty(), "%d Gleise, versperrt: %s" % [TRACKS.size(), blocked])
	var nearest := INF
	var lines: Array = Traffic.lanes.map(func(lane): return lane.points)
	for line: Dictionary in test.main.city.data.linien:
		lines.append(PackedVector2Array(line.punkte.map(func(p): return Vector2(p[0], -p[1]))))
	for line: PackedVector2Array in lines:
		for p in line:
			var to := Vector2((p - CENTRE).dot(ALONG), (p - CENTRE).dot(OUT))
			nearest = minf(nearest, Vector2(maxf(absf(to.x) - 57.0, 0.0), maxf(maxf(to.y - 6.7, -20.0 - to.y), 0.0)).length())
	test.check("Bahnhof steht weder auf Straße noch Straßenbahn", nearest > 3.0 and nearest < 200.0, "nächste Spur %.0f m entfernt" % nearest)

## Wer den Fußwegen folgt, darf in der Vorhalle und auf dem Hausbahnsteig nicht einsinken oder schweben
func _check_paths(test: Node) -> void:
	var wrong := []
	var looked := 0
	for flat: Array in test.main.city.data.fusswege:
		for i in range(0, flat.size() - 2, 2):
			var from := Vector2(flat[i], -flat[i + 1])
			var to := Vector2(flat[i + 2], -flat[i + 3])
			for k in ceili(from.distance_to(to)):
				var p := from.move_toward(to, k) - CENTRE
				var a := p.dot(ALONG)
				var n := p.dot(OUT)
				if absf(a) > 48.0 or n < -31.0 or n > 8.0 or (n > -19.6 and n < 0.3):
					continue
				looked += 1
				var stands := Terrain.walk(p.x + CENTRE.x, p.y + CENTRE.y)
				var hit := _ray(stands + Vector3.UP * 1.5, stands + Vector3.DOWN * 4.0)
				if hit.is_empty() or absf(hit.position.y - stands.y) > 0.2:
					wrong.append("%.0f/%.0f %.2f" % [a, n, stands.y - (hit.position.y if hit else -INF)])
	test.check("Passanten stehen in Vorhalle und Hausbahnsteig auf dem Boden", wrong.is_empty() and looked > 80, "%d Stellen auf Fußwegen, daneben: %s" % [looked, wrong.slice(0, 8)])

## Die Spielfigur geht vom Vorplatz zur Tür, durch die ganze Vorhalle, über die Stufen am Rand und auf den Hausbahnsteig
func _check_walk(test: Node) -> void:
	var player: Player = test.main.player
	var home := player.position
	var hidden: Array = test._hide_people(_at(0, 5, 3), 90.0)
	var end: Vector3 = await _go(test, Vector2(0, 8.5), Vector2(0, 0), 260)
	test.check("Haupteingang des Bahnhofs ist erreichbar", absf(end.x) < 0.6 and end.y < 0.7 and absf(end.z - 3.56) < 0.1, "a %.1f, n %.1f, z %.2f" % [end.x, end.y, end.z])
	end = await _go(test, Vector2(-17, 2.4), Vector2(30, 2.4), 400)
	test.check("Vorhalle ist durchgehend", end.x > 25.0 and absf(end.z - 3.56) < 0.1, "a %.1f, n %.1f, z %.2f" % [end.x, end.y, end.z])
	end = await _go(test, Vector2(-47.5, -25.5), Vector2(-10, -25.5), 300)
	test.check("Hausbahnsteig ist begehbar", end.x > -20.0 and absf(end.z - 2.87) < 0.1, "a %.1f, n %.1f, z %.2f" % [end.x, end.y, end.z])
	test._show_people(hidden)
	player.position = home
	await test.ticks(20)

## Von einer Stelle geradeaus auf eine andere zu, zurück kommt die Lage am Ende: a, n, z
func _go(test: Node, from: Vector2, to: Vector2, count: int) -> Vector3:
	var player: Player = test.main.player
	var start := _at(from.x, from.y, 0)
	player.position = Terrain.walk(start.x, start.z) + Vector3.UP * 0.1
	await test.ticks(20)
	var way := _at(to.x, to.y, 0) - start
	test.main.camera_rig.yaw = atan2(-way.x, -way.z)
	Input.action_press("vor")
	Input.action_press("rennen")
	await test.ticks(count)
	Input.action_release("vor")
	Input.action_release("rennen")
	await test.ticks(20)
	var p := Crowd.flat(player.position) - CENTRE
	return Vector3(p.dot(ALONG), p.dot(OUT), player.position.y)

func sheets(test: Node, camera: Camera3D) -> void:
	for id: String in VIEWS:
		var v: Array = VIEWS[id]
		camera.look_at_from_position(_at(v[0], v[1], v[2]), _at(v[3], v[4], v[5]))
		await test.ticks(20)
		await test.shot("bahnhof_" + id)
