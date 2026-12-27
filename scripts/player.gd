class_name Player
extends CharacterBody3D
## Figur zu Fuss: laufen, rennen, springen.

const JOG := 4.4
const SPRINT := 7.6
const JUMP := 5.2

var figure := Figure.new()
var camera_rig: CameraRig
var active := true
var _air := 0.0

func _ready() -> void:
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.32
	shape.shape.height = 1.8
	shape.position.y = 0.9
	add_child(shape)
	add_child(figure)
	figure.setup({skin = "c4977f", hair = "3d2e25", top = "7c3532", accent = "e9e6de", pants = "41557a", shoes = "dcdad4", beard = 0.35})
	floor_snap_length = 0.35
	collision_mask = 1 | Passerby.LAYER
	platform_floor_layers = 1  # auf dem Kopf eines Passanten fährt man nicht mit

func _physics_process(delta: float) -> void:
	if not active:
		return
	var input := Input.get_vector("links", "rechts", "vor", "zurueck")
	var dir := (Basis(Vector3.UP, camera_rig.yaw) * Vector3(input.x, 0, input.y)).limit_length(1.0)
	var speed := SPRINT if Input.is_action_pressed("rennen") else JOG
	var target := dir * speed
	var accel := 28.0 if is_on_floor() else 7.0
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)
	if is_on_floor():
		_air = 0.0
		if Input.is_action_just_pressed("springen"):
			var wall := Quays.land(Vector2(global_position.x, global_position.z)) - global_position.y
			velocity.y = maxf(JUMP, sqrt(28.0 * maxf(wall + 0.3, 0.0)))  # aus einem Kanal reicht es bis auf die Ufermauer
	else:
		_air += delta
		velocity.y -= 14.0 * delta
	move_and_slide()
	for i in get_slide_collision_count():  # leichte Gegenstaende anschubsen
		var hit := get_slide_collision(i)
		if hit.get_collider() is RigidBody3D:
			hit.get_collider().apply_central_impulse(-hit.get_normal() * 25.0)
		elif hit.get_collider() is Passerby:
			hit.get_collider().bumped(Vector2(target.x, target.z))
			if hit.get_normal().y > 0.3:  # niemandem auf dem Kopf stehen
				var off: Vector3 = (global_position - hit.get_collider().global_position) * Vector3(1, 0, 1)
				velocity += (off.normalized() if off.length() > 0.02 else global_basis.x) * 1.5
	var flat := Vector2(velocity.x, velocity.z).length()
	if dir.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-12.0 * delta))
	if _air > 0.12:
		figure.play("Jump", 1.0, 0.12)
	elif flat < 0.3:
		figure.play("Idle")
	elif flat < 2.4:
		figure.play("Walk", flat / Figure.PACE.Walk)
	elif flat < 5.6:
		figure.play("Jog_Fwd", flat / Figure.PACE.Jog_Fwd)
	else:
		figure.play("Sprint", flat / Figure.PACE.Sprint)

func set_active(on: bool) -> void:
	active = on
	visible = on
	velocity = Vector3.ZERO
	for c in get_children():
		if c is CollisionShape3D:
			c.set_deferred("disabled", not on)
