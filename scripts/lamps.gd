class_name Lamps
extends Node3D
## Das Licht der Stadt bei Nacht: Laternen, Leuchten an den Spanndrähten der Straßenbahn, angestrahlte Wahrzeichen und Scheinwerfer
## der Autos in der Nähe. Tagsüber ist alles abgeschaltet und kostet nichts. Wie hell es ist, sagt Daylight.night.

const HEAD := 4.05          # Höhe der Lampe in der alten Laterne
const WARM := Color(1.0, 0.80, 0.56)
const REACH := 320.0        # so weit entfernt scheinen Laternen noch auf den Boden, danach sieht man nur die Lampe selbst
const APART := 26.0         # Abstand der Leuchten an den Spanndrähten
const BEAMS := 14           # so viele Autos haben Lichtkegel
const PLACES := 0.25        # so oft wird neu verteilt
## Strahler: [Standort, Ziel] als (Ost, Höhe über dem Boden, Nord), Stärke, halber Öffnungswinkel, Reichweite
const FLOODS := [
	[Vector3(6, 0.4, -6), Vector3(33, 21, -12), 5.5, 50.0, 80.0], [Vector3(6, 0.4, -40), Vector3(33, 21, -34), 5.5, 50.0, 80.0],
	[Vector3(-4, 0.4, 16), Vector3(25, 34, 24), 8.0, 42.0, 100.0], [Vector3(0, 0.4, 40), Vector3(25, 32, 25), 6.5, 42.0, 100.0],
]

## Was die hellen Fassaden auf den Platz zurückwerfen: [Standort, Stärke, Reichweite]
const GLOW := [[Vector3(20, 13, -23), 0.34, 85.0], [Vector3(8, 16, 26), 0.16, 60.0]]

## Ein Rundumlicht ohne Knoten. Schon das erste OmniLight3D meldet Godot Schatten in Würfelform an, dann bereitet es jede Oberfläche der
## Stadt noch einmal dafür vor, und das Laden dauert 2,5 s länger.
class Bulb:
	var at: Vector3
	var strength: float
	var reach: float
	var fall: float   # wie schnell es nach außen dunkler wird
	var color: Color
	var lit := false
	var _light := RenderingServer.omni_light_create()
	var _place: RID

	func _init(world: RID, spot: Vector3, power: float, far: float, drop: float, tone: Color, gloss: float) -> void:
		at = spot
		strength = power
		reach = far
		fall = drop
		color = tone
		RenderingServer.light_set_param(_light, RenderingServer.LIGHT_PARAM_RANGE, reach)
		RenderingServer.light_set_param(_light, RenderingServer.LIGHT_PARAM_ATTENUATION, fall)
		RenderingServer.light_set_param(_light, RenderingServer.LIGHT_PARAM_SPECULAR, gloss)
		RenderingServer.light_set_color(_light, color)
		_place = RenderingServer.instance_create2(_light, world)
		RenderingServer.instance_set_transform(_place, Transform3D(Basis(), at))
		RenderingServer.instance_set_visible(_place, false)

	func shine(night: float) -> void:
		lit = night > 0.004
		RenderingServer.light_set_param(_light, RenderingServer.LIGHT_PARAM_ENERGY, energy() * night)
		RenderingServer.instance_set_visible(_place, lit)

	func energy() -> float:
		return strength * 5.5

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			RenderingServer.free_rid(_place)
			RenderingServer.free_rid(_light)

var daylight: Daylight
var traffic: Array = []
var own: Callable           # liefert das Auto, das gerade gefahren wird
var count := Vector4i.ZERO  # Laternen, Leuchten an den Drähten der Bahn, Leuchten in den übrigen Straßen und an den Bahnsteigen
var _beams: Array[SpotLight3D] = []
var _owners: Array = []     # das Auto zu jedem Lichtkegel oder null
var bulbs: Array[Bulb] = []
var floods: Array[SpotLight3D] = []
var _next := 0.0
var _shown := -1.0

func setup(city: City, light: Daylight) -> void:
	daylight = light
	var taken := {}
	for spot: Array in city.data.laternen:
		var at := Terrain.on(spot[0], -spot[1], HEAD * (spot[2] if spot.size() > 2 else 1.0))
		_lamp(at, 1.0, 20.0)
		taken.get_or_add(Vector2i((Vector2(at.x, at.z) / APART).floor()), []).append(at)
		count.x += 1
	var street: Dictionary = (load("res://assets/stadt/strassenraum.json") as JSON).data
	var heads: Array[Transform3D] = []
	for flat: Array in street.spanndraht:
		var line := Overhead._points(flat)
		var from := line[0]
		var to := line[-1]
		var middle := from.lerp(to, 0.5)
		var ground := Terrain.height(middle.x, middle.z)
		if from.distance_to(to) < 9.0 or middle.y - ground < 5.4 or not _is_free(taken, middle):
			continue
		var at := Vector3(middle.x, middle.y + 0.55, middle.z)
		taken.get_or_add(Vector2i((Vector2(at.x, at.z) / APART).floor()), []).append(at)
		var along := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
		heads.append(Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), at))
		_lamp(at + Vector3.DOWN * 0.2, 1.8, 25.0)
		count.y += 1
	_streets(city, taken, heads)
	_scatter(_round(city), heads)
	_platforms(city)
	for spot: Array in GLOW:
		bulbs.append(Bulb.new(get_world_3d().scenario, Terrain.on(spot[0].x, -spot[0].z, spot[0].y), spot[1], spot[2], 0.7, Color(1.0, 0.89, 0.74), 0.0))
	for flood: Array in FLOODS:
		var beam := SpotLight3D.new()
		beam.spot_angle = flood[3]
		beam.spot_range = flood[4]
		beam.spot_attenuation = 0.5
		beam.spot_angle_attenuation = 1.0
		beam.light_color = Color(1.0, 0.89, 0.72)
		beam.light_specular = 0.2
		add_child(beam)
		beam.look_at_from_position(Terrain.on(flood[0].x, -flood[0].z, flood[0].y), Terrain.on(flood[1].x, -flood[1].z, flood[1].y))
		beam.set_meta("staerke", flood[2])
		floods.append(beam)
	for i in BEAMS:
		var beam := SpotLight3D.new()
		beam.spot_range = 34.0
		beam.spot_angle = 38.0
		beam.spot_attenuation = 1.1
		beam.spot_angle_attenuation = 1.6
		beam.light_color = Color(0.93, 0.96, 1.0)
		beam.shadow_enabled = i == 0  # nur das eigene
		beam.shadow_bias = 0.08
		add_child(beam)
		_beams.append(beam)
		_owners.append(null)
	if "--luft" in OS.get_cmdline_user_args():
		print("Lampen: ", count)

## In Straßen ohne Laternen hängen Leuchten an einem Seil von Haus zu Haus, wo nur auf einer Seite eines steht, an einem Arm.
## In den Karten fehlen sie, ihre Lage ist geschätzt.
func _streets(city: City, taken: Dictionary, heads: Array[Transform3D]) -> void:
	var space := get_world_3d().direct_space_state
	var wires := {}
	var tubes := {}
	for street: Array in city.data.orte:
		var line: Array = street[1]
		for i in range(0, line.size(), 2):
			var at := Terrain.on(line[i], -line[i + 1], 6.3)
			if not City.AREA.has_point(Vector2(at.x, at.z)) or not _is_free(taken, at):
				continue
			var along := Vector3.ZERO  # Richtung der Straße: zum nächsten Punkt derselben Straße
			for k in range(0, line.size(), 2):
				var way := Vector3(line[k] - line[i], 0.0, line[i + 1] - line[k + 1])
				if k != i and way.length() < (along.length() if along else 24.0):
					along = way
			if along == Vector3.ZERO:
				continue
			var side := along.normalized().cross(Vector3.UP)
			var walls: Array[Vector3] = []
			for way: Vector3 in [side, -side]:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + way * 14.0, 1))
				if hit and absf(hit.normal.y) < 0.3 and hit.position.distance_to(at) > 1.0:
					walls.append(hit.position)
			if walls.is_empty():
				continue
			if walls.size() == 2:
				at = walls[0].lerp(walls[1], 0.5)
				Overhead._wire(wires, walls[0] + Vector3.UP * 0.55, at + Vector3.UP * 0.28, 0.009, Overhead.WIRE)
				Overhead._wire(wires, at + Vector3.UP * 0.28, walls[1] + Vector3.UP * 0.55, 0.009, Overhead.WIRE)
			else:
				var out := walls[0].direction_to(at)
				at = walls[0] + out * 1.5 + Vector3.DOWN * 0.9
				Overhead._tube(Overhead._tool(tubes, at), walls[0] + Vector3.DOWN * 0.75, at + Vector3.UP * 0.27, 0.025, 0.02, Overhead.METAL)
				side = out
			taken.get_or_add(Vector2i((Vector2(at.x, at.z) / APART).floor()), []).append(at)
			heads.append(Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), at))
			_lamp(at + Vector3.DOWN * 0.2, 1.25, 23.0)
			count.z += 1
	var thin := ShaderMaterial.new()
	thin.shader = load("res://shaders/draht.gdshader")
	for tool: SurfaceTool in wires.values():
		var part := Overhead._part(city, tool, thin)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 200.0
		part.extra_cull_margin = 1.0
	for tool: SurfaceTool in tubes.values():
		Overhead._part(city, tool, city.materials.Requisite)

## An den Bahnsteigen steht alle 22 m ein Mast mit zwei Leuchten (bahnhof.py), unter den Dächern hängt alle 11 m eine Röhre.
## Was über der Stelle ist, sagt ein Strahl nach oben.
func _platforms(city: City) -> void:
	var space := get_world_3d().direct_space_state
	var tubes: Array[Transform3D] = []
	for station in Platforms.list:
		var axis: Vector2 = (station.to - station.from).normalized()
		var side := Vector3(-axis.y, 0.0, axis.x)
		var from := INF
		var to := -INF
		for p: Vector2 in station.ring:
			from = minf(from, Platforms.along(station, p))
			to = maxf(to, Platforms.along(station, p))
		for i in int((to - from - 12.0) / 11.0) + 1:
			var there := from + 8.0 + i * 11.0
			var floor := Platforms.at(station, Platforms.spot(station, there, 0.5))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(floor + side * 0.9 + Vector3.UP * 2.3, floor + side * 0.9 + Vector3.UP * 7.5, 1))
			if hit.is_empty():
				continue
			var at := Vector3(floor.x, hit.position.y, floor.z)
			var beside := at + Vector3(axis.x, 0.0, axis.y) * 0.7 + side * 0.9
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(beside + Vector3.DOWN * 1.0, beside + Vector3.UP * 0.6, 1)):
				tubes.append(Transform3D(Basis(Vector3(axis.x, 0.0, axis.y), Vector3.UP, side), at))
			_lamp(at + Vector3.DOWN * 0.35, 0.9, 17.0)
			count.w += 1
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for box: Array in [[AABB(Vector3(-0.75, -0.07, -0.09), Vector3(1.5, 0.07, 0.18)), Color(0.55, 0.56, 0.56, 1.0)], [AABB(Vector3(-0.70, -0.10, -0.06), Vector3(1.4, 0.035, 0.12)), Color(0.90, 0.88, 0.80, 10.0 / 255.0)]]:
		tool.set_color(box[1])
		for axis in 3:
			for way: float in [-1.0, 1.0]:
				var out := Vector3.ZERO
				out[axis] = way
				var a := Vector3.ZERO
				a[(axis + 1) % 3] = 1.0
				var b := out.cross(a)
				var half: Vector3 = box[0].size / 2.0
				tool.set_normal(out)
				for corner: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
					tool.add_vertex(box[0].get_center() + (out + a * corner.x + b * corner.y) * half)
	var mesh := tool.commit()
	mesh.surface_set_material(0, city.materials.Requisite)
	_scatter(mesh, tubes)

func _is_free(taken: Dictionary, at: Vector3) -> bool:
	var cell := Vector2i((Vector2(at.x, at.z) / APART).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for other: Vector3 in taken.get(cell + Vector2i(x, y), []):
				if Vector2(other.x - at.x, other.z - at.z).length() < APART:
					return false
	return true

func _lamp(at: Vector3, strength: float, reach: float) -> void:
	var lamp := Bulb.new(get_world_3d().scenario, at, strength, reach, 1.25, WARM, 0.6)
	RenderingServer.light_set_distance_fade(lamp._light, true, REACH, 0.0, 50.0)
	bulbs.append(lamp)

## Flache Leuchten am Drahtseil. Ihre Lage ist hergeleitet: In den Straßen der Bahn hängen sie in Wirklichkeit auch über der Mitte.
func _round(city: City) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 16
	var profile := [[0.03, 0.30, 0], [0.05, 0.16, 0], [0.13, 0.10, 0], [0.23, 0.05, 0], [0.25, 0.0, 0], [0.22, -0.02, 0], [0.19, -0.02, 1], [0.12, -0.05, 1], [0.0, -0.06, 1]]
	for i in SIDES:
		for k in profile.size() - 1:
			var ring := []
			for turn in 2:
				var w := TAU * (i + turn) / SIDES
				ring.append(Vector3(cos(w) * profile[k][0], profile[k][1], sin(w) * profile[k][0]))
				ring.append(Vector3(cos(w) * profile[k + 1][0], profile[k + 1][1], sin(w) * profile[k + 1][0]))
			tool.set_color(Color(0.90, 0.88, 0.80, 10.0 / 255.0) if profile[k][2] else Color(0.30, 0.32, 0.33, 1.0))
			for corner: int in [0, 2, 1, 1, 2, 3]:
				var way: Vector3 = ring[corner] - Vector3(0, 0.12, 0)
				tool.set_normal(Vector3.DOWN if profile[k][2] else way.normalized())
				tool.add_vertex(ring[corner])
	var mesh := tool.commit()
	mesh.surface_set_material(0, city.materials.Requisite)
	return mesh

func _scatter(mesh: Mesh, places: Array[Transform3D]) -> void:
	var cells := {}
	for place in places:
		cells.get_or_add(Vector2i((Vector2(place.origin.x, place.origin.z) / 256.0).floor()), []).append(place)
	for key: Vector2i in cells:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = cells[key].size()
		for i in cells[key].size():
			many.set_instance_transform(i, cells[key][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

func _process(delta: float) -> void:
	var night := daylight.night
	if absf(night - _shown) > 0.002:
		_shown = night
		for bulb in bulbs:
			bulb.shine(night)
		for flood in floods:
			flood.visible = night > 0.004
			flood.light_energy = flood.get_meta("staerke") * night
	if night < 0.004:
		for beam in _beams:
			beam.visible = false
		return
	_next -= delta
	if _next < 0.0:
		_next = PLACES
		_share()
	for i in BEAMS:
		var beam := _beams[i]
		var car: Variant = _owners[i]
		beam.visible = is_instance_valid(car) and (car as Node3D).is_visible_in_tree()
		if beam.visible:
			beam.light_energy = 5.0 * night
			beam.global_transform = (car as Node3D).global_transform * Transform3D(Basis(Vector3.RIGHT, -0.10), Vector3(0.0, 0.72, -(car as Car).size.z / 2 - 0.05))

## Die nächsten fahrenden Autos bekommen Lichtkegel. Wer schon einen hat, behält ihn, sonst sprängen sie hin und her.
func _share() -> void:
	var here := get_viewport().get_camera_3d().global_position
	var mine: Variant = own.call() if own.is_valid() else null
	var near := traffic.filter(func(c: Node3D): return is_instance_valid(c) and c.is_visible_in_tree() and c.global_position.distance_squared_to(here) < 12100.0)
	near.sort_custom(func(a: Node3D, b: Node3D): return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
	near = near.slice(0, BEAMS - 1)
	_owners[0] = mine
	var free := PackedInt32Array()
	for i in range(1, BEAMS):
		if is_instance_valid(_owners[i]) and _owners[i] in near:
			near.erase(_owners[i])
		else:
			free.append(i)
	for i in free:
		_owners[i] = near.pop_front()  # null, wenn alle versorgt sind
