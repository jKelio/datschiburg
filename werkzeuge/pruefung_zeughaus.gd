extends RefCounted
## Prüfungen von Zeughaus und Schaezlerpalais: godot --path . -- --test --nur-zeughaus
## Alle Sollwerte stammen aus dem amtlichen Gebäudemodell, nicht aus den Bauskripten.

const HEIGHTS := {  # Stellen auf den Dächern: Ost, Nord, Höhe
	zeughaus = [[-109.5, -324.5, 23.74], [-114.5, -324.5, 21.81], [-106.5, -300.0, 22.67], [-112.5, -290.0, 19.85], [-80.0, -294.0, 19.87], [-80.0, -303.0, 19.67],
		[-66.0, -296.0, 21.27], [-66.0, -303.5, 20.56], [-98.69, -307.3, 23.22]],
	schaezlerpalais = [[91.7, -438.3, 24.42], [88.7, -433.7, 25.92], [83.7, -440.2, 24.96], [59.7, -434.6, 23.29], [33.4, -439.8, 23.61], [65.7, -436.8, 22.42],
		[37.9, -440.6, 23.73], [4.5, -449.7, 24.18], [10.1, -444.4, 23.90], [53.0, -445.5, 20.50], [73.0, -441.5, 16.60]],
}
const WALLS := {  # Blick waagerecht auf eine Wand: Ost, Nord, Höhe, Richtung (Ost, Nord), Abstand bis zur Wand
	zeughaus = [[-40.0, -297.0, 10.0, -1.0, 0.0, 18.33], [-40.0, -304.0, 10.0, -1.0, 0.0, 18.48], [-109.2, -345.0, 10.7, 0.0, 1.0, 9.27], [-130.0, -300.0, 10.7, 1.0, 0.0, 13.04],
		[-130.0, -325.0, 10.0, 1.0, 0.0, 10.69], [-80.0, -280.0, 10.7, 0.0, -1.0, 10.34], [-80.0, -320.0, 10.7, 0.0, 1.0, 13.48], [-90.0, -324.0, 10.7, -1.0, 0.0, 13.43]],
	schaezlerpalais = [[109.1, -438.6, 14.6, -0.9786, -0.2057, 11.95], [106.5, -426.1, 14.6, -0.9786, -0.2057, 11.97], [83.1, -417.0, 14.6, 0.1769, -0.9842, 10.01],
		[34.4, -425.8, 14.6, 0.1769, -0.9842, 9.97], [-1.8, -432.3, 14.6, 0.1769, -0.9842, 9.98], [-2.7, -432.0, 14.6, -0.491, -0.8712, 10.04], [7.1, -464.0, 14.6, -0.1776, 0.9841, 9.99],
		[-25.0, -446.0, 10.0, 1.0, 0.0, 14.51], [55.6, -451.5, 12.4, 0.0, 1.0, 1.70], [87.0, -447.5, 18.6, 0.0, 1.0, 1.72]],
}
const NEIGHBOURS := {  # amtliche Häuser daneben, die stehen bleiben müssen
	zeughaus = [Vector2(-80.5, -331.4), Vector2(-79.0, -283.9), Vector2(-128.3, -322.6), Vector2(-122.9, -285.6), Vector2(-130.0, -309.0), Vector2(-79.1, -271.4)],
	schaezlerpalais = [Vector2(92.6, -461.2), Vector2(-3, -423), Vector2(46, -449), Vector2(-40, -467), Vector2(-17, -417), Vector2(-13, -483), Vector2(-2, -488), Vector2(71, -481), Vector2(94, -480), Vector2(54, -477)],
}
const WAYS := {  # Wege, die offen sein müssen: Ost, Nord
	"Hof des Zeughauses" = [Vector2(-57, -316), Vector2(-72, -316), Vector2(-99, -319)],
	"Gehweg vor dem Schaezlerpalais" = [Vector2(100, -443), Vector2(96.5, -426)],
	"Freitreppe im Rokokogarten" = [Vector2(11, -457.2), Vector2(10.2, -452.3)],
}

var test: Node
var space: PhysicsDirectSpaceState3D

func run(node: Node) -> void:
	test = node
	space = test.main.get_world_3d().direct_space_state
	await test.ticks(2)
	for id: String in HEIGHTS:
		var scene := _scene(id)
		test.check("%s steht in der Stadt" % id, scene != null)
		if scene:
			_check_shape(id, scene)
			_check_surroundings(id, scene)
	_check_michael()
	_check_portal()
	for id: String in WAYS:
		var rest := await _walk(WAYS[id])
		test.check("%s ist begehbar" % id, rest < 1.0, "%.1f m vor dem Ziel" % rest)

func _scene(id: String) -> Node3D:
	for n in test.main.city.get_children():
		if n.scene_file_path.ends_with("/%s.glb" % id):
			return n
	return null

func _bodies(scene: Node) -> Array[RID]:
	var out: Array[RID] = []
	out.assign(scene.find_children("*", "StaticBody3D", true, false).map(func(b): return b.get_rid()))
	return out

func _hit(from: Vector3, to: Vector3, without: Array[RID] = []) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, without))

func _down(at: Vector2, without: Array[RID] = []) -> float:
	var hit := _hit(Vector3(at.x, 60, -at.y), Vector3(at.x, -10, -at.y), without)
	return hit.position.y if hit else -10.0

## Dächer und Wände dort, wo sie das amtliche Modell hat
func _check_shape(id: String, scene: Node3D) -> void:
	var off := 0.0
	var where := ""
	for spot: Array in HEIGHTS[id]:
		var by := absf(_down(Vector2(spot[0], spot[1])) - spot[2])
		if by > off:
			off = by
			where = "bei %.0f, %.0f" % [spot[0], spot[1]]
	test.check("%s: Dächer auf amtlicher Höhe" % id, off < 0.35, "höchstens %.2f m daneben %s" % [off, where])
	off = 0.0
	var own := _bodies(scene)
	for look: Array in WALLS[id]:
		var from := Vector3(look[0], look[2], -look[1])
		var distance: float = look[5]
		var hit := _hit(from, from + Vector3(look[3], 0, -look[4]) * distance * 1.5)
		var by := absf(from.distance_to(hit.position) - distance) if hit and hit.rid in own else 99.0
		if by > off:
			off = by
			where = "von %.0f, %.0f" % [look[0], look[1]]
	test.check("%s: Wände auf amtlicher Flucht" % id, off < 0.4, "höchstens %.2f m daneben %s" % [off, where])

## Das amtliche Haus darunter ist weg, die Nachbarn sind noch da, und weder Verkehr noch Möbel stehen im Bau
func _check_surroundings(id: String, scene: Node3D) -> void:
	var own := _bodies(scene)
	var rings: Array = test.main.city.data.auslassen.map(func(r): return PackedVector2Array(r.map(func(p): return Vector2(p[0], p[1]))))
	var ring: PackedVector2Array
	for r: PackedVector2Array in rings:
		if Geometry2D.is_point_in_polygon(Vector2(HEIGHTS[id][0][0], HEIGHTS[id][0][1]), r):
			ring = r
	var double := []
	var points := 0
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	for i in int(box.size.x / 3.0):
		for k in int(box.size.y / 3.0):
			var at := box.position + Vector2(i + 0.5, k + 0.5) * 3.0
			if Geometry2D.is_point_in_polygon(at, ring):
				points += 1
				if _down(at, own) > Terrain.height(at.x, -at.y) + 1.0:
					double.append(at)
	test.check("%s: kein amtliches Haus steckt darin" % id, points > 40 and double.is_empty(), "%d Stellen, doppelt: %s" % [points, double.slice(0, 3)])
	var gone: Array = NEIGHBOURS[id].filter(func(at): return _down(at) < Terrain.height(at.x, -at.y) + 2.5)
	test.check("%s: die Nachbarn stehen noch" % id, gone.is_empty(), "%d, es fehlen %s" % [NEIGHBOURS[id].size(), gone])
	var data: Dictionary = test.main.city.data
	var street: Dictionary = (load("res://assets/stadt/strassenraum.json") as JSON).data
	var inside := []
	for list: Array in [data.baeume, data.laternen, data.parkplaetze]:
		inside.append_array(list.filter(func(e): return Geometry2D.is_point_in_polygon(Vector2(e[0], e[1]), ring)))
	inside.append_array(street.moebel.filter(func(e): return Geometry2D.is_point_in_polygon(Vector2(e[1], e[2]), ring)))
	inside.append_array(street.masten.filter(func(e): return Geometry2D.is_point_in_polygon(Vector2(e[0], e[1]), ring)))
	test.check("%s: nichts steht im Bau" % id, inside.is_empty(), "" if inside.is_empty() else str(inside.slice(0, 3)))
	# Freiraum für Autos: 2 m breit und 1,2 m hoch über jeder Spur in der Nähe
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = Vector3(2.0, 1.2, 2.0)
	var near := 0
	var blocked := []
	for lane in Traffic.lanes:
		for p in lane.points:
			if box.grow(25.0).has_point(Vector2(p.x, -p.y)):
				near += 1
				query.transform.origin = Terrain.on(p.x, p.y, 1.1)
				if space.intersect_shape(query).any(func(hit): return hit.rid in own):
					blocked.append(Vector2(p.x, -p.y))
	test.check("%s: Fahrspuren daneben sind frei" % id, near > 10 and blocked.is_empty(), "%d Stellen, versperrt: %s" % [near, blocked.slice(0, 3)])

## Die Gruppe steht frei auf dem Portalgesims und trägt die Farben der Bronze
func _check_michael() -> void:
	var group := _scene("michaelsgruppe")
	if group == null:
		test.check("Michaelsgruppe steht über dem Portal", false)
		return
	var part: MeshInstance3D = group.find_children("*", "MeshInstance3D", true, false)[0]
	var box := part.global_transform * part.mesh.get_aabb()
	var standing := _hit(Vector3(-57.9, 9.0, 300.1), Vector3(-57.9, 4.0, 300.1))  # das Gesims darunter
	var ledge: float = standing.position.y if standing else 0.0
	test.check("Michaelsgruppe steht über dem Portal", absf(ledge - 7.35) < 0.15 and absf(box.end.y - 12.3) < 0.2 and box.end.x < -55.5 and box.get_center().distance_to(Vector3(-57.6, box.get_center().y, 300.1)) < 1.0,
		"Gesims %.2f, Schwertspitze %.2f" % [ledge, box.end.y])
	test.check("Michaelsgruppe ist aus Bronze", part.get_surface_override_material(0) == test.main.city.materials.Stein)

## Der Umriss des Palais in gebiet_bauen.gd hat einen Schlitz, damit seine Wand Drähte trägt. Ohne ihn stünde ein Mast vor dem Portal
func _check_portal() -> void:
	var masts: Array = (load("res://assets/stadt/strassenraum.json") as JSON).data.masten
	var close := masts.filter(func(e): return Vector2(e[0], e[1]).distance_to(Vector2(97.0, -434.8)) < 8.0)
	test.check("Vor dem Portal des Palais steht kein Mast", masts.size() > 100 and close.is_empty(), str(close))

## Läuft die Stationen ab, springt über niedrige Zäune und liefert den Abstand, der am Ende übrig bleibt
func _walk(stations: Array) -> float:
	var player: Player = test.main.player
	player.position = Terrain.on(stations[0].x, -stations[0].y, 0.1)
	await test.ticks(20)
	var rest := 0.0
	Input.action_press("vor")
	for goal: Vector2 in stations.slice(1):
		var stuck := 0
		for i in 400:
			var before := player.position
			var way := Vector3(goal.x, 0, -goal.y) - before
			rest = Vector2(way.x, way.z).length()
			if rest < 0.7 or stuck > 8:
				break
			test.main.camera_rig.yaw = atan2(-way.x, -way.z)
			await test.ticks(6)
			if player.position.distance_to(before) < 0.15:
				stuck += 1
				Input.action_press("springen")
				await test.ticks(40)
				Input.action_release("springen")
		if rest >= 0.7:
			break
	Input.action_release("vor")
	return rest
