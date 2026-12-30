extends RefCounted
## Prüfungen der ersten drei Missionen: godot --path . -- --test --nur-missionen
## Abnahmekriterien: production/epics/datschiburg/story-003-erste-missionen.md
## Gefahren wird wie in pruefung_taxi.gd durch Versetzen, die Abläufe selbst laufen echt.

var test: Node
var main: Node
var taxi: Taxi
var story: Missions
var cab: Car
var drive: RefCounted  # pruefung_taxi.gd: Fahrspuren, Halten, Warten, Zusehen und Bilder

func run(node: Node) -> void:
	test = node
	main = test.main
	taxi = main.taxi
	story = main.missions
	cab = main.cars[0]
	var modes := [taxi.process_mode, story.process_mode]
	taxi.process_mode = Node.PROCESS_MODE_INHERIT
	story.process_mode = Node.PROCESS_MODE_INHERIT
	taxi.rng.seed = 1524
	drive = load("res://werkzeuge/pruefung_taxi.gd").new()
	for id: String in ["test", "main", "taxi", "cab"]:
		drive.set(id, get(id))
	await drive._home()
	drive._read_lanes()
	if await _exam() and await _datschi():
		await _plums()
	if main.car:
		main.car.linear_velocity = Vector3.ZERO
		main.toggle_car()
	taxi.booked = null
	taxi.closed = false
	taxi.process_mode = modes[0]
	story.process_mode = modes[1]

func check(label: String, ok: bool, info := "") -> void:
	test.check(label, ok, info)

# ---------------------------------------------------------------- Hilfen

## Was gerade dasteht und was noch folgt
func _said() -> String:
	return " ".join([main.hud._speech.text] + main.hud._queue)

## Neben das Taxi stellen und einsteigen
func _get_in() -> void:
	var door := cab.to_global(Vector3(-1.7, 0, 0))
	main.player.position = Terrain.on(door.x, door.z, 0.05)
	await test.ticks(10)
	main.toggle_car()

func _get_out() -> void:
	if main.car:
		main.car.linear_velocity = Vector3.ZERO
		main.toggle_car()
		await test.ticks(10)

## Zu Fuß neben jemanden
func _beside(who: Passerby) -> void:
	await _get_out()
	for k in 8:
		var p := who.here + Vector2.from_angle(PI / 2.0 + PI / 4.0 * k) * 1.8
		var at := Terrain.walk(p.x, p.y)
		if Crowd.is_free(at) and Crowd.clear(who.position, p - who.here, 1.8) > 1.7:
			main.player.position = at + Vector3.UP * 0.05
			break
	await test.ticks(3)

## Zu Fuß mit den Tasten von Punkt zu Punkt, um Pfeiler und Leute herum. Zurück kommt, wie weit am Ende noch fehlt.
## trail sammelt alle 2 m, wo es langging
func _walk(points: Array, trail := []) -> float:
	var player: Player = main.player
	var turn := 0.0
	Input.action_press("vor")
	Input.action_press("rennen")
	for to: Vector2 in points:
		var close := 0.5 if to == points[-1] else 1.5
		for i in 1800:
			var here := Crowd.flat(player.position)
			var way := to - here
			if way.length() < close:
				break
			if trail.is_empty() or here.distance_to(trail[-1]) > 2.0:
				trail.append(here)
			turn = _way_round(way, turn)
			way = way.rotated(turn)
			main.camera_rig.yaw = atan2(-way.x, -way.y)
			await test.ticks(1)
		if to.distance_to(Crowd.flat(player.position)) >= close:
			print("      zu Fuß: Ziel %s, erreicht %s" % [to.round(), Crowd.flat(player.position).round()])
	Input.action_release("vor")
	Input.action_release("rennen")
	await test.ticks(20)
	return Crowd.flat(player.position).distance_to(points[-1])

## So weit neben der Richtung way geht es an dem vorbei, was gleich im Weg steht, möglichst auf derselben Seite wie eben
func _way_round(way: Vector2, last: float) -> float:
	var from: Vector3 = main.player.position
	var reach := minf(way.length(), 2.2)
	for k in 13:
		var turn := (k + 1) / 2 * 0.22 * (1.0 if (k % 2 == 1) == (last >= 0.0) else -1.0)
		var dir := way.normalized().rotated(turn)
		var free := [-0.18, 0.0, 0.18].all(func(aside: float):
			var at := from + Vector3(-dir.y, 0, dir.x) * aside
			return Crowd.clear(at, dir, reach) > reach - 0.05)
		if free and [0.7, 1.4].all(func(far: float):
				var p := Crowd.flat(from) + dir * minf(far, reach)
				return Crowd.near(p, 0.65).is_empty() and absf(Terrain.walk(p.x, p.y).y - from.y) < 0.5):
			return turn
	return 0.0

## Ist er von dort aus nah genug und ohne Wand dazwischen zu sehen?
func _sees(from: Vector3, who: Passerby) -> bool:
	return who.visible and who.position.distance_to(from) < 30.0 and _is_open(from, who.position + Vector3.UP * 1.3)

## Freie Sicht? In beide Richtungen, denn Hauswände halten Strahlen nur von außen auf
func _is_open(from: Vector3, to: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty() and space.intersect_ray(PhysicsRayQueryParameters3D.create(to, from, 1)).is_empty()

## Jemand stellt sich dazu, und man fragt ihn mit F. Wahr, wenn er zu diesem Ort zeigt und danach das unterbrochene
## Gespräch weitergeht
func _ask(place: String) -> bool:
	var from: Vector3 = main.car.global_position if main.car else main.player.global_position
	var who: Passerby = null
	for k in 16:
		var p := Crowd.flat(from) + Vector2.from_angle(TAU * k / 16.0) * (2.8 if main.car else 1.6)
		if taxi.can_stand(p, cab) and Crowd.clear(from, p - Crowd.flat(from), 1.0) > 0.9 or main.car and taxi.can_stand(p, cab):
			who = drive._stand_at(p)
			break
	await test.ticks(20)
	# Gefragt wird mitten in einem Gespräch. Was fast schon gelesen ist, kommt danach nicht wieder, deshalb erst die nächste
	# Zeile abwarten
	await drive._wait(func(): return main.hud._speech_left > 1.5 or not main.hud._speech.visible, 5.0)
	if not (main.hud._in_talk and main.hud._speech.visible):
		main.hud.talk(["„Und trödeln Sie nicht!“"])
	var talk: String = main.hud._speech.text
	await drive._key(KEY_F)
	var said: String = main.hud._speech.text
	var shows: bool = Crowd.near(Crowd.flat(from), 8.0).any(func(p: Passerby): return p._showing > 0.0)
	await drive._wait(func(): return main.hud._speech.text != said or not main.hud._speech.visible, 6.0)
	var goes_on: bool = main.hud._speech.visible and main.hud._speech.text == talk
	print("      gefragt: %s, danach: %s" % [said, main.hud._speech.text if main.hud._speech.visible else "nichts"])
	if who:
		main.crowd.remove(who)
		who.queue_free()
	return shows and said == "„%s? Da lang.“" % place and goes_on

## Sekunden vom Punkt from bis in den Umkreis reach von to auf dem schnellsten erlaubten Weg, ohne Halt und mit dem Tempo,
## das der Verkehr dort fährt
func _drive_time(from: Vector2, to: Vector2, reach: float) -> float:
	var near := func(at: Vector2, far: float) -> Array:
		return range(Traffic.lanes.size()).filter(func(i: int): return Array(Traffic.lanes[i].points).any(func(p: Vector2): return p.distance_to(at) < far))
	var goals: Array = near.call(to, reach)
	var open := {}
	for i: int in near.call(from, 20.0):
		open[i] = 0.0
	var done := {}
	while open:
		var best: int = open.keys().reduce(func(a: int, b: int): return a if open[a] <= open[b] else b)
		var time: float = open[best]
		open.erase(best)
		done[best] = true
		if best in goals:
			return time
		var lane: Traffic.Lane = Traffic.lanes[best]
		for v in lane.limits:
			time += lane.step / v
		for n in lane.next:
			if not done.has(n) and time < open.get(n, INF):
				open[n] = time
	return INF

## So weit sind die Handgelenke höchstens von dem entfernt, was er trägt. Die Arme stehen nur in dem Augenblick so da, in
## dem das Skelett gezeichnet wird
func _grip(who: Node3D) -> float:
	await who.figure._skeleton.skeleton_updated
	return _hands_off(who)

func _hands_off(who: Node3D) -> float:
	var bones: Skeleton3D = who.figure._skeleton
	var box: AABB = story.item.get_aabb()
	var most := 0.0
	for id: String in ["hand_l", "hand_r"]:
		var hand: Vector3 = story.item.to_local(bones.global_transform * bones.get_bone_global_pose(bones.find_bone(id)).origin)
		most = maxf(most, hand.distance_to(hand.clamp(box.position, box.end)))
	return most

## Mit der Kiste neben die Tür auf dieser Seite stellen, mit dem Blick zum Wagen
func _to_door(car: Car, side: float) -> void:
	var at := Missions._by_door(car, side, Missions.BEHIND + Vector2(0.4, -0.5))
	main.player.position = Terrain.walk(at.x, at.y) + Vector3.UP * 0.05
	main.player.rotation.y = car.global_rotation.y + side * PI / 2.0
	await test.ticks(20)

## Zusehen, wie who die Kiste ein- oder auslädt. Zurück kommt, wie weit sie höchstens in einem Takt rückt und, solange sie
## durch die Tür geht, wie weit diese mindestens offen ist und wie weit die Hände höchstens neben der Kiste sind
func _loading(who: Node3D, car: Car, picture := "") -> Array:
	var seen := [0.0, INF, 0.0]
	var feel := func():
		if story._way > 0.1 and story._way < 1.0:
			seen[1] = minf(seen[1], maxf(car.doors.x, car.doors.y))
			seen[2] = maxf(seen[2], _hands_off(who))
	who.figure._skeleton.skeleton_updated.connect(feel)
	for i in 900:
		if story._plan.is_empty():
			break
		seen[0] = maxf(seen[0], await _follow(1))
		if picture and story._way > 0.3 and story._way < 0.6:
			var door := Vector3(story._side * car.size.x / 2.0, 0.9, car.spec.door.z - 0.3)
			await drive._view(car.to_global(door + Vector3(story._side * 2.4, 0.8, 2.0)), car.to_global(door), picture)
			picture = ""
	who.figure._skeleton.skeleton_updated.disconnect(feel)
	return seen

func _is_smooth(seen: Array) -> bool:
	return seen[0] < 0.08 and seen[1] == 1.0 and seen[2] < 0.1

func _smoothness(seen: Array) -> String:
	return "höchstens %.0f cm je Takt, Handgelenke %.0f cm neben der Kiste, Tür %.0f %% offen" % [seen[0] * 100.0, seen[2] * 100.0, seen[1] * 100.0]

## Bild von der Stelle ringsum, von der aus man alle diese Leute und das Getragene am besten sieht: nichts davor, nicht
## hintereinander, und den ersten eher von vorn. Falsch, wenn es keine solche Stelle gibt
func _picture(people: Array, id: String) -> bool:
	var first: Node3D = people[0]
	var wanted := people.map(func(p: Node3D): return p.global_position + Vector3.UP * 1.3)
	for side: float in [-0.5, 0.5]:
		wanted.append(story.item.to_global(Vector3(side * story.item.get_meta("width"), 0, 0)))
	var best := Vector3.INF
	var most := 0.0
	var gaze := 0.0
	for k in 252:
		var way := Vector2.from_angle(TAU * k / 36.0) * (2.5 + k / 36 * 0.75)
		var eye := Terrain.walk(first.global_position.x + way.x, first.global_position.z + way.y) + Vector3.UP * 1.9
		if not wanted.all(func(at: Vector3): return _is_open(eye, at)) or not Crowd.near(Crowd.flat(eye), 3.0).all(func(p: Passerby): return p in people):
			continue
		var angles := people.map(func(p: Node3D): return way.angle_to(Crowd.flat(eye - p.global_position)))
		angles.sort()
		if angles[-1] - angles[0] > 1.15:
			continue
		var gap := INF
		for i in angles.size() - 1:
			gap = minf(gap, angles[i + 1] - angles[i])
		var score: float = gap * (1.3 + Crowd.flat(-first.global_basis.z).dot(way.normalized()))
		if score > most:
			most = score
			best = eye
			gaze = (-way).angle() + (angles[0] + angles[-1]) / 2.0
	if best.is_finite():
		await drive._view(best, best + Vector3(cos(gaze) * 4.0, -0.75, sin(gaze) * 4.0), id)
	return best.is_finite()

## So weit rückt das Getragene höchstens in einem Takt, solange es unterwegs ist
func _follow(count: int) -> float:
	var last := story.item.global_position
	var most := 0.0
	for i in count:
		await test.ticks(1)
		most = maxf(most, story.item.global_position.distance_to(last))
		last = story.item.global_position
	return most

## Das Taxi auf eine Spur im Umkreis von reach um at stellen und dort halten
func _drive_to(at: Vector2, reach: float) -> void:
	# erst von der Straße: Stünde das Taxi noch auf dem Gleis, hielte die Bahn dahinter und käme nie vorbei
	cab.global_transform = main._parked(Vector2(-19, 20), 0.0, cab.size.z)
	cab.linear_velocity = Vector3.ZERO
	cab.angular_velocity = Vector3.ZERO
	cab.forget_jolt()
	await drive._stop_at(await drive._spot(at, reach))

## Hat die Mission gerade so viel gezahlt, steht das neue Geld da, und wird der Betrag genannt?
func _paid(before: int, cents: int) -> bool:
	return taxi.money == before + cents and main.hud._money.text == Hud.euro(taxi.money) and Hud.euro(cents) in _said()

# ---------------------------------------------------------------- Mission 1: Taxischein

func _exam() -> bool:
	var money := taxi.money
	check("Auf dem Bildschirm steht, wie viele Tage bis zum Friedensfest bleiben",
		main.hud._days.is_visible_in_tree() and main.hud._days.text == "Noch 7 Tage bis zum Friedensfest", main.hud._days.text)
	await test.ticks(10)
	await _get_in()
	await drive._wait(func(): return taxi.state == Taxi.State.COMING, 15.0)
	check("Beim ersten Halten mit dem Taxi kommt die Prüferin", taxi.state == Taxi.State.COMING and taxi.rider == story.examiner and taxi.scripted,
		"%.0f m vor der Tür" % story.examiner.here.distance_to(taxi._door) if story.examiner else "niemand")
	if taxi.state != Taxi.State.COMING:
		return false
	main.set_process(false)  # Wagen und Kamera stehen für die Minikarte fest
	cab.linear_velocity = Vector3.ZERO
	cab.freeze = true
	main.camera_rig.set_physics_process(false)
	var map: Image = await drive._minimap()
	await drive._wait(func(): return taxi.state == Taxi.State.BOARDING, 30.0)
	var seen: Dictionary = await drive._watch(Taxi.State.BOARDING)
	check("Sie steigt sichtbar ein und sitzt hinten im Taxi", story.step == Missions.Step.EXAM and drive._sits(taxi._side) and drive._is_smooth(seen, ["Sitting_Enter", "Sitting_Idle"]), drive._smoothness(seen))
	if story.step != Missions.Step.EXAM:
		return false
	var changed: int = drive._changed(map, await drive._minimap())
	main.set_process(true)
	cab.freeze = false
	main.camera_rig.set_physics_process(true)
	check("Ihr erstes Ziel ist der Dom, nichts ist markiert", taxi.target.name == "Dom" and main.hud._order.text == "Auftrag: Dom" and "Zum Dom" in _said() and changed == 0,
		"%s, Minikarte %d Bildpunkte anders" % [main.hud._order.text, changed])
	await test.ticks(30)
	var shown: bool = main.hud._speech.is_visible_in_tree() and main.hud._speech.text != ""
	await test.shot("mission1")
	var time: float = await drive._wait(func(): return not main.hud._speech.visible, 15.0) / 60.0
	check("Gesprochenes steht als Text auf dem Bildschirm und verschwindet von selbst", shown and not main.hud._speech.visible and time > Hud.SPEECH, "nach %.1f s" % time)
	var named: Array = []
	var stays := true
	for i in Missions.EXAM.size():
		var target := taxi.target
		named.append(target.name)
		await drive._stop_at(drive._place(Taxi.aim(target, Crowd.flat(cab.global_position)), func(p: Vector2): return Taxi.reached(target, p), 160.0))
		await drive._wait(func(): return story.exam > i, 8.0)
		if i < Missions.EXAM.size() - 1:
			stays = stays and taxi.state == Taxi.State.RIDING and story.done == 0
	check("Sie nennt nacheinander drei Wahrzeichen und bleibt bis zum letzten sitzen", named == Missions.EXAM and stays, ", ".join(named))
	check("Nach dem dritten ist die Mission geschafft", story.done == 1 and main.hud._days.text == "Noch 6 Tage bis zum Friedensfest" and "Bestanden" in _said(), main.hud._days.text)
	check("Der Taxischein bringt 20 €", _paid(money, 2000), "%s, %s" % [main.hud._money.text, _said()])
	await drive._wait(func(): return taxi.state == Taxi.State.RIDING and taxi.rider == story.baker, 90.0)
	check("Danach steigt die Bäckerin ein und erzählt, dass ihr Rezept verschwunden ist", story.step == Missions.Step.TO_MARKET and taxi.rider == story.baker
		and drive._sits(taxi._side) and "Rezept ist weg" in _said(), "Schritt %s, Taxi %s" % [Missions.Step.keys()[story.step], Taxi.State.keys()[taxi.state]])
	return story.step == Missions.Step.TO_MARKET

# ---------------------------------------------------------------- Mission 2: Die Marktfrau weiß was

func _datschi() -> bool:
	print("      Marktfrau bei %s, Bäckerin vor %s" % [story.market_spot.round(), story.bakery_spot.round()])
	var said := _said()
	check("Die Bäckerin beschreibt den Weg zum Stadtmarkt nur mit Worten", ["Königsplatz", "Theater", "Grottenau", "Ernst-Reuter-Platz"].all(func(word: String): return word in said)
		and main.hud._order.text == "Auftrag: Stadtmarkt", main.hud._order.text)
	if not await _market_arrival():
		return false
	var money := taxi.money
	await _get_out()
	var missing := await _walk([Vector2(-287, 20), Vector2(-286, 40), Vector2(-270, 48), story.market_spot + Missions.MARKET_LOOK * 1.9])
	check("Vom Taxi kommt man zu Fuß zur Marktfrau", missing < 1.0, "%.1f m fehlen" % missing)
	if missing >= 1.0:
		await _beside(story.market)
	await test.ticks(60)
	var aside := 0.0
	for turn: float in [0.9, -0.9, 1.2, -1.2, 0.6, -0.6]:  # schräg vor den Stand, denn geradeaus schaut sie ohnehin
		var p := story.market_spot + Missions.MARKET_LOOK.rotated(turn) * 2.6
		if Crowd.is_free(Terrain.walk(p.x, p.y)):
			main.player.position = Terrain.walk(p.x, p.y) + Vector3.UP * 0.05
			aside = rad_to_deg(absf(turn))
			break
	await test.ticks(90)
	var turned := rad_to_deg(absf(Crowd.flat(-story.market.global_basis.z).angle_to(Crowd.flat(main.player.global_position) - story.market.here)))
	check("Sie dreht sich zu einem, nach dem Weg fragt man sie nicht", aside > 30.0 and turned < 15.0 and taxi._whom() != story.market,
		"man steht %.0f Grad neben der Mitte, %.0f Grad vorbei" % [aside, turned])
	check("Ohne Datschi erzählt die Marktfrau nichts", story.step == Missions.Step.TO_BAKERY and story.done == 1 and "Ohne ein Stück Datschi" in _said(), _said())
	if story.step != Missions.Step.TO_BAKERY:
		return false
	await _get_in()
	await drive._wait(func(): return taxi.state == Taxi.State.RIDING, 30.0)
	await test.ticks(20)
	check("Zurück im Wagen kommt die Bäckerin wieder dazu, und es geht ins Lechviertel", taxi.state == Taxi.State.RIDING and taxi.rider == story.baker and drive._sits(taxi._side)
		and "Lechviertel" in _said() and main.hud._order.text == "Auftrag: Bäckerei im Lechviertel", "%s, Taxi %s" % [main.hud._order.text, Taxi.State.keys()[taxi.state]])
	await _drive_to(Missions.BAKERY, Missions.BAKERY_REACH - 2.0)
	await drive._wait(func(): return story.step == Missions.Step.FETCH, 30.0)
	await drive._wait(func(): return taxi.state == Taxi.State.ALIGHTING, 10.0)  # fährt gerade eine Bahn vorbei, wartet sie die ab
	await test.ticks(60)
	var early: bool = taxi.state == Taxi.State.ALIGHTING
	await _get_out()  # man steigt aus, während sie noch aussteigt
	await drive._wait(func(): return taxi.state == Taxi.State.FREE and story.baker.here.distance_to(story.bakery_spot) < 0.8 and not story.baker.is_walking(), 30.0)
	var home: float = story.baker.here.distance_to(story.bakery_spot)
	check("Daheim steigt die Bäckerin aus und geht vor ihren Laden", early and story.step == Missions.Step.FETCH and home < 0.8 and story.bakery_spot.distance_to(Missions.BAKERY) < 1.5,
		"%.2f m davor, Laden in %s" % [home, main.hud.place_at(story.bakery_spot)])
	var door: Vector3 = story.baker.position
	var from := door + (cab.global_position - door).normalized() * 7.0 + Vector3.UP * 2.2
	await drive._view(from, door + Vector3.UP * 1.8, "mission2_baeckerei")
	await _beside(story.baker)
	await test.ticks(5)
	var takes: bool = story.item == story._piece and story._holder == story.baker.figure
	await drive._wait(func(): return story.step == Missions.Step.BRING, 8.0)
	check("Das Stück liegt schon bereit, sie nimmt es vom Tisch", takes)
	if story.step != Missions.Step.BRING:
		check("Bei der Bäckerin gibt es den Datschi", false, "Abstand %.1f m" % main.player.position.distance_to(story.baker.position))
		return false
	var jump := await _follow(70)
	var off: float = story.item.global_position.distance_to(story._hands(main.player).origin)
	var grip := await _grip(main.player)
	check("Bei der Bäckerin wandert der Datschi vom Blech in ihre Hände und dann in die eigenen", jump < 0.1 and off < 0.05 and grip < 0.15, "höchstens %.0f cm je Takt, Handgelenke %.0f cm daneben" % [jump * 100.0, grip * 100.0])
	await _get_in()
	await test.ticks(60)
	check("Im Wagen liegt er auf dem Beifahrersitz", main.car.to_local(story.item.global_position).distance_to(main.car.to_local(story._carried().origin)) < 0.05)
	await _drive_to(Missions.MARKET, Missions.MARKET_REACH - 2.0)
	await _get_out()
	var look := Missions.MARKET_LOOK
	var guest := story.market_spot + look * 2.0 + look.orthogonal() * 0.5
	main.player.position = Terrain.walk(guest.x, guest.y) + Vector3.UP * 0.05
	main.player.rotation.y = atan2(look.x, look.y)
	await drive._wait(func(): return story.step == Missions.Step.STATION_WAIT, 3.0)
	await test.ticks(70)
	check("Mit dem Datschi erzählt sie, die Mission ist geschafft", story.step == Missions.Step.STATION_WAIT and story.done == 2 and "Hauptbahnhof" in _said()
		and main.hud._days.text == "Noch 5 Tage bis zum Friedensfest", main.hud._days.text)
	check("Die Marktfrau bringt 30 €", _paid(money, 3000), "%s, %s" % [main.hud._money.text, _said()])
	var given_away: bool = "Hauptbahnhof" in main.hud._order.text + main.hud._mission.text
	var stall: Node3D = story._stall
	await drive._view(stall.to_global(Vector3(-1.5, 1.7, 3.2)), stall.to_global(Vector3(0.2, 1.4, 0)), "mission2")
	await drive._wait(func(): return "Hauptbahnhof" in main.hud._speech.text, 15.0)
	given_away = given_away or "Hauptbahnhof" in main.hud._order.text + main.hud._mission.text
	await drive._wait(func(): return main.hud._order.text != "", 10.0)
	check("Wohin es geht, steht erst auf dem Bildschirm, wenn sie es gesagt hat", not given_away and main.hud._order.text == "Auftrag: Hauptbahnhof" and "Hauptbahnhof" in main.hud._mission.text
		and "geschafft" in main.hud._speech.text, "%s, %s" % [main.hud._order.text, main.hud._mission.text])
	# zwischen den Missionen
	await _get_in()
	await _drive_to(Vector2(-300, 318), 80.0)
	await drive._wait(func(): return taxi.state == Taxi.State.COMING, 12.0)
	check("Zwischen den Missionen kommen wieder gewöhnliche Fahrgäste", taxi.state == Taxi.State.COMING and not taxi.scripted, Taxi.State.keys()[taxi.state])
	cab.linear_velocity = -cab.global_basis.z * 4.0
	await test.ticks(5)
	cab.linear_velocity = Vector3.ZERO
	return story.step == Missions.Step.STATION_WAIT

## Ankommen geht auf dem ganzen Ernst-Reuter-Platz. Dort steigt sie aus, wartet beim Taxi und kommt erst wieder, wenn man
## ausgestiegen oder gefahren ist. Am Ende wartet sie draußen
func _market_arrival() -> bool:
	var names: PackedStringArray = main.hud._names
	var box := Rect2(main.hud._spots[main.hud._of.find(names.find(Missions.SQUARE))], Vector2.ZERO)
	for i in main.hud._spots.size():
		if names[main.hud._of[i]] == Missions.SQUARE:
			box = box.expand(main.hud._spots[i])
	box = box.grow(60.0)
	var on := 0       # Stellen, an denen der Name steht
	var beyond := 0   # davon weiter als MARKET_REACH vom Stand
	var missed := 0
	var extra := 0    # abseits des Platzes und des Stands, und trotzdem da
	for x in range(int(box.position.x), int(box.end.x), 3):
		for z in range(int(box.position.y), int(box.end.y), 3):
			var p := Vector2(x, z)
			var near := p.distance_to(Missions.MARKET) <= Missions.MARKET_REACH
			if main.hud.place_at(p) == Missions.SQUARE:
				on += 1
				beyond += int(not near)
				missed += int(not Taxi.reached(taxi.target, p))
			elif not near:
				extra += int(Taxi.reached(taxi.target, p))
	check("Ankommen geht überall, wo „Ernst-Reuter-Platz“ steht, und sonst nur beim Stand", beyond > 0 and missed == 0 and extra == 0,
		"%d Stellen auf dem Platz, davon %d weiter als %.0f m, %d fehlen, %d abseits zu viel" % [on, beyond, Missions.MARKET_REACH, missed, extra])
	var away := func(p: Vector2): return p.distance_to(Missions.MARKET) > Missions.MARKET_REACH + 1.0
	var at_cab := func() -> Array: return [main.hud.place_at(Crowd.flat(cab.global_position)), Crowd.flat(cab.global_position).distance_to(Missions.MARKET)]
	await _park_at(func(p: Vector2): return away.call(p) and main.hud.place_at(p) != Missions.SQUARE)
	await test.ticks(300)
	check("Abseits des Platzes ist man noch nicht da", story.step == Missions.Step.TO_MARKET and taxi.state == Taxi.State.RIDING
		and away.call(Crowd.flat(cab.global_position)) and main.hud.place_at(Crowd.flat(cab.global_position)) != Missions.SQUARE, "%s, %.0f m vom Stand" % at_cab.call())
	await _park_at(func(p: Vector2): return away.call(p) and main.hud.place_at(p) == Missions.SQUARE)
	await drive._wait(func(): return story.step == Missions.Step.ASK, 25.0)
	var told := _said()
	await drive._wait(func(): return taxi.state == Taxi.State.FREE, 25.0)
	var out: bool = taxi.state == Taxi.State.FREE and story.step == Missions.Step.ASK and away.call(Crowd.flat(cab.global_position))
	check("Auf dem Platz ist man auch weit vom Stand da, sie steigt aus", out, "%s, %.0f m vom Stand, Taxi %s" % (at_cab.call() + [Taxi.State.keys()[taxi.state]]))
	if not out:
		Input.action_release("springen")
		return false
	var where: Vector3 = story.baker.position
	await test.shot("mission2_wartet")
	check("Auch in einer Mission kann man nach dem Weg fragen, danach geht das Gespräch weiter", await _ask("Stadtmarkt"))
	await test.ticks(600)
	check("Sie wartet beim Taxi und steigt nicht wieder ein, solange man sitzt",
		main.car == cab and taxi.state == Taxi.State.FREE and story.baker.position.distance_to(where) < 2.0 and cab.distance_to(story.baker.global_position) < 2.0  # sie macht Leuten Platz
			and main.hud._order.text == "Auftrag: Marktfrau fragen" and "Ich warte hier" in told and "Schupfnudeln" in told,
		"%.2f m gegangen, %.1f m neben dem Wagen, %s" % [story.baker.position.distance_to(where), cab.distance_to(story.baker.global_position), main.hud._order.text])
	Input.action_release("springen")
	await _get_out()
	await _get_in()
	await drive._wait(func(): return taxi.state == Taxi.State.RIDING, 30.0)
	var sat: bool = taxi.state == Taxi.State.RIDING and taxi.rider == story.baker and drive._sits(taxi._side)
	await test.ticks(360)
	check("Ist man ausgestiegen und wieder da, kommt sie und bleibt sitzen, solange man steht", sat and taxi.state == Taxi.State.RIDING and story.step == Missions.Step.ASK,
		"%s, %s" % [Taxi.State.keys()[taxi.state], Missions.Step.keys()[story.step]])
	var near_stand := func(p: Vector2): return p.distance_to(Missions.MARKET) < Missions.MARKET_REACH - 2.0
	await _park_at(near_stand)
	await drive._wait(func(): return taxi.state == Taxi.State.FREE, 25.0)
	check("Ist man gefahren und hält wieder am Platz, steigt sie erneut aus", taxi.state == Taxi.State.FREE and cab.distance_to(story.baker.global_position) < 1.0, Taxi.State.keys()[taxi.state])
	var ahead := Crowd.flat(-cab.global_basis.z).normalized()
	await drive._stop_at([Crowd.flat(cab.global_position) + ahead * 5.0, ahead])
	await drive._wait(func(): return taxi.state == Taxi.State.RIDING, 30.0)
	check("Fährt man ein paar Meter weiter, kommt sie auch, ohne dass man ausgestiegen ist", taxi.state == Taxi.State.RIDING and taxi.rider == story.baker and drive._sits(taxi._side),
		Taxi.State.keys()[taxi.state])
	Input.action_release("springen")
	await _beside(story.market)  # zu Fuß, während sie noch sitzt
	await drive._wait(func(): return story.step == Missions.Step.TO_BAKERY, 3.0)
	check("Man kann die Marktfrau auch ansprechen, während die Bäckerin noch im Wagen sitzt", story.step == Missions.Step.TO_BAKERY and taxi.state == Taxi.State.RIDING and story.done == 1,
		"%s, %s" % [Missions.Step.keys()[story.step], Taxi.State.keys()[taxi.state]])
	story.step = Missions.Step.ASK  # die Prüfung geht zurück, damit die Bäckerin noch einmal aussteigt
	taxi.quest = story._quest()
	taxi.target = {}
	main.hud.show_order("Marktfrau fragen")
	await _get_in()
	await _park_at(near_stand)
	await drive._wait(func(): return taxi.state == Taxi.State.FREE, 25.0)
	Input.action_release("springen")
	return story.step == Missions.Step.ASK and taxi.state == Taxi.State.FREE

## Das Taxi auf die Spur beim Stand stellen, die ihm am nächsten liegt und für die fits gilt, und mit der Handbremse halten,
## sonst rollt es am Hang davon. Die Handbremse bleibt angezogen
func _park_at(fits: Callable) -> void:
	var spot: Array = drive._place(Missions.MARKET, fits, 200.0)
	if spot.is_empty():
		print("      keine passende Fahrspur beim Markt")
	Input.action_press("springen")
	await drive._stop_at(spot)

# ---------------------------------------------------------------- Mission 3: Zwetschgen am Gleis

func _plums() -> void:
	# Ist der planmäßige Zug schon näher als ein gerufener, stünde er vor einem am Bahnsteig: erst den abwarten
	await _get_out()  # sonst stiege derweil ein Fahrgast ein
	test._fast(8)
	await drive._wait(func(): return Railway.trains.all(func(t: Train): return t.route.name != "N1" or t.served or t.stop - t.front > Missions.TRAIN_AHEAD - 100.0), 600.0)
	test._fast(1)
	await _get_in()
	var station: Dictionary = taxi.places.filter(func(p: Dictionary): return p.name == "Hauptbahnhof")[0]
	await drive._stop_at(drive._place(Vector2(-800, 320), func(p: Vector2): return Taxi.reached(station, p), 80.0))
	await drive._wait(func(): return story.step == Missions.Step.TRAIN, 10.0)
	check("Am Hauptbahnhof beginnt die dritte Mission", story.step == Missions.Step.TRAIN, Missions.Step.keys()[story.step])
	if story.step != Missions.Step.TRAIN:
		return
	await test.ticks(240)
	test._fast(8)
	await drive._wait(func(): return story.train != null, 120.0)  # so lange ein anderer Zug vor ihm ist, kommt er noch nicht
	test._fast(1)
	check("Während der Mission kommt kein gewöhnlicher Fahrgast", taxi.state == Taxi.State.FREE and story.train != null and story.train.route.name == "N1" and story.train in Railway.trains)
	await _get_out()
	check("Auch zum Bahnsteig zeigen einem die Leute den Weg", await _ask("Bahnsteig 1"))
	var near: Vector2 = story._on_platform(Missions.PLATFORM - 6.0, 0.5)
	var end := Platforms.spot(story._station, Platforms.along(story._station, Vector2(-930, 304)), 0.5)  # in der Mitte, sonst fiele man beim Ausweichen aufs Gleis
	# Der Weg folgt den Fußwegen der Karte, von zweien nimmt die Prüfung den, auf dem nichts im Weg steht
	var routes := [
		[Vector2(-803, 324), Vector2(-809, 314), Vector2(-814, 317), Vector2(-877, 318), Vector2(-878, 310), Vector2(-884, 300), Vector2(-899, 286), end, near],
		[Vector2(-823, 290), Vector2(-830, 275), Vector2(-836, 275), Vector2(-883, 302), Vector2(-884, 300), Vector2(-899, 286), end, near],
	]
	var blocked := routes.map(func(route: Array):
		var from: Vector2 = Crowd.flat(main.player.position)
		var count := 0
		for to: Vector2 in route:
			var far := from.distance_to(to)
			if Crowd.clear(Terrain.walk(from.x, from.y), to - from, far) < far - 0.5:
				count += 1
				print("      versperrt: von %s nach %s" % [from.round(), to.round()])
			from = to
		return count)
	var trail := []
	var missing := await _walk(routes[0] if blocked[0] <= blocked[1] else routes[1], trail)
	check("Vom Taxi kommt man zu Fuß rechts am Gebäude vorbei auf Bahnsteig 1", missing < 2.5, "%.1f m fehlen" % missing)
	if missing >= 2.5:
		main.player.position = Terrain.walk(near.x, near.y) + Vector3.UP * 0.1
	test._fast(8)
	var waited: float = await drive._wait(func(): return story._holding, 400.0) / 60.0
	test._fast(1)
	story.train._gates[story._exit] = Railway.time + 14.0  # als drängten sich andere Reisende in der Tür der Schläger
	await drive._wait(func(): return story.crate != null and story._way >= 1.0, 30.0)
	var place: Vector3 = main.player.position
	var out: int = story.thugs.size()
	await _beside(story.porter)
	await test.ticks(10)
	check("Die Kiste bekommt man erst, wenn alle Schläger draußen sind, sonst käme der Zug nie weg", out < 3 and story.step == Missions.Step.TRAIN and story._holder == story.porter.figure and story.train.busy > 0,
		"%d draußen, %.1f m neben ihm" % [out, main.player.position.distance_to(story.porter.position)])
	main.player.position = place
	await drive._wait(func(): return story.thugs.size() == Missions.THUGS.size(), 30.0)
	check("Aus demselben Zug steigen die Schläger", story.thugs.size() == 3 and story.thugs.all(func(t: Traveller): return t.train == story.train),
		"%d Mann, auf dem Bahnsteig %.0f s gewartet" % [story.thugs.size(), waited])
	if story.thugs.is_empty():
		return
	await drive._wait(func(): return story.crate != null, 30.0)
	await drive._wait(func(): return range(story.thugs.size()).all(func(i: int): return story.thugs[i].here.distance_to(story._spots[i]) < 1.2), 40.0)
	await test.ticks(120)
	var eye: Vector3 = story.porter.position + Vector3.UP * 1.6
	var seen: int = story.thugs.filter(func(t: Traveller): return _sees(eye, t)).size()
	var gaps := story.thugs.map(func(t: Traveller): return roundi(t.position.distance_to(story.porter.position)))
	check("Von dort, wo man die Ladung bekommt, sieht man sie", seen == Missions.THUGS.size(), "%d zu sehen, Abstände %s m" % [seen, gaps])
	var held: float = story.item.global_position.distance_to(story._hands(story.porter).origin)
	var grip: float = await _grip(story.porter)
	check("Die Ladung kommt aus demselben Zug, der Mann von der Bahn hält sie in den Händen", story.crate != null and held < 0.1 and grip < 0.2, "%.2f m, Handgelenke %.0f cm neben der Kiste" % [held, grip * 100.0])
	var gazes := story.thugs.map(func(t: Traveller): return roundi(rad_to_deg(absf(Crowd.flat(-t.global_basis.z).angle_to(story.porter.here - t.here)))))
	print("      Blick der Schläger, Grad neben dem Mann mit der Kiste: ", gazes)
	var apart := (story.porter.here - story.thugs[1].here).normalized()
	for turn: float in [0.9, -0.9, 0.5, -0.5, 1.3, -1.3, 0.0]:  # man selbst steht auf dem Bild davor, noch zu weit weg für die Übergabe
		var p: Vector2 = story.porter.here + apart.rotated(turn) * 3.0
		var at := Terrain.walk(p.x, p.y)
		if Platforms.under(p) == story._station and Crowd.is_free(at) and _is_open(at + Vector3.UP, story.porter.position + Vector3.UP):
			main.player.position = at + Vector3.UP * 0.05
			main.player.rotation.y = atan2(p.x - story.porter.here.x, p.y - story.porter.here.y)
			break
	await test.ticks(60)
	if not await _picture([story.porter] + story.thugs + [main.player], "mission3") and not await _picture([story.porter] + story.thugs, "mission3"):
		print("      kein Blick, auf dem alle zu sehen sind")
	test._fast(8)
	await drive._wait(func(): return not is_instance_valid(story.train) or not story.train.is_boarding(), 200.0)
	test._fast(1)
	check("Der Zug fährt weiter, ohne auf den Spieler zu warten", story.step == Missions.Step.TRAIN and (not is_instance_valid(story.train) or not story.train.is_boarding()))
	await _beside(story.porter)
	await drive._wait(func(): return story.step == Missions.Step.LOAD, 8.0)
	check("Man bekommt die Kiste in die Hände", story.step == Missions.Step.LOAD, Missions.Step.keys()[story.step])
	if story.step != Missions.Step.LOAD:
		return
	await _follow(70)
	grip = await _grip(main.player)
	check("Dann hält man sie selbst in den Händen", story.item.global_position.distance_to(story._hands(main.player).origin) < 0.05 and grip < 0.2, "Handgelenke %.0f cm neben der Kiste" % (grip * 100.0))
	check("Von den Schlägern hört man, woher sie sind", "Backkette aus München" in _said(), _said())
	if missing < 2.5:  # denselben Weg zurück, bis vor das Gebäude, auf der Straße dahinter kann ein Auto im Weg stehen
		trail.reverse()
		var front := trail.filter(func(p: Vector2): return p.distance_to(Crowd.flat(cab.position)) > 35.0)
		test._fast(2)
		missing = await _walk(front)
		test._fast(1)
		check("Mit der Kiste kommt man denselben Weg zurück", missing < 1.0 and story.item.global_position.distance_to(story._hands(main.player).origin) < 0.05,
			"%.0f m gegangen, %.1f m fehlen" % [2.0 * front.size(), missing])
	var at := cab.to_global(Vector3(-cab.size.x / 2.0 - 0.8, 0, cab.spec.seat.z))
	main.player.position = Terrain.walk(at.x, at.z) + Vector3.UP * 0.05
	main.player.rotation.y = cab.global_rotation.y
	await test.ticks(20)
	await drive._frames(3)
	var told: String = main.hud._hint.text
	await drive._key(KEY_E)
	await test.ticks(10)
	check("Mit der Kiste steigt man nicht ein, unten steht, wo sie hinkommt", main.car == null and story._plan.is_empty() and "an der hinteren Tür" in told, told)
	for side: float in [1.0, -1.0]:
		await _to_door(cab, side)
		if story.stow_hint(cab) == Missions.LOADS:
			break
	await drive._frames(3)
	told = main.hud._hint.text
	await drive._key(KEY_E)
	var stowed := await _loading(main.player, cab, "mission3_laden")
	var off: float = story.item.global_position.distance_to(story._in_car(cab).origin)
	check("An der Tür lädt man sie mit E ein", _is_smooth(stowed) and Missions.LOADS in told and off < 0.05, "%s: %s" % [told, _smoothness(stowed)])
	check("Ab der geschlossenen Tür läuft die Zeit, und man kann wieder gehen", story.step == Missions.Step.DRIVE and cab.doors == Vector2.ZERO and story.left < Missions.LIMIT + 0.01
		and story.left > Missions.LIMIT - 3.0 and main.player.is_physics_processing(), "%.0f s" % story.left)
	await _get_in()
	await test.ticks(30)
	check("Dann steigt man ein wie sonst", main.car == cab and story.item.global_position.distance_to(story._in_car(cab).origin) < 0.05)
	var fastest := _drive_time(Missions.STAND, Missions.BAKERY, Missions.BAKERY_REACH)
	check("Vom Bahnhof ist die Bäckerei auf erlaubten Wegen in der Zeit zu schaffen, mit einem Viertel Luft für Ampeln", fastest < Missions.LIMIT * 0.75, "%.0f s ohne Halt, Frist %.0f s" % [fastest, Missions.LIMIT])
	var before := story.left
	await test.ticks(120)
	var ran := before - story.left
	test.get_tree().paused = true
	before = story.left
	await test.ticks(120)
	var paused := before - story.left
	test.get_tree().paused = false
	check("Die Zeit läuft im Spiel, im Pausenmenü nicht", absf(ran - 2.0) < 0.1 and paused == 0.0, "%.2f s gespielt, %.2f s in der Pause" % [ran, paused])
	await _check_jolts()
	await _check_again()
	await _check_delivery()

## Auf einer Platte hoch über der Stadt: sanft bremsen, dann langsam und schnell gegen eine Mauer
func _check_jolts() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Platte"
	for part: Array in [[Vector3(200, 2, 200), Vector3(0, 299, 0)], [Vector3(12, 2, 1), Vector3(0, 301, -14)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = part[0]
		shape.position = part[1]
		ground.add_child(shape)
	main.add_child(ground)
	var start := func(z: float, speed: float):
		cab.global_transform = Transform3D(Basis(), Vector3(0, 300.05, z))
		cab.linear_velocity = Vector3(0, 0, -speed)
		cab.angular_velocity = Vector3.ZERO
		cab.forget_jolt()
	start.call(40.0, 0.0)
	await test.ticks(60)
	start.call(40.0, 10.0)
	Input.action_press("zurueck")
	for i in 120:
		await test.ticks(1)
		if cab.forward_speed() < 1.0:
			break
	Input.action_release("zurueck")
	await test.ticks(30)
	check("Sanftes Bremsen schadet der Ladung nicht", story.health == 100.0, "%.0f %%" % story.health)
	var felt := [0.0]
	var feel := func(blow: float, _was: float): felt[0] = maxf(felt[0], blow)
	cab.jolted.connect(feel)
	start.call(-10.5, 1.8)
	await test.ticks(60)
	cab.jolted.disconnect(feel)
	check("Ein leichter Rempler auch nicht", felt[0] > Car.CALM and story.health == 100.0, "Stoß von %.1f m/s: %.0f %%" % [felt[0], story.health])
	start.call(-5.0, 7.0)
	await test.ticks(90)
	var first := story.health
	check("Ein harter Stoß beschädigt die Ladung", first < 100.0 and first > 0.0 and story.step == Missions.Step.DRIVE, "gegen die Mauer mit 25 km/h: %.0f %%" % first)
	start.call(8.0, 22.0)
	await test.ticks(120)
	check("Ist die Ladung hin, misslingt die Mission", story.health == 0.0 and story.step == Missions.Step.FAILED and story.done == 2 and "Mit N" in _said() and "Mus" in _said(), main.hud._mission.text)
	cab.linear_velocity = Vector3.ZERO
	await test.ticks(30)
	await drive._frames(3)
	check("Wie es weitergeht, steht unten, neben den anderen Hinweisen", "[E] Aussteigen" in main.hud._hint.text and "[N] Neu am Hauptbahnhof" in main.hud._hint.text, main.hud._hint.text)

func _check_again() -> void:
	if story.step != Missions.Step.FAILED:
		return
	var fresh := func() -> bool:
		return story.step == Missions.Step.DRIVE and main.car == cab and cab.global_position.distance_to(Terrain.on(Missions.STAND.x, Missions.STAND.y)) < 60.0 \
			and story.health == 100.0 and story.left > Missions.LIMIT - 3.0 and story.item.global_position.distance_to(story._in_car(cab).origin) < 0.05 \
			and main.hud._order.text == "Auftrag: Bäckerei im Lechviertel"
	cab.linear_velocity = Vector3(0, 0, 22.0)  # in voller Fahrt weg von der Mauer: Das Anhalten ist kein Stoß
	await test.ticks(5)
	await drive._key(KEY_N)
	await test.ticks(60)
	check("Mit N steht das Taxi wieder am Hauptbahnhof, Ladung heil, Uhr neu", fresh.call(), "%.0f %%, %.0f s, %s" % [story.health, story.left, Crowd.flat(cab.global_position).round()])
	main.get_node("Platte").free()
	story.left = 0.3
	await test.ticks(60)
	var over: bool = story.step == Missions.Step.FAILED and story.done == 2 and main.hud._days.text == "Noch 5 Tage bis zum Friedensfest"
	check("Läuft die Zeit ab, misslingt sie auch", over, Missions.Step.keys()[story.step])
	await _drive_to(Vector2(-300, 318), 80.0)
	await drive._wait(func(): return taxi.state == Taxi.State.RIDING, 40.0)
	var rides: bool = taxi.state == Taxi.State.RIDING and not taxi.scripted
	var guest: Figure = taxi.rider.figure if rides else null
	var beside: float = cab.to_local(story.item.global_position).x * taxi._side
	check("Ein Fahrgast setzt sich neben die Kiste, nicht hinein", rides and beside < -0.4, "Fahrgast %s, Kiste %.2f m auf seiner Seite" % ["rechts" if taxi._side > 0.0 else "links", beside])
	await drive._pad(JOY_BUTTON_B)
	await test.ticks(60)
	check("Danach kann man auch erst wieder Taxi fahren, mit B am Gamepad beginnt sie trotzdem neu", rides and taxi.state == Taxi.State.FREE and not is_instance_valid(guest) and cab.doors == Vector2.ZERO and fresh.call(),
		"%s, %s" % [Taxi.State.keys()[taxi.state], main.hud._order.text])

func _check_delivery() -> void:
	if story.step != Missions.Step.DRIVE:
		return
	await _drive_to(Missions.BAKERY, Missions.BAKERY_REACH - 2.0)
	await drive._wait(func(): return story.step == Missions.Step.ARRIVED, 5.0)
	var stood := story.left
	await test.ticks(30)
	var waits: bool = story.step == Missions.Step.ARRIVED and story.left == stood
	cab.linear_velocity = -cab.global_basis.z * 4.0
	await drive._wait(func(): return story.step == Missions.Step.DRIVE, 3.0)
	await test.ticks(30)
	check("Vor der Bäckerei steht die Uhr, fährt man wieder weg, läuft sie weiter", waits and story.step == Missions.Step.DRIVE and story.left < stood and story.done == 2, "%.1f s, dann %.1f s" % [stood, story.left])
	var money := taxi.money
	story.process_mode = Node.PROCESS_MODE_DISABLED  # erst soll die Bahn dastehen, und zwar ohne ein anderes Auto dazwischen
	main.traffic.limit = 0
	for d in Traffic.cars:
		d.leave()
	await _drive_to(Vector2(240.7, -79.7), 3.0)
	var tram: Tram = await drive._tram_behind()
	main.traffic.limit = Traffic.MOST
	story.process_mode = Node.PROCESS_MODE_INHERIT
	await drive._wait(func(): return story.step == Missions.Step.ARRIVED and not story._plan.is_empty(), 45.0)
	check("Die Bäckerin kommt auch vor einer Bahn vorbei, die hinter dem Taxi wartet", not story._plan.is_empty() and drive._waits_behind(tram), "Bahn %.1f m dahinter" % drive._gap(tram))
	var stands := cab.global_position
	Input.action_press("vor")
	await test.ticks(20)
	await drive._key(KEY_E)
	await drive._key(KEY_R)
	var seen := await _loading(story.baker, cab)
	Input.action_release("vor")
	check("Die Bäckerin holt die Kiste durch die offene Tür", _is_smooth(seen) and story.item.global_position.distance_to(story._hands(story.baker).origin) < 0.1 and cab.doors == Vector2.ZERO, _smoothness(seen))
	check("So lange bleibt der Wagen stehen, auch mit Gas, E und R", main.car == cab and cab.global_position.distance_to(stands) < 0.1, "%.2f m gerollt" % cab.global_position.distance_to(stands))
	check("Rechtzeitig und heil im Lechviertel ist die Mission geschafft", story.step == Missions.Step.DONE and story.done == 3 and main.hud._days.text == "Noch 4 Tage bis zum Friedensfest", main.hud._days.text)
	check("Die Zwetschgen bringen 60 €", _paid(money, 6000), "%s, %s" % [main.hud._money.text, _said()])
	if story.step != Missions.Step.DONE:
		return
	var there: Vector3 = story.baker.position
	await drive._view(there + (there - cab.global_position).normalized().rotated(Vector3.UP, 0.9) * 4.5 + Vector3.UP * 1.9, there + Vector3.UP * 1.1, "mission3_ziel")
	await drive._wait(func(): return story._put_down and story._way >= 1.0, 40.0)
	check("Sie trägt sie heim und stellt sie vor den Laden", story._put_down and Crowd.flat(story.item.global_position).distance_to(Missions.BAKERY) < 2.0, "%.1f m" % Crowd.flat(story.item.global_position).distance_to(Missions.BAKERY))
	await drive._wait(func(): return story._plan.is_empty(), 5.0)
	await _check_every_model()

## Jedes Modell einmal be- und entladen. Beim Zweitürer und beim Lieferwagen geht das nur vorn beim Beifahrer
func _check_every_model() -> void:
	await _get_out()
	cab.global_transform = main._parked(Vector2(-19, 20), 0.0, cab.size.z)
	main.traffic.limit = 0  # ein Auto, das plötzlich dasteht, kennt der Verkehr erst nach einer Sekunde und führe hinein
	for d in Traffic.cars:
		d.leave()
	await test.ticks(3)
	var failed := []
	for id: String in Car.MODELS:
		story.baker.stand(story.bakery_spot, Vector2.DOWN)
		await _beside(story.baker)  # von der Straße, sonst hielte die Bahn vor ihnen
		var car := Car.new()
		car.model = id
		car.color = Color(Car.MODELS[id].colors[0])
		car.position.y = -300.0
		car.freeze = true
		main.add_child(car)
		main.cars.append(car)
		if await _by_bakery(car):
			failed.append_array(await _load_and_unload(car))
		else:
			failed.append(id + ": kein Platz")
		await _get_out()
		main.cars.erase(car)
		_put_away(car)
	main.traffic.limit = Traffic.MOST
	check("Bei jedem Modell passt die Kiste durch die Tür, hinein und heraus", failed.is_empty(), "; ".join(failed) if failed else "%d Modelle" % Car.MODELS.size())

## Diesen Wagen so vor die Bäckerei stellen, dass seine rechte Tür aufgeht, vorn hat er nur dort eine. Steht gerade eine
## Bahn daneben, fährt sie erst weiter. Klappt es, ruhen danach die Bahnen
func _by_bakery(car: Car) -> bool:
	for i in 8:
		var spot: Array = await drive._spot(Missions.BAKERY, Missions.BAKERY_REACH - 2.0)
		if spot.is_empty():
			return false
		_halt_trams(true)
		car.visible = true
		car.wake()
		for turn: float in [0.0, 180.0]:
			car.global_transform = main._parked(spot[0], drive._degrees(spot[1]) + turn, car.size.z)
			await test.ticks(60)
			if story._has_room(car, 1.0, main.player):
				return true
		_put_away(car)
		test._fast(8)
		await test.ticks(600)
		test._fast(1)
	return false

## Unter die Erde, die Bahnen fahren wieder
func _put_away(car: Car) -> void:
	car.visible = false
	car.freeze = true
	car.position.y = -300.0
	_halt_trams(false)

## So lange ein Prüfwagen dasteht, fährt keine Bahn und beansprucht kein Gleis: Geprüft werden die Türen
func _halt_trams(halt: bool) -> void:
	for t: Tram in main.trams:
		t.process_mode = Node.PROCESS_MODE_DISABLED if halt else Node.PROCESS_MODE_INHERIT
		t._open = 0

## Die Kiste in diesen Wagen und wieder heraus. Zurück kommt, was dabei nicht stimmt
func _load_and_unload(car: Car) -> Array:
	var failed := []
	story.step = Missions.Step.LOAD  # noch einmal von vorn, das sieht NEXT nicht vor
	story.done = 2
	story._give(story._carried, main.player.figure)
	await drive._wait(func(): return story._way >= 1.0, 3.0)
	if not car.spec.has("back"):
		await _to_door(car, -1.0)
		if "Beifahrertür" not in story.stow_hint(car):
			failed.append("%s: beim Fahrer steht „%s“" % [car.model, story.stow_hint(car)])
	await _to_door(car, 1.0)
	await drive._wait(func(): return story.stow_hint(car) == Missions.LOADS, 20.0)
	var hint: String = story.stow_hint(car)
	story.stow(car)
	var seen := await _loading(main.player, car)
	if story.step != Missions.Step.DRIVE:
		return failed + ["%s einladen: geht nicht, da steht „%s“" % [car.model, hint]]
	var inside: Vector3 = car.to_local(story.item.global_position)
	if not _is_smooth(seen) or absf(inside.x) > car.size.x / 2.0 - 0.3 or inside.z < car.spec.door.y or inside.z > car.spec.door.z:
		failed.append("%s einladen: %s, Kiste bei %s" % [car.model, _smoothness(seen), inside.snappedf(0.01)])
	story.baker.stand(Missions._by_door(car, 1.0, Missions.BEHIND + Vector2(0.1, 0.3)), -Crowd.flat(car.global_basis.z))
	main.player.position = car.to_global(Vector3(-car.size.x / 2.0 - 0.7, 0.3, 0))
	story._go(Missions.Step.ARRIVED)
	await drive._wait(func(): return not story._plan.is_empty(), 20.0)
	var stands := car.global_position
	await drive._key(KEY_E)  # steigt man ein, während sie auslädt, bleibt der Wagen trotzdem stehen
	seen = await _loading(story.baker, car)
	var rolled := car.global_position.distance_to(stands)
	if not _is_smooth(seen) or story.step != Missions.Step.DONE or car.doors != Vector2.ZERO or main.car != car or rolled > 0.02:
		failed.append("%s ausladen: %s, %.2f m gerollt%s" % [car.model, _smoothness(seen), rolled, "" if main.car == car else ", nicht eingestiegen"])
	return failed
