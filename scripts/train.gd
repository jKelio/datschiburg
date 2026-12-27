class_name Train
extends Node3D
## Ein Zug aus einzelnen Wagen auf einem Fahrweg der Bahn. Wie weit er fahren darf (go), sagt railway.gd, vor Menschen und
## Autos auf dem Gleis bremst er selbst. step() rechnet nur, die Wagen stehen erst dort, wo man sie sehen kann.
## Die Modelle baut werkzeuge/zuege.py.

signal whistled
signal doors_moved(sound: String)

const MODEL := preload("res://assets/fahrzeuge/zuege.glb")
const WHEEL := 0.46    # Halbmesser der Räder
const WIDTH := 2.9
const FLOOR := 0.86    # Unterkante der Türen über der Schiene
const BRAKE := 0.7     # so sanft bremst ein Zug vor Signalen und Bahnsteigen, in m/s²
const PANIC := 3.4     # und so stark, wenn jemand auf dem Gleis ist
const SLOW := 14.0     # Tempo im Bahnhof
const STATION := 470.0  # so weit vor und hinter der Mitte der Bahnsteige gilt es
const DOORS := 2.2     # so viele Sekunden gehen die Türen auf und zu
const WARNING := 2.4   # so lange vor dem Schließen piepen sie
const SIGHT := 1000.0  # weiter weg ist ein Zug keine drei Bildpunkte hoch
const DEPTH := -120.0  # hier warten Wagen, die gerade niemand sieht
## Ab der Wagenmitte nach vorn gezählt: Enden mit halber Kupplung, Drehzapfen und Türen. half = halbe Breite einer Tür, top = Dachhöhe
const WAGONS := {
	Fern_Kopf = {ends = [-12.8, 13.4], pivots = [-8.9, 6.6], doors = [-11.25], half = 0.48, top = 3.83},
	Fern_Mitte = {ends = [-12.8, 12.8], pivots = [-8.9, 8.9], doors = [-11.25, 11.25], half = 0.48, top = 3.83},
	Fern_Buegel = {ends = [-12.8, 12.8], pivots = [-8.9, 8.9], doors = [-11.25, 11.25], half = 0.48, top = 3.83},
	Regio_Kopf = {ends = [-9.8, 10.15], pivots = [-6.3, 6.3], doors = [-2.9, 2.9], half = 0.66, top = 3.93},
	Regio_Mitte = {ends = [-8.9, 8.9], pivots = [-6.0, 6.0], doors = [-2.5, 2.5], half = 0.66, top = 3.93},
	Dosto_Steuer = {ends = [-13.6, 13.88], pivots = [-10.0, 10.0], doors = [-7.0, 7.0], half = 0.66, top = 4.56},
	Dosto_Mitte = {ends = [-13.6, 13.6], pivots = [-10.0, 10.0], doors = [-7.0, 7.0], half = 0.66, top = 4.56},
	Lok = {ends = [-9.66, 9.66], pivots = [-4.9, 4.9], doors = [], half = 0.0, top = 3.80},
	Diesel = {ends = [-10.6, 10.65], pivots = [-6.9, 6.9], doors = [-3.7, 3.3], half = 0.66, top = 3.93},
	Kessel = {ends = [-7.46, 7.46], pivots = [-4.9, 4.9], doors = [], half = 0.0, top = 4.06},
	Container = {ends = [-9.86, 9.86], pivots = [-7.1, 7.1], doors = [], half = 0.0, top = 3.79},
	Schiebewand = {ends = [-8.06, 8.06], pivots = [-5.3, 5.3], doors = [], half = 0.0, top = 4.15},
	Hochbord = {ends = [-7.16, 7.16], pivots = [-4.5, 4.5], doors = [], half = 0.0, top = 3.28},
}
## Zusammenstellungen von vorn nach hinten, ein Minus davor dreht den Wagen um. cruise = Reisetempo, pull = Anfahren in m/s²,
## dwell = Aufenthalt in Sekunden, bei 0 fährt er durch
const KINDS := {
	fern = {wagons = ["Fern_Kopf", "Fern_Mitte", "Fern_Mitte", "Fern_Buegel", "Fern_Mitte", "-Fern_Buegel", "Fern_Mitte", "-Fern_Kopf"], cruise = 27.0, pull = 0.55, dwell = 60.0},
	regio = {wagons = ["Regio_Kopf", "Regio_Mitte", "-Regio_Mitte", "-Regio_Kopf"], cruise = 25.0, pull = 0.9, dwell = 42.0},
	regio_lang = {wagons = ["Regio_Kopf", "Regio_Mitte", "-Regio_Mitte", "-Regio_Kopf", "Regio_Kopf", "Regio_Mitte", "-Regio_Mitte", "-Regio_Kopf"], cruise = 25.0, pull = 0.85, dwell = 48.0},
	dosto = {wagons = ["Lok", "Dosto_Mitte", "Dosto_Mitte", "Dosto_Mitte", "Dosto_Mitte", "-Dosto_Steuer"], cruise = 25.0, pull = 0.6, dwell = 50.0, paint = "2e6a55"},
	dosto_schub = {wagons = ["Dosto_Steuer", "Dosto_Mitte", "Dosto_Mitte", "Dosto_Mitte", "Dosto_Mitte", "-Lok"], cruise = 25.0, pull = 0.6, dwell = 50.0, paint = "2e6a55"},
	diesel = {wagons = ["Diesel", "-Diesel", "Diesel", "-Diesel"], cruise = 22.0, pull = 0.6, dwell = 45.0},
	gueter = {wagons = ["Lok", "Schiebewand", "Schiebewand", "Kessel", "Kessel", "Kessel", "Container", "Hochbord", "Hochbord", "Container", "Schiebewand"], cruise = 20.0, pull = 0.3, dwell = 0.0, paint = "35506b"},
	container = {wagons = ["Lok", "Container", "-Container", "Container", "Container", "-Container", "Container", "-Container", "Container"], cruise = 21.0, pull = 0.3, dwell = 0.0, paint = "8a4a2c"},
	kessel = {wagons = ["Lok", "Kessel", "-Kessel", "Kessel", "Kessel", "-Kessel", "Kessel", "Kessel", "-Kessel", "Kessel", "Kessel", "-Kessel"], cruise = 20.0, pull = 0.28, dwell = 0.0, paint = "4c5a4a"},
}
const TANKS := ["d9dbd8", "8d9499", "c9b98a", "d9dbd8", "3f4a52"]  # Farben der Kesselwagen, der Reihe nach

## Ein Wagen im Zug: turn = 1, wenn er vorwärts steht, sonst -1; offset = von der Zugspitze zurück bis zu seiner Mitte
class Wagon:
	var id: String
	var spec: Dictionary
	var turn := 1.0
	var offset := 0.0
	var reach := Vector2.ZERO    # hinterer und vorderer Drehzapfen in Fahrtrichtung
	var light := 0.0
	var body: AnimatableBody3D
	var mesh: MeshInstance3D
	var serves := Vector2.ZERO   # links und rechts (im Wagen): Liegt dort ein Bahnsteig?

var kind := ""
var route: Railway.Route
var length := 0.0
var front := 0.0       # Strecke der Zugspitze auf dem Fahrweg
var speed := 0.0
var go := 0.0          # bis hierhin darf sie
var stop := INF        # hier hält er am Bahnsteig
var served := false    # hat schon gehalten
var doors := 0.0       # 0 zu bis 1 offen
var wait := 0.0        # so lange bleibt er noch stehen
var goal := ""         # Ziel für die Anzeigen
var line := ""
var waits := PackedFloat32Array()  # hier steht er niemandem im Weg
var wagons: Array[Wagon] = []
var busy := 0          # so viele Reisende stehen gerade in den Türen
var strain := 0.0      # Zugkraft von 0 bis 1, für den Ton
var watched: Array[Node3D] = []  # Spielfigur und Autos, die ihm im Weg sein könnten
var _shown := false
var _look := 0.0
var _clear := INF      # so weit ist das Gleis vor ihm frei
var _whistle := 0.0
var _beat := 0
var _exits := []
var _gates := {}       # Tür -> ab dann ist sie wieder frei

static var _meshes := {}
static var _material: ShaderMaterial
static var _places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/fahrzeuge/zuege.json"))  # Kopf -> Zielanzeige: vorn, oben, Neigung

## Ein einzelner Wagen, ohne Kollision und noch nicht aufgestellt
static func wagon(id: String, color := Color.WHITE) -> MeshInstance3D:
	if _meshes.is_empty():
		var source := MODEL.instantiate()
		for name: String in WAGONS:
			_meshes[name] = (source.get_node(name) as MeshInstance3D).mesh
		source.free()
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/zug.gdshader")
		_material.set_shader_parameter("fahrgaeste", load("res://assets/material/fahrgaeste.webp"))
	var part := MeshInstance3D.new()
	part.mesh = _meshes[id]
	part.material_override = _material
	part.set_instance_shader_parameter("lack", color)
	part.set_instance_shader_parameter("wagen", randf() * 50.0)
	return part

static func length_of(list: Array) -> float:
	var sum := 0.0
	for id: String in list:
		var ends: Array = WAGONS[id.trim_prefix("-")].ends
		sum += ends[1] - ends[0]
	return sum

## Wagen aufreihen, noch ohne Netz und Kollision
static func line_up(list: Array) -> Array[Wagon]:
	var out: Array[Wagon] = []
	var at := 0.0
	for id: String in list:
		var w := Wagon.new()
		w.id = id.trim_prefix("-")
		w.spec = WAGONS[w.id]
		w.turn = -1.0 if id.begins_with("-") else 1.0
		var ends: Array = w.spec.ends
		var pivots: Array = w.spec.pivots
		var nose: float = ends[1] if w.turn > 0.0 else -ends[0]
		w.offset = at + nose
		w.reach = Vector2(pivots[0], pivots[1]) if w.turn > 0.0 else Vector2(-pivots[1], -pivots[0])
		at += ends[1] - ends[0]
		out.append(w)
	return out

func setup(which: String, way: Railway.Route, start: float) -> void:
	kind = which
	route = way
	var spec: Dictionary = KINDS[kind]
	wagons = line_up(spec.wagons)
	length = length_of(spec.wagons)
	front = start
	go = start
	speed = spec.cruise
	wagons[0].light = 1.0 * wagons[0].turn
	wagons[-1].light = -2.0 * wagons[-1].turn
	waits = way.waits.duplicate()
	waits.append(way.halt + length / 2.0)
	waits.sort()
	if spec.dwell > 0.0:
		stop = way.halt + length / 2.0

func tail() -> float:
	return front - length

func is_standing() -> bool:
	return speed < 0.05

## Steht mit offenen Türen am Bahnsteig
func is_boarding() -> bool:
	return doors > 0.9 and wait > 0.0

# ---------------------------------------------------------------- Fahren

func step(delta: float) -> void:
	var spec: Dictionary = KINDS[kind]
	var before := speed
	if wait > 0.0 or doors > 0.0:
		speed = 0.0
		_serve(delta)
	else:
		var top: float = spec.cruise
		var enter := route.halt - STATION
		if front > enter and tail() < route.halt + STATION:
			top = minf(top, SLOW)
		elif front <= enter:
			top = minf(top, sqrt(SLOW * SLOW + 2.0 * BRAKE * (enter - front)))
		var end := go if served or go < stop else stop
		var want := minf(top, sqrt(2.0 * BRAKE * maxf(end - front, 0.0)))
		_look -= delta
		if _look <= 0.0:
			_look = 0.12
			_clear = _way_ahead()
		var hard := BRAKE * 1.6
		if _clear < INF:
			var careful := sqrt(2.0 * PANIC * maxf(_clear - 5.0, 0.0))
			if careful < want:
				want = careful
				hard = PANIC * 1.5
		speed = move_toward(speed, want, (hard if want < speed else float(spec.pull)) * delta)
		front = minf(front + speed * delta, maxf(end, front))
		if not served and stop - front < 0.03:
			front = stop
			speed = 0.0
			wait = spec.dwell
			doors_moved.emit("zug_tueren_auf")
	_whistle = maxf(0.0, _whistle - delta)
	strain = move_toward(strain, clampf((speed - before) / maxf(delta, 0.001) / float(spec.pull), 0.0, 1.0), delta * 1.5)

## Aufenthalt: Türen auf, warten, Türen zu. Solange jemand in der Tür steht, bleiben sie offen.
func _serve(delta: float) -> void:
	if wait > 0.0:
		doors = minf(1.0, doors + delta / DOORS)
		if wait > WARNING and wait - delta <= WARNING:
			doors_moved.emit("zug_piepen")
		wait -= delta
		if wait <= 0.0 and busy > 0:
			wait = 0.5
		if wait <= 0.0:
			doors_moved.emit("zug_tueren_zu")
	else:
		doors = maxf(0.0, doors - delta / DOORS)
		if doors <= 0.0:
			served = true

## Abstand bis zum nächsten Menschen oder Auto auf dem Gleis, so weit der Bremsweg reicht. Sonst INF.
func _way_ahead() -> float:
	if not _shown or watched.is_empty():
		return INF
	var head := Crowd.flat(route.at(front))
	var reach := speed * speed / (2.0 * PANIC) + 14.0
	for o in watched:
		if not is_instance_valid(o) or not o.is_visible_in_tree():
			continue
		var at := Crowd.flat(o.global_position)
		var room := WIDTH / 2.0 + (0.45 if o is not Car else 1.2)
		if at.distance_to(head) > reach + 6.0:
			continue
		var d := 0.0
		while d <= reach:
			var p := route.at(front + d)
			if Crowd.flat(p).distance_squared_to(at) < room * room and absf(o.global_position.y - p.y) < 3.0:
				if _whistle <= 0.0 and (speed > 1.0 or served and doors <= 0.0):
					_whistle = 5.0
					whistled.emit()
				if d < 2.0 and speed > 1.0 and o is Player:
					_push_off(o)
				return d
			d += 0.8
	return INF

## Wer es nicht mehr rechtzeitig vom Gleis schafft, springt im letzten Augenblick zur Seite
func _push_off(who: Player) -> void:
	var frame := wagons[0].body.global_transform if wagons[0].body else Transform3D()
	var along := Crowd.flat(-frame.basis.z * wagons[0].turn).normalized()
	var side := Vector2(-along.y, along.x)
	var off := (Crowd.flat(who.global_position) - Crowd.flat(route.at(front))).dot(side)
	var way := side if off >= 0.0 else -side
	var up := 3.0
	var here := Crowd.flat(who.global_position)
	if Platforms.under(here + way * 2.4) and not Platforms.under(here - way * 3.2):
		way = -way
	elif Platforms.under(here + way * 2.4):
		up = 6.2  # Bahnsteige auf beiden Seiten: hinauf
	who.velocity = Vector3(way.x * 7.0, up, way.y * 7.0) + Vector3(along.x, 0, along.y) * speed * 0.6

# ---------------------------------------------------------------- Zeigen

## Wagen dorthin stellen, wo der Zug gerade ist. Ferne Züge rücken seltener vor, ganz ferne gar nicht.
func show_at(viewer: Vector3) -> void:
	_beat += 1
	var near := minf(viewer.distance_to(route.at(front)), viewer.distance_to(route.at(tail())))
	near = minf(near, viewer.distance_to(route.at(front - length / 2.0)))
	if near > SIGHT:
		if _shown:
			_hide()
		return
	if near > 260.0 and _shown and _beat % (2 if near < 600.0 else 4) > 0:
		return
	if not _shown:
		_shown = true
		if wagons[0].body == null:
			_build()
	for w in wagons:
		_place(w)

func _hide() -> void:
	_shown = false
	for w in wagons:
		w.body.visible = false
		w.body.position = Vector3(0, DEPTH, 0)

func _build() -> void:
	var spec: Dictionary = KINDS[kind]
	var tank := 0
	for w in wagons:
		var color := Color(spec.get("paint", "ffffff"))
		if w.id == "Kessel":
			color = Color(TANKS[(tank + route.id) % TANKS.size()])
			tank += 1
		w.body = body_of(w, color)
		w.mesh = w.body.get_child(0)
		add_child(w.body)
	if goal and wagons[0].turn > 0.0 and _places.has(wagons[0].id):  # vorn steht, wohin er fährt
		var sign: Array = _places[wagons[0].id]
		var text := (line + " " + goal).to_upper()
		var at := Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -deg_to_rad(sign[2])), Vector3(0, sign[1], -sign[0]))
		var wide := Tram.LED.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x / 64.0
		wagons[0].body.add_child(Tram.label(text, Tram.LED, minf(0.24, 1.5 / wide), at, 120.0))

static func body_of(w: Wagon, color: Color) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.add_child(wagon(w.id, color))
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	var ends: Array = w.spec.ends
	shape.shape.size = Vector3(WIDTH, w.spec.top - 0.35, ends[1] - ends[0] - 0.5)
	shape.position = Vector3(0, w.spec.top / 2.0 + 0.175, -(ends[0] + ends[1]) / 2.0)
	body.add_child(shape)
	return body

## Lage eines Wagens, wenn die Zugspitze bei head steht: Er ruht auf seinen beiden Drehgestellen
static func frame_on(way: Railway.Route, w: Wagon, head: float) -> Transform3D:
	var behind := way.at(head - w.offset + w.reach.x)
	var ahead := way.at(head - w.offset + w.reach.y)
	var dir := (ahead - behind).normalized()
	return Transform3D(Basis.looking_at(dir * w.turn), behind - dir * w.reach.x)

func _place(w: Wagon) -> void:
	var middle := front - w.offset
	var inside := middle > 1.0 and middle < route.length - 1.0
	w.body.visible = inside
	if not inside:
		w.body.position = Vector3(0, DEPTH, 0)
		return
	w.body.global_transform = frame_on(route, w, front)
	w.mesh.set_instance_shader_parameter("zustand", Vector4(w.serves.x * doors, w.serves.y * doors, fposmod(front * w.turn / WHEEL, TAU), w.light))

## An welchen Seiten liegt ein Bahnsteig? Ein Wagen öffnet eine Seite nur, wenn man an allen seinen Türen aussteigen kann.
func look_for_platforms() -> void:
	for w in wagons:
		w.serves = Vector2.ZERO
		if w.spec.doors.is_empty():
			continue
		var frame := frame_on(route, w, stop)
		for side in 2:
			var sign := 1.0 if side == 1 else -1.0
			w.serves[side] = float(w.spec.doors.all(func(y: float) -> bool: return not Platforms.under(Crowd.flat(frame * Vector3(sign * (WIDTH / 2.0 + 0.75), 0, -y))).is_empty()))

## Alle Türen am Bahnsteig, solange er steht: [Mitte der Schwelle, Richtung hinaus, Wagen]
func exits() -> Array:
	if not _exits.is_empty():
		return _exits
	for w in wagons:
		var frame := frame_on(route, w, front)
		for side in 2:
			if w.serves[side] > 0.0:
				var sign := 1.0 if side == 1 else -1.0
				for y: float in w.spec.doors:
					_exits.append([frame * Vector3(sign * WIDTH / 2.0, FLOOR, -y), Crowd.flat(frame.basis.x * sign).normalized(), w])
	return _exits

## Eine Tür nach der anderen: Ist diese gerade frei, geht jetzt jemand hindurch
func take_door(i: int) -> bool:
	if doors < 0.95 or Railway.time < _gates.get(i, 0.0):
		return false
	_gates[i] = Railway.time + 1.5
	return true

func motion() -> Vector2:
	return (Crowd.flat(route.at(front)) - Crowd.flat(route.at(front - 1.0))).normalized() * speed

## Nächste Stelle des Zugs, für den Ton
func nearest(to: Vector3) -> Vector3:
	var best := route.at(front)
	for i in range(1, 9):
		var p := route.at(front - length * i / 8.0)
		if p.distance_squared_to(to) < best.distance_squared_to(to):
			best = p
	return best
