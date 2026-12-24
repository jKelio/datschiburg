extends Node3D
## Spielablauf: Welt aufbauen, zwischen Figur und Auto wechseln.
## Selbsttest: godot --path . -- --test    Vergleichsbilder: godot --path . -- --fotos

const CAR_COLORS := ["2f6fa3", "c4312b", "e9e6dd", "3a3f47", "3f8f7a", "8d9299", "b5633a", "e8a020", "5b7f4e"]

var city := City.new()
var player := Player.new()
var camera_rig := CameraRig.new()
var hud := Hud.new()
var cars: Array[Car] = []
var car: Car = null
var trams: Array[Tram] = []

func _ready() -> void:
	_environment()
	add_child(city)
	city.build()
	add_child(player)
	player.position = Vector3(-37, 0.1, 13)
	player.rotation.y = -PI / 2
	player.camera_rig = camera_rig
	add_child(camera_rig)
	camera_rig.target = player
	camera_rig.global_position = player.position + Vector3.UP * 1.6
	camera_rig.yaw = -PI / 2 + 0.14
	_spawn_car(Vector3(-27, 0.4, 21), -78.0, Color("e8a020"), "A UX 955")
	for i in city.data.parkplaetze.size():
		var p: Array = city.data.parkplaetze[i]
		_spawn_car(Vector3(p[0], 0.4, -p[1]), p[2], Color(CAR_COLORS[i * 5 % CAR_COLORS.size()]), "A %s %d" % [["FC", "RT", "LE", "PU", "MZ", "SV"][i % 6], 100 + i * 37])
	var near: Array[Node3D] = [player]
	near.append_array(cars)
	for i in 3:
		var tram := Tram.new()
		add_child(tram)
		tram.setup(city.data.tram, i == 1, [0.30, 0.52, 0.80][i])
		tram.obstacles = near
		trams.append(tram)
	_people(near)
	var flock := Pigeons.new()
	flock.home = Vector3(-18, 0, 13)
	add_child(flock)
	flock.setup(city.props, 26, city.materials.Stein)
	flock.disturbers = [player, cars[0]]
	add_child(hud)
	if "--test" in OS.get_cmdline_user_args() or "--fotos" in OS.get_cmdline_user_args():
		var test := Node.new()
		test.set_script(load("res://werkzeuge/selbsttest.gd"))
		add_child(test)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _spawn_car(at: Vector3, degrees: float, color: Color, plate: String) -> void:
	var c := Car.new()
	c.color = color
	c.plate = plate
	c.position = at
	c.rotation_degrees.y = degrees
	add_child(c)
	cars.append(c)

func _people(near: Array[Node3D]) -> void:
	var groups := [[Vector2(-20, 14), 26.0, 13], [Vector2(36.8, 190.4), 13.0, 5], [Vector2(114, 433.5), 11.0, 4], [Vector2(42, -8), 6.0, 2]]
	var fountains := [[Vector2(-5.2, -9.9), 6.6], [Vector2(36.8, 190.4), 5.8], [Vector2(114.1, 433.5), 7.4], [Vector2(-51, 31), 8.5], [Vector2(-43, -13), 8.5]]
	var id := 0
	for g in groups:
		for i in g[2]:
			var p := Passerby.new()
			p.rng.seed = 100 + id
			p.center = g[0]
			p.radius = g[1]
			p.avoid = fountains
			p.threats = near.filter(func(n): return n is Car)
			add_child(p)
			id += 1

func _environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -62, 0)  # Nachmittagssonne aus Suedwesten
	sun.light_color = Color("fff0d6")
	sun.light_energy = 0.88
	sun.shadow_enabled = true
	sun.shadow_blur = 0.6
	sun.directional_shadow_max_distance = 260.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.45
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ShaderMaterial.new()
	env.sky.sky_material.shader = load("res://shaders/himmel.gdshader")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b9c8ea")
	env.ambient_light_energy = 0.40
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.6
	env.ssao_light_affect = 0.25
	env.fog_enabled = true
	env.fog_light_color = Color("bcdcec")
	env.fog_density = 0.00075
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

func _process(_delta: float) -> void:
	var near := _nearest_car()
	var hint := ""
	if car == null and near != null:
		hint = "[E] Einsteigen"
	elif car != null and car.linear_velocity.length() < 1.0:
		hint = "[E] Aussteigen"
	hud.update(car if car else player, camera_rig.yaw, absf(car.forward_speed()) * 3.6 if car else -1.0, hint)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interagieren"):
		toggle_car()
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_F12:
		DirAccess.make_dir_absolute("user://bilder")
		get_viewport().get_texture().get_image().save_png("user://bilder/bild_%d.png" % Time.get_unix_time_from_system())

func _nearest_car() -> Car:
	var best: Car = null
	var dist := 3.4
	for c in cars:
		var d := c.global_position.distance_to(player.global_position)
		if d < dist:
			dist = d
			best = c
	return best

func toggle_car() -> void:
	if car == null:
		car = _nearest_car()
		if car == null:
			return
		player.set_active(false)
		car.driven = true
		camera_rig.target = car
		camera_rig.in_car = true
		camera_rig.add_excluded_object(car.get_rid())
	elif car.linear_velocity.length() < 5.0:
		player.global_position = _exit_spot()
		player.rotation.y = car.global_rotation.y
		player.set_active(true)
		car.driven = false
		camera_rig.remove_excluded_object(car.get_rid())
		camera_rig.target = player
		camera_rig.in_car = false
		car = null

## Freie Stelle neben dem Auto suchen: links, rechts, hinten, notfalls oben drauf
func _exit_spot() -> Vector3:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = CapsuleShape3D.new()
	query.shape.radius = 0.35
	query.shape.height = 1.7
	for o in [Vector3(-1.65, 0, 0.1), Vector3(1.65, 0, 0.1), Vector3(0, 0, 3.0), Vector3(0, 0, -3.0)]:
		var p := car.to_global(o)
		p.y = 0.05
		query.transform = Transform3D(Basis(), p + Vector3.UP * 1.0)
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return p
	return car.global_position + Vector3.UP * 2.0
