class_name Car
extends VehicleBody3D
## Fahrbares Auto. Vorne ist -Z, der Nullpunkt liegt auf der Straße unter der Wagenmitte.

## Die Karosserien baut werkzeuge/autos.py. Maße in Metern, der Selbsttest vergleicht sie mit den Netzen:
##   size    Breite ohne Spiegel, Höhe, Länge
##   axles   Vorder- und Hinterachse, Abstand von der Wagenmitte nach vorn
##   track   von der Wagenmitte bis zur Reifenmitte
##   wheel   Radradius, zugleich die Bodenfreiheit des Kollisionskastens
##   cabin   Fensterkante, dann Vorderkante, Hinterkante und Breite des Aufbaus darüber
##   plates  Kennzeichen vorn und hinten: Abstand von der Wagenmitte nach vorn, Höhe
##   seat    Füße der Figur am Steuer. Wo der Sitz ist, sagt autos.py beim Bauen
##   back    Füße von jemandem hinten rechts, nur bei hinteren Türen. Dort sitzt der Fahrgast, dort liegt eine Ladung
##   door    die Türen, die im Spiel aufgehen: Scharnier seitlich und längs (z), dann ihre Hinterkante (z). Mit back sind es
##           die hinteren, ohne die vorderen. Dort trennt autos.py das Blech ab, der Selbsttest vergleicht beide
##   open    ohne Dach
##   smoked  nur wo hinten das gelbe Glas fehlt: Der Blinker sitzt hinter dem dunkelroten
## Fahrwerte:
##   mass    Kilogramm
##   pull    Beschleunigung aus dem Stand in m/s², sie nimmt bis zum Höchsttempo auf null ab
##   top     Höchsttempo in km/h
##   stop    Verzögerung beim Bremsen in m/s²
##   turn    Lenkeinschlag im Stand und ab 110 km/h, Bogenmaß
##   grip    Haftung vorn und hinten. Hinten weniger heißt: Das Heck kommt früher
##   drive   Antrieb: vorn, hinten oder alle
##   spring  Härte der Federung
##   sway    Höhe des Schwerpunkts, je höher, desto stärker neigt sich der Wagen. Damit er nie umkippt, muss track / sway
##           um ein Viertel größer sein als grip, das prüft der Selbsttest
## Verteilung am Straßenrand:
##   share   so viele von 100 geparkten Autos
##   colors  Lackfarben, eine davon wird ausgelost
const MODELS := {
	kleinwagen = {scene = preload("res://assets/fahrzeuge/kleinwagen.glb"), size = Vector3(1.67, 1.50, 3.60),
		axles = [1.13, -1.25], track = 0.7075, wheel = 0.285, cabin = [1.00, 0.62, -1.58, 1.32], plates = [Vector2(1.799, 0.54), Vector2(-1.785, 0.71)],
		mass = 920.0, pull = 10.4, top = 122.0, stop = 8.6, turn = [0.66, 0.1], grip = [2.3, 2.3], drive = "vorn", spring = 50.0, sway = 0.24,
		seat = Vector3(-0.32, -0.03, -0.12), door = Vector3(0.79, -0.73, 0.45),
		share = 24, colors = ["6f9299", "9c2f27", "a87e2a", "e3e1db", "3d6484", "a65a36", "6c8260"]},
	kompakt = {scene = preload("res://assets/fahrzeuge/kompakt.glb"), size = Vector3(1.80, 1.46, 4.28),
		axles = [1.27, -1.36], track = 0.7675, wheel = 0.316, cabin = [0.98, 0.58, -1.80, 1.44], plates = [Vector2(2.142, 0.505), Vector2(-2.104, 0.73)],
		mass = 1150.0, pull = 11.8, top = 137.0, stop = 8.8, turn = [0.67, 0.09], grip = [2.4, 2.4], drive = "alle", spring = 48.0, sway = 0.25,
		seat = Vector3(-0.36, -0.09, -0.20), back = Vector3(0.36, -0.09, 0.64), door = Vector3(0.88, 0.19, 1.15),
		share = 24, colors = ["2c4f74", "8f2622", "e1dfd9", "2f3237", "36584f", "83878c", "7d4a33"]},
	limousine = {scene = preload("res://assets/fahrzeuge/limousine.glb"), size = Vector3(1.85, 1.43, 4.76),
		axles = [1.53, -1.31], track = 0.7775, wheel = 0.33, cabin = [0.99, 0.66, -1.40, 1.48], plates = [Vector2(2.382, 0.505), Vector2(-2.363, 0.74)],
		mass = 1580.0, pull = 12.4, top = 165.0, stop = 9.2, turn = [0.65, 0.08], grip = [2.4, 2.4], drive = "hinten", spring = 38.0, sway = 0.25,
		seat = Vector3(-0.37, -0.10, -0.28), back = Vector3(0.37, -0.10, 0.60), door = Vector3(0.90, 0.10, 1.11),
		share = 12, colors = ["26344a", "1b1c1f", "9da1a6", "55191d", "3c4740", "dedcd6"], smoked = true},
	kombi = {scene = preload("res://assets/fahrzeuge/kombi.glb"), size = Vector3(1.83, 1.47, 4.68),
		axles = [1.46, -1.28], track = 0.7725, wheel = 0.322, cabin = [0.99, 0.62, -2.05, 1.46], plates = [Vector2(2.342, 0.485), Vector2(-2.311, 0.74)],
		mass = 1450.0, pull = 11.0, top = 150.0, stop = 8.8, turn = [0.65, 0.08], grip = [2.35, 2.35], drive = "vorn", spring = 44.0, sway = 0.26,
		seat = Vector3(-0.36, -0.08, -0.26), back = Vector3(0.36, -0.08, 0.60), door = Vector3(0.89, 0.12, 1.09),
		share = 20, colors = ["4a5546", "91969b", "29364c", "2f3237", "e1dfd9", "33575c", "5b3a30"]},
	suv = {scene = preload("res://assets/fahrzeuge/suv.glb"), size = Vector3(1.91, 1.67, 4.48),
		axles = [1.35, -1.31], track = 0.7875, wheel = 0.362, cabin = [1.10, 0.55, -1.95, 1.52], plates = [Vector2(2.242, 0.515), Vector2(-2.222, 0.79)],
		mass = 1850.0, pull = 11.2, top = 145.0, stop = 8.4, turn = [0.62, 0.075], grip = [2.1, 2.1], drive = "alle", spring = 34.0, sway = 0.30,
		seat = Vector3(-0.38, 0.11, -0.23), back = Vector3(0.38, 0.11, 0.64), door = Vector3(0.915, 0.16, 1.10),
		share = 11, colors = ["5f2020", "40443c", "e3e1db", "25272b", "30465d", "887c67"]},
	kastenwagen = {scene = preload("res://assets/fahrzeuge/kastenwagen.glb"), size = Vector3(1.99, 2.09, 5.06),
		axles = [1.60, -1.50], track = 0.8425, wheel = 0.34, cabin = [1.15, 1.45, -2.46, 1.84], plates = [Vector2(2.532, 0.53), Vector2(-2.500, 0.75)],
		mass = 1950.0, pull = 7.6, top = 115.0, stop = 7.4, turn = [0.65, 0.07], grip = [1.75, 1.8], drive = "vorn", spring = 34.0, sway = 0.37,
		seat = Vector3(-0.48, 0.35, -0.94), door = Vector3(0.96, -1.30, -0.42),
		share = 6, colors = ["e6e6e2", "e6e6e2", "b9bdc0", "2b4c74", "4a6842"]},
	cabrio = {scene = preload("res://assets/fahrzeuge/cabrio.glb"), size = Vector3(1.77, 1.26, 4.06),
		axles = [1.23, -1.19], track = 0.7425, wheel = 0.312, cabin = [0.86, 0.45, -0.75, 1.20], plates = [Vector2(2.021, 0.50), Vector2(-2.022, 0.55)],
		mass = 1080.0, pull = 14.2, top = 172.0, stop = 10.0, turn = [0.62, 0.09], grip = [2.7, 2.6], drive = "hinten", spring = 62.0, sway = 0.21,
		seat = Vector3(-0.33, 0.05, 0.02), door = Vector3(0.855, -0.65, 0.62), open = true,
		share = 2, colors = ["9e1a26", "1d3f31", "e5e2da", "567f98"]},
	oldtimer = {scene = preload("res://assets/fahrzeuge/oldtimer.glb"), size = Vector3(1.75, 1.49, 4.35),
		axles = [1.30, -1.16], track = 0.71, wheel = 0.325, cabin = [0.96, 0.60, -1.15, 1.24], plates = [Vector2(2.165, 0.42), Vector2(-2.170, 0.46)],
		mass = 980.0, pull = 6.8, top = 96.0, stop = 6.4, turn = [0.62, 0.1], grip = [1.6, 1.6], drive = "hinten", spring = 27.0, sway = 0.29,
		seat = Vector3(-0.29, -0.04, -0.10), door = Vector3(0.80, -0.79, 0.45),
		share = 1, colors = ["748f89", "7c95a5", "5e2329", "a59779"]},
	taxi = {scene = preload("res://assets/fahrzeuge/limousine.glb"), size = Vector3(1.85, 1.43, 4.76),
		axles = [1.53, -1.31], track = 0.7775, wheel = 0.33, cabin = [0.99, 0.66, -1.40, 1.48], plates = [Vector2(2.382, 0.505), Vector2(-2.363, 0.74)],
		mass = 1620.0, pull = 11.4, top = 150.0, stop = 9.0, turn = [0.65, 0.08], grip = [2.35, 2.35], drive = "hinten", spring = 36.0, sway = 0.25,
		seat = Vector3(-0.37, -0.10, -0.28), back = Vector3(0.37, -0.10, 0.60), door = Vector3(0.90, 0.10, 1.11),
		share = 0, colors = ["dcc7a6"], smoked = true},  # Hellelfenbein. Taxis warten an festen Plätzen, siehe main.gd
}
const REST := 0.16  # Länge der ausgefederten Aufhängung
const FAR := 70.0  # so weit sieht man durch die Scheiben
const SEATED := 0.96  # so groß sitzen alle im Wagen, sonst ragt der Größte durchs Dach
const DOOR_ANGLE := deg_to_rad(68.0)  # so weit geht eine Tür auf
const DRAUGHT := 0.62  # so tief liegt es schwimmend im Wasser
static var GRAVITY: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var model := "kompakt"
var driven := false
var plate := "A UX 955"
var color := Color("e8a020")
var spec: Dictionary:
	get: return MODELS[model]
var size: Vector3:  # Breite ohne Spiegel, Höhe, Länge
	get: return MODELS[model].size
var blinker := 0          # links -1, rechts 1
var braking := false      # Bremslicht
var held := false:        # jemand lädt gerade aus: So lange steht er fest, auch wenn man Gas gibt. Nur gebremst kriecht er am Hang
	set(on):
		held = on
		wake()
var doors := Vector2.ZERO  # wie weit die Türen aus spec.door rechts und links offen sind, 0 bis 1
## Stöße: Ein Aufprall ist, wenn sich das Tempo schneller ändert, als Motor und Bremse es können. Er verteilt sich auf
## mehrere Takte. jolted meldet jedes Mal, wenn ein laufender Stoß stärker wird: blow ist er jetzt, was war er bisher
## (m/s). Darauf hören die Ladung einer Mission und später die Fahrgäste (story-004).
signal jolted(blow: float, was: float)
const CALM := 0.8          # darunter ist ein Stoß vorbei
var jolt := 0.0            # so viel Tempoänderung hat sich in den letzten Takten gesammelt
var blow := 0.0            # größter Wert des laufenden Stoßes, 0 zwischen zwei Stößen
var afloat := false        # treibt im Wasser
var seized := false        # der Führerschein ist weg: Der Wagen bremst bis zum Stand, Gas hilft nicht mehr
var _before := Vector3.ZERO
var _wheels: Array[VehicleWheel3D] = []
var _body: MeshInstance3D
var _lights := Vector4.ZERO  # was davon gerade leuchtet, siehe fahrzeug.gdshader
var _calm := 0.0
static var _materials := {}  # je Farbe eines, sonst hätte jedes der über hundert Autos eigene
static var _panes: ShaderMaterial

func _ready() -> void:
	mass = spec.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, spec.sway, -(spec.axles[0] + spec.axles[1]) / 2.0)  # mittig zwischen den Achsen, sonst hängt er vorn oder hinten
	angular_damp = 1.2
	collision_layer = 3
	for box: AABB in boxes(model):
		var s := CollisionShape3D.new()
		s.shape = BoxShape3D.new()
		s.shape.size = box.size
		s.position = box.get_center()
		add_child(s)
	var parts: Node3D = spec.scene.instantiate()
	_body = parts.get_node("Karosserie").duplicate()
	for i in _body.mesh.get_surface_count():
		var id := _body.mesh.surface_get_material(i).resource_name
		_body.set_surface_override_material(i, glass() if id == "Glas" else _material(color if id == "Lack" else Color.WHITE))
	add_child(_body)
	if parts.has_node("Innenraum"):
		var cabin: MeshInstance3D = parts.get_node("Innenraum").duplicate()
		cabin.material_override = _material(Color.WHITE)
		cabin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cabin.visibility_range_end = FAR
		add_child(cabin)
	if model == "taxi":
		var roof_sign: MeshInstance3D = parts.get_node("Taxischild").duplicate()
		roof_sign.material_override = _material(Color.WHITE)
		add_child(roof_sign)
	for axle in 2:
		for side in [-1, 1]:
			_wheels.append(_wheel(axle, side, parts.get_node("Rad").duplicate()))
	parts.free()
	for i in 2:
		var text := Label3D.new()
		text.text = plate.replace(" ", "  ").replace("A  ", "A     ")  # Platz für die Plaketten
		text.font = preload("res://assets/schrift/BebasNeue-Regular.ttf")
		text.font_size = 64
		text.outline_size = 0
		text.pixel_size = 0.00165
		text.modulate = Color("0c0d10")
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		text.visibility_range_end = 45.0
		var away := -1.0 if i == 0 else 1.0
		text.position = Vector3(-0.195 * away, spec.plates[i].y + 0.004, -spec.plates[i].x + 0.008 * away)
		text.rotation.y = PI if i == 0 else 0.0
		add_child(text)

func _wheel(axle: int, side: int, tyre: MeshInstance3D) -> VehicleWheel3D:
	var w := VehicleWheel3D.new()
	# Im Stand gibt die Feder um Schwerkraft / (4 × Härte) nach. Dann soll die Straße genau auf Höhe null liegen.
	w.position = Vector3(spec.track * side, spec.wheel + REST - GRAVITY / (4.0 * spec.spring), -spec.axles[axle])
	w.wheel_radius = spec.wheel
	w.wheel_rest_length = REST
	w.suspension_travel = 0.18
	w.suspension_stiffness = spec.spring
	w.damping_compression = 0.42 * 2.0 * sqrt(spec.spring)
	w.damping_relaxation = 0.55 * 2.0 * sqrt(spec.spring)
	w.suspension_max_force = 10.5 * mass
	w.wheel_friction_slip = spec.grip[axle]
	w.wheel_roll_influence = 0.12
	w.use_as_steering = axle == 0
	w.use_as_traction = spec.drive != ("hinten" if axle == 0 else "vorn")
	tyre.material_override = _material(Color.WHITE)
	tyre.rotation.y = PI if side < 0 else 0.0  # die Felge zeigt nach außen
	w.add_child(tyre)
	add_child(w)
	return w

## Kollisionskästen: Unterbau und Aufbau
static func boxes(id: String) -> Array[AABB]:
	var s: Vector3 = MODELS[id].size
	var low: float = MODELS[id].wheel
	var c: Array = MODELS[id].cabin
	return [AABB(Vector3(-s.x / 2 + 0.03, low, -s.z / 2 + 0.05), Vector3(s.x - 0.06, c[0] - low, s.z - 0.10)),
		AABB(Vector3(-c[3] / 2, c[0], -c[1]), Vector3(c[3], s.y - 0.04 - c[0], c[1] - c[2]))]

static func _material(c: Color) -> ShaderMaterial:
	if c not in _materials:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/fahrzeug.gdshader")
		m.set_shader_parameter("lack", c)
		m.set_shader_parameter("metallic", 0.0 if c.v > 0.84 or c.s > 0.68 else 1.0)  # Weiß und kräftige Farben gibt es meist ohne
		_materials[c] = m
	return _materials[c]

static func glass() -> ShaderMaterial:
	if _panes == null:
		_panes = ShaderMaterial.new()
		_panes.shader = preload("res://shaders/scheibe.gdshader")
		_panes.set_shader_parameter("weit", FAR)
	return _panes

## Tür aus spec.door öffnen, side 1 ist rechts, amount 0 zu bis 1 offen. Offen zeigt das volle Netz, denn die Detailstufen
## verschweißen Ecken, und die Tür ragt aus der Hülle, nach der Godot Unsichtbares weglässt
func open_door(side: float, amount: float) -> void:
	if side > 0.0:
		doors.x = amount
	else:
		doors.y = amount
	_body.set_instance_shader_parameter("tueren", doors * DOOR_ANGLE)
	_body.lod_bias = 1.0 if doors == Vector2.ZERO else 100.0
	_body.extra_cull_margin = 0.0 if doors == Vector2.ZERO else 1.2

## Ein unbewegter Mensch am Steuer, siehe Figure.still
func seat_driver(who: Mesh) -> void:
	var driver := MeshInstance3D.new()
	driver.mesh = who
	driver.position = spec.seat
	driver.scale = Vector3.ONE * SEATED
	driver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	driver.visibility_range_end = FAR * 0.7
	add_child(driver)

## Brennt das Tagfahrlicht? Bei geparkten nicht
func _lit() -> bool:
	return driven

func _show_lights() -> void:
	var beat := (plate.hash() % 100 + 1) / 100.0  # nicht alle blinken im selben Takt
	var now := Vector4(float(blinker < 0), float(blinker > 0), float(braking) + 2.0 * float(_lit()), -beat if spec.has("smoked") else beat)
	if now != _lights:
		_lights = now
		_body.set_instance_shader_parameter("leuchten", now)

## Geschwindigkeit in Fahrtrichtung (negativ = rueckwaerts)
func forward_speed() -> float:
	return -linear_velocity.dot(global_basis.z)

func motion() -> Vector3:
	return linear_velocity

## Abstand von einer Stelle bis zum Blech, von oben gesehen
func distance_to(place: Vector3) -> float:
	var p := to_local(place)
	return Vector2(maxf(absf(p.x) - size.x / 2, 0.0), maxf(absf(p.z) - size.z / 2, 0.0)).length()

func stands() -> bool:
	return _wheels.all(func(w: VehicleWheel3D): return w.is_in_contact())

## Geparkte Autos schlafen, sonst rechnen über hundert Wagen ständig ihre Federung. Wach werden sie,
## wenn jemand einsteigt oder angefahren kommt.
func wake() -> void:
	_calm = 0.0
	freeze = held
	set_physics_process(true)

## brake ist ein Kraftstoß je Rad und Takt: bei vier Rädern und 60 Takten also Masse × Verzögerung / 240
func _slow_down(deceleration: float) -> void:
	brake = mass * deceleration / 240.0

## Das Spiel selbst hat den Wagen versetzt oder angehalten, das ist kein Stoß
func forget_jolt() -> void:
	jolt = 0.0
	blow = 0.0
	_before = linear_velocity

func _feel() -> void:
	jolt = jolt * 0.6 + ((linear_velocity - _before) * Vector3(1.0, 0.5, 1.0)).length()
	_before = linear_velocity
	if jolt < CALM:
		blow = 0.0
	elif jolt > blow:
		var was := blow
		blow = jolt
		jolted.emit(blow, was)

func _physics_process(delta: float) -> void:
	_feel()
	_float()
	var v := forward_speed()
	if not driven or held:
		braking = driven
		_show_lights()
		engine_force = 0.0
		_slow_down(8.4)
		_calm = _calm + delta if not driven and linear_velocity.length() < 0.35 else 0.0  # die Federung zittert immer ein wenig
		if _calm > 1.0:
			freeze = true
			set_physics_process(false)
		return
	var gas := Input.get_axis("zurueck", "vor")
	var steer_max := lerpf(spec.turn[0], spec.turn[1], clampf(absf(v) / 30.0, 0.0, 1.0))
	steering = move_toward(steering, Input.get_axis("rechts", "links") * steer_max, 2.6 * delta)
	brake = 0.0
	engine_force = 0.0
	var power: float = mass * spec.pull / (4.0 if spec.drive == "alle" else 2.0)  # je angetriebenem Rad
	braking = gas > 0.0 and v < -0.8 or gas < 0.0 and v > 0.8
	if seized:
		braking = true
		_slow_down(spec.stop * 0.6)  # sichtbar, nicht auf einen Schlag
	elif braking:
		_slow_down(spec.stop)
	elif gas > 0.0:
		engine_force = -power * gas * (1.0 - clampf(v * 3.6 / spec.top, 0.0, 1.0))
	elif gas < 0.0:
		engine_force = power * 0.55 * -gas * (1.0 - clampf(-v / 9.0, 0.0, 1.0))
	else:
		_slow_down(0.6)
	var hand := Input.is_action_pressed("springen")
	for w in _wheels:
		if not w.use_as_steering:
			w.wheel_friction_slip = 1.25 if hand else spec.grip[1]
	if hand:
		_slow_down(4.6)
		braking = true
	_show_lights()
	if is_tipped() and linear_velocity.length() < 1.5 or Input.is_action_just_pressed("aufrichten"):
		_stand_up()

## Im Wasser schwimmt es auf und treibt mit der Strömung: Auftrieb und Reibung an vier Stellen unter dem Blech
func _float() -> void:
	afloat = false
	if Quays.depth(Crowd.flat(global_position)) < -3.0:
		return
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.38, 0.38]:
			var spot := to_global(Vector3(size.x * x, 0.0, size.z * z))
			var here := Water.at(Crowd.flat(spot))
			var deep := here.x - spot.y
			if deep > 0.0:
				afloat = true
				var off := spot - global_position
				var drag := (Vector3(here.y, 0, here.z) - linear_velocity - angular_velocity.cross(off)) * Vector3(0.9, 2.4, 0.9)
				apply_force((Vector3.UP * 9.8 * minf(deep / DRAUGHT, 1.8) + drag) * mass / 4.0, off)

## Liegt es auf der Seite oder auf dem Dach?
func is_tipped() -> bool:
	return global_basis.y.y < 0.25

## Umgekippt? Auf die Räder stellen, knapp über dem Boden
func _stand_up() -> void:
	var fwd := -global_basis.z
	var middle := to_global(Vector3.UP * size.y / 2.0)
	global_transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), middle + Vector3.UP * (0.35 - size.y / 2.0))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	forget_jolt()
