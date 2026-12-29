class_name Crowd
extends Node3D
## Das Leben auf den Straßen: stellt die Leute auf, bewegt sie und weiß, wer oder was ihnen im Weg ist.

## Hier ist immer jemand: Mitte (x, z), Umkreis, Zahl der Leute
const PLACES := [
	[Vector2(-20, 14), 27.0, 30],     # Rathausplatz
	[Vector2(40, -8), 7.0, 4],        # Fischmarkt
	[Vector2(30, 199), 17.0, 14],     # Moritzplatz und Merkurbrunnen
	[Vector2(-185, 70), 24.0, 14],    # Stadtmarkt
	[Vector2(-128, -3), 11.0, 8],     # Annastraße
	[Vector2(114, 433), 15.0, 10],    # Herkulesbrunnen
	[Vector2(-300, 318), 26.0, 12],   # Park am Königsplatz
	[Vector2(-812, 326), 20.0, 14],   # Bahnhofsvorplatz
	[Vector2(-72, -360), 20.0, 10],   # Domplatz
	[Vector2(153, 712), 14.0, 8],     # Ulrichsplatz
	[Vector2(-391, -102), 9.0, 8],    # Vorplatz des Staatstheaters
	[Vector2(515, 325), 18.0, 8],     # Willy-Brandt-Platz
]
## Haltestellen: Hier warten die Leute und stehen meistens
const STOPS := [
	[Vector2(-268, 396), 27.0, 18],   # Königsplatz
	[Vector2(16, 25), 9.0, 6],        # Rathausplatz
	[Vector2(-21, 208), 12.0, 6],     # Moritzplatz
	[Vector2(-723, 336), 10.0, 6],    # Hauptbahnhof
]
## Reisende je Bahnsteig, sie stehen bis zu TRAVEL_REACH Meter von der Mitte des Bahnhofs
const TRAVELLERS := {"1": 11, "2/3": 14, "4/5": 14, "6/7": 12, "8/9": 9, "10/12": 6}
const TRAVEL_REACH := 48.0
const WALKERS := 96     # höchstens so viele sind auf den Wegen rund um den Spieler unterwegs
const QUIET := 0.4      # Anteil davon in Straßen ohne Läden
const PARTIES := [1, 1, 2, 1, 3, 1, 2, 1, 1, 2, 1, 4]  # so viele gehören jeweils zusammen
const FOUNTAINS := [[Vector2(-5.4, -9.9), 7.0], [Vector2(36.8, 190.4), 4.2], [Vector2(114.1, 433.5), 6.2]]  # samt Stufen
const CAFES := [[Vector2(-51, 31), 8.5], [Vector2(-43, -13), 8.5]]
const CELL := 3.0       # Feld für die Suche nach Nachbarn
const SHOP_CELL := 40.0
const CHEST := 0.95     # in dieser Höhe wird geprüft, ob der Weg frei ist
const ELBOW := 0.28     # so viel Platz bleibt zu Wänden und Pfosten

static var people: Array[Passerby] = []
static var cars: Array[Car] = []
static var trams: Array[Tram] = []
static var coming: Array[Tram] = []  # Bahnen in der Nähe, die gerade fahren
static var player: Player
static var _cells := {}      # Feld -> Leute darin
static var _parked := {}     # Feld -> Autos darin
static var _shops := {}      # Feld -> Zahl der Läden
static var _map := PackedByteArray()  # Bodenkarte, ein Punkt je Meter: Straße, Platz, Grün, Abstand zum Gleis
static var _wet := PackedByteArray()  # ebenso Schotter und Wasser
static var _space: PhysicsDirectSpaceState3D
static var _probe := PhysicsShapeQueryParameters3D.new()  # sucht freie Wege
static var _touch := PhysicsShapeQueryParameters3D.new()  # etwas größer, spürt Wände schon vorher

var _beat := 0
var _last := Vector3.INF

func setup(data: Dictionary) -> void:
	people.clear()
	_shops.clear()
	for s: Array in data.laeden:
		var cell := Vector2i((Vector2(s[0], -s[1]) / SHOP_CELL).floor())
		_shops[cell] = _shops.get(cell, 0) + 1
	_map = _raster("boden_sdf", Image.FORMAT_RGBA8)
	_wet = _raster("boden_belag", Image.FORMAT_RG8)
	for query in [_probe, _touch]:
		query.shape = SphereShape3D.new()
		query.shape.radius = 0.22 if query == _probe else ELBOW
		query.collision_mask = 1 | Furniture.SHY
	Walker.load_paths(data.fusswege)
	var party := 0
	for place: Array in PLACES + STOPS:
		var left: int = place[2]
		while left > 0:
			var size := mini(PARTIES[party % PARTIES.size()], left)
			_party(size, func() -> Passerby:
				var p := Passerby.new()
				p.center = place[0]
				p.radius = place[1]
				p.waits = place in STOPS
				return p)
			left -= size
			party += 1
	for station in Platforms.list:
		var count: int = TRAVELLERS[station.name]
		for i in count:
			add(Traveller.make(station, Platforms.along(station, Platforms.MIDDLE) + lerpf(-TRAVEL_REACH, TRAVEL_REACH, (i + 0.5) / count)))
	var left := WALKERS
	while left > 0:
		var size := mini(PARTIES[party % PARTIES.size()], left)
		_party(size, func() -> Passerby: return Walker.new())
		left -= size
		party += 1

func _raster(file: String, format: Image.Format) -> PackedByteArray:
	var img := (load("res://assets/stadt/%s.png" % file) as Texture2D).get_image()
	img.resize(int(City.AREA.size.x), int(City.AREA.size.y), Image.INTERPOLATE_BILINEAR)
	img.convert(format)
	return img.get_data()

## Einer führt, die anderen gehen mit
func _party(size: int, make: Callable) -> void:
	var first: Passerby = make.call()
	add(first)
	for i in size - 1:
		var mate := Passerby.new()
		mate.leader = first
		first.mates.append(mate)
		add(mate)

## Jemand kommt dazu, beim Start oder später als Fahrgast eines Taxis. Aus luck wird sein Aussehen, ohne Angabe ist es in
## jeder Partie dasselbe
func add(who: Passerby, luck := -1) -> void:
	who.rng.seed = luck if luck >= 0 else 100 + people.size()
	who.number = people.size()
	people.append(who)
	add_child(who)

## Er ist weg, etwa ins Taxi gestiegen. Freigeben muss ihn, wer ihn nicht mehr braucht
func remove(who: Passerby) -> void:
	people.erase(who)
	for cell: Array in _cells.values():
		cell.erase(who)
	for other in people:
		other._others.erase(who)  # sonst weicht ihm noch jemand aus
	remove_child(who)

func _physics_process(delta: float) -> void:
	_space = get_world_3d().direct_space_state
	_beat += 1
	if _beat < 3:  # die Kollision der Stadt steht erst nach dem ersten Takt bereit
		return
	var jumped := _last.distance_squared_to(Passerby.viewer) > 3600.0
	_last = Passerby.viewer
	if _beat % 6 == 0 or _beat == 3 or jumped:
		_sort()
	if _beat % 60 == 0 or _beat == 3:
		_sort_cars()
	# Nach einem Ortswechsel sind sofort überall Leute, sonst tauchen sie nach und nach auf
	if jumped:
		for p in people:
			p.settle()
	for p in people:
		if p.visible or jumped or (_beat + p.number) % 8 == 0:  # wer gerade nicht zu sehen ist, schaut nur ab und zu nach
			p.tick(delta if p.visible else delta * 8.0, _beat)
	if jumped:
		_sort()  # gleich danach stellt der Verkehr seine Autos auf und muss wissen, wo jemand steht

func _sort() -> void:
	_cells.clear()
	for p in people:
		if p.visible:
			enter(p)
	coming.assign(trams.filter(func(t: Tram): return t.is_coming(Passerby.viewer)))

static func enter(p: Passerby) -> void:
	_cells.get_or_add(Vector2i((p.here / CELL).floor()), []).append(p)

func _sort_cars() -> void:
	_parked.clear()
	for c in cars:
		_parked.get_or_add(Vector2i((Vector2(c.global_position.x, c.global_position.z) / 6.0).floor()), []).append(c)

## So viele der Wegegänger sollen rund um den Spieler unterwegs sein: viele zwischen Läden, wenige in ruhigen Straßen
static func wanted() -> int:
	return roundi(WALKERS * lerpf(QUIET, 1.0, bustle(Vector2(Passerby.viewer.x, Passerby.viewer.z))))

## Wie belebt ist es hier? 0 bis 1, gemessen an den Läden im Umkreis
static func bustle(at: Vector2) -> float:
	var cell := Vector2i((at / SHOP_CELL).floor())
	var count := 0
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			count += _shops.get(Vector2i(x, y), 0)
	return minf(count / 26.0, 1.0)

static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

# ---------------------------------------------------------------- Wer oder was ist im Weg?

static func near(at: Vector2, room: float, but: Passerby = null) -> Array[Passerby]:
	var found: Array[Passerby] = []
	var a := Vector2i(((at - Vector2(room, room)) / CELL).floor())
	var b := Vector2i(((at + Vector2(room, room)) / CELL).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for p: Passerby in _cells.get(Vector2i(x, y), []):
				if p != but and p.here.distance_squared_to(at) < room * room:
					found.append(p)
	return found

## Autos und fahrende Bahnen in der Nähe: [Knoten, halbe Breite, Höhe und Länge]
static func vehicles(at: Vector2) -> Array:
	var found := []
	var a := Vector2i(((at - Vector2(4, 4)) / 6.0).floor())
	var b := Vector2i(((at + Vector2(4, 4)) / 6.0).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for c: Car in _parked.get(Vector2i(x, y), []):
				if c not in Passerby.danger and flat(c.global_position).distance_squared_to(at) < 16.0:
					found.append([c, c.size * 0.5])
	for c in Passerby.danger:
		if flat(c.global_position).distance_squared_to(at) < 900.0:
			found.append([c, c.size * 0.5])
	for d in Traffic.near(at, 5.0):
		found.append([d, d.size * 0.5])
	for t in coming:
		t.parts_near(at, found)
	return found

## Autos, die der Spieler abgestellt hat oder die am Straßenrand parken
static func standing_near(at: Vector2, room: float) -> Array[Car]:
	var found: Array[Car] = []
	var a := Vector2i(((at - Vector2(room, room)) / 6.0).floor())
	var b := Vector2i(((at + Vector2(room, room)) / 6.0).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for c: Car in _parked.get(Vector2i(x, y), []):
				if c != Traffic.hero and flat(c.global_position).distance_squared_to(at) < room * room:
					found.append(c)
	return found

## Bahnen und Autos, die gleich in der Nähe vorbeikommen
static func rolling(at: Vector2) -> Array:
	var found := []
	for t in coming:
		if not t.lane.is_empty() and at.distance_squared_to(t.lane[0]) < 2500.0:
			found.append(t)
	for d in Traffic.near(at, 40.0):
		if not d.lane.is_empty() and (at - d.here).dot(d.lane[-1] - d.here) > 0.0:
			found.append(d)
	return found

## Steht hier ein Auto oder eine Bahn, oder kommt gleich eines vorbei? Dort taucht niemand auf. is_free allein genügt
## nicht, es kennt fahrende Autos nur dort, wo sie einen Takt vorher waren.
static func is_in_way(at: Vector2) -> bool:
	for d in Traffic.near(at, 40.0):
		if d.distance_to(Vector3(at.x, d.global_position.y, at.y)) < 0.6 or d.way_out(at) != Vector2.ZERO:
			return true
	var spot := Terrain.on(at.x, at.y)
	return trams.any(func(t: Tram): return t.touches(spot, 0.4) or t.way_out(at) != Vector2.ZERO)

## Freie Strecke vom Standpunkt from in eine Richtung, höchstens so weit wie reach. Es zählt alles Feste: Häuser, Zäune,
## Bäume, Laternen, Tische, Autos und Bahnen, nur but nicht.
static func clear(from: Vector3, way: Vector2, reach: float, but: CollisionObject3D = null) -> float:
	way = way.normalized() * reach
	_probe.transform.origin = from + Vector3.UP * CHEST
	_probe.motion = Terrain.walk(from.x + way.x, from.z + way.y) - from
	if but:
		_probe.exclude = [but.get_rid()]
	var part := _space.cast_motion(_probe)[0]
	if but:
		_probe.exclude = []
	return part * reach

## Steht hier nichts Festes? but zählt nicht
static func is_free(at: Vector3, but: CollisionObject3D = null) -> bool:
	_probe.transform.origin = at + Vector3.UP * CHEST
	if but:
		_probe.exclude = [but.get_rid()]
	var free := _space.intersect_shape(_probe, 1).is_empty()
	if but:
		_probe.exclude = []
	return free

## Richtung weg von einer Wand oder einem Pfosten, umso länger, je näher sie sind. Null, wenn dort nichts ist.
static func off_wall(at: Vector3) -> Vector2:
	_touch.transform.origin = at + Vector3.UP * CHEST
	var info := _space.get_rest_info(_touch)
	if info.is_empty():
		return Vector2.ZERO
	var deep: float = 1.0 - _touch.transform.origin.distance_to(info.point) / ELBOW
	return Vector2(info.normal.x, info.normal.z).normalized() * maxf(deep, 0.01)

## Im Freien oder unter einem Vordach? Die Häuser sind innen hohl, und ihre Wände hält nur auf, wer von außen kommt.
static func is_outside(at: Vector3) -> bool:
	var head := at + Vector3.UP * 2.0
	var sky := Vector3.UP * 150.0
	if _space.intersect_ray(PhysicsRayQueryParameters3D.create(head + sky, head, 1)).is_empty():
		return true
	if _is_behind(head, sky):
		return false
	var walls := 0  # unter einem Vordach kann noch ein Haus stehen
	for i in 4:
		walls += int(_is_behind(at + Vector3.UP * 1.5, Vector3.FORWARD.rotated(Vector3.UP, 0.3 + i * PI / 2.0) * 60.0))
	return walls < 3

## Steht man hinter einer Wand oder unter einem Dach, das nach außen zeigt? Strahlen treffen Flächen nur von vorn. Darum
## geht es erst bis zur nächsten Fläche, die herschaut, und dann denselben Weg zurück.
static func _is_behind(from: Vector3, way: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, from + way, 1)
	var front := _space.intersect_ray(ray)
	ray.from = front.position - way.normalized() * 0.01 if front else from + way
	ray.to = from
	return not _space.intersect_ray(ray).is_empty()

## Der nächste Brunnen: [Mitte, Halbmesser], leer, wenn keiner in der Nähe ist
static func fountain(at: Vector2, reach: float) -> Array:
	for f: Array in FOUNTAINS:
		if at.distance_squared_to(f[0]) < (f[1] + reach) * (f[1] + reach):
			return f
	return []

static func _pixel(map: PackedByteArray, p: Vector2, channels: int, channel: int) -> int:
	var q := Vector2i(p - City.AREA.position)
	if q.x < 0 or q.y < 0 or q.x >= int(City.AREA.size.x) or q.y >= int(City.AREA.size.y):
		return 0
	return map[(q.y * int(City.AREA.size.x) + q.x) * channels + channel]

static func on_road(p: Vector2) -> bool:
	return _pixel(_map, p, 4, 0) > 127

## Wasserbecken und Bäche, außer auf einem Steg
static func is_wet(p: Vector2) -> bool:
	var d := Quays.depth(p)
	return (d > 0.0 if d > -3.97 else _pixel(_wet, p, 2, 1) > 127) and Terrain.walk(p.x, p.y).y < Terrain.height(p.x, p.y) + 0.1

## Abstand zur nächsten Gleismitte in Metern, höchstens 4
static func track(p: Vector2) -> float:
	return _pixel(_map, p, 4, 3) / 63.75
