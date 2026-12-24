class_name Car
extends VehicleBody3D
## Fahrbares Auto. Vorne ist -Z.

const MODEL := preload("res://assets/fahrzeuge/auto.glb")
const POWER := 3400.0
const TOP_SPEED := 38.0  # m/s, etwa 135 km/h

var driven := false
var plate := "A UX 955"
var color := Color("e8a020")
var _wheels: Array[VehicleWheel3D] = []
var _calm := 0.0

func _ready() -> void:
	mass = 1150.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.32, 0)
	angular_damp = 1.2
	collision_layer = 3
	for box in [[Vector3(1.72, 0.62, 4.05), Vector3(0, 0.68, 0)], [Vector3(1.3, 0.5, 1.9), Vector3(0, 1.22, 0.45)]]:
		var s := CollisionShape3D.new()
		s.shape = BoxShape3D.new()
		s.shape.size = box[0]
		s.position = box[1]
		add_child(s)
	var model := MODEL.instantiate()
	var body: MeshInstance3D = model.get_node("Karosserie").duplicate()
	var paint := _material(color)
	for i in body.mesh.get_surface_count():
		var is_paint := body.mesh.surface_get_material(i).resource_name == "Lack"
		body.set_surface_override_material(i, paint if is_paint else _material(Color.WHITE))
	add_child(body)
	for p in [Vector3(-0.78, 0.5, -1.28), Vector3(0.78, 0.5, -1.28), Vector3(-0.78, 0.5, 1.28), Vector3(0.78, 0.5, 1.28)]:
		var w := VehicleWheel3D.new()
		w.position = p
		w.wheel_radius = 0.33
		w.wheel_rest_length = 0.16
		w.suspension_travel = 0.18
		w.suspension_stiffness = 48.0
		w.damping_compression = 0.42 * 2.0 * sqrt(48.0)
		w.damping_relaxation = 0.55 * 2.0 * sqrt(48.0)
		w.suspension_max_force = 12000.0
		w.wheel_friction_slip = 3.4 if p.z < 0 else 3.1
		w.wheel_roll_influence = 0.12
		w.use_as_steering = p.z < 0
		w.use_as_traction = true
		var tyre: MeshInstance3D = model.get_node("Rad").duplicate()
		tyre.material_override = _material(Color.WHITE)
		w.add_child(tyre)
		add_child(w)
		_wheels.append(w)
	model.free()
	for side in [-1, 1]:
		var text := Label3D.new()
		text.text = plate
		text.font_size = 40
		text.outline_size = 0
		text.pixel_size = 0.0019
		text.modulate = Color("16181c")
		text.position = Vector3(0.025 * side, 0.37 if side < 0 else 0.76, -2.112 if side < 0 else 2.047)
		text.rotation.y = PI if side < 0 else 0.0
		add_child(text)

func _material(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/stein.gdshader")
	m.set_shader_parameter("lack", c)
	return m

## Geschwindigkeit in Fahrtrichtung (negativ = rueckwaerts)
func forward_speed() -> float:
	return -linear_velocity.dot(global_basis.z)

## Geparkte Autos schlafen, sonst rechnen über hundert Wagen ständig ihre Federung. Wach werden sie,
## wenn jemand einsteigt oder angefahren kommt.
func wake() -> void:
	_calm = 0.0
	freeze = false
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	var v := forward_speed()
	if not driven:
		engine_force = 0.0
		brake = 40.0
		_calm = _calm + delta if linear_velocity.length() < 0.35 else 0.0  # die Federung zittert immer ein wenig
		if _calm > 1.0:
			freeze = true
			set_physics_process(false)
		return
	var gas := Input.get_axis("zurueck", "vor")
	var steer_max := lerpf(0.62, 0.10, clampf(absf(v) / 30.0, 0.0, 1.0))
	steering = move_toward(steering, Input.get_axis("rechts", "links") * steer_max, 2.6 * delta)
	brake = 0.0
	engine_force = 0.0
	if gas > 0.0 and v < -0.8 or gas < 0.0 and v > 0.8:
		brake = 42.0
	elif gas > 0.0:
		engine_force = -POWER * gas * (1.0 - clampf(v / TOP_SPEED, 0.0, 1.0))
	elif gas < 0.0:
		engine_force = POWER * 0.55 * -gas * (1.0 - clampf(-v / 9.0, 0.0, 1.0))
	else:
		brake = 3.0
	var hand := Input.is_action_pressed("springen")
	for w in _wheels:
		if not w.use_as_steering:
			w.wheel_friction_slip = 1.25 if hand else 3.1
	if hand:
		brake = 22.0
	if global_basis.y.y < 0.25 and linear_velocity.length() < 1.5 or Input.is_action_just_pressed("aufrichten"):
		var fwd := -global_basis.z
		global_transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), global_position + Vector3.UP * 0.6)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
