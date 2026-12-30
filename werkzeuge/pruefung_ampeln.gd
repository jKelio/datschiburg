extends RefCounted
## Prüfungen der Ampeln, Abbiegespuren, Blinker und Bremslichter: godot --path . -- --test --nur-ampeln
## Bilder dazu: godot --path . -- --fotos --ampeln
## Erst die Standorte und Schaltpläne aller Anlagen, dann der Verkehr an zwei großen Kreuzungen im Zeitraffer.

const LONGEST := 100.0  # so viele Sekunden wartet niemand auf Grün
const TRIAL := 300.0    # so lange rechnet der Trockenlauf jede Anlage durch, in Sekunden
const PACE := 0.25      # in so großen Schritten
const TOWN := {Theater = Vector2(-405, -71), Königsplatz = Vector2(-310, 425)}  # Ost, Süd
const WATCH := 50       # so viele Sekunden wird jeder Ort beobachtet
const STUCK := 40.0     # so lange steht niemand mitten auf der Kreuzung, das wäre mehr als eine Phase
const DRAWS := 300      # so oft wählt ein Auto an jeder Kreuzung seinen Fahrstreifen
const CLEARED := 12.0   # so lange nach dem Rot aller Entgegenkommenden wartet dort niemand mehr auf sie, auch nicht wegen einer Bahn
const SHOWN := {Signals.RED: [0], Signals.READY: [0, 1], Signals.GREEN: [2], Signals.AMBER: [1]}  # diese Lichter leuchten: 0 Rot, 1 Gelb, 2 Grün
const GLASS := {blinker = Vector3(0.941, 0.627, 0.188), brake = Vector3(0.831, 0.165, 0.125), smoked = Vector3(0.557, 0.102, 0.090)}  # Farben aus autos.py
const STAGE := Vector3(0.0, 300.0, 0.0)  # hoch über der Stadt läuft niemand durchs Bild

var test: Node
var main: Node
var _faults := {}      # was der Verkehr falsch gemacht hat -> Beispiele
var _counts := {}      # und was er richtig gemacht hat, damit eine leere Straße nicht als Erfolg zählt
var _longest := 0.0
var _where := ""
var _lines := {}       # Auto -> Haltlinien vor ihm: Meter von der Stoßstange
var _turning := {}     # Auto auf einer Kreuzung -> [Kreuzung, Richtung bei der Einfahrt, Blinker dabei, ob er wechselte]
var _early := {}       # Auto -> [Kreuzung, Blinker zwölf Meter davor]
var _last := {}        # Auto -> wo es beim letzten Blick war
var _lanes := {}       # Auto -> auf welcher Spur

var _beside := {}      # wer am Bordstein eines Überwegs steht
var _ground: Image     # Bodenkarte: Rot ist der Abstand zum Rand der Fahrbahn, Alpha der zum Gleis

func run(node: Node) -> void:
	test = node
	main = test.main
	_ground = (load("res://assets/stadt/boden_sdf.png") as Texture2D).get_image()
	_check_stops()
	_check_masts()
	_check_lamps()
	await _check_car_lights()
	_check_strips()
	_check_phases()
	_check_plans()
	await _check_player()
	await _check_town()

# ---------------------------------------------------------------- Haltlinien, Masten und Lampen

## Ist vor jedem Haltepunkt eine Linie gemalt, und liegt er vor dem Überweg und nicht darauf oder dahinter?
func _check_stops() -> void:
	var painted := []
	for line: Array in (load("res://assets/stadt/strassenraum.json") as JSON).data.linien:
		if is_equal_approx(line[0], 0.25):
			painted.append([Vector2(line[3][0], -line[3][1]), Vector2(line[3][-2], -line[3][-1])])
	var walks := []
	for plant in Signals.plants:
		walks.append_array(plant.groups.filter(func(g): return g.is_walk()))
	var wrong := []
	var count := 0
	for plant in Signals.plants:
		for g in plant.groups:
			for halt: Array in g.halts:
				count += 1
				var lane := Traffic.lanes[halt[0]]
				var way := lane.points + (Traffic.lanes[lane.next[0]].points if lane.next else PackedVector2Array())
				var at := way[mini(int(halt[1] / lane.step), way.size() - 1)]
				var text := " bei %d, %d" % [at.x, -at.y]
				if not painted.any(func(line): return absf(_metre(way, line[0], line[1], halt[1]) - 0.3) < 0.8):
					wrong.append("keine Linie" + text)
				for walk: Signals.Group in walks:
					var far := _metre(way, walk.a, walk.b, halt[1])
					if far > -13.0 and far < 2.4:
						wrong.append("Überweg %.1f m dahinter" % far + text)
	test.check("Haltlinien liegen vor den Überwegen", count > 100 and wrong.is_empty(), "%d Fahrstreifen, falsch: %s" % [count, wrong.slice(0, 6)])

## Wo ein Weg eine Linie kreuzt: Meter hinter der Stelle from, INF, wenn gar nicht
static func _metre(way: PackedVector2Array, a: Vector2, b: Vector2, from: float) -> float:
	var s := -from
	for i in way.size() - 1:
		var hit = Geometry2D.segment_intersects_segment(way[i], way[i + 1], a, b)
		if hit != null:
			return s + way[i].distance_to(hit)
		s += way[i].distance_to(way[i + 1])
	return INF

## Steht jeder Mast da, fest und auf dem Gehweg, und sieht man von jeder Haltlinie und jedem Bordstein ein Licht?
func _check_masts() -> void:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var props: Node = (load("res://assets/requisiten/moebel.glb") as PackedScene).instantiate()
	var standing := {}  # Modell -> wo es wirklich steht
	for id: String in SignalLamps.HEADS:
		standing[id] = []
		for part: MultiMeshInstance3D in main.city.find_children("*", "MultiMeshInstance3D", true, false):
			if part.multimesh.mesh == props.get_node(id).mesh:
				for i in part.multimesh.instance_count:
					standing[id].append(part.transform * part.multimesh.get_instance_transform(i))
	props.free()
	var passing: Array[RID] = []  # was gerade vorbeifährt, verdeckt ein Licht nur kurz
	for body: CollisionObject3D in Traffic.cars + main.trams.reduce(func(all, t): return all + t._nodes, []):
		passing.append(body.get_rid())
	var wrong := []
	var count := 0
	for plant in Signals.plants:
		for g in plant.groups:
			for mast: Array in g.masts:
				count += 1
				var at := Terrain.on(mast[1], -mast[2])
				var text := "%s bei %d, %d " % [mast[0], mast[1], mast[2]]
				if not standing[mast[0]].any(func(place): return place.origin.distance_to(at) < 0.1):
					wrong.append(text + "fehlt")
				if _on_road(Crowd.flat(at)) > 0.1 and range(8).all(func(i): return Crowd.is_outside(at + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0) * 0.7)):  # an einer Hauswand ohne Gehweg schon
					wrong.append(text + "auf der Fahrbahn")
				if _on_map(Crowd.flat(at)).a * 4.0 < 1.4:
					wrong.append(text + "im Gleis")
				var body := PhysicsPointQueryParameters3D.new()
				body.position = at + Vector3.UP
				body.collision_mask = 1
				if space.intersect_point(body).is_empty():
					wrong.append(text + "hält niemanden auf")
				if not Crowd.is_outside(at - Basis(Vector3.UP, deg_to_rad(mast[3])).z * 0.4):
					wrong.append(text + "in einem Haus")
			for look: Array in _looks(g):
				var on := Vector3(look[1].x, 0.0, look[1].y)
				var side := on.cross(Vector3.UP) * 0.5  # ein schmaler Pfosten vor der Nase zählt nicht
				if not [Vector3.ZERO, side, -side, on * (0.0 if g.is_walk() else 3.0)].any(func(off): return g.masts.any(func(mast): return _is_readable(space, mast, look[0] + off, look[1], passing))):
					wrong.append("kein Licht zu sehen von %d, %d" % [look[0].x, -look[0].z])
	test.check("Ampelmasten stehen richtig", count > 280 and wrong.is_empty(), "%d Masten an %d Anlagen, falsch: %d %s" % [count, Signals.plants.size(), wrong.size(), wrong.slice(0, 8)])

## Augen und Blickrichtung aller, die an dieser Ampel warten: hinter dem ersten Auto, wo beim Fahren die Kamera ist, oder an
## beiden Bordsteinen
static func _looks(g: Signals.Group) -> Array:
	if g.is_walk():
		var over := (g.b - g.a).normalized()
		var a := g.a - over * 0.8
		var b := g.b + over * 0.8
		return [[Terrain.on(a.x, a.y, 1.65), over], [Terrain.on(b.x, b.y, 1.65), -over]]
	return g.halts.map(func(halt):
		var lane := Traffic.lanes[halt[0]]
		var k := clampi(int(halt[1] / lane.step), 1, lane.points.size() - 1)
		var ahead := (lane.points[k] - lane.points[k - 1]).normalized()
		var eye := lane.points[k - 1].lerp(lane.points[k], halt[1] / lane.step - k + 1) - ahead * 9.0
		return [Terrain.on(eye.x, eye.y, 2.6), ahead])

static func _is_readable(space: PhysicsDirectSpaceState3D, mast: Array, eye: Vector3, ahead: Vector2, passing: Array[RID]) -> bool:
	var foot := Transform3D(Basis(Vector3.UP, deg_to_rad(mast[3])), Terrain.on(mast[1], -mast[2]))
	for head: Vector2 in SignalLamps.HEADS[mast[0]]:
		var glass := foot * Vector3(head.x, head.y, -SignalLamps.FRONT)
		var to := glass - eye
		if to.length() < 40.0 and Crowd.flat(to).normalized().dot(ahead) > 0.72 and -foot.basis.z.dot(-to.normalized()) > 0.5 and space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, glass, 1, passing)).is_empty():
			return true
	return false

## Sitzen die Gläser knapp vor den Gehäusen aus moebel.py und nicht darin, daneben oder hinter einer Blende?
func _check_lamps() -> void:
	var props: Node = (load("res://assets/requisiten/moebel.glb") as PackedScene).instantiate()
	var wrong := []
	for id: String in SignalLamps.HEADS:
		var faces := (props.get_node(id).mesh as Mesh).get_faces()
		var walk := id == "Fussgaengerampel"
		var radius := SignalLamps.WALK if walk else SignalLamps.CAR
		for head: Vector2 in SignalLamps.HEADS[id]:
			for i in 2 if walk else 3:
				for off: Vector2 in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
					var gap := _depth(faces, head - Vector2(0.0, i * (2.0 * radius + SignalLamps.GAP)) + off * radius * 0.9) + SignalLamps.FRONT
					if gap < 0.002 or gap > 0.04:
						wrong.append("%s, Licht %d: %.3f m" % [id, i, gap])
	props.free()
	var lamps: SignalLamps = main.traffic.find_children("*", "SignalLamps", true, false)[0]
	for plant in lamps._of:
		for lamp: Array in lamps._of[plant]:
			if plant in lamps.get_parent()._awake and (lamps.multimesh.get_instance_custom_data(lamp[0]).g > 0.5) != (lamp[2] in SHOWN[lamp[1].state]):
				wrong.append("falsches Licht an bei %d, %d" % [plant.at.x, -plant.at.y])
	test.check("Lampen sitzen vor ihren Gehäusen", wrong.is_empty(), "%d Lichter, falsch: %s" % [lamps.multimesh.instance_count, wrong.slice(0, 6)])

## Vorderste Fläche eines Netzes an dieser Stelle, von vorn gesehen
static func _depth(faces: PackedVector3Array, at: Vector2) -> float:
	var first := INF
	for i in range(0, faces.size(), 3):
		var a := Vector2(faces[i].x, faces[i].y)
		var b := Vector2(faces[i + 1].x, faces[i + 1].y)
		var c := Vector2(faces[i + 2].x, faces[i + 2].y)
		var area := (b - a).cross(c - a)
		if absf(area) < 0.000001:
			continue
		var u := (at - a).cross(c - a) / area
		var v := (b - a).cross(at - a) / area
		if u >= 0.0 and v >= 0.0 and u + v <= 1.0:
			first = minf(first, faces[i].z + u * (faces[i + 1].z - faces[i].z) + v * (faces[i + 2].z - faces[i].z))
	return first

# ---------------------------------------------------------------- Leuchten der Autos

## Haben alle Modelle Blinker und Bremslichter an den richtigen Ecken, und leuchtet im Bild die richtige Seite?
func _check_car_lights() -> void:
	var wrong := []
	for model: String in Car.MODELS:
		var parts: Node = Car.MODELS[model].scene.instantiate()
		var corners := {}
		var mesh: Mesh = parts.get_node("Karosserie").mesh
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			for k in arrays[Mesh.ARRAY_VERTEX].size():
				var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][k]
				var c: Color = arrays[Mesh.ARRAY_COLOR][k]
				for id: String in GLASS:
					if Vector3(c.r, c.g, c.b).distance_to(GLASS[id]) < 0.02:
						corners[[id, p.z > 0.0, p.x > 0.0]] = true
		parts.free()
		for right in [false, true]:
			if not corners.has(["smoked" if Car.MODELS[model].has("smoked") else "blinker", true, right]):
				wrong.append(model + " blinkt hinten nicht")
			if not corners.has(["blinker", false, right]):
				wrong.append(model + " blinkt vorn nicht")
			if not corners.has(["brake", true, right]) or corners.has(["brake", false, right]):
				wrong.append(model + " ohne richtiges Bremslicht")
	var camera := Camera3D.new()
	main.add_child(camera)
	camera.make_current()
	await test.ticks(40)  # bis dahin steht das erste Spiegelbild, siehe Reflections._settling
	var seen := []
	for model in ["kompakt", "taxi"]:
		var car: Car = main.cars.filter(func(c: Car): return c.model == model)[0]
		var home := car.global_transform
		var still := car.freeze
		car.freeze = true
		car.set_physics_process(false)
		await test.ticks(2)  # kurz nach dem Start schreibt ihm die Physik sonst noch einmal die alte Lage zurück
		for rear in [true, false]:
			_pose(car, camera, 0.0 if rear else PI)
			await test.ticks(16)  # Reflections sieht nur alle 0,2 s nach, was sich spiegelt
			var off := await _picture(car, 0, false)
			var left := Vector2i.ZERO
			for i in 40:  # bis er leuchtet
				left = left.max(_changed(off, await _picture(car, -1, false), not rear))
				if maxi(left.x, left.y) >= 20:
					break
			var brake := _changed(off, await _picture(car, 0, true), not rear)
			seen.append("%s %s: Blinker %s, Bremse %s" % [model, "hinten" if rear else "vorn", left, brake])
			if left.x < 20 or left.y * 20 > left.x or (mini(brake.x, brake.y) < 60 if rear else maxi(brake.x, brake.y) > 5):
				wrong.append(seen[-1])
		await _picture(car, 0, false)
		car.global_transform = home
		car.freeze = still
		car.set_physics_process(not still)
	camera.free()
	main.camera_rig.camera.make_current()
	test.check("Blinker und Bremslichter leuchten richtig", wrong.is_empty(), "Bildpunkte links und rechts: %s%s" % [", ".join(seen), "" if wrong.is_empty() else ", falsch: %s" % [wrong]])

## Ein Auto vor die Kamera stellen: turn = 0 zeigt es von hinten
static func _pose(car: Car, camera: Camera3D, turn: float) -> void:
	camera.fov = 34.0
	camera.global_position = STAGE + Vector3(0.0, 1.1, car.size.z / 2.0 + 4.5)
	camera.look_at(STAGE + Vector3.UP * 0.75)
	car.global_transform = Transform3D(Basis(Vector3.UP, turn), STAGE)

func _picture(car: Car, blinker: int, braking: bool) -> Image:
	car.blinker = blinker
	car.braking = braking
	car._show_lights()
	return await _take()

func _take() -> Image:
	for i in 2:
		await test.get_tree().process_frame
	await RenderingServer.frame_post_draw
	return test.get_viewport().get_texture().get_image()

## Bildpunkte des Autos, die sich zwischen zwei Bildern deutlich geändert haben, links und rechts der Wagenmitte
static func _changed(a: Image, b: Image, mirrored: bool) -> Vector2i:
	var found := Vector2i.ZERO
	var middle := a.get_width() / 2
	for x in range(int(a.get_width() * 0.25), int(a.get_width() * 0.75), 2):
		for y in range(int(a.get_height() * 0.3), int(a.get_height() * 0.7), 2):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.12:
				found[int(x > middle) if not mirrored else int(x < middle)] += 1
	return found

# ---------------------------------------------------------------- Schaltpläne

## Verteilen sich die Autos vor einer Ampel auf alle Fahrstreifen? Eines davon plant seinen Weg auf jeder Spur, von der es zu
## mehreren weitergeht, oft genug neu.
func _check_strips() -> void:
	var strips := {}
	for plant in Signals.plants:
		for g in plant.groups:
			for halt: Array in g.halts if g.halts.size() > 1 else []:
				strips[int(halt[0])] = true
	var d: Driver = Traffic.cars[0]
	var kept := [d.route, d.place_in_route, d.along, d.rng.state]
	d.place_in_route = 0
	d.along = 0.0
	d.rng.seed = 1
	var open := {}
	var used := {}
	for i in Traffic.lanes.size():
		if Traffic.lanes[i].knot >= 0:
			continue
		var goals := Array(Traffic.lanes[i].next).map(func(id): return Traffic.lanes[id].next[0] if Traffic.lanes[id].knot >= 0 and Traffic.lanes[id].next else id)
		goals = goals.filter(func(id): return strips.has(id))
		for id: int in goals:
			open[id] = true
		for k in DRAWS if goals else 0:
			d.route = [i]
			d._plan(Traffic.lanes[i].length + 0.5)
			used[d.route[-1]] = true
	d.route = kept[0]
	d.place_in_route = kept[1]
	d.along = kept[2]
	d.rng.state = kept[3]
	var unused := open.keys().filter(func(id): return not used.has(id)).map(func(id): return Vector2i(Traffic.lanes[id].points[-1] * Vector2(1.0, -1.0)))
	test.check("Autos verteilen sich auf alle Fahrstreifen", unused.is_empty() and open.size() > 60, "%d von %d, nie benutzt: %s" % [used.keys().filter(func(id): return strips.has(id)).size(), strips.size(), unused])

## Wer gemeinsam Grün hat, darf sich nicht in die Quere kommen. Ausgenommen sind Linksabbieger, die den Gegenverkehr
## abwarten, und Abbieger, die Fußgänger durchlassen. Hier noch einmal unabhängig von ampeln.gd nachgerechnet.
func _check_phases() -> void:
	var wrong := []
	var ways := {}  # Anlage -> [[Gruppe, Weg mit den Stücken davor und danach, Winkel, Weg über die Kreuzung], ...]
	for lane in Traffic.lanes:
		if lane.light:
			for id in lane.next:
				var arc := Traffic.lanes[id]
				var points := lane.points.slice(-8) + arc.points
				for after in arc.next:
					points.append_array(Traffic.lanes[after].points.slice(0, 8))
					break
				ways.get_or_add(lane.light.plant, []).append([lane.light, points, Traffic.bend(lane.points, Traffic.lanes[arc.next[0]].points), arc.points])
	var pairs := 0
	for plant in Signals.plants:
		for g in plant.groups:
			if not plant.phases.any(func(phase): return g in phase):
				wrong.append("Gruppe ohne Phase bei %d, %d" % [plant.at.x, -plant.at.y])
		for phase: Array in plant.phases:
			for a: Signals.Group in phase:
				for b: Signals.Group in phase:
					if b in a.against:
						wrong.append("unverträgliche Phase bei %d, %d" % [plant.at.x, -plant.at.y])
		for a: Array in ways.get(plant, []):
			for b: Array in ways[plant]:
				if a[0] != b[0] and b[0] not in a[0].against:
					pairs += 1
					if minf(a[2], b[2]) > -Traffic.TURN and _cross(a[3], b[3]):
						wrong.append("Autos kreuzen sich bei %d, %d" % [plant.at.x, -plant.at.y])
			for g in plant.groups:
				if g.is_walk() and g not in a[0].against and absf(a[2]) < Traffic.TURN:
					pairs += 1
					if _crosses_line(a[1], g.a.lerp(g.b, 0.05), g.a.lerp(g.b, 0.95)):
						wrong.append("Autos fahren geradeaus über den Überweg bei %d, %d" % [(g.a.x + g.b.x) / 2.0, -(g.a.y + g.b.y) / 2.0])
	test.check("Phasen vertragen sich", pairs > 300 and wrong.is_empty(), "%d Paare, falsch: %d %s" % [pairs, wrong.size(), wrong.slice(0, 6)])

static func _cross(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for i in a.size() - 1:
		if _crosses_line(b, a[i], a[i + 1]):
			return true
	return false

static func _crosses_line(way: PackedVector2Array, from: Vector2, to: Vector2) -> bool:
	for i in way.size() - 1:
		if Geometry2D.segment_intersects_segment(way[i], way[i + 1], from, to) != null:
			return true
	return false

## Alle Anlagen im Trockenlauf: Erst wartet überall ständig jemand, dann mal hier und mal dort, und jede Minute kommt eine
## Bahn. Nie dürfen sich Grünzeiten überschneiden, jeder kommt an die Reihe, und Überwege bleiben gesperrt, bis sie leer sind.
func _check_plans() -> void:
	var live := [Signals.plants, Signals._walks]
	Signals.plants = []
	Signals._walks = {}
	Signals.prepare()
	var control: Signals = main.traffic.find_children("*", "Signals", true, false)[0]
	var wrong := {}
	var worst := 0.0
	var at := Vector2.ZERO
	var greens := 0
	for plant in Signals.plants:
		var ended := {}  # Gruppe -> wann ihr Grün oder Gelb endete
		var before := {}
		for i in int(TRIAL / PACE):
			var time := i * PACE
			var tram := 60.0 - fposmod(time, 60.0)
			for k in plant.groups.size():
				var g := plant.groups[k]
				if time < TRIAL / 2.0 or sin(time / 17.0 + k * 2.1) > 0.3:
					g.quiet = 0.0
				if g.rails:
					g.trams = PackedVector2Array([Vector2(tram - minf(g.clearing, 10.0) - 1.5, tram + 4.0)])
					if tram > 56.0:  # die vorige ist noch da
						g.trams.append(Vector2(-10.0, tram - 56.0))
					Signals.block(g)
			control._step(plant, PACE)
			for g in plant.groups:
				if g.asked > worst:
					worst = g.asked
					at = plant.at
				if g.state == Signals.RED and before.get(g, Signals.RED) != Signals.RED:
					ended[g] = time
				if g.state == Signals.GREEN and before.get(g) != Signals.GREEN:
					greens += 1
					for other in g.against:
						if other.state != Signals.RED or time - ended.get(other, -100.0) < other.clearing - PACE:
							wrong["nicht geräumt bei %d, %d" % [plant.at.x, -plant.at.y]] = true
				before[g] = g.state
				for other in g.against:
					if g.state != Signals.RED and other.state != Signals.RED:
						wrong["beide grün bei %d, %d" % [plant.at.x, -plant.at.y]] = true
	Signals.plants = live[0]
	Signals._walks = live[1]
	test.check("Schaltpläne halten bei viel Andrang", wrong.is_empty() and worst < LONGEST and greens > 700, "%d-mal Grün, längstes Rot %.0f s bei %d, %d, falsch: %s" % [greens, worst, at.x, -at.y, wrong.keys().slice(0, 6)])

# ---------------------------------------------------------------- Im Verkehr

## Ist sonst niemand unterwegs, dann bekommt auch der Spieler Grün, zu Fuß am Bordstein und im Auto vor der Haltlinie.
## Solange er Rot hat, steht das in hero_waits.
func _check_player() -> void:
	var player: Player = main.player
	var home := player.position
	var plant := _quiet_plant()
	main.traffic.limit = 0
	for d in Traffic.cars:
		d.leave()
	var hidden: Array = test._hide_people(Terrain.on(plant.at.x, plant.at.y), 150.0)
	var idle := _idle(plant)
	var walk: Signals.Group = idle.filter(func(g): return g.is_walk())[0]
	var drive: Signals.Group = idle.filter(func(g): return not g.is_walk())[0]
	var aside := Terrain.on(plant.at.x + 60.0, plant.at.y, 30.0)
	var resting := func(): return walk.state == Signals.RED and drive.state == Signals.RED and not Signals.hero_waits
	player.position = aside
	player.set_physics_process(false)
	test._fast(8)
	await test.ticks(25 * 60)
	var red: bool = resting.call()
	player.position = Terrain.on(walk.a.x, walk.a.y, 0.1)
	var on_foot := await _until_green(walk)
	player.position = aside
	await test.ticks(25 * 60)
	red = red and resting.call()
	var lane := Traffic.lanes[drive.halts[0][0]]
	var line := int(drive.halts[0][1] / lane.step)
	var at := lane.points[line - 3]
	var ahead := (lane.points[line] - at).normalized()
	var car: Car = main.cars[0]
	var parked := car.global_transform
	car.wake()
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-ahead.x, -ahead.y)), Terrain.on(at.x, at.y, 0.1))
	car.linear_velocity = Vector3.ZERO
	player.set_physics_process(true)
	player.position = car.to_global(Vector3(-1.9, 0.1, 0.0))
	await test.ticks(10)
	main.toggle_car()
	var driving := await _until_green(drive)
	var seated: bool = main.car == car
	main.toggle_car()
	test._fast(1)
	car.freeze = true
	await test.ticks(2)
	car.global_transform = parked
	player.position = home
	test._show_people(hidden)
	main.traffic.limit = Traffic.MOST
	test.check("Auch der Spieler bekommt Grün", red and seated and on_foot[1] and driving[1] and on_foot[0] < 40.0 and driving[0] < 40.0, "zu Fuß nach %.1f s, im Auto nach %.1f s, gemeldet %s %s, vorher rot %s" % [on_foot[0], driving[0], on_foot[1], driving[1], red])

## Gruppen, die Rot haben, solange niemand kommt
static func _idle(plant: Signals.Plant) -> Array:
	return plant.groups.filter(func(g): return g.against and g not in plant.phases[0])

## Eine Anlage mit Überweg und Zufahrt in Ruhe, möglichst nahe am Rathausplatz. Sie darf keine Bahn haben, die alles aufhält.
static func _quiet_plant() -> Signals.Plant:
	var fit := Signals.plants.filter(func(plant): return plant.groups.all(func(g): return g.rails.is_empty() and g.shared == Vector2.INF) \
			and _idle(plant).any(func(g): return g.is_walk()) and _idle(plant).any(func(g): return not g.is_walk()))
	return fit.reduce(func(best, plant): return plant if plant.at.length() < best.at.length() else best)

## So viele Sekunden dauert es bis Grün, und ob hero_waits bis dahin und nur bis dahin galt
func _until_green(g: Signals.Group) -> Array:
	var time := 0.0
	var told := true
	for i in 2:  # wo der Spieler steht, meldet main.gd nur einmal je Bild, im Zeitraffer sind das viele Takte
		await test.get_tree().process_frame
	await test.ticks(12)
	while g.state != Signals.GREEN and time < LONGEST:
		told = told and Signals.hero_waits
		await test.ticks(6)
		time += 0.1
	await test.ticks(12)
	return [time, told and not Signals.hero_waits]

func _check_town() -> void:
	var player: Player = main.player
	var home := player.position
	player.set_physics_process(false)
	test._fast(8)
	for place: String in TOWN:
		player.position = Terrain.on(TOWN[place].x, TOWN[place].y, 30.0)  # über den Dächern steht die Spielfigur niemandem im Weg
		_lines.clear()
		_turning.clear()
		_early.clear()
		_beside.clear()
		await test.ticks(30)
		for i in WATCH * 10:
			await test.ticks(6)
			_watch_lights(TOWN[place])
			_watch_cars()
			_watch_people(TOWN[place])
			_watch_trams(TOWN[place])
	test._fast(1)
	player.position = home
	player.set_physics_process(true)
	_report("Nie haben zwei Grün, die sich in die Quere kommen", "grün", 40)
	test.check("Jeder bekommt rechtzeitig Grün", _longest < LONGEST, "längstes Rot %.0f s %s" % [_longest, _where])
	_report("Autos halten bei Rot", "über die Haltlinie", 60)
	_report("Kreuzungen bleiben frei", "über die Kreuzung", 60)
	_report("Fußgänger warten auf Grün", "über die Straße", 3)
	_report("Blinker passen zur Fahrtrichtung", "abgebogen", 15)
	_report("Abbiegespuren werden benutzt", "darauf gewechselt", 8)
	_report("Bahnen haben an Ampeln freie Fahrt", "Bahn an der Ampel", 4)

## Eine Beobachtung melden: Beispiele für Fehler, und wie oft es richtig war. Weniger als least davon beweisen nichts.
func _report(label: String, id: String, least: int) -> void:
	var bad: Array = _faults.get(id, {}).keys()
	test.check(label, bad.is_empty() and _counts.get(id, {}).size() >= least, "%d-mal %s%s" % [_counts.get(id, {}).size(), id, "" if bad.is_empty() else ", falsch: %d %s" % [bad.size(), bad.slice(0, 5)]])

func _good(id: String, what: Variant) -> void:
	_counts.get_or_add(id, {})[what] = true

func _bad(id: String, what: String) -> void:
	_faults.get_or_add(id, {})[what] = true

func _watch_lights(middle: Vector2) -> void:
	for plant in Signals.plants:
		if plant.at.distance_to(middle) > 230.0:
			continue
		for g in plant.groups:
			if g.asked > _longest:
				_longest = g.asked
				_where = "bei %d, %d" % [plant.at.x, -plant.at.y]
			if g.state == Signals.GREEN and g.since < 0.15:
				_good("grün", [g, Engine.get_physics_frames()])
			if g.state != Signals.RED and g.against.any(func(o): return o.state != Signals.RED):
				_bad("grün", "bei %d, %d" % [plant.at.x, -plant.at.y])

func _watch_cars() -> void:
	for d in Traffic.cars:
		var moved: float = d.here.distance_to(_last.get(d, d.here))
		_last[d] = d.here
		if not d.visible or d.crashed or moved > 5.0:  # traffic.gd hat es an eine andere Stelle gesetzt
			_lines.erase(d)
			_turning.erase(d)
			_early.erase(d)
			_lanes.erase(d)
			continue
		var text := "Auto %d bei %d, %d" % [d.number, d.here.x, -d.here.y]
		var ahead := {}
		var left := -d.along - d.size.z / 2.0
		for id in d.route.slice(d.place_in_route):
			for light: Array in Traffic.lanes[id].lights:
				var line := Vector2(id, light[0])
				if ahead.has(line):  # wer um den Block fährt, hat dieselbe Spur zweimal vor sich
					continue
				ahead[line] = left + light[0]
				if ahead[line] <= 0.0 and _lines.get(d, {}).get(line, 0.0) > 0.0:
					_good("über die Haltlinie", [d, line, Engine.get_physics_frames()])
					if light[1].state in [Signals.RED, Signals.READY] and light[1].since > 0.15:
						_bad("über die Haltlinie", text)
			left += Traffic.lanes[id].length
		_lines[d] = ahead
		if Traffic.lanes[d.lane_id()].aim != 0 and _lanes.get(d, d.lane_id()) != d.lane_id():
			_good("darauf gewechselt", [d, d.lane_id(), Engine.get_physics_frames()])
		_lanes[d] = d.lane_id()
		if d._knot >= 0 and Traffic.lanes[d.before].light:
			var gap := d.to_line - d.size.z / 2.0
			if d._granted and gap < 0.0:
				_good("über die Kreuzung", [d, d._knot])
				if d.stood > STUCK or d.yielding and not d.jammed and _is_over(Traffic.lanes[d.before].light):
					_bad("über die Kreuzung", text + " räumt sie nicht")
				for other in Traffic.near(d.here, 6.0):
					for x in [-0.4, 0.4]:
						for z in [-0.45, 0.0, 0.45]:
							if other != d and other.distance_to(d.global_transform * Vector3(d.size.x * x, 0.0, d.size.z * z)) <= 0.0:
								_bad("über die Kreuzung", "%s steckt in Auto %d" % [text, other.number])
			elif not d._granted and d.speed < 0.1 and gap < Traffic.lanes[d.before].back - 0.5:
				_bad("über die Kreuzung", text + " wartet hinter der Haltlinie")
		_watch_blinker(d, text)

## Haben diese Zufahrt und alle, die mit ihr zusammen Grün bekommen, längst wieder Rot?
static func _is_over(light: Signals.Group) -> bool:
	var red := func(g: Signals.Group) -> bool: return g.is_walk() or g.state == Signals.RED and g.since > CLEARED
	return light.plant.phases.all(func(phase): return light not in phase or phase.all(red))

## Der Blinker muss schon zwölf Meter vor der Kreuzung stimmen und bis dahinter so bleiben. Was richtig ist, sagt die
## Richtung, in die das Auto danach wirklich schaut. Leichte Biegungen dazwischen dürfen beides sein.
func _watch_blinker(d: Driver, text: String) -> void:
	var gap := d.to_line - d.size.z / 2.0
	if d._knot >= 0 and gap > 9.0 and gap < 12.0 and Traffic.lanes[d.lane_id()].knot < 0 and d.along > d.size.z / 2.0:  # sonst blinkt es noch von der vorigen
		_early[d] = [d._knot, d.blinker]
	if _turning.has(d) and (d._knot != _turning[d][0] or d.crossing.is_empty()):
		var start: Array = _turning[d]
		var angle := rad_to_deg(start[1].angle_to(d._ahead))
		var want := int(signf(angle))
		if absf(angle) < 25.0:
			want = 0
		if absf(angle) < 25.0 or absf(angle) > 45.0:
			if want != 0:
				_good("abgebogen", [d, start[0], Engine.get_physics_frames()])
			var early: Array = _early.get(d, [-1, 0])
			if start[2] != want or start[3] or early[0] == start[0] and early[1] != want:
				_bad("abgebogen", "%s dreht %.0f Grad, Blinker %d, davor %s" % [text, angle, start[2], early])
		_turning.erase(d)
	elif _turning.has(d):
		_turning[d][3] = _turning[d][3] or d.blinker != _turning[d][2]
	elif d._knot >= 0 and gap < 0.0 and gap > -2.0:
		_turning[d] = [d._knot, d._ahead, d.blinker, false]

func _on_map(at: Vector2) -> Color:
	return _ground.get_pixelv(Vector2i((at - City.AREA.position) * _ground.get_width() / City.AREA.size.x))

## Meter bis zum Rand der Fahrbahn, daneben negativ
func _on_road(at: Vector2) -> float:
	return (_on_map(at).r8 - 127.5) * 8.0 / 255.0

## Wer geht bei Rot hinüber? Es zählt das Licht, bis man zwei Meter weit ist, bis dahin könnte man noch zurück. Wer nur an
## einer Ecke entlangläuft oder von der Seite kommt, zählt nicht.
func _watch_people(middle: Vector2) -> void:
	for plant in Signals.plants:
		if plant.at.distance_to(middle) > 130.0:
			continue
		for g in plant.groups:
			if not g.is_walk():
				continue
			var over := (g.b - g.a).normalized()
			var wide := g.a.distance_to(g.b)
			for p in Crowd.near((g.a + g.b) / 2.0, wide / 2.0 + 1.6):
				if absf((p.here - g.a).cross(over)) > 2.5:
					continue
				var deep := (p.here - g.a).dot(over)
				deep = minf(deep, wide - deep)
				var red := 0.0 if g.state == Signals.GREEN else g.since
				var now := Engine.get_physics_frames()
				var start: Array = _beside.get(p, [null, 0.0, p.here, now])
				if deep < 0.2:
					_beside[p] = [g, red, p.here, now]
				elif start[0] != g or now - start[3] > 8:
					_beside.erase(p)
				elif deep < Signals.BARELY:
					start[1] = red
					start[3] = now
				else:
					var way: Vector2 = p.here - start[2]
					if absf(way.dot(over)) > absf(way.cross(over)):
						_good("über die Straße", [p, g, Engine.get_physics_frames()])
						if start[1] > Signals.LATEST + 0.5 and p._panic <= 0.0:
							_bad("über die Straße", "%d, %d, rot seit %.1f s" % [p.here.x, -p.here.y, start[1]])
					_beside.erase(p)

func _watch_trams(middle: Vector2) -> void:
	for t: Tram in main.trams:
		var head := t.position_of_head()
		var at := Crowd.flat(head)
		for plant in Signals.plants:
			if plant.at.distance_to(at) > 45.0 or plant.at.distance_to(middle) > 230.0:
				continue
			_good("Bahn an der Ampel", [t, plant])
			if t._still > 8.0:
				_bad("Bahn an der Ampel", "steht %.0f s bei %d, %d" % [t._still, head.x, -head.z])
			for g in plant.groups:  # wo sie auf derselben Spur fährt, soll es Grün sein
				if g.state == Signals.GREEN and g.shared == Vector2.INF and t._speed > 1.0 and Array(g.rails).any(func(p): return p.distance_to(at) < 1.5):
					_bad("Bahn an der Ampel", "kreuzt bei Grün, %d, %d" % [head.x, -head.z])
		for d in Traffic.near(Crowd.flat(head), 45.0):
			for x in [-0.45, 0.45]:
				for z in [-0.45, 0.0, 0.45]:
					if t.touches(d.global_transform * Vector3(d.size.x * x, 0.0, d.size.z * z), -0.2):
						_bad("Bahn an der Ampel", "fährt in Auto %d bei %d, %d" % [d.number, d.here.x, -d.here.y])

# ---------------------------------------------------------------- Bilder

## ampeln_leuchten: jedes Modell von hinten, wie es links blinkt und bremst, und von vorn, wie es rechts blinkt.
## ampeln_masten: die Schaltbilder aus der Nähe und aus sechzig Metern, zuletzt der lange Ausleger über drei Fahrstreifen.
## Danach der Verkehr mit den Augen von Fahrern und Fußgängern und ein Auto beim Abbiegen.
func sheets(node: Node, camera: Camera3D) -> void:
	test = node
	main = test.main
	main.set_process(false)  # sonst rückt main.gd den Verkehr wieder zur Spielfigur
	main.player.hide()
	await test.ticks(100)  # bis die Autos stehen
	await _sheet_cars(camera)
	await _sheet_masts(camera)
	var places := {theater = Vector2(-405, -71), koenigsplatz = Vector2(-310, 425), leonhardsberg = Vector2(224, -193)}
	for id: String in places:
		await _town(camera, id, places[id])

func _save(id: String, images: Array, columns: int) -> void:
	var sheet := Image.create(columns * 640, ceili(images.size() / float(columns)) * 360, false, Image.FORMAT_RGB8)
	for i in images.size():
		images[i].convert(Image.FORMAT_RGB8)
		images[i].resize(640, 360, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(images[i], Rect2i(0, 0, 640, 360), Vector2i(i % columns, i / columns) * Vector2i(640, 360))
	sheet.save_png("%s/%s.png" % [test.folder, id])

func _sheet_cars(camera: Camera3D) -> void:
	var images := []
	for model: String in Car.MODELS:
		var car: Car = main.cars.filter(func(c: Car): return c.model == model)[0]
		car.freeze = true
		car.set_physics_process(false)
		for turn: float in [0.0, PI]:
			_pose(car, camera, turn)
			await test.ticks(3)
			var off := await _picture(car, 0, turn == 0.0)
			var image: Image
			for i in 40:
				image = await _picture(car, -1 if turn == 0.0 else 1, turn == 0.0)
				if _changed(off, image, false) != Vector2i.ZERO:
					break
			images.append(image)
		car.global_position += Vector3.UP * 100.0
	_save("ampeln_leuchten", images, 4)

func _sheet_masts(camera: Camera3D) -> void:
	main.traffic.limit = 0
	for d in Traffic.cars:
		d.leave()
	var control: Signals = main.traffic.find_children("*", "Signals", true, false)[0]
	control.set_physics_process(false)
	var lamps: SignalLamps = control.find_children("*", "SignalLamps", true, false)[0]
	var images := []
	var plant := _plant_at(Vector2(224, -193))
	var drive: Signals.Group = plant.groups.filter(func(g): return not g.is_walk() and g.masts[0][0] == "Ampelausleger" and Traffic.lanes[g.halts[0][0]].length < 60.0)[0]
	var walk: Signals.Group = plant.groups.filter(func(g): return g.is_walk())[0]
	for far in [false, true]:
		for state in [Signals.RED, Signals.READY, Signals.GREEN, Signals.AMBER]:
			drive.state = state
			lamps.show_plant(plant)
			var arm := _place_of(drive.masts[0])
			var eye := arm.origin - arm.basis.z * (60.0 if far else 11.0) + arm.basis.x * 2.5
			await _look(camera, Terrain.on(eye.x, eye.z, 1.8 if far else 2.4), arm * Vector3(1.8, 4.2, 0.0), 20.0 if far else 50.0)
			images.append(await _take())
	for far in [false, true]:
		for state in [Signals.RED, Signals.GREEN]:
			walk.state = state
			lamps.show_plant(plant)
			var post := _place_of(walk.masts[0])
			var eye := post.origin - post.basis.z * (walk.a.distance_to(walk.b) + 2.0 if far else 3.2)
			await _look(camera, Terrain.on(eye.x, eye.z, 1.7), post * Vector3(0.0, 2.3, 0.0), 40.0)
			images.append(await _take())
	for other in Signals.plants:
		for g in other.groups:
			if images.size() < 16 and g.masts.any(func(mast): return mast[0] == "Ampelausleger_lang"):
				for state in [Signals.RED, Signals.READY, Signals.GREEN, Signals.AMBER]:
					g.state = state
					lamps.show_plant(other)
					var lane := Traffic.lanes[g.halts[1][0]]
					var eye := lane.points[int((g.halts[1][1] - 12.0) / lane.step)]
					await _look(camera, Terrain.on(eye.x, eye.y, 2.2), _place_of(g.masts[0]) * Vector3(4.0, 3.6, 0.0))
					images.append(await _take())
	_save("ampeln_masten", images, 4)
	control.set_physics_process(true)
	main.traffic.limit = Traffic.MOST

func _plant_at(at: Vector2) -> Signals.Plant:
	return Signals.plants.reduce(func(best, plant): return plant if plant.at.distance_to(at) < best.at.distance_to(at) else best)

static func _place_of(mast: Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(mast[3])), Terrain.on(mast[1], -mast[2]))

func _look(camera: Camera3D, from: Vector3, to: Vector3, fov := 62.0) -> void:
	camera.fov = fov
	camera.look_at_from_position(from, to)
	Passerby.viewer = from
	await test.ticks(10)

## Warten, bis an einem Ort etwas Bestimmtes zu sehen ist, dann abdrücken
func _town(camera: Camera3D, id: String, middle: Vector2) -> void:
	var plant := _plant_at(middle)
	Passerby.viewer = Terrain.on(middle.x, middle.y, 30.0)
	camera.look_at_from_position(Passerby.viewer, Terrain.on(middle.x, middle.y + 1.0))
	test._fast(8)
	await test.ticks(20 * 480)
	var wanted := ["fahrer", "fussgaenger", "abbieger"]
	for i in 900:
		await test.ticks(48)
		for kind: String in wanted.duplicate():
			var spot := _scene(plant, kind)
			if spot.is_empty():
				continue
			test._fast(1)
			camera.fov = 45.0 if kind == "abbieger" else 62.0
			var best: Image
			for k in 8:  # der Blinker soll gerade leuchten
				if spot.size() > 2:
					spot = _behind(spot[2])
				camera.look_at_from_position(spot[0], spot[1])
				Passerby.viewer = spot[0]
				var image := await _take()
				if best == null or _lit(image) > _lit(best):
					best = image
				await test.ticks(5)
			best.save_png("%s/ampeln_%s_%s.png" % [test.folder, id, kind])
			wanted.erase(kind)
			test._fast(8)
		if wanted.is_empty():
			break
	test._fast(1)
	if wanted:
		print("Kein Bild: %s %s" % [id, wanted])

## Kamera und Blickpunkt für ein Bild und das Auto, dem sie folgt. Leer, wenn es gerade nichts zu sehen gibt.
func _scene(plant: Signals.Plant, kind: String) -> Array:
	for g in plant.groups:
		if kind == "fahrer" and not g.is_walk() and g.state == Signals.RED:
			var lane := Traffic.lanes[g.halts[0][0]]
			var queue := Traffic.cars.filter(func(d): return d.visible and d.speed < 0.1 and d.lane_id() == g.halts[0][0] and g.halts[0][1] - d.along < 14.0)
			if queue.size() >= 2 and g.halts[0][1] > 26.0:
				var eye := lane.points[int((g.halts[0][1] - 24.0) / lane.step)]
				var to := lane.points[int(g.halts[0][1] / lane.step)]
				return [Terrain.on(eye.x, eye.y, 3.0), Terrain.on(to.x, to.y, 2.6)]
		elif kind == "fussgaenger" and g.is_walk() and g.state == Signals.RED:
			for end: Array in [[g.a, g.b], [g.b, g.a]]:
				var over: Vector2 = (end[1] - end[0]).normalized()
				if Crowd.near(end[0], 2.5).filter(func(p): return p._held).size() >= 2:
					var eye: Vector2 = end[0] - over * 6.5 + over.orthogonal() * 1.6
					if Crowd.is_outside(Terrain.on(eye.x, eye.y)):
						return [Terrain.on(eye.x, eye.y, 1.75), Terrain.on(end[1].x, end[1].y, 1.6)]
	if kind == "abbieger":
		for d in Traffic.cars:
			if d.visible and d.blinker != 0 and d.speed > 2.0 and Traffic.lanes[d.lane_id()].knot >= 0 and d.here.distance_to(plant.at) < 45.0 and absf(rad_to_deg(d._ahead.angle_to(Traffic.lanes[d.before].points[-1] - Traffic.lanes[d.before].points[-2]))) > 25.0:
				return _behind(d)
	return []

static func _behind(d: Driver) -> Array:
	return [d.global_transform * Vector3(-1.6 * d.blinker, 1.5, d.size.z / 2.0 + 4.0), d.global_position + Vector3.UP * 0.7, d]

## So viel ist in der Bildmitte vom Gelb eines leuchtenden Blinkers zu sehen
static func _lit(image: Image) -> int:
	var found := 0
	var size := image.get_size()
	for x in range(size.x / 4, size.x * 3 / 4, 2):
		for y in range(size.y / 4, size.y * 3 / 4, 2):
			var c := image.get_pixel(x, y)
			found += int(c.r > 0.95 and c.g > 0.72 and c.g < 0.88 and c.b < 0.42)
	return found
