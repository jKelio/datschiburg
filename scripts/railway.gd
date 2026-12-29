class_name Railway
extends Node3D
## Zugbetrieb am Hauptbahnhof: Fahrwege, Stellwerk, Fahrplan und Lichtsignale. Die Fahrwege stehen in gleise.json.
## Ein Zug rückt immer nur bis zum nächsten Halteplatz vor, an dem er niemandem im Weg steht. Den Abschnitt bis dorthin
## bekommt er erst, wenn kein anderer Zug einen Teil davon beansprucht. So stößt niemand zusammen, und es klemmt nie.

signal whistled(train: Train)
signal doors_moved(train: Train, sound: String)

const STEP := 1.0      # Abstand der Punkte eines Fahrwegs
const ROOM := 45.0     # so viel Platz bleibt zum Zug davor
const EXIT := 500.0    # so weit darf ein Zug über das Ende seines Fahrwegs hinaus, dort sieht ihn niemand mehr
## Fahrweg, Züge im Wechsel, alle so viele Sekunden einer, der erste nach so vielen, Zuggattung und Ziel
const PLAN := [
	["N1", ["fern"], 520.0, 40.0, "EC", "Stuttgart"],
	["N2", ["regio", "dosto_schub"], 470.0, 260.0, "RE", "Ulm"],
	["S3", ["fern"], 520.0, 210.0, "EC", "München"],
	["S4", ["dosto", "regio_lang"], 460.0, 5.0, "RE", "München"],
	["N5", ["dosto_schub", "regio"], 500.0, 150.0, "RE", "Donauwörth"],
	["S6", ["regio_lang"], 480.0, 330.0, "RB", "München"],
	["S7", ["dosto", "regio"], 510.0, 90.0, "RE", "München"],
	["N8", ["regio"], 440.0, 380.0, "RB", "Dinkelscherben"],
	["N9", ["diesel"], 480.0, 60.0, "RB", "Meitingen"],
	["S10", ["diesel"], 450.0, 300.0, "RB", "Füssen"],
	["N14", ["gueter", "kessel"], 620.0, 120.0, "", ""],
	["S15", ["container", "gueter"], 640.0, 420.0, "", ""],
]
const WARM_UP := 900.0  # so lange läuft der Betrieb schon, wenn das Spiel beginnt
## Abgestellte Züge: neben den Bahnsteigen Personenzüge, unter Fahrdraht die ersten, sonst die zweiten. Dahinter Güterwagen.
const PARKED := [
	[["Regio_Kopf", "Regio_Mitte", "-Regio_Mitte", "-Regio_Kopf"], ["Lok", "Dosto_Mitte", "Dosto_Mitte", "Dosto_Mitte", "-Dosto_Steuer"], ["Lok"], ["Fern_Kopf", "Fern_Mitte", "Fern_Buegel", "Fern_Mitte", "-Fern_Kopf"]],
	[["Diesel", "-Diesel"], ["Diesel", "-Diesel", "Diesel", "-Diesel"], ["Dosto_Mitte", "Dosto_Mitte"]],
	[["Container", "-Container", "Container", "Container", "-Container", "Container", "-Container", "Container"], [], ["Schiebewand", "Schiebewand", "-Schiebewand", "Schiebewand", "Schiebewand", "Schiebewand", "Schiebewand"],
		["Hochbord", "Hochbord", "-Hochbord", "Hochbord", "Hochbord", "Hochbord"], ["Kessel", "-Kessel", "Kessel", "Kessel", "Kessel", "-Kessel", "Kessel"], [], ["Lok"], ["Hochbord", "Container", "Container", "Schiebewand"]],
]
const COATS := ["8a4a2c", "5c6a72", "7a7466", "3f5d4c"]  # Anstrich abgestellter Güterwagen

class Route:
	var id := 0
	var name := ""
	var track := 0
	var points := PackedVector3Array()  # alle STEP Meter, Oberkante der Schienen
	var length := 0.0
	var halt := 0.0                     # Mitte des Bahnhofs
	var waits := PackedFloat32Array()   # Halteplätze der Zugspitze
	var lamps := []                     # [Nummer des Signals, Strecke]
	var blocks: Array[Block] = []

	func at(s: float) -> Vector3:
		var i := clampi(int(s / STEP), 0, points.size() - 2)
		return points[i].lerp(points[i + 1], s / STEP - i)

## Stück eines Fahrwegs, auf dem man einem anderen Fahrweg zu nahe kommt
class Block:
	var other: Route
	var from := 0.0
	var to := 0.0
	var there_from := 0.0
	var there_to := 0.0
	var shared := false  # dasselbe Gleis in dieselbe Richtung bis zum Rand der Karte, dort fährt man hintereinander her
	var shift := 0.0     # so viel weiter zählt die Strecke hier als drüben

static var trains: Array[Train] = []
static var routes: Array[Route] = []
static var time := 0.0   # Sekunden seit Betriebsbeginn

var _due := PackedFloat32Array()
var _turn := PackedInt32Array()
var _asked := 0.0
var _lights: MultiMeshInstance3D
var _green := PackedByteArray()
var _watched: Array[Node3D] = []

func setup() -> void:
	trains.clear()
	time = 0.0
	load_routes()
	for i in PLAN.size():
		_due.append(PLAN[i][3])
		_turn.append(0)
	for i in int(WARM_UP / 0.25):
		_run(0.25)
	_build_signals()
	_park()
	var board := Departures.new()
	board.setup(get_parent().city)
	add_child(board)

static func load_routes() -> void:
	if not routes.is_empty():
		return
	var data := Rails.data()
	for f: Dictionary in data.fahrwege:
		var r := _route(f.knoten)
		r.id = routes.size()
		r.name = f.name
		r.track = f.gleis
		r.halt = f.halt
		r.waits = PackedFloat32Array(f.frei)
		r.lamps = f.signale
		routes.append(r)
	for c: Array in data.konflikte:
		_add_block(routes[c[0]], routes[c[1]], c[2], c[3], c[4], c[5])
		_add_block(routes[c[1]], routes[c[0]], c[4], c[5], c[2], c[3])

static func _route(nodes: Array) -> Route:
	var data := Rails.data()
	var r := Route.new()
	var line := PackedVector3Array()
	for i in nodes.size() - 1:
		var piece := Rails.curve(data.knoten[nodes[i]], data.knoten[nodes[i + 1]])
		line.append_array(piece if i == 0 else piece.slice(1))
	r.points = _even(line)
	r.length = (r.points.size() - 1) * STEP
	return r

static func _add_block(mine: Route, other: Route, from: float, to: float, there_from: float, there_to: float) -> void:
	var b := Block.new()
	b.other = other
	b.from = from
	b.to = to
	b.there_from = there_from
	b.there_to = there_to
	var ahead := to > mine.length - 25.0 and there_to > other.length - 25.0
	b.shared = ahead or from < 5.0 and there_from < 5.0
	b.shift = to - there_to if ahead else from - there_from
	mine.blocks.append(b)

## Punkte in gleichen Abständen, dann findet man jede Stelle ohne Suche
static func _even(line: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array([line[0] + Vector3.UP * Rails.TOP])
	var left := STEP
	for i in line.size() - 1:
		var far := Crowd.flat(line[i]).distance_to(Crowd.flat(line[i + 1]))
		var done := 0.0
		while far - done >= left:
			done += left
			left = STEP
			out.append(line[i].lerp(line[i + 1], done / far) + Vector3.UP * Rails.TOP)
		left -= far - done
	return out

func _physics_process(delta: float) -> void:
	_run(delta)
	var viewer := Passerby.viewer
	var eye := get_viewport().get_camera_3d()
	if eye:
		viewer = eye.global_position
	for t in trains:
		t.show_at(viewer)

func _run(delta: float) -> void:
	time += delta
	for t in trains:
		t.step(delta)
	_asked -= delta
	if _asked > 0.0:
		return
	_asked = 0.5
	for i in PLAN.size():
		if time >= _due[i]:
			_send(i)
	for t: Train in trains.duplicate():
		if t.tail() > t.route.length + 5.0:
			trains.erase(t)
			t.queue_free()
		elif t.go - t.front < t.speed * t.speed / (2.0 * Train.BRAKE) + t.speed * 1.5 + 30.0 and (t.served or t.go < t.stop - 0.5):
			extend(t)
	if _lights:
		_show_signals()

## Der Zug dieser Fahrplanzeile, der als Nächster am Bahnsteig hält. Ist keiner unterwegs, kommt der nächste sofort, und
## zwar ahead Meter vor dem Bahnhof statt am Ende der Strecke: Dort sieht ihn niemand, und man wartet nicht minutenlang.
## null, solange die Strecke dort belegt ist.
func call_train(i: int, ahead: float) -> Train:
	for t in trains:
		if t.route.name == PLAN[i][0] and t.stop < INF and not t.served:
			return t
	var route: Route = routes.filter(func(r: Route) -> bool: return r.name == PLAN[i][0])[0]
	return _send(i, route.halt - ahead)

## Nächster Zug nach Plan, sobald am Anfang der Strecke (oder bei from) Platz ist
func _send(i: int, from := 0.0) -> Train:
	var service: Array = PLAN[i]
	var kinds: Array = service[1]
	var kind: String = kinds[_turn[i] % kinds.size()]
	var t := Train.new()
	var route: Route = routes.filter(func(r: Route) -> bool: return r.name == service[0])[0]
	t.setup(kind, route, maxf(from, Train.length_of(Train.KINDS[kind].wagons) + 2.0))
	t.line = service[4]
	t.goal = service[5]
	var next: float = t.front
	for w in t.waits:
		if w > t.front:
			next = w
			break
	if not _is_free(t, next):
		t.free()
		return null
	t.go = next
	t.watched = _watched
	if t.stop < INF:
		t.look_for_platforms()
	t.whistled.connect(func(): whistled.emit(t))
	t.doors_moved.connect(func(sound: String): doors_moved.emit(t, sound))
	trains.append(t)
	add_child(t)
	_turn[i] += 1
	_due[i] = maxf(_due[i] + service[2], time + 60.0) if from == 0.0 else time + service[2]  # nach einem Ruf nicht gleich noch einer
	return t

## Spielfigur und Autos, vor denen Züge bremsen
func watch(list: Array[Node3D]) -> void:
	_watched = list
	for t in trains:
		t.watched = list

## Einen Abschnitt weiter, wenn er frei ist
func extend(t: Train) -> void:
	var next := t.route.length + EXIT
	for w in t.waits:
		if w > t.go + 1.0:
			next = w
			break
	if _is_free(t, next):
		t.go = next

## Darf der Zug bis next vorrücken? Jeder Zug beansprucht alles von seinem Ende bis dorthin, wo er halten darf.
func _is_free(t: Train, next: float) -> bool:
	for o in trains:
		if o == t:
			continue
		if o.route == t.route:
			if o.front > t.front and o.tail() < next + ROOM:
				return false
			continue
		for b in t.route.blocks:
			if b.other != o.route or b.from >= next or b.to <= t.tail() or o.go <= b.there_from or o.tail() >= b.there_to:
				continue
			if b.shared and (o.tail() + b.shift > next + ROOM or o.go + b.shift <= t.tail()):
				continue  # er ist weit genug voraus, oder er bleibt ohnehin dahinter
			return false
	return true

# ---------------------------------------------------------------- Für Anzeigen und Reisende

## Der Zug, der auf diesem Gleis steht oder als Nächster dort hält, samt der Sekunden bis dahin. Leer, wenn keiner unterwegs ist.
static func next_at(track: int) -> Array:
	var best := []
	for t in trains:
		if t.route.track == track and t.stop < INF and not t.served:
			var left := maxf(0.0, t.stop - t.front) / 15.0
			if best.is_empty() or left < best[1]:
				best = [t, left]
	return best

## Wann nach Plan der nächste Zug auf diesem Gleis abfährt: [Zuggattung, Ziel, Sekunden bis dahin]
func planned(track: int) -> Array:
	var best := []
	for i in PLAN.size():
		if routes[i].track == track and PLAN[i][4] != "":
			var due := maxf(_due[i] - time, 0.0) + routes[i].halt / 20.0 + 60.0
			if best.is_empty() or due < best[2]:
				best = [PLAN[i][4], PLAN[i][5], due]
	return best

## Was am Gleis angezeigt wird: [Zuggattung, Ziel, Sekunden bis zur Abfahrt]
func departure(track: int) -> Array:
	var next := next_at(track)
	if next.is_empty():
		return planned(track)
	var t: Train = next[0]
	return [t.line, t.goal, next[1] + (t.wait if t.wait > 0.0 else float(Train.KINDS[t.kind].dwell))]

# ---------------------------------------------------------------- Abgestellte Züge

func _park() -> void:
	var turn := [0, 0, 0]
	for siding: Array in Rails.data().abgestellt:
		var way := _route(siding[2])
		var here := Crowd.flat(way.points[0]) - Platforms.MIDDLE
		var side := here.dot(Vector2(0.86021, -0.50994))  # zur Stadt hin
		var sort := 2 if side < -115.0 or absf(here.dot(Vector2(0.50994, 0.86021))) > 400.0 else (0 if siding[1] else 1)
		var list: Array = PARKED[sort][turn[sort] % PARKED[sort].size()].duplicate()
		turn[sort] += 1
		while not list.is_empty() and Train.length_of(list) > siding[0] - 1.5:
			list.pop_back()
		if list.size() == 1 and list[0] != "Lok" and sort < 2:
			continue
		var wagons := Train.line_up(list)
		var head := 1.0 + Train.length_of(list)
		for i in wagons.size():
			var w := wagons[i]
			var color := Color("2e6a55") if sort < 2 else Color(COATS[(turn[2] + i / 3) % COATS.size()])
			if w.id == "Kessel":
				color = Color(Train.TANKS[i % Train.TANKS.size()])
			var body := Train.body_of(w, color)
			body.transform = Train.frame_on(way, w, head)
			(body.get_child(0) as MeshInstance3D).visibility_range_end = 650.0
			add_child(body)

# ---------------------------------------------------------------- Lichtsignale

const PANEL := Vector3(0.62, 1.25, 0.14)
const HIGH := 4.6       # Mitte der Tafel über der Schiene

## Mast neben dem Gleis, oben die schwarze Tafel mit zwei Lichtern. Die Lichter zeichnet derselbe Shader wie bei den Ampeln.
func _build_signals() -> void:
	var city: City = get_parent().city
	var list: Array = Rails.data().signale
	var cells := {}
	var places: Array[Transform3D] = []
	for s: Array in list:
		var way := Vector2.from_angle(-deg_to_rad(s[2]))
		var right := Vector2(-way.y, way.x)
		var spot := _spot_beside(Vector2(s[0], -s[1]), right * s[3])
		var foot := Rails._frame(Vector3(spot.x, spot.z, spot.y), way)
		var tool := Rails._tool(cells, Vector2i((Vector2(s[0], -s[1]) / City.CELL).floor()))
		Rails.box(tool, foot * Transform3D(Basis(), Vector3(0, -0.1, 0)), Vector3(0.5, 0.5, 0.5), Rails.CONCRETE)
		Rails.bar(tool, foot * Vector3.ZERO, foot * Vector3(0, HIGH + 0.5, 0), 0.055, Color("8b9290"))
		Rails.box(tool, foot * Transform3D(Basis(), Vector3(0, HIGH, 0.10)), PANEL, Color("1d2023"))
		Rails.box(tool, foot * Transform3D(Basis(), Vector3(0, HIGH + PANEL.y / 2.0 + 0.03, 0.22)), Vector3(PANEL.x, 0.05, 0.34), Color("1d2023"))
		Rails.box(tool, foot * Transform3D(Basis(), Vector3(0, HIGH - 1.05, 0.10)), Vector3(0.34, 0.5, 0.05), Color("f0ede4"))
		for i in 2:
			places.append(foot * Transform3D(Basis(), Vector3(0, HIGH + [0.26, -0.26][i], 0.178)))
	for tool: SurfaceTool in cells.values():
		Rails._part(city, tool, city.materials.Requisite).visibility_range_end = 520.0
	_lights = MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.mesh.size = Vector2(2.0, 2.0)
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
		many.set_instance_color(i, SignalLamps.COLORS[0 if i % 2 == 0 else 2])
		many.set_instance_custom_data(i, Color(0.0, float(i % 2 == 0), 0.13))
	_lights.multimesh = many
	_lights.custom_aabb = AABB(Vector3(-1800.0, -60.0, -1500.0), Vector3(3000.0, 160.0, 3300.0))
	_lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lights.material_override = ShaderMaterial.new()
	_lights.material_override.shader = preload("res://shaders/ampel.gdshader")
	add_child(_lights)
	_green.resize(list.size())

## Platz für den Mast neben dem Gleis, in Metern (x, z, Höhe der Schiene). Liegt daneben schon das nächste Gleis, steht er enger.
static func _spot_beside(at: Vector2, aside: Vector2) -> Vector3:
	var high := INF
	var best := aside * 2.3
	var room := -INF
	for r in routes:
		for i in range(0, r.points.size(), 6):
			if Crowd.flat(r.points[i]).distance_squared_to(at) < 25.0:
				high = r.points[i].y if high == INF else high
	for far: float in [2.3, 2.6, 2.1, 2.9, 2.0]:
		var free := INF
		for k: Array in _nodes_near(at):
			free = minf(free, Geometry2D.get_closest_point_to_segment(at + aside * far, k[0], k[1]).distance_to(at + aside * far))
		if free > room + 0.05:
			room = free
			best = aside * far
	return Vector3(at.x + best.x, at.y + best.y, Terrain.height(at.x, at.y) if high == INF else high - Rails.TOP)

## Gleisstücke im Umkreis: [Anfang, Ende]
static func _nodes_near(at: Vector2) -> Array:
	var data := Rails.data()
	var out := []
	for g: Array in data.gleise:
		var a := Vector2(data.knoten[g[0]][0], -data.knoten[g[0]][1])
		if a.distance_squared_to(at) < 900.0:
			out.append([a, Vector2(data.knoten[g[1]][0], -data.knoten[g[1]][1])])
	return out

## Grün, sobald ein Zug daran vorbei darf, hinter seiner Spitze wieder Rot
func _show_signals() -> void:
	var now := PackedByteArray()
	now.resize(_green.size())
	for t in trains:
		for lamp: Array in t.route.lamps:
			if t.front < lamp[1] and t.go > lamp[1] and lamp[1] - t.front < 1200.0:
				now[lamp[0]] = 1
	for i in now.size():
		if now[i] != _green[i]:
			_lights.multimesh.set_instance_custom_data(i * 2, Color(0.0, float(now[i] == 0), 0.13))
			_lights.multimesh.set_instance_custom_data(i * 2 + 1, Color(0.0, float(now[i]), 0.13))
	_green = now
