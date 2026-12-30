class_name CameraRig
extends SpringArm3D
## Verfolgerkamera für Figur und Auto: Maus oder rechter Stick dreht, im Auto schwenkt sie von selbst nach hinten.

var target: Node3D
var in_car := false
var yaw := 0.0
var pitch := -0.05
var camera := Camera3D.new()
var _idle := 10.0

func _ready() -> void:
	collision_mask = 1
	margin = 0.25
	shape = SphereShape3D.new()
	shape.radius = 0.2
	camera.far = 2500.0
	camera.near = 0.08
	camera.fov = 62.0
	add_child(camera)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0026
		pitch = clampf(pitch - event.relative.y * 0.0022, -1.2, 0.55)
		_idle = 0.0

func _physics_process(delta: float) -> void:
	if target == null:
		return
	var stick := Input.get_vector("kamera_links", "kamera_rechts", "kamera_hoch", "kamera_runter")
	if stick.length() > 0.05:
		yaw -= stick.x * 2.6 * delta
		pitch = clampf(pitch - stick.y * 1.8 * delta, -1.2, 0.55)
		_idle = 0.0
	_idle += delta
	var speed := 0.0
	if in_car:
		speed = (target as VehicleBody3D).linear_velocity.length()
		if _idle > 1.0 and speed > 2.0:
			var fwd := -target.global_basis.z
			yaw = lerp_angle(yaw, atan2(-fwd.x, -fwd.z), 1.0 - exp(-2.6 * delta))
			pitch = lerpf(pitch, -0.17, 1.0 - exp(-1.5 * delta))
	var wet: bool = not in_car and (target as Player).swimming
	if wet:
		pitch = minf(pitch, 0.08)  # sonst sänke die Kamera unter Wasser
	var want: Vector3 = target.global_position + Vector3.UP * (0.35 + target.size.y * 0.82 if in_car else (2.02 if wet else 1.62))  # hohe und lange Wagen brauchen mehr Abstand
	global_position = want if global_position.distance_to(want) > 12.0 else global_position.lerp(want, 1.0 - exp(-18.0 * delta))
	rotation = Vector3(pitch, yaw, 0)
	spring_length = lerpf(spring_length, 3.85 + target.size.z * 0.48 if in_car else 3.5, 1.0 - exp(-6.0 * delta))
	camera.h_offset = lerpf(camera.h_offset, 0.0 if in_car else 0.42, 1.0 - exp(-6.0 * delta))
	camera.fov = lerpf(camera.fov, 62.0 + clampf(speed * 0.55, 0.0, 16.0), 1.0 - exp(-4.0 * delta))
