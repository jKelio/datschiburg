extends Node3D
## Spielablauf: Welt aufbauen, zwischen Figur und Auto wechseln.
## Selbsttest: godot --path . -- --test    Vergleichsbilder: godot --path . -- --fotos

## Diese Autos bekommen den nächsten Parkplatz: Taxis am Hauptbahnhof, am Königsplatz und am Theater, die seltenen in der Nähe des Starts
const CAR_WISHES := [["taxi", Vector2(-792, 318)], ["taxi", Vector2(-265, 385)], ["taxi", Vector2(-432, -62)], ["oldtimer", Vector2(-20, 14)], ["cabrio", Vector2(-20, 14)]]

var city := City.new()
var player := Player.new()
var camera_rig := CameraRig.new()
var hud := Hud.new()
var cars: Array[Car] = []
var car: Car = null
var trams: Array[Tram] = []
var crowd := Crowd.new()
var traffic := Traffic.new()
var railway := Railway.new()
var sound := Sound.new()
var pause_menu := PauseMenu.new()
var taxi := Taxi.new()
var missions := Missions.new()
var licence := Licence.new()
var savegame := Savegame.new()
var daylight := Daylight.new()
var lamps := Lamps.new()
var reflections := Reflections.new()

func _ready() -> void:
	_environment()
	add_child(city)
	city.build()
	hud.load_places(city.data.orte)
	add_child(player)
	player.position = Terrain.on(-37, 13, 0.1)
	player.rotation.y = -PI / 2
	player.camera_rig = camera_rig
	add_child(camera_rig)
	camera_rig.target = player
	camera_rig.global_position = player.position + Vector3.UP * 1.6
	camera_rig.yaw = -PI / 2 + 0.14
	_spawn_car(Vector2(-27, 21), -78.0, "taxi", Color(Car.MODELS.taxi.colors[0]), "A UX 955")
	_park_cars()
	var near: Array[Node3D] = [player]
	near.append_array(cars)
	for line: Dictionary in city.data.linien:
		var count := maxi(1, roundi(line.laenge / 1100.0))
		for i in count:
			var tram := Tram.new()
			add_child(tram)
			tram.setup(line, (i + 0.5) / count)
			tram.obstacles = near
			tram.fleet = trams
			tram.find_room()
			trams.append(tram)
	_people()
	add_child(traffic)
	traffic.setup()
	near.append_array(Traffic.cars)
	add_child(lamps)
	lamps.setup(city, daylight)
	lamps.traffic = Traffic.cars
	lamps.own = func(): return car
	add_child(railway)
	railway.setup()
	var on_rails: Array[Node3D] = [player]
	on_rails.append_array(cars)
	railway.watch(on_rails)
	var flock := Pigeons.new()
	flock.home = Terrain.on(-18, 13)
	add_child(flock)
	flock.setup(city, 26)
	flock.disturbers = [player, cars[0]]
	add_child(hud)
	add_child(taxi)
	taxi.setup(self)
	add_child(missions)
	missions.setup(self)
	licence.main = self
	add_child(licence)
	savegame.main = self
	add_child(savegame)  # nach Taxi, Missionen und Führerschein: Er speichert ihre Änderungen noch im selben Takt
	add_child(sound)
	pause_menu.sound = sound
	pause_menu.savegame = savegame
	add_child(pause_menu)
	add_child(reflections)
	reflections.setup(self, daylight)
	if "--test" in OS.get_cmdline_user_args() or "--fotos" in OS.get_cmdline_user_args():
		var test := Node.new()
		test.set_script(load("res://werkzeuge/selbsttest.gd"))
		add_child(test)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Savegame.normal_start(OS.get_cmdline_args(), OS.get_cmdline_user_args(), get_tree().current_scene == self):
		savegame.open(Savegame.PATH)

func _spawn_car(at: Vector2, degrees: float, model: String, color: Color, plate: String) -> void:
	var c := Car.new()
	c.model = model
	c.color = color
	c.plate = plate
	c.transform = _parked(at, degrees, c.size.z)
	add_child(c)
	cars.append(c)

## Lage eines geparkten Autos, am Hang geneigt wie die Straße
func _parked(at: Vector2, degrees: float, length: float) -> Transform3D:
	var ahead := Vector2.from_angle(deg_to_rad(-90.0 - degrees)) * length * 0.3
	var slope := Terrain.on(at.x + ahead.x, at.y + ahead.y) - Terrain.on(at.x - ahead.x, at.y - ahead.y)
	return Transform3D(Basis.looking_at(slope), Terrain.on(at.x, at.y, 0.05))

## Autos am Straßenrand, gemischt nach den Anteilen in Car.MODELS und bei jedem Start gleich
func _park_cars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 955
	var places: Array = city.data.parkplaetze.duplicate()
	for wish: Array in CAR_WISHES:
		var fitting := places.filter(func(p: Array): return _fits(wish[0], p))
		if fitting.is_empty():
			continue
		var far := fitting.map(func(p: Array): return Vector2(p[0], -p[1]).distance_to(wish[1]))
		var place: Array = fitting[far.find(far.min())]
		_park(wish[0], place, rng)
		places.erase(place)
	var deck: Array[String] = []
	for model: String in Car.MODELS:
		for i in ceili(Car.MODELS[model].share * places.size() / 100.0):
			deck.insert(rng.randi_range(0, deck.size()), model)
	for place: Array in places:
		for model in deck:
			if _fits(model, place):
				_park(model, place, rng)
				deck.erase(model)
				break  # passt keins, bleibt der Platz leer

func _park(model: String, place: Array, rng: RandomNumberGenerator) -> void:
	var colors: Array = Car.MODELS[model].colors
	var i := cars.size()
	_spawn_car(Vector2(place[0], -place[1]), place[2], model, Color(colors[rng.randi_range(0, colors.size() - 1)]), "A %s %d" % [["FC", "RT", "LE", "PU", "MZ", "SV"][i % 6], 63 + i * 37])

## Steht das Modell auf diesem Platz gerade und frei? Ringsum bleibt etwas Luft zu Autos, Bäumen, Laternen und Mauern.
## Einige amtliche Häuser ragen über die Straße, dort stünde es im Haus. but ist das Auto selbst, wenn es schon dort steht.
func _fits(model: String, place: Array, but: Car = null) -> bool:
	var space := get_world_3d().direct_space_state
	var at := _parked(Vector2(place[0], -place[1]), place[2], Car.MODELS[model].size.z)
	for axle: float in Car.MODELS[model].axles:
		var left := at * Vector3(-0.8, 0, -axle)
		var right := at * Vector3(0.8, 0, -axle)
		if absf(Terrain.height(left.x, left.z) - Terrain.height(right.x, right.z)) > 0.2:
			return false
	for box: AABB in Car.boxes(model):
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = BoxShape3D.new()
		query.shape.size = box.size + Vector3(0.6, 0, 0.6)
		query.transform = at * Transform3D(Basis(), box.get_center())
		if but:
			query.exclude = [but.get_rid()]
		if not space.intersect_shape(query, 1).is_empty():
			return false
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(at.origin + Vector3.UP * 60.0, at.origin + Vector3.UP * 2.5, 1)).is_empty()

func _people() -> void:
	Passerby.viewer = player.position
	Crowd.player = player
	Crowd.cars = cars
	Crowd.trams = trams
	add_child(crowd)
	crowd.setup(city.data)

func _environment() -> void:
	add_child(daylight)
	daylight.setup()

func _process(_delta: float) -> void:
	Passerby.viewer = car.global_position if car else player.global_position
	if car and Engine.get_process_frames() % 10 == 0:
		for c in cars:
			if c.freeze and c.global_position.distance_to(car.global_position) < 12.0 + car.linear_velocity.length():
				c.wake()
	var near := _nearest_car()
	var hint := ""
	if missions.step == Missions.Step.LOAD:
		hint = missions.stow_hint(near)
	elif missions.sells():
		hint = "[E] Datschi kaufen, %s" % Hud.euro(Missions.PRICE)
	elif car == null and near != null:
		hint = licence.hint() if licence.is_revoked() else "[E] Einsteigen"
	elif car != null and car.linear_velocity.length() < 1.0 and not car.held:
		hint = "[E] Aussteigen"
	elif car == null and player.wet and not player.landing().is_empty():
		hint = "[Leertaste] Hochziehen"
	if taxi.can_ask():
		hint += ("    " if hint else "") + "[F] Nach dem Weg fragen"
	if missions.step == Missions.Step.FAILED:
		hint += ("    " if hint else "") + "[N] Neu am Hauptbahnhof"
	hud.update(car if car else player, camera_rig.yaw, absf(car.forward_speed()) * 3.6 if car else -1.0, hint)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interagieren"):
		if missions.step == Missions.Step.LOAD:  # mit der Kiste in den Händen steigt man nicht ein, man lädt sie ein
			missions.stow(_nearest_car())
		elif missions.sells():
			missions.buy()
		elif licence.banned > 0.0 and _nearest_car() != null:
			licence.buy_back()
		else:
			toggle_car()
	elif event.is_action_pressed("fragen"):
		taxi.ask()
	elif event.is_action_pressed("neustart"):
		missions.restart()
	elif event.is_action_pressed("aufrichten"):
		_rescue()
	elif event.is_action_pressed("tageszeit"):
		hud.note(daylight.next())
	elif event.is_action_pressed("strahlen"):
		reflections.turn(not reflections.shown)
		hud.note("Spiegelungen mit Raytracing" if reflections.shown else "Spiegelungen ohne Raytracing" if reflections.active else "Raytracing kann diese Grafikkarte nicht")
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_F12:
		DirAccess.make_dir_absolute("user://bilder")
		get_viewport().get_texture().get_image().save_png("user://bilder/bild_%d.png" % Time.get_unix_time_from_system())

func _nearest_car() -> Car:
	var best: Car = null
	var dist := 1.8  # bis zum Blech, sonst käme man an lange Wagen schlechter heran
	for c in cars:
		if c.global_position.distance_squared_to(player.global_position) < 36.0:
			var d := c.distance_to(player.global_position)
			if d < dist:
				dist = d
				best = c
	return best

func toggle_car() -> void:
	if player.active and (player.swimming or player.climbing):
		return
	if car == null:
		car = null if licence.is_revoked() else _nearest_car()
		if car == null:
			return
		player.set_active(false)
		car.driven = true
		Traffic.hero = car
		car.wake()
		Passerby.danger = [car]
		camera_rig.target = car
		camera_rig.in_car = true
		camera_rig.add_excluded_object(car.get_rid())
		player.figure.reparent(car, false)
		player.figure.position = car.spec.seat
		player.figure.play("Driving")
	elif car.linear_velocity.length() < 5.0 and not car.held:
		player.global_position = _exit_spot()
		player.rotation.y = car.global_rotation.y
		player.set_active(true)
		if player.figure.get_parent() == car:
			player.figure.reparent(player, false)
			player.figure.position = Vector3.ZERO
		car.driven = false
		Traffic.hero = null
		camera_rig.remove_excluded_object(car.get_rid())
		camera_rig.target = player
		camera_rig.in_car = false
		car = null
		Passerby.danger = []

## Festgefahren oder in einen Bach gefallen? Dann zurück auf die nächste Straße.
## Ein umgekipptes Auto richtet sich mit derselben Taste erst einmal nur auf, das steht in car.gd.
func _rescue() -> void:
	if car.held if car else not player.is_physics_processing():  # nicht, solange jemand die Kiste ein- oder auslädt
		return
	if car == null:
		player.global_position = hud.street_near(player.global_position) + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
	elif not car.is_tipped() and (car.linear_velocity.length() < 1.0 or car.afloat):
		put_on_road(car, Crowd.flat(car.global_position))

## Ein Auto auf die nächste freie Stelle einer Fahrspur stellen, in Fahrtrichtung. Nur dort passt es sicher hin: Die nächste
## Stelle mit Straßennamen liegt oft in einem Park, in einer engen Gasse oder im Wasser. Auch der Verkehr muss Platz lassen.
func put_on_road(which: Car, near: Vector2) -> void:
	var inside := City.AREA.grow(-10.0)  # die Spuren führen über den Rand hinaus, dort ist kein Boden mehr
	for reach: float in [40.0, 120.0, 400.0]:  # von der äußersten Ecke sind es 300 m
		var spots := []  # [Abstand, Punkt, der nächste Punkt der Spur]
		for lane in Traffic.lanes:
			for i in lane.points.size() - 1 if lane.knot < 0 else 0:  # nicht mitten auf eine Kreuzung
				var far := near.distance_to(lane.points[i])
				if far < reach and inside.has_point(lane.points[i]):
					spots.append([far, lane.points[i], lane.points[i + 1]])
		spots.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
		for spot: Array in spots:
			var degrees := -90.0 - rad_to_deg((spot[2] - spot[1]).angle())
			var side: Vector2 = (spot[2] - spot[1]).orthogonal().normalized() * 1.2
			if _fits(which.model, [spot[1].x, -spot[1].y, degrees], which) and Traffic.near(spot[1], 12.0).is_empty() \
					and not [-side, Vector2.ZERO, side].any(func(off: Vector2): return Crowd.is_in_way(spot[1] + off)):
				which.global_transform = _parked(spot[1], degrees, which.size.z)
				which.force_update_transform()  # eine Taste kommt zwischen zwei Takten an, sonst setzte die Physik es zurück
				camera_rig.yaw = which.global_rotation.y
				return

## Freie Stelle neben dem Auto suchen: links, rechts, hinten, vorn, notfalls oben drauf
func _exit_spot(mask := 0xffffffff) -> Vector3:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = mask
	query.shape = CapsuleShape3D.new()
	query.shape.radius = 0.35
	query.shape.height = 1.7
	var aside := car.size.x / 2 + 0.78
	var behind := car.size.z / 2 + 0.95
	for o in [Vector3(-aside, 0, 0.1), Vector3(aside, 0, 0.1), Vector3(0, 0, behind), Vector3(0, 0, -behind)]:
		var p := car.to_global(o)
		p = Terrain.on(p.x, p.z, 0.05)
		query.transform = Transform3D(Basis(), p + Vector3.UP * 1.0)
		# Der Strahl prüft, ob eine Wand dazwischen liegt. Sonst stünde man bei einem Auto dicht am Haus im Haus.
		var way := PhysicsRayQueryParameters3D.create(car.to_global(Vector3.UP), p + Vector3.UP, 1, [car.get_rid()])
		var level := absf(p.y - car.global_position.y) < 1.2  # nicht in ein Kanalbett steigen
		if level and space.intersect_shape(query, 1).is_empty() and space.intersect_ray(way).is_empty():
			return p
	if mask & Passerby.LAYER:  # lauter Leute ringsum, dann machen sie eben Platz
		return _exit_spot(mask & ~Passerby.LAYER)
	return car.global_position + Vector3.UP * (car.size.y + 0.1)
