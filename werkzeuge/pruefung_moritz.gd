extends RefCounted
## Prüfungen von St. Moritz und vom Roten Tor mit den Wassertürmen: --test --nur-moritz

## Ost, Höhe, Nord aus den Dachflächen des amtlichen Gebäudemodells. Vom Oberflächenmodell weicht es dort bis 0,6 m ab.
## Die Kuppel des Kleinen Wasserturms steht nur am Rand in der Liste: In der Mitte ist sie auf drei Fotos 0,6 bis 0,9 m höher als amtlich.
const OFFICIAL := {
	st_moritz = {
		"First im Westen": Vector3(-24.5, 30.2, -230.7), "First im Osten": Vector3(21.2, 30.0, -215.9), "Hochschiff": Vector3(-12.1, 25.1, -230.0),
		"Chor": Vector3(16.5, 25.1, -214.5), "Seitenschiff Nord": Vector3(-10.1, 12.0, -216.8), "Seitenschiff Süd": Vector3(-4.6, 12.1, -233.9),
		"Sakristei": Vector3(20.2, 14.6, -225.9), "Turmhaube": Vector3(15.0, 46.0, -233.0), "Markthalle": Vector3(-29.7, 7.7, -214.4),
		"Halle zur Straße": Vector3(-5.6, 5.8, -204.5), "Laden am Chor": Vector3(17.2, 5.7, -210.1),
	},
	rotes_tor = {
		"Torturm Nord": Vector3(369.5, 25.2, -1000.9), "Torturm Ost": Vector3(372.5, 24.5, -1001.3), "Pultdach am Tor": Vector3(378.9, 7.2, -1002.5),
		"Walmdach": Vector3(392.0, 9.2, -1004.1), "Kleiner Wasserturm": Vector3(405.7, 16.4, -1004.7), "Großer Wasserturm": Vector3(405.4, 20.8, -1012.5),
		"Kastenturm": Vector3(421.8, 19.9, -955.7), "Haus am Hof": Vector3(405.8, 4.3, -994.2), "Flügel zum Spital": Vector3(404.4, 4.6, -986.9),
		"Stadtmauer": Vector3(350.4, 6.8, -1011.0), "Langer Flügel": Vector3(396.1, 6.5, -1020.1),
	},
}
const REACH := 0.6

var _test: Node

func run(test: Node) -> void:
	_test = test
	for id: String in OFFICIAL:
		_check_place(id)
	await _check_church()
	await _check_footbridge()

## Steht der Bau auf seinem amtlichen Platz, allein und ohne Bäume, Laternen und Masten darin?
func _check_place(id: String) -> void:
	var parts: Array = _test.main.city.get_children().filter(func(n): return n.scene_file_path.get_file() == id + ".glb")[0].find_children("*", "StaticBody3D", true, false)
	var bodies: Array[RID] = []
	bodies.assign(parts.map(func(b): return b.get_rid()))
	var wrong := PackedStringArray()
	for spot: String in OFFICIAL[id]:
		var want: Vector3 = OFFICIAL[id][spot]
		var hit := _down(want.x, -want.z)
		if hit.is_empty() or hit.rid not in bodies or absf(hit.position.y - want.y) > REACH:
			wrong.append("%s %s statt %.1f" % [spot, "%.1f" % hit.position.y if hit else "nichts", want.y])
	_test.check(id + " steht auf dem amtlichen Platz", wrong.is_empty(), ", ".join(wrong) if wrong else "%d Dächer bis %.1f m genau" % [OFFICIAL[id].size(), REACH])
	var box := AABB()
	for body: StaticBody3D in parts:
		var part: MeshInstance3D = body.get_parent()
		box = part.global_transform * part.get_aabb() if box.size == Vector3.ZERO else box.merge(part.global_transform * part.get_aabb())
	var double := {}
	var under := 0
	for x in range(ceili(box.position.x), floori(box.end.x), 2):
		for z in range(ceili(box.position.z), floori(box.end.z), 2):
			var hit := _down(x, z)
			if hit and hit.rid in bodies:
				under += 1
				var below := _down(x, z, bodies)
				if below and below.position.y > maxf(hit.position.y - 3.0, Terrain.height(x, z) + 1.0):  # Nachbarn reichen nur unter die Traufe
					double[Vector2i(x, -z)] = snappedf(below.position.y, 0.1)
	_test.check("Kein amtliches Haus steckt in " + id, double.is_empty() and under > 100, "%d Stellen%s" % [under, ", doppelt bei " + str(double) if double else ""])
	var street: Dictionary = (load("res://assets/stadt/strassenraum.json") as JSON).data
	var inside := PackedStringArray()
	for kind: Array in [["Baum", _test.main.city.data.baeume], ["Laterne", _test.main.city.data.laternen], ["Mast", street.masten]]:
		for spot: Array in kind[1]:
			var hit := _down(spot[0], -spot[1], [], 0.5)
			if hit and hit.rid in bodies:
				inside.append("%s bei %.0f, %.0f" % [kind[0], spot[0], spot[1]])
	_test.check("Nichts wächst durch " + id, inside.is_empty(), ", ".join(inside))
	var open := _open_walls(parts)
	_test.check("Alle Wände von %s reichen bis in den Boden" % id, open.is_empty(), ", ".join(open.slice(0, 6)))
	var tight := {}
	var near := 0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = Vector3(2.7, 2.8, 1.0)
	for tram: Tram in _test.main.trams:
		for i in range(0, int(tram.curve.get_baked_length()), 1):
			var at := tram.curve.sample_baked(i)
			if box.grow(3.0).has_point(Vector3(at.x, box.position.y + 1.0, at.z)):
				near += 1
				var ahead := tram.curve.sample_baked(i + 0.5) - at
				query.transform = Transform3D(Basis.looking_at(Vector3(ahead.x, 0, ahead.z)), Terrain.on(at.x, at.z, 1.9))
				if _space().intersect_shape(query, 8).any(func(h): return h.rid in bodies):
					tight[Vector2i(at.x, -at.z)] = true
	if near:
		_test.check("Die Bahn kommt an %s vorbei" % id, tight.is_empty(), "eng bei " + str(tight.keys()) if tight else "")

## Wände, die knapp über dem Gelände enden und unter denen man hindurchsähe
func _open_walls(parts: Array) -> PackedStringArray:
	var open := PackedStringArray()
	for body: StaticBody3D in parts:
		var part: MeshInstance3D = body.get_parent()
		var faces := part.global_transform * part.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var three := [faces[i], faces[i + 1], faces[i + 2]]
			var normal: Vector3 = (three[2] - three[0]).cross(three[1] - three[0])
			if normal.length() < 0.6 or absf(normal.y) > 0.3 * normal.length():
				continue
			three.sort_custom(func(a, b): return a.y < b.y)
			var edge: Vector3 = three[1] - three[0]
			var foot: Vector3 = three[0] + edge / 2.0
			var gap := foot.y - Terrain.height(foot.x, foot.z)
			if gap < 0.05 or gap > 1.5 or edge.length() < 0.3 or absf(edge.y) > 0.5 * edge.length():
				continue
			var out := Vector3(normal.x, 0, normal.z).normalized()
			foot.y -= minf(gap, 0.1) * 0.9
			var beside := foot + out * 0.05
			# Strahlen treffen nur Vorderseiten: unten hindurch von beiden Seiten, neben Laibungen von oben auf die Fensterbank
			var rays := [[foot + out * 2.0, foot - out * 1.5], [foot - out * 1.5, foot + out * 2.0], [beside + Vector3.UP * 0.4, beside]]
			if rays.all(func(r): return _space().intersect_ray(PhysicsRayQueryParameters3D.create(r[0], r[1], 1)).is_empty()):
				open.append("%.1f, %.1f fehlen %.2f m" % [foot.x, -foot.z, gap])
	return open

## Portale, Stufen und Markthalle von St. Moritz. Achskoordinaten wie in moritz.py: x am First entlang nach Osten, y nach Norden
func _check_church() -> void:
	var turn := deg_to_rad(17.81)
	var corner := Vector2(-35.88, -234.5)
	var place := func(x: float, y: float) -> Vector2: return corner + Vector2(x, y).rotated(turn)
	var axis := func(at: Vector3) -> Vector2: return (_flat(at) - corner).rotated(-turn)
	var end: Vector3 = await _walk(place.call(-7.0, 0.0), place.call(1.5, 0.0))
	var at: Vector2 = axis.call(end)
	_test.check("Stufen zum Westportal von St. Moritz", absf(end.y - 0.6) < 0.1 and at.x > -0.2 and at.x < 0.3 and absf(at.y) < 1.3, "%.2f m hoch, %.1f m vor der Tür" % [end.y, 0.32 - at.x])
	end = await _walk(place.call(24.4, 24.5), place.call(24.4, 11.0))
	at = axis.call(end)
	_test.check("Durch die Markthalle zum Nordportal", absf(end.y - 0.35) < 0.1 and at.y < 12.0 and at.y > 11.5 and absf(at.x - 24.4) < 1.0, "%.2f m hoch, %.1f m vor der Tür" % [end.y, at.y - 11.48])
	end = await _walk(place.call(54.0, 18.6), place.call(-1.0, 18.6))
	_test.check("Längs durch die Markthalle", _flat(end).distance_to(place.call(-1.0, 18.6)) < 1.0, "%.1f m vor dem Ziel" % _flat(end).distance_to(place.call(-1.0, 18.6)))
	var spots := [[4.3, 17.4, false], [49.2, 17.2, false]]  # die Bänke an den Enden der Halle, dann zwischen den Pfeilern Sitz, Lücke, Sitz
	for i in 10:
		var x := 3.535 + 4.645 * i
		for spot: Array in [[x + 0.62, i == 4], [x + 2.32, true], [x + 4.03, i == 4]]:  # im Durchgang fehlen die Sitze
			spots.append([spot[0], 20.14 + 0.005 * (50.6 - x), spot[1]])
	var wrong := spots.filter(func(s): return Crowd.is_free(Terrain.on(place.call(s[0], s[1]).x, -place.call(s[0], s[1]).y)) != s[2])
	_test.check("Passanten gehen um die Sitze in der Markthalle", wrong.is_empty(), "%d Stellen, falsch: %s" % [spots.size(), wrong])
	var walls: Array = _test.main.city.find_children("Moritz_scheu", "MeshInstance3D", true, false)
	_test.check("Die Wände um die Sitze sieht und spürt sonst niemand", walls.size() == 1 and not walls[0].visible and walls[0].get_child(0).collision_layer == Furniture.SHY)

## Der Steg zur Haustür des Brunnenmeisterhauses. Das Spielgebiet endet einen Meter vor der Tür
func _check_footbridge() -> void:
	var door := Vector2(395.85, -996.81)
	var out := Vector2(-0.9156, 0.402)
	var end: Vector3 = await _walk(door + out * 7.0, door)
	var gap := (_flat(end) - door).dot(out)
	_test.check("Über den Steg zum Brunnenmeisterhaus", gap < 2.2 and absf(end.y - (-5.22 - 0.14 * gap)) < 0.1, "%.1f m vor der Tür, %.2f m hoch" % [gap, end.y])

## Rennt geradeaus von einem Punkt (Ost, Nord) zum anderen und meldet, wo die Figur ankommt
func _walk(from: Vector2, to: Vector2) -> Vector3:
	var player: Player = _test.main.player
	var start := Terrain.on(from.x, -from.y, 0.1)
	for tram: Tram in _test.main.trams:  # vor der Halle liegt das Gleis, eine Bahn schöbe die Figur weg
		if tram.position_of_head().distance_to(start) < 160.0:
			tram.offset = fposmod(tram.offset + 500.0, tram.curve.get_baked_length())
	await _test.ticks(6)  # ferne Bahnen rücken nur bei jedem fünften Takt nach
	player.position = start
	await _test.ticks(3)
	var hidden: Array = _test._hide_people(player.position, 80.0)
	_test.main.camera_rig.yaw = atan2(from.x - to.x, to.y - from.y)
	Input.action_press("vor")
	Input.action_press("rennen")
	for i in 900:
		await _test.ticks(1)
		if _flat(player.position).distance_to(to) < 0.5:
			break
	Input.action_release("vor")
	Input.action_release("rennen")
	await _test.ticks(20)
	_test._show_people(hidden)
	return player.position

static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, -at.z)

func _space() -> PhysicsDirectSpaceState3D:
	return _test.main.get_world_3d().direct_space_state

## Oberste Fläche an einer Stelle (Ost, Süd), ohne die Körper in skip und nur ab der Höhe lowest über dem Boden
func _down(x: float, z: float, skip: Array[RID] = [], lowest := -1.0) -> Dictionary:
	return _space().intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 90.0, z), Terrain.on(x, z, lowest), 1, skip))
