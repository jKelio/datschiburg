class_name Pigeons
extends Node3D
## Taubenschwarm: pickt am Boden und fliegt auf, wenn jemand zu nahe kommt.

var disturbers: Array[Node3D] = []
var home := Vector3.ZERO
var _birds: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

func setup(props: Node, count: int, material: Material) -> void:
	_rng.seed = 7
	for i in count:
		var bird := Node3D.new()
		var body := MeshInstance3D.new()
		body.mesh = props.get_node("Taube").mesh
		body.material_override = material
		bird.add_child(body)
		var wings: Array[Node3D] = []
		for side in [1, -1]:
			var pivot := Node3D.new()
			pivot.position = Vector3(0.05 * side, 0.19, 0)
			pivot.rotation.y = 0.0 if side > 0 else PI
			var wing := MeshInstance3D.new()
			wing.mesh = props.get_node("Fluegel").mesh
			wing.material_override = material
			pivot.add_child(wing)
			bird.add_child(pivot)
			wings.append(pivot)
		add_child(bird)
		bird.scale = Vector3.ONE * _rng.randf_range(1.0, 1.25)
		bird.position = _spot()
		bird.rotation.y = _rng.randf() * TAU
		_birds.append({node = bird, wings = wings, fly = 0.0, from = Vector3.ZERO, to = Vector3.ZERO, time = _rng.randf() * 9.0, dur = 1.0, look = 0.0})

func _spot() -> Vector3:
	return Terrain.on(home.x + _rng.randf_range(-7, 7), home.z + _rng.randf_range(-6, 6))

func _process(delta: float) -> void:
	for b in _birds:
		var node: Node3D = b.node
		b.time += delta
		if b.fly > 0.0:
			b.fly = maxf(0.0, b.fly - delta)
			var t: float = 1.0 - b.fly / b.dur
			node.position = b.from.lerp(b.to, smoothstep(0.0, 1.0, t)) + Vector3.UP * sin(t * PI) * b.height
			var dir: Vector3 = b.to - b.from
			node.rotation = Vector3(0, atan2(-dir.x, -dir.z), 0)
		else:
			node.rotation.x = -0.75 * maxf(0.0, sin(b.time * 7.0)) * float(fmod(b.time, 4.0) < 1.4)
			for d in disturbers:
				if d.is_visible_in_tree() and d.global_position.distance_to(node.global_position) < 3.4:
					b.from = node.position
					var away: Vector3 = _spot() + (node.global_position - d.global_position).normalized() * 9.0
					b.to = Terrain.on(away.x, away.z)
					b.dur = _rng.randf_range(2.2, 3.6)
					b.height = _rng.randf_range(2.5, 6.0)
					b.fly = b.dur
			if b.fly <= 0.0 and b.time > b.look:  # vor Passanten hüpfen sie nur ein Stück zur Seite
				b.look = b.time + 0.15
				var at := Vector2(node.position.x, node.position.z)
				for p in Crowd.near(at, 0.8):
					var away := at + (at - p.here).normalized().rotated(_rng.randf_range(-0.7, 0.7)) * _rng.randf_range(1.5, 2.6)
					b.from = node.position
					b.to = Terrain.on(away.x, away.y)
					b.dur = 0.55
					b.height = 0.35
					b.fly = b.dur
					break
		var flap := sin(b.time * 34.0) * 0.95 if b.fly > 0.0 else 1.35
		for i in 2:
			b.wings[i].rotation.z = flap
			b.wings[i].visible = b.fly > 0.0
