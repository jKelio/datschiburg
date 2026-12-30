extends SceneTree
## Baut Gelände, Bodenkarte, Gleise, Bäume, Ortsnamen und Minikarte aus amtlichen Daten und OpenStreetMap:
## godot --headless --path . --script werkzeuge/gebiet_bauen.gd
## Die Quellen in daten/ liegen nicht im Repo, der Download steht in der README. Danach --import laufen lassen.
## Gleise, Bahnsteige und die Brücke über die Bahn kommen aus gleise.json, das schreibt vorher gleise.py.
## Gerechnet wird in Spielkoordinaten (x = Osten, z = Süden), geschrieben wird in stadt.json Ost und Nord.

const OUT := "res://assets/stadt/"
const PX := 2.5      # Bildpunkte der Bodenkarte je Meter
const TILE := 250    # Bildpunkte je Arbeitsstück, das sind 100 m
const TILES := 16    # Arbeitsstücke je Zeile
const REACH := 4.3   # so weit rechnen wir Abstände über den Rand hinaus, in Metern
const SPAN := 1601   # Rasterpunkte des Geländes je Zeile
const DGM := Rect2(638000, 5357000, 4000, 4000)  # Osten, Norden der 16 Höhenkacheln
enum {ROAD, PLAZA, GREEN, TRACK, BALLAST, WATER, COBBLE, ASPHALT, STEPS, PATH, ISLAND, COVER, RAIL, LAYERS}

const HOUSE_TILES := ["640_5358", "638_5358"]  # Gebäudekacheln im Spielgebiet
const LINES := ["1", "2", "3", "4", "6"]
# Breite ohne Angabe: [Einbahn, beide Richtungen, höchstens]. Dazwischen entscheidet der Platz zwischen den Häusern.
const ROADS := {
	primary = [7.0, 9.0, 13.0], secondary = [6.5, 8.0, 13.0], tertiary = [5.0, 7.0, 11.0], residential = [4.5, 5.5, 9.5], unclassified = [4.5, 5.5, 9.0],
	living_street = [3.5, 4.5, 6.5], busway = [4.0, 7.0, 7.0], secondary_link = [5.0, 6.0, 7.0], tertiary_link = [5.0, 6.0, 7.0], service = [3.2, 3.6, 5.5],
}
const PATHS := ["footway", "path", "cycleway", "track", "bridleway"]
const Streets := preload("res://werkzeuge/strassennetz.gd")
const COBBLES := Streets.COBBLES
const GREENS := {
	landuse = ["grass", "village_green", "flowerbed", "forest", "meadow", "cemetery", "recreation_ground", "allotments", "grass;gravel"],
	leisure = ["park", "garden", "playground", "pitch", "dog_park"], natural = ["wood", "scrub", "shrubbery", "grassland", "heath"],
}
const FOUNTAINS := [[Vector2(-5.4, -9.9), 7.2], [Vector2(36.8, 190.4), 5.2], [Vector2(114.1, 433.5), 6.8]]  # Modelle mit eigenem Becken
# Grundflächen der von Hand gebauten Wahrzeichen (Ost, Nord), dort bleiben die amtlichen Häuser weg
const LANDMARKS := [
	[[68,-46],[68,0],[33,0],[33,-46]],
	[[51,12],[51,37],[19.5,37],[19.5,12]],
	[[-60,400],[-60,440],[-150,440],[-150,400]],
	[[195,-840],[195,-805],[125,-805],[125,-840]],
	[[166,-796],[166,-774],[148,-774],[148,-796]],
	[[-895.4,-335.9],[-840.3,-428.8],[-823.1,-418.6],[-878.2,-325.7]],  # Hauptbahnhof, danach schmale Streifen durch die Mitten der Bahnsteigdächer, damit die Kioske darunter stehen bleiben
	[[-897.0,-349.7],[-887.3,-366.0],[-884.7,-364.5],[-894.4,-348.1]], [[-958.5,-279.9],[-899.4,-379.6],[-898.5,-379.1],[-957.6,-279.4]],
	[[-969.9,-290.7],[-928.6,-360.3],[-927.8,-359.8],[-969.0,-290.2]], [[-983.1,-298.5],[-925.8,-395.3],[-924.9,-394.8],[-982.3,-298.0]], [[-994.9,-309.1],[-961.6,-365.2],[-960.8,-364.7],[-994.0,-308.6]],
	[[-30.7,-251.6],[-24.2,-249.6],[-24.8,-247.6],[-16.9,-245.1],[-17.9,-242.0],[8.8,-233.4],[10.3,-237.8],[17.0,-235.7],[15.4,-230.5],[25.3,-227.4],[24.0,-223.4],[33.0,-220.5],[28.1,-205.1],[22.4,-205.5],[10.1,-209.9],[6.4,-198.5],[-40.1,-213.5],[-37.3,-222.2],[-38.0,-228.9]],
	[[-58,-308.3],[-58,-291.9],[-100.1,-288.7],[-100,-287.9],[-115.6,-286],[-118.2,-312.8],[-120.4,-334.3],[-104.4,-336.3],[-102.2,-311.5],[-92.5,-312.5],[-92.5,-305.6]],
	[[98,-444],[94.1,-425.2],[-4,-442.8],[-11.4,-438.6],[-9.6,-452.8],[-8.8,-456.7],[29.5,-449.8],[29,-446.6],[42.8,-444.1],[42.8,-440.4],[43.8,-440.4],[43.8,-444],[47.5,-443.3],[48.9,-450.5],[59.3,-449.4],[57.6,-440],[70.4,-437.8],[71.9,-446],[75,-445.4],[73.6,-437.2],[77,-436.6],[79.2,-447]],  # Schaezlerpalais, mit Schlitz bis zur Mitte des amtlichen Hauses, damit seine Wand Drähte trägt und kein Mast vor dem Portal steht
	[[345.0,-1007.8],[365.6,-1006.0],[363.5,-998.9],[375.9,-998.6],[380.1,-1000.8],[385.0,-1003.8],[393.4,-1003.1],[393.9,-1001.2],[398.5,-990.9],[399.6,-991.3],[402.2,-986.3],[405.1,-981.0],[408.8,-983.1],[404.1,-991.6],[411.5,-996.0],[405.9,-1006.3],[408.9,-1007.8],[405.0,-1015.4],[400.8,-1015.6],[406.0,-1028.6],[398.5,-1031.4],[389.5,-1010.8],[389.4,-1006.0],[374.1,-1007.0],[365.7,-1007.2],[345.0,-1013.0]],  # Rotes Tor mit beiden Wassertürmen, danach der Kastenturm
	[[420.4,-949.3],[424.0,-950.6],[427.0,-954.5],[424.7,-958.2],[421.0,-958.1],[417.7,-956.5]],
]
const PARKING := ["residential", "living_street", "unclassified", "tertiary", "secondary"]
const CARS := 130    # so viele Autos parken höchstens am Straßenrand
const CLIMB := 0.85  # so hoch kommt man mit einem Schritt oder Sprung
const BED := 0.5     # so weit liegt das Wasser von Bächen und Kanälen mindestens unter dem Ufer
const DEPTH := 0.3   # so tief liegt das Gelände darunter, das echte Bett gräbt erst quays.gd
const SUNK := 0.13   # so weit liegt das Gelände unter dem Schotterbett der Bahn, das rails.gd darüberlegt

class Shape:
	var layer := 0
	var line := PackedVector2Array()
	var rings: Array[PackedVector2Array] = []  # leer bei Linien
	var half := 0.0  # halbe Breite der Linie oder Zugabe rund um die Fläche
	var cut_a := false  # gerade abgeschnitten statt rund
	var cut_b := false

var _streets := Streets.new()
var _space := preload("res://werkzeuge/strassenraum.gd").new()
var _ways: Array[Dictionary] = []
var _areas: Array[Dictionary] = []
var _nodes: Array[Dictionary] = []
var _tunnels := {}
var _houses: Array = []
var _mask := PackedByteArray()  # 1 = Haus, in der Auflösung der Bodenkarte
var _bins: Array[Array] = []    # Formen je Arbeitsstück
var _sdf: Array[PackedByteArray] = []
var _belag: Array[PackedByteArray] = []
var _mini: Array[PackedByteArray] = []
var _ground := PackedByteArray()  # fertige Bodenkarte, vier Werte je Bildpunkt
var _surface := PackedByteArray()  # fertiger Belag
var _raw := PackedFloat32Array()
var _rows: Array[PackedFloat32Array] = []
var _h := PackedFloat32Array()
var _landmarks: Array[PackedVector2Array] = []
var _basins: Array[PackedVector2Array] = []  # Brunnenbecken
var _level := {}  # Rasterpunkt -> Wasserstand der Bäche und Kanäle
var _side := 0  # Bildpunkte je Zeile
var _tracks: Array[PackedVector3Array] = []  # Gleise der Bahn, y ist die Höhe der Schwellen
var _rail_spots := {}  # Feld von 3 m -> Punkte auf den Gleisen
var _stations: Array[Dictionary] = []  # Bahnsteige: ring, from, to, heights
var _wall := []  # Stützmauer neben Gleis 12: Ost, Nord, Höhe oben, Höhe unten
var _clock := 0

func _initialize() -> void:
	_side = TILE * TILES
	_clock = Time.get_ticks_msec()
	if "--nur-ufer" in OS.get_cmdline_user_args():
		var near: Image = load(OUT + "gelaende.res")
		_read_osm()
		Quays.bake(near.get_data().to_float32_array(), near.get_width(), (load(OUT + "boden_belag.png") as Texture2D).get_image(), load(OUT + "wasser.res"), _flows())
		_step("Ufer gebaut")
		quit()
		return
	for ring in LANDMARKS:
		_landmarks.append(_mirror(ring))
	_read_osm()
	_read_houses()
	_read_rails()
	if "--nur-strassen" in OS.get_cmdline_user_args():
		_streets.build(_ways, _nodes, _is_house)
		_space.build(_streets, _ways, _areas, _nodes, _houses, _landmarks)
		_step("Fertig")
		quit()
		return
	_step("Quellen gelesen: %d Wege, %d Flächen, %d Punkte, %d Häuser" % [_ways.size(), _areas.size(), _nodes.size(), _houses.size()])
	_shapes()
	_draw()
	_step("Bodenkarte gezeichnet")
	_terrain()
	_step("Gelände gerechnet")
	_write_json()
	_streets.build(_ways, _nodes, _is_house)
	_space.build(_streets, _ways, _areas, _nodes, _houses, _landmarks)
	_step("Fertig")
	quit()

func _step(text: String) -> void:
	print("%5.1f s  %s" % [(Time.get_ticks_msec() - _clock) / 1000.0, text])

static func _mirror(ring: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in ring:
		out.append(Vector2(p[0], -p[1]))
	return out

# ---------------------------------------------------------------- Quellen

static func _at(p: Dictionary) -> Vector2:
	return Vector2((p.lon - 10.898) * 74092.0, (48.36895 - p.lat) * 111197.5)

func _read_osm() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://daten/osm/augsburg.json"))
	for e: Dictionary in data.elements:
		var tags: Dictionary = e.get("tags", {})
		if tags.get("highway") == "construction" and tags.has("construction"):
			tags.highway = tags.construction  # nur vorübergehend gesperrt
		if e.type == "node":
			_nodes.append({tags = tags, at = _at(e)})
		elif e.type == "way":
			var line := PackedVector2Array()
			for p in e.geometry:
				line.append(_at(p))
			if tags.get("tunnel", "no") != "no":
				_tunnels[int(e.id)] = true
			if _is_area(tags, line):
				line.remove_at(line.size() - 1)
				_areas.append({tags = tags, rings = [line] as Array[PackedVector2Array]})
			else:
				_ways.append({tags = tags, line = line})
		else:
			_areas.append({tags = tags, rings = _rings(e.members)})

static func _is_area(tags: Dictionary, line: PackedVector2Array) -> bool:
	if line.size() < 4 or line[0].distance_to(line[-1]) > 0.01:
		return false
	if tags.get("area") == "yes" or tags.has("area:highway") or tags.has("landuse") or tags.has("place"):
		return true
	for key in ["leisure", "natural", "amenity", "building"]:
		if tags.has(key) and tags[key] not in ["track", "tree_row"]:
			return true
	return tags.get("railway") == "platform" or tags.get("public_transport") == "platform" or tags.get("highway") == "platform" or tags.get("man_made") == "bridge"

## Offene Stücke eines Umrisses zu geschlossenen Ringen verbinden
static func _rings(members: Array) -> Array[PackedVector2Array]:
	var open: Array[PackedVector2Array] = []
	for m: Dictionary in members:
		if m.type == "way" and m.has("geometry"):
			var line := PackedVector2Array()
			for p in m.geometry:
				if p != null:
					line.append(_at(p))
			open.append(line)
	var out: Array[PackedVector2Array] = []
	while not open.is_empty():
		var ring: PackedVector2Array = open.pop_back()
		var grown := true
		while grown and ring[0].distance_to(ring[-1]) > 0.01:
			grown = false
			for i in open.size():
				var next := open[i]
				if ring[-1].distance_to(next[-1]) < 0.01:
					next.reverse()
				if ring[-1].distance_to(next[0]) < 0.01:
					ring.append_array(next.slice(1))
					open.remove_at(i)
					grown = true
					break
		if ring.size() > 3:
			ring.remove_at(ring.size() - 1)
			out.append(ring)
	return out

func _read_rails() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT + "gleise.json"))
	for piece: Array in data.gleise:
		_tracks.append(Rails.curve(data.knoten[piece[0]], data.knoten[piece[1]]))
	for p: Dictionary in data.bahnsteige:
		_stations.append({ring = _mirror(p.umriss), from = Vector2(p.achse[0], -p.achse[1]), to = Vector2(p.achse[2], -p.achse[3]), heights = p.hoehen})
	_wall = data.mauer

func _read_houses() -> void:
	var readers: Array[Lod2Import] = []
	for id in HOUSE_TILES:
		readers.append(Lod2Import.new())
	var job := WorkerThreadPool.add_group_task(func(i: int): readers[i]._parse("%s/%s.gml" % [Lod2Import.FOLDER, HOUSE_TILES[i]]), HOUSE_TILES.size())
	WorkerThreadPool.wait_for_group_task_completion(job)
	_mask.resize(_side * _side)
	for reader in readers:
		for house in reader._houses:
			_houses.append(house)
			if house.is_building or house.use not in [Lod2Import.CANOPY, Lod2Import.BRIDGE]:
				for plan in house.plans:
					_fill_mask(plan)

func _fill_mask(plan: PackedVector2Array) -> void:
	var ring := PackedVector2Array()
	var low := INF
	var high := -INF
	for p in plan:
		var q := (p - City.AREA.position) * PX - Vector2(0.5, 0.5)
		ring.append(q)
		low = minf(low, q.y)
		high = maxf(high, q.y)
	for y in range(maxi(0, ceili(low)), mini(_side - 1, floori(high)) + 1):
		var cross := _crossings([ring], y)
		for k in range(0, cross.size() - 1, 2):
			for x in range(maxi(0, ceili(cross[k])), mini(_side - 1, floori(cross[k + 1])) + 1):
				_mask[y * _side + x] = 1

static func _crossings(rings: Array, y: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for ring: PackedVector2Array in rings:
		var a := ring[-1]
		for b in ring:
			if (a.y <= y) != (b.y <= y):
				out.append(a.x + (y - a.y) * (b.x - a.x) / (b.y - a.y))
			a = b
	out.sort()
	return out

func _is_house(p: Vector2) -> bool:
	var q := Vector2i((p - City.AREA.position) * PX)
	return q.x >= 0 and q.y >= 0 and q.x < _side and q.y < _side and _mask[q.y * _side + q.x] == 1

# ---------------------------------------------------------------- Straßen, Plätze, Grün und Gleise

func _add(layer: int, line: PackedVector2Array, half: float, rings: Array[PackedVector2Array] = [], cut_a := false, cut_b := false) -> void:
	var shape := Shape.new()
	shape.layer = layer
	shape.line = line
	shape.rings = rings
	shape.half = half
	shape.cut_a = cut_a
	shape.cut_b = cut_b
	var box := Rect2()
	for ring in ([line] if rings.is_empty() else rings):
		for p: Vector2 in ring:
			box = Rect2(p, Vector2.ZERO) if box == Rect2() else box.expand(p)
	box = box.grow(half + REACH)
	var size := City.AREA.size.x / TILES
	var from := Vector2i(((box.position - City.AREA.position) / size).floor()).clamp(Vector2i.ZERO, Vector2i(TILES, TILES))
	var to := Vector2i(((box.end - City.AREA.position) / size).floor()).clamp(Vector2i(-1, -1), Vector2i(TILES - 1, TILES - 1))
	for z in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			_bins[z * TILES + x].append(shape)

static func _hidden(tags: Dictionary) -> bool:
	return tags.get("tunnel", "no") != "no" or tags.get("covered", "no") != "no" or tags.get("indoor", "no") == "yes" or int(tags.get("layer", "0")) < 0

## Bäche liegen fast immer auf Ebene -1, verdeckt sind sie nur im Rohr oder unter Häusern
static func _piped(tags: Dictionary) -> bool:
	return tags.get("tunnel", "no") != "no" or tags.get("covered", "no") != "no"

static func _is_bridge(tags: Dictionary) -> bool:
	return tags.get("bridge", "no") != "no"

## Schmale Brücken für Fußgänger werden als Steg gebaut, alle anderen sind Teil des Bodens
static func _is_deck(way: Dictionary) -> bool:
	return _is_bridge(way.tags) and (way.tags.get("highway") in PATHS or way.tags.get("highway") == "steps") and way.line[0].distance_to(way.line[-1]) < 40.0

static func _key(p: Vector2) -> Vector2i:
	return Vector2i((p * 10.0).round())

func _shapes() -> void:
	for i in TILES * TILES:
		_bins.append([])
	var joints := {}  # Beläge an den Enden der Straßen
	for way in _ways:
		if ROADS.has(way.tags.get("highway")) and not _hidden(way.tags):
			for end: Vector2 in [way.line[0], way.line[-1]]:
				joints.get_or_add(_key(end), []).append(_cobbled(way.tags))
	for way in _ways:
		var tags: Dictionary = way.tags
		var line: PackedVector2Array = way.line
		var kind: String = tags.get("highway", "")
		# Rohre und befahrene Brücken decken das Wasser zu
		if tags.has("waterway") and _piped(tags):
			_add(COVER, line, 2.5, [], true, true)
		elif _is_bridge(tags) and not _is_deck(way) and (tags.get("railway") == "tram" or kind in PATHS or kind == "pedestrian"):
			_add(COVER, line, 2.2, [], true, true)
		if tags.get("railway") == "tram" and not _hidden(tags):
			_add(TRACK, line, 0.0)
		elif tags.get("waterway") in ["stream", "canal", "river", "ditch"] and not _piped(tags):
			_add(WATER, line, float(tags.get("width", "3.0")) / 2.0)
		if kind == "" or _hidden(tags):
			continue
		if ROADS.has(kind):
			var half := _road_width(way) / 2.0
			way.half = half
			_add(ROAD, line, half)
			if _is_bridge(tags):
				_add(COVER, line, half + 0.6, [], true, true)
			if _cobbled(tags):
				_add(COBBLE, line, half)
			else:  # wechselt nur der Belag, verläuft die Naht quer zur Straße
				var cuts := []
				for end: Vector2 in [line[0], line[-1]]:
					var there: Array = joints[_key(end)]
					cuts.append(there.size() == 2 and there[0] != there[1])
				_add(ASPHALT, line, half, [], cuts[0], cuts[1])
		elif kind == "pedestrian":
			var free := _corridor(line)
			_add(PLAZA, line, clampf(free / 2.0 + 0.8, 2.0, 8.0) if free < 18.0 else 3.0)
		elif kind == "steps":
			_add(STEPS, line, _meters(tags.get("width", ""), 2.6) / 2.0, [], true, true)
			_add(PATH, line, 1.3)
		elif kind in PATHS:
			_add(PATH, line, _meters(tags.get("width", ""), 2.4) / 2.0)
		elif kind == "platform":
			_add(PLAZA, line, 1.4)
			_add(ISLAND, line, 1.4)
	for track in _tracks:
		var line := PackedVector2Array()
		for p in track:
			line.append(Vector2(p.x, p.z))
		_add(RAIL, line, 0.0)
		_add(BALLAST, line, 2.1)
	for station in _stations:
		var rings: Array[PackedVector2Array] = [station.ring]
		_add(PLAZA, [], 0.0, rings)
	for area in _areas:
		var tags: Dictionary = area.tags
		var rings: Array[PackedVector2Array] = area.rings
		var wet: bool = tags.get("natural") == "water" or tags.get("amenity") == "fountain"
		if rings.is_empty() or (_piped(tags) or _is_buried(area) if wet else _hidden(tags)):
			continue
		if tags.get("man_made") == "bridge":
			if _size(rings[0]) > 80.0:  # kleinere sind Stege
				_add(COVER, [], 0.2, rings)
			continue
		var surface: String = tags.get("surface", "")
		var paved: String = tags.get("area:highway", tags.get("highway", ""))
		if tags.get("highway") == "platform" or tags.get("railway") == "platform" or tags.get("public_transport") == "platform":
			if _stations.any(func(station): return not Geometry2D.intersect_polygons(station.ring, rings[0]).is_empty()):
				continue  # liegt genauer in gleise.json
			_add(PLAZA, [], 0.2, rings)
			_add(ISLAND, [], 0.0, rings)
		elif paved == "traffic_island":
			_add(ISLAND, [], 0.0, rings)
			if surface == "grass":
				_add(GREEN, [], -0.3, rings)
		elif ROADS.has(paved):
			_add(ROAD, [], 0.3, rings)
			_add(COBBLE if surface in COBBLES else ASPHALT, [], 0.3, rings)
		elif paved in ["pedestrian", "footway"] or tags.get("place") == "square" or tags.get("amenity") == "marketplace":
			_add(PLAZA, [], 0.3, rings)
		elif tags.get("amenity") == "parking" and tags.get("parking", "surface") in ["surface", "street_side", "lane"]:
			_add(ROAD, [], 0.2, rings)
			_add(COBBLE if surface in COBBLES else ASPHALT, [], 0.2, rings)
		elif wet:
			if not FOUNTAINS.any(func(f): return Geometry2D.is_point_in_polygon(Vector2(f[0].x, f[0].y), rings[0])):
				_add(WATER, [], 0.0, rings)
				if tags.get("amenity") == "fountain":
					_basins.append_array(Geometry2D.offset_polygon(rings[0], 2.0))
		elif tags.get("landuse") == "railway":
			_add(BALLAST, [], 0.0, rings)
		for key in GREENS:
			if tags.get(key) in GREENS[key]:
				_add(GREEN, [], 0.0, rings)

## Wasserfläche unter der Straße: Sie liegt tiefer, und ein Rohr führt hindurch
func _is_buried(area: Dictionary) -> bool:
	return int(area.tags.get("layer", "0")) < 0 and _ways.any(func(way):
		return way.tags.has("waterway") and _piped(way.tags) and Geometry2D.is_point_in_polygon((way.line[0] + way.line[1]) / 2.0, area.rings[0]))

static func _size(ring: PackedVector2Array) -> float:
	var sum := 0.0
	for i in ring.size():
		sum += ring[i].cross(ring[(i + 1) % ring.size()])
	return absf(sum) / 2.0

static func _cobbled(tags: Dictionary) -> bool:
	return tags.get("surface", "sett" if tags.highway == "living_street" else "asphalt") in COBBLES

static func _meters(text: String, otherwise: float) -> float:
	var value := text.replace(",", ".").to_float()
	return value if value > 0.5 else otherwise

func _road_width(way: Dictionary) -> float:
	var tags: Dictionary = way.tags
	var usual: Array = ROADS[tags.highway]
	if tags.has("width"):
		return _meters(tags.width, usual[1])
	if tags.highway == "service":
		return 5.0 if tags.get("service") == "parking_aisle" else (2.8 if tags.get("service") == "driveway" else usual[1])
	var width: float = usual[0] if tags.get("oneway") == "yes" else usual[1]
	var lanes := int(tags.get("lanes", "0"))
	if lanes > 1:
		width = maxf(width, lanes * 3.0 + 0.5)
	for side in ["left", "right"]:
		width += Streets.parking_width(tags, side) + (Streets.BIKE if Streets.bike_lane(tags, side) else 0.0)
	var free := _corridor(way.line)
	if free > 26.0:
		return width
	var most := maxf(width, usual[2])
	return clampf(free - (1.4 if free < 7.5 else 4.4), 2.6, most if lanes < 2 else maxf(width, minf(most, width + 2.0)))

## Übliche Breite zwischen den Häusern links und rechts, 28 = frei
func _corridor(line: PackedVector2Array) -> float:
	var widths := PackedFloat32Array()
	for i in line.size() - 1:
		var step := line[i + 1] - line[i]
		var count := maxi(1, int(step.length() / 4.0))
		var side := step.orthogonal().normalized()
		for k in count:
			var p := line[i] + step * (k + 0.5) / count
			widths.append(_free(p, side) + _free(p, -side))
	widths.sort()
	return widths[int(widths.size() * 0.3)] if not widths.is_empty() else 28.0

func _free(p: Vector2, side: Vector2) -> float:
	for k in 35:
		if _is_house(p + side * k * 0.4):
			return k * 0.4
	return 14.0

# ---------------------------------------------------------------- Abstandskarte

func _draw() -> void:
	_sdf.resize(TILES * TILES)
	_belag.resize(TILES * TILES)
	_mini.resize(TILES * TILES)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_draw_tile, TILES * TILES))
	var half := TILE / 2
	var ground := Image.create_empty(_side, _side, false, Image.FORMAT_RGBA8)
	var surface := Image.create_empty(_side / 2, _side / 2, false, Image.FORMAT_RGBA8)
	var mini := Image.create_empty(_side / 2, _side / 2, false, Image.FORMAT_RGB8)
	for i in TILES * TILES:
		var at := Vector2i(i % TILES, i / TILES)
		ground.blit_rect(Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGBA8, _sdf[i]), Rect2i(0, 0, TILE, TILE), at * TILE)
		surface.blit_rect(Image.create_from_data(half, half, false, Image.FORMAT_RGBA8, _belag[i]), Rect2i(0, 0, half, half), at * half)
		mini.blit_rect(Image.create_from_data(half, half, false, Image.FORMAT_RGB8, _mini[i]), Rect2i(0, 0, half, half), at * half)
	_ground = ground.get_data()
	_surface = surface.get_data()
	var saves := [[ground, "boden_sdf.png"], [surface, "boden_belag.png"], [mini, "minikarte.png"]]
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(i: int): saves[i][0].save_png(OUT + saves[i][1]), saves.size()))

func _draw_tile(index: int) -> void:
	var corner := City.AREA.position + Vector2(index % TILES, index / TILES) * (TILE / PX)
	var layers: Array[PackedFloat32Array] = []
	for i in LAYERS:
		var empty := PackedFloat32Array()
		empty.resize(TILE * TILE)
		empty.fill(-99.0)
		layers.append(empty)
	for shape: Shape in _bins[index]:
		if shape.rings.is_empty():
			_draw_line(layers[shape.layer], shape, corner)
		else:
			_draw_area(layers[shape.layer], shape, corner)
	var road := layers[ROAD]
	var plaza := layers[PLAZA]
	var green := layers[GREEN]
	var track := layers[TRACK]
	var path := layers[PATH]
	var island := layers[ISLAND]
	var cobble := layers[COBBLE]
	var asphalt := layers[ASPHALT]
	var out := PackedByteArray()
	out.resize(TILE * TILE * 4)
	var scale := 255.0 / 8.0 / PX  # +-4 m auf 0 bis 255
	for i in TILE * TILE:
		road[i] = minf(road[i], -island[i])
		green[i] = minf(green[i], -path[i])
		out[i * 4] = clampi(roundi(127.5 + road[i] * scale), 0, 255)
		out[i * 4 + 1] = clampi(roundi(127.5 + plaza[i] * scale), 0, 255)
		out[i * 4 + 2] = clampi(roundi(127.5 + green[i] * scale), 0, 255)
		out[i * 4 + 3] = clampi(roundi(-track[i] * 2.0 * scale), 0, 255)
	_sdf[index] = out
	var half := TILE / 2
	var belag := PackedByteArray()
	belag.resize(half * half * 4)
	var mini := PackedByteArray()
	mini.resize(half * half * 3)
	var first := index / TILES * TILE * _side + index % TILES * TILE
	for y in half:
		for x in half:
			var i := y * 2 * TILE + x * 2
			var o := (y * half + x) * 4
			belag[o] = clampi(roundi(127.5 + layers[BALLAST][i] * scale), 0, 255)
			var water := minf(layers[WATER][i], -layers[COVER][i])
			belag[o + 1] = clampi(roundi(127.5 + water * scale), 0, 255)
			belag[o + 2] = clampi(roundi(127.5 + minf(cobble[i], -asphalt[i]) * scale), 0, 255)
			belag[o + 3] = clampi(roundi(127.5 + layers[STEPS][i] * scale), 0, 255)
			var c := Color("d5cec3")
			c = c.lerp(Color("eee8df"), clampf(plaza[i] / 2.0 + 0.5, 0.0, 1.0))
			c = c.lerp(Color("94ce9f"), clampf(green[i] / 2.0 + 0.5, 0.0, 1.0))
			c = c.lerp(Color("c3bdb8"), clampf(layers[BALLAST][i] / 2.0 + 0.5, 0.0, 1.0))
			c = c.lerp(Color("8cb7d4"), clampf(water / 2.0 + 0.5, 0.0, 1.0))
			c = c.lerp(Color.WHITE, clampf(road[i] / 2.0 + 0.5, 0.0, 1.0))
			c = c.lerp(Color("4d4d4d"), clampf(maxf(track[i], layers[RAIL][i]) / 2.0 + 1.0, 0.0, 1.0))
			var m := first + y * 2 * _side + x * 2
			var covered := (_mask[m] + _mask[m + 1] + _mask[m + _side] + _mask[m + _side + 1]) * 0.25
			if covered > 0.0:
				var here := corner + Vector2(x + 0.5, y + 0.5) * 2.0 / PX
				var special := _landmarks.any(func(ring): return Geometry2D.is_point_in_polygon(here, ring))
				c = c.lerp(Color("cc7846") if special else Color("8c95a8"), covered)
			o = (y * half + x) * 3
			mini[o] = roundi(c.r * 255.0)
			mini[o + 1] = roundi(c.g * 255.0)
			mini[o + 2] = roundi(c.b * 255.0)
	_belag[index] = belag
	_mini[index] = mini

## Abstand zum Rand einer Linie mit Breite, innen positiv. Gerechnet in Bildpunkten, deren Mitten auf ganzen Zahlen liegen.
static func _draw_line(buf: PackedFloat32Array, shape: Shape, corner: Vector2) -> void:
	var h := shape.half * PX
	var reach := h + REACH * PX
	var last := shape.line.size() - 2
	for i in last + 1:
		var a := (shape.line[i] - corner) * PX - Vector2(0.5, 0.5)
		var b := (shape.line[i + 1] - corner) * PX - Vector2(0.5, 0.5)
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var dx := (b.x - a.x) / length
		var dy := (b.y - a.y) / length
		var from := 0.0 if shape.cut_a and i == 0 else -INF
		var to := length if shape.cut_b and i == last else INF
		var parts := ceili(length / 32.0)  # kurze Stücke, sonst ist das Rechteck um eine schräge Straße riesig
		for k in parts:
			var s0 := length * k / parts
			var s1 := length * (k + 1) / parts
			var x0 := maxi(0, floori(a.x + minf(dx * s0, dx * s1) - reach))
			var x1 := mini(TILE - 1, ceili(a.x + maxf(dx * s0, dx * s1) + reach))
			var y0 := maxi(0, floori(a.y + minf(dy * s0, dy * s1) - reach))
			var y1 := mini(TILE - 1, ceili(a.y + maxf(dy * s0, dy * s1) + reach))
			for y in range(y0, y1 + 1):
				var ry := y - a.y
				var n := y * TILE + x0
				for x in range(x0, x1 + 1):
					var rx := x - a.x
					var s := rx * dx + ry * dy
					var t := clampf(s, s0, s1)
					var ex := rx - dx * t
					var ey := ry - dy * t
					var v := h - sqrt(ex * ex + ey * ey)
					if s < from:
						v = minf(v, s)
					elif s > to:
						v = minf(v, to - s)
					if v > buf[n]:
						buf[n] = v
					n += 1

static func _draw_area(buf: PackedFloat32Array, shape: Shape, corner: Vector2) -> void:
	var reach := (REACH + maxf(shape.half, 0.0)) * PX
	var rings: Array[PackedVector2Array] = []
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for ring in shape.rings:
		var moved := PackedVector2Array()
		for p in ring:
			var q := (p - corner) * PX - Vector2(0.5, 0.5)
			moved.append(q)
			low = low.min(q)
			high = high.max(q)
		rings.append(moved)
	var x0 := maxi(0, floori(low.x - reach))
	var x1 := mini(TILE - 1, ceili(high.x + reach))
	var y0 := maxi(0, floori(low.y - reach))
	var y1 := mini(TILE - 1, ceili(high.y + reach))
	if x1 < x0 or y1 < y0:
		return
	var width := x1 - x0 + 1
	var near := PackedFloat32Array()
	near.resize(width * (y1 - y0 + 1))
	near.fill(reach)
	for ring in rings:
		var a := ring[-1]
		for b in ring:
			var length := a.distance_to(b)
			var parts := ceili(length / 32.0)
			for k in parts:
				var p := a.lerp(b, float(k) / parts)
				var q := a.lerp(b, float(k + 1) / parts)
				var dx := q.x - p.x
				var dy := q.y - p.y
				var square := maxf(dx * dx + dy * dy, 0.0001)
				for y in range(maxi(y0, floori(minf(p.y, q.y) - reach)), mini(y1, ceili(maxf(p.y, q.y) + reach)) + 1):
					var ry := y - p.y
					var left := maxi(x0, floori(minf(p.x, q.x) - reach))
					var n := (y - y0) * width + left - x0
					for x in range(left, mini(x1, ceili(maxf(p.x, q.x) + reach)) + 1):
						var rx := x - p.x
						var t := clampf((rx * dx + ry * dy) / square, 0.0, 1.0)
						var ex := rx - dx * t
						var ey := ry - dy * t
						var d := sqrt(ex * ex + ey * ey)
						if d < near[n]:
							near[n] = d
						n += 1
			a = b
	var grow := shape.half * PX
	for y in range(y0, y1 + 1):
		var cross := _crossings(rings, y)
		var next := 0
		var inside := false
		var n := (y - y0) * width
		var o := y * TILE + x0
		for x in range(x0, x1 + 1):
			while next < cross.size() and cross[next] <= x:
				inside = not inside
				next += 1
			var v := (near[n] if inside else -near[n]) + grow
			if v > buf[o]:
				buf[o] = v
			n += 1
			o += 1

## Wert der Bodenkarte in Metern: positiv innerhalb von Straße (0), Platz (1) oder Grün (2). Bei 3: Abstand zum Gleis.
func _map(p: Vector2, channel: int) -> float:
	var q := Vector2i((p - City.AREA.position) * PX).clamp(Vector2i.ZERO, Vector2i(_side - 1, _side - 1))
	var value := _ground[(q.y * _side + q.x) * 4 + channel]
	return value / 63.75 if channel == 3 else (value - 127.5) * 8.0 / 255.0

# ---------------------------------------------------------------- Gelände

func _terrain() -> void:
	_read_dgm()
	_sample_rows(SPAN, _raw_row)
	_sample_rows(SPAN, _smooth_row)
	_sample_rows(SPAN, _street_row)
	_level_sites()
	_canals()
	_bridges()
	for f in FOUNTAINS:
		_flatten(f[0], f[1])
	for ring in _basins:
		_flatten_basin(ring)
	_fill_pits()
	_rail_bed()
	var side := int(Terrain.FAR.size.x / Terrain.FAR_STEP) + 1
	var far := _far_ground(side)
	_seam(far, side)
	var near := Image.create_from_data(SPAN, SPAN, false, Image.FORMAT_RF, _rounded(_h).to_byte_array())
	ResourceSaver.save(near, OUT + "gelaende.res", ResourceSaver.FLAG_COMPRESS)
	Quays.bake(near.get_data().to_float32_array(), SPAN, Image.create_from_data(_side / 2, _side / 2, false, Image.FORMAT_RGBA8, _surface), _water_mesh(), _flows())
	ResourceSaver.save(Image.create_from_data(side, side, false, Image.FORMAT_RF, _rounded(far).to_byte_array()), OUT + "gelaende_fern.res", ResourceSaver.FLAG_COMPRESS)

## Umland mit einem Punkt alle zehn Meter. Im Spielgebiet und auf seinem Rand gelten die genauen Höhen, dort sind auch
## die Baugruben zugeschüttet.
func _far_ground(side: int) -> PackedFloat32Array:
	var far := PackedFloat32Array()
	for j in side:
		for i in side:
			var p := Terrain.FAR.position + Vector2(i, j) * Terrain.FAR_STEP
			if City.AREA.grow(0.5).has_point(p):
				far.append(_h[_index(int(p.x), int(p.y))])
				continue
			var sum := 0.0
			for a in [-3.0, 0.0, 3.0]:
				for b in [-3.0, 0.0, 3.0]:
					sum += _raw_height(p.x + a, p.y + b)
			far.append(sum / 9.0)
	for track in _tracks:  # im Umland liegt das Gelände so grob, dass es sonst über den Gleisen läge
		for p in track:
			var at := ((Vector2(p.x, p.z) - Terrain.FAR.position) / Terrain.FAR_STEP).round()
			for y in range(int(at.y) - 1, int(at.y) + 2):
				for x in range(int(at.x) - 1, int(at.x) + 2):
					if x >= 0 and y >= 0 and x < side and y < side:
						far[y * side + x] = minf(far[y * side + x], p.y - 0.7)
	return far

static func _rounded(list: PackedFloat32Array) -> PackedFloat32Array:
	for i in list.size():
		list[i] = snappedf(list[i], 0.005)  # halbe Zentimeter reichen, die Datei wird dadurch viel kleiner
	return list

func _sample_rows(count: int, row: Callable) -> void:
	_rows.resize(count)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(row, count))
	var out := PackedFloat32Array()
	for r in _rows:
		out.append_array(r)
	_h = out

func _read_dgm() -> void:
	var tiles: Array[PackedFloat32Array] = []
	tiles.resize(16)
	var read := func(i: int) -> void:
		var id := "%d_%d" % [int(DGM.position.x / 1000) + i % 4, int(DGM.position.y / 1000) + 3 - i / 4]
		tiles[i] = _read_tif("res://daten/dgm1/%s.tif" % id)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(read, 16))
	for row in 4000:
		for x in 4:
			var from := row % 1000 * 1000
			_raw.append_array(tiles[row / 1000 * 4 + x].slice(from, from + 1000))

## GeoTIFF mit 1000 × 1000 Kommazahlen, Zeile 0 im Norden, jeder Streifen für sich mit LZW gepackt
static func _read_tif(path: String) -> PackedFloat32Array:
	var file := FileAccess.get_file_as_bytes(path)
	if file.is_empty():
		push_error("%s fehlt, der Download steht in der README" % path)
		return PackedFloat32Array()
	var tag := {}
	var start := file.decode_u32(4)
	for i in file.decode_u16(start):
		var p := start + 2 + i * 12
		var wide := file.decode_u16(p + 2) == 4
		var count := file.decode_u32(p + 4)
		var at := file.decode_u32(p + 8) if count * (4 if wide else 2) > 4 else p + 8
		var values := PackedInt64Array()
		if file.decode_u16(p + 2) in [3, 4]:
			for k in count:
				values.append(file.decode_u32(at + k * 4) if wide else file.decode_u16(at + k * 2))
		tag[file.decode_u16(p)] = values
	var out := PackedByteArray()
	for i in tag[273].size():
		_unpack(file.slice(tag[273][i], tag[273][i] + tag[279][i]), out)
	return out.to_float32_array()

## LZW wie in TIFF: Jeder Eintrag der Tabelle steht schon zusammenhängend in der Ausgabe, wir merken uns nur wo.
static func _unpack(packed: PackedByteArray, out: PackedByteArray) -> void:
	var from := PackedInt32Array()
	var size := PackedInt32Array()
	from.resize(4097)
	size.resize(4097)
	var next := 258
	var bits := 9
	var hold := 0
	var have := 0
	var before := -1
	var length := 0
	for byte in packed:
		hold = (hold << 8 | byte) & 0xffffff
		have += 8
		if have < bits:
			continue
		have -= bits
		var code := hold >> have & (1 << bits) - 1
		if code == 257:
			return
		if code == 256:
			next = 258
			bits = 9
			before = -1
			continue
		var at := out.size()
		if before >= 0 and next < 4097:
			from[next] = before
			size[next] = length + 1
			next += 1
		if code < 256:
			out.append(code)
			length = 1
		elif code == next - 1:  # der Eintrag entsteht gerade erst
			var first := out[before]
			out.append_array(out.slice(before, before + length))
			out.append(first)
			length += 1
		else:
			length = size[code]
			out.append_array(out.slice(from[code], from[code] + length))
		before = at
		bits = 9 if next < 511 else (10 if next < 1023 else (11 if next < 2047 else 12))

## Höhe aus den amtlichen Kacheln, ab Rathausplatz gezählt
func _raw_height(x: float, z: float) -> float:
	var m: Array = Lod2Import.M
	var det: float = m[0] * m[3] - m[1] * m[2]
	var east: float = Lod2Import.E0 + (m[3] * x + m[1] * z) / det
	var north: float = Lod2Import.N0 + (-m[2] * x - m[0] * z) / det
	var c := clampf(east - DGM.position.x - 0.5, 0.0, 3998.99)
	var r := clampf(DGM.end.y - north - 0.5, 0.0, 3998.99)
	var i := int(r) * 4000 + int(c)
	var a := c - int(c)
	return lerpf(lerpf(_raw[i], _raw[i + 1], a), lerpf(_raw[i + 4000], _raw[i + 4001], a), r - int(r)) - Terrain.SEA

func _raw_row(j: int) -> void:
	var row := PackedFloat32Array()
	for i in SPAN:
		row.append(_raw_height(City.AREA.position.x + i, City.AREA.position.y + j))
	_rows[j] = row

## Messrauschen glätten, Mauern und Böschungen behalten: Nachbarn zählen umso weniger, je stärker sie abweichen.
func _smooth_row(j: int) -> void:
	var row := PackedFloat32Array()
	for i in SPAN:
		var here := _h[j * SPAN + i]
		var sum := here
		var weight := 1.0
		for y in range(maxi(j - 3, 0), mini(j + 3, SPAN - 1) + 1):
			for x in range(maxi(i - 3, 0), mini(i + 3, SPAN - 1) + 1):
				var h := _h[y * SPAN + x]
				var off := (h - here) * 4.0
				var far := (x - i) * (x - i) + (y - j) * (y - j)
				var w := 1.0 / ((1.0 + far * 0.35) * (1.0 + off * off * off * off))
				sum += h * w
				weight += w
		row.append(sum / weight)
	_rows[j] = row

## Straßen, Plätze und Gleise sind gebaut, also viel glatter als der Rest
func _street_row(j: int) -> void:
	var row := PackedFloat32Array()
	for i in SPAN:
		var here := _h[j * SPAN + i]
		if not _built(i, j):
			row.append(here)
			continue
		var sum := here
		var weight := 1.0
		for y in range(maxi(j - 5, 0), mini(j + 5, SPAN - 1) + 1):
			for x in range(maxi(i - 5, 0), mini(i + 5, SPAN - 1) + 1):
				if not _built(x, y):
					continue
				var h := _h[y * SPAN + x]
				var off := (h - here) * 3.0
				var far := (x - i) * (x - i) + (y - j) * (y - j)
				var w := exp(-far * 0.07) / (1.0 + off * off * off * off)
				sum += h * w
				weight += w
		row.append(sum / weight)
	_rows[j] = row

func _built(i: int, j: int) -> bool:
	var p := (mini(int(j * PX), _side - 1) * _side + mini(int(i * PX), _side - 1)) * 4
	return _ground[p] > 120 or _ground[p + 1] > 120 or _ground[p + 3] < 100

func _height(p: Vector2) -> float:
	var q := (p - City.AREA.position).clamp(Vector2.ZERO, Vector2(SPAN - 1.01, SPAN - 1.01))
	var i := int(q.y) * SPAN + int(q.x)
	var a := q.x - int(q.x)
	return lerpf(lerpf(_h[i], _h[i + 1], a), lerpf(_h[i + SPAN], _h[i + SPAN + 1], a), q.y - int(q.y))

static func _index(x: int, z: int) -> int:
	return (z - int(City.AREA.position.y)) * SPAN + x - int(City.AREA.position.x)

## Baustellen: Gruben und Erdhaufen lagen nur am Tag der Vermessung da. Der Boden wird vom Rand her neu aufgespannt.
func _level_sites() -> void:
	for area in _areas:
		if area.tags.get("landuse") != "construction" or area.rings.is_empty():
			continue
		var ring: PackedVector2Array = Geometry2D.offset_polygon(area.rings[0], 4.0)[0]
		var rim := PackedVector3Array()
		var box := Rect2(ring[0], Vector2.ZERO)
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			box = box.expand(a)
			var steps := maxi(1, int(a.distance_to(b) / 3.0))
			for k in steps:
				var p := a.lerp(b, float(k) / steps)
				if City.AREA.has_point(p):
					rim.append(Vector3(p.x, _height(p), p.y))
		if rim.size() < 3:
			continue
		var most := 0.0
		for z in range(ceili(maxf(box.position.y, City.AREA.position.y)), floori(minf(box.end.y, City.AREA.end.y)) + 1):
			var cross := _crossings([ring], z)
			for n in range(0, cross.size() - 1, 2):
				for x in range(ceili(maxf(cross[n], City.AREA.position.x)), floori(minf(cross[n + 1], City.AREA.end.x)) + 1):
					var sum := 0.0
					var weight := 0.0
					for p in rim:
						var w := pow((p.x - x) * (p.x - x) + (p.z - z) * (p.z - z) + 0.01, -1.5)
						sum += p.y * w
						weight += w
					most = maxf(most, absf(_h[_index(x, z)] - sum / weight))
					_h[_index(x, z)] = sum / weight
		print("         Baustelle geebnet bei %d/%d: %d × %d m, bis zu %.1f m Unterschied" % [box.get_center().x, box.get_center().y, box.size.x, box.size.y, most])

## Bäche und Kanäle in ihr Bett legen: Das Höhenmodell zeigt die schmalen Lechkanäle meist auf Straßenhöhe.
func _canals() -> void:
	var wet := {}  # Rasterpunkt -> Wasserstand
	for j in range(15, SPAN - 15):
		for i in range(15, SPAN - 15):
			var at := (int(j * PX / 2) * (_side / 2) + int(i * PX / 2)) * 4
			if _surface[at + 1] > 122:
				var p := City.AREA.position + Vector2(i, j)
				if not _basins.any(func(ring): return Geometry2D.is_point_in_polygon(p, ring)):
					wet[j * SPAN + i] = 0.0
	var banks := {}
	for at: int in wet:
		var low := _h[at]
		var bank := PackedFloat32Array()
		for y in range(-4, 5):
			for x in range(-4, 5):
				var h := _h[at + y * SPAN + x]
				if not wet.has(at + y * SPAN + x):
					bank.append(h)
				elif absi(x) < 3 and absi(y) < 3:
					low = minf(low, h)
		bank.sort()
		banks[at] = bank[int(bank.size() * 0.3)] if not bank.is_empty() else low + BED
		wet[at] = clampf(low, banks[at] - 2.0, banks[at] - BED)
	# Wasser liegt glatt: Stand und Ufer entlang des Laufs mitteln, sonst schlägt es Buckel
	for at: int in wet:
		var level := 0.0
		var shore := 0.0
		var count := 0
		for y in range(-14, 15, 2):
			for x in range(-14, 15, 2):
				var next := at + y * SPAN + x
				if wet.has(next):
					level += wet[next]
					shore += banks[next]
					count += 1
		_level[at] = minf(level, shore - BED * count) / count
	for at: int in _level:
		_h[at] = _level[at] - DEPTH
		for y in range(-1, 2):  # niedriges Ufer anheben, sonst schwebt der Wasserspiegel über dem Boden
			for x in range(-1, 2):
				var beside := at + y * SPAN + x
				if not _level.has(beside):
					_h[beside] = maxf(_h[beside], _level[at] + 0.25)

## Wasserläufe in Fließrichtung, so sind sie in OpenStreetMap gezeichnet. Auch die überdeckten: Sie zeigen, wohin es an den Öffnungen geht.
func _flows() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for way in _ways:
		if way.tags.get("waterway") in ["stream", "canal", "river", "ditch"]:
			out.append(way.line)
	return out

## Wasserstände als ebenes Netz über allen Rasterzellen, die an einen Bach grenzen. Daraus und aus der Bodenkarte macht quays.gd die Ufer.
func _water_mesh() -> Mesh:
	var cells := {}
	for at: int in _level:
		for step: int in [0, 1, SPAN, SPAN + 1]:
			cells[at - step] = true
	var found := {}  # Rasterpunkt -> Nummer im Netz
	var points := PackedVector3Array()
	var index := PackedInt32Array()
	for cell: int in cells:
		var numbers := PackedInt32Array()
		var hidden := true  # unter Brücken
		for at: int in [cell, cell + 1, cell + SPAN + 1, cell + SPAN]:
			if not found.has(at):
				var sum := 0.0
				var count := 0
				for y in range(-1, 2):
					for x in range(-1, 2):
						var next := at + y * SPAN + x
						if _level.has(next):
							sum += _level[next]
							count += 1
				found[at] = points.size()
				points.append(Vector3(at % SPAN + City.AREA.position.x, sum / count, at / SPAN + City.AREA.position.y))
			numbers.append(found[at])
			hidden = hidden and _h[at] > points[found[at]].y + 0.05
		if not hidden:
			index.append_array([numbers[0], numbers[1], numbers[2], numbers[0], numbers[2], numbers[3]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ResourceSaver.save(mesh, OUT + "wasser.res", ResourceSaver.FLAG_COMPRESS)
	print("         Wasserspiegel mit %d Dreiecken" % (index.size() / 3))
	return mesh

## Im Höhenmodell fehlen Brücken, dort klafft der Bach. Wir legen den Boden gerade von Ufer zu Ufer.
func _bridges() -> void:
	var fixed: Array[Array] = []
	for way in _ways:
		var tags: Dictionary = way.tags
		if tags.get("bridge", "no") != "yes" or _is_deck(way) or not (tags.has("highway") or tags.get("railway") == "tram"):
			continue
		var line: PackedVector2Array = way.line
		var a := line[0]
		var b := line[-1]
		var length := a.distance_to(b)
		if length < 0.5 or not City.AREA.has_point(a.lerp(b, 0.5)) or Terrain.on_bridge(a.lerp(b, 0.5)):
			continue  # Die Brücke über die Bahn ist ein eigenes Netz, darunter bleibt das Gelände unten
		var dir := (b - a) / length
		var high_a := maxf(_height(a), _height(a - dir * 1.5))
		var high_b := maxf(_height(b), _height(b + dir * 1.5))
		fixed.append([a, b, float(way.get("half", 1.2)) + 0.8, high_a, high_b])
	fixed.append_array(_culverts())
	for f in fixed:
		var a: Vector2 = f[0]
		var b: Vector2 = f[1]
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(f[2] + 1.0)
		var axis := b - a
		for z in range(floori(box.position.y), ceili(box.end.y) + 1):
			for x in range(floori(box.position.x), ceili(box.end.x) + 1):
				var p := Vector2(x, z)
				var t := (p - a).dot(axis) / axis.length_squared()
				var i := _index(x, z)
				if City.AREA.has_point(p) and t > -0.1 and t < 1.1 and absf((p - a).cross(axis) / axis.length()) < f[2]:
					_h[i] = maxf(_h[i], lerpf(f[3], f[4], clampf(t, 0.0, 1.0)))

## Wo eine Straße über einen verrohrten Bach führt, zeigt das Höhenmodell manchmal trotzdem einen Graben
func _culverts() -> Array[Array]:
	const REACH := 7.0  # so weit reicht der Graben neben dem Bach
	var out: Array[Array] = []
	var pipes := _ways.filter(func(way): return way.tags.has("waterway") and _piped(way.tags))
	for way in _ways:
		if not way.has("half") or not way.tags.has("highway") or way.tags.highway in PATHS or _hidden(way.tags) or _is_deck(way):
			continue
		var points := _along(way.line, 1.0)
		var first := -1
		for i in points.size() + 1:
			var over := i < points.size() and pipes.any(func(pipe):
				for k in pipe.line.size() - 1:
					if points[i].distance_to(Geometry2D.get_closest_point_to_segment(points[i], pipe.line[k], pipe.line[k + 1])) < REACH:
						return true
				return false)
			if over and first < 0:
				first = i
			elif not over and first >= 0:
				var a := points[first]
				var b := points[i - 1]
				var length := a.distance_to(b)
				# nur Querungen: Wo die Straße dem Rohr folgt, gäbe die Gerade das Gelände nicht wieder
				if length > 2.0 and length < 4.0 * REACH and City.AREA.has_point(a.lerp(b, 0.5)):
					out.append([a, b, float(way.half) + 0.8, _height(a), _height(b)])
				first = -1
	return out

## Runde ebene Fläche, zum Beispiel unter einem Brunnen
func _flatten(at: Vector2, radius: float) -> void:
	var sum := 0.0
	for i in 32:
		sum += _height(at + Vector2.from_angle(TAU * i / 32.0) * radius) / 32.0
	for z in range(floori(at.y - radius - 5.0), ceili(at.y + radius + 5.0)):
		for x in range(floori(at.x - radius - 5.0), ceili(at.x + radius + 5.0)):
			var i := _index(x, z)
			_h[i] = lerpf(sum, _h[i], smoothstep(radius, radius + 5.0, at.distance_to(Vector2(x, z))))

## Ebene Fläche unter einem Brunnenbecken, sonst stünde das Wasser schief
func _flatten_basin(ring: PackedVector2Array) -> void:
	const RIM := 3.0
	var box := Rect2(ring[0], Vector2.ZERO)
	var level := 0.0
	for p in ring:
		box = box.expand(p)
		level += _height(p) / ring.size()
	box = box.grow(RIM)
	if not City.AREA.encloses(box):
		return
	for z in range(ceili(box.position.y), floori(box.end.y) + 1):
		for x in range(ceili(box.position.x), floori(box.end.x) + 1):
			var p := Vector2(x, z)
			var away := 0.0
			if not Geometry2D.is_point_in_polygon(p, ring):
				away = INF
				for i in ring.size():
					away = minf(away, p.distance_to(Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % ring.size()])))
			var at := _index(x, z)
			_h[at] = lerpf(level, _h[at], smoothstep(0.0, RIM, away))

## Baugruben aus der Zeit der Vermessung zuschütten: Man fällt hinein, kommt aber nicht mehr heraus.
## Bäche und Kanäle bleiben, wie sie sind.
func _fill_pits() -> void:
	var free := PackedByteArray()  # 0 = Rand oder Haus
	for j in SPAN:
		for i in SPAN:
			free.append(int(i > 0 and j > 0 and i < SPAN - 1 and j < SPAN - 1 and not _is_house(City.AREA.position + Vector2(i, j))))
	var found: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
	var job := func(way: int) -> void: found[way] = _spread(free, way == 0)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, 2))
	var done := PackedByteArray()
	done.resize(SPAN * SPAN)
	for start in SPAN * SPAN:
		if done[start] or not found[0][start] or found[1][start]:
			continue
		var pit := PackedInt32Array([start])
		done[start] = 1
		var rim := INF
		var low := INF
		var wet := 0
		var head := 0
		while head < pit.size():
			var at := pit[head]
			head += 1
			low = minf(low, _h[at])
			wet += int(_surface[(mini(int((at / SPAN) * PX / 2), _side / 2 - 1) * (_side / 2) + mini(int((at % SPAN) * PX / 2), _side / 2 - 1)) * 4 + 1] > 100)
			for step: int in [-1, 1, -SPAN, SPAN]:
				var next := at + step
				if found[1][next]:
					rim = minf(rim, _h[next])
				elif found[0][next] and not done[next]:
					done[next] = 1
					pit.append(next)
		if rim - low < CLIMB or wet > pit.size() * 0.2:
			continue
		for at in pit:
			_h[at] = maxf(_h[at], rim)
			for next: int in [at - 1, at + 1, at - SPAN, at + SPAN]:  # der Kartenrand gehört nie zur Grube, liegt aber genauso tief
				if next % SPAN in [0, SPAN - 1] or next / SPAN in [0, SPAN - 1]:
					_h[next] = maxf(_h[next], rim)
		if pit.size() > 60:
			print("         Grube zugeschüttet bei %d/%d: %d m², %.1f m tief" % [start % SPAN + City.AREA.position.x, start / SPAN + City.AREA.position.y, pit.size(), rim - low])

## Alle Stellen, die man vom Rathausplatz aus erreicht (out), oder von denen aus man ihn erreicht. Hinunter geht es immer.
func _spread(free: PackedByteArray, out: bool) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(SPAN * SPAN)
	var queue := PackedInt32Array()
	queue.resize(SPAN * SPAN)
	queue[0] = int(14 - City.AREA.position.y) * SPAN + int(-20 - City.AREA.position.x)
	seen[queue[0]] = 1
	var head := 0
	var tail := 1
	while head < tail:
		var at := queue[head]
		head += 1
		for step: int in [-1, 1, -SPAN, SPAN]:
			var next := at + step
			if seen[next] or not free[next] or (_h[next] - _h[at] if out else _h[at] - _h[next]) > CLIMB:
				continue
			seen[next] = 1
			queue[tail] = next
			tail += 1
	return seen

## Unter den Gleisen folgt das Gelände den Schwellen, unter den Bahnsteigen liegt es knapp unter dem Belag. An den Kanten zum
## Gleis fällt es schon einen Meter weiter innen ab, sonst schaute die Böschung vor der Kante heraus.
func _rail_bed() -> void:
	const REACH_OUT := 4.5
	var sums := {}  # Rasterpunkt -> [Summe der Höhen, Summe der Gewichte, kleinster Abstand]
	for track in _tracks:
		for k in track.size() - 1:
			var a := Vector2(track[k].x, track[k].z)
			var b := Vector2(track[k + 1].x, track[k + 1].z)
			var box := Rect2(a, Vector2.ZERO).expand(b).grow(REACH_OUT).intersection(City.AREA)
			if box.size == Vector2.ZERO:
				continue
			for z in range(ceili(box.position.y), floori(box.end.y) + 1):
				for x in range(ceili(box.position.x), floori(box.end.x) + 1):
					var p := Vector2(x, z)
					var t := clampf((p - a).dot(b - a) / a.distance_squared_to(b), 0.0, 1.0)
					var far := a.lerp(b, t).distance_to(p)
					if far < REACH_OUT:
						var entry: Array = sums.get_or_add(_index(x, z), [0.0, 0.0, 99.0])
						var w := pow(far + 0.2, -6.0)
						entry[0] += lerpf(track[k].y, track[k + 1].y, t) * w
						entry[1] += w
						entry[2] = minf(entry[2], far)
	for at: int in sums:
		var entry: Array = sums[at]
		_h[at] = lerpf(_h[at], entry[0] / entry[1] - SUNK, smoothstep(REACH_OUT, 2.4, entry[2]))
	for station in _stations:
		var box := Rect2(station.ring[0], Vector2.ZERO)
		for p: Vector2 in station.ring:
			box = box.expand(p)
		box = box.intersection(City.AREA)  # Bahnsteige westlich davon landeten sonst am Ostrand der Karte
		if box.size == Vector2.ZERO:
			continue
		for z in range(ceili(box.position.y), floori(box.end.y) + 1):
			for x in range(ceili(box.position.x), floori(box.end.x) + 1):
				var p := Vector2(x, z)
				if Geometry2D.is_point_in_polygon(p, station.ring) and (not sums.has(_index(x, z)) or sums[_index(x, z)][2] > 2.75):
					_h[_index(x, z)] = Rails.platform_height(station, p) - 0.05
	# Westlich von Gleis 12 steht eine Stützmauer. Der Absatz im Gelände rückt hinter sie, sonst schaut er im Metertakt gezackt
	# daneben heraus. Rails._wall deckt ihn mit Schotter zu, darunter bleiben 10 cm Luft, damit nichts flimmert.
	const BEHIND := 1.45
	const COVER := 3.9
	for k in _wall.size() - 1:
		var a := Vector2(_wall[k][0], -_wall[k][1])
		var b := Vector2(_wall[k + 1][0], -_wall[k + 1][1])
		var way := a.direction_to(b)
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(COVER + 1.0).intersection(City.AREA)
		for z in range(ceili(box.position.y), floori(box.end.y) + 1):
			for x in range(ceili(box.position.x), floori(box.end.x) + 1):
				var t := (Vector2(x, z) - a).dot(way) / a.distance_to(b)
				var side := (Vector2(x, z) - a).dot(Vector2(way.y, -way.x))
				if t > -0.15 and t < 1.15 and side > -1.3 and side < COVER:
					var top := lerpf(_wall[k][2], _wall[k + 1][2], clampf(t, 0.0, 1.0)) - 0.1
					var foot := lerpf(_wall[k][3], _wall[k + 1][3], clampf(t, 0.0, 1.0))
					_h[_index(x, z)] = minf(_h[_index(x, z)], foot if side < BEHIND else top)
	# Hinter den Widerlagern schließt das Gelände bündig an die Fahrbahn der Brücke an, auch wo dort Straßen einmünden.
	# Fällt es daneben steil ab, bleibt die Böschung stehen.
	const RAMP := 8.0
	var around := Terrain.bridge_box().grow(RAMP).intersection(City.AREA)
	var raised := {}
	for z in range(ceili(around.position.y), floori(around.end.y) + 1):
		for x in range(ceili(around.position.x), floori(around.end.x) + 1):
			var at := Vector2(x, z)
			var ramp := Terrain.bridge_ramp(at)
			if ramp.x < RAMP:
				var level := _h[_index(x, z)] if ramp.x > 0.0 else ramp.y
				for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:  # am Rand entscheidet der Nachbar draußen
					if ramp.x <= 0.0 and Terrain.bridge_ramp(at + d * 1.5).x > 0.0:
						level = minf(level, _height(at + d * 1.5))
				var weight := (1.0 - smoothstep(0.0, RAMP, ramp.x)) * (1.0 - smoothstep(0.7, 1.3, ramp.y - level))
				raised[_index(x, z)] = lerpf(_h[_index(x, z)], maxf(_h[_index(x, z)], ramp.y - (0.02 if ramp.x <= 0.0 else 0.0)), weight)
	for at: int in raised:
		_h[at] = raised[at]

## Am Rand auf die groben Kanten des Umlands überleiten, dort liegt nur alle zehn Meter ein Punkt.
## Neben den Gleisen liegt das Umland tiefer, dorthin fällt der Boden auf den letzten Metern ab.
func _seam(far: PackedFloat32Array, side: int) -> void:
	var step := int(Terrain.FAR_STEP)
	var corner := Vector2i(((City.AREA.position - Terrain.FAR.position) / Terrain.FAR_STEP).round())
	var copy := _h.duplicate()
	for k in SPAN:
		var a := mini(k / step * step, SPAN - 1 - step)
		var t := float(k - a) / step
		for line: Array in [[0, 1, SPAN], [(SPAN - 1) * SPAN, 1, -SPAN], [0, SPAN, 1], [SPAN - 1, SPAN, -1]]:  # Anfang, Schritt am Rand entlang, Schritt nach innen
			var drops := [a, a + step].map(func(i: int) -> float:
				var at: int = line[0] + i * line[1]
				return far[(corner.y + at / SPAN / step) * side + corner.x + at % SPAN / step] - copy[at])
			for depth in step:
				var from: int = line[0] + a * line[1] + depth * line[2]
				var at: int = from + (k - a) * line[1]
				_h[at] = lerpf(lerpf(copy[from] + drops[0], copy[from + step * line[1]] + drops[1], t), _h[at], float(depth) / step)

# ---------------------------------------------------------------- stadt.json

func _write_json() -> void:
	var inner := City.AREA.grow(-4.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var trees := []
	var lamps := []
	var shops := []
	for node in _nodes:
		var p: Vector2 = node.at
		if not inner.has_point(p) or _is_house(p):
			continue
		if node.tags.get("natural") == "tree":
			trees.append([p.x, -p.y, snappedf(_tree_size(node.tags, rng), 0.05)])
		elif node.tags.get("highway") == "street_lamp" and not _on_railway(p) and node.tags.get("support", node.tags.get("lamp_mount", "pole")) in ["pole", "straight_mast", "bent_mast", "high_mast"]:
			lamps.append([p.x, -p.y])
	for way in _ways:
		if way.tags.get("natural") == "tree_row":
			for p: Vector2 in _along(way.line, 8.0):
				if inner.has_point(p) and not _is_house(p) and not trees.any(func(t): return Vector2(t[0], -t[1]).distance_to(p) < 5.0):
					trees.append([p.x, -p.y, 1.0])
	for area in _areas:
		if area.tags.get("natural") in ["wood", "scrub"] or area.tags.get("landuse") == "forest":
			for p in _inside(area.rings, 7.0):
				p += Vector2(rng.randf_range(-2.2, 2.2), rng.randf_range(-2.2, 2.2))
				if inner.has_point(p) and not _is_house(p) and _map(p, 0) < -1.0 and not trees.any(func(t): return Vector2(t[0], -t[1]).distance_to(p) < 4.5):
					trees.append([p.x, -p.y, snappedf(rng.randf_range(0.8, 1.3), 0.05)])
	for tree: Array in trees:  # manche stehen in OpenStreetMap mitten im Kanal
		var spot := Quays.dry(Vector2(tree[0], -tree[1]), 0.7)
		tree[0] = spot.x
		tree[1] = -spot.y
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://daten/osm/laeden.json"))
	for e: Dictionary in data.elements:
		if e.tags.get("shop", "") != "vacant" and int(e.tags.get("level", "0")) == 0:
			var p := _at(e.center if e.has("center") else e)
			if City.AREA.has_point(p):
				shops.append([p.x, -p.y])
	var lists := {ursprung = {lat = 48.36895, lon = 10.898}, auslassen = LANDMARKS, parkplaetze = _parking(), linien = _tram_lines(), orte = _places(), baeume = trees, laternen = lamps, laeden = shops, mauern = _barriers(), stege = _footbridges(), fusswege = _walks()}
	var text := "{\n"
	for key: String in lists:
		text += "%s\"%s\": " % ["" if text == "{\n" else ",\n", key]
		if lists[key] is Array and lists[key].size() > 40 or key in ["linien", "orte", "mauern", "stege", "fusswege"]:
			text += "[\n" + ",\n".join(lists[key].map(func(entry): return JSON.stringify(_tidy(entry)))) + "\n]"
		else:
			text += JSON.stringify(lists[key])
	FileAccess.open(OUT + "stadt.json", FileAccess.WRITE).store_string(text + "\n}\n")
	print("         %d Bäume, %d Laternen, %d Läden, %d parkende Autos, %d Mauern und Hecken, %d Fußwege, %d Ortsnamen, %d Straßenbahnfahrten" % [trees.size(), lamps.size(), shops.size(), lists.parkplaetze.size(), lists.mauern.size(), lists.fusswege.size(), lists.orte.size(), lists.linien.size()])

## Stege: [Ost, Nord, Ost, Nord, halbe Breite, Material]. Beide Enden reichen bis auf festes Ufer.
func _footbridges() -> Array:
	var out := []
	var inner := City.AREA.grow(-8.0)
	for way in _ways:
		var a: Vector2 = way.line[0]
		var b: Vector2 = way.line[-1]
		if not _is_deck(way) or a.distance_to(b) < 0.8 or not inner.has_point(a) or not inner.has_point(b):
			continue
		if _tracks.any(func(track): return Geometry2D.segment_intersects_segment(a, b, Vector2(track[0].x, track[0].z), Vector2(track[-1].x, track[-1].z)) != null):
			continue  # Bohlenwege der Bahn
		if Terrain.on_bridge(a.lerp(b, 0.5)):
			continue  # Gehweg auf der Brücke über die Bahn
		var dir := (b - a).normalized()
		a = _shore(a, -dir)
		b = _shore(b, dir)
		out.append([a.x, -a.y, b.x, -b.y, clampf(_meters(way.tags.get("width", ""), 2.0) / 2.0, 0.7, 1.6), "holz" if way.tags.get("surface", "wood") == "wood" else "stein"])
	print("         %d Stege" % out.size())
	return out

## Vom Ende eines Stegs nach außen gehen, bis die Böschung aufhört
func _shore(p: Vector2, dir: Vector2) -> Vector2:
	var high := -INF
	for k in 13:
		high = maxf(high, _height(p + dir * k * 0.2))
	for k in 13:
		if _height(p + dir * k * 0.2) > high - 0.08:
			return p + dir * (k * 0.2 + 0.3)
	return p

## Zahlen auf zehn Zentimeter runden
static func _tidy(value: Variant) -> Variant:
	if value is float:
		return snappedf(value, 0.1)
	if value is Array:
		return value.map(_tidy)
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _tidy(value[key])
		return out
	return value

## Parkende Autos am Straßenrand, wo neben der Fahrbahn Platz ist: [Ost, Nord, Blickrichtung in Grad]
func _parking() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var ends := {}  # Kreuzungen und Einmündungen
	for way in _ways:
		if ROADS.has(way.tags.get("highway", "")):
			for p: Vector2 in way.line:
				ends[_key(p)] = ends.get(_key(p), 0) + 1
	var keep_free := PackedVector2Array()
	for way in _ways:
		if ROADS.has(way.tags.get("highway", "")):
			for p: Vector2 in way.line:
				if ends[_key(p)] > 1:
					keep_free.append(p)
	for node in _nodes:
		if node.tags.get("highway") in ["crossing", "traffic_signals", "bus_stop"]:
			keep_free.append(node.at)
	var middles := {}  # Feld von 8 m -> [Punkt, Straße]
	for way in _ways:
		if ROADS.has(way.tags.get("highway", "")) and not _hidden(way.tags):
			for p in _along(way.line, 1.0):
				middles.get_or_add(Vector2i((p / 8.0).floor()), []).append([p, way])
	var spots := []
	for way in _ways:
		var half: float = way.get("half", 0.0)
		if way.tags.get("highway") not in PARKING or way.tags.get("bridge", "no") != "no" or _hidden(way.tags) or half < 3.4:
			continue
		var points := _along(way.line, 6.4)
		for i in points.size() - 1:
			var dir := (points[i + 1] - points[i]).normalized()
			var right := Vector2(-dir.y, dir.x)
			for side: float in [1.0, -1.0]:
				var p := points[i] + right * side * (half - 1.15)
				if rng.randf() < 0.5 or side < 0.0 and half < 4.0 or not City.AREA.grow(-15.0).has_point(p):
					continue
				var ok := _map(p, 1) < -1.2 and _map(p, 3) > 3.4 and _map(p + dir * 2.3, 0) > 0.7 and _map(p - dir * 2.3, 0) > 0.7
				ok = ok and absf(_height(p + dir * 2.0) - _height(p - dir * 2.0)) < 0.35
				for q in keep_free:
					ok = ok and q.distance_to(p) > 11.0
				for s in spots:
					ok = ok and Vector2(s[0], -s[1]).distance_to(p) > 6.0
				if ok:  # wo sich zwei Straßen gabeln, stünde es sonst mitten auf der anderen
					var cell := Vector2i((p / 8.0).floor())
					for x in range(cell.x - 1, cell.x + 2):
						for y in range(cell.y - 1, cell.y + 2):
							for m: Array in middles.get(Vector2i(x, y), []):
								ok = ok and (is_same(m[1], way) or m[0].distance_to(p) > half - 1.5)
				if ok:
					spots.append([p.x, -p.y, roundf(rad_to_deg(atan2(-dir.x * side, -dir.y * side)))])
	while spots.size() > CARS:
		spots.remove_at(rng.randi() % spots.size())
	return spots

static func _tree_size(tags: Dictionary, rng: RandomNumberGenerator) -> float:
	var crown := _meters(tags.get("diameter_crown", ""), 0.0)
	var tall := _meters(tags.get("height", ""), 0.0)
	if crown > 0.0:
		return clampf(crown / 5.2, 0.6, 2.2)
	if tall > 0.0:
		return clampf(tall / 7.4, 0.6, 2.2)
	return rng.randf_range(0.85, 1.4)

static func _along(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var rest := step / 2.0
	for i in line.size() - 1:
		var length := line[i].distance_to(line[i + 1])
		while rest < length:
			out.append(line[i].lerp(line[i + 1], rest / length))
			rest += step
		rest -= length
	return out

static func _inside(rings: Array[PackedVector2Array], step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if rings.is_empty():
		return out
	var box := Rect2(rings[0][0], Vector2.ZERO)
	for ring in rings:
		for p in ring:
			box = box.expand(p)
	for y in range(0, ceili(box.size.y / step)):
		var z := box.position.y + (y + 0.5) * step
		var cross := _crossings(rings, z)
		for k in range(0, cross.size() - 1, 2):
			for i in range(ceili((cross[k] - box.position.x) / step - 0.5), floori((cross[k + 1] - box.position.x) / step - 0.5) + 1):
				out.append(Vector2(box.position.x + (i + 0.5) * step, z))
	return out

## Straßen- und Platznamen als Punkte, das Spiel zeigt den nächsten an
func _places() -> Array:
	var found := {}
	for way in _ways:
		var tags: Dictionary = way.tags
		if tags.has("name") and tags.has("highway") and tags.highway not in ["platform", "corridor", "bus_stop"] and not _hidden(tags):
			for p in _along(way.line, 16.0):
				if City.AREA.has_point(p):
					found.get_or_add(tags.name, []).append_array([p.x, -p.y])
	for area in _areas:
		var tags: Dictionary = area.tags
		if tags.has("name") and (tags.get("highway") == "pedestrian" or tags.has("place") or tags.get("leisure") in ["park", "garden"]):
			for p in _inside(area.rings, 12.0):
				if City.AREA.has_point(p):
					found.get_or_add(tags.name, []).append_array([p.x, -p.y])
	for stop in _ways + _areas:  # Haltestellen, die wie ihr Platz heißen, gehören dazu: Das Dreieck am Königsplatz hat sonst keinen Namen
		var tags: Dictionary = stop.tags
		var id: String = tags.get("name", "")
		if not found.has(id):
			id = id.rsplit(" ", true, 1)[0]  # Königsplatz A1
		if found.has(id) and "platform" in [tags.get("highway"), tags.get("railway"), tags.get("public_transport")]:
			for p in (_along(stop.line, 8.0) if stop.has("line") else _inside(stop.rings, 4.0)):
				if City.AREA.has_point(p):
					found[id].append_array([p.x, -p.y])
	var out := []
	for id: String in found:
		out.append([id, found[id]])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out

func _barriers() -> Array:
	var out := []
	for way in _ways:
		var kind: String = way.tags.get("barrier", "")
		if kind not in ["wall", "hedge", "fence", "city_wall"] or _hidden(way.tags):
			continue
		if FOUNTAINS.any(func(f): return f[0].distance_to(way.line[0]) < f[1]):
			continue  # Becken, Pfeiler und Gitter gehören schon zum Modell
		if way.tags.get("fence_type", "") == "temporary":
			continue  # Bauzäune, einer sperrt am Hauptbahnhof die Vorhalle
		var tall := _meters(way.tags.get("height", ""), {wall = 1.8, hedge = 1.4, fence = 1.3, city_wall = 5.0}[kind])
		for run in _free_runs(way.line):
			out.append([{wall = "mauer", hedge = "hecke", fence = "zaun", city_wall = "mauer"}[kind], minf(tall, 8.0), run])
	return out

## Teile einer Linie, die weder auf der Fahrbahn noch in einem Haus liegen: [[Ost, Nord, Ost, Nord ...], ...]
func _free_runs(line: PackedVector2Array) -> Array:
	var out := []
	var run := []
	for i in line.size() - 1:
		var steps := maxi(1, ceili(line[i].distance_to(line[i + 1])))
		for k in range(0 if i == 0 else 1, steps + 1):
			var p := line[i].lerp(line[i + 1], float(k) / steps)
			if _clear(p) and not _on_railway(p):
				var next := line[i].lerp(line[i + 1], float(k + 1) / steps)
				if k in [0, steps] or run.is_empty() or not _clear(next) or _on_railway(next):
					run.append_array([p.x, -p.y])
			elif not run.is_empty():
				if run.size() > 2:
					out.append(run)
				run = []
	if run.size() > 2:
		out.append(run)
	return out

func _clear(p: Vector2) -> bool:
	return City.AREA.grow(-6.0).has_point(p) and _map(p, 0) < 0.5 and not _is_house(p) and not Terrain.on_bridge(p)

## Auf den Bahnsteigen oder so nah am Gleis, dass ein Zug daran stieße. Die Geländer der Treppenabgänge fallen damit weg, denn
## die Unterführung gibt es im Spiel nicht.
func _on_railway(p: Vector2) -> bool:
	if _rail_spots.is_empty():
		for track in _tracks:
			for i in track.size() - 1:
				var count := ceili(track[i].distance_to(track[i + 1]))
				for k in count:
					var q := track[i].lerp(track[i + 1], float(k) / count)
					_rail_spots.get_or_add(Vector2i((Vector2(q.x, q.z) / 3.0).floor()), []).append(Vector2(q.x, q.z))
	if _stations.any(func(station): return Geometry2D.is_point_in_polygon(p, station.ring)):
		return true
	var cell := Vector2i((p / 3.0).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for q: Vector2 in _rail_spots.get(cell + Vector2i(x, y), []):
				if q.distance_squared_to(p) < 5.3:
					return true
	return false

## Netz der Fußwege, an jeder Abzweigung geteilt: [[Ost, Nord, Ost, Nord ...], ...]
func _walks() -> Array:
	var ways: Array[PackedVector2Array] = []
	var used := {}
	for way in _ways:
		if way.tags.get("highway") not in ["footway", "pedestrian", "path", "living_street"] or _hidden(way.tags) or way.tags.has("indoor"):
			continue
		ways.append(way.line)
		for i in way.line.size():
			used[_key(way.line[i])] = used.get(_key(way.line[i]), 0) + (2 if i in [0, way.line.size() - 1] else 1)
	var out := []
	for line in ways:
		var run := []
		for i in line.size():
			if not City.AREA.grow(-8.0).has_point(line[i]) or _is_house(line[i]) or i > 0 and _is_house(line[i].lerp(line[i - 1], 0.5)):
				if run.size() > 2:
					out.append(run)
				run = []
				continue
			run.append_array([line[i].x, -line[i].y])
			if used[_key(line[i])] > 1 and run.size() > 2:
				out.append(run)
				run = [line[i].x, -line[i].y]
		if run.size() > 2:
			out.append(run)
	return out.filter(func(path: Array) -> bool: return not _crosses_railway(path))

## Führt dieser Fußweg ebenerdig über die Gleise? Dort geht im Spiel niemand, denn es fahren Züge.
func _crosses_railway(path: Array) -> bool:
	for i in range(0, path.size() - 2, 2):
		var a := Vector2(path[i], -path[i + 1])
		var b := Vector2(path[i + 2], -path[i + 3])
		if a.distance_to(b) > 0.01 and _tracks.any(func(track): return Geometry2D.segment_intersects_segment(a, b, Vector2(track[0].x, track[0].z), Vector2(track[-1].x, track[-1].z)) != null) and not Terrain.on_bridge((a + b) / 2.0):
			return true
	return false

## Fahrten der Linien durch das Gebiet: je Linie und Richtung der längste zusammenhängende Weg
func _tram_lines() -> Array:
	var best := {}
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://daten/osm/linien.json"))
	for r: Dictionary in data.elements:
		if r.tags.get("ref") not in LINES:
			continue
		var path := []  # [Punkt, im Tunnel]
		for m: Dictionary in r.members:
			if m.type != "way" or "platform" in m.role or not m.has("geometry"):
				continue
			var piece := []
			for p in m.geometry:
				if p != null:
					piece.append([_at(p), _tunnels.has(int(m.ref))])
			if piece.size() < 2:
				continue
			if path.is_empty():
				path = piece
				continue
			if path[-1][0].distance_to(piece[0][0]) > 0.5 and path[-1][0].distance_to(piece[-1][0]) > 0.5 and path[0][0].distance_to(piece[0][0]) < 0.5 or path[0][0].distance_to(piece[-1][0]) < 0.5 and path[-1][0].distance_to(piece[0][0]) > 0.5:
				path.reverse()  # das erste Stück lag verkehrt herum
			if path[-1][0].distance_to(piece[-1][0]) < path[-1][0].distance_to(piece[0][0]):
				piece.reverse()
			path.append_array(piece.slice(1) if path[-1][0].distance_to(piece[0][0]) < 0.5 else piece)
		var runs := [[]]
		for i in path.size():
			if City.AREA.grow(45.0).has_point(path[i][0]) and (runs[-1].is_empty() or runs[-1][-1][0].distance_to(path[i][0]) < 160.0):  # über die Gögginger Brücke liegt lange kein Punkt
				runs[-1].append(path[i])
			elif not runs[-1].is_empty():
				runs.append([])
		var length := func(run: Array) -> float:
			var sum := 0.0
			for i in run.size() - 1:
				sum += run[i][0].distance_to(run[i + 1][0])
			return sum
		runs.sort_custom(func(a, b): return length.call(a) > length.call(b))
		while not runs[0].is_empty() and runs[0][0][1]:  # am Tunnelmund anfangen und aufhören
			runs[0].remove_at(0)
		while not runs[0].is_empty() and runs[0][-1][1]:
			runs[0].remove_at(runs[0].size() - 1)
		var id := "%s %s" % [r.tags.ref, r.tags.get("to", "")]
		if runs[0].size() > 3 and length.call(runs[0]) > 500.0 and (not best.has(id) or length.call(runs[0]) > best[id].laenge):
			var stops := []
			for m: Dictionary in r.members:
				if m.type == "node" and "stop" in m.role and m.has("lat") and City.AREA.has_point(_at(m)):
					stops.append([_at(m).x, -_at(m).y])
			best[id] = {linie = r.tags.ref, ziel = r.tags.get("to", ""), laenge = length.call(runs[0]), punkte = runs[0].map(func(p): return [p[0].x, -p[0].y]), halte = stops}
	var all := best.values()
	all.sort_custom(func(a, b): return a.laenge > b.laenge + 1.0 or absf(a.laenge - b.laenge) <= 1.0 and a.ziel < b.ziel)
	var out := []
	for run: Dictionary in all:  # Fahrten, die nur früher enden, sind schon dabei
		if not out.any(func(o): return o.linie == run.linie and Vector2(o.punkte[0][0], o.punkte[0][1]).distance_to(Vector2(run.punkte[0][0], run.punkte[0][1])) < 60.0):
			out.append(run)
	out.sort_custom(func(a, b): return a.linie + a.ziel < b.linie + b.ziel)
	return out
