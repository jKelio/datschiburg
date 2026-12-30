class_name Player
extends CharacterBody3D
## Figur zu Fuß: laufen, rennen, springen, schwimmen und sich an der Ufermauer hochziehen.

const JOG := 4.4
const SPRINT := 7.6
const JUMP := 5.2
const WADE := 1.2    # so tief darf das Wasser sein, dass man noch steht
const AFLOAT := 1.32 # so weit unter dem Wasserspiegel sind beim Schwimmen die Füße, der Kopf bleibt oben
const SUNK := 0.2    # so viel tiefer liegt man, wenn man nur Wasser tritt: bis zu den Schultern
const SWIM := Vector2(1.4, 2.2)  # m/s im ruhigen Wasser, gemütlich und mit voller Kraft
const ARM := 0.95    # so nah muss die Mauer sein, damit man sie greift
const TALL := 3.2    # höhere Mauern schafft man nicht
const CLIMB := 1.7   # m/s beim Hochziehen
const BLEND := 0.22  # Sekunden, in denen dabei eine Bewegung in die nächste übergeht

var figure := Figure.new()
var camera_rig: CameraRig
var active := true
var swimming := false
var climbing := false
var wet := false     # steht oder schwimmt im Wasser
var plunge := 0.0    # m/s, mit denen man zuletzt ins Wasser gefallen ist
var _air := 0.0
var _path: Array = []  # beim Hochziehen: Sekunde, Stelle, Bewegung auf dem Weg dorthin
var _since := 0.0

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
	if climbing:
		_pull_up(delta)
		return
	var input := Input.get_vector("links", "rechts", "vor", "zurueck")
	var dir := (Basis(Vector3.UP, camera_rig.yaw) * Vector3(input.x, 0, input.y)).limit_length(1.0)
	var here := Water.at(Crowd.flat(global_position))
	var under := here.x - global_position.y  # so weit stehen die Füße unter Wasser
	var swam := swimming
	swimming = here.w > WADE and under > (WADE - 0.35 if swam else WADE - 0.1)
	wet = swimming or under > 0.2
	if swimming:
		if not swam:
			plunge = maxf(-velocity.y, 0.0)
		_swim(dir, here, delta)
		return
	if swam:
		Water.disturb(Vector2.ZERO, Vector2.ZERO, 0.0)
	figure.position.y = move_toward(figure.position.y, 0.0, 4.0 * delta)
	var speed := SPRINT if Input.is_action_pressed("rennen") else JOG
	var target := dir * speed
	if under > 0.0:  # im flachen Wasser geht es langsamer, und die Strömung schiebt
		target = target * (1.0 - 0.5 * minf(under / WADE, 1.0)) + Vector3(here.y, 0, here.z) * 0.5 * under
	var accel := 28.0 if is_on_floor() else 7.0
	velocity.x = move_toward(velocity.x, target.x, accel * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * delta)
	if is_on_floor():
		_air = 0.0
		if Input.is_action_just_pressed("springen"):
			var spot := landing() if under > 0.2 else []
			if not spot.is_empty() and spot[0].y - global_position.y > 0.6:
				_start_climb(spot[0], spot[1])
				return
			velocity.y = JUMP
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

## Das Wasser trägt, und die Strömung nimmt einen mit. here: Wasserstand, Strömung, Tiefe
func _swim(dir: Vector3, here: Vector4, delta: float) -> void:
	_air = 0.0
	var hard := Input.is_action_pressed("rennen")
	var target := dir * (SWIM.y if hard else SWIM.x) + Vector3(here.y, 0, here.z)
	velocity.x = move_toward(velocity.x, target.x, 4.5 * delta)
	velocity.z = move_toward(velocity.z, target.z, 4.5 * delta)
	velocity.y = move_toward(velocity.y, clampf((here.x - AFLOAT - global_position.y) * 3.0, -1.0, 1.8), 15.0 * delta)
	if Input.is_action_just_pressed("springen"):
		var spot := landing()
		if not spot.is_empty():
			_start_climb(spot[0], spot[1])
			return
	move_and_slide()
	var ahead := Crowd.flat(global_position + dir * 0.95)
	var free := Quays.depth(ahead) > 0.0  # vor der Mauer richtet man sich auf, sonst steckte der Kopf darin
	if dir.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-5.0 * delta))
	var strokes := dir.length() > 0.1 and free
	if strokes:
		figure.play("Swim_Fwd", 1.35 if hard else 0.95, 0.35)
	else:
		figure.play("Swim_Idle", 1.0, 0.35)
	figure.position.y = lerpf(figure.position.y, here.x - global_position.y - (0.0 if strokes else SUNK) + 0.02 * sin(Time.get_ticks_msec() * 0.0021), 1.0 - exp(-9.0 * delta))
	Water.disturb(Crowd.flat(global_position), Crowd.flat(velocity), 1.0)

## Wo man sich von dieser Stelle im Wasser aus hochziehen kann: [Stelle an Land, Kante der Mauer], sonst leer
func landing(from := global_position) -> Array:
	var p := Crowd.flat(from)
	var far := Quays.depth(p)
	if far <= 0.0 or far > ARM:
		return []
	var out := -Vector2(Quays.depth(p + Vector2(0.3, 0)) - Quays.depth(p - Vector2(0.3, 0)), Quays.depth(p + Vector2(0, 0.3)) - Quays.depth(p - Vector2(0, 0.3))).normalized()
	var level := Water.at(p).x
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = CapsuleShape3D.new()
	query.shape.radius = 0.32
	query.shape.height = 1.7
	query.exclude = [get_rid()]
	query.collision_mask = 1
	for beyond: float in [0.55, 0.85, 1.2]:  # hinter einem Geländer notfalls ein Stück weiter
		var q := p + out * (far + beyond)
		var spot := Terrain.on(q.x, q.y, 0.05)
		if Quays.depth(q) > -0.4 or spot.y - level > TALL:
			continue
		query.transform = Transform3D(Basis(), spot + Vector3.UP * 0.95)
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty() and Crowd.is_outside(spot):
			var edge := p + out * far
			return [spot, Vector3(edge.x, Quays.land(edge), edge.y)]
	return []

func _start_climb(to: Vector3, edge: Vector3) -> void:
	var out := ((to - edge) * Vector3(1, 0, 1)).normalized()
	var wall := edge - out * 0.42
	var grip := Vector3(wall.x, global_position.y + 0.2, wall.z)
	var up := Vector3(wall.x, edge.y - 0.45, wall.z)
	_path = [[0.0, global_position, ""], [0.28, grip, "Swim_Idle" if swimming else "Idle"]]
	_path.append([0.28 + maxf(up.y - grip.y, 0.2) / CLIMB, up, "Push"])
	_path.append([_path[-1][0] + 0.45, to, "Crouch_Idle"])
	_since = 0.0
	climbing = true
	swimming = false
	velocity = Vector3.ZERO
	rotation.y = atan2(-out.x, -out.z)

func _pull_up(delta: float) -> void:
	_since += delta
	var i := 1
	while i < _path.size() - 1 and _since > _path[i][0]:
		i += 1
	var share := clampf((_since - _path[i - 1][0]) / (_path[i][0] - _path[i - 1][0]), 0.0, 1.0)
	global_position = (_path[i - 1][1] as Vector3).lerp(_path[i][1], smoothstep(0.0, 1.0, share))
	figure.play(_path[i][2], 0.5 if _path[i][2] == "Push" else 1.0, BLEND)
	if i > 1:  # im Gleichschritt mit dem Wechsel der Bewegung, sonst tauchte man dabei unter
		figure.position.y = move_toward(figure.position.y, 0.0, AFLOAT / BLEND * delta)
	Water.disturb(Crowd.flat(_path[1][1]), Vector2.ZERO, clampf(1.0 - _since, 0.0, 1.0))
	if _since >= _path[-1][0]:
		climbing = false

func set_active(on: bool) -> void:
	active = on
	visible = on
	swimming = false
	climbing = false
	wet = false
	velocity = Vector3.ZERO
	for c in get_children():
		if c is CollisionShape3D:
			c.set_deferred("disabled", not on)
