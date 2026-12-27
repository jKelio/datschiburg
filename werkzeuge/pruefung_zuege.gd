extends RefCounted
## Prüfungen der Züge: --test --nur-zuege. Alle Wagen auf zwei Bögen: --fotos --zuege

var test: Node
var _space: PhysicsDirectSpaceState3D

func run(node: Node) -> void:
	test = node
	_space = test.main.get_world_3d().direct_space_state
	_check_models()
	_check_gauge()
	_check_bed()
	_check_stops()
	_check_traffic()
	await _check_brake()
	await _check_travellers()

## Stimmen Längen, Achsen und Türen in Train.WAGONS mit den Netzen überein?
func _check_models() -> void:
	var wrong := []
	for id: String in Train.WAGONS:
		var spec: Dictionary = Train.WAGONS[id]
		var mesh := Train.wagon(id).mesh
		var box := mesh.get_aabb()
		for end in 2:
			var there: float = [-box.end.z, -box.position.z][end]
			if absf(there - spec.ends[end]) > 0.06:
				wrong.append("%s endet bei %.2f statt %.2f" % [id, there, spec.ends[end]])
		var data := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var kinds: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
		var more: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		var axles := {}
		var doors := {}
		for i in points.size():
			if roundi(kinds[i].x) == 2:
				axles[snappedf(more[i].x, 0.01)] = true
			elif roundi(kinds[i].x) == 1:
				for d: float in spec.doors:
					if absf(-points[i].z - d) < spec.half + 0.02:
						doors[d] = maxf(doors.get(d, 0.0), absf(-points[i].z - d))
		for d: float in spec.doors:
			if absf(doors.get(d, 0.0) - spec.half) > 0.03:
				wrong.append("%s hat bei %.2f keine Tür" % [id, d])
		for p: float in spec.pivots:
			if not axles.keys().any(func(a: float) -> bool: return a > p and a < p + 1.8) or not axles.keys().any(func(a: float) -> bool: return a < p and a > p - 1.8):
				wrong.append("%s hat bei %.2f kein Drehgestell" % [id, p])
	test.check("Zugtabelle passt zu den Modellen", wrong.is_empty(), "%d Wagen %s" % [Train.WAGONS.size(), wrong.slice(0, 6)])
	var long := Train.KINDS.keys().filter(func(k: String) -> bool: return Train.length_of(Train.KINDS[k].wagons) > 215.0)
	test.check("Kein Zug ist länger als seine Halteplätze", long.is_empty(), str(Train.KINDS.keys().map(func(k: String) -> String: return "%s %.0f m" % [k, Train.length_of(Train.KINDS[k].wagons)])))

## Das Gelände darf neben keinem Gleis über das Schotterbett ragen. An der Stützmauer liegt es davor unten und dahinter unter dem Schotter.
func _check_bed() -> void:
	var data := Rails.data()
	var area := City.AREA.grow(-12.0)  # am Rand geht es in das grobe Umland über
	var high := []
	var looked := 0
	for piece: Array in data.gleise:
		var a: Array = data.knoten[piece[0]]
		var b: Array = data.knoten[piece[1]]
		var way := Vector2(b[0] - a[0], a[1] - b[1]).normalized()
		var p := Vector2(a[0], -a[1])
		if not area.has_point(p):
			continue
		for side: float in [-1.7, -1.2, 0.0, 1.2, 1.7]:
			var at := p + Vector2(-way.y, way.x) * side
			looked += 1
			if not Terrain.on_bridge(at) and Terrain.height(at.x, at.y) > a[2] - (0.0 if absf(side) < 1.5 else 0.05):
				high.append("%.0f / %.0f um %.2f m" % [at.x, -at.y, Terrain.height(at.x, at.y) - a[2]])
	test.check("Kein Boden ragt durch das Schotterbett", high.is_empty(), "%d Stellen, zu hoch: %d %s" % [looked, high.size(), high.slice(0, 6)])
	var wrong := []
	looked = 0
	var wall: Array = data.mauer
	for i in range(1, wall.size() - 1):
		var out := Vector2(wall[i - 1][1] - wall[i + 1][1], wall[i - 1][0] - wall[i + 1][0]).normalized()  # zur Stadt hin
		for side: float in [-2.5, -2.0, -1.5, -1.0, -0.5, -0.1, 0.1, 0.5, 1.0, 1.5, 2.0, 2.5, 2.8]:
			var at := Vector2(wall[i][0], -wall[i][1]) + out * side
			if not area.has_point(at):
				continue
			looked += 1
			var ground := Terrain.height(at.x, at.y)
			if side < 0.0 and ground > wall[i][3] + 0.6 or side > 0.0 and ground > wall[i][2] - 0.05:
				wrong.append("%.0f / %.0f, %.1f m daneben: %.2f" % [at.x, -at.y, side, ground])
	test.check("Stützmauer verdeckt den Absatz neben Gleis 12", looked > 500 and wrong.is_empty(), "%d Stellen, falsch: %d %s" % [looked, wrong.size(), wrong.slice(0, 6)])

## Auf allen Fahrwegen muss ein Zug Platz haben: 3 m breit, bis 4,6 m über den Schienen. Die Kästen überlappen sich.
func _check_gauge() -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	query.shape.size = Vector3(3.0, 4.15, 5.0)
	query.collision_mask = 1
	var blocked := {}
	var looked := 0
	for r in Railway.routes:
		for s in range(3, int(r.length) - 3, 3):
			var p := r.at(s)
			if not City.AREA.grow(400.0).has_point(Crowd.flat(p)) or City.AREA.grow(12.0).has_point(Crowd.flat(p)) and not City.AREA.grow(-12.0).has_point(Crowd.flat(p)):
				continue  # am Rand stehen nur die unsichtbaren Wände für die Spielfigur
			looked += 1
			query.transform = Transform3D(Basis.looking_at(r.at(s + 1.0) - r.at(s - 1.0)), p + Vector3.UP * 2.55)
			for hit in _space.intersect_shape(query, 8):
				if hit.collider.get_parent() is Train:
					continue
				blocked.get_or_add(r.name, []).append("%d %s (%.0f/%.0f)" % [s, _name_of(hit.collider), p.x, -p.z])
				break
	for name: String in blocked:
		print("   ", name, " ", blocked[name].size(), " ", blocked[name].slice(0, 5))
	test.check("Kein Hindernis auf den Fahrwegen", blocked.is_empty(), "%d Stellen, versperrt: %s" % [looked, blocked.keys()])

func _name_of(node: Node) -> String:
	while node.get_parent() and str(node.name).begins_with("@"):
		node = node.get_parent()
	return node.name

## Jeder Zug nach Plan steht so, dass seine Türen am Bahnsteig sind: höchstens 0,35 m Spalt und 0,2 m Stufe
func _check_stops() -> void:
	var wrong := []
	var least := {}
	for service: Array in Railway.PLAN:
		for kind: String in service[1]:
			var route: Railway.Route = Railway.routes.filter(func(r: Railway.Route) -> bool: return r.name == service[0])[0]
			var t := Train.new()
			t.setup(kind, route, 300.0)
			if t.stop < INF:
				t.look_for_platforms()
				t.front = t.stop
				var doors := t.exits()
				least["%s %s" % [service[0], kind]] = doors.size()
				if doors.size() < 6:
					wrong.append("%s %s: nur %d Türen" % [service[0], kind, doors.size()])
				for door: Array in doors:
					var p := Crowd.flat(door[0])
					var there := Platforms.under(p + door[1] * 0.35)
					if there.is_empty() or absf(Rails.platform_height(there, p) - door[0].y) > 0.2 and there.name != "8/9":
						wrong.append("%s %s: Tür bei %.0f/%.0f" % [service[0], kind, p.x, -p.y])
			t.free()
	test.check("Türen liegen am Bahnsteig", wrong.is_empty(), "%d Halte, Türen: %s %s" % [least.size(), least, wrong.slice(0, 5)])

## Steht jemand auf dem Gleis, pfeift der Zug und bremst. Reicht der Weg nicht, springt die Spielfigur zur Seite.
func _check_brake() -> void:
	var player: Player = test.main.player
	var home := player.position
	var railway: Railway = test.main.railway
	var whistles := [0]
	var count := func(_t: Train): whistles[0] += 1
	railway.whistled.connect(count)
	for far: float in [130.0, 12.0]:
		var t: Train = null
		for i in 4000:  # einen Zug abpassen, der gleich durch das Gebiet fährt
			for o in Railway.trains:
				if o.speed > 12.0 and o.go > o.front + 260.0 and City.AREA.grow(-60.0).has_point(Crowd.flat(o.route.at(o.front))) and City.AREA.grow(-60.0).has_point(Crowd.flat(o.route.at(o.front + 200.0))) \
						and Platforms.under(Crowd.flat(o.route.at(o.front + far)) + Vector2(4, 0)).is_empty():
					t = o
			if t:
				break
			railway._run(0.25)
		if t == null:
			test.check("Zug für die Bremsprobe gefunden", false)
			break
		var spot := t.route.at(t.front + far)
		player.velocity = Vector3.ZERO
		player.position = spot + Vector3.UP * 0.1
		test.main.camera_rig.yaw = 0.0
		whistles[0] = 0
		var before := t.speed
		var least := INF
		for i in 60 * 14:
			await test.ticks(1)
			var here := Crowd.flat(player.global_position)
			for k in 4:
				least = minf(least, Geometry2D.get_closest_point_to_segment(here, Crowd.flat(t.route.at(t.front)), Crowd.flat(t.route.at(t.front - 12.0))).distance_to(here))
			if t.speed < 0.05 or far < 20.0 and i > 200:
				break
		var gap := Crowd.flat(player.global_position).distance_to(Crowd.flat(t.route.at(t.front)))
		if far > 20.0:
			test.check("Zug bremst vor der Spielfigur", t.speed < 0.05 and gap > 1.5 and gap < 12.0 and whistles[0] > 0, "von %.0f km/h auf %.0f, steht %.1f m davor, %d Pfiffe" % [before * 3.6, t.speed * 3.6, gap, whistles[0]])
		else:
			test.check("Spielfigur springt vor dem Zug zur Seite", least > 1.3 and whistles[0] > 0, "%.0f km/h, kleinster Abstand zur Gleismitte %.2f m" % [before * 3.6, least])
	railway.whistled.disconnect(count)
	player.position = home
	await test.ticks(10)

## Am Bahnsteig warten Leute, steigen ein und aus, und niemand steht zu nah an der Kante
func _check_travellers() -> void:
	var player: Player = test.main.player
	var home := player.position
	var railway: Railway = test.main.railway
	var station: Dictionary = Platforms.list.filter(func(p: Dictionary) -> bool: return p.name == "2/3")[0]
	var here := Platforms.spot(station, Platforms.along(station, Platforms.MIDDLE), 0.5)
	player.position = Terrain.walk(here.x, here.y) + Vector3.UP * 0.1
	await test.ticks(30)
	for i in 4000:  # bis kurz vor die Ankunft eines Zugs an diesem Bahnsteig
		if Railway.trains.any(func(t: Train) -> bool: return t.route.track in station.tracks and not t.served and t.stop - t.front < 60.0 and t.wait <= 0.0 and t.doors <= 0.0):
			break
		railway._run(0.25)
	var all := Crowd.people.filter(func(p: Passerby) -> bool: return p is Traveller)
	var states := {}
	for t: Traveller in all:
		if t.station.name == station.name and t.number % 3 == 0:  # ein Teil kommt mit diesem Zug an
			t.state = Traveller.RIDING
			t.away = true
			t._left = 0.0
		states[t] = t.state
	var moves := {}
	var close := {}
	var stands := 0
	var signals := []
	await test._fast(8)
	for i in 400:
		await test.ticks(12)
		for t: Traveller in all:
			if t.state != states[t]:
				var way := "steigt ein" if t.state == Traveller.RIDING else ("steigt aus" if states[t] == Traveller.PASSING and not t._inward and t.state == Traveller.WAITING else "")
				if way:
					moves[way] = moves.get(way, 0) + 1
				states[t] = t.state
			if t.visible and t.state == Traveller.WAITING and not t.is_walking():
				stands += 1
				var under := Platforms.under(t.here)
				var span := INF
				if not under.is_empty():
					for k in under.ring.size():
						span = minf(span, Geometry2D.get_closest_point_to_segment(t.here, under.ring[k], under.ring[(k + 1) % under.ring.size()]).distance_to(t.here))
				if under.is_empty() or span < 1.0:
					close[t.number] = "%.1f m bei %.0f/%.0f" % [span, t.here.x, -t.here.y]
		if i % 20 == 0:
			for t in Railway.trains:
				for lamp: Array in t.route.lamps:
					if t.front < lamp[1] - 1.0 and t.go > lamp[1] + 1.0 and lamp[1] - t.front < 1100.0 and railway._green[lamp[0]] == 0:
						signals.append("%s bei %.0f" % [t.route.name, lamp[1]])
	await test._fast(1)
	test.check("Reisende steigen ein und aus", moves.get("steigt ein", 0) >= 3 and moves.get("steigt aus", 0) >= 3, "%d Reisende, %s" % [all.size(), moves])
	test.check("Wartende halten Abstand zur Bahnsteigkante", close.is_empty() and stands > 1000, "%d Blicke, zu nah: %s" % [stands, close.values().slice(0, 5)])
	test.check("Signale zeigen freie Fahrt", signals.is_empty(), str(signals.slice(0, 5)))
	var boards: Array = railway.get_children().filter(func(n: Node) -> bool: return n is Departures)[0].boards
	var filled := boards.filter(func(b: Departures.Board) -> bool: return b.at.distance_to(Passerby.viewer) > 130.0 or b.track == 12 or b.lines[1].text.length() > 5 and b.lines[2].text != "" and b.lines[5].text == b.lines[2].text)  # an Gleis 12 fährt nichts
	test.check("Anzeigen nennen Zug und Ziel", boards.size() == 22 and filled.size() == 22, "%d Tafeln, eine zeigt: Gleis %s, %s nach %s" % [boards.size(), boards[2].lines[0].text, boards[2].lines[1].text, boards[2].lines[2].text])
	player.position = home
	await test.ticks(10)

## Zwei Stunden Betrieb im Zeitraffer: Kein Zug kommt einem anderen zu nahe, keiner fährt bei Rot, alle kommen an
func _check_traffic() -> void:
	var railway: Railway = test.main.railway
	var arrived := {}
	var close := {}
	var red := {}
	var longest := 0.0
	var waited := {}
	var most := 0
	var count := 0
	var start := Railway.time
	var at_stop := {}
	for i in int(7200.0 / 0.25):
		var fronts := {}
		for t in Railway.trains:
			fronts[t] = [t.front, t.go]
		railway._run(0.25)
		most = maxi(most, Railway.trains.size())
		count += Railway.trains.size()
		for t in Railway.trains:
			if t.is_standing() and t.wait <= 0.0 and t.doors <= 0.0 and t.front > 300.0:
				waited[t] = waited.get(t, 0.0) + 0.25
				longest = maxf(longest, waited[t])
			else:
				waited.erase(t)
			if t.wait > 0.0 and not at_stop.has(t):
				at_stop[t] = true
				arrived[t.route.name] = arrived.get(t.route.name, 0) + 1
			if t.stop == INF and fronts.has(t) and fronts[t][0] < t.route.halt and t.front >= t.route.halt:
				arrived[t.route.name] = arrived.get(t.route.name, 0) + 1
			if t.front > t.go + 0.05:
				red[t.route.name] = "%.0f statt %.0f" % [t.front, t.go]
		if i % 8 == 0:
			for a in Railway.trains.size():
				for b in range(a + 1, Railway.trains.size()):
					var gap := _gap(Railway.trains[a], Railway.trains[b])
					if gap < 3.4:
						close["%s/%s" % [Railway.trains[a].route.name, Railway.trains[b].route.name]] = "%.1f m bei %.0f/%.0f" % [gap, Railway.trains[a].front, Railway.trains[b].front]
	test.check("Züge kommen sich nie zu nahe", close.is_empty(), str(close))
	test.check("Kein Zug fährt weiter, als er darf", red.is_empty(), str(red))
	test.check("Auf allen Fahrwegen kommen Züge an", arrived.size() == Railway.routes.size() and arrived.values().min() >= 8, str(arrived))
	test.check("Vor Signalen wartet niemand ewig", longest < 240.0, "höchstens %.0f s, im Mittel %.1f Züge unterwegs, höchstens %d" % [longest, count / (7200.0 / 0.25), most])

## Kleinster Abstand der Wagenmitten zweier Züge
func _gap(a: Train, b: Train) -> float:
	var least := INF
	if Crowd.flat(a.route.at(a.front - a.length / 2.0)).distance_to(Crowd.flat(b.route.at(b.front - b.length / 2.0))) > 240.0:
		return least
	for i in range(0, int(a.length) + 1, 8):
		var p := Crowd.flat(a.route.at(maxf(a.front - i, 0.0)))
		for k in range(0, int(b.length) + 1, 8):
			var q := Crowd.flat(b.route.at(maxf(b.front - k, 0.0)))
			var r := Crowd.flat(b.route.at(maxf(b.front - k - 8.0, 0.0)))
			least = minf(least, Geometry2D.get_closest_point_to_segment(p, q, r).distance_to(p))
	return least

## Alle Wagen von schräg vorn und schräg hinten, hoch über der Stadt vor dem Himmel
func sheets(node: Node, camera: Camera3D) -> void:
	test = node
	camera.fov = 40.0
	var names := Train.WAGONS.keys()
	var place := Vector3(0, 300, 0)
	var size := Vector2i(960, 400)
	for page in 2:
		var part := names.slice(page * 7, page * 7 + 7)
		var sheet := Image.create(size.x * 2, size.y * part.size(), false, Image.FORMAT_RGB8)
		for i in part.size():
			var wagon := Train.wagon(part[i], Color("8a3f36") if part[i] == "Lok" else Color("c9ccca"))
			test.main.add_child(wagon)
			for view in 2:
				var open := float(view)
				wagon.set_instance_shader_parameter("zustand", Vector4(open, open, 0.0, 1.0 if view == 0 else -2.0))
				var turn: float = [0.62, PI - 0.62][view]
				var ends: Array = Train.WAGONS[part[i]].ends
				var far: float = 6.0 + (ends[1] - ends[0]) * 0.72
				wagon.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.25 + turn), place)
				camera.look_at_from_position(place + Vector3(1, 0.13, 1).normalized() * far + Vector3.UP * 1.4, place + Vector3.UP * 1.7)
				await test.ticks(3)
				await RenderingServer.frame_post_draw
				var image := camera.get_viewport().get_texture().get_image()
				image.convert(Image.FORMAT_RGB8)
				var high := image.get_width() * size.y / size.x
				image = image.get_region(Rect2i(0, (image.get_height() - high) / 2, image.get_width(), high))
				image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
				sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(view * size.x, i * size.y))
			wagon.free()
		sheet.save_png("%s/zuege_%d.png" % [test.folder, page + 1])
