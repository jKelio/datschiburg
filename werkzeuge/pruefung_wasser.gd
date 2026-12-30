extends RefCounted
## Prüfungen von Strömung, Schwimmen und Ausstieg: --test --nur-wasser

var _test: Node

func run(test: Node) -> void:
	_test = test
	_check_flow()
	_check_exits()
	await _check_swim()
	await _check_afloat()

## Fließt es überall in die Richtung, in der OpenStreetMap den Lauf gezeichnet hat, und nirgends unglaubwürdig schnell?
func _check_flow() -> void:
	var points: PackedVector3Array = Quays.surface.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var flow: PackedVector2Array = Quays.surface.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var ground: PackedVector2Array = Quays.surface.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var still := 0
	var middle := 0
	var most := 0.0
	var shallow := 0
	var apart := 0.0
	for i in points.size():
		var p := Crowd.flat(points[i])
		if Quays.depth(p) < 0.8:
			continue
		middle += 1
		still += int(flow[i].length() < 0.2)
		most = maxf(most, flow[i].length())
		shallow += int(flow[i].length() >= 0.2 and ground[i].x < Player.WADE)
		if middle % 40 == 0:
			var here := Water.at(p)
			apart = maxf(apart, absf(here.x - points[i].y) + Vector2(here.y, here.z).distance_to(flow[i]) + absf(here.w - ground[i].x))
	_test.check("Das Wasser fließt", middle > 8000 and still < middle * 0.2 and most < 3.0, "%d Stellen, %.0f %% in Teichen und Becken, höchstens %.1f m/s" % [middle, 100.0 * still / middle, most])
	_test.check("Bild und Physik haben dieselbe Strömung", apart < 0.02, "größter Unterschied %.3f" % apart)
	_test.check("Fast überall tief genug zum Schwimmen", shallow < middle * 0.02, "an %.1f %% der Stellen kann man stehen" % (100.0 * shallow / middle))
	var uphill := 0.0
	var way := 0.0
	for start in range(0, points.size(), 97):  # ein Stück Holz treibt mit: Der Wasserspiegel darf dabei nicht ansteigen
		var p := Crowd.flat(points[start])
		if Quays.depth(p) < 0.8 or Water.flow(p).length() < 0.3:
			continue
		var before := Water.at(p).x
		for step in 40:
			var on := p + Water.flow(p).normalized() * 0.5
			if Quays.depth(on) < 0.3:
				break
			p = on
			way += 0.5
		uphill += maxf(Water.at(p).x - before, 0.0)
	_test.check("Wasser fließt nicht bergauf", way > 1500.0 and uphill / way < 0.004, "%.0f m weit, dabei %.2f m hinauf" % [way, uphill])

## Kommt man aus jedem Kanal wieder heraus? Höchstens so weit muss man bis zur nächsten Stelle treiben oder schwimmen
func _check_exits() -> void:
	var player: Player = _test.main.player
	var exits: Array[Vector2] = []
	var places: Array[Vector2] = []
	for line in Quays.lines:
		for i in range(1, line.points.size() - 1, 4):
			var edge: Vector2 = line.points[i] + City.AREA.position
			var p: Vector2 = edge - line.land[i].normalized() * 0.5
			if Quays.depth(p) < 0.25 or not City.AREA.grow(-6.0).has_point(p) or Water.flow(p).length() < 0.2:
				continue
			places.append(p)
			if not player.landing(Vector3(p.x, Water.at(p).x - Player.AFLOAT, p.y)).is_empty():
				exits.append(p)
	var worst := 0.0
	var spot := Vector2.ZERO
	for p in places:
		var near := INF
		for e in exits:
			near = minf(near, p.distance_squared_to(e))
		if sqrt(near) > worst:
			worst = sqrt(near)
			spot = p
	_test.check("Aus jedem Kanal führt ein Weg hinaus", places.size() > 500 and worst < 45.0, "%d von %d Stellen, die weiteste %.0f m entfernt bei %.0f/%.0f" % [exits.size(), places.size(), worst, spot.x, -spot.y])

func _check_swim() -> void:
	var main: Node = _test.main
	var player: Player = main.player
	var at := Vector2(376, 604)  # Schwalllech
	var level := Water.at(at).x
	player.global_position = Vector3(at.x, level + 1.5, at.y)
	player.velocity = Vector3.ZERO
	main.camera_rig.yaw = PI
	await _test.ticks(100)
	var from := player.global_position
	var flow := Water.flow(Crowd.flat(from))
	_test.check("Im tiefen Wasser schwimmt man", player.swimming and absf(level - Player.AFLOAT - from.y) < 0.15 and player.plunge > 3.0, "Füße %.2f m unter Wasser" % (level - from.y))
	await _test.ticks(120)
	var drift := Crowd.flat(player.global_position - from)
	_test.check("Die Strömung nimmt einen mit", absf(drift.length() / 2.0 - flow.length()) < 0.15 and drift.normalized().dot(flow.normalized()) > 0.95, "%.2f m in 2 s" % drift.length())
	from = player.global_position
	Input.action_press("vor")
	Input.action_press("rennen")
	await _test.ticks(120)
	Input.action_release("rennen")
	Input.action_release("vor")
	var eye: Vector3 = main.camera_rig.camera.global_position if main.camera_rig.get("camera") else main.get_viewport().get_camera_3d().global_position
	_test.check("Die Kamera bleibt über Wasser", eye.y > Water.at(Crowd.flat(player.global_position)).x + 0.2, "%.2f m darüber" % (eye.y - level))
	var up := Crowd.flat(player.global_position - from).dot(-flow.normalized())
	_test.check("Gegen die Strömung kommt man an", up > 1.0, "%.1f m in 2 s" % up)
	Input.action_press("links")  # zur Mauer
	for i in 300:
		await _test.ticks(1)
		if not player.landing().is_empty():
			break
	Input.action_release("links")
	Input.action_press("springen")
	await _test.ticks(3)
	Input.action_release("springen")
	var climbed := player.climbing
	var skeleton: Skeleton3D = player.figure.find_children("*", "Skeleton3D", true, false)[0]
	var head := skeleton.find_bone("Head")
	var low := INF
	for i in 200:
		await _test.ticks(1)
		if not player.climbing:
			break
		low = minf(low, (skeleton.global_transform * skeleton.get_bone_global_pose(head)).origin.y - level)
	await _test.ticks(20)
	_test.check("An der Mauer zieht man sich hoch", climbed and not player.climbing and player.is_on_floor() and Quays.depth(Crowd.flat(player.global_position)) < 0.0, "%.2f m vom Wasser entfernt" % -Quays.depth(Crowd.flat(player.global_position)))
	_test.check("Dabei bleibt der Kopf über Wasser", low > 0.0 and low < 1.0, "mindestens %.2f m" % low)

## Ein Auto im Kanal schwimmt auf, treibt ab und kommt mit R wieder auf die Straße
func _check_afloat() -> void:
	var main: Node = _test.main
	var car: Car = main.cars[1]
	var home := car.global_transform
	var at := Vector2(374.5, 592)
	car.wake()
	car.linear_velocity = Vector3.ZERO
	car.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(at.x, Water.at(at).x + 1.2, at.y))
	await _test.ticks(150)
	var deep := Water.at(Crowd.flat(car.global_position)).x - car.global_position.y
	var from := car.global_position
	await _test.ticks(90)
	_test.check("Ein Auto im Kanal schwimmt", car.afloat and deep > 0.3 and deep < 1.0 and car.global_basis.y.y > 0.9 and from.distance_to(car.global_position) > 0.3, "%.2f m tief, treibt %.1f m in 1,5 s" % [deep, from.distance_to(car.global_position)])
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.global_transform = home
	await _test.ticks(20)
